import ClubPokerCore
import SwiftUI

struct ClubDetailScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    let club: ClubSummary
    var initialOpenMembers: Bool = false
    let onOpenTable: (_ tableId: Int64, _ tableName: String) -> Void
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenClubLedger: (_ clubId: Int64, _ clubName: String) -> Void
    let onClubDeleted: () -> Void
    let onBack: () -> Void

    @State private var runningTables: [ActiveTableView] = []
    @State private var terminatedTables: [TerminatedTableView] = []
    @State private var selectedClubTab: Int = 0 // 0 = Tables, 1 = Members
    @State private var pendingMembersCount: Int = 0
    @State private var showTerminatedTab: Bool = false
    @State private var refreshing: Bool = false
    @State private var statusNotice: String?
    @State private var errorMessage: String?

    @State private var showLaunchSheet: Bool = false
    @State private var showSettingsSheet: Bool = false
    @State private var showDeleteClubDialog: Bool = false
    @State private var showLeaveClubDialog: Bool = false
    @State private var clubSettings: ClubSettings = ClubSettings()
    @State private var clubNameOverride: String?
    @State private var inviteData: ClubInviteResponse?

    private var displayedClubName: String {
        if let override = clubNameOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return override
        }
        return club.name
    }
    @State private var terminateTarget: ActiveTableView?
    @State private var terminating: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)
            clubWorkspaceTabBar
            Divider().overlay(PokerColors.surfaceElevated)

            if selectedClubTab == 2 && club.isActive {
                ClubLeaderboardView(
                    api: api,
                    session: session,
                    clubId: club.clubId
                )
            } else if selectedClubTab == 1 && club.isActive && (club.isAdminOrManager || clubSettings.showMembersToAll) {
                VStack(spacing: 0) {
                    HStack {
                        Text(club.isAdminOrManager ? "Club Roster & Requests" : "Club Members")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        Spacer()
                        if club.isAdminOrManager {
                            Button {
                                requestClubInvite()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Invite Members")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                .foregroundColor(PokerColors.onGold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(PokerColors.gold, in: Capsule())
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 4)

                    ClubMembersSheet(
                        api: api,
                        session: session,
                        club: club,
                        embedded: true,
                        onPendingCountChanged: { count in
                            pendingMembersCount = count
                        },
                        onDismiss: {}
                    )
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if club.isActive && (club.isAdminOrManager || clubSettings.allowMembersToHost) {
                            Button {
                                showLaunchSheet = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 15, weight: .bold))
                                    Text("Launch Club Table")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .foregroundColor(PokerColors.onGold)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(PokerColors.gold)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                        }

                        if let statusNotice {
                            HStack {
                                Text(statusNotice)
                                    .font(.system(size: 13))
                                    .foregroundColor(PokerColors.signalGood)
                                Spacer()
                                Button("OK") { self.statusNotice = nil }
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(PokerColors.gold)
                            }
                            .padding(12)
                            .background(PokerColors.emeraldAction.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if let errorMessage {
                            HStack {
                                Text(errorMessage)
                                    .font(.system(size: 13))
                                    .foregroundColor(PokerColors.errorTint)
                                Spacer()
                                Button("Retry") {
                                    Task { await refreshClubTablesAsync() }
                                }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                            }
                            .padding(12)
                            .background(PokerColors.crimsonFold.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // Live / History tabs
                        HStack {
                            HStack(spacing: 8) {
                                tabChip(title: "Live (\(runningTables.count))", selected: !showTerminatedTab) {
                                    showTerminatedTab = false
                                }
                                tabChip(title: "History (\(terminatedTables.count))", selected: showTerminatedTab) {
                                    showTerminatedTab = true
                                }
                            }
                            Spacer()
                            if refreshing {
                                Text("Syncing…")
                                    .font(.system(size: 11))
                                    .foregroundColor(PokerColors.textMuted)
                            }
                        }

                        tablesSection

                        Spacer().frame(height: 16)
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
                .refreshable {
                    await refreshClubTablesAsync()
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(club.clubId)|\(session.accessToken)|\(session.serverUrl)") {
            await refreshClubTablesAsync()
        }
        .task(id: "\(club.clubId)|\(initialOpenMembers)") {
            if initialOpenMembers && club.isAdminOrManager {
                selectedClubTab = 1
            }
        }
        .sheet(isPresented: $showLaunchSheet) {
            LaunchClubTableSheet(
                api: api,
                session: session,
                userPrefs: userPrefs,
                club: club,
                onDismiss: { showLaunchSheet = false },
                onCreated: { tableId, tableName in
                    showLaunchSheet = false
                    onOpenTable(tableId, tableName)
                }
            )
        }
        .sheet(isPresented: $showSettingsSheet) {
            ClubSettingsSheet(
                api: api,
                session: session,
                club: club,
                currentClubName: displayedClubName,
                initialSettings: clubSettings,
                onSaved: { updated in
                    clubSettings = updated
                    if let updatedName = updated.name?.trimmingCharacters(in: .whitespacesAndNewlines), !updatedName.isEmpty {
                        clubNameOverride = updatedName
                    }
                    statusNotice = "Club settings updated."
                },
                onDismiss: { showSettingsSheet = false }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { inviteData != nil },
                set: { presented in
                    if !presented { inviteData = nil }
                }
            )
        ) {
            if let inv = inviteData {
                ClubInviteSheet(
                    clubName: displayedClubName,
                    invite: inv,
                    onCopied: { msg in
                        statusNotice = msg
                        inviteData = nil
                    },
                    onDismiss: { inviteData = nil }
                )
            }
        }
        .alert("Delete \(displayedClubName)?", isPresented: $showDeleteClubDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deleteClub()
            }
        } message: {
            Text("This will permanently delete the club, close any active club tables, and remove all memberships and ledger history.")
        }
        .alert("Leave \(displayedClubName)?", isPresented: $showLeaveClubDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Leave Club", role: .destructive) {
                leaveClub()
            }
        } message: {
            Text("Leaving will remove you from \(displayedClubName) and stand you up from any active club tables. You can rejoin later via invite.")
        }
        .alert(
            "Terminate Table?",
            isPresented: Binding(
                get: { terminateTarget != nil },
                set: { presented in
                    if !presented && !terminating { terminateTarget = nil }
                }
            ),
            presenting: terminateTarget
        ) { target in
            Button("Cancel", role: .cancel) {
                terminateTarget = nil
            }
            Button(terminating ? "Terminating…" : "Terminate", role: .destructive) {
                terminateTable(target)
            }
            .disabled(terminating)
        } message: { target in
            Text("If a hand is currently in progress, \"\(target.tableName)\" will finish the hand first and then close and settle all stacks to the ledger. Otherwise it will close immediately.")
        }
    }

    private var topHeaderBar: some View {
        let clubInitial = String(displayedClubName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
        return HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
            }
            Text(clubInitial.isEmpty ? "C" : clubInitial)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .frame(width: 32, height: 32)
                .background(PokerColors.feltCenter)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(displayedClubName)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                Text(club.role.isEmpty ? "Member" : club.role)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
            }
            Spacer()
            if club.isAdminOrManager && club.isActive {
                Button {
                    requestClubInvite()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Invite Members")
            }

            if club.isOwner && club.isActive {
                Button {
                    showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Club Settings")

                Button {
                    showDeleteClubDialog = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.crimsonFold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Delete Club")
            } else if !club.isOwner {
                Button {
                    showLeaveClubDialog = true
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.crimsonFold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Leave Club")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    private var clubWorkspaceTabBar: some View {
        HStack(spacing: 0) {
            workspaceTabButton(
                title: "Tables",
                badge: runningTables.count > 0 ? "\(runningTables.count)" : nil,
                badgeColor: PokerColors.emeraldAction,
                selected: selectedClubTab == 0
            ) {
                selectedClubTab = 0
            }
            if club.isActive {
                workspaceTabButton(
                    title: "Ranks",
                    badge: nil,
                    badgeColor: PokerColors.gold,
                    selected: selectedClubTab == 2
                ) {
                    selectedClubTab = 2
                }
            }
            if club.isActive && (club.isAdminOrManager || clubSettings.showMembersToAll) {
                workspaceTabButton(
                    title: "Members",
                    badge: (club.isAdminOrManager && pendingMembersCount > 0) ? "\(pendingMembersCount)" : nil,
                    badgeColor: PokerColors.crimsonFold,
                    selected: selectedClubTab == 1
                ) {
                    selectedClubTab = 1
                }
            }
            if club.isAdminOrManager || clubSettings.showLedgerToAll {
                workspaceTabButton(
                    title: "Ledger",
                    badge: nil,
                    badgeColor: PokerColors.gold,
                    selected: false
                ) {
                    onOpenClubLedger(club.clubId, displayedClubName)
                }
            }
        }
        .background(PokerColors.surfaceDark)
    }

    private func workspaceTabButton(
        title: String,
        badge: String?,
        badgeColor: Color,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 13.5, weight: selected ? .bold : .semibold))
                        .foregroundColor(selected ? PokerColors.gold : PokerColors.textMuted)
                    if let badge {
                        Text(badge)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(badgeColor, in: Capsule())
                    }
                }
                .padding(.top, 10)
                Rectangle()
                    .fill(selected ? PokerColors.gold : Color.clear)
                    .frame(height: 2.5)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func requestClubInvite() {
        Task {
            errorMessage = nil
            let res = await api.createClubInvite(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId
            )
            switch res {
            case let .success(inv):
                inviteData = inv
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Something went wrong. Please try again.")
            }
        }
    }

    private func tabChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? PokerColors.gold : PokerColors.surfaceDark)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(selected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var tablesSection: some View {
        if showTerminatedTab {
            if terminatedTables.isEmpty {
                emptyCard("No terminated tables in this club yet.")
            } else {
                ForEach(terminatedTables, id: \.tableId) { table in
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            onOpenTableLedger(String(table.tableId), table.tableName)
                        } label: {
                            HStack(spacing: 8) {
                                Text(table.tableName)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(PokerColors.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("Ended")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(PokerColors.surfaceElevated.opacity(0.55))
                                    .clipShape(Capsule())
                            }
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 8) {
                            Text("\(table.variant.uppercased()) • \(table.smallBlind)/\(table.bigBlind)")
                                .font(.system(size: 12))
                                .foregroundColor(PokerColors.textMuted)

                            Spacer(minLength: 4)

                            HStack(spacing: 6) {
                                Button {
                                    onOpenHandHistory(String(table.tableId), table.tableName)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.system(size: 11))
                                        Text("Hands")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(PokerColors.textPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9)
                                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                                    )
                                }

                                Button {
                                    onOpenTableLedger(String(table.tableId), table.tableName)
                                } label: {
                                    Text("Ledger")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PokerColors.gold)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9)
                                                .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1)
                                        )
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(PokerColors.surfaceElevated.opacity(0.8), lineWidth: 1)
                    )
                }
            }
        } else if runningTables.isEmpty {
            emptyCard(
                club.isAdminOrManager
                    ? "No running tables in this club. Tap 'Launch Club Table' above to start a game."
                    : "No running tables in this club right now. Pull or tap refresh when the host launches a table."
            )
        } else {
            ForEach(runningTables, id: \.tableId) { table in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Text(table.tableName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(PokerColors.textPrimary)
                                .lineLimit(1)
                            if table.terminating {
                                Text("Closing")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(PokerColors.signalPoor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(PokerColors.crimsonFold.opacity(0.22))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 4) {
                            if table.seatedPlayers > 0 {
                                Circle()
                                    .fill(PokerColors.signalGood)
                                    .frame(width: 6, height: 6)
                            } else {
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(PokerColors.textMuted)
                            }
                            Text("\(table.seatedPlayers)/\(table.maxSeats)")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(table.seatedPlayers > 0 ? PokerColors.signalGood : PokerColors.textMuted)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(PokerColors.surfaceElevated.opacity(0.65))
                        .clipShape(Capsule())
                    }

                    HStack(spacing: 8) {
                        Text("\(table.variant.uppercased()) • \(table.smallBlind)/\(table.bigBlind) • Buy-in \(table.minBuyin.formatted())–\(table.maxBuyin.formatted())")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Button {
                            onOpenTableLedger(String(table.tableId), table.tableName)
                        } label: {
                            Text("Ledger")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)

                        if table.canTerminate && !table.terminating {
                            Button {
                                terminateTarget = table
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 13.5))
                                    .foregroundColor(PokerColors.crimsonFold)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .background(PokerColors.surfaceDark)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(PokerColors.surfaceElevated.opacity(0.8), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    onOpenTable(table.tableId, table.tableName)
                }
            }
        }
    }

    private func emptyCard(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(PokerColors.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func refreshClubTablesAsync() async {
        refreshing = true
        errorMessage = nil
        async let activeTask = api.listActiveTables(baseUrl: session.serverUrl, authJwt: session.accessToken)
        async let termTask = api.listTerminatedTables(baseUrl: session.serverUrl, authJwt: session.accessToken)
        async let settingsTask = api.getClubSettings(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
        let (activeRes, termRes, settingsRes) = await (activeTask, termTask, settingsTask)
        switch activeRes {
        case let .success(all):
            runningTables = all.filter { $0.clubId == club.clubId }
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load club tables")
            }
        }
        if case let .success(allTerm) = termRes {
            terminatedTables = allTerm.filter { $0.clubId == club.clubId }
        }
        if case let .success(loadedSettings) = settingsRes {
            clubSettings = loadedSettings
            if let loadedName = loadedSettings.name?.trimmingCharacters(in: .whitespacesAndNewlines), !loadedName.isEmpty {
                clubNameOverride = loadedName
            }
        }
        refreshing = false
    }

    private func deleteClub() {
        Task {
            let res = await api.deleteClub(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
            switch res {
            case .success:
                onClubDeleted()
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to delete club")
            }
        }
    }

    private func leaveClub() {
        Task {
            let res = await api.leaveClub(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
            switch res {
            case .success:
                onClubDeleted()
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to leave club")
            }
        }
    }

    private func terminateTable(_ target: ActiveTableView) {
        Task {
            terminating = true
            let res = await api.terminateTable(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                tableIdOrCode: String(target.tableId)
            )
            terminating = false
            terminateTarget = nil
            switch res {
            case let .success(resp):
                if resp.terminated {
                    statusNotice = "\"\(target.tableName)\" terminated."
                } else {
                    statusNotice = "\"\(target.tableName)\" will terminate once the current hand finishes."
                }
                await refreshClubTablesAsync()
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to terminate table")
            }
        }
    }
}

private struct ClubSettingsSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let club: ClubSummary
    let onSaved: (ClubSettings) -> Void
    let onDismiss: () -> Void

    @State private var clubNameDraft: String
    @State private var settings: ClubSettings
    @State private var saving: Bool = false
    @State private var errorMessage: String?

    private var trimmedClubName: String {
        clubNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isClubNameValid: Bool {
        !trimmedClubName.isEmpty && trimmedClubName.count <= 64
    }

    init(
        api: PokerApiClient,
        session: UserSession,
        club: ClubSummary,
        currentClubName: String,
        initialSettings: ClubSettings,
        onSaved: @escaping (ClubSettings) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.club = club
        self.onSaved = onSaved
        self.onDismiss = onDismiss
        _clubNameDraft = State(initialValue: currentClubName)
        _settings = State(initialValue: initialSettings)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Club Name", text: $clubNameDraft)
                        .foregroundStyle(PokerColors.textPrimary)
                        .autocorrectionDisabled()
                        .onChange(of: clubNameDraft) { _, next in
                            if next.count > 64 {
                                clubNameDraft = String(next.prefix(64))
                            }
                        }
                } header: {
                    Text("Club Name")
                } footer: {
                    if trimmedClubName.isEmpty {
                        Text("Club name cannot be empty")
                            .foregroundStyle(PokerColors.errorTint)
                    } else {
                        Text("\(trimmedClubName.count)/64")
                    }
                }

                Section("Member Permissions") {
                    Toggle("Allow Members to Host Tables", isOn: $settings.allowMembersToHost)
                        .tint(PokerColors.gold)
                    Toggle("Show Club Ledger to All Members", isOn: $settings.showLedgerToAll)
                        .tint(PokerColors.gold)
                    Toggle("Show Members to All", isOn: $settings.showMembersToAll)
                        .tint(PokerColors.gold)
                    Toggle("Auto Approve Join Requests", isOn: $settings.autoApproveJoinRequests)
                        .tint(PokerColors.gold)
                }

                Section("Table Rule Guardrails") {
                    Toggle("Allow Straddles", isOn: $settings.allowStraddles)
                        .tint(PokerColors.gold)
                    Toggle("Allow Run It Twice", isOn: $settings.allowRunItTwice)
                        .tint(PokerColors.gold)
                    Toggle("Allow Rabbit Hunt", isOn: $settings.allowRabbitHunt)
                        .tint(PokerColors.gold)
                    Toggle("Allow Bomb Pots", isOn: $settings.allowBombPots)
                        .tint(PokerColors.gold)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(PokerColors.errorTint)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PokerColors.deepBg.ignoresSafeArea())
            .navigationTitle("Club Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving..." : "Save") {
                        Task { await saveSettings() }
                    }
                    .disabled(saving || !isClubNameValid)
                    .foregroundStyle(PokerColors.gold)
                    .fontWeight(.bold)
                }
            }
        }
    }

    private func saveSettings() async {
        guard isClubNameValid else {
            errorMessage = "Club name must be 1 to 64 characters"
            return
        }
        saving = true
        errorMessage = nil
        var payload = settings
        payload.name = trimmedClubName
        let res = await api.updateClubSettings(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: club.clubId,
            settings: payload
        )
        saving = false
        switch res {
        case let .success(updated):
            onSaved(updated)
            onDismiss()
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Something went wrong. Please try again.")
        }
    }
}

private enum LeaderboardSortMetric: String, CaseIterable {
    case netProfit = "Net Profit"
    case handsPlayed = "Hands"
}

private struct ClubLeaderboardView: View {
    let api: PokerApiClient
    let session: UserSession
    let clubId: Int64

    @State private var selectedWindow: ClubLeaderboardWindow = .week
    @State private var sortMetric: LeaderboardSortMetric = .netProfit
    @State private var response: ClubLeaderboardResponse?
    @State private var loading: Bool = false
    @State private var errorMessage: String?

    private var sortedEntries: [ClubLeaderboardEntry] {
        guard let entries = response?.entries else { return [] }
        switch sortMetric {
        case .netProfit:
            return entries
        case .handsPlayed:
            return entries
                .sorted { lhs, rhs in
                    if lhs.handsPlayed != rhs.handsPlayed {
                        return lhs.handsPlayed > rhs.handsPlayed
                    }
                    return lhs.netDelta > rhs.netDelta
                }
                .enumerated()
                .map { idx, item in
                    var copy = item
                    copy.rank = idx + 1
                    return copy
                }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                // Window selector
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ClubLeaderboardWindow.allCases, id: \.rawValue) { win in
                            let selected = selectedWindow == win
                            Button {
                                if selectedWindow != win {
                                    selectedWindow = win
                                    Task { await fetchLeaderboard(win) }
                                }
                            } label: {
                                Text(win.shortLabel)
                                    .font(.system(size: 12.5, weight: selected ? .bold : .semibold))
                                    .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(selected ? PokerColors.gold : PokerColors.surfaceDark, in: Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(
                                            selected ? Color.clear : PokerColors.surfaceElevated,
                                            lineWidth: 1
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Sort metric & summary strip
                HStack {
                    HStack(spacing: 6) {
                        ForEach(LeaderboardSortMetric.allCases, id: \.rawValue) { metric in
                            let active = sortMetric == metric
                            Button {
                                sortMetric = metric
                            } label: {
                                Text(metric.rawValue)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(active ? PokerColors.gold : PokerColors.textMuted)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        active ? PokerColors.gold.opacity(0.14) : PokerColors.surfaceDark,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer()
                    if let response {
                        Text("\(response.totalPlayers) players • \(response.totalHands) hands")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }

                if loading && response == nil {
                    ProgressView()
                        .tint(PokerColors.gold)
                        .padding(.vertical, 40)
                } else if let errorMessage {
                    VStack(spacing: 10) {
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.crimsonFold)
                        Button("Retry") {
                            Task { await fetchLeaderboard(selectedWindow) }
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                } else if sortedEntries.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "trophy")
                            .font(.system(size: 28))
                            .foregroundColor(PokerColors.gold.opacity(0.7))
                        Text("No settled sessions in \(selectedWindow.shortLabel)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Rankings update when players stand up or a club table closes.")
                            .font(.system(size: 12.5))
                            .foregroundColor(PokerColors.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                } else {
                    if sortedEntries.count >= 2 {
                        podiumCard(entries: Array(sortedEntries.prefix(3)))
                    }

                    if let hero = sortedEntries.first(where: { $0.userId == session.userId }) {
                        HStack {
                            Text("Your Rank: #\(hero.rank)")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                            Spacer()
                            Text(formattedMetric(hero))
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(metricColor(hero))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(PokerColors.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                        )
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(sortedEntries.enumerated()), id: \.element.userId) { idx, entry in
                            leaderboardRow(entry)
                            if idx < sortedEntries.count - 1 {
                                Divider().overlay(PokerColors.surfaceElevated.opacity(0.6))
                            }
                        }
                    }
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )

                    Text("Based on settled table sessions (excludes manual adjustments).")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .refreshable {
            await fetchLeaderboard(selectedWindow)
        }
        .task(id: clubId) {
            await fetchLeaderboard(selectedWindow)
        }
    }

    private func podiumCard(entries: [ClubLeaderboardEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            if entries.count > 1 {
                podiumSlot(entry: entries[1], medalColor: Color(red: 0.78, green: 0.82, blue: 0.86), height: 74)
            }
            podiumSlot(entry: entries[0], medalColor: PokerColors.gold, height: 92)
            if entries.count > 2 {
                podiumSlot(entry: entries[2], medalColor: Color(red: 0.80, green: 0.50, blue: 0.25), height: 64)
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(PokerColors.gold.opacity(0.28), lineWidth: 1)
        )
    }

    private func podiumSlot(entry: ClubLeaderboardEntry, medalColor: Color, height: CGFloat) -> some View {
        let initial = String(entry.displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
        return VStack(spacing: 6) {
            Text("#\(entry.rank)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(medalColor)
            Text(initial.isEmpty ? "P" : initial)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(medalColor)
                .frame(width: 34, height: 34)
                .background(PokerColors.feltCenter, in: Circle())
                .overlay(Circle().strokeBorder(medalColor.opacity(0.75), lineWidth: 1.5))
            Text(entry.displayName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(PokerColors.textPrimary)
                .lineLimit(1)
            Text(formattedMetric(entry))
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundColor(metricColor(entry))
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: height)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(PokerColors.surfaceElevated.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
    }

    private func leaderboardRow(_ entry: ClubLeaderboardEntry) -> some View {
        let isHero = entry.userId == session.userId
        let initial = String(entry.displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
        return HStack(spacing: 10) {
            Text("#\(entry.rank)")
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .foregroundColor(entry.rank <= 3 ? PokerColors.gold : PokerColors.textMuted)
                .frame(width: 28, alignment: .leading)

            Text(initial.isEmpty ? "P" : initial)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .frame(width: 28, height: 28)
                .background(PokerColors.feltCenter, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.displayName)
                        .font(.system(size: 13.5, weight: isHero ? .bold : .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    if isHero {
                        Text("YOU")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }
                Text("\(entry.handsPlayed) hands • \(entry.sessionsCount) sessions")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(formattedMetric(entry))
                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                    .foregroundColor(metricColor(entry))
                if sortMetric == .netProfit && entry.bestSessionDelta > 0 {
                    Text("Best +\(entry.bestSessionDelta)")
                        .font(.system(size: 10))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(isHero ? PokerColors.gold.opacity(0.06) : Color.clear)
    }

    private func formattedMetric(_ entry: ClubLeaderboardEntry) -> String {
        switch sortMetric {
        case .netProfit:
            return entry.netDelta > 0 ? "+\(entry.netDelta)" : "\(entry.netDelta)"
        case .handsPlayed:
            return "\(entry.handsPlayed) h"
        }
    }

    private func metricColor(_ entry: ClubLeaderboardEntry) -> Color {
        switch sortMetric {
        case .netProfit:
            if entry.netDelta > 0 { return PokerColors.signalGood }
            if entry.netDelta < 0 { return PokerColors.crimsonFold }
            return PokerColors.textPrimary
        case .handsPlayed:
            return PokerColors.gold
        }
    }

    private func fetchLeaderboard(_ window: ClubLeaderboardWindow) async {
        loading = true
        errorMessage = nil
        let res = await api.getClubLeaderboard(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            window: window
        )
        loading = false
        switch res {
        case let .success(data):
            response = data
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Something went wrong. Please try again.")
        }
    }
}

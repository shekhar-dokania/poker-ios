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
    @State private var inviteData: ClubInviteResponse?
    @State private var terminateTarget: ActiveTableView?
    @State private var terminating: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)
            clubWorkspaceTabBar
            Divider().overlay(PokerColors.surfaceElevated)

            if selectedClubTab == 1 && club.isActive && (club.isAdminOrManager || clubSettings.showMembersToAll) {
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
                initialSettings: clubSettings,
                onSaved: { updated in
                    clubSettings = updated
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
                    clubName: club.name,
                    invite: inv,
                    onCopied: { msg in
                        statusNotice = msg
                        inviteData = nil
                    },
                    onDismiss: { inviteData = nil }
                )
            }
        }
        .alert("Delete \(club.name)?", isPresented: $showDeleteClubDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deleteClub()
            }
        } message: {
            Text("This will permanently delete the club, close any active club tables, and remove all memberships and ledger history.")
        }
        .alert("Leave \(club.name)?", isPresented: $showLeaveClubDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Leave Club", role: .destructive) {
                leaveClub()
            }
        } message: {
            Text("Leaving will remove you from \(club.name) and stand you up from any active club tables. You can rejoin later via invite.")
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
        let clubInitial = String(club.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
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
                Text(club.name)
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
                    onOpenClubLedger(club.clubId, club.name)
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
                errorMessage = err.localizedDescription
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
                    Button {
                        onOpenTable(table.tableId, table.tableName)
                    } label: {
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
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 8) {
                        Text("\(table.variant.uppercased()) • \(table.smallBlind)/\(table.bigBlind) • Buy-in \(table.minBuyin.formatted())–\(table.maxBuyin.formatted())")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                            .onTapGesture {
                                onOpenTable(table.tableId, table.tableName)
                            }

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

                        if table.canTerminate && !table.terminating {
                            Button {
                                terminateTarget = table
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 13.5))
                                    .foregroundColor(PokerColors.crimsonFold)
                                    .frame(width: 28, height: 28)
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
            errorMessage = err.localizedDescription.isEmpty ? "Failed to load club tables" : err.localizedDescription
        }
        if case let .success(allTerm) = termRes {
            terminatedTables = allTerm.filter { $0.clubId == club.clubId }
        }
        if case let .success(loadedSettings) = settingsRes {
            clubSettings = loadedSettings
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
                errorMessage = err.localizedDescription.isEmpty ? "Failed to delete club" : err.localizedDescription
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
                errorMessage = err.localizedDescription.isEmpty ? "Failed to leave club" : err.localizedDescription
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
                errorMessage = err.localizedDescription.isEmpty ? "Failed to terminate table" : err.localizedDescription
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

    @State private var settings: ClubSettings
    @State private var saving: Bool = false
    @State private var errorMessage: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        club: ClubSummary,
        initialSettings: ClubSettings,
        onSaved: @escaping (ClubSettings) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.club = club
        self.onSaved = onSaved
        self.onDismiss = onDismiss
        _settings = State(initialValue: initialSettings)
    }

    var body: some View {
        NavigationStack {
            Form {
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
                    .disabled(saving)
                    .foregroundStyle(PokerColors.gold)
                    .fontWeight(.bold)
                }
            }
        }
    }

    private func saveSettings() async {
        saving = true
        errorMessage = nil
        let res = await api.updateClubSettings(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: club.clubId,
            settings: settings
        )
        saving = false
        switch res {
        case let .success(updated):
            onSaved(updated)
            onDismiss()
        case let .failure(err):
            errorMessage = err.localizedDescription
        }
    }
}

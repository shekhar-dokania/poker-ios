import ClubPokerCore
import SwiftUI

struct ClubDetailScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    var remoteConfig: RemoteConfig = .default
    let club: ClubSummary
    var initialOpenMembers: Bool = false
    let onOpenTable: (_ tableId: Int64, _ tableName: String) -> Void
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenCombinedLedger: (_ clubId: Int64, _ clubName: String, _ tableIds: [Int64]) -> Void
    let onClubDeleted: () -> Void
    let onBack: () -> Void

    @State private var clubTables: [ClubTableSummary] = []
    @State private var selectedClubTab: Int = 0 // 0 = Tables, 1 = Members, 2 = Ranks
    @State private var pendingMembersCount: Int = 0
    @State private var tableFilter: ClubTableListFilter = .all
    @State private var selectMode: Bool = false
    @State private var selectedTableIds: Set<Int64> = []
    @State private var activeQuickPreset: String? = nil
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
    @State private var terminateTarget: ClubTableSummary?
    @State private var terminating: Bool = false

    private var liveTableCount: Int {
        clubTables.filter(\.isLive).count
    }

    private var endedTableCount: Int {
        clubTables.filter { !$0.isLive }.count
    }

    private var canCombineLedger: Bool {
        club.isAdminOrManager || clubSettings.showLedgerToAll
    }

    private var todayTableNames: [String] {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        return clubTables
            .filter { $0.isLive || isSameLocalCalendarDay($0.createdAtMs, nowMs) }
            .map(\.tableName)
    }

    private var filteredSections: [ClubTableDateSection] {
        groupAndFilterClubTables(
            tables: clubTables,
            filter: tableFilter,
            query: ""
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)
            clubWorkspaceTabBar
            Divider().overlay(PokerColors.surfaceElevated)

            if statusNotice != nil || errorMessage != nil {
                VStack(spacing: 6) {
                    if let statusNotice {
                        TopMessageBannerView(
                            message: statusNotice,
                            tone: .success,
                            onDismiss: { self.statusNotice = nil }
                        )
                    }
                    if let errorMessage {
                        TopMessageBannerView(
                            message: errorMessage,
                            tone: .error,
                            actionLabel: "Retry",
                            onAction: { Task { await refreshClubTablesAsync() } },
                            onDismiss: { self.errorMessage = nil }
                        )
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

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
                        let canHost = club.isActive && (club.isAdminOrManager || clubSettings.allowMembersToHost)
                        let showCombineAction = club.isActive && canCombineLedger && !clubTables.isEmpty
                        if !selectMode && (canHost || showCombineAction) {
                            HStack(spacing: 10) {
                                if canHost {
                                    Button {
                                        showLaunchSheet = true
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 14, weight: .bold))
                                            Text(showCombineAction ? "Launch Table" : "Launch Club Table")
                                                .font(.system(size: 14, weight: .bold))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                        .foregroundColor(PokerColors.onGold)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(PokerColors.gold)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                    }
                                }
                                if showCombineAction {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            selectMode = true
                                            selectedTableIds.removeAll()
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "doc.text.fill")
                                                .font(.system(size: 13.5, weight: .semibold))
                                            Text("Combine Ledger")
                                                .font(.system(size: 14, weight: .bold))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                        .foregroundColor(PokerColors.gold)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(PokerColors.surfaceDark)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14)
                                                .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if selectMode {
                            let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
                            let cutoff7d = nowMs - 7 * 86_400_000
                            let cutoff30d = nowMs - 30 * 86_400_000
                            let todayIds = Set(clubTables.filter { $0.isLive || isSameLocalCalendarDay($0.createdAtMs, nowMs) }.map(\.tableId))
                            let last7dIds = Set(clubTables.filter { $0.isLive || ($0.terminatedAtMs ?? $0.createdAtMs) >= cutoff7d }.map(\.tableId))
                            let last30dIds = Set(clubTables.filter { $0.isLive || ($0.terminatedAtMs ?? $0.createdAtMs) >= cutoff30d }.map(\.tableId))
                            let allIds = Set(clubTables.map(\.tableId))
                            let presets: [(String, String, Set<Int64>)] = [
                                ("today", "Today", todayIds),
                                ("7d", "7 Days", last7dIds),
                                ("30d", "30 Days", last30dIds),
                                ("all", "All", allIds),
                            ]

                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Select tables to combine")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundColor(PokerColors.gold)
                                    Spacer()
                                    Button("Cancel") {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            selectMode = false
                                            selectedTableIds.removeAll()
                                            activeQuickPreset = nil
                                        }
                                    }
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                    .buttonStyle(.plain)
                                }
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(presets, id: \.0) { key, label, ids in
                                            let enabled = !ids.isEmpty
                                            let isActive = enabled && activeQuickPreset == key && selectedTableIds == ids
                                            Button {
                                                if isActive {
                                                    selectedTableIds.removeAll()
                                                    activeQuickPreset = nil
                                                } else {
                                                    selectedTableIds = ids
                                                    activeQuickPreset = key
                                                }
                                            } label: {
                                                Text(label)
                                                    .font(.system(size: 12.5, weight: isActive ? .bold : .semibold))
                                                    .foregroundColor(
                                                        isActive
                                                            ? PokerColors.onGold
                                                            : (enabled ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.45))
                                                    )
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 7)
                                                    .background(
                                                        isActive
                                                            ? PokerColors.gold
                                                            : (enabled ? PokerColors.surfaceDark : PokerColors.surfaceDark.opacity(0.45))
                                                    )
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 10)
                                                            .strokeBorder(
                                                                isActive
                                                                    ? PokerColors.gold
                                                                    : (enabled ? PokerColors.surfaceElevated : PokerColors.surfaceElevated.opacity(0.4)),
                                                                lineWidth: 1
                                                            )
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(!enabled)
                                        }
                                    }
                                }
                            }
                        } else {
                            // Filter chips
                            HStack(spacing: 8) {
                                tabChip(title: "All (\(clubTables.count))", selected: tableFilter == .all) {
                                    tableFilter = .all
                                }
                                tabChip(title: "Live (\(liveTableCount))", selected: tableFilter == .live) {
                                    tableFilter = .live
                                }
                                tabChip(title: "Ended (\(endedTableCount))", selected: tableFilter == .ended) {
                                    tableFilter = .ended
                                }
                                Spacer(minLength: 0)
                            }
                            if refreshing {
                                HStack {
                                    Spacer()
                                    Text("Syncing…")
                                        .font(.system(size: 11))
                                        .foregroundColor(PokerColors.textMuted)
                                }
                            }
                        }

                        tablesSection

                        Spacer().frame(height: selectMode ? 84 : 16)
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
            if selectedClubTab == 0 && selectMode {
                stickyCombineBar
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
                clubSettings: clubSettings,
                remoteConfig: remoteConfig,
                existingTodayTableNames: todayTableNames,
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
                remoteConfig: remoteConfig,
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
            "End Table?",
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
            Button(terminating ? "Ending…" : "End Table", role: .destructive) {
                terminateTable(target)
            }
            .disabled(terminating)
        } message: { target in
            Text("If a hand is currently in progress, \"\(target.tableName)\" will finish the hand first and then close and settle all stacks to the ledger. Otherwise it will close immediately. Ledger and hand history are kept.")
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
                badge: liveTableCount > 0 ? "\(liveTableCount)" : nil,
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
                    selectMode = false
                    selectedTableIds.removeAll()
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
                    selectMode = false
                    selectedTableIds.removeAll()
                    selectedClubTab = 1
                }
            }
        }
        .background(PokerColors.surfaceDark)
    }

    private func quickSelectButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(PokerColors.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PokerColors.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    private var stickyCombineBar: some View {
        VStack(spacing: 0) {
            Divider().overlay(PokerColors.gold.opacity(0.35))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(selectedTableIds.isEmpty ? "Select tables" : "\(selectedTableIds.count) table\(selectedTableIds.count == 1 ? "" : "s") selected")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        if !selectedTableIds.isEmpty {
                            Button("Clear") {
                                selectedTableIds.removeAll()
                                activeQuickPreset = nil
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Combine buy-ins, cash-outs & nets")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
                Spacer(minLength: 6)
                Button {
                    let ids = Array(selectedTableIds).sorted()
                    guard !ids.isEmpty else { return }
                    selectMode = false
                    selectedTableIds.removeAll()
                    activeQuickPreset = nil
                    onOpenCombinedLedger(club.clubId, displayedClubName, ids)
                } label: {
                    Text("Generate Ledger")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(selectedTableIds.isEmpty ? PokerColors.textMuted : PokerColors.onGold)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(selectedTableIds.isEmpty ? PokerColors.surfaceElevated : PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(selectedTableIds.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(PokerColors.surfaceDark)
        }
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
        let sections = filteredSections
        if clubTables.isEmpty {
            emptyCard(
                club.isAdminOrManager
                    ? "No tables in this club yet. Tap 'Launch Club Table' above to start a game."
                    : "No tables in this club yet. Pull or tap refresh when the host launches a table."
            )
        } else if sections.isEmpty {
            emptyCard("No tables in this filter.")
        } else {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if section.isLiveSection {
                            Circle()
                                .fill(PokerColors.signalGood)
                                .frame(width: 7, height: 7)
                        }
                        Text(section.title)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(section.isLiveSection ? PokerColors.signalGood : PokerColors.textMuted)
                            .textCase(.uppercase)
                        Text("(\(section.tables.count))")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        Spacer()
                        if selectMode {
                            let sectionIds = Set(section.tables.map(\.tableId))
                            let allSectionSelected = !sectionIds.isEmpty && sectionIds.isSubset(of: selectedTableIds)
                            Button {
                                if allSectionSelected {
                                    selectedTableIds.subtract(sectionIds)
                                } else {
                                    selectedTableIds.formUnion(sectionIds)
                                }
                                activeQuickPreset = nil
                            } label: {
                                Text(allSectionSelected ? "Selected" : "Select")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(PokerColors.gold)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(allSectionSelected ? PokerColors.gold.opacity(0.16) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7)
                                            .strokeBorder(allSectionSelected ? PokerColors.gold.opacity(0.55) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.top, 4)

                    ForEach(section.tables) { table in
                        clubTableCard(table)
                    }
                }
            }
        }
    }

    private func clubTableCard(_ table: ClubTableSummary) -> some View {
        let isSelected = selectedTableIds.contains(table.tableId)
        let isTerminating = table.terminating || table.status.caseInsensitiveCompare("Terminating") == .orderedSame
        let gameLabel = formatReadableVariantName(table.variant)
        var metaParts: [String] = ["\(gameLabel) • \(table.smallBlind)/\(table.bigBlind)"]
        if !table.isLive && table.playerCount > 0 {
            metaParts.append("\(table.playerCount) \(table.playerCount == 1 ? "player" : "players")")
        }

        return HStack(spacing: 10) {
            if selectMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(isSelected ? PokerColors.gold : PokerColors.textMuted.opacity(0.65))
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text(table.tableName)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    if isTerminating {
                        Text("Closing")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PokerColors.signalPoor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PokerColors.crimsonFold.opacity(0.22))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer(minLength: 4)
                    if table.isLive {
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
                    } else {
                        Text("Ended")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PokerColors.surfaceElevated.opacity(0.55))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 8) {
                    Text(metaParts.joined(separator: " • "))
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if !selectMode {
                        if !table.isLive {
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
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            onOpenTableLedger(String(table.tableId), table.tableName)
                        } label: {
                            Text("Ledger")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)

                        if table.isLive && table.canTerminate && !isTerminating {
                            Button {
                                terminateTarget = table
                            } label: {
                                Text("End")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(PokerColors.errorTint)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9)
                                            .strokeBorder(PokerColors.crimsonFold.opacity(0.75), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("End Table")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(isSelected ? PokerColors.gold.opacity(0.1) : PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    isSelected ? PokerColors.gold : PokerColors.surfaceElevated.opacity(0.8),
                    lineWidth: isSelected ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if selectMode {
                if isSelected {
                    selectedTableIds.remove(table.tableId)
                } else {
                    selectedTableIds.insert(table.tableId)
                }
                activeQuickPreset = nil
            } else if table.isLive {
                onOpenTable(table.tableId, table.tableName)
            } else {
                onOpenTableLedger(String(table.tableId), table.tableName)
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
        async let tablesTask = api.listClubTables(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
        async let settingsTask = api.getClubSettings(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
        let (tablesRes, settingsRes) = await (tablesTask, settingsTask)
        switch tablesRes {
        case let .success(all):
            clubTables = all
            let validIds = Set(all.map(\.tableId))
            selectedTableIds = selectedTableIds.intersection(validIds)
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load club tables")
            }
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

    private func terminateTable(_ target: ClubTableSummary) {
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
                    statusNotice = "\"\(target.tableName)\" ended."
                } else {
                    statusNotice = "\"\(target.tableName)\" will end once the current hand finishes."
                }
                await refreshClubTablesAsync()
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to end table")
            }
        }
    }
}

private struct ClubSettingsSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let club: ClubSummary
    let remoteConfig: RemoteConfig
    let onSaved: (ClubSettings) -> Void
    let onDismiss: () -> Void

    @State private var clubNameDraft: String
    @State private var settings: ClubSettings
    @State private var clubPoolEnabledDraft: Bool
    @State private var clubPoolBpsDraft: Int
    @State private var clubPoolCapInput: String
    @State private var clubPoolNoFlopDraft: Bool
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
        remoteConfig: RemoteConfig = .default,
        onSaved: @escaping (ClubSettings) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.club = club
        self.remoteConfig = remoteConfig
        self.onSaved = onSaved
        self.onDismiss = onDismiss
        _clubNameDraft = State(initialValue: currentClubName)
        _settings = State(initialValue: initialSettings)
        _clubPoolEnabledDraft = State(initialValue: initialSettings.defaultClubPoolBps > 0)
        _clubPoolBpsDraft = State(initialValue: initialSettings.defaultClubPoolBps > 0 ? initialSettings.defaultClubPoolBps : 500)
        _clubPoolCapInput = State(
            initialValue: initialSettings.defaultClubPoolCapChips > 0
                ? String(initialSettings.defaultClubPoolCapChips)
                : "60"
        )
        _clubPoolNoFlopDraft = State(initialValue: initialSettings.defaultClubPoolNoFlopNoDrop)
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
                    Toggle("Allow Members to Combine Ledgers", isOn: $settings.showLedgerToAll)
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

                if remoteConfig.tables.clubPoolEnabled {
                    Section {
                        Toggle("Enable by default", isOn: $clubPoolEnabledDraft)
                            .tint(PokerColors.gold)
                        if clubPoolEnabledDraft {
                            let maxBps = min(max(remoteConfig.tables.clubPoolMaxBps, 0), 1000)
                            let pctOptions = [250, 500, 750, 1000].filter { $0 <= maxBps }
                            Picker("Default rate", selection: $clubPoolBpsDraft) {
                                ForEach(pctOptions, id: \.self) { bps in
                                    let label = bps % 100 == 0
                                        ? "\(bps / 100)%"
                                        : String(format: "%.1f%%", Double(bps) / 100.0)
                                    Text(label).tag(bps)
                                }
                            }
                            .pickerStyle(.segmented)
                            TextField("Default cap (chips)", text: $clubPoolCapInput)
                                .keyboardType(.numberPad)
                                .foregroundStyle(PokerColors.textPrimary)
                                .onChange(of: clubPoolCapInput) { _, next in
                                    let digits = String(next.filter(\.isNumber).prefix(6))
                                    if digits != next { clubPoolCapInput = digits }
                                }
                            Toggle("No Flop, No Drop", isOn: $clubPoolNoFlopDraft)
                                .tint(PokerColors.gold)
                        }
                    } header: {
                        Text("Club Pool (Play Chips)")
                    } footer: {
                        Text("Virtual play chips tracked in the club owner ledger. Tables can override this off or on at launch.")
                    }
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
        let maxBps = min(max(remoteConfig.tables.clubPoolMaxBps, 0), 1000)
        if remoteConfig.tables.clubPoolEnabled && clubPoolEnabledDraft && (Int64(clubPoolCapInput) ?? 0) <= 0 {
            errorMessage = "Club Pool cap must be greater than 0 chips"
            return
        }
        saving = true
        errorMessage = nil
        var payload = settings
        payload.name = trimmedClubName
        if remoteConfig.tables.clubPoolEnabled {
            payload.defaultClubPoolBps = clubPoolEnabledDraft ? min(max(clubPoolBpsDraft, 0), maxBps) : 0
            payload.defaultClubPoolCapChips = clubPoolEnabledDraft ? (Int64(clubPoolCapInput) ?? 0) : 0
            payload.defaultClubPoolNoFlopNoDrop = clubPoolNoFlopDraft
        }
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

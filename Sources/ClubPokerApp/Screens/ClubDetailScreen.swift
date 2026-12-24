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
    var onOpenTournamentLobby: (_ tournamentId: Int64) -> Void = { _ in }
    let onClubDeleted: () -> Void
    let onBack: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var clubTables: [ClubTableSummary] = []
    @State private var clubSchedules: [ClubGameSchedule] = []
    @State private var showScheduleSheet: Bool = false
    @State private var editingSchedule: ClubGameSchedule? = nil
    @State private var rsvpBusyIds: Set<Int64> = []
    @State private var cancellingScheduleId: Int64? = nil
    @State private var pendingCancelSchedule: ClubGameSchedule? = nil
    @State private var tournamentList: TournamentListResponse = TournamentListResponse()
    @State private var tournamentsLoading: Bool = false
    @State private var showCreateTournamentSheet: Bool = false
    @State private var selectedClubTab: Int = 0 // 0 = Tables, 1 = Members, 2 = Ranks, 3 = Tournaments
    @State private var pendingMembersCount: Int = 0
    @State private var tableFilter: ClubTableListFilter = .all
    @State private var selectMode: Bool = false
    @State private var selectedTableIds: Set<Int64> = []
    @State private var activeQuickPreset: String? = nil
    @State private var refreshing: Bool = false
    @State private var statusNotice: String?
    @State private var errorMessage: String?

    private enum ClubLaunchSheetItem: Identifiable {
        case blank
        case fromSchedule(ClubGameSchedule)

        var id: String {
            switch self {
            case .blank: return "blank"
            case let .fromSchedule(s): return "schedule-\(s.id)"
            }
        }

        var schedule: ClubGameSchedule? {
            if case let .fromSchedule(s) = self { return s }
            return nil
        }
    }

    @State private var launchSheetItem: ClubLaunchSheetItem? = nil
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

            if selectedClubTab == 3 && club.isActive && remoteConfig.tournaments.enabled {
                tournamentsTabView
            } else if selectedClubTab == 2 && club.isActive {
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
                                        launchSheetItem = .blank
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

                        if club.isActive && !selectMode && (!clubSchedules.isEmpty || club.isAdminOrManager) {
                            upcomingGamesSection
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
                    await Task { await refreshClubTablesAsync() }.value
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
        .sheet(item: $launchSheetItem) { item in
            LaunchClubTableSheet(
                api: api,
                session: session,
                userPrefs: userPrefs,
                club: club,
                clubSettings: clubSettings,
                remoteConfig: remoteConfig,
                existingTodayTableNames: todayTableNames,
                initialSchedule: item.schedule,
                onDismiss: { launchSheetItem = nil },
                onCreated: { tableId, tableName in
                    launchSheetItem = nil
                    onOpenTable(tableId, tableName)
                }
            )
        }
        .sheet(isPresented: $showScheduleSheet, onDismiss: {
            editingSchedule = nil
        }) {
            CreateClubScheduleSheet(
                api: api,
                session: session,
                userPrefs: userPrefs,
                clubId: club.clubId,
                clubName: displayedClubName,
                initialSchedule: editingSchedule,
                onDismiss: {
                    showScheduleSheet = false
                    editingSchedule = nil
                },
                onCreated: { saved in
                    let wasEdit = editingSchedule != nil
                    showScheduleSheet = false
                    editingSchedule = nil
                    clubSchedules = (clubSchedules.filter { $0.id != saved.id } + [saved])
                        .sorted { $0.scheduledStartMs < $1.scheduledStartMs }
                    statusNotice = wasEdit ? "Updated \"\(saved.title)\"." : "Scheduled \"\(saved.title)\"."
                }
            )
        }
        .alert(
            "Cancel Scheduled Game?",
            isPresented: Binding(
                get: { pendingCancelSchedule != nil },
                set: { if !$0 { pendingCancelSchedule = nil } }
            ),
            presenting: pendingCancelSchedule
        ) { schedule in
            Button("Cancel Game", role: .destructive) {
                pendingCancelSchedule = nil
                cancelSchedule(schedule)
            }
            Button("Keep", role: .cancel) {
                pendingCancelSchedule = nil
            }
        } message: { schedule in
            Text("Cancel \"\(schedule.title)\"? Existing RSVPs (\(schedule.inCount) In) will be removed.")
        }
        .sheet(isPresented: $showCreateTournamentSheet) {
            CreateTournamentSheet(
                api: api,
                session: session,
                clubId: club.clubId,
                clubName: displayedClubName,
                remoteConfig: remoteConfig,
                onDismiss: { showCreateTournamentSheet = false },
                onCreated: { lobby in
                    showCreateTournamentSheet = false
                    Task { await refreshTournamentsAsync() }
                    onOpenTournamentLobby(lobby.id)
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
                    autoApproveJoinRequests: clubSettings.autoApproveJoinRequests,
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
            Button {
                Task {
                    if selectedClubTab == 3 {
                        await refreshTournamentsAsync()
                    } else {
                        await refreshClubTablesAsync()
                    }
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 32, height: 32)
            }
            .disabled(refreshing || tournamentsLoading)
            .accessibilityLabel("Refresh")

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
            if club.isActive && remoteConfig.tournaments.enabled {
                let liveMttCount = tournamentList.live.count
                workspaceTabButton(
                    title: "Tournaments",
                    badge: liveMttCount > 0 ? "\(liveMttCount)" : nil,
                    badgeColor: PokerColors.gold,
                    selected: selectedClubTab == 3
                ) {
                    selectMode = false
                    selectedTableIds.removeAll()
                    selectedClubTab = 3
                    Task { await refreshTournamentsAsync() }
                }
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
    private var upcomingGamesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                Text("Upcoming Games")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                    .textCase(.uppercase)
                if !clubSchedules.isEmpty {
                    Text("(\(clubSchedules.count))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                }
                Spacer()
                if club.isAdminOrManager {
                    Button {
                        editingSchedule = nil
                        showScheduleSheet = true
                    } label: {
                        Text("+ Schedule Game")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold.opacity(0.14), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)

            if clubSchedules.isEmpty {
                emptyCard("No upcoming games scheduled yet. Tap '+ Schedule Game' to rally your club.")
            } else {
                ForEach(clubSchedules) { schedule in
                    clubScheduleCard(schedule)
                }
            }
        }
    }

    private func clubScheduleCard(_ schedule: ClubGameSchedule) -> some View {
        let smartTime = formatSmartEventTime(
            scheduledStartMs: schedule.scheduledStartMs,
            eventTimeZoneId: schedule.timezone
        )
        let isBusy = rsvpBusyIds.contains(schedule.id) || cancellingScheduleId == schedule.id
        let isWeekly = schedule.recurrence.lowercased() == "weekly"

        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(schedule.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        if isWeekly {
                            Text("Weekly")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(PokerColors.gold.opacity(0.16), in: Capsule())
                        }
                    }
                    HStack(spacing: 5) {
                        Text(smartTime.primaryLocalLabel)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .lineLimit(1)
                        if let cd = smartTime.countdownLabel {
                            Text(cd)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(PokerColors.gold.opacity(0.16), in: Capsule())
                        }
                    }
                    if let hostNote = smartTime.hostZoneNote {
                        Text(hostNote)
                            .font(.system(size: 10.5))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                    }
                    Text("\(formatReadableVariantName(schedule.variant)) \(schedule.smallBlind)/\(schedule.bigBlind) • \(schedule.maxSeats)-max")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let code = schedule.inviteCode?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !code.isEmpty,
                   let calUrl = URL(string: "https://acekicker.app/game/\(code.uppercased())/calendar.ics") {
                    Button {
                        openURL(calUrl)
                    } label: {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 28, height: 28)
                            .background(PokerColors.gold.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add to calendar")
                }
                if let shareUrl = schedule.resolvedInviteUrl, let url = URL(string: shareUrl) {
                    ShareLink(
                        item: url,
                        message: Text("Join \"\(schedule.title)\" on Ace Kicker!\n\(smartTime.shareLabel) • \(formatReadableVariantName(schedule.variant)) \(schedule.smallBlind)/\(schedule.bigBlind) • \(schedule.inCount)/\(schedule.maxSeats) In")
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 28, height: 28)
                            .background(PokerColors.gold.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("club_schedule_share_\(schedule.id)")
                }
                if schedule.canManage || club.isAdminOrManager {
                    Button {
                        editingSchedule = schedule
                        showScheduleSheet = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 28, height: 28)
                            .background(PokerColors.gold.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .accessibilityLabel("Edit scheduled game")
                    .accessibilityIdentifier("club_schedule_edit_\(schedule.id)")

                    Button {
                        pendingCancelSchedule = schedule
                    } label: {
                        Text(cancellingScheduleId == schedule.id ? "Cancelling…" : "Cancel")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(PokerColors.crimsonFold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(PokerColors.crimsonFold.opacity(0.55), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }
            }

            HStack(spacing: 8) {
                Text("\(schedule.inCount)/\(schedule.maxSeats) In · \(schedule.maybeCount) Maybe")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PokerColors.signalGood)
                Spacer(minLength: 4)
                if schedule.canManage || club.isAdminOrManager {
                    Button {
                        launchSheetItem = .fromSchedule(schedule)
                    } label: {
                        Label("Launch Table", systemImage: "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold.opacity(0.14), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .accessibilityIdentifier("club_schedule_launch_\(schedule.id)")
                }
            }

            HStack(spacing: 8) {
                scheduleRsvpPill(
                    schedule: schedule,
                    status: "in",
                    label: "I'm In",
                    activeColor: PokerColors.emeraldAction,
                    identifier: "club_rsvp_in_\(schedule.id)",
                    disabled: isBusy
                )
                scheduleRsvpPill(
                    schedule: schedule,
                    status: "maybe",
                    label: "Maybe",
                    activeColor: PokerColors.gold,
                    identifier: "club_rsvp_maybe_\(schedule.id)",
                    disabled: isBusy
                )
                scheduleRsvpPill(
                    schedule: schedule,
                    status: "out",
                    label: "Out",
                    activeColor: PokerColors.crimsonFold,
                    identifier: "club_rsvp_out_\(schedule.id)",
                    disabled: isBusy
                )
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(PokerColors.gold.opacity(0.28), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("club_schedule_card_\(schedule.id)")
    }

    private func scheduleRsvpPill(
        schedule: ClubGameSchedule,
        status: String,
        label: String,
        activeColor: Color,
        identifier: String,
        disabled: Bool
    ) -> some View {
        let isSelected = schedule.viewerRsvp?.lowercased() == status
        return Button {
            rsvpSchedule(schedule, status: status)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                .foregroundColor(isSelected ? PokerColors.deepBg : PokerColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? activeColor : PokerColors.surfaceElevated.opacity(0.75), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? activeColor : PokerColors.surfaceElevated, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier(identifier)
    }

    private func rsvpSchedule(_ schedule: ClubGameSchedule, status: String) {
        Task {
            rsvpBusyIds.insert(schedule.id)
            defer { rsvpBusyIds.remove(schedule.id) }
            let res = await api.rsvpClubSchedule(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                scheduleId: schedule.id,
                status: status
            )
            switch res {
            case let .success(updated):
                if let idx = clubSchedules.firstIndex(where: { $0.id == updated.id }) {
                    clubSchedules[idx] = updated
                }
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to update RSVP.")
            }
        }
    }

    private func cancelSchedule(_ schedule: ClubGameSchedule) {
        Task {
            cancellingScheduleId = schedule.id
            defer { cancellingScheduleId = nil }
            let res = await api.deleteClubSchedule(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                scheduleId: schedule.id
            )
            switch res {
            case .success:
                clubSchedules.removeAll { $0.id == schedule.id }
                statusNotice = "Cancelled \"\(schedule.title)\"."
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to cancel scheduled game.")
            }
        }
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
        if let host = table.launchedByName?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty {
            metaParts.append("Host: \(host)")
        }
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
        async let schedulesTask = api.getClubSchedules(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
        let (tablesRes, settingsRes, schedulesRes) = await (tablesTask, settingsTask, schedulesTask)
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
        if case let .success(loadedSchedules) = schedulesRes {
            clubSchedules = loadedSchedules
        }
        if remoteConfig.tournaments.enabled && club.isActive {
            await refreshTournamentsAsync()
        }
        refreshing = false
    }

    private func refreshTournamentsAsync() async {
        guard remoteConfig.tournaments.enabled && club.isActive else { return }
        tournamentsLoading = true
        errorMessage = nil
        let res = await api.listClubTournaments(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: club.clubId
        )
        tournamentsLoading = false
        switch res {
        case let .success(list):
            tournamentList = list
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load tournaments")
            }
        }
    }

    @ViewBuilder
    private var tournamentsTabView: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if club.isAdminOrManager {
                    Button {
                        showCreateTournamentSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text("Host Tournament")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }

                if tournamentsLoading && !tournamentList.tournaments.isEmpty {
                    HStack {
                        Spacer()
                        Text("Syncing…")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }

                if tournamentsLoading && tournamentList.tournaments.isEmpty {
                    ProgressView()
                        .tint(PokerColors.gold)
                        .padding(.vertical, 36)
                } else if tournamentList.tournaments.isEmpty {
                    emptyCard(
                        club.isAdminOrManager
                            ? "No tournaments yet. Tap 'Host Tournament' to launch a Sit & Go or multi-table MTT."
                            : "No tournaments scheduled in this club right now."
                    )
                } else {
                    if !tournamentList.live.isEmpty {
                        tournamentSectionHeader(title: "Live Now", count: tournamentList.live.count, liveDot: true)
                        ForEach(tournamentList.live) { item in
                            tournamentCard(item)
                                .id("\(item.id)-\(item.status.rawValue)")
                        }
                    }
                    if !tournamentList.upcoming.isEmpty {
                        tournamentSectionHeader(title: "Upcoming", count: tournamentList.upcoming.count, liveDot: false)
                        ForEach(tournamentList.upcoming) { item in
                            tournamentCard(item)
                                .id("\(item.id)-\(item.status.rawValue)")
                        }
                    }
                    if !tournamentList.completed.isEmpty {
                        tournamentSectionHeader(title: "Completed", count: tournamentList.completed.count, liveDot: false)
                        ForEach(tournamentList.completed) { item in
                            tournamentCard(item)
                                .id("\(item.id)-\(item.status.rawValue)")
                        }
                    }
                }
                Spacer().frame(height: 16)
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .refreshable {
            await Task { await refreshTournamentsAsync() }.value
        }
        .onAppear {
            Task { await refreshTournamentsAsync() }
        }
    }

    private func tournamentSectionHeader(title: String, count: Int, liveDot: Bool) -> some View {
        HStack(spacing: 6) {
            if liveDot {
                Circle()
                    .fill(PokerColors.signalGood)
                    .frame(width: 7, height: 7)
            }
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(liveDot ? PokerColors.signalGood : PokerColors.textMuted)
                .textCase(.uppercase)
            Text("(\(count))")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(PokerColors.textMuted)
            Spacer()
        }
        .padding(.horizontal, 2)
        .padding(.top, 4)
    }

    private func tournamentCard(_ item: TournamentSummary) -> some View {
        let statusColor: Color = {
            switch item.status {
            case .running, .handForHand: return PokerColors.signalGood
            case .onBreak, .paused: return PokerColors.signalFair
            case .registering: return PokerColors.gold
            case .finished, .cancelled: return PokerColors.textMuted
            }
        }()

        return Button {
            onOpenTournamentLobby(item.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.status.displayLabel.uppercased())
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(statusColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(statusColor.opacity(0.16), in: Capsule())
                        .overlay(Capsule().strokeBorder(statusColor.opacity(0.45), lineWidth: 1))
                }

                HStack(spacing: 6) {
                    miniTag(formatReadableVariantName(item.variant))
                    miniTag("\(item.tableSize)-max")
                    miniTag(item.startMode.displayLabel)
                    if item.entryMode != .freezeout {
                        miniTag(item.entryMode.displayLabel, accent: PokerColors.gold)
                    }
                    if item.bountyMode != .none {
                        miniTag(item.bountyMode.displayLabel, accent: PokerColors.signalFair)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Buy-in")
                            .font(.system(size: 10))
                            .foregroundColor(PokerColors.textMuted)
                        Text("\(item.buyinChips.formatted()) chips")
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.status.isLive ? "Players" : "Entries")
                            .font(.system(size: 10))
                            .foregroundColor(PokerColors.textMuted)
                        Text(
                            item.status.isLive
                                ? "\(item.playersRemaining)/\(item.totalEntries)"
                                : "\(item.totalEntries)/\(item.maxPlayers)"
                        )
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundColor(PokerColors.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Prize Pool")
                            .font(.system(size: 10))
                            .foregroundColor(PokerColors.textMuted)
                        Text(item.prizePoolChips.formatted())
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.gold)
                    }
                    Spacer()
                    if item.status.isLive {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("Lvl \(item.currentLevel)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.signalGood)
                            Text(formatTournamentClock(item.levelRemainingMs))
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundColor(PokerColors.textPrimary)
                        }
                    } else if item.startMode == .scheduled, let startMs = item.scheduledStartMs, startMs > 0 {
                        let smart = formatSmartEventTime(scheduledStartMs: startMs, eventTimeZoneId: item.timezone)
                        Text(smart.primaryLocalLabel)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                    }
                }

                // Owner/Manager-private Club Pool badge (omitted by server for regular members)
                if club.isAdminOrManager, let pool = item.clubPoolChips, pool > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9))
                        Text("Club Pool: \(pool.formatted()) play chips")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(PokerColors.gold.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(PokerColors.gold.opacity(0.10), in: Capsule())
                }
            }
            .padding(14)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        item.status.isLive ? PokerColors.emeraldAction.opacity(0.55) : PokerColors.surfaceElevated.opacity(0.85),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func miniTag(_ text: String, accent: Color = PokerColors.textMuted) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(accent)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(PokerColors.surfaceElevated.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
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
                    Toggle("Allow Members to View Club Ledgers", isOn: $settings.showLedgerToAll)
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

                if remoteConfig.stats.enabled {
                    Section {
                        Toggle("Allow Opponent Stats HUD", isOn: $settings.allowOpponentHud)
                            .tint(PokerColors.gold)
                    } header: {
                        Text("Table Intel & Smart HUD")
                    } footer: {
                        Text("When enabled, members can view opponent VPIP/PFR and historical tendencies in Play Chips games. Private color tags and notes remain visible only to their author.")
                    }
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
    case netProfit = "Net Virtual Chips"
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

// MARK: - Create Tournament Sheet

struct CreateTournamentSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let clubId: Int64
    let clubName: String
    let remoteConfig: RemoteConfig
    let onDismiss: () -> Void
    let onCreated: (TournamentLobbyResponse) -> Void

    private enum TournamentQuickPreset: String, CaseIterable, Identifiable {
        case clubMtt = "Club MTT"
        case turboReentry = "Turbo Re-entry"
        case bountyPko = "Bounty PKO"

        var id: String { rawValue }
    }

    @State private var startMode: TournamentStartMode = .sng
    @State private var activePreset: TournamentQuickPreset? = nil
    @State private var nameSeed: Int = 0
    @State private var name: String = CreateTournamentSheet.pickPromoName(startMode: .sng, preset: nil, tableSize: 6, seed: 0)
    @State private var nameEditedByUser: Bool = false
    @State private var variant: String = "Nlh"
    @State private var scheduledDate: Date = Date().addingTimeInterval(3600)
    @State private var selectedTimezoneId: String = TimeZone.current.identifier
    @State private var showTimezonePicker: Bool = false
    @State private var didLoadClubTz: Bool = false
    @State private var tableSize: Int = 6
    @State private var multiTableSng: Bool = false
    @State private var minPlayers: Int = 2
    @State private var maxPlayers: Int = 6
    @State private var startingStackText: String = "5000"
    @State private var buyinText: String = "1000"
    @State private var blindSpeed: TournamentBlindSpeed = .regular
    @State private var bigBlindAnte: Bool = true
    @State private var blindLevels: [BlindLevel] = generateDefaultBlindSchedule(speed: .regular, startingStack: 5_000, bigBlindAnte: true)
    @State private var scheduleEdited: Bool = false
    @State private var showBlindEditor: Bool = false
    @State private var entryMode: TournamentEntryMode = .freezeout
    @State private var maxReentriesText: String = "0"
    @State private var lateRegLevelsText: String = "0"
    @State private var rebuyLevelsText: String = "4"
    @State private var rebuyChipsText: String = "10000"
    @State private var addonEnabled: Bool = true
    @State private var addonChipsText: String = "10000"
    @State private var addonCostText: String = "1000"
    @State private var bountyMode: TournamentBountyMode = .none
    @State private var bountyChipsText: String = "0"
    @State private var payoutKey: String = "Top2"
    @State private var customWeightsText: String = "5000, 3000, 2000"
    @State private var showAdvanced: Bool = false
    @State private var actionClockSecs: Int = 20
    @State private var timebankSecs: Int = 15
    @State private var timebankChips: Int = 3
    @State private var requireApproval: Bool = false
    @State private var allowGuestLink: Bool = true
    @State private var clubPoolEnabled: Bool = false
    @State private var clubPoolBps: Int = 0
    @State private var submitting: Bool = false
    @State private var errorMessage: String?

    private var maxAllowedPlayers: Int {
        max(2, remoteConfig.tournaments.maxPlayers)
    }

    private var maxTablesAllowed: Int {
        max(1, remoteConfig.tournaments.maxTablesPerTournament)
    }

    private func capForTableSize(_ sz: Int) -> Int {
        max(2, min(maxAllowedPlayers, sz * maxTablesAllowed))
    }

    private var effectiveMaxCap: Int {
        capForTableSize(tableSize)
    }

    private var effectiveMaxPlayers: Int {
        if startMode == .sng && !multiTableSng {
            return min(tableSize, effectiveMaxCap)
        }
        return min(max(2, maxPlayers), effectiveMaxCap)
    }

    private var showBounties: Bool {
        effectiveMaxPlayers > 2
    }

    private var effectiveBountyMode: TournamentBountyMode {
        showBounties ? bountyMode : .none
    }

    private var eligiblePayoutKeys: [String] {
        if effectiveMaxPlayers <= 2 { return ["WinnerTakeAll"] }
        if effectiveMaxPlayers == 3 { return ["WinnerTakeAll", "Top2", "Custom"] }
        if effectiveMaxPlayers <= 9 { return ["WinnerTakeAll", "Top2", "Top3", "Custom"] }
        return ["WinnerTakeAll", "Top2", "Top3", "Top15Pct", "Top20Pct", "Custom"]
    }

    private func defaultPayoutKey(for maxP: Int) -> String {
        if maxP <= 2 { return "WinnerTakeAll" }
        if maxP <= 6 { return "Top2" }
        if maxP <= 9 { return "Top3" }
        return "Top15Pct"
    }

    private var resolvedPayoutKey: String {
        eligiblePayoutKeys.contains(payoutKey) ? payoutKey : defaultPayoutKey(for: effectiveMaxPlayers)
    }

    private func payoutLabel(for key: String) -> String {
        switch key {
        case "WinnerTakeAll": return "Winner Take All"
        case "Top2": return "Top 2"
        case "Top3": return "Top 3"
        case "Top15Pct": return "Top 15%"
        case "Top20Pct": return "Top 20%"
        default: return "Custom"
        }
    }

    private var maxPoolBps: Int {
        min(max(0, remoteConfig.tables.clubPoolMaxBps), 1000)
    }

    private var buyinChipsVal: Int64 { Int64(buyinText) ?? 0 }
    private var startingStackVal: Int64 { Int64(startingStackText) ?? 0 }
    private var bountyChipsVal: Int64 { effectiveBountyMode == .none ? 0 : (Int64(bountyChipsText) ?? 0) }
    private var effectiveClubPoolBps: Int {
        (remoteConfig.tables.clubPoolEnabled && clubPoolEnabled) ? min(max(0, clubPoolBps), maxPoolBps) : 0
    }
    private var clubPoolPerEntry: Int64 {
        (buyinChipsVal * Int64(effectiveClubPoolBps)) / 10_000
    }
    private var prizePoolPerEntry: Int64 {
        max(0, buyinChipsVal - clubPoolPerEntry - bountyChipsVal)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let errorMessage {
                    TopMessageBannerView(
                        message: errorMessage,
                        tone: .error,
                        opaqueBackground: true,
                        onDismiss: { self.errorMessage = nil }
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                Form {
                    formatSection
                    basicsSection
                    tableAndFieldSection
                    chipsAndEntrySection
                    if showBounties {
                        bountiesSection
                    }
                    blindStructureSection
                    payoutSection
                    advancedSection
                    if remoteConfig.tables.clubPoolEnabled {
                        clubPoolSection
                    }
                    breakdownSection
                }
                .scrollContentBackground(.hidden)
            }
            .background(PokerColors.deepBg.ignoresSafeArea())
            .navigationTitle("Host Tournament")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if !nameEditedByUser {
                    name = Self.pickPromoName(startMode: startMode, preset: activePreset, tableSize: tableSize, seed: nameSeed)
                }
                maxPlayers = min(maxPlayers, effectiveMaxCap)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitting ? "Creating..." : "Create") {
                        Task { await submit() }
                    }
                    .disabled(submitting)
                    .foregroundStyle(PokerColors.gold)
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if !didLoadClubTz {
                    didLoadClubTz = true
                    if let savedTz = UserPreferencesStore().clubScheduleTimezone(clubId: clubId) {
                        selectedTimezoneId = savedTz
                    }
                }
            }
            .sheet(isPresented: $showTimezonePicker) {
                TimezonePickerSheetView(
                    selectedTimezoneId: selectedTimezoneId,
                    referenceDate: scheduledDate,
                    lastUsedClubTimezoneId: UserPreferencesStore().clubScheduleTimezone(clubId: clubId),
                    onSelect: { newId in
                        selectedTimezoneId = newId
                        showTimezonePicker = false
                    },
                    onDismiss: { showTimezonePicker = false }
                )
            }
        }
    }

    // MARK: - Form Sections

    private var formatSection: some View {
        Section {
            Picker("Format", selection: Binding(
                get: { startMode },
                set: { next in
                    guard next != startMode else { return }
                    if next == .sng {
                        applySngDefaults()
                    } else {
                        applyPreset(.clubMtt)
                    }
                }
            )) {
                Text("Sit & Go").tag(TournamentStartMode.sng)
                Text("Scheduled MTT").tag(TournamentStartMode.scheduled)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if startMode == .scheduled {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TournamentQuickPreset.allCases) { tpl in
                            let active = activePreset == tpl
                            Button {
                                applyPreset(tpl)
                            } label: {
                                Text(tpl.rawValue)
                                    .font(.system(size: 12.5, weight: active ? .bold : .semibold))
                                    .foregroundColor(active ? PokerColors.onGold : PokerColors.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(active ? PokerColors.gold : PokerColors.surfaceElevated, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            Text("Format")
        } footer: {
            Text(
                startMode == .sng
                    ? "Starts automatically when full, or anytime the Director starts with 2+ players."
                    : "Multi-table tournament starting at a scheduled date & time."
            )
        }
    }

    private var basicsSection: some View {
        Section("Basics") {
            HStack(spacing: 8) {
                TextField("Tournament Name (1–64 chars)", text: $name)
                    .foregroundStyle(PokerColors.textPrimary)
                    .onChange(of: name) { _, next in
                        nameEditedByUser = true
                        if next.count > 64 { name = String(next.prefix(64)) }
                    }
                Button {
                    nameSeed += 1
                    name = Self.pickPromoName(startMode: startMode, preset: activePreset, tableSize: tableSize, seed: nameSeed)
                    nameEditedByUser = false
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .padding(6)
                        .background(PokerColors.gold.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shuffle tournament name")
            }

            Picker("Game", selection: $variant) {
                Text("NLH").tag("Nlh")
                Text("PLO4").tag("Plo4")
            }
            .pickerStyle(.segmented)

            if startMode == .scheduled {
                let selectedTz = resolveSafeTimeZone(selectedTimezoneId)
                let startMs = Int64(scheduledDate.timeIntervalSince1970 * 1000.0)
                let previewSmart = formatSmartEventTime(scheduledStartMs: startMs, eventTimeZoneId: selectedTz.identifier, viewerTimeZone: .current)

                HStack {
                    Text("Timezone")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Button {
                        showTimezonePicker = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(friendlyTimeZoneCityLabel(selectedTz.identifier)) · \(formatShortTzAbbrev(selectedTz, at: scheduledDate))")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PokerColors.gold.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                DatePicker(
                    "Start Time",
                    selection: $scheduledDate,
                    in: Date().addingTimeInterval(60)...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, selectedTz)
                .tint(PokerColors.gold)

                if previewSmart.isCrossTimezone {
                    Text("Your time: \(previewSmart.primaryLocalLabel) (\(formatUtcOffset(.current, at: scheduledDate)))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(PokerColors.gold)
                }
                if let dstNote = detectDstTransitionNote(date: scheduledDate, timeZone: selectedTz) {
                    Text(dstNote)
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.gold.opacity(0.9))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach([("+15m", 15.0), ("+30m", 30.0), ("+1h", 60.0), ("+2h", 120.0), ("+1d", 1440.0)], id: \.0) { lbl, mins in
                            Button(lbl) {
                                scheduledDate = Date().addingTimeInterval(mins * 60.0)
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.surfaceElevated, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var tableAndFieldSection: some View {
        let sizes = startMode == .sng ? [2, 6, 8, 9] : [6, 8, 9]
        let canMultiTable = tableSize > 2 && effectiveMaxCap > tableSize

        return Section {
            Picker("Table Size", selection: Binding(
                get: { tableSize },
                set: { sz in
                    tableSize = sz
                    activePreset = nil
                    let nextCap = capForTableSize(sz)
                    if startMode == .sng {
                        if sz == 2 || nextCap <= sz { multiTableSng = false }
                        if !multiTableSng {
                            minPlayers = 2
                            let nextMax = min(sz, nextCap)
                            maxPlayers = nextMax
                            payoutKey = defaultPayoutKey(for: nextMax)
                        } else {
                            maxPlayers = min(max(2, maxPlayers), nextCap)
                            minPlayers = min(minPlayers, maxPlayers)
                        }
                        if !nameEditedByUser {
                            let short = String(clubName.prefix(18)).trimmingCharacters(in: .whitespacesAndNewlines)
                            if sz == 2 {
                                name = short.isEmpty ? "Heads-Up" : "\(short) Heads-Up"
                            } else {
                                name = short.isEmpty ? "\(sz)-Max SNG" : "\(short) \(sz)-Max SNG"
                            }
                        }
                    } else {
                        maxPlayers = min(max(2, maxPlayers), nextCap)
                        minPlayers = min(minPlayers, maxPlayers)
                    }
                }
            )) {
                ForEach(sizes, id: \.self) { sz in
                    Text("\(sz)-max").tag(sz)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if startMode == .sng && canMultiTable {
                Toggle("Multi-Table Sit & Go", isOn: Binding(
                    get: { multiTableSng },
                    set: { checked in
                        multiTableSng = checked
                        activePreset = nil
                        if checked {
                            minPlayers = 2
                            maxPlayers = min(tableSize * 2, effectiveMaxCap)
                        } else {
                            minPlayers = 2
                            maxPlayers = min(tableSize, effectiveMaxCap)
                        }
                    }
                ))
                .tint(PokerColors.gold)
            }

            if startMode == .scheduled || multiTableSng {
                Stepper("Min Players: \(minPlayers)", value: $minPlayers, in: 2...max(2, maxPlayers))
                    .onChange(of: minPlayers) { _, _ in activePreset = nil }
                Stepper("Max Players: \(maxPlayers) (max \(effectiveMaxCap))", value: $maxPlayers, in: minPlayers...effectiveMaxCap)
                    .onChange(of: maxPlayers) { _, _ in activePreset = nil }
            }
        } header: {
            Text(startMode == .sng && !multiTableSng ? "Table Size" : "Table & Field (max \(effectiveMaxCap))")
        } footer: {
            if startMode == .sng && !multiTableSng {
                Text("Single table • \(min(tableSize, effectiveMaxCap)) seats (auto-starts when full, or Director can start with 2+).")
            }
        }
    }

    private var chipsAndEntrySection: some View {
        Section(startMode == .scheduled ? "Chips & Entry" : "Stack & Buy-In (Play Chips)") {
            labeledNumericRow("Starting Stack", text: $startingStackText) {
                activePreset = nil
                if !scheduleEdited {
                    blindLevels = generateDefaultBlindSchedule(speed: blindSpeed, startingStack: max(100, startingStackVal), bigBlindAnte: bigBlindAnte)
                }
            }
            labeledNumericRow("Buy-in (Play Chips)", text: $buyinText) {
                activePreset = nil
            }

            if startMode == .scheduled {
                Picker("Entry Mode", selection: Binding(
                    get: { entryMode },
                    set: { mode in
                        entryMode = mode
                        activePreset = nil
                        if mode == .reentry {
                            if (Int(lateRegLevelsText) ?? 0) < 1 { lateRegLevelsText = "4" }
                            if (Int(maxReentriesText) ?? 0) < 1 { maxReentriesText = "2" }
                        } else if mode == .rebuyAddon {
                            if (Int(rebuyLevelsText) ?? 0) < 1 { rebuyLevelsText = "4" }
                            if (Int64(rebuyChipsText) ?? 0) <= 0 { rebuyChipsText = startingStackText.isEmpty ? "10000" : startingStackText }
                            if (Int64(addonChipsText) ?? 0) <= 0 { addonChipsText = startingStackText.isEmpty ? "10000" : startingStackText }
                            if (Int64(addonCostText) ?? 0) <= 0 { addonCostText = buyinText.isEmpty ? "1000" : buyinText }
                        }
                    }
                )) {
                    Text("Freezeout").tag(TournamentEntryMode.freezeout)
                    Text("Re-entry").tag(TournamentEntryMode.reentry)
                    Text("Rebuy+Addon").tag(TournamentEntryMode.rebuyAddon)
                }
                .pickerStyle(.segmented)

                labeledNumericRow(entryMode == .freezeout ? "Late Reg Levels (0 = off)" : "Late Reg Levels", text: $lateRegLevelsText) {
                    activePreset = nil
                }

                if entryMode == .reentry {
                    labeledNumericRow("Max Re-entries", text: $maxReentriesText) { activePreset = nil }
                } else if entryMode == .rebuyAddon {
                    labeledNumericRow("Rebuy Levels", text: $rebuyLevelsText) { activePreset = nil }
                    labeledNumericRow("Rebuy Chips", text: $rebuyChipsText)
                    Toggle("Allow Add-on", isOn: $addonEnabled)
                        .tint(PokerColors.gold)
                    if addonEnabled {
                        labeledNumericRow("Add-on Chips", text: $addonChipsText)
                        labeledNumericRow("Add-on Cost (chips)", text: $addonCostText)
                    }
                }
            }
        }
    }

    private var bountiesSection: some View {
        Section {
            Picker("Bounty Mode", selection: Binding(
                get: { bountyMode },
                set: { bm in
                    bountyMode = bm
                    activePreset = nil
                    if bm != .none && (Int64(bountyChipsText) ?? 0) <= 0 {
                        let avail = max(1, buyinChipsVal - clubPoolPerEntry)
                        bountyChipsText = String(max(1, (avail * 4) / 10))
                    }
                }
            )) {
                Text("None").tag(TournamentBountyMode.none)
                Text("Fixed KO").tag(TournamentBountyMode.fixed)
                Text("PKO").tag(TournamentBountyMode.progressive)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if bountyMode != .none {
                labeledNumericRow("Bounty per Entry (chips)", text: $bountyChipsText) { activePreset = nil }
                let maxAvail = max(0, buyinChipsVal - clubPoolPerEntry)
                let ruleText = bountyMode == .progressive
                    ? "50% locks immediately, 50% added to eliminator's bounty."
                    : "Full bounty awarded on knockout."
                Text("\(ruleText) Max \(maxAvail.formatted()) play chips.")
                    .font(.caption)
                    .foregroundColor(PokerColors.textMuted)
            }
        } header: {
            Text("Bounties")
        }
    }

    private var blindStructureSection: some View {
        let firstBb = max(1, blindLevels.first(where: { !$0.isBreak })?.bigBlind ?? 50)
        let approxBbs = max(1, max(1, startingStackVal) / firstBb)
        let levelMins: Int = {
            switch blindSpeed {
            case .deepstack: return 15
            case .regular, .custom: return 10
            case .turbo: return 5
            case .hyper: return 3
            }
        }()

        return Section {
            Picker("Speed", selection: Binding(
                get: { blindSpeed },
                set: { next in
                    blindSpeed = next
                    scheduleEdited = false
                    activePreset = nil
                    blindLevels = generateDefaultBlindSchedule(speed: next, startingStack: max(100, startingStackVal), bigBlindAnte: bigBlindAnte)
                }
            )) {
                Text("Deep").tag(TournamentBlindSpeed.deepstack)
                Text("Regular").tag(TournamentBlindSpeed.regular)
                Text("Turbo").tag(TournamentBlindSpeed.turbo)
                Text("Hyper").tag(TournamentBlindSpeed.hyper)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        } header: {
            Text("Blind Structure")
        } footer: {
            Text(scheduleEdited ? "Custom schedule • \(blindLevels.count) rows" : "~\(approxBbs) BB start • \(levelMins)m levels")
        }
    }

    private var payoutSection: some View {
        let previewScheme = parsePayoutScheme(for: resolvedPayoutKey)
        let estPool = prizePoolPerEntry * Int64(effectiveMaxPlayers)
        let splitPreview = (previewScheme != nil && estPool > 0)
            ? computePayoutPreviewChips(prizePool: estPool, totalEntries: effectiveMaxPlayers, scheme: previewScheme!)
            : []

        return Section {
            if effectiveMaxPlayers <= 2 {
                Text("Winner Take All (100% to 1st)")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
            } else {
                Picker("Prizes", selection: Binding(
                    get: { resolvedPayoutKey },
                    set: { next in
                        payoutKey = next
                        activePreset = nil
                    }
                )) {
                    ForEach(eligiblePayoutKeys, id: \.self) { key in
                        Text(payoutLabel(for: key)).tag(key)
                    }
                }
                if resolvedPayoutKey == "Custom" {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("e.g. 5000, 3000, 2000", text: $customWeightsText)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(PokerColors.textPrimary)
                        Text("Comma-separated weights in basis points (must total 10,000).")
                            .font(.caption)
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
            }
        } header: {
            Text("Chip Prize Split")
        } footer: {
            if !splitPreview.isEmpty {
                let topText = splitPreview.prefix(4).map { "#\($0.0) \($0.1.formatted())" }.joined(separator: " / ")
                let suffix = splitPreview.count > 4 ? " / …" : ""
                Text("Est. Virtual Prize Pool (\(effectiveMaxPlayers) entries): \(estPool.formatted()) • \(topText)\(suffix)")
            }
        }
    }

    private var advancedSection: some View {
        let clockSummary = actionClockSecs == 0 ? "No clock" : "\(actionClockSecs)s clock · \(timebankChips)×\(timebankSecs)s bank"
        let bbaSummary = bigBlindAnte ? "BBA on" : "BBA off"
        let approvalSummary = requireApproval ? "Approval req." : "Auto-approve"

        return Section {
            DisclosureGroup(isExpanded: $showAdvanced) {
                Toggle("Big Blind Ante (BBA)", isOn: $bigBlindAnte)
                    .tint(PokerColors.gold)
                    .onChange(of: bigBlindAnte) { _, next in
                        if scheduleEdited {
                            blindLevels = blindLevels.map { lvl in
                                var copy = lvl
                                if !copy.isBreak && copy.ante > 0 {
                                    copy.bigBlindAnte = next
                                }
                                return copy
                            }
                        } else {
                            blindLevels = generateDefaultBlindSchedule(speed: blindSpeed, startingStack: max(100, startingStackVal), bigBlindAnte: next)
                        }
                    }

                DisclosureGroup("Preview & Edit Schedule (\(blindLevels.count) rows)", isExpanded: $showBlindEditor) {
                    ForEach(blindLevels.indices, id: \.self) { idx in
                        let lvl = blindLevels[idx]
                        HStack(spacing: 8) {
                            Text(lvl.isBreak ? "BRK" : "L\(lvl.level)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(lvl.isBreak ? PokerColors.signalFair : PokerColors.gold)
                                .frame(width: 34, alignment: .leading)

                            if lvl.isBreak {
                                Text("Break")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(PokerColors.signalFair)
                            } else {
                                Text("\(lvl.smallBlind)/\(lvl.bigBlind)")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(PokerColors.textPrimary)
                                if lvl.ante > 0 {
                                    Text(lvl.bigBlindAnte ? "BBA \(lvl.ante)" : "A \(lvl.ante)")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundColor(PokerColors.textMuted)
                                }
                            }

                            Spacer()

                            Menu("\(max(1, lvl.durationSecs / 60))m") {
                                ForEach([1, 2, 3, 5, 8, 10, 12, 15, 20], id: \.self) { mins in
                                    Button("\(mins) min") {
                                        blindLevels[idx].durationSecs = Int64(mins * 60)
                                        scheduleEdited = true
                                    }
                                }
                            }
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.gold)

                            Button {
                                blindLevels.remove(at: idx)
                                scheduleEdited = true
                            } label: {
                                Image(systemName: "minus.circle")
                                    .foregroundColor(PokerColors.crimsonFold)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 12) {
                        Button("+ Break") {
                            let lastNum = blindLevels.last?.level ?? 1
                            blindLevels.append(BlindLevel(
                                level: lastNum,
                                smallBlind: 0,
                                bigBlind: 0,
                                ante: 0,
                                bigBlindAnte: false,
                                durationSecs: 300,
                                isBreak: true
                            ))
                            scheduleEdited = true
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PokerColors.signalFair)

                        if scheduleEdited {
                            Button("Reset Default") {
                                scheduleEdited = false
                                blindLevels = generateDefaultBlindSchedule(speed: blindSpeed, startingStack: max(100, startingStackVal), bigBlindAnte: bigBlindAnte)
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(PokerColors.textMuted)
                        }
                    }
                    .padding(.top, 4)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Action Clock")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.textPrimary)
                    Picker("Action Clock", selection: $actionClockSecs) {
                        Text("Off").tag(0)
                        Text("15s").tag(15)
                        Text("20s").tag(20)
                        Text("30s").tag(30)
                        Text("45s").tag(45)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                if actionClockSecs > 0 {
                    Stepper("Timebank: \(timebankSecs)s", value: $timebankSecs, in: 0...120, step: 5)
                    Stepper("Timebank Chips: \(timebankChips)", value: $timebankChips, in: 0...10)
                }

                Toggle("Require Director Approval", isOn: $requireApproval)
                    .tint(PokerColors.gold)

                VStack(alignment: .leading, spacing: 2) {
                    Toggle("Allow non-members via invite link", isOn: $allowGuestLink)
                        .tint(PokerColors.gold)
                    Text("Guests can register via link and are invited to join your club")
                        .font(.system(size: 10.5))
                        .foregroundColor(PokerColors.textMuted)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Advanced Options")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                    Text("\(clockSummary) · \(bbaSummary) · \(approvalSummary)")
                        .font(.caption)
                        .foregroundColor(PokerColors.textMuted)
                }
            }
            .tint(PokerColors.gold)
        }
    }

    private var clubPoolSection: some View {
        let bpsChoices = [250, 500, 750, 1000].filter { $0 <= maxPoolBps }
        return Section {
            Toggle("Club Pool (Play Chips)", isOn: Binding(
                get: { clubPoolEnabled },
                set: { checked in
                    clubPoolEnabled = checked
                    if checked && clubPoolBps == 0 {
                        clubPoolBps = min(500, maxPoolBps)
                    }
                }
            ))
            .tint(PokerColors.gold)

            if clubPoolEnabled && !bpsChoices.isEmpty {
                Picker("Allocation", selection: Binding(
                    get: { min(clubPoolBps, maxPoolBps) },
                    set: { clubPoolBps = $0 }
                )) {
                    ForEach(bpsChoices, id: \.self) { bps in
                        Text(bps % 100 == 0 ? "\(bps / 100)%" : String(format: "%.1f%%", Double(bps) / 100.0)).tag(bps)
                    }
                }
                .pickerStyle(.segmented)
            }
        } header: {
            Text("Club Pool (Owner & Manager Private)")
        }
    }

    private var breakdownSection: some View {
        Section {
            HStack {
                Text("Virtual Prize Pool")
                    .foregroundColor(PokerColors.textMuted)
                Spacer()
                Text(prizePoolPerEntry.formatted())
                    .fontWeight(.bold)
                    .foregroundColor(PokerColors.signalGood)
            }
            if effectiveBountyMode != .none {
                HStack {
                    Text("Bounty Share")
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Text(bountyChipsVal.formatted())
                        .fontWeight(.bold)
                        .foregroundColor(PokerColors.gold)
                }
            }
            if remoteConfig.tables.clubPoolEnabled && clubPoolEnabled && clubPoolPerEntry > 0 {
                HStack {
                    Text("Club Pool (Private)")
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Text(clubPoolPerEntry.formatted())
                        .fontWeight(.bold)
                        .foregroundColor(PokerColors.gold)
                }
            }
        } header: {
            Text("Per-Entry Breakdown (Play Chips)")
        } footer: {
            Text("Hosting meter: 1 credit / active table-hour (stops automatically as tables break).")
        }
    }

    private func labeledNumericRow(_ title: String, text: Binding<String>, onChange: (() -> Void)? = nil) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13.5))
                .foregroundColor(PokerColors.textPrimary)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(PokerColors.gold)
                .frame(width: 110)
                .onChange(of: text.wrappedValue) { _, next in
                    let digits = String(next.filter(\.isNumber).prefix(9))
                    if digits != next { text.wrappedValue = digits }
                    onChange?()
                }
        }
    }

    private func applySngDefaults() {
        activePreset = nil
        startMode = .sng
        scheduleEdited = false
        errorMessage = nil
        if !nameEditedByUser {
            name = Self.pickPromoName(startMode: .sng, preset: nil, tableSize: 6, seed: nameSeed)
        }
        tableSize = 6
        multiTableSng = false
        minPlayers = 2
        maxPlayers = min(6, capForTableSize(6))
        startingStackText = "5000"
        buyinText = "1000"
        blindSpeed = .regular
        entryMode = .freezeout
        maxReentriesText = "0"
        lateRegLevelsText = "0"
        bountyMode = .none
        bountyChipsText = "0"
        payoutKey = "Top2"
        blindLevels = generateDefaultBlindSchedule(speed: .regular, startingStack: 5_000, bigBlindAnte: bigBlindAnte)
    }

    private func applyPreset(_ tpl: TournamentQuickPreset) {
        activePreset = tpl
        startMode = .scheduled
        scheduleEdited = false
        errorMessage = nil
        switch tpl {
        case .clubMtt:
            if !nameEditedByUser { name = Self.pickPromoName(startMode: .scheduled, preset: tpl, tableSize: 9, seed: nameSeed) }
            scheduledDate = Date().addingTimeInterval(3600)
            tableSize = 9
            minPlayers = 4
            maxPlayers = min(27, capForTableSize(9))
            startingStackText = "10000"
            buyinText = "1000"
            blindSpeed = .regular
            entryMode = .freezeout
            maxReentriesText = "0"
            lateRegLevelsText = "4"
            bountyMode = .none
            bountyChipsText = "0"
            payoutKey = "Top15Pct"
        case .turboReentry:
            if !nameEditedByUser { name = Self.pickPromoName(startMode: .scheduled, preset: tpl, tableSize: 9, seed: nameSeed) }
            scheduledDate = Date().addingTimeInterval(1800)
            tableSize = 9
            minPlayers = 4
            maxPlayers = min(27, capForTableSize(9))
            startingStackText = "10000"
            buyinText = "1000"
            blindSpeed = .turbo
            entryMode = .reentry
            maxReentriesText = "2"
            lateRegLevelsText = "5"
            bountyMode = .none
            bountyChipsText = "0"
            payoutKey = "Top3"
        case .bountyPko:
            if !nameEditedByUser { name = Self.pickPromoName(startMode: .scheduled, preset: tpl, tableSize: 9, seed: nameSeed) }
            scheduledDate = Date().addingTimeInterval(3600)
            tableSize = 9
            minPlayers = 4
            maxPlayers = min(27, capForTableSize(9))
            startingStackText = "10000"
            buyinText = "1000"
            blindSpeed = .regular
            entryMode = .reentry
            maxReentriesText = "1"
            lateRegLevelsText = "4"
            bountyMode = .progressive
            bountyChipsText = "400"
            payoutKey = "Top3"
        }
        blindLevels = generateDefaultBlindSchedule(speed: blindSpeed, startingStack: max(100, Int64(startingStackText) ?? 5_000), bigBlindAnte: bigBlindAnte)
    }

    private static func pickPromoName(
        startMode: TournamentStartMode,
        preset: TournamentQuickPreset?,
        tableSize: Int,
        seed: Int
    ) -> String {
        let pool: [String]
        if startMode == .sng && tableSize == 2 {
            pool = [
                "Heads-Up Duel",
                "Ace vs Ace Showdown",
                "One-on-One Clash",
                "Pocket Rockets Duel",
            ]
        } else if startMode == .sng {
            pool = [
                "Evening Felt Sprint",
                "Velvet Table Clash",
                "Ace High Sit & Go",
                "Golden Chip Showdown",
                "Midnight Felt Express",
                "Crown Table SNG",
            ]
        } else if preset == .turboReentry {
            pool = [
                "Turbo Reload Blitz",
                "Lightning Re-Entry",
                "After Hours Turbo",
                "Velocity Felt Frenzy",
            ]
        } else if preset == .bountyPko {
            pool = [
                "Bounty Hunter Brawl",
                "Knockout Royale",
                "Headhunter Showdown",
                "PKO Takedown",
            ]
        } else {
            pool = [
                "Grand Felt Championship",
                "Club Main Event",
                "Emerald Crown Classic",
                "Spotlight Showdown",
                "Royal Flush Invitational",
            ]
        }
        let idx = abs(seed) % pool.count
        return pool[idx]
    }

    private func parsePayoutScheme(for key: String) -> TournamentPayoutScheme? {
        switch key {
        case "WinnerTakeAll": return .winnerTakeAll
        case "Top2": return .top2
        case "Top3": return .top3
        case "Top15Pct": return .top15Pct
        case "Top20Pct": return .top20Pct
        case "Custom":
            let parts = customWeightsText
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .compactMap { Int($0) }
                .filter { $0 > 0 }
            let sum = parts.reduce(0, +)
            guard !parts.isEmpty, sum == 10_000 else { return nil }
            return .custom(parts)
        default:
            return .top2
        }
    }

    private func computePayoutPreviewChips(prizePool: Int64, totalEntries: Int, scheme: TournamentPayoutScheme) -> [(Int, Int64)] {
        guard prizePool > 0, totalEntries >= 1 else { return [] }
        let weights: [Int]
        switch scheme {
        case .winnerTakeAll: weights = [10_000]
        case .top2: weights = totalEntries >= 2 ? [6_500, 3_500] : [10_000]
        case .top3:
            if totalEntries >= 3 { weights = [5_000, 3_000, 2_000] }
            else if totalEntries == 2 { weights = [6_500, 3_500] }
            else { weights = [10_000] }
        case .top15Pct, .top20Pct:
            let pct = scheme == .top15Pct ? 0.15 : 0.20
            let spots = max(1, min(totalEntries, Int(ceil(Double(totalEntries) * pct))))
            if spots == 1 { weights = [10_000] }
            else if spots == 2 { weights = [6_500, 3_500] }
            else {
                var raw = (0..<spots).map { i in max(100, Int(pow(0.72, Double(i)) * 1000.0)) }
                let total = raw.reduce(0, +)
                raw = raw.map { ($0 * 10_000) / max(1, total) }
                weights = raw
            }
        case let .custom(custom):
            weights = custom.prefix(totalEntries).map { $0 }
        }
        let weightSum = max(1, weights.reduce(0, +))
        var out: [(Int, Int64)] = []
        var used: Int64 = 0
        for (idx, w) in weights.enumerated() {
            let amt = idx == weights.count - 1
                ? max(0, prizePool - used)
                : (prizePool * Int64(w)) / Int64(weightSum)
            used += amt
            out.append((idx + 1, amt))
        }
        return out
    }

    private func submit() async {
        errorMessage = nil
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty && cleanName.count <= 64 else {
            errorMessage = "Tournament name must be 1 to 64 characters."
            return
        }
        guard startingStackVal > 0 else {
            errorMessage = "Starting stack must be greater than 0."
            return
        }
        guard buyinChipsVal > 0 else {
            errorMessage = "Buy-in must be greater than 0 play chips."
            return
        }
        let submitMin = (startMode == .sng && !multiTableSng) ? 2 : minPlayers
        let submitMax = (startMode == .sng && !multiTableSng) ? min(tableSize, effectiveMaxCap) : min(maxPlayers, effectiveMaxCap)
        let submitEntryMode: TournamentEntryMode = startMode == .sng ? .freezeout : entryMode
        let lateRegLevels: Int
        if startMode == .sng {
            lateRegLevels = 0
        } else {
            lateRegLevels = max(0, Int(lateRegLevelsText) ?? 0)
            if submitEntryMode == .reentry && lateRegLevels < 1 {
                errorMessage = "Re-entry mode requires at least 1 late registration level."
                return
            }
        }
        let maxReentries: Int
        if submitEntryMode == .reentry {
            maxReentries = Int(maxReentriesText) ?? 0
            if maxReentries < 1 {
                errorMessage = "Re-entry mode requires at least 1 max re-entry."
                return
            }
        } else {
            maxReentries = 0
        }
        let rebuyLevels = submitEntryMode == .rebuyAddon ? max(1, Int(rebuyLevelsText) ?? 4) : 0
        let rebuyChips = submitEntryMode == .rebuyAddon ? max(1, Int64(rebuyChipsText) ?? startingStackVal) : 0
        let addonChips = (submitEntryMode == .rebuyAddon && addonEnabled) ? max(0, Int64(addonChipsText) ?? 0) : 0
        let addonCost = (submitEntryMode == .rebuyAddon && addonEnabled) ? max(0, Int64(addonCostText) ?? 0) : 0
        if addonCost > 0 && addonChips == 0 {
            errorMessage = "Add-on chips must be greater than 0 when add-on cost is set."
            return
        }

        let submitBountyMode: TournamentBountyMode = submitMax > 2 ? bountyMode : .none
        let submitBountyChips = submitBountyMode != .none ? (Int64(bountyChipsText) ?? 0) : 0
        if submitBountyMode != .none && submitBountyChips <= 0 {
            errorMessage = "Bounty chips must be greater than 0 when bounty mode is enabled."
            return
        }
        if clubPoolPerEntry + submitBountyChips > buyinChipsVal {
            errorMessage = "Club Pool fee plus bounty cannot exceed buy-in chips."
            return
        }
        guard let payoutScheme = parsePayoutScheme(for: resolvedPayoutKey) else {
            errorMessage = "Custom prize weights must be positive integers summing to 10,000."
            return
        }
        let clockMs = actionClockSecs > 0 ? Int64(actionClockSecs) * 1000 : 0
        let tbMs = actionClockSecs > 0 ? Int64(min(120, max(0, timebankSecs))) * 1000 : 0
        let tbChips = actionClockSecs > 0 ? min(10, max(0, timebankChips)) : 0
        let scheduledMs: Int64? = startMode == .scheduled ? Int64(scheduledDate.timeIntervalSince1970 * 1000.0) : nil
        if startMode == .scheduled, let s = scheduledMs, s <= Int64(Date().timeIntervalSince1970 * 1000.0) {
            errorMessage = "Scheduled start time must be in the future."
            return
        }

        let cfg = TournamentConfig(
            variant: variant,
            tableSize: tableSize,
            minPlayers: submitMin,
            maxPlayers: submitMax,
            startingStack: startingStackVal,
            buyinChips: buyinChipsVal,
            startMode: startMode,
            scheduledStartMs: scheduledMs,
            timezone: startMode == .scheduled ? selectedTimezoneId : nil,
            entryMode: submitEntryMode,
            maxReentries: maxReentries,
            lateRegLevels: lateRegLevels,
            rebuyLevels: rebuyLevels,
            rebuyChips: rebuyChips,
            addonChips: addonChips,
            addonCostChips: addonCost,
            bountyMode: submitBountyMode,
            bountyChips: submitBountyChips,
            blindSpeed: scheduleEdited ? .custom : blindSpeed,
            blindLevels: (scheduleEdited || !bigBlindAnte) ? blindLevels : [],
            payoutScheme: payoutScheme,
            actionClockMs: clockMs,
            timebankInitialMs: tbMs,
            timebankMaxChips: tbChips,
            requireApproval: requireApproval,
            clubPoolEntryBps: effectiveClubPoolBps,
            allowGuestLink: allowGuestLink
        )

        submitting = true
        let res = await api.createTournament(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            request: CreateTournamentRequest(name: cleanName, config: cfg)
        )
        submitting = false
        switch res {
        case let .success(lobby):
            if startMode == .scheduled {
                UserPreferencesStore().setClubScheduleTimezone(clubId: clubId, timezoneId: selectedTimezoneId)
            }
            onCreated(lobby)
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Failed to create tournament.")
        }
    }
}

// MARK: - Tournament Lobby & Director Console

private enum TournamentLobbyTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case players = "Players"
    case tables = "Tables"
    case blinds = "Blinds"
    case payouts = "Prizes"
    var id: String { rawValue }
}

private struct TournamentSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct TournamentLobbyScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let clubId: Int64
    let clubName: String
    let tournamentId: Int64
    let isAdminOrManager: Bool
    var inviteCode: String? = nil
    var initialOpenPlayers: Bool = false
    var externalRefreshNonce: Int = 0
    var externalOpenPlayers: Bool = false
    let onOpenTable: (_ tableId: Int64, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onBack: () -> Void

    @StateObject private var lobbyWs = TournamentLobbyWebSocketClient()
    @State private var lobby: TournamentLobbyResponse?
    @State private var results: TournamentResultsResponse?
    @State private var liveHud: TournamentHudUpdatePayload?
    @State private var localRemainingMs: Int64 = 0
    @State private var selectedTab: TournamentLobbyTab = .overview
    @State private var didApplyInitialTab: Bool = false
    @State private var loading: Bool = false
    @State private var busyAction: Bool = false
    @State private var statusNotice: String?
    @State private var errorMessage: String?
    @State private var announcementBanner: String?
    @State private var showAnnounceAlert: Bool = false
    @State private var announceText: String = ""
    @State private var showBreakAlert: Bool = false
    @State private var breakMinutesText: String = "5"
    @State private var showCancelAlert: Bool = false
    @State private var removeTarget: TournamentEntryStanding?
    @Environment(\.openURL) private var openURL
    @State private var sharePayload: TournamentSharePayload?
    @State private var showClubInviteSheet: Bool = false
    @State private var joiningClub: Bool = false

    private var isDirector: Bool {
        lobby?.isDirector == true || isAdminOrManager
    }

    private var effectiveStatus: TournamentStatus {
        liveHud?.status ?? lobby?.status ?? .registering
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(PokerColors.surfaceElevated)

            if statusNotice != nil || errorMessage != nil || announcementBanner != nil {
                VStack(spacing: 6) {
                    if let ann = announcementBanner {
                        TopMessageBannerView(
                            message: "Director: \(ann)",
                            tone: .notice,
                            opaqueBackground: true,
                            onDismiss: { announcementBanner = nil }
                        )
                    }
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
                            onAction: { Task { await loadLobby() } },
                            onDismiss: { self.errorMessage = nil }
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }

            if loading && lobby == nil {
                Spacer()
                ProgressView().tint(PokerColors.gold)
                Spacer()
            } else if let lobby {
                ScrollView {
                    VStack(spacing: 12) {
                        kpiBanner(lobby)
                        primaryPlayerCta(lobby)
                        guestRecruitmentBanner(lobby)
                        let pendingCount = lobby.standings.filter { $0.status == .pending }.count
                        let showPendingAlert = lobby.isDirector && !effectiveStatus.isCompleted && pendingCount > 0
                        if isDirector && !effectiveStatus.isCompleted {
                            directorControlsBar(lobby)
                        }
                        if showPendingAlert && selectedTab != .players {
                            Button {
                                selectedTab = .players
                            } label: {
                                HStack {
                                    Text("\(pendingCount) pending registration \(pendingCount == 1 ? "request" : "requests")")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(PokerColors.signalFair)
                                    Spacer()
                                    Text("Review →")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(PokerColors.gold)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(PokerColors.signalFair.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(PokerColors.signalFair.opacity(0.55), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        tabBar(lobby)
                        tabContent(lobby)
                        Spacer().frame(height: 18)
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                }
                .refreshable {
                    await Task { await loadLobby() }.value
                }
            } else {
                Spacer()
                Text(errorMessage ?? "Unable to load tournament.")
                    .font(.system(size: 14))
                    .foregroundColor(PokerColors.textMuted)
                Spacer()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(clubId)-\(tournamentId)-\(inviteCode ?? "")") {
            if !didApplyInitialTab && initialOpenPlayers {
                selectedTab = .players
                didApplyInitialTab = true
            }
            await loadLobby()
            lobbyWs.connect(baseUrl: session.serverUrl, tournamentId: tournamentId, authJwt: session.accessToken, inviteCode: inviteCode)
        }
        .onChange(of: externalRefreshNonce) { _, newValue in
            guard newValue > 0 else { return }
            if externalOpenPlayers {
                selectedTab = .players
            }
            Task { await loadLobby() }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { break }
                if effectiveStatus == .running || effectiveStatus == .onBreak || effectiveStatus == .handForHand {
                    if localRemainingMs > 0 {
                        localRemainingMs = max(0, localRemainingMs - 1_000)
                    }
                }
            }
        }
        .onReceive(lobbyWs.eventsPublisher) { env in
            handleWsEvent(env)
        }
        .onAppear {
            if lobby != nil {
                Task { await loadLobby() }
            }
        }
        .onDisappear {
            lobbyWs.disconnect()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .sheet(isPresented: $showClubInviteSheet) {
            if let l = lobby {
                let hostName = l.clubName ?? clubName
                VStack(alignment: .leading, spacing: 16) {
                    Text("You're In! Join \(hostName)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                    Text("You're registered for \(l.name). Join \(hostName) so you never miss future games:")
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textPrimary)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Push alerts when new tournaments open", systemImage: "bell.badge.fill")
                        Label("Access private club cash tables & leaderboards", systemImage: "suit.spade.fill")
                        Label("One-tap registration next time", systemImage: "bolt.fill")
                    }
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Button {
                        Task { await requestJoinClubFromTournament() }
                    } label: {
                        Text(joiningClub ? "Sending…" : (l.clubAutoApprove ? "Join \(hostName)" : "Request to Join \(hostName)"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(joiningClub)
                    Button {
                        showClubInviteSheet = false
                        if l.status.isLive, let tid = l.myEntry?.tableId, l.myEntry?.status == .seated {
                            onOpenTable(tid, l.name)
                        }
                    } label: {
                        Text("Maybe Later")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                    }
                }
                .padding(22)
                .background(PokerColors.surfaceDark.ignoresSafeArea())
                .presentationDetents([.medium])
            }
        }
        .alert("Broadcast Announcement", isPresented: $showAnnounceAlert) {
            TextField("Message (1–160 chars)", text: $announceText)
            Button("Cancel", role: .cancel) { announceText = "" }
            Button("Send") {
                let msg = announceText.trimmingCharacters(in: .whitespacesAndNewlines)
                announceText = ""
                guard !msg.isEmpty else { return }
                Task {
                    await runDirectorAction(.announce, message: String(msg.prefix(160)))
                }
            }
        } message: {
            Text("Send a banner announcement to all active tables and observers.")
        }
        .alert("Call Break", isPresented: $showBreakAlert) {
            TextField("Duration (minutes, 1–60)", text: $breakMinutesText)
                .keyboardType(.numberPad)
            Button("Cancel", role: .cancel) {}
            Button("Start Break") {
                let mins = min(60, max(1, Int64(breakMinutesText) ?? 5))
                Task {
                    await runDirectorAction(.triggerBreak, breakDurationSecs: mins * 60)
                }
            }
        } message: {
            Text("All active tables will pause cleanly after the current hand finishes.")
        }
        .alert("Cancel Tournament?", isPresented: $showCancelAlert) {
            Button("Keep Running", role: .cancel) {}
            Button("Cancel Tournament", role: .destructive) {
                Task { await runDirectorAction(.cancel) }
            }
        } message: {
            Text("This closes all active tables and cancels the tournament.")
        }
        .alert(
            "Remove Player?",
            isPresented: Binding(
                get: { removeTarget != nil },
                set: { if !$0 { removeTarget = nil } }
            ),
            presenting: removeTarget
        ) { target in
            Button("Cancel", role: .cancel) { removeTarget = nil }
            Button("Remove", role: .destructive) {
                let uid = target.userId
                removeTarget = nil
                Task { await runDirectorAction(.removeEntry, targetUserId: uid) }
            }
        } message: { target in
            Text("Remove \(target.displayName) from this tournament?")
        }
    }

    private var headerBar: some View {
        let statusColor: Color = {
            switch effectiveStatus {
            case .running, .handForHand: return PokerColors.signalGood
            case .onBreak, .paused: return PokerColors.signalFair
            case .registering: return PokerColors.gold
            case .finished, .cancelled: return PokerColors.textMuted
            }
        }()

        return HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(lobby?.name ?? "Tournament")
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    let hostClub = lobby?.clubName ?? clubName
                    let memSuffix = (lobby?.clubMemberCount ?? 0) > 0 ? " • \(lobby?.clubMemberCount ?? 0) members" : ""
                    Text("Hosted by \(hostClub)\(memSuffix)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)
                    Text(effectiveStatus.displayLabel.uppercased())
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundColor(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(statusColor.opacity(0.16), in: Capsule())
                }
            }
            Spacer()
            if let l = lobby,
               l.status != .finished,
               l.config.startMode == .scheduled,
               let startMs = l.config.scheduledStartMs,
               startMs > 0 {
                Button {
                    if l.allowGuestLink,
                       let inviteUrl = l.inviteUrl,
                       let code = inviteUrl.split(separator: "/").last,
                       let calUrl = URL(string: "https://acekicker.app/tourney/\(code)/calendar.ics") {
                        openURL(calUrl)
                    } else {
                        let desc = "\(l.config.variant) \(l.config.tableSize)-Max • \(l.config.startingStack.formatted()) starting chips"
                        let ics = buildCalendarIcsString(
                            uid: "tourney-\(l.id)@acekicker.app",
                            title: l.name,
                            description: desc,
                            startMs: startMs,
                            durationMs: 3 * 3_600_000,
                            isWeekly: false,
                            inviteUrl: l.inviteUrl
                        )
                        let tempUrl = FileManager.default.temporaryDirectory
                            .appendingPathComponent("ace-kicker-tourney-\(l.id).ics")
                        try? ics.write(to: tempUrl, atomically: true, encoding: .utf8)
                        sharePayload = TournamentSharePayload(items: [tempUrl])
                    }
                } label: {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Add to calendar")
            }
            if let l = lobby, l.allowGuestLink, let url = l.inviteUrl, !url.isEmpty, (isDirector || l.myEntry != nil) {
                Button {
                    let hostClub = l.clubName ?? clubName
                    let variantLabel = l.config.variant.caseInsensitiveCompare("Plo4") == .orderedSame ? "PLO4" : "NLH"
                    var timeLine = ""
                    if let startMs = l.config.scheduledStartMs, startMs > 0 {
                        let smart = formatSmartEventTime(scheduledStartMs: startMs, eventTimeZoneId: l.config.timezone)
                        timeLine = "\nStarts: \(smart.shareLabel)"
                    }
                    let msg = "🃏 \(l.name)\nHosted by \(hostClub) • \(variantLabel) \(l.config.tableSize)-Max • \(l.config.startingStack.formatted()) starting chips\(timeLine)\n\nSeats are open — tap to jump in on Ace Kicker:\n\(url)"
                    sharePayload = TournamentSharePayload(items: [msg])
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
            }
            Button {
                Task { await loadLobby() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 32, height: 32)
            }
            .disabled(loading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    private func kpiBanner(_ l: TournamentLobbyResponse) -> some View {
        let lvl = liveHud?.currentLevel ?? l.currentBlinds.level
        let sb = liveHud?.smallBlind ?? l.currentBlinds.smallBlind
        let bb = liveHud?.bigBlind ?? l.currentBlinds.bigBlind
        let ante = liveHud?.ante ?? l.currentBlinds.ante
        let bba = liveHud?.bigBlindAnte ?? l.currentBlinds.bigBlindAnte
        let isBreak = liveHud?.isBreak ?? l.currentBlinds.isBreak || effectiveStatus == .onBreak
        let handForHand = liveHud?.handForHand ?? (effectiveStatus == .handForHand)
        let remPlayers = liveHud?.playersRemaining ?? l.playersRemaining
        let entries = liveHud?.totalEntries ?? l.totalEntries
        let avgStack = liveHud?.avgStack ?? l.avgStack
        let prizePool = liveHud?.prizePoolChips ?? l.prizePoolChips
        let nextSb = liveHud?.nextSmallBlind ?? l.nextBlinds?.smallBlind
        let nextBb = liveHud?.nextBigBlind ?? l.nextBlinds?.bigBlind

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(isBreak ? "BREAK" : "LEVEL \(lvl)")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundColor(isBreak ? PokerColors.signalFair : PokerColors.gold)
                        if handForHand {
                            Text("HAND-FOR-HAND")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(PokerColors.crimsonFold, in: Capsule())
                        }
                    }
                    Text(formatTournamentBlinds(smallBlind: sb, bigBlind: bb, ante: ante, bigBlindAnte: bba, isBreak: isBreak))
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundColor(PokerColors.textPrimary)
                    if let nSb = nextSb, let nBb = nextBb, nBb > 0 {
                        Text("Next: \(nSb.formatted())/\(nBb.formatted())")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
                Spacer()
                if effectiveStatus.isLive {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(effectiveStatus == .paused ? "PAUSED" : "CLOCK")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(effectiveStatus == .paused ? PokerColors.signalFair : PokerColors.textMuted)
                        Text(formatTournamentClock(localRemainingMs))
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundColor(isBreak ? PokerColors.signalFair : PokerColors.gold)
                    }
                } else if l.config.startMode == .scheduled, let startMs = l.config.scheduledStartMs, startMs > 0 {
                    let smart = formatSmartEventTime(scheduledStartMs: startMs, eventTimeZoneId: l.config.timezone)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("STARTS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PokerColors.textMuted)
                        Text(smart.primaryLocalLabel)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                        if let cd = smart.countdownLabel {
                            Text(cd)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                        }
                        if let hostNote = smart.hostZoneNote {
                            Text(hostNote)
                                .font(.system(size: 10))
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }
                }
            }

            Divider().overlay(PokerColors.surfaceElevated)

            HStack {
                kpiCell("Players", value: "\(remPlayers)/\(entries)")
                Spacer()
                kpiCell("Avg Stack", value: avgStack.formatted())
                Spacer()
                kpiCell("Prize Pool", value: prizePool.formatted(), color: PokerColors.gold)
                if l.bountyPoolChips > 0 {
                    Spacer()
                    kpiCell("Bounties", value: l.bountyPoolChips.formatted(), color: PokerColors.signalFair)
                }
            }

            // Owner/Manager-only Club Pool summary
            if isDirector, let pool = l.clubPoolChips, pool > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 10))
                    Text("Club Pool (Play Chips): \(pool.formatted())")
                        .font(.system(size: 11.5, weight: .bold))
                    if let totalBuyin = l.totalBuyinCollected, totalBuyin > 0 {
                        Text("• Collected \(totalBuyin.formatted())")
                            .font(.system(size: 11))
                    }
                    Spacer()
                }
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PokerColors.gold.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(PokerColors.gold.opacity(0.32), lineWidth: 1))
    }

    private func kpiCell(_ label: String, value: String, color: Color = PokerColors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        }
    }

    @ViewBuilder
    private func primaryPlayerCta(_ l: TournamentLobbyResponse) -> some View {
        let me = l.myEntry
        let lateClosed = liveHud?.lateRegClosed ?? l.lateRegClosed
        let activeTable = l.tables.first(where: { $0.status == .active })

        if effectiveStatus.isCompleted {
            Button {
                selectedTab = .payouts
                Task { await loadResults() }
            } label: {
                ctaPill("View Results", icon: "trophy.fill", bg: PokerColors.gold, fg: PokerColors.onGold)
            }
            .buttonStyle(.plain)
        } else if me?.status == .seated, let myTid = me?.tableId {
            let tblNum = l.tables.first(where: { $0.tableId == myTid })?.tableNumber ?? 1
            Button {
                onOpenTable(myTid, "\(l.name) • Table \(tblNum)")
            } label: {
                ctaPill("Take Seat (Table \(tblNum))", icon: "suit.spade.fill", bg: PokerColors.emeraldAction, fg: .white)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tourney_enter_table_btn")
        } else if me?.status == .pending {
            ctaPill("Pending Director Approval", icon: "hourglass", bg: PokerColors.surfaceElevated, fg: PokerColors.gold)
        } else if effectiveStatus == .registering && me?.status == .registered {
            Button {
                Task { await runPlayerAction(.unregister) }
            } label: {
                ctaPill(busyAction ? "Withdrawing…" : "Unregister", icon: "xmark.circle", bg: PokerColors.surfaceElevated, fg: PokerColors.errorTint)
            }
            .disabled(busyAction)
            .buttonStyle(.plain)
        } else if me?.canReenter == true {
            Button {
                Task { await runPlayerAction(.reenter) }
            } label: {
                ctaPill(busyAction ? "Re-entering…" : "Re-enter (\(l.config.buyinChips.formatted()) chips)", icon: "arrow.triangle.2.circlepath", bg: PokerColors.gold, fg: PokerColors.onGold)
            }
            .disabled(busyAction)
            .buttonStyle(.plain)
        } else if me == nil && (!lateClosed || effectiveStatus == .registering) {
            Button {
                Task { await runPlayerAction(.register) }
            } label: {
                let lbl = effectiveStatus == .registering ? "Register" : "Late Register"
                ctaPill(busyAction ? "Registering…" : "\(lbl) • \(l.config.buyinChips.formatted()) chips", icon: "plus.circle.fill", bg: PokerColors.gold, fg: PokerColors.onGold)
            }
            .disabled(busyAction)
            .buttonStyle(.plain)
            .accessibilityIdentifier("tourney_register_btn")
        } else if let t = activeTable {
            Button {
                onOpenTable(t.tableId, "\(l.name) • Table \(t.tableNumber)")
            } label: {
                ctaPill("Spectate Table \(t.tableNumber)", icon: "eye.fill", bg: PokerColors.surfaceElevated, fg: PokerColors.textPrimary)
            }
            .buttonStyle(.plain)
        }
    }

    private func ctaPill(_ title: String, icon: String, bg: Color, fg: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
            Text(title)
                .font(.system(size: 14.5, weight: .bold))
        }
        .foregroundColor(fg)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(bg, in: RoundedRectangle(cornerRadius: 14))
    }

    private func directorControlsBar(_ l: TournamentLobbyResponse) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                Text("DIRECTOR CONTROLS")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(PokerColors.gold)
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if effectiveStatus == .registering {
                        dirButton("Start Now", icon: "play.fill", tint: PokerColors.signalGood) {
                            Task { await runDirectorAction(.startNow) }
                        }
                    }
                    if effectiveStatus == .paused {
                        dirButton("Resume", icon: "play.circle.fill", tint: PokerColors.signalGood) {
                            Task { await runDirectorAction(.resume) }
                        }
                    } else if effectiveStatus == .running || effectiveStatus == .onBreak || effectiveStatus == .handForHand {
                        dirButton("Pause", icon: "pause.circle.fill", tint: PokerColors.signalFair) {
                            Task { await runDirectorAction(.pause) }
                        }
                        dirButton("Call Break", icon: "cup.and.saucer.fill", tint: PokerColors.gold) {
                            showBreakAlert = true
                        }
                    }
                    if !(liveHud?.lateRegClosed ?? l.lateRegClosed) && effectiveStatus != .registering {
                        dirButton("Close Late Reg", icon: "lock.fill", tint: PokerColors.textPrimary) {
                            Task { await runDirectorAction(.closeLateReg) }
                        }
                    }
                    dirButton("Announce", icon: "megaphone.fill", tint: PokerColors.gold) {
                        showAnnounceAlert = true
                    }
                    dirButton("Cancel", icon: "xmark.octagon.fill", tint: PokerColors.crimsonFold) {
                        showCancelAlert = true
                    }
                }
            }
        }
        .padding(12)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
    }

    private func dirButton(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(PokerColors.surfaceElevated, in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 1))
        }
        .disabled(busyAction)
        .buttonStyle(.plain)
    }

    private func tabBar(_ l: TournamentLobbyResponse) -> some View {
        let pendingCount = l.standings.filter { $0.status == .pending }.count
        let showPendingAlert = isDirector && !effectiveStatus.isCompleted && pendingCount > 0
        let activeTablesCount = l.tables.filter { $0.status == .active }.count
        let remainingPlayers = liveHud?.playersRemaining ?? l.playersRemaining

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TournamentLobbyTab.allCases) { tab in
                    let active = selectedTab == tab
                    let tabButton = Button {
                        selectedTab = tab
                        if tab == .payouts && results == nil {
                            Task { await loadResults() }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(tab.rawValue)
                                .font(.system(size: 12.5, weight: active ? .bold : .semibold))
                                .foregroundColor(active ? PokerColors.onGold : PokerColors.textMuted)
                            if tab == .players {
                                Text("\(remainingPlayers)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(active ? PokerColors.gold : PokerColors.textPrimary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(active ? PokerColors.onGold.opacity(0.22) : PokerColors.surfaceElevated, in: Capsule())
                                if showPendingAlert {
                                    Text("\(pendingCount) pending")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(PokerColors.crimsonFold, in: Capsule())
                                        .accessibilityIdentifier("tourney_pending_badge")
                                }
                            } else if tab == .tables && activeTablesCount > 0 {
                                Text("\(activeTablesCount)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(active ? PokerColors.gold : PokerColors.textPrimary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(active ? PokerColors.onGold.opacity(0.22) : PokerColors.surfaceElevated, in: Capsule())
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(active ? PokerColors.gold : PokerColors.surfaceDark, in: Capsule())
                        .overlay(Capsule().strokeBorder(active ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    if tab == .players {
                        tabButton.accessibilityIdentifier("tourney_players_tab")
                    } else {
                        tabButton
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tabContent(_ l: TournamentLobbyResponse) -> some View {
        switch selectedTab {
        case .overview:
            overviewTab(l)
        case .players:
            playersTab(l)
        case .tables:
            tablesTab(l)
        case .blinds:
            blindsTab(l)
        case .payouts:
            payoutsTab(l)
        }
    }

    private func overviewTab(_ l: TournamentLobbyResponse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                infoRow("Variant", value: "\(formatReadableVariantName(l.config.variant)) • \(l.config.tableSize)-max")
                infoRow("Starting Stack", value: "\(l.config.startingStack.formatted()) play chips")
                infoRow("Buy-in", value: "\(l.config.buyinChips.formatted()) play chips")
                infoRow("Format", value: "\(l.config.startMode.displayLabel) • \(l.config.entryMode.displayLabel)")
                if l.config.entryMode == .reentry {
                    infoRow("Max Re-entries", value: "\(l.config.maxReentries)")
                } else if l.config.entryMode == .rebuyAddon {
                    infoRow("Rebuy Window", value: "Levels 1–\(l.config.rebuyLevels) (\(l.config.rebuyChips.formatted()) chips)")
                    if l.config.addonChips > 0 {
                        infoRow("Add-on", value: "\(l.config.addonChips.formatted()) chips (cost \(l.config.addonCostChips.formatted()))")
                    }
                }
                infoRow("Blind Speed", value: l.config.blindSpeed.displayLabel)
                infoRow("Late Reg", value: l.lateRegClosed ? "Closed" : (l.config.lateRegLevels > 0 ? "Through Level \(l.config.lateRegLevels)" : "None"))
                if l.config.bountyMode != .none {
                    infoRow("Bounty", value: "\(l.config.bountyMode.displayLabel) (\(l.config.bountyChips.formatted()) chips)")
                }
                infoRow("Prize Structure", value: l.config.payoutScheme.displayLabel)
                infoRow("Action Clock", value: l.config.actionClockMs > 0 ? "\(l.config.actionClockMs / 1000)s (+ \(l.config.timebankMaxChips)×\(l.config.timebankInitialMs / 1000)s TB)" : "Disabled")
                infoRow("Approval Required", value: l.config.requireApproval ? "Yes" : "No")
            }
            .padding(14)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 8) {
                Text("Activity Feed")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                if l.events.isEmpty {
                    Text("No tournament events yet.")
                        .font(.system(size: 12.5))
                        .foregroundColor(PokerColors.textMuted)
                } else {
                    ForEach(l.events.prefix(30)) { ev in
                        HStack(alignment: .top, spacing: 8) {
                            Circle()
                                .fill(PokerColors.gold.opacity(0.6))
                                .frame(width: 6, height: 6)
                                .padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ev.message)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(PokerColors.textPrimary)
                                Text(Date(timeIntervalSince1970: Double(ev.createdAtMs) / 1000.0).formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 10.5))
                                    .foregroundColor(PokerColors.textMuted)
                            }
                            Spacer()
                        }
                    }
                }
            }
            .padding(14)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    @ViewBuilder
    private func playerRecruitmentBadge(_ row: TournamentEntryStanding) -> some View {
        if isDirector && row.clubMembershipStatus == "none" {
            Text("GUEST")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(PokerColors.gold.opacity(0.16), in: Capsule())
        } else if isDirector && row.clubMembershipStatus == "pending" {
            Button("Approve Club") {
                Task {
                    let r = await api.approveClubRequest(
                        serverUrl: session.serverUrl,
                        token: session.accessToken,
                        clubId: clubId,
                        targetUserId: row.userId
                    )
                    if case .success = r {
                        statusNotice = "Approved \(row.displayName) for \(lobby?.clubName ?? clubName)!"
                        await loadLobby()
                    }
                }
            }
            .font(.system(size: 9.5, weight: .bold))
            .foregroundColor(PokerColors.signalGood)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(PokerColors.signalGood.opacity(0.16), in: Capsule())
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundColor(PokerColors.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(PokerColors.textPrimary)
        }
    }

    @ViewBuilder
    private func playerStandingRow(
        idx: Int,
        row: TournamentEntryStanding,
        lobby l: TournamentLobbyResponse,
        tableNumMap: [Int64: Int]
    ) -> some View {
        let isHero = row.userId == session.userId
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(row.finishRank.map { "#\($0)" } ?? "\(idx + 1)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(row.finishRank == 1 ? PokerColors.gold : PokerColors.textMuted)
                    .frame(width: 28, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(row.displayName)
                            .font(.system(size: 13.5, weight: isHero ? .bold : .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        if isHero {
                            Text("YOU")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(PokerColors.onGold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(PokerColors.gold, in: Capsule())
                        }
                        if row.entryCount > 1 {
                            Text("E×\(row.entryCount)")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                        }
                        if row.rebuyCount > 0 {
                            Text("R×\(row.rebuyCount)")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(PokerColors.signalFair)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(row.status.displayLabel)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(row.status == .seated ? PokerColors.signalGood : (row.status == .pending ? PokerColors.gold : PokerColors.textMuted))
                        if let tid = row.tableId, let tNum = tableNumMap[tid] {
                            Text("• T\(tNum) S\((row.seatIdx ?? 0) + 1)")
                                .font(.system(size: 10.5))
                                .foregroundColor(PokerColors.textMuted)
                        }
                        if l.config.bountyMode != .none && (row.currentBountyChips > 0 || row.knockouts > 0) {
                            Text("• KO \(row.knockouts) (\(row.currentBountyChips.formatted()))")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(PokerColors.signalFair)
                        }
                        playerRecruitmentBadge(row)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    if row.status == .seated || row.status == .registered {
                        Text(row.stackChips.formatted())
                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.gold)
                    } else if row.payoutChips > 0 {
                        Text("+\(row.payoutChips.formatted())")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.signalGood)
                    }
                    if row.bountiesWonChips > 0 {
                        Text("+\(row.bountiesWonChips.formatted()) KO")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(PokerColors.signalFair)
                    }
                }
            }

            if isDirector && !effectiveStatus.isCompleted {
                HStack(spacing: 8) {
                    Spacer()
                    if row.status == .pending {
                        Button("Approve") {
                            Task { await runDirectorAction(.approveEntry, targetUserId: row.userId) }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.signalGood)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(PokerColors.signalGood.opacity(0.15), in: Capsule())

                        Button("Reject") {
                            Task { await runDirectorAction(.rejectEntry, targetUserId: row.userId) }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.errorTint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(PokerColors.crimsonFold.opacity(0.20), in: Capsule())
                    } else if row.status == .registered || row.status == .seated {
                        Button("Remove") {
                            removeTarget = row
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.errorTint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(PokerColors.crimsonFold.opacity(0.16), in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(isHero ? PokerColors.gold.opacity(0.06) : Color.clear)
    }

    private func playersTab(_ l: TournamentLobbyResponse) -> some View {
        let sorted = l.standings.sorted { a, b in
            if a.status == .pending && b.status != .pending { return true }
            if b.status == .pending && a.status != .pending { return false }
            let aActive = a.status == .seated || a.status == .registered
            let bActive = b.status == .seated || b.status == .registered
            if aActive != bActive { return aActive }
            if aActive {
                if a.stackChips != b.stackChips { return a.stackChips > b.stackChips }
            } else {
                let ar = a.finishRank ?? Int.max
                let br = b.finishRank ?? Int.max
                if ar != br { return ar < br }
            }
            return a.displayName.lowercased() < b.displayName.lowercased()
        }
        let pendingRows = l.isDirector ? sorted.filter { $0.status == .pending } : []
        let otherRows = sorted.filter { $0.status != .pending || (!l.isDirector && $0.userId == session.userId) }
        let tableNumMap = Dictionary(uniqueKeysWithValues: l.tables.map { ($0.tableId, $0.tableNumber) })

        return VStack(alignment: .leading, spacing: 0) {
            if pendingRows.isEmpty && otherRows.isEmpty {
                Text("No players registered yet.")
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
            } else {
                if l.isDirector && !pendingRows.isEmpty {
                    Text("PENDING APPROVAL (\(pendingRows.count))")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(0.7)
                        .foregroundColor(PokerColors.signalFair)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 4)

                    ForEach(Array(pendingRows.enumerated()), id: \.element.userId) { idx, row in
                        playerStandingRow(idx: idx, row: row, lobby: l, tableNumMap: tableNumMap)
                        if idx < pendingRows.count - 1 {
                            Divider().overlay(PokerColors.surfaceElevated.opacity(0.6))
                        }
                    }
                }
                if !otherRows.isEmpty {
                    if !pendingRows.isEmpty {
                        Divider().overlay(PokerColors.surfaceElevated)
                        Text("PLAYERS (\(otherRows.count))")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(0.7)
                            .foregroundColor(PokerColors.textMuted)
                            .padding(.horizontal, 12)
                            .padding(.top, 10)
                            .padding(.bottom, 4)
                    }
                    ForEach(Array(otherRows.enumerated()), id: \.element.userId) { idx, row in
                        playerStandingRow(idx: idx, row: row, lobby: l, tableNumMap: tableNumMap)
                        if idx < otherRows.count - 1 {
                            Divider().overlay(PokerColors.surfaceElevated.opacity(0.6))
                        }
                    }
                }
            }
        }
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
    }

    private func tablesTab(_ l: TournamentLobbyResponse) -> some View {
        VStack(spacing: 10) {
            if l.tables.isEmpty {
                Text("Tables will be created when the tournament starts.")
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(l.tables) { t in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(t.isFinalTable ? "Final Table" : "Table \(t.tableNumber)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(t.isFinalTable ? PokerColors.gold : PokerColors.textPrimary)
                            Text(t.status.rawValue.uppercased())
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundColor(t.status == .active ? PokerColors.signalGood : PokerColors.textMuted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background((t.status == .active ? PokerColors.signalGood : PokerColors.textMuted).opacity(0.16), in: Capsule())
                            Spacer()
                            Text("\(t.seatedCount) seated • Hand #\(t.handNumber)")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(PokerColors.textMuted)
                        }
                        HStack(spacing: 14) {
                            kpiCell("Min", value: t.minStack.formatted())
                            kpiCell("Avg", value: t.avgStack.formatted(), color: PokerColors.gold)
                            kpiCell("Max", value: t.maxStack.formatted())
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            Button {
                                onOpenTable(t.tableId, "\(l.name) • \(t.isFinalTable ? "Final Table" : "Table \(t.tableNumber)")")
                            } label: {
                                Label("Spectate", systemImage: "eye.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(PokerColors.onGold)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(PokerColors.gold, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                onOpenHandHistory(String(t.tableId), "\(l.name) • Table \(t.tableNumber)")
                            } label: {
                                Label("Hand History", systemImage: "clock.arrow.circlepath")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(PokerColors.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(t.isFinalTable ? PokerColors.gold.opacity(0.55) : PokerColors.surfaceElevated, lineWidth: 1))
                }
            }
        }
    }

    private func blindsTab(_ l: TournamentLobbyResponse) -> some View {
        let curIdx = liveHud?.currentLevelIdx ?? l.currentLevelIdx
        return VStack(spacing: 0) {
            HStack {
                Text("Lvl").frame(width: 40, alignment: .leading)
                Text("Blinds").frame(maxWidth: .infinity, alignment: .leading)
                Text("Ante").frame(width: 72, alignment: .trailing)
                Text("Time").frame(width: 52, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(PokerColors.gold)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(PokerColors.surfaceElevated)

            ForEach(Array(l.blindLevels.enumerated()), id: \.offset) { idx, lvl in
                let isCurrent = effectiveStatus.isLive && idx == curIdx
                HStack {
                    Text(lvl.isBreak ? "BRK" : "\(lvl.level)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(lvl.isBreak ? PokerColors.signalFair : (isCurrent ? PokerColors.gold : PokerColors.textMuted))
                        .frame(width: 40, alignment: .leading)
                    Text(lvl.isBreak ? "Break" : "\(lvl.smallBlind.formatted()) / \(lvl.bigBlind.formatted())")
                        .font(.system(size: 12.5, weight: isCurrent ? .bold : .medium, design: .monospaced))
                        .foregroundColor(lvl.isBreak ? PokerColors.signalFair : PokerColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(lvl.isBreak || lvl.ante == 0 ? "—" : (lvl.bigBlindAnte ? "BBA \(lvl.ante.formatted())" : lvl.ante.formatted()))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(PokerColors.textMuted)
                        .frame(width: 72, alignment: .trailing)
                    Text("\(max(1, lvl.durationSecs / 60))m")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(isCurrent ? PokerColors.gold : PokerColors.textMuted)
                        .frame(width: 52, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(isCurrent ? PokerColors.gold.opacity(0.12) : Color.clear)

                if idx < l.blindLevels.count - 1 {
                    Divider().overlay(PokerColors.surfaceElevated.opacity(0.55))
                }
            }
        }
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func payoutsTab(_ l: TournamentLobbyResponse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                HStack {
                    Text("Place").font(.system(size: 11, weight: .bold)).foregroundColor(PokerColors.gold)
                    Spacer()
                    Text("Virtual Chip Prize").font(.system(size: 11, weight: .bold)).foregroundColor(PokerColors.gold)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(PokerColors.surfaceElevated)

                if l.payouts.isEmpty {
                    Text("Prize table updates as players register.")
                        .font(.system(size: 12.5))
                        .foregroundColor(PokerColors.textMuted)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(Array(l.payouts.enumerated()), id: \.offset) { idx, amt in
                        HStack {
                            Text(formatOrdinalRank(idx + 1))
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(idx == 0 ? PokerColors.gold : PokerColors.textPrimary)
                            Spacer()
                            Text("\(amt.formatted()) chips")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(PokerColors.signalGood)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        if idx < l.payouts.count - 1 {
                            Divider().overlay(PokerColors.surfaceElevated.opacity(0.55))
                        }
                    }
                }
            }
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            if let res = results {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("Results & Export")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        Spacer()
                        Button {
                            let shareLink = lobby?.inviteUrl.flatMap { raw -> String? in
                                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                                return trimmed.isEmpty ? nil : trimmed
                            }
                            let text = formatTournamentResultsShareText(
                                res,
                                includeClubPool: false,
                                shareUrl: shareLink
                            )
                            sharePayload = TournamentSharePayload(items: [text])
                        } label: {
                            Label("Text", systemImage: "text.alignleft")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(PokerColors.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            exportResultsCsv(res)
                        } label: {
                            Label("CSV", systemImage: "doc.text")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(PokerColors.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            exportScorecardPng(res)
                        } label: {
                            Label("PNG", systemImage: "photo")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(PokerColors.onGold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(PokerColors.gold, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    TournamentScorecardCardView(results: res, includeClubPool: isDirector)
                        .accessibilityIdentifier("tourney_results_card")
                }
            }
        }
    }

    private enum PlayerLobbyAction { case register, unregister, reenter }

    private func loadLobby() async {
        loading = true
        errorMessage = nil
        let res = await api.getTournamentLobby(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            tournamentId: tournamentId,
            inviteCode: inviteCode
        )
        loading = false
        switch res {
        case let .success(loaded):
            liveHud = nil
            lobby = loaded
            localRemainingMs = loaded.levelRemainingMs
            if loaded.status.isCompleted {
                await loadResults()
            }
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load tournament.")
            }
        }
    }

    private func loadResults() async {
        let res = await api.getTournamentResults(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            tournamentId: tournamentId
        )
        if case let .success(data) = res {
            results = data
        }
    }

    private func runPlayerAction(_ action: PlayerLobbyAction) async {
        busyAction = true
        errorMessage = nil
        let res: Result<TournamentLobbyResponse, Error>
        switch action {
        case .register:
            res = await api.registerForTournament(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId, tournamentId: tournamentId, inviteCode: inviteCode)
        case .unregister:
            res = await api.unregisterFromTournament(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId, tournamentId: tournamentId)
        case .reenter:
            res = await api.reenterTournament(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId, tournamentId: tournamentId)
        }
        busyAction = false
        switch res {
        case let .success(updated):
            liveHud = nil
            lobby = updated
            localRemainingMs = updated.levelRemainingMs
            if action == .register && updated.clubMembershipStatus == "none" {
                showClubInviteSheet = true
            } else if action == .register && updated.myEntry?.status == .seated, let tid = updated.myEntry?.tableId {
                onOpenTable(tid, updated.name)
            } else if action == .reenter && updated.myEntry?.status == .seated, let tid = updated.myEntry?.tableId {
                onOpenTable(tid, updated.name)
            } else {
                statusNotice = action == .unregister ? "Registration withdrawn." : (action == .reenter ? "Re-entered tournament!" : "Registered!")
            }
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Tournament action failed.")
        }
    }

    @ViewBuilder
    private func guestRecruitmentBanner(_ l: TournamentLobbyResponse) -> some View {
        let hostName = l.clubName ?? clubName
        if l.clubMembershipStatus == "none" {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Guest Invite • Join \(hostName)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                    Text(l.myEntry != nil
                        ? "Get notified for future tournaments & club games."
                        : "Register first to join \(hostName).")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
                Spacer()
                if l.myEntry != nil {
                    Button {
                        Task { await requestJoinClubFromTournament() }
                    } label: {
                        Text(l.clubAutoApprove ? "Join" : "Request")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(PokerColors.gold, in: Capsule())
                    }
                    .disabled(joiningClub)
                }
            }
            .padding(12)
            .background(Color(hex: 0x132C24), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
        } else if l.clubMembershipStatus == "pending" {
            HStack {
                Text("Join request sent to \(hostName) — awaiting host approval.")
                    .font(.system(size: 11.5))
                    .foregroundColor(PokerColors.textMuted)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func requestJoinClubFromTournament() async {
        guard !joiningClub else { return }
        joiningClub = true
        errorMessage = nil
        let hostName = lobby?.clubName ?? clubName
        let res = await api.joinClubFromTournament(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            tournamentId: tournamentId
        )
        joiningClub = false
        switch res {
        case let .success(summary):
            showClubInviteSheet = false
            let norm = summary.status.caseInsensitiveCompare("Active") == .orderedSame ? "active" : "pending"
            lobby?.clubMembershipStatus = norm
            statusNotice = norm == "active"
                ? "Welcome to \(hostName)! You'll get alerts for future tournaments."
                : "Join request sent to \(hostName) — awaiting host approval."
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Unable to join club.")
        }
    }

    private func runDirectorAction(
        _ action: TournamentDirectorAction,
        targetUserId: Int64? = nil,
        breakDurationSecs: Int64? = nil,
        message: String? = nil
    ) async {
        busyAction = true
        errorMessage = nil
        let res = await api.performTournamentDirectorAction(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            tournamentId: tournamentId,
            action: action,
            targetUserId: targetUserId,
            breakDurationSecs: breakDurationSecs,
            message: message
        )
        busyAction = false
        switch res {
        case let .success(updated):
            liveHud = nil
            lobby = updated
            localRemainingMs = updated.levelRemainingMs
            statusNotice = "Updated (\(action.rawValue.replacingOccurrences(of: "_", with: " ")))."
            if updated.status.isCompleted {
                await loadResults()
            }
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Director action failed.")
        }
    }

    private func handleWsEvent(_ env: TournamentWsEnvelope) {
        switch env.event {
        case let .hudUpdate(hud):
            let wasPending = lobby?.myEntry?.status == .pending
            let currentPending = lobby?.standings.filter { $0.status == .pending }.count ?? 0
            let pendingChanged = (hud.pendingEntries != nil && hud.pendingEntries != currentPending) ||
                (hud.pendingEntries == nil && isDirector && hud.status == .registering)
            let rosterOrStateChanged = lobby != nil && (
                hud.totalEntries != lobby?.totalEntries ||
                    hud.playersRemaining != lobby?.playersRemaining ||
                    hud.status != lobby?.status ||
                    hud.lateRegClosed != lobby?.lateRegClosed
            )
            liveHud = hud
            localRemainingMs = hud.levelRemainingMs
            if wasPending || pendingChanged || rosterOrStateChanged {
                Task { await loadLobby() }
            }
        case let .announcement(ann):
            announcementBanner = ann.message
        case let .breakStarted(brk):
            localRemainingMs = brk.remainingMs
            Task { await loadLobby() }
        case .breakEnded, .eliminated, .tableMoved:
            Task { await loadLobby() }
        case .finished:
            Task {
                await loadLobby()
                await loadResults()
            }
        }
    }

    private func exportResultsCsv(_ res: TournamentResultsResponse) {
        let csv = formatTournamentResultsCsv(res, includeClubPool: isDirector)
        let filename = "tournament_\(res.tournamentId)_results.csv"
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try Data(csv.utf8).write(to: tempUrl, options: .atomic)
            sharePayload = TournamentSharePayload(items: [tempUrl])
        } catch {
            errorMessage = "Unable to export CSV."
        }
    }

    @MainActor
    private func exportScorecardPng(_ res: TournamentResultsResponse) {
        let cardView = TournamentScorecardCardView(results: res, includeClubPool: isDirector)
            .frame(width: 380)
            .padding(12)
            .background(PokerColors.deepBg)
        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        guard let pngData = renderer.uiImage?.pngData() else {
            errorMessage = "Unable to render scorecard PNG."
            return
        }
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent("tournament_\(res.tournamentId)_scorecard.png")
        do {
            try pngData.write(to: tempUrl, options: .atomic)
            sharePayload = TournamentSharePayload(items: [tempUrl])
        } catch {
            errorMessage = "Unable to export scorecard PNG."
        }
    }
}

private struct CreateClubScheduleSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    let clubId: Int64
    let clubName: String
    let initialSchedule: ClubGameSchedule?
    let onDismiss: () -> Void
    let onCreated: (ClubGameSchedule) -> Void

    private var isEditing: Bool { initialSchedule != nil }

    @State private var title: String
    @State private var hasEditedTitle: Bool
    @State private var variant: TableLaunchVariant
    @State private var smallBlind: Int64
    @State private var bigBlind: Int64
    @State private var customBlindsExpanded: Bool
    @State private var smallBlindText: String
    @State private var bigBlindText: String
    @State private var hasEditedBigBlind: Bool
    @State private var maxSeats: Int
    @State private var scheduledDate: Date
    @State private var selectedTimezoneId: String
    @State private var showTimezonePicker: Bool = false
    @State private var recurrence: String
    @State private var submitting: Bool = false
    @State private var errorMessage: String? = nil

    private let lastUsedClubTz: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        userPrefs: UserPreferencesStore,
        clubId: Int64,
        clubName: String,
        initialSchedule: ClubGameSchedule? = nil,
        onDismiss: @escaping () -> Void,
        onCreated: @escaping (ClubGameSchedule) -> Void
    ) {
        self.api = api
        self.session = session
        self.userPrefs = userPrefs
        self.clubId = clubId
        self.clubName = clubName
        self.initialSchedule = initialSchedule
        self.onDismiss = onDismiss
        self.onCreated = onCreated

        let saved = userPrefs.loadTableCreationDefaults()
        let savedTzId = userPrefs.clubScheduleTimezone(clubId: clubId)
        self.lastUsedClubTz = savedTzId
        let initialTzId = initialSchedule?.timezone ?? savedTzId ?? TimeZone.current.identifier
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = resolveSafeTimeZone(initialTzId)
        let initialDate: Date
        if let existing = initialSchedule, existing.scheduledStartMs > 0 {
            initialDate = Date(timeIntervalSince1970: Double(existing.scheduledStartMs) / 1000.0)
        } else {
            initialDate = defaultClubScheduleStartDate(calendar: cal)
        }
        let resolvedVariant: TableLaunchVariant
        if let existingVariant = initialSchedule?.variant {
            resolvedVariant = TableLaunchVariant.allCases.first {
                $0.rawValue.caseInsensitiveCompare(existingVariant) == .orderedSame
            } ?? saved.variant
        } else {
            resolvedVariant = saved.variant
        }
        let initialSb = max(initialSchedule?.smallBlind ?? saved.smallBlind, 1)
        let initialBb = max(initialSchedule?.bigBlind ?? saved.bigBlind, initialSb)
        let isPreset = clubScheduleBlindPresets.contains { $0.0 == initialSb && $0.1 == initialBb }
        let initialSeats: Int
        if let existingSeats = initialSchedule?.maxSeats, existingSeats >= 2 && existingSeats <= 9 {
            initialSeats = existingSeats
        } else {
            initialSeats = clubScheduleSeatOptions.contains(saved.maxSeats) ? saved.maxSeats : 9
        }

        _variant = State(initialValue: resolvedVariant)
        _smallBlind = State(initialValue: initialSb)
        _bigBlind = State(initialValue: initialBb)
        _customBlindsExpanded = State(initialValue: !isPreset)
        _smallBlindText = State(initialValue: String(initialSb))
        _bigBlindText = State(initialValue: String(initialBb))
        _hasEditedBigBlind = State(initialValue: initialBb != initialSb * 2)
        _maxSeats = State(initialValue: initialSeats)
        _scheduledDate = State(initialValue: initialDate)
        _selectedTimezoneId = State(initialValue: initialTzId)
        _recurrence = State(initialValue: initialSchedule?.recurrence.lowercased() == "weekly" ? "weekly" : "once")
        _hasEditedTitle = State(initialValue: initialSchedule != nil)
        _title = State(initialValue: initialSchedule?.title ?? formatAutoScheduleTitle(date: initialDate, variant: resolvedVariant.rawValue, calendar: cal))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(clubName) • Play Chips RSVPs (No Cash Value)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.gold)

                    // Game Title
                    let suggestedTitle = formatAutoScheduleTitle(date: scheduledDate, variant: variant.rawValue)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Game Title")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        HStack(spacing: 8) {
                            TextField(
                                suggestedTitle,
                                text: Binding(
                                    get: { title },
                                    set: { next in
                                        hasEditedTitle = true
                                        title = String(next.prefix(80))
                                        errorMessage = nil
                                    }
                                )
                            )
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textPrimary)
                            if !title.isEmpty {
                                Button {
                                    hasEditedTitle = true
                                    title = ""
                                    errorMessage = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(PokerColors.textMuted)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear game title")
                            }
                        }
                        .padding(11)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                    }

                    // Variant chips
                    HStack(spacing: 8) {
                        ForEach(TableLaunchVariant.allCases, id: \.self) { v in
                            chipButton(title: v.label, selected: variant == v) {
                                variant = v
                                if !hasEditedTitle {
                                    title = formatAutoScheduleTitle(date: scheduledDate, variant: v.rawValue)
                                }
                                errorMessage = nil
                            }
                        }
                    }

                    // Seats chips
                    HStack(spacing: 8) {
                        Text("Seats:")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        ForEach(clubScheduleSeatOptions, id: \.self) { seats in
                            chipButton(title: "\(seats)-Max", selected: maxSeats == seats) {
                                maxSeats = seats
                                errorMessage = nil
                            }
                        }
                    }

                    // Blinds presets + collapsible custom SB/BB
                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Blinds:")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach(clubScheduleBlindPresets, id: \.1) { sb, bb in
                                    chipButton(
                                        title: "\(sb)/\(bb)",
                                        selected: !customBlindsExpanded && smallBlind == sb && bigBlind == bb
                                    ) {
                                        customBlindsExpanded = false
                                        smallBlind = sb
                                        bigBlind = bb
                                        smallBlindText = String(sb)
                                        bigBlindText = String(bb)
                                        hasEditedBigBlind = false
                                        errorMessage = nil
                                    }
                                }
                                let isCustomSelected = customBlindsExpanded || !clubScheduleBlindPresets.contains { $0.0 == smallBlind && $0.1 == bigBlind }
                                chipButton(title: "Custom", selected: isCustomSelected) {
                                    customBlindsExpanded.toggle()
                                    if customBlindsExpanded {
                                        smallBlindText = String(smallBlind)
                                        bigBlindText = String(bigBlind)
                                        hasEditedBigBlind = bigBlind != smallBlind * 2
                                    }
                                    errorMessage = nil
                                }
                            }
                        }
                        if customBlindsExpanded {
                            HStack(spacing: 10) {
                                numericBlindField(title: "Small Blind", text: $smallBlindText) { newValue in
                                    if let sb = Int64(newValue), sb > 0 {
                                        smallBlind = sb
                                        if !hasEditedBigBlind {
                                            let autoBb = sb * 2
                                            bigBlind = autoBb
                                            bigBlindText = String(autoBb)
                                        }
                                    }
                                }
                                numericBlindField(title: "Big Blind", text: $bigBlindText) { newValue in
                                    hasEditedBigBlind = true
                                    if let bb = Int64(newValue), bb > 0 {
                                        bigBlind = bb
                                    }
                                }
                            }
                        }
                    }

                    // Start Time quick chips + Timezone pill + DatePicker
                    let selectedTz = resolveSafeTimeZone(selectedTimezoneId)
                    let tzCal: Calendar = {
                        var c = Calendar(identifier: .gregorian)
                        c.timeZone = selectedTz
                        return c
                    }()
                    let quickTimes = buildScheduleQuickTimeOptions(calendar: tzCal)
                    let previewSmart = formatSmartEventTime(
                        scheduledStartMs: Int64(scheduledDate.timeIntervalSince1970 * 1000.0),
                        eventTimeZoneId: selectedTz.identifier,
                        viewerTimeZone: .current
                    )
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Start Time")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            Spacer()
                            Button {
                                dismissKeyboard()
                                showTimezonePicker = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "globe")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("\(friendlyTimeZoneCityLabel(selectedTz.identifier)) · \(formatShortTzAbbrev(selectedTz, at: scheduledDate))")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(PokerColors.gold.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(quickTimes) { option in
                                    let isSelected = abs(scheduledDate.timeIntervalSince(option.date)) < 60
                                    chipButton(title: option.label, selected: isSelected) {
                                        scheduledDate = option.date
                                        if !hasEditedTitle {
                                            title = formatAutoScheduleTitle(date: option.date, variant: variant.rawValue, calendar: tzCal)
                                        }
                                        errorMessage = nil
                                    }
                                }
                            }
                        }
                        DatePicker(
                            "Start Time",
                            selection: $scheduledDate,
                            in: Date()...,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .environment(\.timeZone, selectedTz)
                        .datePickerStyle(.compact)
                        .tint(PokerColors.gold)
                        .padding(11)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                        .onChange(of: scheduledDate) { _, newDate in
                            if !hasEditedTitle {
                                title = formatAutoScheduleTitle(date: newDate, variant: variant.rawValue, calendar: tzCal)
                            }
                            errorMessage = nil
                        }
                        if previewSmart.isCrossTimezone {
                            Text("Your time: \(previewSmart.primaryLocalLabel) (\(formatUtcOffset(.current, at: scheduledDate)))")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(PokerColors.gold)
                        }
                        if let dstNote = detectDstTransitionNote(date: scheduledDate, timeZone: selectedTz, isWeekly: recurrence == "weekly") {
                            Text(dstNote)
                                .font(.system(size: 11))
                                .foregroundColor(PokerColors.gold.opacity(0.9))
                        }
                    }

                    // Repeat
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("Repeat:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            chipButton(title: "Once", selected: recurrence == "once") {
                                recurrence = "once"
                            }
                            chipButton(title: "Weekly", selected: recurrence == "weekly") {
                                recurrence = "weekly"
                            }
                        }
                        if recurrence == "weekly" {
                            Text("Rolls forward weekly after each session")
                                .font(.system(size: 11))
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.errorTint)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.crimsonFold.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        submit()
                    } label: {
                        HStack {
                            if submitting { ProgressView().tint(PokerColors.onGold) }
                            Text(submitting ? (isEditing ? "Saving…" : "Scheduling…") : (isEditing ? "Save Changes" : "Schedule Game"))
                                .font(.system(size: 15, weight: .bold))
                        }
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(submitting)
                    .accessibilityIdentifier("club_schedule_submit_btn")
                }
                .padding(20)
                .dismissKeyboardOnTap()
            }
            .scrollDismissesKeyboard(.immediately)
            .keyboardDoneToolbar()
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle(isEditing ? "Edit Scheduled Game" : "Schedule Game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !submitting { onDismiss() }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(submitting)
        .sheet(isPresented: $showTimezonePicker) {
            TimezonePickerSheetView(
                selectedTimezoneId: selectedTimezoneId,
                referenceDate: scheduledDate,
                lastUsedClubTimezoneId: lastUsedClubTz,
                onSelect: { newId in
                    selectedTimezoneId = newId
                    showTimezonePicker = false
                    if !hasEditedTitle {
                        var cal = Calendar(identifier: .gregorian)
                        cal.timeZone = resolveSafeTimeZone(newId)
                        title = formatAutoScheduleTitle(date: scheduledDate, variant: variant.rawValue, calendar: cal)
                    }
                },
                onDismiss: { showTimezonePicker = false }
            )
        }
    }

    private func chipButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            dismissKeyboard()
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? PokerColors.gold : PokerColors.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func numericBlindField(
        title: String,
        text: Binding<String>,
        onSanitizedChange: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PokerColors.textMuted)
            TextField(title, text: text)
                .keyboardType(.numberPad)
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .padding(11)
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                )
                .onChange(of: text.wrappedValue) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(6))
                    if digits != newValue {
                        text.wrappedValue = digits
                    }
                    onSanitizedChange(digits)
                    errorMessage = nil
                }
        }
        .frame(maxWidth: .infinity)
    }

    private func submit() {
        dismissKeyboard()
        let resolvedSb: Int64? = customBlindsExpanded ? Int64(smallBlindText) : smallBlind
        let resolvedBb: Int64? = customBlindsExpanded ? Int64(bigBlindText) : bigBlind
        let startMs = Int64(scheduledDate.timeIntervalSince1970 * 1000.0)
        if let err = validateClubScheduleInput(
            title: title,
            smallBlind: resolvedSb,
            bigBlind: resolvedBb,
            maxSeats: maxSeats,
            scheduledStartMs: startMs
        ) {
            errorMessage = err
            return
        }
        guard let sb = resolvedSb, let bb = resolvedBb else { return }
        submitting = true
        errorMessage = nil
        let req = CreateClubScheduleRequest(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            variant: variant.rawValue,
            smallBlind: sb,
            bigBlind: bb,
            maxSeats: maxSeats,
            scheduledStartMs: startMs,
            recurrence: recurrence,
            timezone: selectedTimezoneId
        )
        Task {
            let res: Result<ClubGameSchedule, Error>
            if let existing = initialSchedule {
                res = await api.updateClubSchedule(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: clubId,
                    scheduleId: existing.id,
                    request: req
                )
            } else {
                res = await api.createClubSchedule(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: clubId,
                    request: req
                )
            }
            submitting = false
            switch res {
            case let .success(saved):
                userPrefs.setClubScheduleTimezone(clubId: clubId, timezoneId: selectedTimezoneId)
                onCreated(saved)
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: isEditing ? "Failed to update scheduled game." : "Failed to schedule game.")
            }
        }
    }
}

private struct TimezonePickerSheetView: View {
    let selectedTimezoneId: String
    let referenceDate: Date
    let lastUsedClubTimezoneId: String?
    let onSelect: (String) -> Void
    let onDismiss: () -> Void

    @State private var searchText: String = ""

    private var quickOptions: [(option: PokerTimeZoneOption, badge: String?)] {
        var list: [(PokerTimeZoneOption, String?)] = []
        var seen = Set<String>()
        let deviceId = TimeZone.current.identifier
        list.append((PokerTimeZoneOption(id: deviceId, cityLabel: friendlyTimeZoneCityLabel(deviceId), regionHint: deviceId), "Device"))
        seen.insert(deviceId.lowercased())
        if let clubTz = lastUsedClubTimezoneId, !clubTz.isEmpty, !seen.contains(clubTz.lowercased()) {
            list.append((PokerTimeZoneOption(id: clubTz, cityLabel: friendlyTimeZoneCityLabel(clubTz), regionHint: clubTz), "Club last"))
            seen.insert(clubTz.lowercased())
        }
        for opt in curatedPokerTimeZones where !seen.contains(opt.id.lowercased()) {
            list.append((opt, nil))
            seen.insert(opt.id.lowercased())
        }
        return list
    }

    private var filteredAll: [PokerTimeZoneOption] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return TimeZone.knownTimeZoneIdentifiers
            .filter { id in
                let tz = resolveSafeTimeZone(id)
                return id.lowercased().contains(q)
                    || friendlyTimeZoneCityLabel(id).lowercased().contains(q)
                    || timeZoneSearchKeywords(id).contains(q)
                    || formatShortTzAbbrev(tz, at: referenceDate).lowercased().contains(q)
                    || formatUtcOffset(tz, at: referenceDate).lowercased().contains(q)
            }
            .prefix(40)
            .map { id in
                PokerTimeZoneOption(id: id, cityLabel: friendlyTimeZoneCityLabel(id), regionHint: id)
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section("Suggested") {
                        ForEach(quickOptions, id: \.option.id) { item in
                            tzRow(item.option, badge: item.badge)
                        }
                    }
                } else if filteredAll.isEmpty {
                    Text("No matching timezones")
                        .foregroundColor(PokerColors.textMuted)
                } else {
                    Section("Matches") {
                        ForEach(filteredAll) { opt in
                            tzRow(opt, badge: nil)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "Search country, city, IST, UTC+5")
            .navigationTitle("Select Timezone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tzRow(_ opt: PokerTimeZoneOption, badge: String?) -> some View {
        let tz = resolveSafeTimeZone(opt.id)
        let isSelected = opt.id.caseInsensitiveCompare(selectedTimezoneId) == .orderedSame
        let clockFmt = DateFormatter()
        clockFmt.timeZone = tz
        clockFmt.dateFormat = "h:mm a"
        let clockNow = clockFmt.string(from: Date())
        let offset = formatUtcOffset(tz, at: referenceDate)
        return Button {
            onSelect(opt.id)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(opt.cityLabel)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(PokerColors.gold.opacity(0.16), in: Capsule())
                        }
                    }
                    Text("\(opt.id) · \(offset)")
                        .font(.system(size: 11.5))
                        .foregroundColor(PokerColors.textMuted)
                }
                Spacer()
                Text(clockNow)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundColor(PokerColors.textMuted)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

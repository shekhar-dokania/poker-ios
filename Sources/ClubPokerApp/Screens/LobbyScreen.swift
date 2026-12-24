import ClubPokerCore
import SwiftUI
import UIKit

struct LobbyScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    let recentCodes: [String]
    let recentTables: [RecentTableEntry]
    var unreadNotificationsCount: Int = 0
    var lobbyNotice: String? = nil
    var onDismissLobbyNotice: () -> Void = {}
    var onOpenNotifications: () -> Void = {}
    let onProfileUpdated: (String, String?) -> Void
    let onSaveProfile: (String, String?) async -> Result<UserProfileUpdateResult, Error>
    var onCheckDisplayName: ((String) async -> Result<DisplayNameCheckResponse, Error>)? = nil
    let onOpenTable: (_ tableIdOrCode: String, _ roomCode: String?, _ tableName: String?, _ numericTableId: Int64?) -> Void
    let onOpenClubs: () -> Void
    var onSelectClub: (ClubSummary) -> Void = { _ in }
    var onOpenTournament: (_ clubId: Int64, _ clubName: String, _ tournamentId: Int64, _ inviteCode: String?) -> Void = { _, _, _, _ in }
    let onOpenBilling: () -> Void
    let onOpenGrievance: () -> Void
    var onOpenStats: () -> Void = {}
    var onOpenSavedHands: () -> Void = {}
    var onOpenHandReplay: (_ handId: Int64) -> Void = { _ in }
    var remoteConfig: RemoteConfig = .default
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    var onTableClosed: (_ tableId: Int64) -> Void = { _ in }
    let onSwitchServer: (_ targetServerUrl: String) -> Void
    let onSignOut: () -> Void
    let onDeleteAccount: () async -> Result<Void, Error>

    @State private var walletCenti: Int64?
    @State private var myClubs: [ClubSummary] = []
    @State private var activeTables: [ActiveTableView] = []
    @State private var terminatedTables: [TerminatedTableView] = []
    @State private var showTerminatedTab: Bool = false
    @State private var showAccountMenu: Bool = false
    @State private var showFairDealGuide: Bool = false
    @State private var joinCode: String = ""
    @State private var joinError: String?
    @State private var joining: Bool = false
    @State private var showCreateSheet: Bool = false
    @State private var showQuickSeatSheet: Bool = false
    @State private var quickSeatVariant: String = "NLH"
    @State private var quickSeatMaxSeats: Int = 9
    @State private var didSyncQuickSeatDefaults: Bool = false
    @State private var launchingQuickSeat: Bool = false
    @State private var quickSeatLookupActive: Bool = false
    @State private var quickSeatLookupDurationMs: Int = 4_500
    @State private var quickSeatLaunchTask: Task<Void, Never>? = nil
    @State private var showJoinSheet: Bool = false
    @State private var showSwitchServerSheet: Bool = false
    @State private var nameTapCount: Int = 0
    @State private var lastNameTapAt: Date = .distantPast
    @State private var showAvatarPicker: Bool = false
    @State private var statusError: String?
    @State private var infoNotice: String?
    @State private var refreshing: Bool = false
    @State private var hasLoadedLobby: Bool = false
    @State private var terminateTarget: ActiveTableView?
    @State private var terminating: Bool = false
    @State private var clubNameById: [Int64: String] = [:]
    @State private var myTournaments: [MyTournamentItem] = []
    @State private var showAllTournaments: Bool = false
    @State private var showAllTables: Bool = false
    @State private var savedHands: [HandHistorySummary] = []
    @State private var myStats: MyStatsResponse? = nil

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            if (infoNotice ?? lobbyNotice) != nil || statusError != nil {
                VStack(spacing: 6) {
                    if let activeNotice = infoNotice ?? lobbyNotice {
                        TopMessageBannerView(
                            message: activeNotice,
                            tone: .notice,
                            onDismiss: {
                                infoNotice = nil
                                onDismissLobbyNotice()
                            }
                        )
                    }
                    if let statusError {
                        let isBillingErr = statusError.localizedCaseInsensitiveContains("credit") ||
                            statusError.localizedCaseInsensitiveContains("wallet")
                        TopMessageBannerView(
                            message: statusError,
                            tone: .error,
                            actionLabel: isBillingErr ? "Top Up" : nil,
                            actionStylePill: isBillingErr,
                            onAction: isBillingErr ? {
                                self.statusError = nil
                                onOpenBilling()
                            } : nil,
                            onDismiss: { self.statusError = nil }
                        )
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                LazyVStack(spacing: 14) {
                    if hasLoadedLobby && myClubs.isEmpty && activeTables.isEmpty {
                        quickSeatHeroCard
                    }
                    tablesSectionHeader
                    tableTabsHeader
                    tablesListSection
                    primaryActionRow
                    if !myTournaments.isEmpty {
                        myTournamentsSection
                    }
                    myClubsSection
                    if remoteConfig.stats.enabled {
                        myStatsSection
                    }
                    savedHandsSection

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .refreshable {
                await refreshLobbyAsync()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(session.userId)|\(session.serverUrl)") {
            await refreshLobbyAsync()
        }
        .onAppear {
            if !didSyncQuickSeatDefaults {
                didSyncQuickSeatDefaults = true
                let defaultSeats = remoteConfig.quickSeat.defaultMaxSeats
                if [2, 6, 9].contains(defaultSeats) {
                    quickSeatMaxSeats = defaultSeats
                }
            }
            if !hasLoadedLobby && myClubs.isEmpty {
                let cached = SessionStore().savedClubs(serverUrl: session.serverUrl)
                if !cached.isEmpty {
                    myClubs = cached
                    clubNameById = Dictionary(cached.map { ($0.clubId, $0.name) }, uniquingKeysWith: { first, _ in first })
                }
            }
            Task { await refreshLobbyAsync() }
        }
        .onChange(of: remoteConfig.quickSeat.defaultMaxSeats) { _, next in
            if [2, 6, 9].contains(next) {
                quickSeatMaxSeats = next
            }
        }
        .sheet(isPresented: $showAccountMenu) {
            LobbyAccountMenuSheet(
                displayName: session.displayName,
                walletLabel: formatLobbyWalletLabel(walletCenti),
                onOpenWallet: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenBilling() }
                },
                onOpenMyStats: remoteConfig.stats.enabled ? {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenStats() }
                } : nil,
                onOpenSavedHands: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenSavedHands() }
                },
                onOpenProfile: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { showAvatarPicker = true }
                },
                onOpenFairDeal: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { showFairDealGuide = true }
                },
                onOpenSupport: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenGrievance() }
                },
                onSignOut: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onSignOut() }
                },
                onDismiss: { showAccountMenu = false }
            )
            .presentationDetents([.height(remoteConfig.stats.enabled ? 544 : 480), .medium])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showFairDealGuide) {
            FairDealSecuritySheetView(
                liveContext: nil,
                onDismiss: { showFairDealGuide = false }
            )
        }
        .sheet(isPresented: $showAvatarPicker) {
            PokerAvatarPickerSheet(
                currentAvatarId: session.avatarId,
                displayName: session.displayName,
                onSave: { nextName, chosenAvatar in
                    await onSaveProfile(nextName, chosenAvatar)
                },
                onCheckDisplayName: onCheckDisplayName,
                onDeleteAccount: {
                    await onDeleteAccount()
                },
                onDismiss: { showAvatarPicker = false }
            )
        }
        .sheet(isPresented: $showQuickSeatSheet) {
            quickSeatSheetView
                .presentationDetents([.height(activeTables.contains(where: { $0.isQuickSeat }) ? 420 : 335)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateStandaloneTableSheet(
                api: api,
                session: session,
                userPrefs: userPrefs,
                hostableClubs: myClubs.filter { $0.isActive && ($0.isAdminOrManager || $0.allowMembersToHost) },
                onDismiss: { showCreateSheet = false },
                onCreated: { created, name in
                    showCreateSheet = false
                    let idOrCode = created.roomCode.isEmpty ? String(created.tableId) : created.roomCode
                    let rc = created.roomCode.isEmpty ? nil : created.roomCode
                    onOpenTable(idOrCode, rc, name, created.tableId)
                }
            )
        }
        .sheet(isPresented: $showJoinSheet) {
            joinByCodeSheet
        }
        #if DEBUG || CLUBPOKER_SANDBOX_BUILD
        .sheet(isPresented: $showSwitchServerSheet) {
            ServerEnvironmentPickerView(
                title: ServerEnvironment.allowsFullServerPicker ? "Switch Server" : "Switch Environment",
                subtitle: "Switching servers signs you out so you can re-authenticate on the selected server.",
                confirmLabel: "Switch & Sign Out",
                initialServerUrl: session.serverUrl,
                restrictedToSandboxAndProd: !ServerEnvironment.allowsFullServerPicker,
                onConfirm: { targetUrl in
                    showSwitchServerSheet = false
                    onSwitchServer(targetUrl)
                },
                onDismiss: { showSwitchServerSheet = false }
            )
        }
        #endif
        .alert(
            terminateTarget?.isQuickSeat == true ? "Leave Quick Seat Table?" : "End Table?",
            isPresented: Binding(
                get: { terminateTarget != nil },
                set: { presented in
                    if !presented && !terminating {
                        terminateTarget = nil
                    }
                }
            ),
            presenting: terminateTarget
        ) { target in
            Button("Cancel", role: .cancel) {
                terminateTarget = nil
            }
            Button(
                target.isQuickSeat
                    ? (terminating ? "Leaving…" : "Leave")
                    : (terminating ? "Ending…" : "End Table"),
                role: .destructive
            ) {
                terminateTable(target)
            }
            .disabled(terminating)
        } message: { target in
            if target.isQuickSeat {
                Text("Leave your seat at \"\(target.tableName)\"?")
            } else {
                Text("If a hand is currently in progress, \"\(target.tableName)\" will finish the hand first and then close and settle all stacks to the ledger. Otherwise it will close immediately. Ledger and hand history are kept.")
            }
        }
        .overlay {
            if quickSeatLookupActive {
                QuickSeatLookupView(
                    variant: quickSeatVariant,
                    maxSeats: quickSeatMaxSeats,
                    durationMs: quickSeatLookupDurationMs,
                    onCancel: {
                        quickSeatLaunchTask?.cancel()
                        quickSeatLaunchTask = nil
                        withAnimation(.easeOut(duration: 0.2)) {
                            quickSeatLookupActive = false
                        }
                        launchingQuickSeat = false
                    }
                )
                .transition(.opacity)
                .zIndex(100)
            }
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Button {
                showAvatarPicker = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    PokerAvatarBadge(
                        avatarId: session.avatarId,
                        displayName: session.displayName,
                        size: 38,
                        borderColor: PokerColors.gold,
                        borderWidth: 1.5,
                        bgFallback: PokerColors.feltCenter,
                        initialColor: PokerColors.gold
                    )
                    ZStack {
                        Circle()
                            .fill(PokerColors.gold)
                            .frame(width: 15, height: 15)
                            .overlay(
                                Circle()
                                    .strokeBorder(PokerColors.surfaceDark, lineWidth: 1)
                            )
                        Image(systemName: "pencil")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(formatPlayerDisplayName(session.displayName))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                    #if CLUBPOKER_SANDBOX_BUILD
                    .onTapGesture {
                        let now = Date()
                        if now.timeIntervalSince(lastNameTapAt) > 2.0 {
                            nameTapCount = 1
                        } else {
                            nameTapCount += 1
                        }
                        lastNameTapAt = now
                        if nameTapCount >= 5 {
                            nameTapCount = 0
                            showSwitchServerSheet = true
                        }
                    }
                    #endif
                Button(action: onOpenBilling) {
                    Text(formatLobbyWalletLabel(walletCenti))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 6)

            #if DEBUG
            ActiveServerPill(serverUrl: session.serverUrl) {
                showSwitchServerSheet = true
            }
            #elseif CLUBPOKER_SANDBOX_BUILD
            if ServerEnvironment.presetFor(session.serverUrl) == .fly {
                ProdWarningPill {
                    showSwitchServerSheet = true
                }
            }
            #endif

            NotificationBellButtonView(
                unreadCount: unreadNotificationsCount,
                action: onOpenNotifications
            )

            Button {
                showAccountMenu = true
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Account Menu")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    private var myStatsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .overlay(PokerColors.surfaceElevated.opacity(0.75))
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(PokerColors.gold.opacity(0.14))
                            .frame(width: 30, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                            )
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                    }
                    Text("Stats")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.2)
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                Button(action: onOpenStats) {
                    HStack(spacing: 2) {
                        Text("Open")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PokerColors.gold.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lobby_stats_open_btn")
            }
            Button(action: onOpenStats) {
                if let st = myStats, st.handsDealt > 0 {
                    HStack(spacing: 8) {
                        lobbyStatKpi(label: "HANDS", value: "\(st.handsDealt)", valueColor: PokerColors.textPrimary)
                        lobbyStatKpi(
                            label: "VPIP",
                            value: String(format: "%.0f%%", st.basics.vpip),
                            valueColor: PokerColors.textPrimary
                        )
                        lobbyStatKpi(
                            label: "PFR",
                            value: String(format: "%.0f%%", st.basics.pfr),
                            valueColor: PokerColors.textPrimary
                        )
                        let bb = st.basics.bbPer100
                        let bbText = String(format: "%@%.1f", bb > 0.05 ? "+" : "", bb)
                        let bbColor: Color = bb > 0.05 ? PokerColors.signalGood : (bb < -0.05 ? PokerColors.signalPoor : PokerColors.textPrimary)
                        lobbyStatKpi(label: "BB/100", value: bbText, valueColor: bbColor)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                } else {
                    HStack(spacing: 12) {
                        Text(myStats == nil ? "Loading VPIP, PFR & BB/100…" : "Play hands to unlock VPIP, PFR & BB/100")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.textMuted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lobby_stats_card")
        }
        .padding(.top, 4)
    }

    private func lobbyStatKpi(label: String, value: String, valueColor: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.5)
                .foregroundColor(PokerColors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 10))
    }

    private var savedHandsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .overlay(PokerColors.surfaceElevated.opacity(0.75))
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(PokerColors.gold.opacity(0.14))
                            .frame(width: 30, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                            )
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                    }
                    Text("Saved Hands")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.2)
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                Button(action: onOpenSavedHands) {
                    HStack(spacing: 2) {
                        Text(savedHands.count > 3 ? "Show All (\(savedHands.count))" : "Open")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PokerColors.gold.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lobby_saved_hands_open_btn")
            }
            if savedHands.isEmpty {
                Button(action: onOpenSavedHands) {
                    Text("No saved hands yet. Bookmark hands during replay to revisit them here.")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lobby_saved_hands_card")
            } else {
                VStack(spacing: 8) {
                    ForEach(savedHands.prefix(3), id: \.handId) { hand in
                        lobbySavedHandRow(hand)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func lobbySavedHandRow(_ hand: HandHistorySummary) -> some View {
        let trimmedTable = hand.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let num = hand.handNumber > 0 ? hand.handNumber : hand.handId
        let title = trimmedTable.isEmpty ? "Hand #\(num)" : trimmedTable
        var parts: [String] = []
        var prefix = ""
        if !hand.variant.isEmpty { prefix += hand.variant.uppercased() }
        if hand.smallBlind > 0 && hand.bigBlind > 0 {
            prefix += (prefix.isEmpty ? "" : " ") + "\(hand.smallBlind)/\(hand.bigBlind)"
        }
        if !prefix.isEmpty { parts.append(prefix) }
        if hand.totalPot > 0 { parts.append("Pot \(hand.totalPot.formatted())") }
        let club = hand.clubName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !club.isEmpty { parts.append(club) }
        let subtitle = parts.joined(separator: " • ")

        return Button {
            onOpenHandReplay(hand.handId)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if let delta = hand.viewerNetDelta {
                    let deltaText = delta > 0 ? "+\(delta.formatted())" : delta.formatted()
                    let deltaColor: Color = delta > 0 ? PokerColors.signalGood : (delta < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
                    Text(deltaText)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(deltaColor)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var savedHandsCard: some View {
        Button(action: onOpenSavedHands) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bookmarked Replays")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Text("Saved hands across all your clubs • up to 50")
                        .font(.system(size: 11.5))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(PokerColors.textMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("lobby_saved_hands_card")
    }

    private var myClubsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .overlay(PokerColors.surfaceElevated.opacity(0.75))
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(PokerColors.gold.opacity(0.14))
                            .frame(width: 30, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                            )
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                    }
                    Text("Clubs")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.2)
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                Button(action: onOpenClubs) {
                    HStack(spacing: 3) {
                        Text(myClubs.isEmpty ? "Create / Join" : "Manage / Join")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PokerColors.gold.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            if myClubs.isEmpty {
                Button(action: onOpenClubs) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 20))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 40, height: 40)
                            .background(PokerColors.goldSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Create or Join a Club")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(PokerColors.textPrimary)
                            Text("Host private club games with persistent ledgers")
                                .font(.system(size: 11.5))
                                .foregroundColor(PokerColors.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                    }
                    .padding(12)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            } else {
                let sortedClubs = myClubs.sorted { a, b in
                    let aLive = activeTables.filter { $0.clubId == a.clubId }.count
                    let bLive = activeTables.filter { $0.clubId == b.clubId }.count
                    if aLive != bLive { return aLive > bLive }
                    if a.isActive != b.isActive { return a.isActive && !b.isActive }
                    return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
                }
                if sortedClubs.count <= 2 {
                    HStack(spacing: 10) {
                        ForEach(sortedClubs, id: \.clubId) { club in
                            clubCardView(club, fixedWidth: nil)
                        }
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(sortedClubs.prefix(6)), id: \.clubId) { club in
                                clubCardView(club, fixedWidth: 176)
                            }
                            if sortedClubs.count > 6 {
                                Button(action: onOpenClubs) {
                                    VStack(spacing: 6) {
                                        Image(systemName: "arrow.right.circle.fill")
                                            .font(.system(size: 18))
                                            .foregroundColor(PokerColors.gold)
                                        Text("See All (\(sortedClubs.count))")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(PokerColors.gold)
                                    }
                                    .frame(width: 112, height: 74)
                                    .background(PokerColors.surfaceDark)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14)
                                            .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var myTournamentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
                .overlay(PokerColors.surfaceElevated.opacity(0.75))
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(PokerColors.gold.opacity(0.14))
                        .frame(width: 30, height: 30)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                        )
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                }
                Text("Tournaments")
                    .font(.system(size: 18, weight: .bold))
                    .tracking(-0.2)
                    .foregroundColor(PokerColors.textPrimary)
                Spacer()
                if myTournaments.count > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllTournaments.toggle()
                        }
                    } label: {
                        Text(showAllTournaments ? "Show Less" : "Show All (\(myTournaments.count))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold.opacity(0.12), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lobby_tournaments_toggle")
                }
            }
            VStack(spacing: 8) {
                ForEach(showAllTournaments ? myTournaments : Array(myTournaments.prefix(3))) { mt in
                    Button {
                        onOpenTournament(
                            mt.clubId,
                            mt.clubName,
                            mt.tournamentId,
                            mt.inviteCode.isEmpty ? nil : mt.inviteCode
                        )
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mt.name)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(PokerColors.textPrimary)
                                    .lineLimit(1)
                                let guestSuffix = mt.clubMembershipStatus == "active" ? "" : " • Guest"
                                Text("\(mt.clubName) • \(mt.status.displayLabel)\(guestSuffix)")
                                    .font(.system(size: 11))
                                    .foregroundColor(PokerColors.gold)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text((mt.myStatus == .seated && mt.tableId != nil) ? "Play →" : "Open →")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color(hex: 0x10261F), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
                .overlay(PokerColors.surfaceElevated.opacity(0.75))
                .padding(.top, 4)
        }
    }

    private func clubCardView(_ club: ClubSummary, fixedWidth: CGFloat?) -> some View {
        let liveCount = activeTables.filter { $0.clubId == club.clubId }.count
        let initial = String(club.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
        return Button {
            if club.isActive {
                onSelectClub(club)
            } else {
                onOpenClubs()
            }
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(initial.isEmpty ? "C" : initial)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 28, height: 28)
                        .background(PokerColors.feltCenter)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                        )
                    Text(club.name)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.textMuted)
                }
                HStack(spacing: 6) {
                    Text(club.isPending ? "Pending" : (club.role.isEmpty ? "Member" : club.role))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(club.isPending ? PokerColors.signalFair : PokerColors.gold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(club.isPending ? PokerColors.signalFair.opacity(0.16) : PokerColors.goldSoft)
                        .clipShape(Capsule())
                    if liveCount > 0 {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(PokerColors.signalGood)
                                .frame(width: 6, height: 6)
                            Text("\(liveCount) live")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(PokerColors.signalGood)
                        }
                    } else {
                        Text("Idle")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(12)
            .frame(maxWidth: fixedWidth ?? .infinity, alignment: .leading)
            .frame(width: fixedWidth)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        liveCount > 0 ? PokerColors.emeraldAction.opacity(0.55) : PokerColors.surfaceElevated,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var tablesSectionHeader: some View {
        let displayedTableCount = showTerminatedTab ? terminatedTables.count : activeTables.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(PokerColors.gold.opacity(0.14))
                            .frame(width: 30, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                            )
                        PokerTableIcon()
                            .frame(width: 20, height: 14)
                    }
                    Text("Tables")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.2)
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                if displayedTableCount > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllTables.toggle()
                        }
                    } label: {
                        Text(showAllTables ? "Show Less" : "Show All (\(displayedTableCount))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold.opacity(0.12), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lobby_tables_toggle")
                }
            }
        }
        .padding(.top, 4)
    }

    private var quickSeatHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Quick Seat")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundColor(PokerColors.textPrimary)
                Text("Jump straight into a 10/20 table — no invite needed")
                    .font(.system(size: 12.5))
                    .foregroundColor(PokerColors.gold)
            }
            quickSeatSelectors
            Button {
                launchQuickSeat()
            } label: {
                Text(launchingQuickSeat ? "Seating you…" : "Play Now")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(PokerColors.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(PokerColors.gold)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(launchingQuickSeat)
        }
        .padding(16)
        .background(PokerColors.feltCenter)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1.5)
        )
    }

    private var quickSeatSheetView: some View {
        let existingQuickSeat = activeTables.first(where: { $0.isQuickSeat })
        return VStack(alignment: .leading, spacing: 14) {
            SheetHeaderBar(
                title: "Quick Seat",
                doneDisabled: launchingQuickSeat
            ) {
                showQuickSeatSheet = false
            }
            if let existing = existingQuickSeat {
                Button {
                    showQuickSeatSheet = false
                    onOpenTable(String(existing.tableId), nil, existing.tableName, existing.tableId)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("Resume \(existing.tableName)")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(PokerColors.emeraldAction)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(launchingQuickSeat)
                Text("Or switch to another table (leaves current)")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            } else {
                Text("Jump straight into a 10/20 table — no invite needed")
                    .font(.system(size: 12.5))
                    .foregroundColor(PokerColors.textMuted)
            }
            quickSeatSelectors
            Button {
                launchQuickSeat(forceSwitch: true)
            } label: {
                Text(launchingQuickSeat ? "Seating you…" : "Play Now")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(PokerColors.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(PokerColors.gold)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(launchingQuickSeat)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PokerColors.surfaceDark.ignoresSafeArea())
    }

    private var quickSeatSelectors: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(["NLH", "PLO4", "ROE"], id: \.self) { v in
                    let selected = quickSeatVariant == v
                    Button {
                        quickSeatVariant = v
                    } label: {
                        Text(v)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? PokerColors.gold : PokerColors.deepBg)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(selected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                ForEach([(6, "6-Max"), (9, "9-Max"), (2, "Heads-Up")], id: \.0) { option in
                    let selected = quickSeatMaxSeats == option.0
                    Button {
                        quickSeatMaxSeats = option.0
                    } label: {
                        Text(option.1)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(selected ? .white : PokerColors.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? PokerColors.emeraldAction : PokerColors.deepBg)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(selected ? PokerColors.emeraldAction : PokerColors.surfaceElevated, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 4) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                Text("HUD: Club tables only")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(PokerColors.textMuted)
        }
    }

    private func launchQuickSeat(forceSwitch: Bool = false) {
        guard !launchingQuickSeat else { return }
        if !forceSwitch, let existing = activeTables.first(where: { $0.isQuickSeat }) {
            showQuickSeatSheet = false
            onOpenTable(String(existing.tableId), nil, existing.tableName, existing.tableId)
            return
        }
        launchingQuickSeat = true
        statusError = nil
        infoNotice = nil
        onDismissLobbyNotice()
        showQuickSeatSheet = false
        let minLookup = max(0, min(15_000, remoteConfig.quickSeat.lookupMinMs))
        let maxLookup = max(minLookup, min(15_000, remoteConfig.quickSeat.lookupMaxMs))
        let durationMs = maxLookup > minLookup ? Int.random(in: minLookup...maxLookup) : minLookup
        quickSeatLookupDurationMs = durationMs
        withAnimation(.easeOut(duration: 0.22)) {
            quickSeatLookupActive = true
        }
        let variant = quickSeatVariant
        let maxSeats = quickSeatMaxSeats
        let task = Task {
            let startedAt = Date()
            let res = await api.launchQuickSeatTable(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                variant: variant,
                maxSeats: maxSeats
            )
            if case .success = res {
                let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000.0)
                let remainingMs = max(0, durationMs - elapsedMs)
                if remainingMs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(remainingMs) * 1_000_000)
                }
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                quickSeatLaunchTask = nil
                launchingQuickSeat = false
                withAnimation(.easeOut(duration: 0.18)) {
                    quickSeatLookupActive = false
                }
                switch res {
                case let .success(created):
                    onOpenTable(String(created.tableId), nil, created.tableName, created.tableId)
                case let .failure(err):
                    if !isBenignCancellationError(err) {
                        statusError = err.userFriendlyMessage(fallback: "Unable to open Quick Seat table")
                    }
                }
            }
        }
        quickSeatLaunchTask = task
    }

    private var primaryActionRow: some View {
        HStack(spacing: 8) {
            Button {
                showCreateSheet = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                    Text("Host Table")
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundColor(PokerColors.onGold)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(PokerColors.gold)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)

            Button {
                joinError = nil
                let clip = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   (5...8).contains(clip.count),
                   clip.allSatisfy({ $0.isLetter || $0.isNumber })
                {
                    joinCode = clip.uppercased()
                }
                showJoinSheet = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Join Code")
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundColor(PokerColors.signalGood)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(PokerColors.emeraldAction, lineWidth: 1.5)
                )
            }
            .buttonStyle(.plain)

            Button {
                if let existing = activeTables.first(where: { $0.isQuickSeat }) {
                    onOpenTable(String(existing.tableId), nil, existing.tableName, existing.tableId)
                } else {
                    showQuickSeatSheet = true
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text("Quick Seat")
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(PokerColors.emeraldAction)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lobby_quick_seat_btn")
        }
    }

    @ViewBuilder
    private var recentTablesSection: some View {
        let visibleRecent = recentTables.filter { entry in
            isTableLive(entry) || entry.tableId != nil
        }
        if !visibleRecent.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent Tables")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)

                ForEach(Array(visibleRecent.prefix(5)), id: \.tableIdOrCode) { entry in
                    let liveTable = activeTables.first { table in
                        (entry.tableId != nil && table.tableId == entry.tableId) ||
                            (table.roomCode?.caseInsensitiveCompare(entry.tableIdOrCode) == .orderedSame) ||
                            String(table.tableId) == entry.tableIdOrCode
                    }
                    let termTable = liveTable == nil ? terminatedTables.first { table in
                        (entry.tableId != nil && table.tableId == entry.tableId) ||
                            (table.roomCode?.caseInsensitiveCompare(entry.tableIdOrCode) == .orderedSame) ||
                            String(table.tableId) == entry.tableIdOrCode
                    } : nil
                    let live = liveTable != nil
                    let displayName = liveTable?.tableName ?? termTable?.tableName ?? sanitizeDisplayTableName(entry.label)
                    let clubName: String? = {
                        if let name = liveTable?.clubName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                            return name
                        }
                        if let name = termTable?.clubName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                            return name
                        }
                        if let cid = liveTable?.clubId ?? termTable?.clubId {
                            return clubNameById[cid]
                        }
                        return nil
                    }()
                    let subtitleText: String = {
                        if live {
                            return clubName.map { "Live • \($0)" } ?? "Live"
                        }
                        return clubName.map { "Ended • \($0)" } ?? "Ended • History only"
                    }()
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(displayName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(PokerColors.textPrimary)
                                .lineLimit(1)
                            Text(subtitleText)
                                .font(.system(size: 11))
                                .foregroundColor(live ? PokerColors.signalGood : PokerColors.textMuted)
                        }
                        Spacer()
                        Button {
                            let target = entry.tableId.map(String.init) ?? entry.tableIdOrCode
                            onOpenHandHistory(target, displayName)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 12))
                                Text("Hands")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                        }
                        if live {
                            Button {
                                let isRoomCode = entry.tableIdOrCode.count == 6 &&
                                    entry.tableIdOrCode.allSatisfy { $0.isLetter || $0.isNumber }
                                onOpenTable(
                                    entry.tableIdOrCode,
                                    isRoomCode ? entry.tableIdOrCode : nil,
                                    displayName,
                                    entry.tableId
                                )
                            } label: {
                                Text("Rejoin")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(PokerColors.emeraldAction)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private var tableTabsHeader: some View {
        HStack {
            HStack(spacing: 8) {
                tabChip(
                    title: "Live (\(activeTables.count))",
                    selected: !showTerminatedTab,
                    action: {
                        showTerminatedTab = false
                        showAllTables = false
                    }
                )
                tabChip(
                    title: "History (\(terminatedTables.count))",
                    selected: showTerminatedTab,
                    action: {
                        showTerminatedTab = true
                        showAllTables = false
                    }
                )
            }
            Spacer()
            if refreshing {
                Text("Syncing...")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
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
    private var tablesListSection: some View {
        if showTerminatedTab {
            if terminatedTables.isEmpty {
                emptyCard("No terminated tables yet.")
            } else {
                let visibleTerminated = showAllTables ? terminatedTables : Array(terminatedTables.prefix(3))
                ForEach(visibleTerminated, id: \.tableId) { table in
                    terminatedTableRow(table)
                }
            }
        } else if activeTables.isEmpty {
            emptyCard("No active tables yet. Tap 'Host Table' below to start a game.")
        } else {
            let visibleActive = showAllTables ? activeTables : Array(activeTables.prefix(3))
            ForEach(visibleActive, id: \.tableId) { table in
                activeTableRow(table)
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

    private func activeTableRow(_ table: ActiveTableView) -> some View {
        let openTable = {
            onOpenTable(
                table.roomCode ?? String(table.tableId),
                table.roomCode,
                table.tableName,
                table.tableId
            )
        }
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if table.tournamentId != nil {
                        HStack(spacing: 6) {
                            Text("TOURNAMENT")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundColor(PokerColors.onGold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(PokerColors.gold, in: Capsule())
                            let tTitle = table.tournamentName?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let clubTitle = table.clubName?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let label = (tTitle?.isEmpty == false)
                                ? tTitle!
                                : ((clubTitle?.isEmpty == false) ? clubTitle! : "Tournament")
                            Text(label)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .lineLimit(1)
                        }
                    } else if let clubId = table.clubId {
                        let cleanClub = table.clubName?.trimmingCharacters(in: .whitespacesAndNewlines)
                        let clubLabel = (cleanClub?.isEmpty == false) ? cleanClub! : (clubNameById[clubId] ?? "Club")
                        Text(clubLabel)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .lineLimit(1)
                    } else if table.isQuickSeat {
                        Text("Quick Seat")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .lineLimit(1)
                    } else {
                        Text("Private Table")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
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
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if table.tournamentId != nil {
                    Text("\(table.variant.uppercased()) • Blinds \(table.smallBlind)/\(table.bigBlind)")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Button {
                        openTable()
                    } label: {
                        Text("Play")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play Tournament Table")
                } else {
                    let hostSuffix: String = {
                        if table.isQuickSeat { return "" }
                        guard let host = table.launchedByName?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty else {
                            return ""
                        }
                        return " • Host: \(host)"
                    }()
                    Text("\(table.variant.uppercased()) • \(table.smallBlind)/\(table.bigBlind) • Buy-in \(table.minBuyin.formatted())–\(table.maxBuyin.formatted())\(hostSuffix)")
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
                            Text(table.isQuickSeat ? "Leave" : "End")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PokerColors.errorTint)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .strokeBorder(PokerColors.crimsonFold.opacity(0.75), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(table.isQuickSeat ? "Leave Quick Seat Table" : "End Table")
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
        .contentShape(Rectangle())
        .onTapGesture {
            openTable()
        }
    }

    private func terminatedTableRow(_ table: TerminatedTableView) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                onOpenTableLedger(String(table.tableId), table.tableName)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        if let clubId = table.clubId {
                            let cleanClub = table.clubName?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let clubLabel = (cleanClub?.isEmpty == false) ? cleanClub! : (clubNameById[clubId] ?? "Club")
                            Text(clubLabel)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .lineLimit(1)
                        } else {
                            Text("Private Table")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                        }
                        Spacer()
                        Text("Ended")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PokerColors.surfaceElevated.opacity(0.55))
                            .clipShape(Capsule())
                    }
                    Text(table.tableName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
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

    private var joinByCodeSheet: some View {
        let liveRecentCodes = recentCodes.filter { code in
            activeTables.anySatisfy { ($0.roomCode ?? "").caseInsensitiveCompare(code) == .orderedSame }
        }
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Paste table link or code", text: $joinCode)
                    .accessibilityIdentifier("lobby_join_code_input")
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 16, design: .monospaced))
                    .foregroundColor(PokerColors.textPrimary)
                    .padding(12)
                    .background(PokerColors.deepBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(
                                joinError != nil ? PokerColors.crimsonFold : PokerColors.surfaceElevated,
                                lineWidth: 1
                            )
                    )
                    .onChange(of: joinCode) { _, newValue in
                        let sanitized = LobbyInputValidator.sanitizeRoomOrTableId(newValue)
                        if sanitized != newValue {
                            joinCode = sanitized
                        }
                        joinError = nil
                    }

                if let joinError {
                    Text(joinError)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.errorTint)
                }

                if !liveRecentCodes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(liveRecentCodes.prefix(4)), id: \.self) { code in
                                Button {
                                    joinCode = code
                                    tryJoinRoomCode(code)
                                } label: {
                                    Text(code)
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(PokerColors.gold)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(PokerColors.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                }

                Spacer()

                Button {
                    tryJoinRoomCode(joinCode)
                } label: {
                    HStack {
                        if joining {
                            ProgressView().tint(.white)
                        } else {
                            Text("Join Table")
                                .font(.system(size: 15, weight: .bold))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? PokerColors.emeraldAction.opacity(0.4)
                            : PokerColors.emeraldAction
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityIdentifier("lobby_join_btn")
                .disabled(joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || joining)
            }
            .padding(20)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Join Table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !joining { showJoinSheet = false }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .presentationDetents([.height(280), .medium])
        .interactiveDismissDisabled(joining)
    }

    private func isTableLive(_ entry: RecentTableEntry) -> Bool {
        activeTables.contains { table in
            (entry.tableId != nil && table.tableId == entry.tableId) ||
                (table.roomCode?.caseInsensitiveCompare(entry.tableIdOrCode) == .orderedSame) ||
                String(table.tableId) == entry.tableIdOrCode
        }
    }

    private func refreshLobbyAsync() async {
        refreshing = true
        statusError = nil

        async let walletTask = api.getWalletCentiCredits(baseUrl: session.serverUrl, authJwt: session.accessToken)
        async let profileTask = api.getMyProfile(baseUrl: session.serverUrl, authJwt: session.accessToken)
        async let activeTask = api.listActiveTables(baseUrl: session.serverUrl, authJwt: session.accessToken)
        async let termTask = api.listTerminatedTables(baseUrl: session.serverUrl, authJwt: session.accessToken)
        let myTourneyRes = await api.getMyTournaments(serverUrl: session.serverUrl, token: session.accessToken)
        if case let .success(list) = myTourneyRes {
            myTournaments = list
        }

        async let clubsTask = api.listClubs(serverUrl: session.serverUrl, token: session.accessToken)
        async let savedHandsTask = api.listBookmarkedHands(serverUrl: session.serverUrl, token: session.accessToken)
        let (walletRes, profileRes, activeRes, termRes, clubsRes, savedHandsRes) = await (walletTask, profileTask, activeTask, termTask, clubsTask, savedHandsTask)
        if remoteConfig.stats.enabled {
            let statsRes = await api.getMyStats(serverUrl: session.serverUrl, token: session.accessToken)
            if case let .success(st) = statsRes {
                myStats = st
            }
        }
        if Task.isCancelled {
            refreshing = false
            return
        }
        if case let .success(resp) = savedHandsRes {
            savedHands = resp.hands
        }

        if case let .success(cents) = walletRes {
            walletCenti = cents
        }
        if case let .success(profile) = profileRes {
            let cleanName = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let nameChanged = !cleanName.isEmpty && cleanName != session.displayName
            let avatarChanged = profile.avatarId != session.avatarId
            if nameChanged || avatarChanged {
                onProfileUpdated(cleanName.isEmpty ? session.displayName : cleanName, profile.avatarId)
            }
        }
        switch activeRes {
        case let .success(list):
            activeTables = list
        case let .failure(err):
            if !isBenignCancellationError(err) {
                statusError = err.userFriendlyMessage(fallback: "Unable to refresh tables")
            }
        }
        if case let .success(termList) = termRes {
            terminatedTables = termList
        }
        if case let .success(clubList) = clubsRes {
            SessionStore().replaceSavedClubs(clubList, serverUrl: session.serverUrl)
            myClubs = clubList
            clubNameById = Dictionary(clubList.map { ($0.clubId, $0.name) }, uniquingKeysWith: { first, _ in first })
        } else {
            let savedClubs = SessionStore().savedClubs(serverUrl: session.serverUrl)
            myClubs = savedClubs
            clubNameById = Dictionary(savedClubs.map { ($0.clubId, $0.name) }, uniquingKeysWith: { first, _ in first })
        }
        hasLoadedLobby = true
        refreshing = false
    }

    private func tryJoinRoomCode(_ rawCode: String) {
        switch LobbyInputValidator.validateRoomOrTableId(rawCode) {
        case let .failure(err):
            joinError = err.userFriendlyMessage(fallback: "Enter a table link or code")
        case let .success(code):
            Task {
                joining = true
                joinError = nil
                let res = await api.getTableView(serverUrl: session.serverUrl, token: session.accessToken, tableIdOrCode: code)
                joining = false
                switch res {
                case let .success(detail):
                    showJoinSheet = false
                    let idOrCode = (detail.roomCode?.isEmpty == false) ? detail.roomCode! : String(detail.tableId)
                    onOpenTable(idOrCode, detail.roomCode, detail.tableName, detail.tableId)
                case let .failure(err):
                    let msg = err.localizedDescription
                    if msg.contains("404") || msg.localizedCaseInsensitiveContains("not_found") {
                        joinError = "Table '\(code)' was not found or has closed."
                    } else if msg.contains("403") || msg.localizedCaseInsensitiveContains("forbidden") {
                        joinError = "You do not have access to table '\(code)'."
                    } else {
                        joinError = msg.isEmpty ? "Unable to join '\(code)'" : msg
                    }
                }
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
                if resp.terminated || target.isQuickSeat {
                    onTableClosed(target.tableId)
                } else {
                    statusError = "\"\(target.tableName)\" will end once the current hand finishes."
                }
                await refreshLobbyAsync()
            case let .failure(err):
                if !isBenignCancellationError(err) {
                    let msg = err.localizedDescription
                    let isNotFound = msg.contains("404") ||
                        msg.localizedCaseInsensitiveContains("not_found") ||
                        msg.localizedCaseInsensitiveContains("table not found")
                    if isNotFound {
                        onTableClosed(target.tableId)
                        statusError = nil
                        infoNotice = "This table has already ended."
                        await refreshLobbyAsync()
                    } else {
                        statusError = msg.isEmpty ? "Failed to terminate table" : msg
                    }
                }
            }
        }
    }
}

private extension Array {
    func anySatisfy(_ predicate: (Element) -> Bool) -> Bool {
        contains(where: predicate)
    }
}

private struct CreateStandaloneTableSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    let hostableClubs: [ClubSummary]
    let onDismiss: () -> Void
    let onCreated: (CreatedTable, String) -> Void

    private let blindPresets: [(Int64, Int64)] = [(10, 20), (25, 50), (50, 100)]

    @State private var selectedClubId: Int64? = nil
    @State private var customTableName: String
    @State private var hasEditedTableName: Bool = false
    @State private var variant: TableLaunchVariant
    @State private var maxSeats: Int
    @State private var smallBlind: Int64
    @State private var bigBlind: Int64
    @State private var customBlindsExpanded: Bool
    @State private var smallBlindText: String
    @State private var bigBlindText: String
    @State private var minBuyinText: String
    @State private var maxBuyinText: String
    @State private var actionClockMs: Int64?
    @State private var timebankInitialMs: Int64
    @State private var timebankMaxChips: Int
    @State private var disconnectGraceMs: Int64
    @State private var allowRit: Bool
    @State private var allowRabbit: Bool
    @State private var allowUtgStraddle: Bool
    @State private var allowMissStraddle: Bool
    @State private var requireBuyinApproval: Bool
    @State private var creating: Bool = false
    @State private var errorMessage: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        userPrefs: UserPreferencesStore,
        hostableClubs: [ClubSummary] = [],
        onDismiss: @escaping () -> Void,
        onCreated: @escaping (CreatedTable, String) -> Void
    ) {
        self.api = api
        self.session = session
        self.userPrefs = userPrefs
        self.hostableClubs = hostableClubs
        self.onDismiss = onDismiss
        self.onCreated = onCreated
        let saved = userPrefs.loadTableCreationDefaults()
        let initialName = formatAutoTableName(variant: saved.variant.rawValue, smallBlind: saved.smallBlind, bigBlind: saved.bigBlind)
        _customTableName = State(initialValue: initialName)
        _variant = State(initialValue: saved.variant)
        _maxSeats = State(initialValue: saved.maxSeats)
        _smallBlind = State(initialValue: saved.smallBlind)
        _bigBlind = State(initialValue: saved.bigBlind)
        let isPreset = [(Int64(10), Int64(20)), (25, 50), (50, 100)].contains { $0.0 == saved.smallBlind && $0.1 == saved.bigBlind }
        _customBlindsExpanded = State(initialValue: !isPreset)
        _smallBlindText = State(initialValue: String(saved.smallBlind))
        _bigBlindText = State(initialValue: String(saved.bigBlind))
        _minBuyinText = State(initialValue: String(saved.minBuyin))
        _maxBuyinText = State(initialValue: String(saved.maxBuyin))
        _actionClockMs = State(initialValue: saved.actionClockMs)
        _timebankInitialMs = State(initialValue: saved.timebankInitialMs)
        _timebankMaxChips = State(initialValue: saved.timebankMaxChips)
        _disconnectGraceMs = State(initialValue: saved.disconnectGraceMs)
        _allowRit = State(initialValue: saved.allowRunItTwice)
        _allowRabbit = State(initialValue: saved.allowRabbitHunt)
        _allowUtgStraddle = State(initialValue: saved.allowUtgStraddle)
        _allowMissStraddle = State(initialValue: saved.allowMississippiStraddle)
        _requireBuyinApproval = State(initialValue: saved.requireBuyinApproval)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !hostableClubs.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Host In:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    chipButton(title: "Personal Table", selected: selectedClubId == nil) {
                                        selectedClubId = nil
                                    }
                                    ForEach(hostableClubs, id: \.clubId) { club in
                                        chipButton(title: club.name, selected: selectedClubId == club.clubId) {
                                            selectedClubId = club.clubId
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Variant selector
                    let suggestedName = formatAutoTableName(variant: variant.rawValue, smallBlind: smallBlind, bigBlind: bigBlind)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Table Name")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        HStack(spacing: 8) {
                            TextField(
                                suggestedName,
                                text: Binding(
                                    get: { customTableName },
                                    set: { next in
                                        hasEditedTableName = true
                                        customTableName = String(next.prefix(48))
                                        errorMessage = nil
                                    }
                                )
                            )
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textPrimary)
                            if !customTableName.isEmpty {
                                Button {
                                    hasEditedTableName = true
                                    customTableName = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(PokerColors.textMuted)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear table name")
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

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(TableLaunchVariant.allCases, id: \.self) { v in
                                let selected = variant == v
                                chipButton(
                                    title: v.displayName,
                                    selected: selected
                                ) {
                                    variant = v
                                    if !hasEditedTableName {
                                        customTableName = formatAutoTableName(variant: v.rawValue, smallBlind: smallBlind, bigBlind: bigBlind)
                                    }
                                }
                            }
                        }
                    }

                    // Seats selector
                    HStack(spacing: 8) {
                        Text("Seats:")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        ForEach([2, 6, 9], id: \.self) { seats in
                            chipButton(title: "\(seats)-Max", selected: maxSeats == seats) {
                                maxSeats = seats
                            }
                        }
                    }

                    // Blinds presets + custom option
                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Blinds:")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach(blindPresets, id: \.1) { sb, bb in
                                    chipButton(
                                        title: "\(sb)/\(bb)",
                                        selected: !customBlindsExpanded && smallBlind == sb && bigBlind == bb
                                    ) {
                                        customBlindsExpanded = false
                                        smallBlind = sb
                                        bigBlind = bb
                                        smallBlindText = String(sb)
                                        bigBlindText = String(bb)
                                        minBuyinText = String(bb * 20)
                                        maxBuyinText = String(bb * 100)
                                        errorMessage = nil
                                    }
                                }
                                let isCustomSelected = customBlindsExpanded || !blindPresets.contains { $0.0 == smallBlind && $0.1 == bigBlind }
                                chipButton(title: "Custom", selected: isCustomSelected) {
                                    customBlindsExpanded.toggle()
                                    if customBlindsExpanded {
                                        smallBlindText = String(smallBlind)
                                        bigBlindText = String(bigBlind)
                                    }
                                }
                            }
                        }
                        if customBlindsExpanded {
                            let activeSb = Int64(smallBlindText).flatMap { $0 > 0 ? $0 : nil }
                            let computedBbLabel = activeSb.map { String($0 * 2) } ?? "—"
                            HStack(spacing: 10) {
                                numericField(title: "Small Blind", text: $smallBlindText)
                                    .onChange(of: smallBlindText) { _, newValue in
                                        if let sb = Int64(newValue), sb > 0 {
                                            smallBlind = sb
                                            bigBlind = sb * 2
                                            bigBlindText = String(sb * 2)
                                        }
                                    }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Big Blind (2× SB)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(PokerColors.textMuted)
                                    Text(computedBbLabel)
                                        .font(.system(size: 14, design: .monospaced))
                                        .foregroundColor(PokerColors.textMuted)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(11)
                                        .background(PokerColors.deepBg.opacity(0.6))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .strokeBorder(PokerColors.surfaceElevated.opacity(0.6), lineWidth: 1)
                                        )
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }

                    // Buy-in bounds
                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Buy-in:")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach([(Int64(20), Int64(100)), (40, 100), (50, 200)], id: \.0) { minMult, maxMult in
                                    let minVal = bigBlind * minMult
                                    let maxVal = bigBlind * maxMult
                                    chipButton(
                                        title: "\(minMult)–\(maxMult) BB",
                                        selected: Int64(minBuyinText) == minVal && Int64(maxBuyinText) == maxVal
                                    ) {
                                        dismissKeyboard()
                                        minBuyinText = String(minVal)
                                        maxBuyinText = String(maxVal)
                                        errorMessage = nil
                                    }
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            numericField(title: "Min Buy-in", text: $minBuyinText)
                            numericField(title: "Max Buy-in", text: $maxBuyinText)
                        }
                    }

                    // Action Timer presets
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("Timer:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            ForEach([(Int64(15_000), "15s"), (20_000, "20s"), (30_000, "30s"), (nil as Int64?, "Off")], id: \.1) { ms, label in
                                chipButton(title: label, selected: actionClockMs == ms) {
                                    actionClockMs = ms
                                }
                            }
                        }
                    }

                    // Timebank presets (only when Action Timer is enabled)
                    if actionClockMs != nil {
                        VStack(alignment: .leading, spacing: 4) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    Text("Timebank:")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(PokerColors.textMuted)
                                    ForEach([(Int64(0), "Off"), (Int64(15_000), "15s"), (Int64(30_000), "30s"), (Int64(60_000), "60s")], id: \.0) { ms, label in
                                        chipButton(title: label, selected: timebankInitialMs == ms) {
                                            timebankInitialMs = ms
                                        }
                                    }
                                }
                            }
                            if timebankInitialMs > 0 {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Text("TB Chips:")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(PokerColors.textMuted)
                                        ForEach([1, 2, 3, 5], id: \.self) { count in
                                            chipButton(title: "\(count)x", selected: timebankMaxChips == count) {
                                                timebankMaxChips = count
                                            }
                                        }
                                    }
                                }
                            }
                            Text("Replenishes every 10 hands")
                                .font(.system(size: 11))
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }

                    // Disconnect Grace presets
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("Grace:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            ForEach([(Int64(30_000), "30s"), (60_000, "60s"), (90_000, "90s")], id: \.0) { ms, label in
                                chipButton(title: label, selected: disconnectGraceMs == ms) {
                                    disconnectGraceMs = ms
                                }
                            }
                        }
                    }

                    VStack(spacing: 8) {
                        Toggle("Allow Run It Twice", isOn: $allowRit)
                        Toggle("Allow Rabbit Hunt", isOn: $allowRabbit)
                        Toggle("UTG Straddle (2×BB)", isOn: $allowUtgStraddle)
                        Toggle("Button Straddle (2×BB)", isOn: $allowMissStraddle)
                        Toggle("Buy-in & Reload Approval", isOn: $requireBuyinApproval)
                    }
                    .tint(PokerColors.gold)
                    .font(.system(size: 14))
                    .foregroundColor(PokerColors.textPrimary)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.errorTint)
                    }

                    Button {
                        launchTable()
                    } label: {
                        HStack {
                            if creating {
                                ProgressView().tint(PokerColors.onGold)
                            }
                            Text(creating ? "Launching..." : "Launch Table")
                                .font(.system(size: 15, weight: .bold))
                        }
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(creating)
                }
                .padding(20)
                .dismissKeyboardOnTap()
            }
            .scrollDismissesKeyboard(.immediately)
            .keyboardDoneToolbar()
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Create Private Table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !creating { onDismiss() }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .interactiveDismissDisabled(creating)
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

    private func numericField(title: String, text: Binding<String>) -> some View {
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
                    let digits = newValue.filter(\.isNumber)
                    if digits != newValue {
                        text.wrappedValue = digits
                    }
                    errorMessage = nil
                }
        }
        .frame(maxWidth: .infinity)
    }

    private func launchTable() {
        dismissKeyboard()
        if customBlindsExpanded {
            smallBlind = Int64(smallBlindText) ?? 0
            bigBlind = smallBlind * 2
        }
        let cleanCustom = customTableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = cleanCustom.isEmpty
            ? formatAutoTableName(variant: variant.rawValue, smallBlind: smallBlind, bigBlind: bigBlind)
            : cleanCustom
        let minBuyin = Int64(minBuyinText)
        let maxBuyin = Int64(maxBuyinText)

        if smallBlind <= 0 || smallBlind >= bigBlind {
            errorMessage = "Small blind must be positive and less than big blind"
            return
        }
        guard let minBuyin, let maxBuyin, minBuyin > 0 else {
            errorMessage = "Enter valid positive min and max buy-in values"
            return
        }
        if minBuyin < bigBlind {
            errorMessage = "Min buy-in must be at least 1 big blind (\(bigBlind))"
            return
        }
        if minBuyin > maxBuyin {
            errorMessage = "Min buy-in (\(minBuyin)) cannot exceed max buy-in (\(maxBuyin))"
            return
        }

        Task {
            creating = true
            errorMessage = nil
            let effectiveTbMs = actionClockMs == nil ? 0 : timebankInitialMs
            let params = CreateTableParams(
                tableName: resolvedName,
                variant: variant,
                maxSeats: maxSeats,
                smallBlind: smallBlind,
                bigBlind: bigBlind,
                minBuyin: minBuyin,
                maxBuyin: maxBuyin,
                actionClockMs: actionClockMs,
                timebankInitialMs: effectiveTbMs,
                timebankMaxChips: effectiveTbMs > 0 ? timebankMaxChips : 0,
                timebankReplenishHands: 10,
                disconnectGraceMs: disconnectGraceMs,
                allowRunItTwice: allowRit,
                allowRabbitHunt: allowRabbit,
                allowUtgStraddle: allowUtgStraddle,
                allowMississippiStraddle: allowMissStraddle,
                requireBuyinApproval: requireBuyinApproval
            )
            let res: Result<CreatedTable, Error>
            if let clubId = selectedClubId {
                let clubRes = await api.createClubTable(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: clubId,
                    tableName: resolvedName,
                    variant: variant.rawValue,
                    maxSeats: maxSeats,
                    smallBlind: smallBlind,
                    bigBlind: bigBlind,
                    minBuyin: minBuyin,
                    maxBuyin: maxBuyin,
                    actionClockMs: actionClockMs,
                    timebankInitialMs: effectiveTbMs,
                    timebankMaxChips: effectiveTbMs > 0 ? timebankMaxChips : 0,
                    timebankReplenishHands: 10,
                    disconnectGraceMs: disconnectGraceMs,
                    allowRunItTwice: allowRit,
                    allowRabbitHunt: allowRabbit,
                    allowUtgStraddle: allowUtgStraddle,
                    allowMississippiStraddle: allowMissStraddle,
                    requireBuyinApproval: requireBuyinApproval,
                    proTier: false
                )
                res = clubRes.map { CreatedTable(tableId: $0.tableId, roomCode: "") }
            } else {
                res = await api.createStandaloneTable(baseUrl: session.serverUrl, authJwt: session.accessToken, params: params)
            }
            creating = false
            switch res {
            case let .success(created):
                userPrefs.saveTableCreationDefaults(
                    TableCreationDefaults(
                        variant: variant,
                        maxSeats: maxSeats,
                        smallBlind: smallBlind,
                        bigBlind: bigBlind,
                        minBuyin: minBuyin,
                        maxBuyin: maxBuyin,
                        actionClockMs: actionClockMs,
                        timebankInitialMs: timebankInitialMs,
                        timebankMaxChips: timebankMaxChips,
                        disconnectGraceMs: disconnectGraceMs,
                        allowRunItTwice: allowRit,
                        allowRabbitHunt: allowRabbit,
                        allowUtgStraddle: allowUtgStraddle,
                        allowMississippiStraddle: allowMissStraddle,
                        requireBuyinApproval: requireBuyinApproval
                    )
                )
                onCreated(created, resolvedName)
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Unable to update table")
            }
        }
    }
}

private struct LobbyAccountMenuSheet: View {
    let displayName: String
    let walletLabel: String
    let onOpenWallet: () -> Void
    var onOpenMyStats: (() -> Void)? = nil
    var onOpenSavedHands: (() -> Void)? = nil
    let onOpenProfile: () -> Void
    let onOpenFairDeal: () -> Void
    let onOpenSupport: () -> Void
    let onSignOut: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            SheetHeaderBar(title: "Account", onDismiss: onDismiss)
                .padding(.bottom, 4)

            menuRow(
                title: "Hosting Credits & Wallet",
                subtitle: walletLabel,
                systemImage: "wallet.pass.fill",
                tint: PokerColors.gold,
                action: onOpenWallet
            )
            if let onOpenMyStats {
                menuRow(
                    title: "My Stats",
                    subtitle: "Table Intel • Play Chips • BB/100",
                    systemImage: "chart.bar.xaxis",
                    tint: PokerColors.gold,
                    action: onOpenMyStats
                )
            }
            if let onOpenSavedHands {
                menuRow(
                    title: "Saved Hands",
                    subtitle: "Bookmarked replays • up to 50 hands",
                    systemImage: "bookmark.fill",
                    tint: PokerColors.gold,
                    action: onOpenSavedHands
                )
            }
            menuRow(
                title: "Edit Profile & Avatar",
                subtitle: displayName,
                systemImage: "person.crop.circle",
                tint: PokerColors.textPrimary,
                action: onOpenProfile
            )
            menuRow(
                title: "Fair Deal & Security",
                subtitle: "How every hand is shuffled & verified",
                systemImage: "checkmark.shield.fill",
                tint: PokerColors.signalGood,
                action: onOpenFairDeal
            )
            menuRow(
                title: "Support & Help",
                subtitle: "Report an issue or contact support",
                systemImage: "lifepreserver.fill",
                tint: PokerColors.textPrimary,
                action: onOpenSupport
            )
            Divider().overlay(PokerColors.surfaceElevated)
            menuRow(
                title: "Sign Out",
                subtitle: nil,
                systemImage: "rectangle.portrait.and.arrow.right",
                tint: PokerColors.errorTint,
                destructive: true,
                action: onSignOut
            )
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PokerColors.surfaceDark.ignoresSafeArea())
    }

    private func menuRow(
        title: String,
        subtitle: String?,
        systemImage: String,
        tint: Color,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(destructive ? PokerColors.errorTint : PokerColors.textPrimary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(PokerColors.textMuted)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(destructive ? PokerColors.crimsonFold.opacity(0.14) : PokerColors.deepBg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        destructive ? PokerColors.crimsonFold.opacity(0.45) : PokerColors.surfaceElevated,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PokerTableIcon: View {
    var body: some View {
        ZStack {
            Capsule()
                .fill(PokerColors.feltCenter)
            Capsule()
                .strokeBorder(PokerColors.gold, lineWidth: 1.6)
            Capsule()
                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 0.7)
                .padding(3)
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(PokerColors.gold)
                    .frame(width: 2.5, height: 4)
                RoundedRectangle(cornerRadius: 1)
                    .fill(PokerColors.gold)
                    .frame(width: 2.5, height: 4)
            }
        }
    }
}

private struct QuickSeatLookupView: View {
    let variant: String
    let maxSeats: Int
    let durationMs: Int
    let onCancel: () -> Void

    @State private var phase: Int = 0
    @State private var litSeats: Int = 1
    @State private var radarStart: Date = Date()
    @State private var glowPulse: Bool = false

    private var seatCount: Int { max(2, min(9, maxSeats)) }
    private var gameSummary: String {
        let v: String
        switch variant.lowercased() {
        case "plo4": v = "PLO4"
        case "roe": v = "ROE"
        default: v = "NLH"
        }
        let seatsLabel = seatCount <= 2 ? "Heads-Up" : "\(seatCount)-Max"
        return "\(v) • 10/20 • \(seatsLabel)"
    }
    private var statusText: String {
        switch phase {
        case 0: return "Finding an open table..."
        case 1: return "Checking available seats..."
        default: return "Seat reserved — joining table"
        }
    }

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    Color(hex: 0x12362B),
                    Color(hex: 0x091B15),
                    Color(hex: 0x040B09),
                ],
                center: .center,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            // Subtle ambient suit watermarks
            Text("♠")
                .font(.system(size: 112))
                .foregroundColor(PokerColors.gold.opacity(0.045))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 18)
                .padding(.top, 72)

            Text("♦")
                .font(.system(size: 98))
                .foregroundColor(PokerColors.gold.opacity(0.04))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 24)
                .padding(.bottom, 110)

            VStack(spacing: 0) {
                Spacer()

                Text(gameSummary)
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(0.8)
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(PokerColors.gold.opacity(0.14))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))

                Spacer().frame(height: 34)

                TimelineView(.animation) { context in
                    let elapsed = context.date.timeIntervalSince(radarStart)
                    let p1 = elapsed.truncatingRemainder(dividingBy: 1.9) / 1.9
                    let p2 = (elapsed + 0.95).truncatingRemainder(dividingBy: 1.9) / 1.9
                    let sweepRad = (elapsed.truncatingRemainder(dividingBy: 2.4) / 2.4) * Double.pi * 2.0
                    let g: Double = glowPulse ? 1.0 : 0.72

                    ZStack {
                        Canvas { ctx, size in
                            let cx = size.width / 2
                            let cy = size.height / 2

                            for p in [p1, p2] {
                                let r = 56 + p * 68
                                let alpha = max(0, min(1, (1 - p) * 0.42))
                                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                                ctx.stroke(Path(ellipseIn: rect), with: .color(PokerColors.gold.opacity(alpha)), lineWidth: 1.6)
                            }

                            let tableW: CGFloat = 148
                            let tableH: CGFloat = 196
                            let left = cx - tableW / 2
                            let top = cy - tableH / 2
                            let corner = tableW * 0.48

                            let glowRect = CGRect(x: left - 10, y: top - 10, width: tableW + 20, height: tableH + 20)
                            ctx.fill(
                                Path(roundedRect: glowRect, cornerRadius: corner + 10),
                                with: .color(PokerColors.emeraldAction.opacity(0.18 * g))
                            )

                            let railRect = CGRect(x: left - 6, y: top - 6, width: tableW + 12, height: tableH + 12)
                            ctx.fill(
                                Path(roundedRect: railRect, cornerRadius: corner + 6),
                                with: .color(PokerColors.railWood)
                            )

                            let trimRect = CGRect(x: left - 1.5, y: top - 1.5, width: tableW + 3, height: tableH + 3)
                            ctx.stroke(
                                Path(roundedRect: trimRect, cornerRadius: corner + 1.5),
                                with: .color(PokerColors.goldSoft),
                                lineWidth: 1.6
                            )

                            let feltRect = CGRect(x: left, y: top, width: tableW, height: tableH)
                            ctx.fill(
                                Path(roundedRect: feltRect, cornerRadius: corner),
                                with: .radialGradient(
                                    Gradient(colors: [PokerColors.feltCenter, PokerColors.feltEdge]),
                                    center: CGPoint(x: cx, y: cy),
                                    startRadius: 0,
                                    endRadius: tableH * 0.58
                                )
                            )

                            let beadX = cx + tableW * 0.37 * cos(sweepRad)
                            let beadY = cy + tableH * 0.38 * sin(sweepRad)
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: beadX - 12, y: beadY - 12, width: 24, height: 24)),
                                with: .color(PokerColors.gold.opacity(0.25))
                            )
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: beadX - 3.5, y: beadY - 3.5, width: 7, height: 7)),
                                with: .color(PokerColors.gold)
                            )

                            let accent = phase == 2 ? PokerColors.emeraldAction : PokerColors.gold
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: cx - 22, y: cy - 22, width: 44, height: 44)),
                                with: .color(accent.opacity(0.22 * g))
                            )
                            ctx.stroke(
                                Path(ellipseIn: CGRect(x: cx - 18, y: cy - 18, width: 36, height: 36)),
                                with: .color(accent),
                                lineWidth: 1.5
                            )

                            let rx = tableW * 0.50 + 16
                            let ry = tableH * 0.48 + 14
                            for i in 0..<seatCount {
                                let theta = (Double.pi / 2.0) + (2.0 * Double.pi * Double(i) / Double(seatCount))
                                let sx = cx + rx * cos(theta)
                                let sy = cy + ry * sin(theta)
                                let isLit = i < litSeats
                                let isHero = i == 0
                                let nodeColor: Color
                                if isHero && phase == 2 {
                                    nodeColor = PokerColors.emeraldAction
                                } else if isHero {
                                    nodeColor = PokerColors.gold
                                } else if isLit {
                                    nodeColor = PokerColors.emeraldAction
                                } else {
                                    nodeColor = Color.white.opacity(0.2)
                                }
                                if isLit {
                                    let haloR: CGFloat = isHero ? 12 : 10
                                    ctx.fill(
                                        Path(ellipseIn: CGRect(x: sx - haloR, y: sy - haloR, width: haloR * 2, height: haloR * 2)),
                                        with: .color(nodeColor.opacity(0.28))
                                    )
                                }
                                let outerR: CGFloat = isHero ? 7 : 5.5
                                let innerR: CGFloat = isHero ? 3 : 2.2
                                ctx.fill(
                                    Path(ellipseIn: CGRect(x: sx - outerR, y: sy - outerR, width: outerR * 2, height: outerR * 2)),
                                    with: .color(nodeColor)
                                )
                                ctx.fill(
                                    Path(ellipseIn: CGRect(x: sx - innerR, y: sy - innerR, width: innerR * 2, height: innerR * 2)),
                                    with: .color(Color(hex: 0x06130E).opacity(0.8))
                                )
                            }
                        }

                        Text(phase == 2 ? "✓" : "♠")
                            .font(.system(size: 18, weight: .black))
                            .foregroundColor(phase == 2 ? PokerColors.emeraldAction : PokerColors.gold)
                    }
                    .frame(width: 256, height: 256)
                }

                Spacer().frame(height: 34)

                Text(statusText)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(phase == 2 ? PokerColors.signalGood : PokerColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .id(statusText)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.22), value: phase)

                Spacer().frame(height: 8)

                Text("Seating you with players at your stakes")
                    .font(.system(size: 13.5))
                    .foregroundColor(PokerColors.textMuted)
                    .multilineTextAlignment(.center)

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.signalGood.opacity(0.85))
                    Text("Every hand is sealed before the flop")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                }

                Spacer().frame(height: 12)

                Button(action: onCancel) {
                    Text("Cancel")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                        .frame(width: 148, height: 42)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 48)
        }
        .onAppear {
            radarStart = Date()
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                glowPulse = true
            }
        }
        .task(id: "\(seatCount)-\(durationMs)") {
            await MainActor.run {
                phase = 0
                litSeats = 1
            }
            let animFillMs = max(3_350, durationMs - 650)
            let steps = max(1, seatCount - 1)
            let stepNs = UInt64(animFillMs) * 1_000_000 / UInt64(steps)
            for i in 2...seatCount {
                try? await Task.sleep(nanoseconds: stepNs)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    litSeats = i
                    if i >= (seatCount / 2) + 1 && phase < 1 {
                        phase = 1
                    }
                    if i == seatCount {
                        phase = 2
                    }
                }
            }
        }
    }
}

// MARK: - Shared Table Intel & Smart HUD Formatters & Components

func statsPctText(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.1f%%", value)
}

func statsRatioText(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.2f", value)
}

func statsBb100Text(_ value: Double) -> String {
    guard value.isFinite else { return "—" }
    if value > 0 { return String(format: "+%.1f", value) }
    return String(format: "%.1f", value)
}

func statsArchetypeColor(_ key: String?) -> Color {
    switch (key ?? "").lowercased() {
    case "tag": return PokerColors.signalGood
    case "lag": return Color(hex: 0xF59E0B)
    case "nit", "rock": return Color(hex: 0x60A5FA)
    case "calling_station", "station", "loose_passive": return Color(hex: 0xFB923C)
    case "maniac": return Color(hex: 0xF87171)
    default: return PokerColors.gold
    }
}

func statsConfidenceLabel(_ raw: String?) -> String {
    switch (raw ?? "low").lowercased() {
    case "reliable": return "Reliable Sample"
    case "developing": return "Developing Sample"
    default: return "Low Sample"
    }
}

func statsConfidenceColor(_ raw: String?) -> Color {
    switch (raw ?? "low").lowercased() {
    case "reliable": return PokerColors.signalGood
    case "developing": return PokerColors.signalFair
    default: return PokerColors.textMuted
    }
}

struct StatsMiniKpiTile: View {
    let label: String
    let value: String
    var subtitle: String? = nil
    var accent: Color = PokerColors.textPrimary
    var onInfoTap: (() -> Void)? = nil

    var body: some View {
        let tile = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if onInfoTap != nil {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted.opacity(0.75))
                }
            }
            Text(value)
                .font(.system(size: 16, weight: .heavy, design: .monospaced))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(PokerColors.textMuted.opacity(0.85))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )

        if let onInfoTap {
            Button(action: onInfoTap) {
                tile
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label): \(value). Tap for explanation.")
        } else {
            tile
        }
    }
}

struct StatsHandsSummaryTile: View {
    let handsDealt: Int64?
    let confidence: String?
    var onInfoTap: (() -> Void)? = nil

    var body: some View {
        let confColor = statsConfidenceColor(confidence)
        let tile = HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Hands Played")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                    if onInfoTap != nil {
                        Image(systemName: "info.circle")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(PokerColors.textMuted.opacity(0.75))
                    }
                }
                Text("Sample: \(statsConfidenceLabel(confidence))")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(confColor)
            }
            Spacer()
            Text(handsDealt.map { $0.formatted() } ?? "—")
                .font(.system(size: 16, weight: .heavy, design: .monospaced))
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )

        if let onInfoTap {
            Button(action: onInfoTap) { tile }
                .buttonStyle(.plain)
                .accessibilityLabel("Hands Played: \(handsDealt.map { $0.formatted() } ?? "none"). Tap for explanation.")
        } else {
            tile
        }
    }
}

struct StatsSizingBarsView: View {
    let sizing: PlayerBetSizingStats

    var body: some View {
        VStack(spacing: 8) {
            barRow(label: "Small (≤40%)", count: sizing.smallCnt, pct: sizing.smallPct, color: Color(hex: 0x34D399))
            barRow(label: "Medium (41–75%)", count: sizing.medCnt, pct: sizing.medPct, color: PokerColors.gold)
            barRow(label: "Large (76–100%)", count: sizing.largeCnt, pct: sizing.largePct, color: Color(hex: 0xFB923C))
            barRow(label: "Overbet (>100%)", count: sizing.overbetCnt, pct: sizing.overbetPct, color: Color(hex: 0xF87171))
        }
    }

    private func barRow(label: String, count: Int64, pct: Double?, color: Color) -> some View {
        let frac = min(1.0, max(0.0, (pct ?? 0) / 100.0))
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                Spacer()
                Text("\(statsPctText(pct)) (\(count))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(PokerColors.textMuted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(PokerColors.deepBg)
                        .frame(height: 7)
                    Capsule()
                        .fill(color)
                        .frame(width: max(frac > 0 ? 6 : 0, geo.size.width * frac), height: 7)
                }
            }
            .frame(height: 7)
        }
    }
}

struct StatsShowdownRowView: View {
    let sample: ShowdownSampleView

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    ForEach(Array(sample.holeCards.prefix(4).enumerated()), id: \.offset) { _, code in
                        miniCard(code)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(sample.handCategory.isEmpty ? sample.variant.uppercased() : sample.handCategory)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(1)
                    Text("\(sample.variant.uppercased()) • Pot \(sample.potSize.formatted())")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PokerColors.textMuted)
                }
                Spacer()
                Text(sample.netDelta >= 0 ? "+\(sample.netDelta.formatted())" : sample.netDelta.formatted())
                    .font(.system(size: 12.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(sample.netDelta >= 0 ? PokerColors.signalGood : PokerColors.signalPoor)
            }
            if !sample.boardCards.isEmpty {
                HStack(spacing: 3) {
                    Text("Board")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                        .padding(.trailing, 2)
                    ForEach(Array(sample.boardCards.prefix(5).enumerated()), id: \.offset) { _, code in
                        miniCard(code, width: 22, height: 30)
                    }
                }
            }
        }
        .padding(10)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func miniCard(_ code: String, width: CGFloat = 24, height: CGFloat = 34) -> some View {
        if let card = parsePokerCardCode(code) {
            PlayingCardView(card: card, width: width, height: height, fourColorDeck: true)
        } else {
            Text(code)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(PokerColors.textPrimary)
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }
}

struct StatsProSectionHeader: View {
    let title: String
    var icon: String = "chart.bar.fill"
    var subtitle: String? = nil
    var isProBadge: Bool = false
    var onInfoTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(PokerColors.gold)
            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)
            if isProBadge {
                Text("PRO")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(PokerColors.onGold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(PokerColors.gold, in: Capsule())
            }
            if let onInfoTap {
                Button(action: onInfoTap) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PokerColors.gold.opacity(0.85))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("About \(title)")
            }
            Spacer(minLength: 4)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(PokerColors.textMuted)
                    .lineLimit(1)
            }
        }
    }
}

struct StatInfoRequest: Identifiable, Equatable {
    let key: String
    let currentValue: String?
    let numericValue: Double?
    let handsDealt: Int64?

    var id: String { "\(key)|\(currentValue ?? "")|\(handsDealt ?? -1)" }

    init(key: String, currentValue: String? = nil, numericValue: Double? = nil, handsDealt: Int64? = nil) {
        self.key = key
        self.currentValue = currentValue
        self.numericValue = numericValue
        self.handsDealt = handsDealt
    }
}

struct StatGuideHintRow: View {
    var text: String = "Tap any stat to see what it means in plain English"

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "info.circle")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(PokerColors.gold.opacity(0.85))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(PokerColors.textMuted)
            Spacer()
        }
    }
}

struct EarlySampleExplainerBanner: View {
    let hint: String
    var onTap: (() -> Void)? = nil

    var body: some View {
        let banner = HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PokerColors.gold)
                .padding(.top, 1)
            Text(hint)
                .font(.system(size: 11.5))
                .foregroundStyle(PokerColors.textPrimary.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(PokerColors.gold.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
        )

        if let onTap {
            Button(action: onTap) { banner }
                .buttonStyle(.plain)
        } else {
            banner
        }
    }
}

struct StatsLockedTeaserCard: View {
    let title: String
    let icon: String
    let description: String
    var ctaLabel: String = "Unlock Table Intel Pro"
    var onInfoTap: (() -> Void)? = nil
    let onUpgrade: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .lineLimit(1)
                Text("PRO")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(PokerColors.onGold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(PokerColors.gold, in: Capsule())
                if let onInfoTap {
                    Button(action: onInfoTap) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(PokerColors.gold.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(description)
                .font(.system(size: 12))
                .foregroundStyle(PokerColors.textMuted)
                .multilineTextAlignment(.center)
            Button(action: onUpgrade) {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11.5))
                    Text(ctaLabel)
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(PokerColors.onGold)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
        )
    }
}

struct StatsProfitSplitBarsView: View {
    let split: PlayerProfitSplit
    var onRowInfoTap: ((_ key: String, _ value: String, _ numeric: Double) -> Void)? = nil

    var body: some View {
        let maxMag = max(1.0, max(abs(split.bbPer100), max(abs(split.showdownBbPer100), abs(split.nonShowdownBbPer100))))
        VStack(spacing: 8) {
            profitRow(
                label: "Total",
                key: "bb_per_100",
                bbPer100: split.bbPer100,
                maxMag: maxMag,
                accent: PokerColors.gold
            )
            profitRow(
                label: "Showdown",
                key: "showdown_bb_per_100",
                bbPer100: split.showdownBbPer100,
                maxMag: maxMag,
                accent: Color(hex: 0x38BDF8)
            )
            profitRow(
                label: "Non-Showdown",
                key: "non_showdown_bb_per_100",
                bbPer100: split.nonShowdownBbPer100,
                maxMag: maxMag,
                accent: Color(hex: 0xF87171)
            )
        }
    }

    @ViewBuilder
    private func profitRow(label: String, key: String, bbPer100: Double, maxMag: Double, accent: Color) -> some View {
        let frac = min(1.0, max(0.0, abs(bbPer100) / maxMag))
        let formatted = "\(statsBb100Text(bbPer100)) BB/100"
        let valueColor: Color = bbPer100 > 0.05 ? PokerColors.signalGood : (bbPer100 < -0.05 ? PokerColors.signalPoor : PokerColors.textMuted)
        let row = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
                if onRowInfoTap != nil {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PokerColors.textMuted.opacity(0.7))
                }
                Spacer()
                Text(formatted)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(valueColor)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(PokerColors.deepBg)
                        .frame(height: 8)
                    if frac > 0 {
                        Capsule()
                            .fill(bbPer100 < -0.05 ? PokerColors.signalPoor : accent)
                            .frame(width: max(8, geo.size.width * frac), height: 8)
                    }
                }
            }
            .frame(height: 8)
        }
        if let onRowInfoTap {
            Button { onRowInfoTap(key, formatted, bbPer100) } label: { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }
}

struct StatsTendencyItem: Identifiable {
    let key: String
    let label: String
    let pct: Double?
    var id: String { key }
}

private struct StatsTendencyTileButton: View {
    let item: StatsTendencyItem
    let handsDealt: Int64?
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let value = statsPctText(item.pct)
        Button {
            onInfoTap(StatInfoRequest(key: item.key, currentValue: value, numericValue: item.pct, handsDealt: handsDealt))
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    Text(item.label)
                        .font(.system(size: 10))
                        .foregroundStyle(PokerColors.textMuted)
                        .lineLimit(1)
                    Image(systemName: "info.circle")
                        .font(.system(size: 9))
                        .foregroundStyle(PokerColors.textMuted.opacity(0.68))
                }
                Text(value)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(PokerColors.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.vertical, 7)
            .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct StatsTendenciesCardView: View {
    let title: String
    let advanced: PlayerAdvancedStats
    let handsDealt: Int64?
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let preflopItems: [StatsTendencyItem] = [
            StatsTendencyItem(key: "threebet", label: "3-Bet", pct: advanced.threebetPct),
            StatsTendencyItem(key: "fold_to_3bet", label: "Fold 3B", pct: advanced.foldTo3betPct),
            StatsTendencyItem(key: "fourbet", label: "4-Bet", pct: advanced.fourbetPct),
            StatsTendencyItem(key: "limp", label: "Limp", pct: advanced.limpPct),
            StatsTendencyItem(key: "limp_fold", label: "Limp-Fold", pct: advanced.limpFoldPct),
            StatsTendencyItem(key: "squeeze", label: "Squeeze", pct: advanced.squeezePct),
            StatsTendencyItem(key: "ats", label: "ATS", pct: advanced.atsPct),
            StatsTendencyItem(key: "fold_bb_steal", label: "Fold BB Steal", pct: advanced.foldBbVsStealPct),
            StatsTendencyItem(key: "straddle", label: "Straddle", pct: advanced.straddlePct),
        ]
        let postflopItems: [StatsTendencyItem] = [
            StatsTendencyItem(key: "saw_flop", label: "Saw Flop", pct: advanced.sawFlopPct),
            StatsTendencyItem(key: "cbet_flop", label: "Flop C-Bet", pct: advanced.cbetFlopPct),
            StatsTendencyItem(key: "fold_cbet_flop", label: "Fold C-Bet", pct: advanced.foldCbetFlopPct),
            StatsTendencyItem(key: "xr_flop", label: "Flop X/R", pct: advanced.xrFlopPct),
            StatsTendencyItem(key: "turn_barrel", label: "Turn Barrel", pct: advanced.turnBarrelPct),
            StatsTendencyItem(key: "fold_turn", label: "Fold Turn", pct: advanced.foldTurnBarrelPct),
            StatsTendencyItem(key: "river_bet", label: "River Bet", pct: advanced.riverBetPct),
            StatsTendencyItem(key: "fold_river", label: "Fold River", pct: advanced.foldRiverBetPct),
            StatsTendencyItem(key: "donk_flop", label: "Donk Flop", pct: advanced.donkFlopPct),
            StatsTendencyItem(key: "river_bluff", label: "River Bluff", pct: advanced.riverBluffPct),
            StatsTendencyItem(key: "rit_accept", label: "RIT Accept", pct: advanced.ritAcceptPct),
        ]
        let cols = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(
                title: title,
                icon: "rectangle.stack.fill",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "preflop_frequencies", handsDealt: handsDealt)) }
            )
            Text("PREFLOP")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(PokerColors.gold)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(preflopItems) { item in
                    StatsTendencyTileButton(item: item, handsDealt: handsDealt, onInfoTap: onInfoTap)
                }
            }
            Divider().overlay(PokerColors.surfaceElevated)
            Text("POSTFLOP & SHOWDOWN")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(PokerColors.gold)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(postflopItems) { item in
                    StatsTendencyTileButton(item: item, handsDealt: handsDealt, onInfoTap: onInfoTap)
                }
            }
        }
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsProfitSplitCardView: View {
    let split: PlayerProfitSplit
    let handsDealt: Int64?
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(
                title: "Showdown vs Non-Showdown",
                icon: "chart.line.uptrend.xyaxis",
                subtitle: "BB/100 • Play Chips",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "profit_split", handsDealt: handsDealt)) }
            )
            StatsProfitSplitBarsView(split: split) { key, formatted, numeric in
                onInfoTap(StatInfoRequest(key: key, currentValue: formatted, numericValue: numeric, handsDealt: handsDealt))
            }
        }
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsSizingCardView: View {
    let sizing: PlayerBetSizingStats
    let handsDealt: Int64?
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(
                title: "Postflop Bet Sizing",
                icon: "chart.bar.fill",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "bet_sizing", handsDealt: handsDealt)) }
            )
            StatsSizingBarsView(sizing: sizing)
        }
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsPositionsCardView: View {
    let rows: [PlayerPositionStatRow]
    let handsDealt: Int64?
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let order = ["ep", "mp", "co", "btn", "sb", "bb"]
        let sortedRows = rows.sorted { lhs, rhs in
            (order.firstIndex(of: lhs.position.lowercased()) ?? 99) < (order.firstIndex(of: rhs.position.lowercased()) ?? 99)
        }
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Positional Breakdown",
                icon: "circle.grid.3x3.fill",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "positions", handsDealt: handsDealt)) }
            )
            if sortedRows.isEmpty {
                Text("No positional samples yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
            } else {
                HStack {
                    Text("POS").frame(width: 40, alignment: .leading)
                    Text("Hands").frame(width: 40, alignment: .trailing)
                    Text("VPIP").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("PFR").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("3B").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("BB/100").frame(width: 56, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(PokerColors.textMuted)
                Divider().overlay(PokerColors.surfaceElevated)
                ForEach(sortedRows) { r in
                    HStack {
                        Text(r.displayLabel).fontWeight(.bold).foregroundStyle(PokerColors.gold).frame(width: 40, alignment: .leading)
                        Text("\(r.handsDealt)").foregroundStyle(PokerColors.textMuted).frame(width: 40, alignment: .trailing)
                        Text(statsPctText(r.vpip)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(statsPctText(r.pfr)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(statsPctText(r.threebetPct)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(statsBb100Text(r.bbPer100))
                            .foregroundStyle(r.bbPer100 >= 0 ? PokerColors.signalGood : PokerColors.signalPoor)
                            .frame(width: 56, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PokerColors.textPrimary)
                }
            }
        }
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsStackSplitsCardView: View {
    let rows: [PlayerStackStatRow]
    let handsDealt: Int64?
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let order = ["lt15", "b15_30", "b30_60", "b60_100", "gt100"]
        let sortedRows = rows.sorted { lhs, rhs in
            (order.firstIndex(of: lhs.stackBucket.lowercased()) ?? 99) < (order.firstIndex(of: rhs.stackBucket.lowercased()) ?? 99)
        }
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Stack-Depth Splits",
                icon: "square.3.layers.3d",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "stack_depth", handsDealt: handsDealt)) }
            )
            if sortedRows.isEmpty {
                Text("No stack-depth samples yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
            } else {
                HStack {
                    Text("DEPTH").frame(width: 68, alignment: .leading)
                    Text("Hands").frame(width: 38, alignment: .trailing)
                    Text("VPIP").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("PFR").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("BB/100").frame(width: 56, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(PokerColors.textMuted)
                Divider().overlay(PokerColors.surfaceElevated)
                ForEach(sortedRows) { r in
                    HStack {
                        Text(r.displayLabel).fontWeight(.bold).foregroundStyle(PokerColors.gold).frame(width: 68, alignment: .leading)
                        Text("\(r.handsDealt)").foregroundStyle(PokerColors.textMuted).frame(width: 38, alignment: .trailing)
                        Text(statsPctText(r.vpip)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(statsPctText(r.pfr)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(statsBb100Text(r.bbPer100))
                            .foregroundStyle(r.bbPer100 >= 0 ? PokerColors.signalGood : PokerColors.signalPoor)
                            .frame(width: 56, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PokerColors.textPrimary)
                }
            }
        }
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsShowdownsCardView: View {
    let showdowns: [ShowdownSampleView]
    let handsDealt: Int64?
    var maxCount: Int = 15
    var isProBadge: Bool = true
    var cardBackground: Color = PokerColors.surfaceDark
    var cardPadding: CGFloat = 14
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Recent Showdowns",
                icon: "suit.heart.fill",
                subtitle: "\(showdowns.count) revealed",
                isProBadge: isProBadge,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "recent_showdowns", handsDealt: handsDealt)) }
            )
            if showdowns.isEmpty {
                Text("No revealed showdown hands yet in this filter.")
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
            } else {
                ForEach(showdowns.prefix(maxCount)) { sample in
                    StatsShowdownRowView(sample: sample)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(cardPadding)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardPadding == 12 ? 12 : 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatsKpiGridItem: Identifiable {
    let key: String
    let label: String
    let value: String
    var subtitle: String? = nil
    var accent: Color = PokerColors.textPrimary
    var numericValue: Double? = nil
    var infoValue: String? = nil
    var id: String { "\(key)|\(label)" }
}

struct StatsCareerOverviewCardView: View {
    let stats: MyStatsResponse
    let selectedClubName: String?
    let minHands: Int64
    let onPlayHand: () -> Void
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let b = stats.basics
        let archColor = statsArchetypeColor(stats.archetype.key)
        let confColor = statsConfidenceColor(stats.sampleConfidence)
        let winColor: Color = b.bbPer100 > 0.05 ? PokerColors.signalGood : (b.bbPer100 < -0.05 ? PokerColors.signalPoor : PokerColors.textMuted)
        let items: [StatsKpiGridItem] = [
            StatsKpiGridItem(key: "vpip", label: "VPIP", value: statsPctText(b.vpip), numericValue: b.vpip),
            StatsKpiGridItem(key: "pfr", label: "PFR", value: statsPctText(b.pfr), numericValue: b.pfr),
            StatsKpiGridItem(
                key: "bb_per_100",
                label: "Virtual Chip Win Rate",
                value: statsBb100Text(b.bbPer100),
                subtitle: "BB/100 • No Cash Value",
                accent: winColor,
                numericValue: b.bbPer100,
                infoValue: "\(statsBb100Text(b.bbPer100)) BB/100"
            ),
            StatsKpiGridItem(
                key: "af",
                label: "Aggression (AF)",
                value: statsRatioText(b.af),
                subtitle: "Bets + Raises ÷ Calls",
                accent: PokerColors.gold,
                numericValue: b.af
            ),
            StatsKpiGridItem(key: "wtsd", label: "WTSD", value: statsPctText(b.wtsd), numericValue: b.wtsd),
            StatsKpiGridItem(key: "wsd", label: "W$SD", value: statsPctText(b.wsd), numericValue: b.wsd), // compliance-allow: standard poker stat acronym W$SD (Won at Showdown)
            StatsKpiGridItem(key: "wwsf", label: "WWSF", value: statsPctText(b.wwsf), numericValue: b.wwsf),
            StatsKpiGridItem(key: "afq", label: "AFq", value: statsPctText(b.afq), numericValue: b.afq),
        ]
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(
                title: "Career Overview",
                icon: "gauge.with.dots.needle.67percent",
                subtitle: selectedClubName ?? "Play Chips • No Cash Value",
                onInfoTap: {
                    onInfoTap(StatInfoRequest(
                        key: "bb_per_100",
                        currentValue: "\(statsBb100Text(b.bbPer100)) BB/100",
                        numericValue: b.bbPer100,
                        handsDealt: stats.handsDealt
                    ))
                }
            )
            HStack(spacing: 8) {
                Button {
                    onInfoTap(StatInfoRequest(key: "archetype", currentValue: stats.archetype.label, handsDealt: stats.handsDealt))
                } label: {
                    HStack(spacing: 4) {
                        Text(stats.archetype.label)
                            .font(.system(size: 11, weight: .heavy))
                        Image(systemName: "info.circle")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(archColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(archColor.opacity(0.16), in: Capsule())
                    .overlay(Capsule().strokeBorder(archColor.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    onInfoTap(StatInfoRequest(key: "sample_confidence", currentValue: "\(stats.handsDealt.formatted()) hands", handsDealt: stats.handsDealt))
                } label: {
                    HStack(spacing: 4) {
                        Text("\(statsConfidenceLabel(stats.sampleConfidence)) • \(stats.handsDealt.formatted())h")
                            .font(.system(size: 10.5, weight: .semibold))
                        Image(systemName: "info.circle")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(confColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(confColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(confColor.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            if !stats.archetype.summary.isEmpty {
                Text(stats.archetype.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
            }
            if stats.handsDealt < minHands {
                let progress = min(max(stats.handsDealt, 0), minHands)
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("\(progress) / \(minHands) hands to unlock Archetype & Leaks")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                        Spacer()
                        Button(action: onPlayHand) {
                            Text("Play a Hand")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(PokerColors.onGold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    ProgressView(value: Double(progress), total: Double(minHands))
                        .tint(PokerColors.gold)
                }
                .padding(10)
                .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
            }

            StatGuideHintRow()

            StatsHandsSummaryTile(handsDealt: stats.handsDealt, confidence: stats.sampleConfidence) {
                onInfoTap(StatInfoRequest(key: "hands", currentValue: "\(stats.handsDealt.formatted()) hands", handsDealt: stats.handsDealt))
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(items) { item in
                    StatsMiniKpiTile(label: item.label, value: item.value, subtitle: item.subtitle, accent: item.accent) {
                        onInfoTap(StatInfoRequest(
                            key: item.key,
                            currentValue: item.infoValue ?? item.value,
                            numericValue: item.numericValue,
                            handsDealt: stats.handsDealt
                        ))
                    }
                }
            }

            if let hint = StatGlossary.smallSampleHint(handsDealt: stats.handsDealt, bbPer100: b.bbPer100) {
                EarlySampleExplainerBanner(hint: hint) {
                    onInfoTap(StatInfoRequest(
                        key: "bb_per_100",
                        currentValue: "\(statsBb100Text(b.bbPer100)) BB/100",
                        numericValue: b.bbPer100,
                        handsDealt: stats.handsDealt
                    ))
                }
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }
}

struct StatsTournamentCareerCardView: View {
    let tc: PlayerTournamentCareerSummary
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let avgText = tc.avgFinishRank.map { String(format: "#%.1f", $0) } ?? "—"
        let rebuyAddonText = "\(tc.totalRebuys) / \(tc.totalAddons)"
        let items: [StatsKpiGridItem] = [
            StatsKpiGridItem(key: "tournament_career", label: "Played", value: "\(tc.tournamentsPlayed)"),
            StatsKpiGridItem(key: "wins", label: "Wins", value: "\(tc.wins)", accent: PokerColors.gold),
            StatsKpiGridItem(key: "itm", label: "ITM%", value: statsPctText(tc.itmPct), subtitle: "\(tc.itmCount) finishes"),
            StatsKpiGridItem(key: "chip_prizes", label: "Chip Prizes", value: tc.totalPayoutChips.formatted(), subtitle: "Play Chips", accent: PokerColors.signalGood),
            StatsKpiGridItem(key: "kos", label: "KOs", value: "\(tc.totalKnockouts)"),
            StatsKpiGridItem(key: "bounties", label: "Bounties", value: tc.bountiesWonChips.formatted()),
            StatsKpiGridItem(key: "avg_rank", label: "Avg Finish", value: avgText),
            StatsKpiGridItem(key: "entries", label: "Entries", value: "\(tc.totalEntries)"),
            StatsKpiGridItem(key: "rebuys_addons", label: "Rebuys / Add", value: rebuyAddonText),
        ]
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(
                title: "Tournament Career",
                icon: "trophy.fill",
                subtitle: "Play Chips • No Cash Value",
                onInfoTap: { onInfoTap(StatInfoRequest(key: "tournament_career", currentValue: "\(tc.tournamentsPlayed) played")) }
            )
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(items) { item in
                    StatsMiniKpiTile(label: item.label, value: item.value, subtitle: item.subtitle, accent: item.accent) {
                        onInfoTap(StatInfoRequest(key: item.key, currentValue: item.value))
                    }
                }
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

struct StatInfoSheetView: View {
    let request: StatInfoRequest
    var onOpenFullGuide: (() -> Void)? = nil
    let onDismiss: () -> Void

    var body: some View {
        let entry = StatGlossary.byKey(request.key)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let entry {
                    HStack(spacing: 8) {
                        Text(entry.badge)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PokerColors.gold, in: Capsule())
                        Text(entry.category.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(PokerColors.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PokerColors.deepBg, in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
                        Spacer()
                    }
                    Text(entry.fullName)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(PokerColors.textPrimary)

                    if let currentValue = request.currentValue, !currentValue.isEmpty {
                        let interp = StatGlossary.interpretValue(
                            key: entry.key,
                            numericValue: request.numericValue,
                            handsDealt: request.handsDealt
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("Current Reading:")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(PokerColors.textMuted)
                                Text(currentValue)
                                    .font(.system(size: 14, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(PokerColors.gold)
                            }
                            if let interp, !interp.isEmpty {
                                Text(interp)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(PokerColors.textPrimary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(PokerColors.gold.opacity(0.4), lineWidth: 1)
                        )
                    }

                    infoBlock(label: "WHAT IT MEANS", bodyText: entry.summary, highlighted: false)
                    infoBlock(label: "TYPICAL RANGE", bodyText: entry.typicalRange, highlighted: true)
                    infoBlock(label: "HOW TO USE IT", bodyText: entry.tip, highlighted: false)
                } else {
                    Text("Stat Details")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(PokerColors.textPrimary)
                    Text("No explanation available for this stat yet.")
                        .font(.system(size: 13))
                        .foregroundStyle(PokerColors.textMuted)
                }

                if let onOpenFullGuide {
                    Button(action: onOpenFullGuide) {
                        Text("Browse Full Stat Guide")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(PokerColors.gold.opacity(0.6), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onDismiss) {
                    Text("Got It")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(18)
        }
        .background(PokerColors.surfaceDark.ignoresSafeArea())
    }

    private func infoBlock(label: String, bodyText: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .heavy))
                .tracking(0.6)
                .foregroundStyle(highlighted ? PokerColors.gold : PokerColors.textMuted)
            Text(bodyText)
                .font(.system(size: 12.5))
                .foregroundStyle(PokerColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(
            highlighted ? PokerColors.emeraldAction.opacity(0.16) : PokerColors.deepBg,
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(highlighted ? PokerColors.gold.opacity(0.32) : PokerColors.surfaceElevated, lineWidth: 1)
        )
    }
}

struct StatGuideSheetView: View {
    let onDismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Beginner's Stat Guide")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(PokerColors.textPrimary)
                    Text("Plain-English definitions and typical ranges for every Play Chips stat (No Cash Value).")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PokerColors.textMuted)
                }

                EarlySampleExplainerBanner(
                    hint: "Quick rule of thumb: BB/100 measures big blinds won per 100 hands. Under 100 hands, swings like +310 BB/100 are normal after winning a few big pots. Over 1,000+ hands, +5 to +15 BB/100 is already strong."
                )

                ForEach(StatGlossaryCategory.allCases) { category in
                    let items = StatGlossary.entries(for: category)
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(category.title.uppercased())
                                .font(.system(size: 11, weight: .heavy))
                                .tracking(0.7)
                                .foregroundStyle(PokerColors.gold)
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                                if idx > 0 {
                                    Divider().overlay(PokerColors.surfaceElevated.opacity(0.75))
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 7) {
                                        Text(entry.badge)
                                            .font(.system(size: 9.5, weight: .heavy))
                                            .foregroundStyle(PokerColors.gold)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(PokerColors.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                                        Text(entry.fullName)
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundStyle(PokerColors.textPrimary)
                                    }
                                    Text(entry.summary)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(PokerColors.textPrimary.opacity(0.88))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("Typical: \(entry.typicalRange)")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(PokerColors.gold.opacity(0.9))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
                    }
                }

                Button(action: onDismiss) {
                    Text("Done")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(PokerColors.surfaceDark.ignoresSafeArea())
    }
}

// MARK: - Table Intel Pro Paywall Sheet (Shared)

struct StatsProPaywallSheetView: View {
    let initialEntitlement: StatsEntitlement?
    let trialDays: Int
    let proMonthlySku: String
    let proAnnualSku: String
    let initialWalletCenti: Int64?
    let complianceNotice: String
    let onLoadEntitlement: () async -> Result<StatsEntitlement, Error>
    let onLoadWalletCenti: () async -> Int64?
    let onStartTrial: () async -> Result<StatsTrialActivationResponse, Error>
    let onRedeemPass: (_ passKind: String, _ idempotencyKey: String) async -> Result<StatsRedeemPassResponse, Error>
    let onSubscribeSku: ((String) -> Void)?
    let onOpenBilling: (() -> Void)?
    let onEntitlementUpdated: (StatsEntitlement) -> Void
    let onDismiss: () -> Void

    @State private var entitlement: StatsEntitlement?
    @State private var walletCenti: Int64?
    @State private var loading = false
    @State private var busyAction: String? = nil
    @State private var errorMessage: String? = nil
    @State private var insufficientCredits = false
    @State private var successMessage: String? = nil
    @State private var confirmPassTarget: StatsCreditPassOption? = nil
    @State private var pendingIdempotencyKeys: [String: String] = [:]

    init(
        initialEntitlement: StatsEntitlement? = nil,
        trialDays: Int = 7,
        proMonthlySku: String = "",
        proAnnualSku: String = "",
        initialWalletCenti: Int64? = nil,
        complianceNotice: String = STATS_COMPLIANCE_DEFAULT_NOTICE,
        onLoadEntitlement: @escaping () async -> Result<StatsEntitlement, Error>,
        onLoadWalletCenti: @escaping () async -> Int64? = { nil },
        onStartTrial: @escaping () async -> Result<StatsTrialActivationResponse, Error>,
        onRedeemPass: @escaping (_ passKind: String, _ idempotencyKey: String) async -> Result<StatsRedeemPassResponse, Error>,
        onSubscribeSku: ((String) -> Void)? = nil,
        onOpenBilling: (() -> Void)? = nil,
        onEntitlementUpdated: @escaping (StatsEntitlement) -> Void = { _ in },
        onDismiss: @escaping () -> Void
    ) {
        self.initialEntitlement = initialEntitlement
        self.trialDays = trialDays
        self.proMonthlySku = proMonthlySku
        self.proAnnualSku = proAnnualSku
        self.initialWalletCenti = initialWalletCenti
        self.complianceNotice = complianceNotice
        self.onLoadEntitlement = onLoadEntitlement
        self.onLoadWalletCenti = onLoadWalletCenti
        self.onStartTrial = onStartTrial
        self.onRedeemPass = onRedeemPass
        self.onSubscribeSku = onSubscribeSku
        self.onOpenBilling = onOpenBilling
        self.onEntitlementUpdated = onEntitlementUpdated
        self.onDismiss = onDismiss
        _entitlement = State(initialValue: initialEntitlement)
        _walletCenti = State(initialValue: initialWalletCenti)
    }

    private var resolvedMonthlySku: String {
        let fromConfig = proMonthlySku.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fromConfig.isEmpty { return fromConfig }
        return (entitlement?.proMonthlySku ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedAnnualSku: String {
        let fromConfig = proAnnualSku.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fromConfig.isEmpty { return fromConfig }
        return (entitlement?.proAnnualSku ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeaderBar(title: "Table Intel Pro", onDismiss: onDismiss)
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    if let errorMessage {
                        statusBanner(
                            errorMessage,
                            isError: true,
                            actionTitle: (insufficientCredits && onOpenBilling != nil) ? "Top Up Credits" : nil,
                            onAction: (insufficientCredits && onOpenBilling != nil) ? {
                                onOpenBilling?()
                            } : nil
                        )
                    }
                    if let successMessage {
                        statusBanner(successMessage, isError: false)
                    }
                    trialSection
                    if !resolvedMonthlySku.isEmpty || !resolvedAnnualSku.isEmpty {
                        subscriptionsSection
                    }
                    creditPassesSection
                    comparisonCard
                    complianceFooter
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
        .background(PokerColors.surfaceDark.ignoresSafeArea())
        .alert(
            confirmPassTarget.map { "Redeem \($0.displayLabel)?" } ?? "Redeem Pro Pass?",
            isPresented: Binding(
                get: { confirmPassTarget != nil },
                set: { if !$0 { confirmPassTarget = nil } }
            ),
            presenting: confirmPassTarget
        ) { pass in
            Button("Cancel", role: .cancel) {
                confirmPassTarget = nil
            }
            Button("Redeem \(formatCredits(pass.costCenti)) Cr") {
                confirmPassTarget = nil
                Task { await redeemPass(pass) }
            }
        } message: { pass in
            Text("This will deduct \(formatCredits(pass.costCenti)) Hosting Credits from your balance for \(pass.subtitle).")
        }
        .task {
            await loadData()
        }
    }

    @ViewBuilder
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(PokerColors.gold.opacity(0.18))
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                        )
                    Image(systemName: "sparkles")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Upgrade to Table Intel Pro")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(PokerColors.textPrimary)
                    if let ent = entitlement, ent.isPro {
                        Text("Active • \(ent.sourceDisplayLabel)\(expiryLabel(ent.expiresAtSecs))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PokerColors.signalGood)
                    } else {
                        Text("Full opponent HUD, leaks, splits & private notes")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(PokerColors.textMuted)
                    }
                }
                Spacer()
            }
            if let walletCenti {
                HStack(spacing: 6) {
                    Image(systemName: "wallet.pass.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(PokerColors.gold)
                    Text("Hosting Credits Balance: \(formatCredits(walletCenti))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PokerColors.deepBg, in: Capsule())
            }
        }
        .padding(14)
        .background(PokerColors.feltCenter.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var trialSection: some View {
        let ent = entitlement
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(title: "\(trialDays)-Day Free Trial", icon: "gift.fill")
            if ent?.trialActive == true {
                Text("Your free trial is active\(expiryLabel(ent?.expiresAtSecs)). Enjoy full Table Intel Pro.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(PokerColors.signalGood)
            } else if ent?.trialAvailable == true {
                Text("Try every Pro stat, leak diagnostic, H2H breakdown, and unlimited opponent note for \(trialDays) days — no charge.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(PokerColors.textMuted)
                Button {
                    Task { await activateTrial() }
                } label: {
                    HStack {
                        Spacer()
                        if busyAction == "trial" {
                            ProgressView().tint(PokerColors.onGold)
                        } else {
                            Text("Start \(trialDays)-Day Free Trial")
                                .font(.system(size: 14.5, weight: .heavy))
                                .foregroundStyle(PokerColors.onGold)
                        }
                        Spacer()
                    }
                    .frame(height: 44)
                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .accessibilityIdentifier("stats_trial_btn")
                .disabled(busyAction != nil)
            } else if ent?.trialUsed == true {
                Text("Your one-time free trial has already been used. Redeem a Hosting Credit pass below anytime.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(PokerColors.textMuted)
            } else if loading {
                HStack(spacing: 8) {
                    ProgressView().tint(PokerColors.gold)
                    Text("Checking eligibility…")
                        .font(.system(size: 12))
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
        }
        .padding(14)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var subscriptionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(title: "App Store Subscription", icon: "crown.fill")
            if !resolvedMonthlySku.isEmpty {
                subscriptionCard(
                    title: "Monthly Pro",
                    subtitle: "Auto-renewing monthly Table Intel Pro access",
                    badge: nil,
                    sku: resolvedMonthlySku,
                    identifier: "stats_pro_subscribe_monthly"
                )
            }
            if !resolvedAnnualSku.isEmpty {
                subscriptionCard(
                    title: "Annual Pro",
                    subtitle: "Auto-renewing yearly Table Intel Pro access",
                    badge: "BEST VALUE",
                    sku: resolvedAnnualSku,
                    identifier: "stats_pro_subscribe_annual"
                )
            }
            Text("Manage or cancel anytime in App Store settings.")
                .font(.system(size: 11))
                .foregroundStyle(PokerColors.textMuted)
        }
        .padding(14)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
        )
        .accessibilityIdentifier("stats_pro_subscriptions_section")
    }

    private func subscriptionCard(
        title: String,
        subtitle: String,
        badge: String?,
        sku: String,
        identifier: String
    ) -> some View {
        let isHighlighted = badge != nil
        let isEnabled = onSubscribeSku != nil && busyAction == nil
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PokerColors.textPrimary)
                    if let badge {
                        Text(badge)
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PokerColors.textMuted)
            }
            Spacer()
            Button {
                onSubscribeSku?(sku)
            } label: {
                Text(onSubscribeSku != nil ? "Subscribe" : "Coming Soon")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(onSubscribeSku != nil ? PokerColors.onGold : PokerColors.textMuted)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(
                        onSubscribeSku != nil ? PokerColors.gold : PokerColors.surfaceElevated,
                        in: Capsule()
                    )
            }
            .disabled(!isEnabled)
            .accessibilityIdentifier(identifier)
        }
        .padding(10)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isHighlighted ? PokerColors.gold.opacity(0.6) : PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var creditPassesSection: some View {
        let passes = (entitlement?.creditPasses.isEmpty == false)
            ? (entitlement?.creditPasses ?? [])
            : [
                StatsCreditPassOption(passKind: "24h", costCenti: 200, durationSecs: 86_400),
                StatsCreditPassOption(passKind: "7d", costCenti: 500, durationSecs: 604_800),
                StatsCreditPassOption(passKind: "30d", costCenti: 1500, durationSecs: 2_592_000),
            ]
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(title: "Redeem with Hosting Credits", icon: "clock.badge.checkmark.fill")
            ForEach(passes) { pass in
                let isPopular = pass.passKind.lowercased() == "7d"
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(pass.displayLabel)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(PokerColors.textPrimary)
                            if isPopular {
                                Text("POPULAR")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(PokerColors.onGold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(PokerColors.gold, in: Capsule())
                            }
                        }
                        Text(pass.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(PokerColors.textMuted)
                    }
                    Spacer()
                    Button {
                        confirmPassTarget = pass
                    } label: {
                        Group {
                            if busyAction == pass.passKind {
                                ProgressView()
                                    .tint(PokerColors.onGold)
                                    .frame(width: 74, height: 34)
                            } else {
                                Text("\(formatCredits(pass.costCenti)) Cr")
                                    .font(.system(size: 12.5, weight: .heavy))
                                    .foregroundStyle(PokerColors.onGold)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                            }
                        }
                        .background(PokerColors.gold, in: Capsule())
                    }
                    .disabled(busyAction != nil)
                }
                .padding(10)
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isPopular ? PokerColors.gold.opacity(0.6) : PokerColors.surfaceElevated, lineWidth: 1)
                )
            }
        }
        .padding(14)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var comparisonCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(title: "Free vs Pro", icon: "checkmark.seal.fill")
            HStack(spacing: 8) {
                Text("Feature")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(PokerColors.textMuted)
                Spacer()
                Text("Free")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(PokerColors.textMuted)
                    .frame(width: 34)
                Text("Pro")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundStyle(PokerColors.gold)
                    .frame(width: 34)
            }
            Divider().overlay(PokerColors.surfaceElevated)
            comparisonRow("VPIP, PFR, BB/100, AF, WTSD, W$SD", free: true, pro: true)
            comparisonRow("Archetype & Tournament Career", free: true, pro: true)
            comparisonRow("Basic Tags (Red, Green, Blue)", free: true, pro: true)
            comparisonRow("Yellow/Purple Tags & Private Notes", free: false, pro: true)
            comparisonRow("3-Bet, C-Bet, Steal & Sizing Splits", free: false, pro: true)
            comparisonRow("Position & Stack-Depth Breakdowns", free: false, pro: true)
            comparisonRow("Showdown vs Non-Showdown BB/100", free: false, pro: true)
            comparisonRow("Head-to-Head, Exploit Tips & Top Leaks", free: false, pro: true)
            comparisonRow("Recent Revealed Showdowns", free: false, pro: true)
        }
        .padding(14)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func comparisonRow(_ title: String, free: Bool, pro: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(PokerColors.textPrimary)
            Spacer()
            Image(systemName: free ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 12))
                .foregroundStyle(free ? PokerColors.textMuted : PokerColors.textMuted.opacity(0.35))
                .frame(width: 34)
            Image(systemName: pro ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 12))
                .foregroundStyle(pro ? PokerColors.gold : PokerColors.textMuted.opacity(0.35))
                .frame(width: 34)
        }
    }

    private var complianceFooter: some View {
        Text("\(complianceNotice.isEmpty ? STATS_COMPLIANCE_DEFAULT_NOTICE : complianceNotice). Hosting Credits unlock analytics features only and carry no cash value.")
            .font(.system(size: 10.5))
            .foregroundStyle(PokerColors.textMuted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func statusBanner(
        _ message: String,
        isError: Bool,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isError ? PokerColors.errorTint : PokerColors.signalGood)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let actionTitle, let onAction {
                Button(action: onAction) {
                    Text(actionTitle)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(PokerColors.onGold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PokerColors.gold, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(
            (isError ? PokerColors.crimsonFold : PokerColors.emeraldAction).opacity(0.18),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private func expiryLabel(_ secs: Int64?) -> String {
        guard let secs, secs > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(secs))
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        fmt.timeStyle = .short
        return " • Ends \(fmt.string(from: date))"
    }

    private func loadData() async {
        loading = true
        defer { loading = false }
        async let entRes = onLoadEntitlement()
        async let balRes = onLoadWalletCenti()
        let (ent, bal) = await (entRes, balRes)
        if case let .success(loaded) = ent {
            entitlement = loaded
            onEntitlementUpdated(loaded)
        } else if case let .failure(err) = ent, entitlement == nil {
            errorMessage = err.userFriendlyMessage(fallback: "Could not load entitlement details.")
        }
        if let bal {
            walletCenti = bal
        }
    }

    private func activateTrial() async {
        busyAction = "trial"
        errorMessage = nil
        successMessage = nil
        defer { busyAction = nil }
        let res = await onStartTrial()
        switch res {
        case let .success(resp):
            entitlement = resp.entitlement
            onEntitlementUpdated(resp.entitlement)
            successMessage = resp.activated
                ? "Your \(trialDays)-day Table Intel Pro trial is now active!"
                : "Trial was already activated previously."
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Could not activate trial.")
        }
    }

    private func redeemPass(_ pass: StatsCreditPassOption) async {
        busyAction = pass.passKind
        errorMessage = nil
        successMessage = nil
        insufficientCredits = false
        defer { busyAction = nil }
        let idemKey = pendingIdempotencyKeys[pass.passKind] ?? UUID().uuidString
        pendingIdempotencyKeys[pass.passKind] = idemKey
        let res = await onRedeemPass(pass.passKind, idemKey)
        switch res {
        case let .success(resp):
            pendingIdempotencyKeys.removeValue(forKey: pass.passKind)
            entitlement = resp.entitlement
            walletCenti = resp.balanceAfterCenti
            onEntitlementUpdated(resp.entitlement)
            let passName = pass.displayLabel.replacingOccurrences(of: " Pass", with: "")
            successMessage = "Activated \(passName) Pro Pass! Balance: \(formatCredits(resp.balanceAfterCenti)) Credits."
        case let .failure(err):
            let is402: Bool = {
                if case let PokerApiError.http(statusCode, msg) = err {
                    if statusCode == 402 { return true }
                    let lower = msg.lowercased()
                    return lower.contains("insufficient") && lower.contains("credit")
                }
                let lower = err.localizedDescription.lowercased()
                return lower.contains("insufficient") && lower.contains("credit")
            }()
            if is402 {
                pendingIdempotencyKeys.removeValue(forKey: pass.passKind)
                insufficientCredits = true
                errorMessage = "Insufficient Hosting Credits for this pass. Top up your balance to redeem."
            } else {
                errorMessage = err.userFriendlyMessage(fallback: "Could not redeem pass.")
            }
        }
    }
}

// MARK: - Player Stats Screen ("My Stats")

struct PlayerStatsScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let remoteConfig: RemoteConfig
    var onOpenBilling: (() -> Void)? = nil
    let onBack: () -> Void

    @State private var selectedFormat: String = "all"
    @State private var selectedVariant: String = "all"
    @State private var selectedClubId: Int64? = nil
    @State private var myClubs: [ClubSummary] = []
    @State private var stats: MyStatsResponse?
    @State private var entitlement: StatsEntitlement?
    @State private var walletCenti: Int64?
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var showPaywall = false
    @State private var activeStatInfo: StatInfoRequest? = nil
    @State private var showStatGuide = false

    private let formatOptions: [(id: String, label: String)] = [
        ("all", "All"),
        ("cash", "Cash"),
        ("tournament", "Tournament"),
    ]

    private let variantOptions: [(id: String, label: String)] = statsVariantFilterOptions

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(PokerColors.surfaceElevated)
            contentArea
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(session.userId)|\(session.serverUrl)") {
            await loadClubs()
        }
        .task(id: "\(selectedFormat)|\(selectedVariant)|\(selectedClubId ?? 0)") {
            await refreshAll()
        }
        .sheet(isPresented: $showPaywall) {
            StatsProPaywallSheetView(
                initialEntitlement: entitlement,
                trialDays: remoteConfig.stats.proTrialDays,
                proMonthlySku: remoteConfig.stats.proMonthlySku,
                proAnnualSku: remoteConfig.stats.proAnnualSku,
                initialWalletCenti: walletCenti,
                complianceNotice: stats?.complianceNotice ?? STATS_COMPLIANCE_DEFAULT_NOTICE,
                onLoadEntitlement: {
                    await api.getStatsEntitlement(serverUrl: session.serverUrl, token: session.accessToken)
                },
                onLoadWalletCenti: {
                    if case let .success(bal) = await api.getWalletCentiCredits(baseUrl: session.serverUrl, authJwt: session.accessToken) {
                        return bal
                    }
                    return nil
                },
                onStartTrial: {
                    await api.startStatsTrial(serverUrl: session.serverUrl, token: session.accessToken)
                },
                onRedeemPass: { kind, idemKey in
                    await api.redeemStatsPass(
                        serverUrl: session.serverUrl,
                        token: session.accessToken,
                        passKind: kind,
                        idempotencyKey: idemKey
                    )
                },
                onOpenBilling: onOpenBilling.map { openBilling in
                    {
                        showPaywall = false
                        openBilling()
                    }
                },
                onEntitlementUpdated: { updated in
                    entitlement = updated
                    Task { await refreshAll() }
                },
                onDismiss: { showPaywall = false }
            )
            .presentationDetents([.large])
        }
        .sheet(item: $activeStatInfo) { req in
            StatInfoSheetView(
                request: req,
                onOpenFullGuide: {
                    activeStatInfo = nil
                    showStatGuide = true
                },
                onDismiss: { activeStatInfo = nil }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showStatGuide) {
            StatGuideSheetView(onDismiss: { showStatGuide = false })
                .presentationDetents([.large])
        }
    }

    private var isProActive: Bool {
        entitlement?.isPro ?? stats?.isPro ?? false
    }

    private var selectedClubName: String? {
        guard let selectedClubId else { return nil }
        return myClubs.first(where: { $0.clubId == selectedClubId })?.name
    }

    @ViewBuilder
    private var headerBar: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(PokerColors.surfaceElevated, in: Circle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("My Stats")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(PokerColors.textPrimary)
                    Button {
                        showPaywall = true
                    } label: {
                        Text(isProActive ? "PRO" : "FREE")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(isProActive ? PokerColors.gold : PokerColors.textMuted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                isProActive ? PokerColors.gold.opacity(0.2) : PokerColors.surfaceElevated,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isProActive ? PokerColors.gold : PokerColors.textMuted.opacity(0.4),
                                    lineWidth: 1
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
                Text("Play Chips • Virtual Chip Win Rate (BB/100)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(PokerColors.textMuted)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                showStatGuide = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12.5, weight: .bold))
                    Text("Guide")
                        .font(.system(size: 11.5, weight: .bold))
                }
                .foregroundStyle(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(PokerColors.gold.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                Task { await refreshAll() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(PokerColors.textMuted)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .disabled(loading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    @ViewBuilder
    private var contentArea: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                filtersBar
                proStatusBannerCard
                if let errorMessage {
                    errorCard(errorMessage)
                } else if loading && stats == nil {
                    loadingCard
                } else if let stats {
                    StatsCareerOverviewCardView(
                        stats: stats,
                        selectedClubName: selectedClubName,
                        minHands: Int64(max(1, remoteConfig.stats.minHandsForArchetype)),
                        onPlayHand: onBack,
                        onInfoTap: { activeStatInfo = $0 }
                    )
                    if stats.proLocked {
                        StatsLockedTeaserCard(
                            title: "Showdown vs Non-Showdown",
                            icon: "chart.line.uptrend.xyaxis",
                            description: "Separate your showdown Play Chips win rate from non-showdown pressure.",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "profit_split") },
                            onUpgrade: { showPaywall = true }
                        )
                        StatsLockedTeaserCard(
                            title: "Preflop, Postflop & Bet Sizing",
                            icon: "rectangle.stack.fill",
                            description: "Track 3-Bet, Fold to C-Bet, Turn Barrel, River Bluff, and sizing buckets across your Play Chips hands.",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "preflop_frequencies") },
                            onUpgrade: { showPaywall = true }
                        )
                        StatsLockedTeaserCard(
                            title: "Positional Breakdown",
                            icon: "circle.grid.3x3.fill",
                            description: "Compare VPIP, PFR, 3-Bet, and Virtual Chip Win Rate (BB/100) from every seat (EP / MP / CO / BTN / SB / BB).",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "positions") },
                            onUpgrade: { showPaywall = true }
                        )
                        StatsLockedTeaserCard(
                            title: "Stack-Depth Splits",
                            icon: "square.3.layers.3d",
                            description: "Measure how your play shifts from short stacks (<15 BB) to deep Play Chips games (100+ BB).",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "stack_depth") },
                            onUpgrade: { showPaywall = true }
                        )
                    } else {
                        if let split = stats.profitSplit {
                            StatsProfitSplitCardView(split: split, handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                        }
                        if let adv = stats.advanced {
                            StatsTendenciesCardView(title: "Preflop & Postflop Tendencies", advanced: adv, handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                        }
                        if let sizing = stats.sizing {
                            StatsSizingCardView(sizing: sizing, handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                        }
                        StatsPositionsCardView(rows: stats.byPosition ?? [], handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                        StatsStackSplitsCardView(rows: stats.byStack ?? [], handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                    }
                    StatsTournamentCareerCardView(tc: stats.tournamentCareer) { activeStatInfo = $0 }
                    if !stats.proLocked {
                        if let leaks = stats.leaks, !leaks.isEmpty {
                            leaksCard(leaks, handsDealt: stats.handsDealt)
                        } else {
                            leaksEmptyOrProgressCard(handsDealt: stats.handsDealt)
                        }
                        StatsShowdownsCardView(showdowns: stats.showdowns ?? [], handsDealt: stats.handsDealt) { activeStatInfo = $0 }
                    } else {
                        StatsLockedTeaserCard(
                            title: "Top Leaks Finder",
                            icon: "exclamationmark.triangle.fill",
                            description: "Surface actionable leaks with estimated BB/100 impact from your Play Chips history.",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "top_leaks") },
                            onUpgrade: { showPaywall = true }
                        )
                        StatsLockedTeaserCard(
                            title: "Recent Revealed Showdowns",
                            icon: "suit.heart.fill",
                            description: "Review your publicly revealed showdown hands with board textures and Play Chips results.",
                            onInfoTap: { activeStatInfo = StatInfoRequest(key: "recent_showdowns") },
                            onUpgrade: { showPaywall = true }
                        )
                    }
                    Text(stats.complianceNotice.isEmpty ? STATS_COMPLIANCE_DEFAULT_NOTICE : stats.complianceNotice)
                        .font(.system(size: 10.5))
                        .foregroundStyle(PokerColors.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 8)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .refreshable {
            await loadClubs()
            await refreshAll()
        }
    }

    @ViewBuilder
    private var filtersBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(formatOptions, id: \.id) { opt in
                    filterChip(title: opt.label, selected: selectedFormat == opt.id) {
                        selectedFormat = opt.id
                    }
                }
                Spacer()
            }
            HStack(spacing: 6) {
                ForEach(variantOptions, id: \.id) { opt in
                    filterChip(title: opt.label, selected: selectedVariant == opt.id) {
                        selectedVariant = opt.id
                    }
                }
                Spacer()
            }
            if !myClubs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "All Clubs", selected: selectedClubId == nil) {
                            selectedClubId = nil
                        }
                        ForEach(myClubs, id: \.clubId) { club in
                            filterChip(title: club.name, selected: selectedClubId == club.clubId) {
                                selectedClubId = club.clubId
                            }
                        }
                    }
                }
            }
        }
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? PokerColors.gold : PokerColors.surfaceDark, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(selected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var proStatusBannerCard: some View {
        let isPro = isProActive
        let expiryText: String? = {
            guard let secs = entitlement?.expiresAtSecs, secs > 0 else { return nil }
            let remaining = secs - Int64(Date().timeIntervalSince1970)
            if remaining <= 0 { return "Expired" }
            let days = remaining / 86_400
            let hours = (remaining % 86_400) / 3_600
            let mins = (remaining % 3_600) / 60
            if days >= 2 { return "\(days)d \(hours)h left" }
            if days == 1 { return "1d \(hours)h left" }
            if hours >= 1 { return "\(hours)h \(mins)m left" }
            return "\(max(1, mins))m left"
        }()
        let tierLabel: String = {
            switch (entitlement?.tier ?? "trial").lowercased() {
            case "trial": return "Trial"
            case "pass_24h": return "24h Pass"
            case "pass_7d": return "7d Pass"
            case "pass_30d": return "30d Pass"
            case "credit_pass": return "Credit Pass"
            case "monthly", "pro_monthly": return "Monthly"
            case "annual", "pro_annual": return "Annual"
            case "pro": return "Pro"
            default: return (entitlement?.tier ?? "Trial").replacingOccurrences(of: "_", with: " ").capitalized
            }
        }()
        Button {
            showPaywall = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(PokerColors.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isPro ? "Table Intel Pro • \(tierLabel)" : "Upgrade to Table Intel Pro")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(isPro ? PokerColors.gold : PokerColors.textPrimary)
                    Text(
                        isPro
                            ? (expiryText.map { "Active — \($0). Tap to extend." } ?? "All advanced analytics & scouting unlocked.")
                            : (entitlement?.trialAvailable == true
                                ? "Start your \(remoteConfig.stats.proTrialDays)-day free trial or use Hosting Credits."
                                : "Unlock leaks, splits, Vs You & written notes.")
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(PokerColors.textMuted)
                }
                Spacer()
                if !isPro {
                    Text(entitlement?.trialAvailable == true ? "Try Free" : "Upgrade")
                        .font(.system(size: 11.5, weight: .heavy))
                        .foregroundStyle(PokerColors.onGold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityIdentifier("stats_unlock_pass_btn")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(isPro ? PokerColors.emeraldAction.opacity(0.16) : PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isPro ? PokerColors.gold : PokerColors.gold.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func leaksCard(_ leaks: [StatsHeroLeak], handsDealt: Int64) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Top Leaks",
                icon: "exclamationmark.triangle.fill",
                subtitle: "Auto-detected",
                isProBadge: true,
                onInfoTap: { activeStatInfo = StatInfoRequest(key: "top_leaks", handsDealt: handsDealt) }
            )
            ForEach(leaks) { leak in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(leak.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PokerColors.textPrimary)
                        Spacer()
                        if !leak.estimatedImpact.isEmpty {
                            Text(leak.estimatedImpact)
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(PokerColors.signalFair)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(PokerColors.signalFair.opacity(0.14), in: Capsule())
                        }
                    }
                    Text(leak.body)
                        .font(.system(size: 12))
                        .foregroundStyle(PokerColors.textMuted)
                }
                .padding(10)
                .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PokerColors.signalFair.opacity(0.28), lineWidth: 1))
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private func showdownsCard(_ showdowns: [ShowdownSampleView], handsDealt: Int64) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Recent Showdowns",
                icon: "suit.heart.fill",
                subtitle: "\(showdowns.count) revealed",
                isProBadge: true,
                onInfoTap: { activeStatInfo = StatInfoRequest(key: "recent_showdowns", handsDealt: handsDealt) }
            )
            ForEach(showdowns.prefix(15)) { sample in
                StatsShowdownRowView(sample: sample)
            }
        }
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private func leaksEmptyOrProgressCard(handsDealt: Int64) -> some View {
        let minHands = Int64(max(1, remoteConfig.stats.minHandsForArchetype))
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Top Leaks",
                icon: "exclamationmark.triangle.fill",
                subtitle: "Auto-detected",
                isProBadge: true,
                onInfoTap: { activeStatInfo = StatInfoRequest(key: "top_leaks", handsDealt: handsDealt) }
            )
            if handsDealt < minHands {
                let progress = min(max(handsDealt, 0), minHands)
                ProgressView(value: Double(progress), total: Double(minHands))
                    .tint(PokerColors.gold)
                Text("\(progress) / \(minHands) hands to unlock Archetype & Leaks")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
            } else {
                Text("No major leaks flagged in this sample yet. Keep building hand volume!")
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private func showdownsEmptyCard(handsDealt: Int64) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Recent Showdowns",
                icon: "suit.heart.fill",
                subtitle: "0 revealed",
                isProBadge: true,
                onInfoTap: { activeStatInfo = StatInfoRequest(key: "recent_showdowns", handsDealt: handsDealt) }
            )
            Text("No revealed showdown hands yet in this filter.")
                .font(.system(size: 12))
                .foregroundStyle(PokerColors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private var proUpgradeCtaCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.open.fill")
                    .foregroundStyle(PokerColors.gold)
                Text("Unlock Full Table Intel Pro")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(PokerColors.textPrimary)
            }
            Text("Access Showdown vs Non-Showdown BB/100, Preflop & Postflop Frequencies, Bet Sizing, Positional & Stack-Depth Splits, Top Leaks, Recent Showdowns, H2H scouting, and unlimited opponent notes.")
                .font(.system(size: 12))
                .foregroundStyle(PokerColors.textMuted)
            Button {
                showPaywall = true
            } label: {
                Text(entitlement?.trialAvailable == true ? "Start \(remoteConfig.stats.proTrialDays)-Day Free Trial or Redeem Pass" : "View Pro Passes")
                    .font(.system(size: 13.5, weight: .heavy))
                    .foregroundStyle(PokerColors.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stats_unlock_pass_btn")
        }
        .padding(14)
        .background(PokerColors.feltCenter.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1))
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(PokerColors.gold)
            Text("Loading your Play Chips stats…")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PokerColors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func errorCard(_ msg: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 26))
                .foregroundStyle(PokerColors.textMuted)
            Text(msg)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PokerColors.errorTint)
                .multilineTextAlignment(.center)
            Button("Retry") {
                Task { await refreshAll() }
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(PokerColors.onGold)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(PokerColors.gold, in: Capsule())
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func loadClubs() async {
        let cached = SessionStore().savedClubs(serverUrl: session.serverUrl).filter { $0.isActive }
        if myClubs.isEmpty && !cached.isEmpty {
            myClubs = cached
        }
        if case let .success(clubList) = await api.listClubs(serverUrl: session.serverUrl, token: session.accessToken) {
            SessionStore().replaceSavedClubs(clubList, serverUrl: session.serverUrl)
            let active = clubList.filter { $0.isActive }
            myClubs = active
            if let currentId = selectedClubId, !active.contains(where: { $0.clubId == currentId }) {
                selectedClubId = nil
            }
        }
    }

    private func refreshAll() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        async let statsTask = api.getMyStats(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: selectedClubId,
            variant: selectedVariant,
            format: selectedFormat
        )
        async let entTask = api.getStatsEntitlement(
            serverUrl: session.serverUrl,
            token: session.accessToken
        )
        async let balTask = api.getWalletCentiCredits(
            baseUrl: session.serverUrl,
            authJwt: session.accessToken
        )
        let (statsRes, entRes, balRes) = await (statsTask, entTask, balTask)
        switch statsRes {
        case let .success(loaded):
            stats = loaded
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Could not load stats.")
        }
        if case let .success(loadedEnt) = entRes {
            entitlement = loadedEnt
        }
        if case let .success(bal) = balRes {
            walletCenti = bal
        }
    }
}

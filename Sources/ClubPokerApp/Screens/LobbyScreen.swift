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
    let onOpenTable: (_ tableIdOrCode: String, _ roomCode: String?, _ tableName: String?, _ numericTableId: Int64?) -> Void
    let onOpenClubs: () -> Void
    var onSelectClub: (ClubSummary) -> Void = { _ in }
    let onOpenBilling: () -> Void
    let onOpenGrievance: () -> Void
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

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            ScrollView {
                LazyVStack(spacing: 14) {
                    if hasLoadedLobby && myClubs.isEmpty && activeTables.isEmpty {
                        quickSeatHeroCard
                    }
                    myClubsSection
                    tablesSectionHeader
                    primaryActionRow

                    if let activeNotice = infoNotice ?? lobbyNotice {
                        HStack(spacing: 8) {
                            Text(activeNotice)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(PokerColors.gold)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                infoNotice = nil
                                onDismissLobbyNotice()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(PokerColors.textMuted)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(PokerColors.surfaceDark)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                        )
                    }

                    if let statusError {
                        let isBillingErr = statusError.localizedCaseInsensitiveContains("credit") ||
                            statusError.localizedCaseInsensitiveContains("wallet")
                        HStack(spacing: 8) {
                            Text(statusError)
                                .font(.system(size: 12))
                                .foregroundColor(PokerColors.errorTint)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if isBillingErr {
                                Button {
                                    self.statusError = nil
                                    onOpenBilling()
                                } label: {
                                    Text("Top Up")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(PokerColors.onGold)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(PokerColors.gold, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                self.statusError = nil
                            } label: {
                                Text("×")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(PokerColors.textMuted)
                                    .padding(.horizontal, 4)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(PokerColors.crimsonFold.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(PokerColors.crimsonFold.opacity(0.55), lineWidth: 1)
                        )
                    }

                    tableTabsHeader
                    tablesListSection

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
            if !hasLoadedLobby && myClubs.isEmpty {
                let cached = SessionStore().savedClubs(serverUrl: session.serverUrl)
                if !cached.isEmpty {
                    myClubs = cached
                    clubNameById = Dictionary(cached.map { ($0.clubId, $0.name) }, uniquingKeysWith: { first, _ in first })
                }
            }
            Task { await refreshLobbyAsync() }
        }
        .sheet(isPresented: $showAccountMenu) {
            LobbyAccountMenuSheet(
                displayName: session.displayName,
                walletLabel: formatLobbyWalletLabel(walletCenti),
                onOpenWallet: {
                    showAccountMenu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenBilling() }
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
            .presentationDetents([.height(412), .medium])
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
                onDeleteAccount: {
                    await onDeleteAccount()
                },
                onDismiss: { showAvatarPicker = false }
            )
        }
        .sheet(isPresented: $showQuickSeatSheet) {
            quickSeatSheetView
                .presentationDetents([.height(activeTables.contains(where: { $0.isQuickSeat }) ? 345 : 260)])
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
                    maxSeats: remoteConfig.quickSeat.defaultMaxSeats,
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

    private var myClubsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                        PokerTableIcon()
                            .frame(width: 20, height: 14)
                    }
                    Text("Tables")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.2)
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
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
        let maxSeats = remoteConfig.quickSeat.defaultMaxSeats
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
                    action: { showTerminatedTab = false }
                )
                tabChip(
                    title: "History (\(terminatedTables.count))",
                    selected: showTerminatedTab,
                    action: { showTerminatedTab = true }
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
                ForEach(terminatedTables, id: \.tableId) { table in
                    terminatedTableRow(table)
                }
            }
        } else if activeTables.isEmpty {
            emptyCard("No active tables yet. Tap 'Host Table' above to start a game.")
        } else {
            ForEach(activeTables, id: \.tableId) { table in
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
                    if let clubId = table.clubId {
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

        async let clubsTask = api.listClubs(serverUrl: session.serverUrl, token: session.accessToken)
        let (walletRes, profileRes, activeRes, termRes, clubsRes) = await (walletTask, profileTask, activeTask, termTask, clubsTask)
        if Task.isCancelled {
            refreshing = false
            return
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

    private var seatCount: Int { maxSeats >= 9 ? 9 : 6 }
    private var gameSummary: String {
        let v: String
        switch variant.lowercased() {
        case "plo4": v = "PLO4"
        case "roe": v = "ROE"
        default: v = "NLH"
        }
        return "\(v) • 10/20 • \(seatCount)-Max"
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

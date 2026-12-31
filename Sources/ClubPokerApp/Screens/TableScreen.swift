import ClubPokerCore
import SwiftUI
import UIKit

public struct TableScreen: View {
    @ObservedObject private var viewModel: TableViewModel
    private let heroDisplayName: String
    private let currentAvatarId: String?
    private let onSaveProfile: (String, String?) async -> Result<UserProfileUpdateResult, Error>
    private let onCheckDisplayName: ((String) async -> Result<DisplayNameCheckResponse, Error>)?
    private let onOpenHandHistory: (_ idOrCode: String, _ tableName: String) -> Void
    private let onOpenTableLedger: (_ idOrCode: String, _ tableName: String) -> Void
    private let onOpenGrievance: () -> Void
    private let onOpenBilling: (() -> Void)?
    private let onOpenStats: (() -> Void)?
    private let onTableEndedNotice: (String) -> Void
    private let onOpenTournamentLobby: (_ clubId: Int64, _ clubName: String, _ tournamentId: Int64, _ isAdminOrManager: Bool) -> Void
    private let isBiometricLocked: Bool
    private let onLeaveTable: () -> Void
    private let remoteConfig: RemoteConfig

    private let prefsStore = UserPreferencesStore()
    private let feedback = PokerFeedbackEngine.shared

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var displayPrefs: GameplayDisplayPrefs
    @State private var settingsOpen = false
    @State private var avatarPickerOpen = false
    @State private var buyInSeatTarget: Int? = nil
    @State private var heroSeatActionsOpen = false
    @State private var topUpOpen = false
    @State private var chatOpen = false
    @State private var floorControlsOpen = false
    @State private var gameSettingsOpen = false
    @State private var buyinRequestsOpen = false
    @State private var showTerminateAlert = false
    @State private var showFairnessSheet = false
    @State private var fairnessCopied = false
    @State private var shareRoomSheetOpen = false
    @State private var showRealFeltGuide = false
    @State private var bottomControlsHeight: CGFloat = 0
    @State private var managerSeatTarget: SeatView? = nil
    @State private var opponentIntelTarget: SeatView? = nil
    @State private var kickConfirmTarget: SeatView? = nil

    @State private var feltEffects: [FeltEffect] = []
    @State private var nextEffectId: Int64 = 1
    @State private var pendingHeroFoldKinematics: (uptime: TimeInterval, kinematics: FoldGestureKinematics)? = nil
    @State private var pendingHeroChipKinematics: (uptime: TimeInterval, kinematics: ChipGestureKinematics)? = nil
    @State private var pendingHeroChipTrain: (uptime: TimeInterval, train: [BetLaunchChipItem])? = nil
    @State private var lastBoardCount: Int = 0
    @State private var lastBoardBCount: Int = 0
    @State private var lastAwardedHandId: UInt64 = 0
    @State private var recentChatEmojis: [String] = []
    @State private var showSitDownGreet: Bool = false
    @State private var didOfferSitDownGreet: Bool = false
    @State private var didAutoLeaveMissingTable: Bool = false
    @State private var isScreenCaptured: Bool = UIScreen.main.isCaptured
    @State private var lastBackgroundTurnAlertToken: UInt64? = nil

    public init(
        viewModel: TableViewModel,
        heroDisplayName: String,
        currentAvatarId: String?,
        onSaveProfile: @escaping (String, String?) async -> Result<UserProfileUpdateResult, Error>,
        onCheckDisplayName: ((String) async -> Result<DisplayNameCheckResponse, Error>)? = nil,
        onOpenHandHistory: @escaping (_ idOrCode: String, _ tableName: String) -> Void,
        onOpenTableLedger: @escaping (_ idOrCode: String, _ tableName: String) -> Void,
        onOpenGrievance: @escaping () -> Void,
        onOpenBilling: (() -> Void)? = nil,
        onOpenStats: (() -> Void)? = nil,
        onTableEndedNotice: @escaping (String) -> Void = { _ in },
        remoteConfig: RemoteConfig = .default,
        onOpenTournamentLobby: @escaping (_ clubId: Int64, _ clubName: String, _ tournamentId: Int64, _ isAdminOrManager: Bool) -> Void = { _, _, _, _ in },
        isBiometricLocked: Bool = false,
        onLeaveTable: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.heroDisplayName = heroDisplayName
        self.currentAvatarId = currentAvatarId
        self.onSaveProfile = onSaveProfile
        self.onCheckDisplayName = onCheckDisplayName
        self.onOpenHandHistory = onOpenHandHistory
        self.onOpenTableLedger = onOpenTableLedger
        self.onOpenGrievance = onOpenGrievance
        self.onOpenBilling = onOpenBilling
        self.onOpenStats = onOpenStats
        self.onTableEndedNotice = onTableEndedNotice
        self.remoteConfig = remoteConfig
        self.onOpenTournamentLobby = onOpenTournamentLobby
        self.isBiometricLocked = isBiometricLocked
        self.onLeaveTable = onLeaveTable
        _displayPrefs = State(initialValue: UserPreferencesStore().loadDisplayPrefs())
    }

    private var useDockedChatSidebar: Bool {
        horizontalSizeClass == .regular && chatOpen && !displayPrefs.chatFloatingEnabled
            && !state.takenOverByOtherDevice && state.tableLoadError == nil
    }

    private var useFloatingChat: Bool {
        horizontalSizeClass == .regular && displayPrefs.chatFloatingEnabled
    }

    private var keepTableScreenAwake: Bool {
        shouldKeepTableScreenAwake(
            isForegroundActive: scenePhase == .active,
            tableTerminated: state.tableTerminated,
            takenOverByOtherDevice: state.takenOverByOtherDevice,
            hasTableLoadError: state.tableLoadError != nil,
            biometricLocked: isBiometricLocked
        )
    }

    private var state: TableUiState {
        viewModel.uiState
    }

    private var tableShareText: String {
        let raw = state.serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBase = canonicalShareBaseUrl(raw.isEmpty ? ServerEnvironment.defaultServerUrl : raw)
        let code = state.roomCode ?? state.tableIdOrCode
        return "Join my Ace Kicker table: \(resolvedBase)/t/\(code)"
    }

    public var body: some View {
        attachSecondarySheetsAndAlerts(
            to: attachPrimarySheets(
                to: attachLifecycleHandlers(to: rootZStack)
            )
        )
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder
    private var rootZStack: some View {
        ZStack {
            PokerColors.deepBg.ignoresSafeArea()

            VStack(spacing: 0) {
                tableTopBar

                if state.isTournamentMode {
                    tournamentHudStrip
                }

                if let rail = computeRailModeSummary(state: state) {
                    finalTableRailBar(rail)
                }

                HStack(spacing: 0) {
                    realWorldLayout
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .top) {
                        noticeBannersSlot
                            .frame(maxWidth: 600)
                            .zIndex(30)
                    }

                    if useDockedChatSidebar {
                        chatContentView(isFloating: false)
                            .frame(width: 310)
                            .frame(maxHeight: .infinity)
                            .background(PokerColors.surfaceDark)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(PokerColors.gold.opacity(0.25))
                                    .frame(width: 1)
                            }
                            .onAppear {
                                viewModel.loadBlockedUsers()
                            }
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
            .onPreferenceChange(BottomControlsHeightPreferenceKey.self) { height in
                if height > 0 {
                    bottomControlsHeight = height
                }
            }

            if !state.takenOverByOtherDevice && state.tableLoadError == nil && !(chatOpen && horizontalSizeClass == .regular) {
                let fallbackBottom: CGFloat = 260
                let resolvedBottomPadding = (bottomControlsHeight > 0 ? bottomControlsHeight : fallbackBottom) + 8
                FloatingChatOverlayView(
                    bottomPadding: resolvedBottomPadding,
                    onLeft: displayPrefs.chatFabOnLeft,
                    unreadCount: state.unreadChatCount,
                    chatMuted: displayPrefs.chatMuted,
                    previewMessage: state.latestChatPreview,
                    chatOpen: chatOpen,
                    hapticsEnabled: displayPrefs.hapticsEnabled,
                    onSnapSide: { left in
                        prefsStore.setChatFabOnLeft(left)
                        displayPrefs.chatFabOnLeft = left
                    },
                    onOpenChat: { chatOpen = true },
                    onDismissPreview: { viewModel.dismissChatPreview() },
                    onSendReaction: { viewModel.sendChatReaction($0) },
                    showQuickGreet: showSitDownGreet && !displayPrefs.chatMuted && !chatOpen,
                    onSendQuickGreet: {
                        withAnimation(.easeOut(duration: 0.16)) { showSitDownGreet = false }
                        viewModel.sendChatText("Hi all! Good luck!")
                    }
                )
            }

            if chatOpen && useFloatingChat && !state.takenOverByOtherDevice && state.tableLoadError == nil {
                FloatingChatPanelView(
                    initialNormX: displayPrefs.chatFloatingPosX,
                    initialNormY: displayPrefs.chatFloatingPosY,
                    initialWidth: displayPrefs.chatFloatingWidth,
                    initialHeight: displayPrefs.chatFloatingHeight,
                    onPositionChanged: { normX, normY in
                        prefsStore.setChatFloatingPosition(normX: normX, normY: normY)
                        displayPrefs.chatFloatingPosX = normX
                        displayPrefs.chatFloatingPosY = normY
                    },
                    onSizeChanged: { width, height in
                        prefsStore.setChatFloatingSize(width: width, height: height)
                        displayPrefs.chatFloatingWidth = width
                        displayPrefs.chatFloatingHeight = height
                    }
                ) { onDragChanged, onDragEnded in
                    chatContentView(
                        isFloating: true,
                        onDragChanged: onDragChanged,
                        onDragEnded: onDragEnded
                    )
                }
                .onAppear {
                    viewModel.loadBlockedUsers()
                }
                .zIndex(50)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }

            if showRealFeltGuide && !state.takenOverByOtherDevice && state.tableLoadError == nil {
                RealFeltGuideOverlayView {
                    showRealFeltGuide = false
                    prefsStore.markRealFeltGuideSeen()
                    displayPrefs.hasSeenRealFeltGuide = true
                }
                .zIndex(90)
            }

            if state.takenOverByOtherDevice || state.tableLoadError != nil {
                blockingOverlay
            }
        }
    }

    @ViewBuilder
    private func chatContentView(
        isFloating: Bool,
        onDragChanged: ((CGSize) -> Void)? = nil,
        onDragEnded: ((CGSize) -> Void)? = nil
    ) -> some View {
        let visibleChat = state.chatMessages.filter { !viewModel.blockedUserIds.contains($0.senderUserId) }
        OneHandedChatSheetView(
            messages: visibleChat,
            heroUserId: state.heroUserId,
            isHeroTurn: state.isHeroTurn,
            chatMuted: displayPrefs.chatMuted,
            hapticsEnabled: displayPrefs.hapticsEnabled,
            blockedCount: viewModel.blockedUserIds.count,
            onToggleMute: { muted in
                prefsStore.setChatMuted(muted)
                displayPrefs.chatMuted = muted
                viewModel.setChatMuted(muted)
            },
            onDismiss: { chatOpen = false },
            onSendText: { viewModel.sendChatText($0) },
            onSendReaction: { viewModel.sendChatReaction($0) },
            onReportMessage: { msg in
                await viewModel.reportChatMessage(msg)
            },
            onBlockUser: { targetId in
                await viewModel.blockUser(targetId)
            },
            onUnblockAll: {
                await viewModel.unblockAllUsers()
            },
            isFloating: isFloating,
            canFloat: horizontalSizeClass == .regular,
            onToggleFloating: {
                let next = !displayPrefs.chatFloatingEnabled
                prefsStore.setChatFloatingEnabled(next)
                withAnimation(.easeOut(duration: 0.2)) {
                    displayPrefs.chatFloatingEnabled = next
                }
            },
            onDragChanged: onDragChanged,
            onDragEnded: onDragEnded,
            contextualPhrases: ChatQuickReplies.contextualPhrases(
                street: state.street,
                isAllInRunout: state.isAllInRunout,
                ritOffered: state.ritOffered,
                hasAwards: !state.lastAwards.isEmpty
            ),
            recentEmojis: recentChatEmojis,
            onRecordEmoji: { emoji in
                prefsStore.recordRecentChatEmoji(emoji)
                recentChatEmojis = prefsStore.loadRecentChatEmojis()
            }
        )
        .onAppear {
            recentChatEmojis = prefsStore.loadRecentChatEmojis()
            viewModel.applyRemoteConfig(remoteConfig)
            if state.lastBuyInAmount == nil {
                let tableKey = state.numericTableId.map(String.init) ?? state.tableIdOrCode
                if let saved = prefsStore.loadTableLastBuyIn(tableKey: tableKey)
                    ?? prefsStore.loadTableLastBuyIn(tableKey: state.tableIdOrCode)
                {
                    viewModel.recordLastBuyInAmount(saved)
                }
            }
        }
        .onChange(of: state.numericTableId) { _, newId in
            guard state.lastBuyInAmount == nil, let newId else { return }
            if let saved = prefsStore.loadTableLastBuyIn(tableKey: String(newId))
                ?? prefsStore.loadTableLastBuyIn(tableKey: state.tableIdOrCode)
            {
                viewModel.recordLastBuyInAmount(saved)
            }
        }
        .onChange(of: state.lastBuyInAmount) { _, newAmt in
            guard let newAmt, newAmt > 0 else { return }
            let tableKey = state.numericTableId.map(String.init) ?? state.tableIdOrCode
            prefsStore.saveTableLastBuyIn(tableKey: tableKey, amount: newAmt)
            if state.tableIdOrCode != tableKey {
                prefsStore.saveTableLastBuyIn(tableKey: state.tableIdOrCode, amount: newAmt)
            }
        }
        .task(id: remoteConfig) {
            viewModel.applyRemoteConfig(remoteConfig)
        }
    }

    private var quickSeatReloadAmount: Int64 {
        resolveQuickReloadAmount(
            lastBuyInAmount: state.lastBuyInAmount,
            minBuyin: state.minBuyin,
            maxBuyin: state.maxBuyin,
            fallbackAmount: remoteConfig.quickSeat.reloadAmount
        )
    }

    private var cashRebuyLabel: String {
        if state.isQuickSeat {
            return "Reload \(quickSeatReloadAmount.formatted())"
        }
        return "Rebuy Chips"
    }

    private func performCashRebuy() {
        if state.isQuickSeat {
            viewModel.reloadQuickSeatChips(amount: quickSeatReloadAmount)
        } else {
            topUpOpen = true
        }
    }

    @ViewBuilder
    private var realWorldLayout: some View {
        RealWorldSplitTableLayout(
            state: state,
            displayPrefs: displayPrefs,
            feedback: feedback,
            onAction: { kind, amt in
                cancelLocalTurnAlertAndReset()
                viewModel.sendAction(kind, amount: amt)
            },
            onActivateTimebank: {
                viewModel.activateTimebank()
            },
            onSitBackIn: {
                viewModel.toggleSitOut(false)
            },
            onOpenGuide: {
                showRealFeltGuide = true
            },
            onRit: { accept in
                viewModel.respondRit(accept: accept)
            },
            onShowCards: { mask, customMask in
                viewModel.showCards(mask: mask, customMask: customMask)
            },
            onRabbitHunt: {
                viewModel.requestRabbitHunt()
            },
            onOpenTopUp: {
                performCashRebuy()
            },
            rebuyCtaLabel: cashRebuyLabel,
            onSaveWheelPosition: { nx, ny in
                prefsStore.setRadialWheelPosition(normX: nx, normY: ny)
                displayPrefs.radialWheelPosX = nx
                displayPrefs.radialWheelPosY = ny
            },
            onSetPreAction: { kind, expectedBet in
                viewModel.setPreAction(kind, expectedBet: expectedBet)
            },
            onHeroFoldKinematics: { kin in
                pendingHeroFoldKinematics = (ProcessInfo.processInfo.systemUptime, kin)
            },
            onHeroChipActionKinematics: { kin in
                pendingHeroChipKinematics = (ProcessInfo.processInfo.systemUptime, kin)
            },
            onHeroChipTrain: { train in
                pendingHeroChipTrain = (ProcessInfo.processInfo.systemUptime, train)
            },
            maskHoleCardsForScreenCapture: shouldMaskHoleCardsForScreenCapture(
                isCaptured: isScreenCaptured,
                privacyEnabled: displayPrefs.tableScreenPrivacy
            ),
            tableContent: {
                tableArenaView
            }
        )
    }

    @ViewBuilder
    private func attachLifecycleHandlers<Content: View>(to content: Content) -> some View {
        content
        .onAppear {
            if state.tableNotFound && !didAutoLeaveMissingTable {
                didAutoLeaveMissingTable = true
                onTableEndedNotice(state.isQuickSeat ? "This Quick Seat table has ended." : "This table has ended.")
                onLeaveTable()
                return
            }
            viewModel.setChatMuted(displayPrefs.chatMuted)
            viewModel.applyRemoteConfig(remoteConfig)
            if !displayPrefs.hasSeenRealFeltGuide &&
                !state.takenOverByOtherDevice &&
                state.tableLoadError == nil
            {
                showRealFeltGuide = true
            }
        }
        .task(id: remoteConfig) {
            viewModel.applyRemoteConfig(remoteConfig)
        }
        .onChange(of: state.tableNotFound) { _, notFound in
            if notFound && !didAutoLeaveMissingTable {
                didAutoLeaveMissingTable = true
                onTableEndedNotice(state.isQuickSeat ? "This Quick Seat table has ended." : "This table has ended.")
                onLeaveTable()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            isScreenCaptured = UIScreen.main.isCaptured
        }
        .onChange(of: chatOpen) { _, open in
            viewModel.setChatOpen(open)
        }
        .onChange(of: HeroTurnCueKey(isHeroTurn: state.isHeroTurn, turnToken: state.turnToken)) { _, key in
            if key.isHeroTurn {
                feedback.play(
                    .yourTurn,
                    playSound: displayPrefs.soundEffectsEnabled,
                    playHaptic: displayPrefs.hapticsEnabled
                )
            }
            syncBackgroundTurnAlert()
            syncLiveActivity()
        }
        .onChange(of: scenePhase) { _, newPhase in
            feedback.setForegroundActive(newPhase == .active)
            syncBackgroundTurnAlert()
            if newPhase == .active {
                syncLiveActivity()
            }
        }
        .onChange(of: liveActivityTriggerKey) { _, _ in
            syncLiveActivity()
        }
        .onAppear {
            feedback.setForegroundActive(scenePhase == .active)
            UIApplication.shared.isIdleTimerDisabled = keepTableScreenAwake
            syncLiveActivity()
        }
        .onChange(of: keepTableScreenAwake) { _, keepAwake in
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            cancelLocalTurnAlertAndReset()
            endLiveActivity()
        }
        .onChange(of: state.handId) { _, _ in
            lastBoardCount = state.boardA.count
            lastBoardBCount = state.boardB.count
            pendingHeroFoldKinematics = nil
            pendingHeroChipKinematics = nil
            pendingHeroChipTrain = nil
        }
        .onChange(of: state.boardA.count) { _, newCount in
            if newCount > lastBoardCount {
                feedback.play(
                    state.isAllInRunout ? .sweatReveal : .cardDeal,
                    playSound: displayPrefs.soundEffectsEnabled,
                    playHaptic: state.isAllInRunout && displayPrefs.hapticsEnabled
                )
            }
            lastBoardCount = newCount
        }
        .onChange(of: state.boardB.count) { _, newCount in
            if newCount > lastBoardBCount && state.isAllInRunout {
                feedback.play(
                    .sweatReveal,
                    playSound: displayPrefs.soundEffectsEnabled,
                    playHaptic: displayPrefs.hapticsEnabled
                )
            }
            lastBoardBCount = newCount
        }
        .task(id: "\(state.handId)_\(state.isAllInRunout)_\(state.isPaused)_\(state.boardA.count)_\(state.boardB.count)") {
            let awaitingBoard = state.boardA.count < 5 || (state.isDoubleBoard && state.boardB.count < 5)
            guard state.isAllInRunout, !state.isPaused, awaitingBoard else { return }
            try? await Task.sleep(nanoseconds: 520_000_000)
            guard !Task.isCancelled else { return }
            feedback.play(
                .sweatPulse,
                playSound: displayPrefs.soundEffectsEnabled,
                playHaptic: displayPrefs.hapticsEnabled
            )
        }
        .onReceive(viewModel.actionEffectEvents) { event in
            let seatIdx = event.seat
            let isOpponent = seatIdx != state.heroSeat?.seat
            let nowUptime = ProcessInfo.processInfo.systemUptime
            switch event.kind {
            case .check:
                pushFeltEffect(.checkKnock(seatIdx: seatIdx))
                if isOpponent {
                    feedback.play(.checkKnock, playSound: displayPrefs.soundEffectsEnabled, playHaptic: false)
                }
            case .fold:
                let kin: FoldGestureKinematics
                if !isOpponent {
                    let pending = pendingHeroFoldKinematics
                    pendingHeroFoldKinematics = nil
                    if let pending, nowUptime - pending.uptime <= 2.5 {
                        kin = pending.kinematics
                    } else {
                        kin = .defaultSubtle
                    }
                } else {
                    kin = .defaultSubtle
                }
                pushFeltEffect(.cardMuck(seatIdx: seatIdx, kinematics: kin))
                if isOpponent {
                    feedback.play(.foldMuck, playSound: displayPrefs.soundEffectsEnabled, playHaptic: false)
                }
            case .allIn, .call, .bet, .raiseTo:
                let bb = max(1, state.bigBlind)
                let seatBet = state.seats.first(where: { $0.seat == seatIdx })?.streetBet ?? 0
                let isAllIn = event.kind == .allIn
                let resolvedAmount = resolveChipFlightAmount(
                    seatStreetBet: seatBet,
                    actionAmount: event.amount,
                    currentBet: state.currentBet,
                    bigBlind: bb,
                    isAllIn: isAllIn
                )
                let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
                let effMinBuyin: Int64 = isTourney ? 0 : state.minBuyin
                let effMaxBuyin: Int64 = isTourney ? 0 : state.maxBuyin
                let priorPot = state.potTotal > 0 ? max(bb, state.potTotal - resolvedAmount) : 0
                let chipColor = pokerBetChipColor(
                    amount: resolvedAmount,
                    bigBlind: bb,
                    minBuyin: effMinBuyin,
                    maxBuyin: effMaxBuyin,
                    isOversizedAllIn: isOversizedAllIn(
                        amount: resolvedAmount,
                        potTotal: priorPot,
                        bigBlind: bb,
                        isAllIn: isAllIn
                    ),
                    smallBlind: state.smallBlind
                )
                let defaultKin: ChipGestureKinematics
                switch event.kind {
                case .allIn: defaultKin = .opponentAllIn()
                case .call: defaultKin = .defaultSubtle(isAllIn: false)
                default: defaultKin = .opponentBet()
                }
                let kin: ChipGestureKinematics
                if !isOpponent {
                    let pending = pendingHeroChipKinematics
                    pendingHeroChipKinematics = nil
            pendingHeroChipTrain = nil
                    if let pending, nowUptime - pending.uptime <= 2.5 {
                        kin = pending.kinematics
                    } else {
                        kin = defaultKin
                    }
                } else {
                    kin = defaultKin
                }
                let fallbackTrain = buildBetLaunchChipTrain(
                    betOutColumns: computeBetChipColumns(
                        amount: resolvedAmount,
                        smallBlind: state.smallBlind,
                        bigBlind: bb,
                        maxBuyin: effMaxBuyin
                    ),
                    fallbackColor: chipColor
                )
                let chipTrain: [BetLaunchChipItem]
                if !isOpponent {
                    let pendingTrain = pendingHeroChipTrain
                    pendingHeroChipTrain = nil
                    if let pendingTrain, nowUptime - pendingTrain.uptime <= 2.5 {
                        chipTrain = pendingTrain.train
                    } else {
                        chipTrain = fallbackTrain
                    }
                } else {
                    chipTrain = fallbackTrain
                }
                pushFeltEffect(.chipFlight(seatIdx: seatIdx, isAllIn: isAllIn, chipColor: chipColor, kinematics: kin, chipTrain: chipTrain))
                if isOpponent {
                    let cue: PokerCue
                    switch event.kind {
                    case .allIn: cue = .allIn
                    case .call: cue = .chipCall
                    default: cue = .chipBet
                    }
                    feedback.play(cue, playSound: displayPrefs.soundEffectsEnabled, playHaptic: false)
                }
            case .postStraddle:
                break
            }
        }
        .onChange(of: state.heroSeat != nil) { _, isSeated in
            if isSeated && !didOfferSitDownGreet && !displayPrefs.chatMuted {
                didOfferSitDownGreet = true
                withAnimation(.easeOut(duration: 0.2)) { showSitDownGreet = true }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    withAnimation(.easeOut(duration: 0.2)) { showSitDownGreet = false }
                }
            }
        }
        .onChange(of: state.lastAwards) { _, awards in
            guard !awards.isEmpty, state.handId != lastAwardedHandId else { return }
            lastAwardedHandId = state.handId
            let bb = max(1, state.bigBlind)
            let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
            let effMinBuyin: Int64 = isTourney ? 0 : state.minBuyin
            let effMaxBuyin: Int64 = isTourney ? 0 : state.maxBuyin
            let winners = Set(awards.flatMap(\.winnerSeats))
            for wSeat in winners {
                let winnerAward = awards
                    .filter { $0.winnerSeats.contains(wSeat) }
                    .reduce(Int64(0)) { $0 + $1.amountEach }
                pushFeltEffect(
                    .potSweep(
                        toSeatIdx: wSeat,
                        chipColor: resolvePotSweepChipColor(
                            winnerAwardAmount: winnerAward,
                            potTotal: state.potTotal,
                            bigBlind: bb,
                            minBuyin: effMinBuyin,
                            maxBuyin: effMaxBuyin
                        )
                    )
                )
            }
            let heroWon = state.heroSeat.map { hero in
                awards.contains { $0.winnerSeats.contains(hero.seat) && $0.amountEach > 0 }
            } ?? false
            feedback.play(
                .potWin,
                playSound: displayPrefs.soundEffectsEnabled,
                playHaptic: heroWon && displayPrefs.hapticsEnabled
            )
        }
    }

    private var resolvedNumericTableId: Int64 {
        state.numericTableId ?? Int64(state.tableIdOrCode) ?? 0
    }

    private var liveActivityTriggerKey: String {
        let seated = state.heroSeat != nil
        let heroStack = state.heroSeat?.stack ?? 0
        let heroBet = state.heroSeat?.streetBet ?? 0
        let toCall = max(0, state.currentBet - heroBet)
        let holeKey = displayPrefs.showLiveActivityCards
            ? encodeLiveActivityCardCodes(state.heroSeat?.holeCards ?? [], maxCount: 5).joined()
            : "hidden"
        let holeCount = state.heroSeat.map { max($0.holeCards.count, Int($0.holeCardCount)) } ?? 0
        let boardKey = encodeLiveActivityCardCodes(state.boardA, maxCount: 5).joined()
        return "\(resolvedNumericTableId)|\(seated)|\(state.tableTerminated)|\(state.isPaused)|\(state.isHeroTurn)|\(state.handId)|\(state.potTotal)|\(toCall)|\(heroStack)|\(holeKey)|\(holeCount)|\(boardKey)|\(state.isDoubleBoard)|\(displayPrefs.fourColorDeck)"
    }

    private func syncLiveActivity() {
        #if canImport(ActivityKit)
        let tid = resolvedNumericTableId
        guard tid > 0 else { return }
        guard let hero = state.heroSeat, !state.tableTerminated else {
            PokerLiveActivityManager.shared.endTableActivity(tableId: tid)
            return
        }
        let toCall = max(0, state.currentBet - hero.streetBet)
        let remSecs = max(0, (state.turnRemainingMs + 999) / 1000)
        let showCards = displayPrefs.showLiveActivityCards
        let holeCodes = showCards ? encodeLiveActivityCardCodes(hero.holeCards, maxCount: 5) : []
        let holeCount = max(hero.holeCards.count, Int(hero.holeCardCount))
        let boardCodes = encodeLiveActivityCardCodes(state.boardA, maxCount: 5)
        PokerLiveActivityManager.shared.upsertTableActivity(
            tableId: tid,
            tableName: state.tableName,
            blindsLabel: "\(state.smallBlind)/\(state.bigBlind)",
            isHeroTurn: state.isHeroTurn,
            toCall: toCall,
            potChips: state.potTotal,
            heroStack: hero.stack,
            remainingSeconds: remSecs,
            handNumber: Int64(truncatingIfNeeded: state.handId),
            isPaused: state.isPaused,
            holeCards: holeCodes,
            holeCardCount: holeCount,
            boardCards: boardCodes,
            isDoubleBoard: state.isDoubleBoard,
            fourColorDeck: displayPrefs.fourColorDeck
        )
        #endif
    }

    private func endLiveActivity() {
        #if canImport(ActivityKit)
        let tid = resolvedNumericTableId
        if tid > 0 {
            PokerLiveActivityManager.shared.endTableActivity(tableId: tid)
        }
        #endif
    }

    private func cancelLocalTurnAlertAndReset() {
        lastBackgroundTurnAlertToken = nil
        let tid = resolvedNumericTableId
        if tid > 0 {
            PushNotificationCoordinator.shared.cancelLocalTurnAlert(tableId: tid)
        }
    }

    private func syncBackgroundTurnAlert() {
        let tid = resolvedNumericTableId
        guard tid > 0 else { return }
        if scenePhase != .active && state.isHeroTurn && !state.tableTerminated && !state.isPaused {
            let token = state.turnToken
            guard lastBackgroundTurnAlertToken != token else { return }
            lastBackgroundTurnAlertToken = token
            let heroBet = state.heroSeat?.streetBet ?? 0
            let toCall = max(0, state.currentBet - heroBet)
            let remSecs = max(0, (state.turnRemainingMs + 999) / 1000)
            PushNotificationCoordinator.shared.scheduleLocalTurnAlert(
                tableId: tid,
                tableName: state.tableName,
                toCall: toCall,
                remainingSeconds: remSecs
            )
        } else {
            cancelLocalTurnAlertAndReset()
        }
    }

    private func attachPrimarySheets<Content: View>(to content: Content) -> some View {
        content
        .sheet(isPresented: Binding(
            get: { buyInSeatTarget != nil && !state.isTournamentMode },
            set: { if !$0 { buyInSeatTarget = nil } }
        )) {
            if let seatIdx = buyInSeatTarget, !state.isTournamentMode {
                let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
                let ratholeActive = state.viewerRatholeMinBuyin > 0 && state.viewerRatholeExpiresAtMs > nowMs
                let ratholeMin = ratholeActive ? state.viewerRatholeMinBuyin : 0
                let safeMin = max(1, max(state.minBuyin, ratholeMin))
                let safeMax = max(safeMin, max(state.maxBuyin, ratholeMin))
                let ratholeRemMins = ratholeActive ? max(1, Int((state.viewerRatholeExpiresAtMs - nowMs + 59_999) / 60_000)) : nil
                BuyInSheet(
                    seatIndex: seatIdx,
                    minBuyin: safeMin,
                    maxBuyin: safeMax,
                    bigBlind: max(1, state.bigBlind),
                    initialBuyIn: prefsStore.computeDefaultBuyIn(minBuyin: safeMin, maxBuyin: safeMax),
                    initialPref: prefsStore.loadBuyInPreference(),
                    requireApproval: state.requireBuyinApproval && !state.canManageTable,
                    ratholeRemainingMinutes: ratholeRemMins,
                    onConfirm: { amount, chosenPref in
                        if let chosenPref {
                            prefsStore.saveBuyInPreference(chosenPref)
                        }
                        buyInSeatTarget = nil
                        viewModel.seatAt(seatIndex: seatIdx, buyin: amount)
                    },
                    onDismiss: { buyInSeatTarget = nil }
                )
                .presentationDetents([.medium])
                .pokerSheetChrome()
                .onAppear {
                    viewModel.refreshTableMetadata()
                }
            }
        }
        .sheet(isPresented: $heroSeatActionsOpen) {
            if let hero = state.heroSeat {
                let heroHudPlayer = state.tableHud?.players.first(where: {
                    $0.isSelf || (state.heroUserId > 0 && $0.userId == state.heroUserId)
                })
                let heroSheetHeight: CGFloat = (state.straddleEnabled ? 410 : 340)
                    + (remoteConfig.stats.enabled ? ((state.tableHud?.isPro ?? false) ? 180 : 135) : 0)
                HeroSeatActionSheet(
                    seat: hero,
                    displayName: resolvedHeroDisplayName,
                    avatarId: currentAvatarId,
                    statsEnabled: remoteConfig.stats.enabled,
                    heroHudPlayer: heroHudPlayer,
                    isProHud: state.tableHud?.isPro ?? false,
                    onOpenStats: (remoteConfig.stats.enabled && onOpenStats != nil) ? {
                        heroSeatActionsOpen = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenStats?() }
                    } : nil,
                    straddleEnabled: state.straddleEnabled,
                    straddleSubtitle: straddleSubtitleText,
                    heroStraddleOptIn: state.heroStraddleOptIn,
                    isTournamentMode: state.isTournamentMode,
                    tournamentActionLabel: state.canTournamentAddon
                        ? "Add-on (+\((state.tournamentLobby?.config.addonChips ?? 0).formatted()))"
                        : (state.canTournamentRebuy
                            ? "Rebuy (+\((state.tournamentLobby?.config.rebuyChips ?? 0).formatted()))"
                            : nil),
                    onTournamentAction: (state.canTournamentAddon || state.canTournamentRebuy) ? {
                        heroSeatActionsOpen = false
                        if state.canTournamentAddon {
                            viewModel.tournamentAddon()
                        } else {
                            viewModel.tournamentRebuy()
                        }
                    } : nil,
                    onToggleStraddle: { enabled in
                        viewModel.toggleStraddle(enabled: enabled)
                    },
                    onTopUp: {
                        heroSeatActionsOpen = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { topUpOpen = true }
                    },
                    onToggleSitOut: {
                        heroSeatActionsOpen = false
                        viewModel.toggleSitOut(hero.status != .sittingOut)
                    },
                    onStandUp: {
                        heroSeatActionsOpen = false
                        if state.isQuickSeat {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                viewModel.leaveQuickSeatTable()
                                onLeaveTable()
                            }
                        } else {
                            viewModel.standUp()
                        }
                    },
                    onDismiss: { heroSeatActionsOpen = false }
                )
                .presentationDetents([.height(heroSheetHeight), .large])
                .pokerSheetChrome()
            }
        }
        .sheet(isPresented: Binding(
            get: { topUpOpen && !state.isTournamentMode },
            set: { if !$0 { topUpOpen = false } }
        )) {
            if let hero = state.heroSeat {
                let safeMax = max(max(1, state.minBuyin), state.maxBuyin)
                let isMidHand = (state.street != .waiting && state.street != .showdown) &&
                    (hero.status == .active || hero.status == .allIn || hero.status == .disconnected)
                TopUpSheet(
                    currentStack: hero.stack,
                    maxBuyin: safeMax,
                    bigBlind: max(1, state.bigBlind),
                    isMidHand: isMidHand,
                    requireApproval: state.requireBuyinApproval && !state.canManageTable,
                    preferredBuyInAmount: state.lastBuyInAmount,
                    onConfirm: { addAmt in
                        topUpOpen = false
                        viewModel.topUp(amount: addAmt)
                    },
                    onDismiss: { topUpOpen = false }
                )
                .presentationDetents([.medium])
                .pokerSheetChrome()
                .onAppear {
                    viewModel.refreshTableMetadata()
                }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { chatOpen && horizontalSizeClass == .compact },
                set: { presented in
                    if !presented && horizontalSizeClass == .compact {
                        chatOpen = false
                    }
                }
            )
        ) {
            chatContentView(isFloating: false)
                .onAppear {
                    viewModel.loadBlockedUsers()
                }
                .presentationDetents([.fraction(0.48), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(PokerColors.sheetBg)
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.48)))
        }
        .sheet(isPresented: $settingsOpen) {
            let canManage = state.canManageTable
            TableSettingsSheet(
                displayPrefs: displayPrefs,
                currentAvatarId: currentAvatarId,
                heroDisplayName: resolvedHeroDisplayName,
                hostedByName: (!state.isQuickSeat && !state.isTournamentMode) ? state.launchedByName : nil,
                straddleEnabled: state.straddleEnabled && state.heroSeat != nil,
                straddleSubtitle: straddleSubtitleText,
                heroStraddleOptIn: state.heroStraddleOptIn,
                statsEnabled: remoteConfig.stats.enabled,
                isFundingOwner: state.isFundingOwner && !state.isQuickSeat,
                canManageFloor: canManage,
                canEndTable: state.canEndTable,
                isTournamentMode: state.isTournamentMode,
                isPaused: state.isPaused,
                canTogglePause: !(state.isPaused && state.pausedZeroBalance && !state.isFundingOwner),
                onOpenAvatarPicker: {
                    settingsOpen = false
                    avatarPickerOpen = true
                },
                onToggleStraddle: { enabled in viewModel.toggleStraddle(enabled: enabled) },
                onToggleHideHoleCards: { next in
                    prefsStore.setHideHoleCardsByDefault(next)
                    displayPrefs.hideHoleCardsByDefault = next
                },
                onToggleFourColor: { next in
                    prefsStore.setFourColorDeck(next)
                    displayPrefs.fourColorDeck = next
                },
                onToggleBigBlinds: { next in
                    prefsStore.setDisplayInBigBlinds(next)
                    displayPrefs.displayInBigBlinds = next
                },
                onToggleShowHandStrength: { next in
                    prefsStore.setShowHandStrength(next)
                    displayPrefs.showHandStrength = next
                },
                onToggleTableScreenPrivacy: { next in
                    prefsStore.setTableScreenPrivacy(next)
                    displayPrefs.tableScreenPrivacy = next
                },
                onToggleShowLiveActivityCards: { next in
                    prefsStore.setShowLiveActivityCards(next)
                    displayPrefs.showLiveActivityCards = next
                },
                onToggleShowTableHud: { next in
                    prefsStore.setShowTableHud(next)
                    displayPrefs.showTableHud = next
                },
                onToggleSound: { next in
                    prefsStore.setSoundEffectsEnabled(next)
                    displayPrefs.soundEffectsEnabled = next
                },
                onToggleHaptics: { next in
                    prefsStore.setHapticsEnabled(next)
                    displayPrefs.hapticsEnabled = next
                },
                onSelectWheelSensitivity: { next in
                    prefsStore.setWheelDialSensitivity(next)
                    displayPrefs.wheelDialSensitivity = next
                },
                onUpdateCustomPreflopPresets: { next in
                    prefsStore.setCustomPreflopPresets(next)
                    displayPrefs.customPreflopPresets = next.sorted()
                },
                onUpdateCustomPostflopPresets: { next in
                    prefsStore.setCustomPostflopPresets(next)
                    displayPrefs.customPostflopPresets = next.sorted()
                },
                onResetBettingWheelPrefs: {
                    prefsStore.resetBettingWheelPrefs()
                    displayPrefs.wheelDialSensitivity = .balanced
                    displayPrefs.customPreflopPresets = defaultPreflopPresets
                    displayPrefs.customPostflopPresets = defaultPostflopPresets
                },
                onOpenRealFeltGuide: {
                    settingsOpen = false
                    showRealFeltGuide = true
                },
                onOpenRefill: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { viewModel.openRefillSheet() }
                },
                onTogglePause: {
                    settingsOpen = false
                    viewModel.togglePause()
                },
                onOpenGameSettings: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { gameSettingsOpen = true }
                },
                onQueueBombPot: {
                    settingsOpen = false
                    viewModel.queueBombPot()
                },
                onOpenFloorControls: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { floorControlsOpen = true }
                },
                onTerminateTable: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { showTerminateAlert = true }
                },
                onOpenGrievance: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenGrievance() }
                },
                onOpenFairness: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { showFairnessSheet = true }
                },
                onOpenStats: (remoteConfig.stats.enabled && onOpenStats != nil) ? {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onOpenStats?() }
                } : nil,
                onLeaveTable: {
                    settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        if state.isQuickSeat {
                            viewModel.leaveQuickSeatTable()
                        }
                        onLeaveTable()
                    }
                },
                onDismiss: { settingsOpen = false }
            )
            .presentationDetents([.large])
            .pokerSheetChrome()
            .onAppear {
                viewModel.refreshTableMetadata()
            }
        }
        .sheet(isPresented: $avatarPickerOpen) {
            PokerAvatarPickerSheet(
                currentAvatarId: currentAvatarId,
                displayName: resolvedHeroDisplayName,
                onSave: onSaveProfile,
                onCheckDisplayName: onCheckDisplayName,
                onDismiss: { avatarPickerOpen = false }
            )
        }
    }

    private func attachSecondarySheetsAndAlerts<Content: View>(to content: Content) -> some View {
        content
        .sheet(isPresented: $gameSettingsOpen) {
            TableGameSettingsSheet(
                initialVariant: state.isRoe ? "roe" : state.variant.label.lowercased(),
                initialSmallBlind: state.smallBlind,
                initialBigBlind: state.bigBlind,
                initialAnte: state.ante,
                initialMinBuyin: state.minBuyin,
                initialMaxBuyin: state.maxBuyin,
                initialAllowUtgStraddle: state.allowUtgStraddle,
                initialAllowMississippiStraddle: state.allowMississippiStraddle,
                initialRequireBuyinApproval: state.requireBuyinApproval,
                onSave: { variant, sb, bb, ante, minB, maxB, utg, miss, reqApproval in
                    await viewModel.updateTableRules(
                        variant: variant,
                        smallBlind: sb,
                        bigBlind: bb,
                        ante: ante,
                        minBuyin: minB,
                        maxBuyin: maxB,
                        allowUtgStraddle: utg,
                        allowMississippiStraddle: miss,
                        requireBuyinApproval: reqApproval
                    )
                },
                onDismiss: { gameSettingsOpen = false }
            )
            .presentationDetents([.large])
            .pokerSheetChrome()
        }
        .sheet(isPresented: $floorControlsOpen) {
            FloorControlsSheet(
                state: state,
                onToggleCoHost: { userId, promote in
                    viewModel.setCoHost(targetUserId: userId, promote: promote)
                },
                onKickPlayer: { userId, seat, ban, reason in
                    viewModel.sendFloorCommand(.kick(KickPlayer(userId: userId, seat: seat, banFromClub: ban, reason: reason)))
                    viewModel.showNotice("Removed seat \(seat + 1)")
                },
                onForceSitOut: { userId, seat in
                    viewModel.sendFloorCommand(.forceSitOut(ForceSitOut(userId: userId, seat: seat)))
                    viewModel.showNotice("Forced seat \(seat + 1) to sit out")
                },
                onAdjustStack: { seat, delta, reason in
                    viewModel.sendFloorCommand(.adjustStack(AdjustStackCmd(seat: seat, delta: delta, reason: reason)))
                    viewModel.showNotice("Adjusted seat \(seat + 1) stack by \(delta >= 0 ? "+\(delta)" : "\(delta)")")
                },
                onRefreshBuyinRequests: {
                    viewModel.listBuyinRequests()
                },
                onDecideBuyinRequest: { reqId, approve in
                    viewModel.decideBuyinRequest(requestId: reqId, approve: approve)
                },
                onDismiss: { floorControlsOpen = false }
            )
            .presentationDetents([.large])
            .pokerSheetChrome()
            .onAppear {
                viewModel.refreshTableMetadata()
                viewModel.listBuyinRequests()
            }
        }
        .sheet(isPresented: Binding(
            get: { buyinRequestsOpen && !state.isTournamentMode },
            set: { if !$0 { buyinRequestsOpen = false } }
        )) {
            BuyinRequestsSheet(
                requests: state.pendingBuyinRequests,
                loading: state.buyinRequestsLoading,
                errorMessage: state.buyinRequestsError,
                decidingIds: state.buyinRequestDecidingIds,
                onRefresh: { viewModel.listBuyinRequests() },
                onDecide: { reqId, approve in viewModel.decideBuyinRequest(requestId: reqId, approve: approve) },
                onDismiss: { buyinRequestsOpen = false }
            )
            .presentationDetents([.medium, .large])
            .pokerSheetChrome()
            .onAppear {
                viewModel.refreshTableMetadata()
                viewModel.listBuyinRequests()
            }
        }
        .sheet(isPresented: Binding(
            get: { state.refillSheetOpen && state.isFundingOwner && !state.isQuickSeat },
            set: { if !$0 { viewModel.closeRefillSheet() } }
        )) {
            InTableRefillSheet(
                walletCenti: state.refillWalletCenti ?? state.lowCreditsAlert?.balanceCentiCredits,
                catalog: state.refillCatalog,
                storeProducts: viewModel.storeProducts,
                loading: state.refillLoading,
                submitting: state.refillSubmitting,
                error: state.refillError,
                pausedForZeroBalance: state.isPaused && state.pausedZeroBalance,
                onDismiss: { viewModel.closeRefillSheet() },
                onRetryLoad: { viewModel.reloadRefillData() },
                onPurchasePack: { pack in viewModel.purchaseRefillPack(pack) },
                onRedeemPromo: { code in
                    viewModel.redeemRefillPromo(
                        code,
                        allowRemotePromo: remoteConfig.billing.promoRedemptionEnabled.ios
                    )
                },
                remoteConfig: remoteConfig
            )
            .presentationDetents([.medium, .large])
            .pokerSheetChrome()
        }
        .sheet(isPresented: Binding(
            get: { opponentIntelTarget != nil || managerSeatTarget != nil },
            set: {
                if !$0 {
                    opponentIntelTarget = nil
                    managerSeatTarget = nil
                }
            }
        )) {
            if let seat = opponentIntelTarget {
                let isTargetCoHost = state.coHostUserIds.contains(seat.userId)
                let isTargetHost = state.isTableHostUser(seat.userId)
                let isTargetClubManager = state.clubManagerUserIds.contains(seat.userId)
                OpponentIntelSheetView(
                    seat: seat,
                    viewModel: viewModel,
                    tableHud: state.tableHud,
                    canManage: state.canManageTable,
                    canManageCoHosts: state.canToggleCoHost(for: seat.userId),
                    isTableHost: isTargetHost,
                    isClubManager: isTargetClubManager,
                    isCoHost: isTargetCoHost,
                    coHostBusy: state.coHostBusyUserId == seat.userId,
                    onToggleCoHost: {
                        viewModel.setCoHost(targetUserId: seat.userId, promote: !isTargetCoHost)
                    },
                    trialDays: remoteConfig.stats.proTrialDays,
                    proMonthlySku: remoteConfig.stats.proMonthlySku,
                    proAnnualSku: remoteConfig.stats.proAnnualSku,
                    onOpenBilling: onOpenBilling,
                    onKick: {
                        opponentIntelTarget = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            kickConfirmTarget = seat
                        }
                    },
                    onForceSitOut: {
                        opponentIntelTarget = nil
                        viewModel.forceSitOut(userId: seat.userId, seat: seat.seat)
                        viewModel.showNotice("Forced seat \(seat.seat + 1) to sit out")
                    },
                    onAdjustStack: { delta, reason in
                        opponentIntelTarget = nil
                        viewModel.adjustStack(seat: seat.seat, delta: delta, reason: reason)
                        viewModel.showNotice("Adjusted seat \(seat.seat + 1) stack by \(delta >= 0 ? "+\(delta)" : "\(delta)")")
                    },
                    onDismiss: { opponentIntelTarget = nil }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .onAppear {
                    viewModel.refreshTableMetadata()
                }
            } else if let seat = managerSeatTarget {
                let isTargetCoHost = state.coHostUserIds.contains(seat.userId)
                let isTargetHost = state.isTableHostUser(seat.userId)
                let isTargetClubManager = state.clubManagerUserIds.contains(seat.userId)
                ManagerSeatActionSheet(
                    seat: seat,
                    canManageCoHosts: state.canToggleCoHost(for: seat.userId),
                    isTableHost: isTargetHost,
                    isClubManager: isTargetClubManager,
                    isCoHost: isTargetCoHost,
                    coHostBusy: state.coHostBusyUserId == seat.userId,
                    onToggleCoHost: {
                        viewModel.setCoHost(targetUserId: seat.userId, promote: !isTargetCoHost)
                    },
                    onKick: {
                        managerSeatTarget = nil
                        kickConfirmTarget = seat
                    },
                    onForceSitOut: {
                        managerSeatTarget = nil
                        viewModel.forceSitOut(userId: seat.userId, seat: seat.seat)
                        viewModel.showNotice("Forced seat \(seat.seat + 1) to sit out")
                    },
                    onAdjustStack: { delta, reason in
                        managerSeatTarget = nil
                        viewModel.adjustStack(seat: seat.seat, delta: delta, reason: reason)
                        viewModel.showNotice("Adjusted seat \(seat.seat + 1) stack by \(delta >= 0 ? "+\(delta)" : "\(delta)")")
                    },
                    onDismiss: { managerSeatTarget = nil }
                )
                .presentationDetents([.medium])
                .onAppear {
                    viewModel.refreshTableMetadata()
                }
            }
        }
        .alert(
            "Kick \(kickConfirmTarget?.displayName ?? "Player")?",
            isPresented: Binding(
                get: { kickConfirmTarget != nil },
                set: { if !$0 { kickConfirmTarget = nil } }
            ),
            presenting: kickConfirmTarget
        ) { target in
            Button("Cancel", role: .cancel) {
                kickConfirmTarget = nil
            }
            Button("Kick (Allow Rejoin)", role: .destructive) {
                viewModel.kickPlayer(userId: target.userId, seat: target.seat, reason: "Removed by table manager")
                viewModel.showNotice("Removed \(target.displayName) from Seat \(target.seat + 1) (rejoin allowed)")
                kickConfirmTarget = nil
            }
        } message: { target in
            Text("This removes \(target.displayName) from Seat \(target.seat + 1) and returns their remaining chips. They are NOT banned and may rejoin an open seat anytime.")
        }
        .alert("End Table?", isPresented: $showTerminateAlert) {
            Button("End Table", role: .destructive) {
                viewModel.terminateTable(onTerminated: onLeaveTable)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If a hand is currently in progress, \"\(state.tableName)\" will finish the hand first and then close and settle all stacks to the ledger. Otherwise it will close immediately. Ledger and hand history are kept.")
        }
        .sheet(isPresented: $showFairnessSheet) {
            let ceremonyMatchesHand = state.handId > 0 && state.seedCeremonyHandId == state.handId
            let liveContext = FairDealLiveHandContext(
                handId: state.handId,
                fairnessHash: state.fairnessHash,
                isQuickSeat: state.isQuickSeat,
                heroParticipatedInShuffle: ceremonyMatchesHand && state.heroParticipatedInShuffle,
                contributorCount: ceremonyMatchesHand ? state.seedCeremonyContributorCount : 0,
                serverSeedCommitHex: ceremonyMatchesHand ? state.serverSeedCommitHex : "",
                heroClientCommitHex: ceremonyMatchesHand ? state.heroClientCommitHex : ""
            )
            FairDealSecuritySheetView(
                liveContext: liveContext,
                onDismiss: { showFairnessSheet = false },
                onOpenHandHistory: {
                    let historyTarget = state.numericTableId.map(String.init) ?? state.tableIdOrCode
                    onOpenHandHistory(historyTarget, state.tableName)
                }
            )
        }
        .sheet(isPresented: Binding(
            get: { state.showTournamentEndSheet && state.isTournamentMode },
            set: { if !$0 { viewModel.dismissTournamentEndSheet() } }
        )) {
            TournamentEndSheetView(
                state: state,
                heroUserId: state.heroUserId,
                onReenter: { viewModel.tournamentReenter() },
                onJoinClub: {
                    if let cid = state.clubId, let tid = state.tournamentId {
                        viewModel.joinClubFromTournament(clubId: cid, tournamentId: tid)
                    }
                },
                onSpectate: { viewModel.dismissTournamentEndSheet() },
                onOpenLobby: {
                    viewModel.dismissTournamentEndSheet()
                    if let cid = state.clubId, let tid = state.tournamentId {
                        let isDir = state.tournamentLobby?.isDirector == true || state.canManageTable
                        onOpenTournamentLobby(cid, state.tournamentName ?? "Tournament", tid, isDir)
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .pokerSheetChrome()
        }
    }

    private var resolvedHeroDisplayName: String {
        if let name = state.heroSeat?.displayName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        let clean = heroDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Player" : clean
    }

    private var straddleSubtitleText: String {
        if state.allowUtgStraddle && state.allowMississippiStraddle {
            return "Auto-post 2×BB on UTG or Button (3+ players)"
        }
        if state.allowMississippiStraddle {
            return "Auto-post 2×BB on the Button (3+ players)"
        }
        return "Auto-post 2×BB under the gun (3+ players)"
    }

    private func pushFeltEffect(_ kind: FeltEffectKind) {
        let id = nextEffectId
        nextEffectId += 1
        feltEffects = Array((feltEffects + [FeltEffect(id: id, kind: kind)]).suffix(12))
    }

    // MARK: - Top Bar

    private var tableTopBar: some View {
        let canManage = state.canManageTable
        let isHandSealed = !state.fairnessHash.isEmpty

        return HStack(spacing: 2) {
            Button {
                onLeaveTable()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .frame(width: 36, height: tableTopBarMinTouchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Leave")

            Button {
                fairnessCopied = false
                showFairnessSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(state.tableName)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(PokerColors.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: isHandSealed ? "checkmark.shield.fill" : "checkmark.shield")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(isHandSealed ? PokerColors.signalGood : PokerColors.textMuted.opacity(0.72))
                            .fixedSize()
                        if state.isRoe {
                            PokerStatusPill(text: "ROE", tone: .gold)
                                .accessibilityLabel("Round of Each mixed game")
                        }
                        if state.isQuickSeat {
                            PokerStatusPill(text: "QUICK SEAT", tone: .gold)
                        }
                    }

                    HStack(spacing: 5) {
                        let badge = state.connectivityBadge
                        let toneStyle: (color: Color, fillAlpha: Double, borderAlpha: Double) = {
                            switch badge.tone {
                            case .good: return (PokerColors.signalGood, 0.16, 0.45)
                            case .fair: return (PokerColors.signalFair, 0.18, 0.50)
                            case .poor: return (PokerColors.signalPoor, 0.20, 0.55)
                            }
                        }()

                        HStack(spacing: 4) {
                            HStack(alignment: .bottom, spacing: 1.5) {
                                let barHeights: [CGFloat] = [4.5, 7, 9.5]
                                ForEach(Array(barHeights.enumerated()), id: \.offset) { idx, height in
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(idx + 1 <= badge.activeBars ? toneStyle.color : toneStyle.color.opacity(0.24))
                                        .frame(width: 2.2, height: height)
                                }
                            }
                            Text(badge.label)
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(toneStyle.color)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(toneStyle.color.opacity(toneStyle.fillAlpha), in: Capsule())
                        .overlay(Capsule().strokeBorder(toneStyle.color.opacity(toneStyle.borderAlpha), lineWidth: 1))
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(badge.accessibilityLabel)

                        let handPart = state.handId > 0 ? "#\(state.handId)" : ""
                        let elapsedPart: String = {
                            guard state.tableCreatedAtMs > 0 else { return "" }
                            let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
                            let diffSec = max(0, (nowMs - state.tableCreatedAtMs) / 1000)
                            let hours = diffSec / 3600
                            let mins = (diffSec % 3600) / 60
                            if hours > 0 {
                                return "\(hours)h\(mins)m"
                            }
                            return "\(max(1, mins))m"
                        }()
                        let trailingMeta = ["\(state.smallBlind)/\(state.bigBlind)", handPart, elapsedPart]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · ")

                        Text(trailingMeta)
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(PokerColors.textMuted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(0)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: tableTopBarMinTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(state.tableName), Fair Deal & Hand Security")

            if canManage && state.pendingBuyinRequestCount > 0 {
                Button {
                    viewModel.listBuyinRequests()
                    buyinRequestsOpen = true
                } label: {
                    Text("Requests (\(state.pendingBuyinRequestCount))")
                        .font(.system(size: 10.5, weight: .heavy).monospacedDigit())
                        .foregroundStyle(PokerColors.onGold)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(PokerColors.gold, in: Capsule())
                        .frame(minHeight: tableTopBarMinTouchTarget)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, 2)
            }

            HStack(spacing: 0) {
                if !state.isQuickSeat && !tableShareText.isEmpty {
                    ShareLink(item: tableShareText) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15.5))
                            .foregroundStyle(PokerColors.gold)
                            .frame(width: 34, height: tableTopBarMinTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Share Table")
                }

                Button {
                    let target = state.numericTableId.map(String.init) ?? state.tableIdOrCode
                    onOpenTableLedger(target, state.tableName)
                } label: {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.system(size: 15.5))
                        .foregroundStyle(PokerColors.gold)
                        .frame(width: 34, height: tableTopBarMinTouchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Table Ledger")

                Button {
                    let target = state.numericTableId.map(String.init) ?? state.tableIdOrCode
                    onOpenHandHistory(target, state.tableName)
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 16))
                        .foregroundStyle(PokerColors.gold)
                        .frame(width: 34, height: tableTopBarMinTouchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Hand History")

                Button {
                    settingsOpen = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(PokerColors.textPrimary)
                        .frame(width: 34, height: tableTopBarMinTouchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Table Settings")
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .background(PokerColors.sheetBg)
        .overlay(alignment: .bottom) {
            PokerHairlineDivider()
        }
    }

    // MARK: - Final-Table Rail Mode Bar

    private func finalTableRailBar(_ rail: RailModeSummary) -> some View {
        let reactions = ["🔥", "👏", "😱", "🏆", "💀"]
        return HStack(spacing: 8) {
            Text(rail.isFinalTable ? "FINAL TABLE" : "RAIL MODE")
                .font(.system(size: 9.5, weight: .black))
                .tracking(0.5)
                .foregroundStyle(PokerColors.deepBg)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(PokerColors.gold, in: Capsule())

            Text("👑 \(rail.leaderName) · \(rail.leaderStack)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                ForEach(reactions, id: \.self) { emoji in
                    Button {
                        if let preset = PresetReaction.fromLabel(emoji) {
                            viewModel.sendChatReaction(preset)
                        } else {
                            viewModel.sendChatText(emoji)
                        }
                    } label: {
                        Text(emoji)
                            .font(.system(size: 13))
                            .frame(width: 26, height: 24)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("React \(emoji)")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(PokerColors.surfaceElevated)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(PokerColors.gold.opacity(0.35))
                .frame(height: 1)
        }
        .accessibilityIdentifier("table_rail_mode_bar")
    }

    // MARK: - Tournament HUD Strip

    private var tournamentHudStrip: some View {
        let hud = state.tournamentHud
        let lvl = hud?.currentLevel ?? state.tournamentLobby?.currentBlinds.level ?? 1
        let sb = hud?.smallBlind ?? state.smallBlind
        let bb = hud?.bigBlind ?? state.bigBlind
        let ante = hud?.ante ?? state.ante
        let bba = hud?.bigBlindAnte ?? state.tournamentLobby?.currentBlinds.bigBlindAnte ?? false
        let isBreak = hud?.isBreak == true || hud?.status == .onBreak || state.tournamentBreak != nil
        let isH4h = hud?.handForHand == true || hud?.status == .handForHand
        let remMs = state.tournamentBreak?.remainingMs ?? hud?.levelRemainingMs ?? state.tournamentLobby?.levelRemainingMs ?? 0
        let totalPlayers = hud?.totalEntries ?? state.tournamentLobby?.totalEntries ?? 0
        let remPlayers = state.tournamentPlayersRemaining
        let heroRank = state.tournamentHeroRank
        let blindsLabel = formatTournamentBlinds(smallBlind: sb, bigBlind: bb, ante: ante, bigBlindAnte: bba, isBreak: isBreak)

        return Button {
            if let cid = state.clubId, let tid = state.tournamentId {
                let isDir = state.tournamentLobby?.isDirector == true || state.canManageTable
                onOpenTournamentLobby(cid, state.tournamentName ?? "Tournament", tid, isDir)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isBreak ? PokerColors.signalFair : PokerColors.gold)

                Text(isBreak ? "BREAK" : "Lvl \(lvl)")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(isBreak ? PokerColors.signalFair : PokerColors.gold)

                Text("• \(blindsLabel)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PokerColors.textPrimary)
                    .lineLimit(1)

                if isH4h {
                    Text("H4H")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(PokerColors.crimsonFold, in: Capsule())
                }

                Spacer(minLength: 4)

                Text(formatTournamentClock(remMs))
                    .font(.system(size: 11.5, weight: .black, design: .monospaced))
                    .foregroundStyle(isBreak ? PokerColors.signalFair : PokerColors.gold)

                if let rank = heroRank, totalPlayers > 0 {
                    Text("• \(rank)/\(remPlayers)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(PokerColors.signalGood)
                } else if totalPlayers > 0 {
                    Text("• \(remPlayers)/\(totalPlayers)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(PokerColors.textMuted)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(PokerColors.textMuted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: 0x0C221A))
            .overlay(alignment: .bottom) {
                Rectangle().fill(PokerColors.gold.opacity(0.28)).frame(height: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Table Arena + Non-Overlapping Notice Slot

    @ViewBuilder
    private var noticeBannersSlot: some View {
        let notice = state.noticeBanner
        let showTransientNotice = notice.map {
            !($0.hasPrefix("Low hosting credits:") && (state.showLowCreditsAlertPill || !state.isFundingOwner))
        } ?? false
        let showDirectorAnn = state.tournamentAnnouncement != nil

        if isScreenCaptured || state.showLowCreditsAlertPill || showTransientNotice || showDirectorAnn {
            VStack(spacing: 4) {
                if isScreenCaptured {
                    HStack(spacing: 6) {
                        Image(systemName: "record.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text("Screen Recording Active")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(Color.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PokerColors.crimsonFold.opacity(0.92), in: Capsule())
                    .accessibilityIdentifier("table_screen_recording_pill")
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let ann = state.tournamentAnnouncement {
                    HStack(spacing: 8) {
                        Image(systemName: "megaphone.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                        Text(ann.message)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            viewModel.dismissTournamentAnnouncement()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PokerColors.onGold)
                                .padding(6)
                        }
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .padding(.vertical, 5)
                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if state.showLowCreditsAlertPill && !state.isQuickSeat, let alert = state.lowCreditsAlert {
                    LowCreditsAlertPillView(
                        alert: alert,
                        onRefill: { viewModel.openRefillSheet() },
                        onDismiss: { viewModel.dismissLowCreditsAlert() }
                    )
                    .transition(.opacity)
                }

                if showTransientNotice, let notice {
                    HStack(spacing: 8) {
                        Text(notice)
                            .font(PokerTypography.labelMedium)
                            .foregroundStyle(PokerColors.gold)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            viewModel.dismissNotice()
                        } label: {
                            Text("OK")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                        }
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .padding(.vertical, 4)
                    .background(Color(hex: 0x182620).opacity(0.94), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                    )
                    .transition(.opacity)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 2)
            .padding(.horizontal, 8)
            .background(PokerColors.deepBg)
            .animation(.easeInOut(duration: 0.14), value: state.showLowCreditsAlertPill)
            .animation(.easeInOut(duration: 0.14), value: showTransientNotice)
        }
    }

    private var tableArenaView: some View {
        let canManage = state.canManageTable
        return ZStack(alignment: .bottom) {
            PortraitPokerFeltView(
                state: state,
                displayPrefs: displayPrefs,
                canManage: canManage,
                statsEnabled: remoteConfig.stats.enabled,
                feltEffects: feltEffects,
                onEffectFinished: { id in
                    feltEffects.removeAll { $0.id == id }
                },
                onToggleBigBlinds: {
                    let next = !displayPrefs.displayInBigBlinds
                    prefsStore.setDisplayInBigBlinds(next)
                    displayPrefs.displayInBigBlinds = next
                },
                onTapEmptySeat: { seatIdx in
                    guard !state.isTournamentMode else { return }
                    buyInSeatTarget = seatIdx
                },
                onTapHeroSeat: {
                    if remoteConfig.stats.enabled {
                        viewModel.refreshTableHud()
                    }
                    heroSeatActionsOpen = true
                },
                onTapOpponentSeat: { seat in
                    if remoteConfig.stats.enabled {
                        opponentIntelTarget = seat
                    } else if canManage {
                        managerSeatTarget = seat
                    }
                },
                onDealNextHand: {
                    viewModel.startHand()
                },
                onResumeTable: {
                    viewModel.pauseTable(false)
                },
                onOpenRefill: {
                    viewModel.openRefillSheet()
                },
                onCancelQueuedAction: {
                    viewModel.cancelQueuedOfflineAction()
                }
            )

            if state.isTournamentMode && !state.tableTerminated && (state.canTournamentRebuy || state.canTournamentAddon) {
                let cfg = state.tournamentLobby?.config
                let rebuyCost = cfg?.buyinChips ?? 0
                let addonCost = (cfg?.addonCostChips ?? 0) > 0 ? (cfg?.addonCostChips ?? 0) : (cfg?.buyinChips ?? 0)
                HStack(spacing: 8) {
                    if state.canTournamentRebuy {
                        Button {
                            viewModel.tournamentRebuy()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 13, weight: .bold))
                                Text(state.tournamentActionBusy ? "Processing…" : "Rebuy (\(rebuyCost.formatted()))")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(PokerColors.gold, in: Capsule())
                            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                        }
                        .disabled(state.tournamentActionBusy)
                    }
                    if state.canTournamentAddon {
                        Button {
                            viewModel.tournamentAddon()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text(state.tournamentActionBusy ? "Processing…" : "Add-on (\(addonCost.formatted()))")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(PokerColors.emeraldAction, in: Capsule())
                            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                        }
                        .disabled(state.tournamentActionBusy)
                    }
                }
                .padding(.bottom, 12)
            }

            if let brk = state.tournamentBreak {
                VStack(spacing: 8) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(PokerColors.gold)
                    Text("TOURNAMENT BREAK")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(PokerColors.gold)
                    Text(formatTournamentClock(brk.remainingMs))
                        .font(.system(size: 32, weight: .black, design: .monospaced))
                        .foregroundStyle(PokerColors.textPrimary)
                    Text(brk.message)
                        .font(.system(size: 12))
                        .foregroundStyle(PokerColors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 20)
                .background(Color(hex: 0x071712).opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .zIndex(25)
            }
        }
        .frame(maxWidth: 720, maxHeight: 760)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)
    }

    // MARK: - Blocking Overlay

    private var blockingOverlay: some View {
        ZStack {
            Color(hex: 0x040A08).opacity(0.80)
                .ignoresSafeArea()

            let isTableEnded = state.tableNotFound || (state.tableTerminated && state.isQuickSeat)
            VStack(spacing: 14) {
                Text(
                    isTableEnded
                        ? "Table Ended"
                        : (state.tableTerminated
                            ? "Table Terminated"
                            : (state.takenOverByOtherDevice ? "Session Taken Over" : "Unable to Load Table"))
                )
                .font(PokerTypography.titleLarge)
                .foregroundStyle(PokerColors.gold)
                .multilineTextAlignment(.center)

                Text(
                    isTableEnded
                        ? ((state.tableLoadError?.isEmpty == false ? state.tableLoadError! : nil)
                            ?? (state.isQuickSeat ? "This Quick Seat table has ended." : "This table has ended."))
                        : (state.takenOverByOtherDevice
                            ? "This seat session was opened on another device. Return to the lobby or reconnect here."
                            : (state.tableLoadError ?? ""))
                )
                .font(PokerTypography.bodyMedium)
                .foregroundStyle(PokerColors.textPrimary)
                .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    if !isTableEnded {
                        if state.tableTerminated {
                            Button {
                                let target = state.numericTableId.map(String.init) ?? state.tableIdOrCode
                                onOpenTableLedger(target, state.tableName)
                            } label: {
                                Text("View Ledger")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(PokerColors.gold)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                                    )
                            }
                        } else {
                            Button {
                                viewModel.retryConnection()
                            } label: {
                                Text(state.takenOverByOtherDevice ? "Reconnect" : "Retry")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(PokerColors.gold)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                                    )
                            }
                        }
                    }

                    Button(action: onLeaveTable) {
                        Text("Return to Lobby")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .padding(20)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
            )
            .frame(maxWidth: 440)
            .padding(24)
        }
    }
}

// MARK: - Portrait Oval Poker Felt + Seat Ring + Bet Chips

private struct PortraitPokerFeltView: View {
    let state: TableUiState
    let displayPrefs: GameplayDisplayPrefs
    let canManage: Bool
    var statsEnabled: Bool = false
    let feltEffects: [FeltEffect]
    let onEffectFinished: (Int64) -> Void
    let onToggleBigBlinds: () -> Void
    let onTapEmptySeat: (Int) -> Void
    let onTapHeroSeat: () -> Void
    let onTapOpponentSeat: (SeatView) -> Void
    let onDealNextHand: () -> Void
    let onResumeTable: () -> Void
    let onOpenRefill: () -> Void
    let onCancelQueuedAction: () -> Void

    @State private var potPulse = false
    @State private var sweatGlow = false
    @State private var spotlightAngle: Double = 0
    @State private var spotlightVisible: Bool = false
    @State private var showDisconnectCard: Bool = false

    var body: some View {
        GeometryReader { proxy in
            let wDp = Float(proxy.size.width)
            let hDp = Float(proxy.size.height)
            let totalSeats = max(2, state.maxSeats)
            let rotationOffset = state.heroSeat?.seat ?? 0
            let seatsByIdx = Dictionary(uniqueKeysWithValues: state.seats.map { ($0.seat, $0) })
            let compactArena = proxy.size.height < 365 || proxy.size.width < 380
            let geom = computeSeatRingGeometry(
                widthDp: wDp,
                heightDp: hDp,
                totalSeats: totalSeats,
                heroSeat: rotationOffset,
                edgeMarginDp: 14,
                bottomMarginDp: totalSeats >= 7 ? 26 : (compactArena ? 20 : 24)
            )
            let actingSeatTarget: (hasActor: Bool, targetAngle: Double) = {
                guard let acting = state.actingSeat,
                      !state.isPaused,
                      state.street != .waiting,
                      state.street != .showdown
                else {
                    return (false, 0)
                }
                let visualSlot = (acting - rotationOffset + totalSeats * 4) % totalSeats
                guard let pos = geom.seats.first(where: { $0.visualSlot == visualSlot }) else {
                    return (false, 0)
                }
                let angle = atan2(Double(pos.centerY - geom.cy), Double(pos.centerX - geom.cx))
                return (true, angle)
            }()
            let spotlightColor: Color = {
                if state.isTimebankActive || state.isDisconnectGrace {
                    return Color(hex: 0xF59E0B)
                }
                if (1...3_000).contains(state.turnRemainingMs) {
                    return PokerColors.crimsonFold
                }
                if (3_001...5_000).contains(state.turnRemainingMs) {
                    return Color(hex: 0xF59E0B)
                }
                return Color(hex: 0xF5D782)
            }()
            let seatWonAmounts: [Int: Int64] = {
                var map: [Int: Int64] = [:]
                for award in state.lastAwards {
                    for wSeat in award.winnerSeats {
                        map[wSeat, default: 0] += award.amountEach
                    }
                }
                return map
            }()
            let activeSeatIndices = state.seats
                .filter { $0.userId > 0 && $0.status != .empty && $0.status != .sittingOut }
                .map(\.seat)
            let blinds: (sb: Int?, bb: Int?) = state.street == .waiting
                ? (nil, nil)
                : computeBlindSeats(dealerSeat: state.dealerSeat, activeSeatIndices: activeSeatIndices)
            let hasDualBoard = !state.boardB.isEmpty

            ZStack {
                // 1. Stadium Oval Felt + Wood Rail
                Canvas { context, size in
                    let padX = size.width * (geom.compact ? 0.105 : 0.145)
                    let padTop = size.height * (geom.compact ? 0.085 : 0.115)
                    let padBottom = size.height * (geom.compact ? 0.125 : 0.165)
                    let ovalW = max(20, size.width - padX * 2)
                    let ovalH = max(20, size.height - padTop - padBottom)
                    let corner = min(ovalW, ovalH) * 0.42
                    let feltCenterY = padTop + ovalH / 2

                    // Outer wood rail
                    let railRect = CGRect(x: padX - 7, y: padTop - 7, width: ovalW + 14, height: ovalH + 14)
                    context.fill(
                        Path(roundedRect: railRect, cornerRadius: corner + 7),
                        with: .color(PokerColors.railWood)
                    )

                    // Gold trim
                    let trimRect = CGRect(x: padX - 2, y: padTop - 2, width: ovalW + 4, height: ovalH + 4)
                    context.stroke(
                        Path(roundedRect: trimRect, cornerRadius: corner + 2),
                        with: .color(PokerColors.goldSoft),
                        lineWidth: 1.5
                    )

                    // Radial felt fill
                    let feltRect = CGRect(x: padX, y: padTop, width: ovalW, height: ovalH)
                    context.fill(
                        Path(roundedRect: feltRect, cornerRadius: corner),
                        with: .radialGradient(
                            Gradient(colors: [PokerColors.feltCenter, PokerColors.feltEdge]),
                            center: CGPoint(x: size.width / 2, y: feltCenterY),
                            startRadius: 0,
                            endRadius: max(ovalW, ovalH) * 0.65
                        )
                    )

                    // Subtle inner betting line ring
                    let inset: CGFloat = 11
                    if ovalW > inset * 3 && ovalH > inset * 3 {
                        let innerRect = CGRect(
                            x: padX + inset,
                            y: padTop + inset,
                            width: ovalW - inset * 2,
                            height: ovalH - inset * 2
                        )
                        context.stroke(
                            Path(roundedRect: innerRect, cornerRadius: max(8, corner - inset)),
                            with: .color(PokerColors.gold.opacity(0.10)),
                            lineWidth: 1.0
                        )
                    }
                }
                .allowsHitTesting(false)

                // 1b. Rotating Felt Spotlight Cone pointing at acting seat
                ActingSpotlightBeamView(
                    angle: spotlightAngle,
                    intensity: spotlightVisible ? 1.0 : 0.0,
                    accentColor: spotlightColor,
                    compact: geom.compact
                )

                // 2. Center Pot + Community Board + Paused/Deal Overlay
                centerBoardContent(
                    hasDualBoard: hasDualBoard,
                    totalSeats: totalSeats,
                    arenaWidth: proxy.size.width,
                    arenaHeight: proxy.size.height
                )

                // 3. Seat Ring
                ForEach(geom.seats, id: \.visualSlot) { pos in
                    let actualSeatIdx = (pos.visualSlot + rotationOffset) % totalSeats
                    let seat = seatsByIdx[actualSeatIdx] ?? SeatView(seat: actualSeatIdx, status: .empty)
                    let isHeroSeat = seat.userId == state.heroUserId && seat.userId > 0

                    SeatNodeView(
                        seat: seat,
                        seatCenterX: CGFloat(pos.centerX),
                        seatTopY: CGFloat(pos.top),
                        arenaWidth: proxy.size.width,
                        isHero: isHeroSeat,
                        heroAlreadySeated: state.heroSeat != nil || state.isTournamentMode,
                        canManage: canManage,
                        hasActiveActor: actingSeatTarget.hasActor,
                        isDealer: state.dealerSeat == seat.seat && state.street != .waiting,
                        isSmallBlind: blinds.sb == seat.seat && state.street != .waiting,
                        isBigBlind: blinds.bb == seat.seat && state.street != .waiting,
                        isActing: state.actingSeat == seat.seat,
                        isDisconnectGrace: state.actingSeat == seat.seat && state.isDisconnectGrace,
                        isTimebankActive: state.actingSeat == seat.seat && state.isTimebankActive,
                        showTimebankReserve: state.turnTotalMs > 0,
                        turnRemainingMs: state.actingSeat == seat.seat ? state.turnRemainingMs : 0,
                        turnProgress: (state.actingSeat == seat.seat && state.turnTotalMs > 0)
                            ? min(1, max(0, Float(state.turnRemainingMs) / Float(state.turnTotalMs)))
                            : 0,
                        wonAmount: seatWonAmounts[seat.seat] ?? 0,
                        winningCards: state.winningSeatIndices.contains(seat.seat) ? state.winningCardsAll : [],
                        bigBlind: max(1, state.bigBlind),
                        displayPrefs: displayPrefs,
                        reactionText: state.seatReactions[seat.seat],
                        ritChoice: state.ritOffered ? state.ritChoices[seat.seat] : nil,
                        heroShownCards: {
                            guard state.heroSeat?.seat == seat.seat else { return [] }
                            let mask = computeShowMuckRevealedMask(state: state)
                            guard mask != 0 else { return [] }
                            return seat.holeCards.enumerated().compactMap { idx, card in
                                ((mask & (1 << idx)) != 0) ? card : nil
                            }
                        }(),
                        bountyChips: state.tournamentBountyByUserId[seat.userId] ?? 0,
                        statsEnabled: statsEnabled,
                        hudAllowed: state.tableHud?.hudAllowed ?? false,
                        hudPlayer: state.tableHud?.players.first(where: { $0.seat == seat.seat || ($0.userId > 0 && $0.userId == seat.userId) }),
                        compact: geom.compact,
                        onTapEmpty: { onTapEmptySeat(seat.seat) },
                        onTapHero: onTapHeroSeat,
                        onTapOpponent: { onTapOpponentSeat(seat) }
                    )
                    .frame(width: CGFloat(geom.badgeWidth))
                    .position(x: CGFloat(pos.centerX), y: CGFloat(pos.centerY))
                    .zIndex(state.actingSeat == seat.seat ? 10 : 1)
                }

                // 4. Dedicated On-Table Bet Chip Layer
                ForEach(geom.seats, id: \.visualSlot) { pos in
                    let actualSeatIdx = (pos.visualSlot + rotationOffset) % totalSeats
                    if let seat = seatsByIdx[actualSeatIdx], seat.streetBet > 0 && seat.userId > 0 {
                        let betCenter = computeBetChipCenter(
                            pos: pos,
                            geom: geom,
                            heroInDock: false,
                            hasDualBoard: hasDualBoard
                        )
                        let pillBb = max(1, state.bigBlind)
                        let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
                        let pillMinBuyin: Int64 = isTourney ? 0 : state.minBuyin
                        let pillMaxBuyin: Int64 = isTourney ? 0 : state.maxBuyin
                        let pillPriorPot = state.potTotal > 0 ? max(pillBb, state.potTotal - seat.streetBet) : 0
                        PokerBetChipPillView(
                            amount: seat.streetBet,
                            bigBlind: pillBb,
                            displayInBigBlinds: displayPrefs.displayInBigBlinds,
                            minBuyin: pillMinBuyin,
                            maxBuyin: pillMaxBuyin,
                            isOversizedAllIn: isOversizedAllIn(
                                amount: seat.streetBet,
                                potTotal: pillPriorPot,
                                bigBlind: pillBb,
                                isAllIn: seat.status == .allIn
                            ),
                            smallBlind: state.smallBlind
                        )
                        .position(x: CGFloat(betCenter.x), y: CGFloat(betCenter.y))
                        .zIndex(11)
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                    }
                }

                // 5. Transient On-Felt Action Effects
                TableActionEffectsOverlay(
                    effects: feltEffects,
                    geom: geom,
                    rotationOffset: rotationOffset,
                    totalSeats: totalSeats,
                    onEffectFinished: onEffectFinished
                )
                .zIndex(20)
            }
            .onAppear {
                if actingSeatTarget.hasActor {
                    spotlightAngle = actingSeatTarget.targetAngle
                    spotlightVisible = true
                }
            }
            .onChange(of: state.actingSeat) { _, _ in
                updateSpotlight(hasActor: actingSeatTarget.hasActor, targetAngle: actingSeatTarget.targetAngle)
            }
            .onChange(of: state.street) { _, _ in
                updateSpotlight(hasActor: actingSeatTarget.hasActor, targetAngle: actingSeatTarget.targetAngle)
            }
            .onChange(of: state.isPaused) { _, _ in
                updateSpotlight(hasActor: actingSeatTarget.hasActor, targetAngle: actingSeatTarget.targetAngle)
            }
            .onChange(of: rotationOffset) { _, _ in
                updateSpotlight(hasActor: actingSeatTarget.hasActor, targetAngle: actingSeatTarget.targetAngle)
            }
        }
        .onChange(of: state.potTotal) { _, newPot in
            guard newPot > 0 else { return }
            withAnimation(.spring(response: 0.20, dampingFraction: 0.45)) {
                potPulse = true
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 180_000_000)
                withAnimation(.spring(response: 0.25, dampingFraction: 0.70)) {
                    potPulse = false
                }
            }
        }
        .task(id: state.isAllInRunout) {
            if state.isAllInRunout {
                sweatGlow = false
                withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                    sweatGlow = true
                }
            } else {
                sweatGlow = false
            }
        }
    }

    private func updateSpotlight(hasActor: Bool, targetAngle: Double) {
        if hasActor {
            if spotlightVisible {
                let unwrapped = unwrapShortestAngle(from: spotlightAngle, to: targetAngle)
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    spotlightAngle = unwrapped
                }
            } else {
                spotlightAngle = targetAngle
                withAnimation(.easeInOut(duration: 0.22)) {
                    spotlightVisible = true
                }
            }
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                spotlightVisible = false
            }
        }
    }

    @ViewBuilder
    private func centerBoardContent(hasDualBoard: Bool, totalSeats: Int, arenaWidth: CGFloat, arenaHeight: CGFloat) -> some View {
        let useUltraCompactDual = arenaWidth < 375 || arenaHeight < 345
        let useCompactBoard = totalSeats >= 7 || arenaWidth < 400 || arenaHeight < 375
        let boardCardW: CGFloat = hasDualBoard
            ? (useUltraCompactDual ? 24 : (useCompactBoard ? 28 : 34))
            : (useCompactBoard ? 36 : 42)
        let boardCardH: CGFloat = hasDualBoard
            ? (useUltraCompactDual ? 34 : (useCompactBoard ? 40 : 48))
            : (useCompactBoard ? 52 : 60)
        let boardCardSpacing: CGFloat = (hasDualBoard && useCompactBoard) ? 3 : 4
        let boardStackSpacing: CGFloat = hasDualBoard ? (useUltraCompactDual ? 5 : 6) : 8
        let runLabelWidth: CGFloat = (hasDualBoard && useCompactBoard) ? 14 : 15
        let winCardsA = state.winningCardsBoardA
        let hasWinComboA = !winCardsA.isEmpty
        let sweatSlotsA: Set<Int> = {
            guard state.isAllInRunout else { return [] }
            switch state.boardA.count {
            case 0: return [0, 1, 2]
            case 3: return [3]
            case 4: return [4]
            default: return []
            }
        }()
        let sweatSlotsB: Set<Int> = {
            guard state.isAllInRunout else { return [] }
            if state.ritDecision == .twice {
                if state.boardA.count == 5 && state.boardB.count == 1 && state.street == .turn {
                    return [4]
                }
                if state.boardB.count >= 3 && state.boardB.count < 5 {
                    return state.boardB.count == 3 ? [3] : [4]
                }
                return []
            }
            guard !state.boardB.isEmpty,
                  state.boardB.count < 5,
                  state.boardA.count == 5 || state.boardA.count == state.boardB.count
            else { return [] }
            switch state.boardB.count {
            case 0: return [0, 1, 2]
            case 3: return [3]
            case 4: return [4]
            default: return []
            }
        }()
        let potBorderColor: Color = state.isAllInRunout
            ? (sweatGlow ? Color(hex: 0xE05246) : PokerColors.gold)
            : PokerColors.goldSoft

        VStack(spacing: boardStackSpacing) {
            if !state.ritOffered && state.ritDecision != .none {
                Text(state.ritDecision == .twice ? "RUNNING IT TWICE" : "RUNNING IT ONCE")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(0.6)
                    .foregroundStyle(state.ritDecision == .twice ? PokerColors.gold : PokerColors.textMuted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(
                        (state.ritDecision == .twice ? PokerColors.emeraldAction.opacity(0.35) : Color.black.opacity(0.55)),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            state.ritDecision == .twice ? PokerColors.goldSoft : Color.white.opacity(0.22),
                            lineWidth: 1
                        )
                    )
            }

            // Pot Pill + Side Pots Breakdown (hide when pot is 0, paused, or terminated)
            if state.potTotal > 0 && !state.isPaused && !state.tableTerminated {
                VStack(spacing: 3) {
                    Button(action: onToggleBigBlinds) {
                        Text("POT \(formatChipAmount(chips: state.potTotal, bigBlind: state.bigBlind, displayInBigBlinds: displayPrefs.displayInBigBlinds))")
                            .font(.system(size: hasDualBoard ? 12.5 : 14, weight: .heavy))
                            .foregroundStyle(PokerColors.gold)
                            .padding(.horizontal, hasDualBoard ? 12 : 14)
                            .padding(.vertical, hasDualBoard ? 3 : 4)
                            .background(Color.black.opacity(0.60), in: Capsule())
                            .overlay(Capsule().strokeBorder(potBorderColor, lineWidth: state.isAllInRunout ? 2.0 : 1.0))
                    }
                    .accessibilityIdentifier("table_pot_label")
                    .scaleEffect(potPulse ? 1.14 : 1.0)

                    if state.pots.count > 1 {
                        HStack(spacing: 5) {
                            ForEach(Array(state.pots.enumerated()), id: \.offset) { idx, pot in
                                let potLabel = idx == 0 ? "Main" : "Side \(idx)"
                                let potAmt = formatChipAmount(
                                    chips: pot.amount,
                                    bigBlind: state.bigBlind,
                                    displayInBigBlinds: displayPrefs.displayInBigBlinds
                                )
                                Button(action: onToggleBigBlinds) {
                                    Text("\(potLabel) \(potAmt)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(idx == 0 ? PokerColors.gold : Color(hex: 0xFCD34D))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            (idx == 0 ? Color(hex: 0x0B291E) : Color(hex: 0x291E0B)).opacity(0.82),
                                            in: Capsule()
                                        )
                                        .overlay(
                                            Capsule().strokeBorder(
                                                (idx == 0 ? PokerColors.gold : Color(hex: 0xF59E0B)).opacity(0.55),
                                                lineWidth: 1
                                            )
                                        )
                                }
                            }
                        }
                    }
                }
            }

            // Board A (up to 5 cards + Rabbit Hunt preview + All-In Sweat slots)
            HStack(spacing: boardCardSpacing) {
                if hasDualBoard {
                    Text("R1")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(PokerColors.gold)
                        .frame(width: runLabelWidth)
                }

                ForEach(0..<5, id: \.self) { i in
                    let card: PokerCard? = i < state.boardA.count ? state.boardA[i] : nil
                    let rhIdx = i - state.boardA.count
                    let rabbitCard: PokerCard? = (card == nil && rhIdx >= 0 && rhIdx < state.rabbitHuntCards.count)
                        ? state.rabbitHuntCards[rhIdx]
                        : nil

                    if let card {
                        let inCombo = hasWinComboA && winCardsA.contains(card.raw)
                        let comboDimmed = hasWinComboA && !inCombo
                        let chipBeatMs = 340
                        let cardDelayMs: Int = {
                            if state.isAllInRunout && i < 3 { return chipBeatMs + i * 170 }
                            if i < 3 { return chipBeatMs + i * 60 }
                            return chipBeatMs
                        }()
                        AnimatedPlayingCardView(
                            card: card,
                            animKey: "\(state.handId)_bA_\(i)_\(card.raw)",
                            width: boardCardW,
                            height: boardCardH,
                            dimmed: comboDimmed,
                            fourColorDeck: displayPrefs.fourColorDeck,
                            isWinningHighlight: inCombo,
                            delayMs: cardDelayMs,
                            dramaticFlip: state.isAllInRunout,
                            flipDuration: i == 4 ? 0.62 : 0.46
                        )
                        .offset(y: inCombo ? -4 : 0)
                        .opacity(comboDimmed ? 0.45 : 1.0)
                    } else if let rabbitCard {
                        AnimatedPlayingCardView(
                            card: rabbitCard,
                            animKey: "\(state.handId)_rh_\(i)_\(rabbitCard.raw)",
                            width: boardCardW,
                            height: boardCardH,
                            dimmed: true,
                            fourColorDeck: displayPrefs.fourColorDeck,
                            delayMs: max(0, rhIdx) * 55
                        )
                    } else if sweatSlotsA.contains(i) {
                        SweatCardBackSlotView(
                            width: boardCardW,
                            height: boardCardH,
                            isRiver: i == 4
                        )
                    } else if state.street != .waiting {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
                            .frame(width: boardCardW, height: boardCardH)
                    }
                }
            }

            // Board B (Double Board / RIT) aligned column-for-column with Board A
            if hasDualBoard {
                let winCardsB = state.winningCardsBoardB
                let hasWinComboB = !winCardsB.isEmpty
                let boardBOffset: Int = {
                    if state.boardB.count >= 3 || (state.isDoubleBoard && state.ritDecision != .twice) {
                        return 0
                    }
                    if state.boardB.count == 1 && state.street == .turn {
                        return 3
                    }
                    return max(0, 5 - state.boardB.count)
                }()

                HStack(spacing: boardCardSpacing) {
                    Text("R2")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(PokerColors.gold)
                        .frame(width: runLabelWidth)

                    ForEach(0..<5, id: \.self) { slot in
                        let bIdx = slot - boardBOffset
                        if bIdx >= 0 && bIdx < state.boardB.count {
                            let card = state.boardB[bIdx]
                            let inCombo = hasWinComboB && winCardsB.contains(card.raw)
                            let comboDimmed = hasWinComboB && !inCombo
                            let delayMs: Int = {
                                if state.isAllInRunout && bIdx < 3 { return bIdx * 170 }
                                if bIdx < 3 { return bIdx * 60 }
                                return 0
                            }()
                            AnimatedPlayingCardView(
                                card: card,
                                animKey: "\(state.handId)_bB_\(slot)_\(card.raw)",
                                width: boardCardW,
                                height: boardCardH,
                                dimmed: comboDimmed,
                                fourColorDeck: displayPrefs.fourColorDeck,
                                isWinningHighlight: inCombo,
                                delayMs: delayMs,
                                dramaticFlip: state.isAllInRunout && slot >= 3,
                                flipDuration: slot == 4 ? 0.62 : 0.46
                            )
                            .offset(y: inCombo ? -4 : 0)
                            .opacity(comboDimmed ? 0.45 : 1.0)
                        } else if sweatSlotsB.contains(slot) {
                            SweatCardBackSlotView(
                                width: boardCardW,
                                height: boardCardH,
                                isRiver: slot == 4
                            )
                        } else {
                            Spacer()
                                .frame(width: boardCardW, height: boardCardH)
                        }
                    }
                }
            }

            if !state.rabbitHuntCards.isEmpty {
                Text("RABBIT HUNT")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.60), in: Capsule())
            }

            if state.street == .showdown {
                ShowdownResultCardView(
                    handId: state.handId,
                    awards: state.lastAwards,
                    seats: state.seats,
                    boardA: state.boardA,
                    boardB: state.boardB,
                    bigBlind: max(1, state.bigBlind),
                    displayInBigBlinds: displayPrefs.displayInBigBlinds,
                    variant: state.variant,
                    isDoubleBoard: state.isDoubleBoard,
                    fallbackBanner: state.lastActionBanner,
                    heroSeatIndex: state.heroSeat?.seat
                )
            }

            // Connection Lost / Server Unavailable Banner (grace period avoids flashing on routine background resume)
            if (showDisconnectCard || state.queuedOfflineAction != nil)
                && (state.connectionState == .reconnecting || state.connectionState == .disconnected)
                && !state.tableTerminated {
                let isServerOutage = state.disconnectKind == .serverOutage
                VStack(spacing: 4) {
                    Text(isServerOutage ? "Server Unavailable" : "Connection Lost")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(isServerOutage ? PokerColors.gold : Color(hex: 0xFCA5A5))
                        .multilineTextAlignment(.center)
                    Text(
                        isServerOutage
                            ? "Seat protected. Reconnecting soon."
                            : "Reconnecting — seat protected."
                    )
                    .font(PokerTypography.labelSmall)
                    .foregroundStyle(PokerColors.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    if let queued = state.queuedOfflineAction {
                        HStack(spacing: 6) {
                            Text("Queued: \(queued.label)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 2)
                            Button {
                                onCancelQueuedAction()
                            } label: {
                                Text("Cancel")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(PokerColors.textPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("table_conn_cancel_queued_btn")
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Color(hex: 0x0B1C16).opacity(0.92),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            isServerOutage ? PokerColors.goldSoft : Color(hex: 0xEF4444).opacity(0.65),
                            lineWidth: 1
                        )
                )
                .frame(maxWidth: 216)
                .transition(.opacity)
                .accessibilityIdentifier("table_conn_banner")
            }
            Color.clear
                .frame(width: 0, height: 0)
                .task(id: "\(state.connectionState)_\(state.disconnectKind)_\(state.tableTerminated)") {
                    if state.connectionState == .connected || state.tableTerminated {
                        showDisconnectCard = false
                    } else {
                        let waitNs: UInt64 = state.disconnectKind == .serverOutage ? 500_000_000 : 3_000_000_000
                        try? await Task.sleep(nanoseconds: waitNs)
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showDisconnectCard = true
                        }
                    }
                }

            // Paused Table Overlay Card OR Deal Hand CTA
            if state.isPaused && !state.tableTerminated {
                let pausedAction = resolvePausedTableCardAction(state)
                VStack(spacing: 6) {
                    Text(state.pausedZeroBalance ? "Hosting Credits Depleted" : "Table Paused")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(PokerColors.gold)

                    let reasonText: String = {
                        if let r = state.pauseReason, !r.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            return r
                        }
                        return state.pausedZeroBalance ? "Hosting credits depleted" : "Paused by floor"
                    }()
                    Text(reasonText)
                        .font(PokerTypography.labelSmall)
                        .foregroundStyle(PokerColors.textMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)

                    switch pausedAction {
                    case .refillAndResume:
                        Button(action: onOpenRefill) {
                            Text("Refill & Resume")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.onGold)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 7)
                                .background(PokerColors.gold, in: Capsule())
                        }
                    case .waitingForHostRefill:
                        Text("Waiting for host to refill hosting credits")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                            .multilineTextAlignment(.center)
                    case .waitingForHostResume:
                        Text("Waiting for host to resume table")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                            .multilineTextAlignment(.center)
                    case .resumeFloor:
                        Button(action: onResumeTable) {
                            Text("Resume Table")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.onGold)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 7)
                                .background(PokerColors.gold, in: Capsule())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(hex: 0x0B1C16).opacity(0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                )
            } else if state.canDealNextHand {
                Button(action: onDealNextHand) {
                    Text("Deal Hand")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PokerColors.onGold)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 9)
                        .background(PokerColors.gold, in: Capsule())
                }
            } else if state.isTournamentMode && state.seatedCount >= 2 && state.tournamentBreak == nil && state.tournamentFinished == nil && state.street == .waiting {
                Text("Dealing next hand…")
                    .font(PokerTypography.labelSmall)
                    .foregroundStyle(PokerColors.textMuted)
            } else if state.seatedCount < 2 {
                Text(
                    state.isTournamentMode
                        ? (state.tournamentFinished != nil ? "Tournament complete" : "Waiting for tournament players…")
                        : "Tap any '+ Sit' seat • Need 2+ players to deal"
                )
                    .font(PokerTypography.labelSmall)
                    .foregroundStyle(PokerColors.textMuted)
            }
        }
    }
}

// MARK: - Acting Seat Spotlight Cone

private struct ActingSpotlightBeamView: View, Animatable {
    var angle: Double
    var intensity: Double
    let accentColor: Color
    let compact: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angle, intensity) }
        set {
            angle = newValue.first
            intensity = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            guard intensity > 0.01 else { return }
            let padX = size.width * (compact ? 0.105 : 0.145)
            let padTop = size.height * (compact ? 0.085 : 0.115)
            let padBottom = size.height * (compact ? 0.125 : 0.165)
            let ovalW = max(20, size.width - padX * 2)
            let ovalH = max(20, size.height - padTop - padBottom)
            let corner = min(ovalW, ovalH) * 0.42
            let feltRect = CGRect(x: padX, y: padTop, width: ovalW, height: ovalH)
            context.clip(to: Path(roundedRect: feltRect, cornerRadius: corner))

            let cx = size.width / 2
            let cy = padTop + ovalH / 2
            let spread = 0.38
            let reach = hypot(ovalW, ovalH) * 0.62
            let tip = CGPoint(x: cx, y: cy)
            let leftPt = CGPoint(x: cx + cos(angle - spread) * reach, y: cy + sin(angle - spread) * reach)
            let rightPt = CGPoint(x: cx + cos(angle + spread) * reach, y: cy + sin(angle + spread) * reach)
            let endPt = CGPoint(x: cx + cos(angle) * reach, y: cy + sin(angle) * reach)

            var beamPath = Path()
            beamPath.move(to: tip)
            beamPath.addLine(to: leftPt)
            beamPath.addLine(to: rightPt)
            beamPath.closeSubpath()

            context.fill(
                beamPath,
                with: .linearGradient(
                    Gradient(colors: [
                        accentColor.opacity(0.03 * intensity),
                        accentColor.opacity(0.24 * intensity),
                    ]),
                    startPoint: tip,
                    endPoint: endPt
                )
            )

            let rimDistX = ovalW * 0.43
            let rimDistY = ovalH * 0.43
            let poolCenter = CGPoint(x: cx + cos(angle) * rimDistX, y: cy + sin(angle) * rimDistY)
            let poolRadius: CGFloat = compact ? 54 : 68
            context.fill(
                Path(ellipseIn: CGRect(
                    x: poolCenter.x - poolRadius,
                    y: poolCenter.y - poolRadius,
                    width: poolRadius * 2,
                    height: poolRadius * 2
                )),
                with: .radialGradient(
                    Gradient(colors: [
                        accentColor.opacity(0.26 * intensity),
                        accentColor.opacity(0.0),
                    ]),
                    center: poolCenter,
                    startRadius: 0,
                    endRadius: poolRadius
                )
            )
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Seat Node

private struct SeatNodeView: View {
    let seat: SeatView
    let seatCenterX: CGFloat
    let seatTopY: CGFloat
    let arenaWidth: CGFloat
    let isHero: Bool
    let heroAlreadySeated: Bool
    let canManage: Bool
    let hasActiveActor: Bool
    let isDealer: Bool
    let isSmallBlind: Bool
    let isBigBlind: Bool
    let isActing: Bool
    let isDisconnectGrace: Bool
    let isTimebankActive: Bool
    let showTimebankReserve: Bool
    let turnRemainingMs: Int
    let turnProgress: Float
    let wonAmount: Int64
    let winningCards: Set<Int>
    let bigBlind: Int64
    let displayPrefs: GameplayDisplayPrefs
    let reactionText: String?
    let ritChoice: RitChoiceKind?
    var heroShownCards: [PokerCard] = []
    var bountyChips: Int64 = 0
    var statsEnabled: Bool = false
    var hudAllowed: Bool = false
    var hudPlayer: TableHudPlayer? = nil
    let compact: Bool
    let onTapEmpty: () -> Void
    let onTapHero: () -> Void
    let onTapOpponent: () -> Void

    @State private var haloPulse = false

    var body: some View {
        let isEmpty = seat.status == .empty || seat.userId == 0
        let avatarSize: CGFloat = compact ? 42 : 54
        let countdownSize: CGFloat = avatarSize + 4
        let dealerSize: CGFloat = compact ? 18 : 21
        let emptySitSize: CGFloat = compact ? 44 : 54
        let emptyDotSize: CGFloat = compact ? 32 : 40

        if isEmpty {
            if heroAlreadySeated {
                Circle()
                    .fill(Color.black.opacity(0.20))
                    .overlay(Circle().strokeBorder(PokerColors.textMuted.opacity(0.20), lineWidth: 1))
                    .overlay(
                        Text("•")
                            .font(.system(size: compact ? 12 : 14))
                            .foregroundStyle(PokerColors.textMuted.opacity(0.35))
                    )
                    .frame(width: emptyDotSize, height: emptyDotSize)
            } else {
                Button(action: onTapEmpty) {
                    Circle()
                        .fill(Color.black.opacity(0.35))
                        .overlay(Circle().strokeBorder(PokerColors.textMuted.opacity(0.40), lineWidth: 1))
                        .overlay(
                            Text("+ Sit")
                                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                                .foregroundStyle(PokerColors.textMuted)
                        )
                        .frame(width: emptySitSize, height: emptySitSize)
                }
                .accessibilityIdentifier("table_seat_\(seat.seat)")
            }
        } else {
            let timerColor: Color = {
                if isDisconnectGrace { return PokerColors.signalFair }
                if isTimebankActive { return Color(hex: 0xF59E0B) }
                if (1...3_000).contains(turnRemainingMs) { return PokerColors.crimsonFold }
                if (3_001...5_000).contains(turnRemainingMs) { return Color(hex: 0xF59E0B) }
                return PokerColors.signalGood
            }()
            let borderColor: Color? = {
                if isActing { return nil }
                if isHero { return PokerColors.emeraldAction }
                if seat.status == .folded { return Color(hex: 0x666666).opacity(0.35) }
                return Color.white.opacity(0.60)
            }()
            let initialsFallback = String(seat.displayName.prefix(2)).uppercased()
            let cleanFallback = initialsFallback.isEmpty ? "P\(seat.seat + 1)" : initialsFallback

            let cardsToShow = isHero ? heroShownCards : seat.holeCards
            let hasShownHeroCards = isHero && !heroShownCards.isEmpty
            let hasOpponentCards = (!isHero && (!seat.holeCards.isEmpty || (seat.status != .folded && seat.holeCardCount > 0))) || hasShownHeroCards
            let hasRevealedOpponentCards = (!isHero && !seat.holeCards.isEmpty) || hasShownHeroCards
            let visibleCardCount = hasRevealedOpponentCards
                ? cardsToShow.count
                : min(5, max(0, seat.holeCardCount))
            let hasBottomStatusLine = seatStatusBadge(seat.status) != nil
            let hasFloatingPill = reactionText != nil || ritChoice != nil || seat.equityBps != nil
            let cardLayout = computeOpponentCardOverlayLayout(
                seatCenterX: seatCenterX,
                seatTopY: seatTopY,
                arenaWidth: arenaWidth,
                cardCount: visibleCardCount,
                isRevealed: hasRevealedOpponentCards,
                hasOpponentCards: hasOpponentCards,
                compact: compact,
                hasFloatingPill: hasFloatingPill,
                hasStatusTag: hasBottomStatusLine
            )

            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ZStack {
                        PokerAvatarBadge(
                            avatarId: seat.avatarId,
                            displayName: seat.displayName,
                            size: avatarSize,
                            fallbackText: cleanFallback,
                            borderColor: borderColor,
                            borderWidth: isActing ? 0 : 2,
                            bgFallback: seat.status == .folded
                                ? Color(hex: 0x181818).opacity(0.55)
                                : PokerColors.surfaceElevated,
                            initialColor: seat.status == .folded ? PokerColors.textMuted : PokerColors.textPrimary
                        )
                        .opacity(seat.status == .folded ? 0.48 : 1.0)
                        .background {
                            if isActing {
                                ZStack {
                                    Circle()
                                        .fill(
                                            RadialGradient(
                                                colors: [timerColor.opacity(0.48), timerColor.opacity(0.0)],
                                                center: .center,
                                                startRadius: 0,
                                                endRadius: (avatarSize + 28) / 2
                                            )
                                        )
                                        .frame(width: avatarSize + 28, height: avatarSize + 28)
                                        .scaleEffect(haloPulse ? 1.08 : 0.94)

                                    Circle()
                                        .stroke(Color.white.opacity(0.16), lineWidth: 3.5)
                                        .frame(width: countdownSize, height: countdownSize)

                                    Circle()
                                        .trim(from: 0, to: CGFloat(turnRemainingMs > 0 ? turnProgress : 1))
                                        .stroke(
                                            timerColor,
                                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                        .frame(width: countdownSize, height: countdownSize)
                                }
                            }
                        }
                        .overlay(alignment: .trailing) {
                            if isDealer {
                                Text("D")
                                    .font(.system(size: compact ? 9 : 10, weight: .black))
                                    .foregroundStyle(Color(hex: 0x1A1304))
                                    .frame(width: dealerSize, height: dealerSize)
                                    .background(Color(hex: 0xFAF8F2), in: Circle())
                                    .overlay(Circle().strokeBorder(PokerColors.gold, lineWidth: 1.5))
                                    .offset(x: 9)
                            }
                        }
                        .overlay(alignment: .leading) {
                            let blindLabel: String? = {
                                if seat.isStraddling { return "STR" }
                                if isSmallBlind { return "SB" }
                                if isBigBlind { return "BB" }
                                return nil
                            }()
                            if let blindLabel {
                                let blindBg: Color = seat.isStraddling
                                    ? Color(hex: 0x7C3AED)
                                    : (isSmallBlind ? Color(hex: 0x1D6FA5) : Color(hex: 0xD97706))
                                Text(blindLabel)
                                    .font(.system(size: compact ? 8 : 9, weight: .heavy))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(blindBg, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 1))
                                    .offset(x: -10)
                            }
                        }
                        .onTapGesture {
                            if isHero {
                                onTapHero()
                            } else if canManage || statsEnabled {
                                onTapOpponent()
                            }
                        }
                    }

                    // Nameplate & Stack (centered cleanly beneath avatar)
                    VStack(spacing: 1) {
                        Text(seat.displayName.isEmpty ? "Seat \(seat.seat + 1)" : seat.displayName)
                            .font(.system(size: compact ? 10 : 11, weight: .medium))
                            .foregroundStyle(PokerColors.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(formatChipAmount(chips: seat.stack, bigBlind: bigBlind, displayInBigBlinds: displayPrefs.displayInBigBlinds))
                            .font(.system(size: compact ? 10 : 11.5, weight: .heavy))
                            .foregroundStyle(wonAmount > 0 ? PokerColors.signalGood : PokerColors.gold)
                            .lineLimit(1)
                    }
                    .frame(minWidth: compact ? 58 : 66, maxWidth: compact ? 76 : 86)
                    .padding(.horizontal, compact ? 6 : 8)
                    .padding(.vertical, compact ? 2 : 3)
                    .background(
                        Color(hex: 0x0A1813).opacity(isActing ? 0.94 : 0.90),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isActing ? timerColor.opacity(0.14) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                wonAmount > 0
                                    ? PokerColors.gold
                                    : (isActing ? timerColor : Color.white.opacity(0.20)),
                                lineWidth: isActing ? 1.5 : 1
                            )
                    )
                    .shadow(color: isActing ? timerColor.opacity(0.42) : .clear, radius: isActing ? 6 : 0)
                    .offset(y: -4)
                    .onTapGesture {
                        if isHero {
                            onTapHero()
                        } else if canManage || statsEnabled {
                            onTapOpponent()
                        }
                    }

                    HStack(spacing: 4) {
                        if wonAmount > 0 {
                            Text("+\(formatChipAmount(chips: wonAmount, bigBlind: bigBlind, displayInBigBlinds: displayPrefs.displayInBigBlinds))")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 1.5)
                                .background(PokerColors.emeraldAction, in: Capsule())
                                .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
                        } else if let badge = seatStatusBadge(seat.status) {
                            Text(badge.label)
                                .font(.system(size: 8.5, weight: .heavy))
                                .tracking(0.4)
                                .foregroundStyle(badge.textColor)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(badge.bgColor, in: Capsule())
                                .overlay(Capsule().strokeBorder(badge.borderColor, lineWidth: 0.75))
                        }
                        if !isActing && isHero && showTimebankReserve && seat.timebankChips > 0 && wonAmount == 0 {
                            Text("TB ×\(seat.timebankChips)")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0xFBBF24))
                        }
                        if bountyChips > 0 && wonAmount == 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "scope")
                                    .font(.system(size: 7.5, weight: .black))
                                Text(bountyChips.formatted())
                                    .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                            }
                            .foregroundStyle(PokerColors.onGold)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PokerColors.gold, in: Capsule())
                        }
                    }

                    if statsEnabled && !isHero {
                        seatHudPill
                    }
                }

                // Opponent hole cards rendered ON TOP of avatar (never shown if folded), clamped within arena bounds
                if hasOpponentCards {
                    HStack(spacing: cardLayout.cardSpacing) {
                        if hasRevealedOpponentCards {
                            let hasWinHighlight = wonAmount > 0 && !winningCards.isEmpty

                            ForEach(Array(cardsToShow.enumerated()), id: \.offset) { _, card in
                                let inCombo = hasWinHighlight && winningCards.contains(card.raw)
                                let comboDimmed = hasWinHighlight && !inCombo
                                PlayingCardView(
                                    card: card,
                                    width: cardLayout.cardWidth,
                                    height: cardLayout.cardHeight,
                                    dimmed: comboDimmed,
                                    fourColorDeck: displayPrefs.fourColorDeck,
                                    isWinningHighlight: inCombo
                                )
                                .offset(y: inCombo ? -4 : 0)
                                .opacity(comboDimmed ? 0.45 : 1.0)
                            }
                        } else {
                            let count = min(5, max(0, seat.holeCardCount))
                            let fanAngles: [Double] = count >= 5
                                ? [-12, -6, 0, 6, 12]
                                : (count > 2 ? [-9, -3, 3, 9] : [0, 0])
                            let fanArchY: [CGFloat] = count >= 5
                                ? [2, 0.5, 0, 0.5, 2]
                                : (count > 2 ? [1, 0, 0, 1] : [0, 0])
                            ForEach(0..<count, id: \.self) { idx in
                                PlayingCardView(
                                    card: nil,
                                    width: cardLayout.cardWidth,
                                    height: cardLayout.cardHeight
                                )
                                .rotationEffect(.degrees(idx < fanAngles.count ? fanAngles[idx] : 0))
                                .offset(y: idx < fanArchY.count ? fanArchY[idx] : 0)
                            }
                        }
                    }
                    .offset(x: cardLayout.cardsOffsetX, y: cardLayout.cardsOffsetY)
                }

                // Floating Overhead Pill (Reactions, Showdown Payout, & Live All-In Equity)
                if hasFloatingPill {
                    Group {
                        if let reactionText {
                            if let sticker = PresetReaction.fromLabel(reactionText), sticker.isAnimatedSticker {
                                SeatAnimatedStickerPillView(sticker: sticker)
                            } else if isEmojiOnlyText(reactionText) {
                                Text(reactionText)
                                    .font(.system(size: 34))
                                    .fixedSize(horizontal: true, vertical: true)
                                    .shadow(color: .black.opacity(0.78), radius: 6, y: 2)
                            } else {
                                Text(reactionText)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Color(argb: 0xE60B1612), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
                                    .fixedSize(horizontal: true, vertical: true)
                                    .frame(maxWidth: 190)
                                    .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                            }
                        } else if let ritChoice {
                            RitChoiceSeatPillView(choice: ritChoice)
                        } else if let equityBps = seat.equityBps {
                            SeatEquityPillView(equityBps: equityBps)
                        }
                    }
                    .offset(x: cardLayout.pillOffsetX, y: cardLayout.pillOffsetY)
                }
            }
            .scaleEffect(isActing ? 1.06 : 1.0)
            .opacity(actingSeatOpacity(
                isActing: isActing,
                isHero: isHero,
                isFolded: seat.status == .folded,
                hasActiveActor: hasActiveActor,
                wonAmount: wonAmount
            ))
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isActing)
            .animation(.easeInOut(duration: 0.22), value: hasActiveActor)
            .task(id: isActing) {
                if isActing {
                    haloPulse = false
                    withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                        haloPulse = true
                    }
                } else {
                    haloPulse = false
                }
            }
        }
    }

    @ViewBuilder
    private var seatHudPill: some View {
        let tag = StatsColorTag.fromWire(hudPlayer?.note?.colorTag)
        let hasTag = tag != .none
        let canShowNumbers = displayPrefs.showTableHud
            && hudAllowed
            && !(hudPlayer?.statsSuppressed ?? false)
            && (hudPlayer?.handsDealt ?? 0) >= 5
            && hudPlayer?.vpip != nil
        if canShowNumbers, let hp = hudPlayer {
            let vpipInt = Int((hp.vpip ?? 0).rounded())
            let pfrInt = hp.pfr.map { Int($0.rounded()) }
            let isProHud = (hp.proLocked == false) && hp.archetype != nil
            let tint = isProHud ? statsArchetypeColor(hp.archetype?.key) : PokerColors.textPrimary
            let labelText: String = {
                if !compact, let pfrInt {
                    return "\(vpipInt)/\(pfrInt)"
                }
                return "\(vpipInt)%"
            }()
            HStack(spacing: 3) {
                if hasTag {
                    Circle()
                        .fill(Color(hex: tag.hexColor))
                        .frame(width: 6, height: 6)
                }
                Text(labelText)
                    .font(.system(size: compact ? 8 : 8.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(isProHud ? tint : PokerColors.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Color(hex: 0x071310).opacity(0.92), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(isProHud ? tint.opacity(0.6) : PokerColors.gold.opacity(0.32), lineWidth: 0.75)
            )
            .onTapGesture {
                onTapOpponent()
            }
            .accessibilityIdentifier("table_hud_seat_\(seat.seat)")
        } else if hasTag {
            HStack(spacing: 3) {
                Circle()
                    .fill(Color(hex: tag.hexColor))
                    .frame(width: 7, height: 7)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color(hex: 0x071310).opacity(0.88), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(hex: tag.hexColor).opacity(0.55), lineWidth: 0.75))
            .onTapGesture {
                onTapOpponent()
            }
            .accessibilityIdentifier("table_hud_seat_\(seat.seat)")
        }
    }

    private func seatStatusBadge(_ status: SeatStatus) -> (label: String, bgColor: Color, borderColor: Color, textColor: Color)? {
        switch status {
        case .allIn:
            return ("ALL-IN", Color(hex: 0xB91C1C), Color(hex: 0xFCA5A5), .white)
        case .disconnected:
            return ("OFFLINE", Color(hex: 0x9A3412), Color(hex: 0xFDBA74), .white)
        case .sittingOut:
            return ("SIT OUT", Color(hex: 0x1E293B), Color(hex: 0x94A3B8), Color(hex: 0xE2E8F0))
        case .folded:
            return ("FOLD", Color(hex: 0x27272A), Color(hex: 0x71717A), Color(hex: 0xD4D4D8))
        case .empty, .active:
            return nil
        }
    }
}

// MARK: - Live All-In Equity Pill

private func splitHandRankDisplay(_ desc: String) -> (headline: String, detail: String?) {
    let sep: String? = desc.contains(" • ") ? " • " : (desc.contains(" · ") ? " · " : nil)
    guard let sep, let range = desc.range(of: sep) else {
        return (desc, nil)
    }
    let headline = String(desc[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    let rawDetail = String(desc[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !headline.isEmpty else { return (desc, nil) }
    guard !rawDetail.isEmpty else { return (headline, nil) }
    let isShortKicker = rawDetail.range(
        of: #"^([AKQJ2-9]|10)(,\s*([AKQJ2-9]|10))?$"#,
        options: .regularExpression
    ) != nil
    return (headline, isShortKicker ? "\(rawDetail) Kicker" : rawDetail)
}

private struct ShowdownResultCardView: View {
    let handId: UInt64
    let awards: [BoardPotAward]
    let seats: [SeatView]
    let boardA: [PokerCard]
    let boardB: [PokerCard]
    let bigBlind: Int64
    let displayInBigBlinds: Bool
    let variant: GameVariant
    let isDoubleBoard: Bool
    let fallbackBanner: String?
    let heroSeatIndex: Int?

    private func winnerNames(for seatIndices: [Int]) -> String {
        seatIndices.map { idx in
            let raw = seats.first(where: { $0.seat == idx })?.displayName ?? ""
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return "Seat \(idx + 1)" }
            return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
        }.joined(separator: ", ")
    }

    var body: some View {
        let board0Awards = awards.filter { $0.boardIndex == 0 }
        let board1Awards = awards.filter { $0.boardIndex == 1 }

        Group {
            if let a0 = board0Awards.first, let a1 = board1Awards.first {
                VStack(spacing: 2) {
                    handRankBanner(runTag: "R1", award: a0, compact: true)
                    handRankBanner(runTag: "R2", award: a1, compact: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("table_showdown_result_card")
            } else if let top = awards.first {
                handRankBanner(runTag: nil, award: top, compact: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("table_showdown_result_card")
            } else if let fallbackBanner, !fallbackBanner.isEmpty {
                Text(fallbackBanner)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xE6F4EE))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.65), in: Capsule())
            }
        }
    }

    @ViewBuilder
    private func handRankBanner(runTag: String?, award: BoardPotAward, compact: Bool) -> some View {
        let names = winnerNames(for: award.winnerSeats)
        let amt = formatChipAmount(chips: award.amountEach, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds)
        let targetBoard = award.boardIndex == 1 ? boardB : boardA
        let winnerHoleCards: [PokerCard] = {
            guard let firstSeat = award.winnerSeats.first,
                  let seat = seats.first(where: { $0.seat == firstSeat })
            else { return [] }
            return seat.holeCards.filter { (0...51).contains($0.raw) }
        }()
        let evaluatedDesc: String? = (winnerHoleCards.count >= 2 && targetBoard.count >= 3)
            ? PokerHandEvaluator.evaluateLabel(holeCards: winnerHoleCards, boardA: targetBoard, variant: variant)
            : nil
        let desc = (evaluatedDesc.flatMap { $0.isEmpty ? nil : $0 })
            ?? award.handDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let isHeroWin = heroSeatIndex.map { award.winnerSeats.contains($0) } ?? false

        if desc.isEmpty {
            HStack(spacing: 6) {
                if let runTag {
                    Text(runTag)
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Color(hex: 0xF5D784))
                }
                Text(names)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("+\(amt)")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Color(hex: 0xF5D784))
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x0D1915).opacity(0.96), Color(hex: 0x060E0B).opacity(0.97)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        PokerColors.gold.opacity(isHeroWin ? 0.92 : 0.65),
                        lineWidth: isHeroWin ? 1.5 : 1.25
                    )
            )
            .shadow(
                color: isHeroWin ? PokerColors.gold.opacity(0.45) : .black.opacity(0.35),
                radius: isHeroWin ? 10 : 4,
                y: 2
            )
        } else {
            let parts = splitHandRankDisplay(desc)
            VStack(spacing: -8) {
                HStack(spacing: 4) {
                    if let runTag {
                        Text(runTag)
                            .font(.system(size: compact ? 9.5 : 10, weight: .heavy))
                            .foregroundStyle(Color(hex: 0xF5D784))
                    }
                    Text(names)
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xDCE8E2))
                        .lineLimit(1)
                    Text("·")
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7E9A8E))
                    Text("+\(amt)")
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .heavy))
                        .foregroundStyle(Color(hex: 0x7EE2A8))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x13261F), Color(hex: 0x0C1A15)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(PokerColors.gold.opacity(0.50), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .zIndex(1)

                VStack(spacing: 2) {
                    Text(parts.headline)
                        .font(.system(size: compact ? 13.5 : 16, weight: .heavy))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = parts.detail {
                        Text(detail)
                            .font(.system(size: compact ? 10.5 : 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xF5D784))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, compact ? 11 : 13)
                .padding(.bottom, compact ? 6 : 8)
                .frame(minWidth: compact ? 140 : 160)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x0D1915).opacity(0.96), Color(hex: 0x060E0B).opacity(0.97)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            PokerColors.gold.opacity(isHeroWin ? 0.92 : 0.65),
                            lineWidth: isHeroWin ? 1.5 : 1.25
                        )
                )
                .shadow(
                    color: isHeroWin ? PokerColors.gold.opacity(0.45) : .black.opacity(0.40),
                    radius: isHeroWin ? 12 : 6,
                    y: 2
                )
            }
            .frame(maxWidth: compact ? 295 : 310)
        }
    }
}

private struct RitChoiceSeatPillView: View {
    let choice: RitChoiceKind

    var body: some View {
        let (label, bg, border, fg): (String, Color, Color, Color) = {
            switch choice {
            case .twice:
                return ("2x", PokerColors.emeraldAction.opacity(0.92), PokerColors.gold, .white)
            case .once:
                return ("1x", Color(hex: 0x8A5A12).opacity(0.92), PokerColors.goldSoft, .white)
            case .pending:
                return ("...", Color.black.opacity(0.72), Color.white.opacity(0.35), PokerColors.textMuted)
            }
        }()
        Text(label)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(border, lineWidth: 1))
    }
}

private struct SeatEquityPillView: View {
    let equityBps: Int

    var body: some View {
        let pct = min(100, max(0, (equityBps + 50) / 100))
        let colors: (bg: Color, text: Color, border: Color) = {
            if pct == 100 {
                return (Color(hex: 0x1B7A43), .white, PokerColors.gold)
            }
            if pct >= 60 {
                return (Color(hex: 0x145832).opacity(0.92), Color(hex: 0xD9FFE8), Color(hex: 0x34D399))
            }
            if pct >= 40 {
                return (Color(hex: 0x3A2D0B).opacity(0.92), PokerColors.gold, PokerColors.goldSoft)
            }
            if pct > 0 {
                return (Color(hex: 0x7F2323).opacity(0.92), Color(hex: 0xFFD8D8), Color(hex: 0xE05246))
            }
            return (Color(hex: 0x222C29).opacity(0.85), Color(hex: 0x9FB0AA), Color.white.opacity(0.35))
        }()

        Text("\(pct)%")
            .font(.system(size: 10.5, weight: .heavy))
            .foregroundStyle(colors.text)
            .contentTransition(.numericText())
            .animation(.easeInOut(duration: 0.35), value: pct)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(colors.bg, in: Capsule())
            .overlay(Capsule().strokeBorder(colors.border, lineWidth: pct == 100 ? 1.5 : 1.0))
    }
}

// MARK: - Poker Bet Chip Pill

private struct PokerBetChipPillView: View {
    let amount: Int64
    let bigBlind: Int64
    let displayInBigBlinds: Bool
    var minBuyin: Int64 = 0
    var maxBuyin: Int64 = 0
    var isOversizedAllIn: Bool = false
    var smallBlind: Int64 = 0

    var body: some View {
        let thresholds = computeTableChipThresholds(bigBlind: bigBlind, minBuyin: minBuyin, maxBuyin: maxBuyin, smallBlind: smallBlind)
        let chipColor = pokerBetChipColor(
            amount: amount,
            bigBlind: bigBlind,
            minBuyin: minBuyin,
            maxBuyin: maxBuyin,
            isOversizedAllIn: isOversizedAllIn,
            smallBlind: smallBlind
        )
        let stacked = amount >= thresholds.crimsonMin

        HStack(spacing: 4) {
            Canvas { context, size in
                let r = size.height / 2
                let chipRadius = max(1, r - 0.5)
                if stacked {
                    drawCasinoChipDisc(in: &context, center: CGPoint(x: r, y: r), radius: chipRadius, chipColor: chipColor)
                    drawCasinoChipDisc(in: &context, center: CGPoint(x: r + 3, y: r), radius: chipRadius, chipColor: chipColor)
                } else {
                    drawCasinoChipDisc(in: &context, center: CGPoint(x: r, y: r), radius: chipRadius, chipColor: chipColor)
                }
            }
            .frame(width: stacked ? 18 : 15, height: 15)

            Text(formatChipAmount(chips: amount, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds))
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Color.white)
                .lineLimit(1)
        }
        .padding(.leading, 4)
        .padding(.trailing, 7)
        .padding(.vertical, 2)
        .background(Color(hex: 0x071310).opacity(0.85), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.70), lineWidth: 1))
    }
}

// MARK: - Low Credits Alert Pill & In-Table Refill Sheet

private struct LowCreditsAlertPillView: View {
    let alert: LowCreditsAlert
    let onRefill: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(PokerColors.signalFair)

            Text("Low credits: ~\(alert.remainingMinutes)m left (\(formatCredits(alert.balanceCentiCredits)) cr)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFFE082))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onRefill) {
                Text("Refill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PokerColors.onGold)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
                    .frame(width: 26, height: 26)
            }
            .accessibilityLabel("Dismiss low credits alert")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 5)
        .background(Color(hex: 0x2B1B07).opacity(0.94), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PokerColors.signalFair, lineWidth: 1)
        )
    }
}

private struct InTableRefillSheet: View {
    let walletCenti: Int64?
    let catalog: CreditCatalogResponse?
    let storeProducts: [String: StoreProductInfo]
    let loading: Bool
    let submitting: Bool
    let error: String?
    let pausedForZeroBalance: Bool
    let onDismiss: () -> Void
    let onRetryLoad: () -> Void
    let onPurchasePack: (CreditPackItem) -> Void
    let onRedeemPromo: (String) -> Void
    var remoteConfig: RemoteConfig = .default

    @State private var promoCode: String = ""

    var body: some View {
        VStack(spacing: 0) {
            SheetHeaderBar(title: "Refill Credits", doneDisabled: submitting, onDismiss: onDismiss)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "wallet.pass.fill")
                                .foregroundStyle(PokerColors.gold)
                            Text("Refill Hosting Credits")
                                .font(PokerTypography.titleLarge)
                                .foregroundStyle(PokerColors.textPrimary)
                        }
                        Spacer()
                        if let walletCenti {
                            PokerStatusPill(text: "\(formatCredits(walletCenti)) cr", tone: .gold)
                        }
                    }

                    if pausedForZeroBalance {
                        Text("Table is paused with 0 hosting credits. Top up below to resume immediately without leaving the table.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color(hex: 0xFFE082))
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.signalFair.opacity(0.20), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.signalFair.opacity(0.60), lineWidth: 1)
                            )
                    }

                    if let error {
                        HStack {
                            Text(error)
                                .font(.system(size: 12.5))
                                .foregroundStyle(PokerColors.errorTint)
                            Spacer()
                            if catalog == nil && !loading {
                                Button("Retry", action: onRetryLoad)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(PokerColors.gold)
                            }
                        }
                        .padding(10)
                        .background(PokerColors.crimsonFold.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    if loading && catalog == nil {
                        HStack(spacing: 10) {
                            Spacer()
                            ProgressView().tint(PokerColors.gold)
                            Text("Loading credit packs…")
                                .font(.system(size: 13))
                                .foregroundStyle(PokerColors.textMuted)
                            Spacer()
                        }
                        .padding(.vertical, 12)
                    } else if let catalog {
                        Text(
                            formatHourlyRateSubtitle(
                                hourlyRateCentiCredits: catalog.hourlyRateCentiCredits,
                                tickCostCentiCredits: catalog.tickCostCentiCredits,
                                tickDurationSecs: catalog.tickDurationSecs > 0
                                    ? catalog.tickDurationSecs
                                    : remoteConfig.billing.rates.tickDurationSecs
                            )
                        )
                        .font(PokerTypography.labelMedium)
                        .foregroundStyle(PokerColors.textMuted)

                        let effectiveBetaEnabled = ALLOW_DEV_BILLING_OPTIONS && catalog.betaPurchaseEnabled
                        let anyPackAvailable = catalog.packs.contains { pack in
                            resolvePurchaseMode(
                                hasStoreProduct: storeProducts[pack.sku] != nil,
                                betaPurchaseEnabled: effectiveBetaEnabled
                            ) != .unavailable
                        }
                        let anyStoreIap = catalog.packs.contains { storeProducts[$0.sku] != nil }

                        if anyPackAvailable {
                            Text(anyStoreIap || !ALLOW_DEV_BILLING_OPTIONS ? "Quick Top-Up" : "Quick Top-Up (Beta Sandbox)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(PokerColors.textPrimary)

                            HStack(spacing: 8) {
                                ForEach(catalog.packs, id: \.sku) { pack in
                                    let storeProduct = storeProducts[pack.sku]
                                    let mode = resolvePurchaseMode(
                                        hasStoreProduct: storeProduct != nil,
                                        betaPurchaseEnabled: effectiveBetaEnabled
                                    )
                                    let displayPrice = resolvePackDisplayPrice(
                                        storeDisplayPrice: storeProduct?.displayPrice,
                                        catalogDisplayPrice: pack.displayPrice
                                    )
                                    let packEnabled = mode != .unavailable

                                    Button {
                                        onPurchasePack(pack)
                                    } label: {
                                        VStack(spacing: 2) {
                                            Text("+\(pack.credits) cr")
                                                .font(.system(size: 14, weight: .heavy).monospacedDigit())
                                                .foregroundStyle(packEnabled ? PokerColors.gold : PokerColors.textMuted)
                                            Text(packEnabled ? displayPrice : (ALLOW_DEV_BILLING_OPTIONS ? "IAP Soon" : remoteConfig.billing.iapUnavailableButtonLabel))
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(PokerColors.textMuted)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(pack.badge != nil ? PokerColors.borderGold : PokerColors.borderSubtle, lineWidth: pack.badge != nil ? 1.5 : 1.0)
                                        )
                                        .opacity(packEnabled ? 1.0 : 0.5)
                                    }
                                    .disabled(!packEnabled || submitting)
                                }
                            }
                        } else {
                            Text(
                                ALLOW_DEV_BILLING_OPTIONS
                                    ? "App Store in-app purchases are coming soon. Redeem a promo or voucher code below to refill hosting credits."
                                    : remoteConfig.billing.iapUnavailableCopy.ios
                            )
                                .font(.system(size: 12.5))
                                .foregroundStyle(PokerColors.textMuted)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }

                    Text(remoteConfig.billing.hostingCreditsDisclosure)
                        .font(.system(size: 11))
                        .foregroundStyle(PokerColors.textMuted)

                    if ALLOW_DEV_BILLING_OPTIONS || remoteConfig.billing.promoRedemptionEnabled.ios {
                        PokerHairlineDivider()

                        Text("Or Redeem Promo / Voucher Code")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PokerColors.textPrimary)

                        HStack(spacing: 8) {
                            TextField(remoteConfig.billing.promoPlaceholder, text: $promoCode)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .foregroundStyle(PokerColors.textPrimary)
                                .pokerTextFieldChrome()
                                .disabled(submitting)
                                .onChange(of: promoCode) { _, newVal in
                                    let upper = newVal.uppercased()
                                    if upper != newVal { promoCode = upper }
                                }

                            Button {
                                onRedeemPromo(promoCode)
                            } label: {
                                if submitting {
                                    ProgressView().tint(PokerColors.onGold)
                                } else {
                                    Text("Redeem")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(PokerColors.onGold)
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .disabled(submitting || promoCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }

                    if submitting {
                        HStack(spacing: 8) {
                            Spacer()
                            ProgressView().tint(PokerColors.gold)
                            Text(pausedForZeroBalance ? "Refilling & resuming table…" : "Applying refill…")
                                .font(PokerTypography.labelSmall)
                                .foregroundStyle(PokerColors.gold)
                            Spacer()
                        }
                    }
                }
                .padding(20)
            }
            .background(PokerColors.sheetBg)
        }
        .background(PokerColors.sheetBg.ignoresSafeArea())
    }
}

private struct HeroTurnCueKey: Equatable {
    let isHeroTurn: Bool
    let turnToken: UInt64
}

// MARK: - Buy-In Sheet

private struct BuyInSheet: View {
    let seatIndex: Int
    let minBuyin: Int64
    let maxBuyin: Int64
    let bigBlind: Int64
    let initialBuyIn: Int64
    let initialPref: BuyInPreference
    let requireApproval: Bool
    let ratholeRemainingMinutes: Int?
    let onConfirm: (Int64, BuyInPreference?) -> Void
    let onDismiss: () -> Void

    @State private var sliderVal: Double
    @State private var buyInText: String
    @State private var selectedPref: BuyInPreference?
    @FocusState private var isBuyInFocused: Bool

    init(
        seatIndex: Int,
        minBuyin: Int64,
        maxBuyin: Int64,
        bigBlind: Int64,
        initialBuyIn: Int64,
        initialPref: BuyInPreference,
        requireApproval: Bool = false,
        ratholeRemainingMinutes: Int? = nil,
        onConfirm: @escaping (Int64, BuyInPreference?) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.seatIndex = seatIndex
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.bigBlind = bigBlind
        self.initialBuyIn = initialBuyIn
        self.initialPref = initialPref
        self.requireApproval = requireApproval
        self.ratholeRemainingMinutes = ratholeRemainingMinutes
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        let clamped = min(maxBuyin, max(minBuyin, initialBuyIn))
        _sliderVal = State(initialValue: Double(clamped))
        _buyInText = State(initialValue: String(clamped))
        _selectedPref = State(initialValue: initialPref)
    }

    var body: some View {
        let safeMin = max(1, minBuyin)
        let safeMax = max(safeMin, maxBuyin)
        let halfBuyIn = safeMin + (safeMax - safeMin) / 2
        let amount = min(safeMax, max(safeMin, Int64(sliderVal.rounded())))
        let bbEquiv = formatChipAmount(chips: amount, bigBlind: bigBlind, displayInBigBlinds: true)

        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Sit at Seat \(seatIndex + 1)")
                    .font(PokerTypography.titleLarge)
                    .foregroundStyle(PokerColors.textPrimary)

                HStack(alignment: .center, spacing: 8) {
                    TextField("Chips", text: $buyInText)
                        .keyboardType(.numberPad)
                        .focused($isBuyInFocused)
                        .font(.system(size: 24, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(PokerColors.gold)
                        .pokerTextFieldChrome()
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isBuyInFocused ? PokerColors.gold : PokerColors.borderGold, lineWidth: isBuyInFocused ? 1.5 : 1)
                        )
                        .frame(maxWidth: 160)
                        .onChange(of: buyInText) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            if digits != newValue {
                                buyInText = digits
                                return
                            }
                            if let parsed = Int64(digits), parsed >= safeMin, parsed <= safeMax {
                                sliderVal = Double(parsed)
                                if parsed == safeMin { selectedPref = .min }
                                else if parsed == safeMax { selectedPref = .max }
                                else if parsed == halfBuyIn { selectedPref = .half }
                                else { selectedPref = nil }
                            }
                        }
                        .onChange(of: isBuyInFocused) { _, focused in
                            if !focused {
                                let clamped = min(safeMax, max(safeMin, Int64(buyInText) ?? amount))
                                sliderVal = Double(clamped)
                                buyInText = String(clamped)
                            }
                        }
                    Text("chips (\(bbEquiv))")
                        .font(PokerTypography.bodyMedium)
                        .foregroundStyle(PokerColors.textMuted)
                }

                if let remMins = ratholeRemainingMinutes {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.badge.exclamationmark")
                            .foregroundStyle(PokerColors.gold)
                        Text("Cooldown active: returning within \(remMins)m requires at least your previous stack (\(safeMin) chips).")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(PokerColors.gold)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PokerColors.goldSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                if safeMax > safeMin {
                    HStack(spacing: 8) {
                        buyInPresetButton(label: "Min", target: safeMin, pref: .min, current: amount)
                        buyInPresetButton(label: "50%", target: halfBuyIn, pref: .half, current: amount)
                        buyInPresetButton(label: "Max", target: safeMax, pref: .max, current: amount)
                    }

                    Slider(
                        value: Binding(
                            get: { min(Double(safeMax), max(Double(safeMin), sliderVal)) },
                            set: { val in
                                sliderVal = val
                                let rounded = Int64(val.rounded())
                                buyInText = String(rounded)
                                if rounded == safeMin { selectedPref = .min }
                                else if rounded == safeMax { selectedPref = .max }
                                else if rounded == halfBuyIn { selectedPref = .half }
                                else { selectedPref = nil }
                            }
                        ),
                        in: Double(safeMin)...Double(safeMax)
                    )
                    .tint(PokerColors.gold)
                }

                Button {
                    isBuyInFocused = false
                    let finalAmount = min(safeMax, max(safeMin, Int64(buyInText) ?? amount))
                    onConfirm(finalAmount, selectedPref)
                } label: {
                    Text(requireApproval ? "Request Buy-in" : "Sit Down & Buy In")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .accessibilityIdentifier("table_sit_confirm_btn")

                Spacer(minLength: 0)
            }
            .padding(20)
            .dismissKeyboardOnTap()
            .background(PokerColors.sheetBg)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
        }
    }

    private func buyInPresetButton(label: String, target: Int64, pref: BuyInPreference, current: Int64) -> some View {
        let selected = current == target
        return Button {
            isBuyInFocused = false
            sliderVal = Double(target)
            buyInText = String(target)
            selectedPref = pref
        } label: {
            Text("\(label) (\(target))")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? PokerColors.gold : PokerColors.surfaceElevated)
                )
        }
    }
}

// MARK: - Top-Up / Rebuy Sheet

private struct TopUpSheet: View {
    let currentStack: Int64
    let maxBuyin: Int64
    let bigBlind: Int64
    let isMidHand: Bool
    var requireApproval: Bool = false
    var preferredBuyInAmount: Int64? = nil
    let onConfirm: (Int64) -> Void
    let onDismiss: () -> Void

    @State private var sliderVal: Double = 0

    var body: some View {
        let range = computeTopUpRange(currentStack: currentStack, maxBuyin: maxBuyin, bigBlind: bigBlind)

        VStack(alignment: .leading, spacing: 14) {
            SheetHeaderBar(title: currentStack == 0 ? "Rebuy Chips" : "Add Chips", onDismiss: onDismiss)
            VStack(alignment: .leading, spacing: 2) {
                Text("Current stack: \(currentStack) • Table max: \(maxBuyin)")
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundStyle(PokerColors.textMuted)
                }

                if let range {
                    let amount = min(range.maxAdd, max(range.minAdd, Int64(sliderVal.rounded())))
                    let targetStack = currentStack + amount
                    let bbCount = Double(amount) / Double(max(1, bigBlind))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(amount) chips")
                            .font(.system(size: 24, weight: .heavy).monospacedDigit())
                            .foregroundStyle(PokerColors.gold)
                        Text(String(format: "New stack: %lld (%.1f BB added)", targetStack, bbCount))
                            .font(PokerTypography.labelSmall.monospacedDigit())
                            .foregroundStyle(PokerColors.textMuted)
                    }

                    if isMidHand {
                        Text("Hand in progress — added chips will be queued and applied automatically after this hand.")
                            .font(PokerTypography.labelSmall)
                            .foregroundStyle(PokerColors.gold)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    if range.maxAdd > range.minAdd {
                        HStack(spacing: 8) {
                            if range.quarterAdd < range.halfAdd {
                                topUpPreset("+25%", target: range.quarterAdd, current: amount)
                            }
                            if range.halfAdd < range.maxAdd {
                                topUpPreset("+50%", target: range.halfAdd, current: amount)
                            }
                            topUpPreset("Max", target: range.maxAdd, current: amount)
                        }

                        Slider(
                            value: Binding(
                                get: { min(Double(range.maxAdd), max(Double(range.minAdd), sliderVal)) },
                                set: { sliderVal = $0 }
                            ),
                            in: Double(range.minAdd)...Double(range.maxAdd)
                        )
                        .tint(PokerColors.gold)
                    }

                    Button {
                        onConfirm(amount)
                    } label: {
                        Text(requireApproval ? "Request Reload" : (isMidHand ? "Queue +\(amount) Chips" : "Add +\(amount) Chips"))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                } else {
                    Text("Your stack is already at or above the table max buy-in (\(maxBuyin)).")
                        .font(PokerTypography.bodyMedium)
                        .foregroundStyle(PokerColors.textMuted)

                    Button(action: onDismiss) {
                        Text("Done")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .dismissKeyboardOnTap()
            .background(PokerColors.sheetBg.ignoresSafeArea())
            .keyboardDoneToolbar()
            .onAppear {
                if let range {
                    let defaultAdd: Int64
                    if currentStack <= 0, let preferredBuyInAmount, preferredBuyInAmount > 0 {
                        defaultAdd = min(range.maxAdd, max(range.minAdd, preferredBuyInAmount))
                    } else if currentStack > 0, let preferredBuyInAmount, preferredBuyInAmount > currentStack {
                        defaultAdd = min(range.maxAdd, max(range.minAdd, preferredBuyInAmount - currentStack))
                    } else {
                        defaultAdd = range.maxAdd
                    }
                    sliderVal = Double(defaultAdd)
                }
            }
    }

    private func topUpPreset(_ label: String, target: Int64, current: Int64) -> some View {
        let selected = current == target
        return Button {
            sliderVal = Double(target)
        } label: {
            Text("\(label) (+\(target))")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? PokerColors.gold : PokerColors.surfaceElevated)
                )
        }
    }
}

// MARK: - Unified Table Settings Sheet

private struct TableSettingsSheet: View {
    let displayPrefs: GameplayDisplayPrefs
    let currentAvatarId: String?
    let heroDisplayName: String
    var hostedByName: String? = nil
    var tableShareText: String? = nil
    let straddleEnabled: Bool
    let straddleSubtitle: String
    let heroStraddleOptIn: Bool
    var statsEnabled: Bool = false
    let isFundingOwner: Bool
    let canManageFloor: Bool
    var canEndTable: Bool = false
    var isTournamentMode: Bool = false
    let isPaused: Bool
    let canTogglePause: Bool
    let onOpenAvatarPicker: () -> Void
    let onToggleStraddle: (Bool) -> Void
    let onToggleHideHoleCards: (Bool) -> Void
    let onToggleFourColor: (Bool) -> Void
    let onToggleBigBlinds: (Bool) -> Void
    var onToggleShowHandStrength: (Bool) -> Void = { _ in }
    var onToggleTableScreenPrivacy: (Bool) -> Void = { _ in }
    var onToggleShowLiveActivityCards: (Bool) -> Void = { _ in }
    var onToggleShowTableHud: (Bool) -> Void = { _ in }
    let onToggleSound: (Bool) -> Void
    let onToggleHaptics: (Bool) -> Void
    var onSelectWheelSensitivity: (WheelDialSensitivity) -> Void = { _ in }
    var onUpdateCustomPreflopPresets: ([Float]) -> Void = { _ in }
    var onUpdateCustomPostflopPresets: ([Int]) -> Void = { _ in }
    var onResetBettingWheelPrefs: () -> Void = {}
    let onOpenRealFeltGuide: () -> Void
    let onOpenRefill: () -> Void
    let onTogglePause: () -> Void
    let onOpenGameSettings: () -> Void
    let onQueueBombPot: () -> Void
    let onOpenFloorControls: () -> Void
    let onTerminateTable: () -> Void
    let onOpenGrievance: () -> Void
    let onOpenFairness: () -> Void
    var onOpenStats: (() -> Void)? = nil
    let onLeaveTable: () -> Void
    let onDismiss: () -> Void

    @State private var wheelExpanded: Bool = false

    var body: some View {
        let curPreflop = displayPrefs.customPreflopPresets.count == 3 ? displayPrefs.customPreflopPresets : defaultPreflopPresets
        let curPostflop = displayPrefs.customPostflopPresets.count == 3 ? displayPrefs.customPostflopPresets : defaultPostflopPresets
        let preflopSummary = curPreflop.map { v in
            let t = Int((v * 10).rounded())
            return (t % 10 == 0) ? "\(t / 10)x" : "\(t / 10).\(t % 10)x"
        }.joined(separator: " ")
        let postflopSummary = curPostflop.map { "\($0)%" }.joined(separator: " ")
        let wheelSummary = "\(displayPrefs.wheelDialSensitivity.label) • \(preflopSummary) • \(postflopSummary)"

        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Table Settings")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                if let hostedBy = hostedByName, !hostedBy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    PokerStatusPill(text: "Hosted by \(hostedBy)", tone: .gold)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PokerColors.textMuted)
                        .frame(width: 30, height: 30)
                        .background(PokerColors.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // Player Avatar Strip
                    Button(action: onOpenAvatarPicker) {
                        HStack {
                            HStack(spacing: 10) {
                                PokerAvatarBadge(
                                    avatarId: currentAvatarId,
                                    displayName: heroDisplayName.isEmpty ? "P" : heroDisplayName,
                                    size: 34,
                                    borderColor: PokerColors.gold
                                )
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("Player Avatar")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(PokerColors.textPrimary)
                                    Text(PokerAvatarCatalog.find(currentAvatarId)?.label ?? "Using initials")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(PokerColors.textMuted)
                                }
                            }
                            Spacer()
                            Text("Change ›")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(PokerColors.gold.opacity(0.30), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Quick Actions Row
                    HStack(spacing: 8) {
                        quickActionTile(
                            title: "Gesture Guide",
                            icon: "hand.tap.fill",
                            tint: PokerColors.gold,
                            action: onOpenRealFeltGuide
                        )
                        if statsEnabled, let onOpenStats {
                            quickActionTile(
                                title: "My Stats",
                                icon: "chart.bar.xaxis",
                                tint: PokerColors.gold,
                                action: onOpenStats
                            )
                        }
                        quickActionTile(
                            title: "Fair Deal",
                            icon: "checkmark.shield.fill",
                            tint: PokerColors.signalGood,
                            action: onOpenFairness
                        )
                    }

                    // Grouped Card 1 — Table & Cards
                    sectionHeader("TABLE & CARDS")
                    settingsCard {
                        settingToggle(
                            icon: "eye.slash.fill",
                            iconTint: PokerColors.gold,
                            title: "Peek to Reveal",
                            subtitle: "Hold cards to peek",
                            isOn: displayPrefs.hideHoleCardsByDefault,
                            onChange: onToggleHideHoleCards
                        )
                        cardDivider()
                        settingToggle(
                            icon: "suit.spade.fill",
                            iconTint: Color(hex: 0x60A5FA),
                            title: "4-Color Deck",
                            isOn: displayPrefs.fourColorDeck,
                            onChange: onToggleFourColor
                        )
                        cardDivider()
                        settingToggle(
                            icon: "number.circle.fill",
                            iconTint: PokerColors.gold,
                            title: "Stacks in BB",
                            isOn: displayPrefs.displayInBigBlinds,
                            onChange: onToggleBigBlinds
                        )
                        cardDivider()
                        settingToggle(
                            icon: "sparkles",
                            iconTint: PokerColors.signalGood,
                            title: "Hand Strength",
                            isOn: displayPrefs.showHandStrength,
                            onChange: onToggleShowHandStrength
                        )
                        if statsEnabled {
                            cardDivider()
                            settingToggle(
                                icon: "chart.xyaxis.line",
                                iconTint: Color(hex: 0xA78BFA),
                                title: "Seat Stats HUD",
                                isOn: displayPrefs.showTableHud,
                                onChange: onToggleShowTableHud
                            )
                        }
                        if straddleEnabled {
                            cardDivider()
                            settingToggle(
                                icon: "bolt.fill",
                                iconTint: PokerColors.gold,
                                title: "Auto-Straddle (2×BB)",
                                subtitle: straddleSubtitle,
                                isOn: heroStraddleOptIn,
                                onChange: onToggleStraddle
                            )
                        }
                    }

                    // Grouped Card 2 — Betting Wheel (collapsible)
                    let preflopStops: [Float] = [2.0, 2.2, 2.5, 3.0, 3.5, 4.0]
                    let postflopStops: [Int] = [25, 33, 50, 67, 75, 100, 125, 150]
                    settingsCard {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                wheelExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                iconBadge("dial.medium.fill", tint: PokerColors.gold)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Betting Wheel")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(PokerColors.textPrimary)
                                    Text(wheelSummary)
                                        .font(.system(size: 11))
                                        .foregroundStyle(PokerColors.textMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: wheelExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(PokerColors.gold)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if wheelExpanded {
                            cardDivider()
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("360° Dial Sensitivity")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(PokerColors.textPrimary)
                                    Spacer()
                                    Button("Reset") {
                                        onResetBettingWheelPrefs()
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(PokerColors.textMuted)
                                    .buttonStyle(.plain)
                                }

                                HStack(spacing: 8) {
                                    ForEach(WheelDialSensitivity.allCases, id: \.self) { mode in
                                        let selected = displayPrefs.wheelDialSensitivity == mode
                                        Button {
                                            onSelectWheelSensitivity(mode)
                                        } label: {
                                            Text(mode.label)
                                                .font(.system(size: 11.5, weight: .bold))
                                                .foregroundStyle(selected ? Color(hex: 0x1A1304) : PokerColors.textPrimary)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 7)
                                                .background(selected ? PokerColors.gold : PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .strokeBorder(selected ? PokerColors.gold : PokerColors.gold.opacity(0.30), lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                Text("Preflop")
                                    .font(.system(size: 11))
                                    .foregroundStyle(PokerColors.textMuted)

                                HStack(spacing: 8) {
                                    ForEach(0..<curPreflop.count, id: \.self) { idx in
                                        let value = curPreflop[idx]
                                        let tenths = Int((value * 10).rounded())
                                        let label = (tenths % 10 == 0) ? "\(tenths / 10)x" : "\(tenths / 10).\(tenths % 10)x"
                                        Button {
                                            let curStop = preflopStops.firstIndex(where: { abs($0 - value) < 0.05 }) ?? 0
                                            let nextVal = preflopStops[(curStop + 1) % preflopStops.count]
                                            var updated = curPreflop
                                            updated[idx] = nextVal
                                            onUpdateCustomPreflopPresets(updated)
                                        } label: {
                                            Text(label)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(PokerColors.gold)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 7)
                                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .strokeBorder(PokerColors.gold.opacity(0.40), lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                Text("Postflop / PLO")
                                    .font(.system(size: 11))
                                    .foregroundStyle(PokerColors.textMuted)

                                HStack(spacing: 8) {
                                    ForEach(0..<curPostflop.count, id: \.self) { idx in
                                        let value = curPostflop[idx]
                                        Button {
                                            let curStop = postflopStops.firstIndex(of: value) ?? 0
                                            let nextVal = postflopStops[(curStop + 1) % postflopStops.count]
                                            var updated = curPostflop
                                            updated[idx] = nextVal
                                            onUpdateCustomPostflopPresets(updated)
                                        } label: {
                                            Text("\(value)%")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(PokerColors.gold)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 7)
                                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .strokeBorder(PokerColors.gold.opacity(0.40), lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                        }
                    }

                    // Grouped Card 3 — Audio, Privacy & Live
                    sectionHeader("AUDIO, PRIVACY & LIVE")
                    settingsCard {
                        settingToggle(
                            icon: "speaker.wave.2.fill",
                            iconTint: PokerColors.signalGood,
                            title: "Sound Effects",
                            isOn: displayPrefs.soundEffectsEnabled,
                            onChange: onToggleSound
                        )
                        cardDivider()
                        settingToggle(
                            icon: "iphone.radiowaves.left.and.right",
                            iconTint: PokerColors.gold,
                            title: "Haptics",
                            isOn: displayPrefs.hapticsEnabled,
                            onChange: onToggleHaptics
                        )
                        cardDivider()
                        settingToggle(
                            icon: "lock.shield.fill",
                            iconTint: Color(hex: 0x60A5FA),
                            title: "Screen Privacy",
                            subtitle: "Hide cards during recording",
                            isOn: displayPrefs.tableScreenPrivacy,
                            onChange: onToggleTableScreenPrivacy
                        )
                        cardDivider()
                        settingToggle(
                            icon: "rectangle.inset.filled.and.person.filled",
                            iconTint: Color(hex: 0xFBBF24),
                            title: "Live Hole Cards",
                            subtitle: "Show cards in Live Activity",
                            isOn: displayPrefs.showLiveActivityCards,
                            onChange: onToggleShowLiveActivityCards
                        )
                    }

                    // Grouped Card 4 — Host & Floor
                    let showCashFloorControls = canManageFloor && !isTournamentMode
                    if isFundingOwner || showCashFloorControls {
                        sectionHeader("HOST & FLOOR")
                        settingsCard {
                            if isFundingOwner {
                                compactActionRow(title: "Hosting Credits", icon: "creditcard.fill", tint: PokerColors.gold, action: onOpenRefill)
                                if showCashFloorControls { cardDivider() }
                            }
                            if showCashFloorControls {
                                if canTogglePause {
                                    compactActionRow(
                                        title: isPaused ? "Resume Table" : "Pause Table",
                                        icon: isPaused ? "play.circle.fill" : "pause.circle.fill",
                                        tint: PokerColors.textPrimary,
                                        action: onTogglePause
                                    )
                                    cardDivider()
                                }
                                compactActionRow(title: "Table Rules", icon: "slider.horizontal.3", tint: PokerColors.gold, action: onOpenGameSettings)
                                cardDivider()
                                compactActionRow(title: "Queue Bomb Pot", icon: "flame.fill", tint: PokerColors.gold, action: onQueueBombPot)
                                cardDivider()
                                compactActionRow(title: "Player Controls", icon: "person.2.badge.gearshape.fill", tint: PokerColors.gold, action: onOpenFloorControls)
                                if canEndTable {
                                    cardDivider()
                                    compactActionRow(title: "End Table", icon: "xmark.octagon.fill", tint: PokerColors.errorTint, destructive: true, action: onTerminateTable)
                                }
                            }
                        }
                    }

                    // 2-up Footer Action Row
                    HStack(spacing: 8) {
                        Button(action: onOpenGrievance) {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.bubble.fill")
                                    .font(.system(size: 13.5))
                                Text("Report Issue")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(PokerColors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        Button(action: onLeaveTable) {
                            HStack(spacing: 6) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                    .font(.system(size: 13.5))
                                Text("Leave Table")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(PokerColors.crimsonFold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PokerColors.crimsonFold.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.crimsonFold.opacity(0.45), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .padding(.top, 4)
            }
            .background(PokerColors.sheetBg)
        }
        .background(PokerColors.sheetBg.ignoresSafeArea())
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(PokerColors.gold)
            .padding(.leading, 4)
            .padding(.top, 2)
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func cardDivider() -> some View {
        PokerHairlineDivider()
            .padding(.horizontal, 12)
    }

    private func iconBadge(_ systemName: String, tint: Color, destructive: Bool = false) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(destructive ? 0.18 : 0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func quickActionTile(
        title: String,
        icon: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(0.30), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func settingToggle(
        icon: String,
        iconTint: Color,
        title: String,
        subtitle: String? = nil,
        isOn: Bool,
        onChange: @escaping (Bool) -> Void
    ) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { onChange($0) })) {
            HStack(spacing: 10) {
                iconBadge(icon, tint: iconTint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(PokerColors.textMuted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .tint(PokerColors.gold)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func compactActionRow(
        title: String,
        icon: String,
        tint: Color,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                iconBadge(icon, tint: tint, destructive: destructive)
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(destructive ? tint : PokerColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Floor Controls Sheet

private struct FloorControlsSheet: View {
    let state: TableUiState
    let onToggleCoHost: (_ userId: Int64, _ promote: Bool) -> Void
    let onKickPlayer: (_ userId: Int64, _ seat: Int, _ ban: Bool, _ reason: String) -> Void
    let onForceSitOut: (_ userId: Int64, _ seat: Int) -> Void
    let onAdjustStack: (_ seat: Int, _ delta: Int64, _ reason: String) -> Void
    let onRefreshBuyinRequests: () -> Void
    let onDecideBuyinRequest: (_ reqId: Int64, _ approve: Bool) -> Void
    let onDismiss: () -> Void

    @State private var stackDeltaText = ""
    @State private var stackReason = "Floor adjustment"
    @State private var selectedSeatForAdjust: Int? = nil
    @State private var kickConfirmSeat: SeatView? = nil

    var body: some View {
        let seatedPlayers = state.seats.filter { $0.status != .empty && $0.userId > 0 }
        let seatedUserIds = Set(seatedPlayers.map { $0.userId })
        let unseatedCoHosts = state.coHostUserIds.filter { !seatedUserIds.contains($0) }.sorted()

        VStack(spacing: 0) {
            SheetHeaderBar(title: "Floor Player Controls", onDismiss: onDismiss)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 6)

            if !state.isQuickSeat, !state.isTournamentMode, let hostedBy = state.launchedByName, !hostedBy.isEmpty {
                HStack {
                    Text("Hosted by \(hostedBy)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Seated Player Management & Co-Host Delegation
                    Text("SEATED PLAYERS")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)

                    if seatedPlayers.isEmpty {
                        Text("No seated players.")
                            .font(.system(size: 13))
                            .foregroundStyle(PokerColors.textMuted)
                    } else {
                        ForEach(seatedPlayers, id: \.seat) { seat in
                            let isSeatHost = state.isTableHostUser(seat.userId)
                            let isSeatClubManager = state.clubManagerUserIds.contains(seat.userId)
                            let isSeatCoHost = state.coHostUserIds.contains(seat.userId)
                            let canToggleSeatCoHost = state.canToggleCoHost(for: seat.userId)
                            let coHostBusy = state.coHostBusyUserId == seat.userId
                            PokerSurfaceCard(cornerRadius: 14, padding: 12) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        Text("Seat \(seat.seat + 1) • \(seat.displayName)")
                                            .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(PokerColors.textPrimary)
                                            .lineLimit(1)
                                        if isSeatHost {
                                            PokerStatusPill(text: "HOST", tone: .gold)
                                        } else if isSeatClubManager {
                                            PokerStatusPill(text: "MANAGER", tone: .live)
                                        }
                                        if isSeatCoHost {
                                            PokerStatusPill(text: "CO-HOST", tone: .gold)
                                        }
                                        Spacer()
                                        Text("\(seat.stack) chips")
                                            .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                                            .foregroundStyle(PokerColors.gold)
                                    }

                                    if canToggleSeatCoHost {
                                        Button {
                                            onToggleCoHost(seat.userId, !isSeatCoHost)
                                        } label: {
                                            Text(isSeatCoHost ? "Remove Co-Host" : "Make Co-Host")
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(PokerColors.gold)
                                                .padding(.horizontal, 10)
                                                .frame(height: 30)
                                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(PokerColors.borderGold, lineWidth: 1))
                                        }
                                        .disabled(coHostBusy)
                                    }

                                    HStack(spacing: 8) {
                                        Button {
                                            onForceSitOut(seat.userId, seat.seat)
                                        } label: {
                                            Text("Force Sit-Out")
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(PokerColors.textPrimary)
                                                .padding(.horizontal, 10)
                                                .frame(height: 30)
                                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }

                                        Spacer()

                                        Button {
                                            kickConfirmSeat = seat
                                        } label: {
                                            Text("Kick (Allow Rejoin)")
                                                .font(.system(size: 11.5, weight: .bold))
                                                .foregroundStyle(Color.white)
                                                .padding(.horizontal, 10)
                                                .frame(height: 30)
                                                .background(PokerColors.crimsonFold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if state.canManageCoHosts && !unseatedCoHosts.isEmpty {
                        PokerHairlineDivider()
                        Text("UNSEATED CO-HOSTS")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                        ForEach(unseatedCoHosts, id: \.self) { uid in
                            let busy = state.coHostBusyUserId == uid
                            let label = (uid == state.launchedByUserId && !(state.launchedByName ?? "").isEmpty)
                                ? "\(state.launchedByName ?? "") (Host)"
                                : "Player #\(uid)"
                            HStack {
                                Text(label)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(PokerColors.textPrimary)
                                Spacer()
                                Button {
                                    onToggleCoHost(uid, false)
                                } label: {
                                    Text("Remove")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(PokerColors.crimsonFold)
                                        .padding(.horizontal, 10)
                                        .frame(height: 28)
                                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .disabled(busy)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }

                    PokerHairlineDivider()

                    // 2. Buy-In & Reload Approval Requests
                    HStack {
                        Text("BUY-IN & RELOAD REQUESTS")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                        Spacer()
                        Button("Refresh", action: onRefreshBuyinRequests)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                    }

                    BuyinRequestsListSection(
                        requests: state.pendingBuyinRequests,
                        loading: state.buyinRequestsLoading,
                        errorMessage: state.buyinRequestsError,
                        decidingIds: state.buyinRequestDecidingIds,
                        onDecide: onDecideBuyinRequest
                    )
                }
                .padding(20)
            }
            .background(PokerColors.sheetBg)
            .alert(
                "Kick \(kickConfirmSeat?.displayName ?? "Player")?",
                isPresented: Binding(
                    get: { kickConfirmSeat != nil },
                    set: { if !$0 { kickConfirmSeat = nil } }
                ),
                presenting: kickConfirmSeat
            ) { target in
                Button("Cancel", role: .cancel) {
                    kickConfirmSeat = nil
                }
                Button("Kick (Allow Rejoin)", role: .destructive) {
                    onKickPlayer(target.userId, target.seat, false, "Removed by floor")
                    kickConfirmSeat = nil
                }
            } message: { target in
                Text("This removes \(target.displayName) from Seat \(target.seat + 1) and returns their remaining chips. They are NOT banned and may rejoin an open seat anytime.")
            }
        }
    }
}

// MARK: - Buy-in & Reload Requests Sheet & List

private struct BuyinRequestsSheet: View {
    let requests: [BuyinRequestItem]
    let loading: Bool
    let errorMessage: String?
    let decidingIds: Set<Int64>
    let onRefresh: () -> Void
    let onDecide: (_ requestId: Int64, _ approve: Bool) -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SheetHeaderBar(title: "Buy-in & Reload Requests", onDismiss: onDismiss) {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(PokerColors.gold)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    BuyinRequestsListSection(
                        requests: requests,
                        loading: loading,
                        errorMessage: errorMessage,
                        decidingIds: decidingIds,
                        onDecide: onDecide
                    )
                }
                .padding(20)
            }
            .background(PokerColors.sheetBg)
        }
        .background(PokerColors.sheetBg.ignoresSafeArea())
    }
}

private struct BuyinRequestsListSection: View {
    let requests: [BuyinRequestItem]
    let loading: Bool
    let errorMessage: String?
    let decidingIds: Set<Int64>
    let onDecide: (_ requestId: Int64, _ approve: Bool) -> Void

    var body: some View {
        if loading && requests.isEmpty {
            HStack(spacing: 8) {
                ProgressView().tint(PokerColors.gold)
                Text("Loading requests...")
                    .font(.system(size: 13))
                    .foregroundStyle(PokerColors.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        } else if let errorMessage, requests.isEmpty {
            Text(errorMessage)
                .font(.system(size: 12.5))
                .foregroundStyle(PokerColors.errorTint)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PokerColors.crimsonFold.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
        } else if requests.isEmpty {
            Text("No pending buy-in or reload requests.")
                .font(.system(size: 13))
                .foregroundStyle(PokerColors.textMuted)
        } else {
            ForEach(requests) { req in
                let busy = decidingIds.contains(req.requestId)
                let kindLabel = req.kind == "reload" ? "Reload" : "Buy-in"
                PokerSurfaceCard(cornerRadius: 14, padding: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(req.displayName) • Seat \(req.seat + 1)")
                                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(PokerColors.textPrimary)
                                Text("\(kindLabel) • \(req.amount) chips")
                                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                                    .foregroundStyle(PokerColors.gold)
                            }
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            Button {
                                onDecide(req.requestId, true)
                            } label: {
                                Text("Approve")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(PokerColors.emeraldAction, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .disabled(busy)

                            Button {
                                onDecide(req.requestId, false)
                            } label: {
                                Text("Decline")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(PokerColors.crimsonFold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .disabled(busy)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Direct Seat-Tap Manager Action Sheet

private struct ManagerSeatActionSheet: View {
    let seat: SeatView
    var canManageCoHosts: Bool = false
    var isTableHost: Bool = false
    var isClubManager: Bool = false
    var isCoHost: Bool = false
    var coHostBusy: Bool = false
    var onToggleCoHost: () -> Void = {}
    let onKick: () -> Void
    let onForceSitOut: () -> Void
    let onAdjustStack: (_ delta: Int64, _ reason: String) -> Void
    let onDismiss: () -> Void

    @State private var showAdjustFields = false
    @State private var deltaText = ""
    @State private var reasonText = "Floor adjustment"
    @State private var activeStatInfo: StatInfoRequest? = nil
    @State private var showStatGuide = false

    var body: some View {
        let name = seat.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Seat \(seat.seat + 1)"
            : seat.displayName

        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    PokerAvatarBadge(
                        avatarId: seat.avatarId,
                        displayName: name,
                        size: 42,
                        borderColor: PokerColors.gold
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(name)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(PokerColors.textPrimary)
                            if isTableHost {
                                Text("HOST")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(PokerColors.onGold)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            } else if isClubManager {
                                Text("MANAGER")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(PokerColors.signalGood)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(PokerColors.signalGood.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(PokerColors.signalGood.opacity(0.45), lineWidth: 1))
                            }
                            if isCoHost {
                                Text("CO-HOST")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(isTableHost ? PokerColors.gold : PokerColors.onGold)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(isTableHost ? PokerColors.gold.opacity(0.16) : PokerColors.gold, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(isTableHost ? PokerColors.gold.opacity(0.55) : Color.clear, lineWidth: 1))
                            }
                        }
                        Text("Seat \(seat.seat + 1) • Stack \(seat.stack) chips")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(PokerColors.gold)
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                if canManageCoHosts {
                    Button(action: onToggleCoHost) {
                        HStack {
                            Label(isCoHost ? "Remove Co-Host" : "Make Co-Host", systemImage: "person.badge.shield.checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(PokerColors.gold)
                            Spacer()
                        }
                        .padding(14)
                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(coHostBusy)
                }

                Button(action: onKick) {
                    HStack {
                        Label("Kick from Seat (Allow Rejoin)", systemImage: "person.fill.xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.white)
                        Spacer()
                    }
                    .padding(14)
                    .background(PokerColors.crimsonFold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button(action: onForceSitOut) {
                    HStack {
                        Label("Force Sit Out", systemImage: "pause.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(PokerColors.textPrimary)
                        Spacer()
                    }
                    .padding(14)
                    .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Spacer(minLength: 0)
            }
            .padding(20)
            .dismissKeyboardOnTap()
            .background(PokerColors.surfaceDark)
            .keyboardDoneToolbar()
            .navigationTitle("Manage Seat \(seat.seat + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
        }
    }
}

// MARK: - Opponent Intel & Notes Sheet (with integrated Host Controls & Paywall)

private struct OpponentIntelSheetView: View {
    let seat: SeatView
    let viewModel: TableViewModel
    let tableHud: TableHudResponse?
    let canManage: Bool
    var canManageCoHosts: Bool = false
    var isTableHost: Bool = false
    var isClubManager: Bool = false
    var isCoHost: Bool = false
    var coHostBusy: Bool = false
    var onToggleCoHost: () -> Void = {}
    let trialDays: Int
    var proMonthlySku: String = ""
    var proAnnualSku: String = ""
    var onOpenBilling: (() -> Void)? = nil
    let onKick: () -> Void
    let onForceSitOut: () -> Void
    let onAdjustStack: (_ delta: Int64, _ reason: String) -> Void
    let onDismiss: () -> Void

    private enum IntelTab: Int, CaseIterable, Identifiable {
        case stats = 0
        case vsYou = 1
        case showdowns = 2
        case note = 3

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .stats: return "Stats"
            case .vsYou: return "Vs You"
            case .showdowns: return "Showdowns"
            case .note: return "Note"
            }
        }
    }

    @State private var selectedTab: IntelTab = .stats
    @State private var selectedVariant: String = "all"
    @State private var intel: OpponentIntelResponse?
    @State private var entitlement: StatsEntitlement?
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var selectedColorTag: StatsColorTag = .none
    @State private var noteTextDraft: String = ""
    @State private var savingNote = false
    @State private var noteStatus: String?
    @State private var noteError: String?
    @State private var showPaywall = false
    @State private var showHostControls = false
    @State private var showAdjustFields = false
    @State private var deltaText = ""
    @State private var reasonText = "Floor adjustment"
    @State private var activeStatInfo: StatInfoRequest? = nil
    @State private var showStatGuide = false

    private var playerName: String {
        let trimmed = seat.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Seat \(seat.seat + 1)" : trimmed
    }

    private var isPro: Bool {
        if let ent = entitlement { return ent.isPro }
        if let intel { return intel.isPro }
        return tableHud?.isPro ?? false
    }

    private let variantOptions: [(id: String, label: String)] = statsVariantFilterOptions

    var body: some View {
        Group {
            if showPaywall {
                StatsProPaywallSheetView(
                    initialEntitlement: entitlement,
                    trialDays: trialDays,
                    proMonthlySku: proMonthlySku,
                    proAnnualSku: proAnnualSku,
                    complianceNotice: intel?.complianceNotice ?? STATS_COMPLIANCE_DEFAULT_NOTICE,
                    onLoadEntitlement: { await viewModel.getStatsEntitlement() },
                    onLoadWalletCenti: { await viewModel.fetchStatsWalletCenti() },
                    onStartTrial: { await viewModel.startStatsTrial() },
                    onRedeemPass: { kind, idemKey in await viewModel.redeemStatsPass(passKind: kind, idempotencyKey: idemKey) },
                    onOpenBilling: onOpenBilling.map { openBilling in
                        {
                            showPaywall = false
                            onDismiss()
                            openBilling()
                        }
                    },
                    onEntitlementUpdated: { updated in
                        entitlement = updated
                        Task { await loadIntel() }
                    },
                    onDismiss: { showPaywall = false }
                )
            } else {
                intelContentView
            }
        }
        .background(PokerColors.surfaceDark.ignoresSafeArea())
        .task(id: "\(seat.userId)|\(selectedVariant)") {
            await loadIntel()
        }
        .onAppear {
            selectedTab = .stats
            if let existing = tableHud?.players.first(where: { $0.userId == seat.userId })?.note {
                selectedColorTag = StatsColorTag.fromWire(existing.colorTag)
                noteTextDraft = String((existing.noteText ?? "").prefix(280))
            }
        }
        .onChange(of: seat.userId) { _, _ in
            selectedTab = .stats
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

    private var intelContentView: some View {
        VStack(spacing: 0) {
            SheetHeaderBar(title: playerName, onDismiss: onDismiss)
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    headerCard
                    colorTagSelectorRow
                    intelTabBar

                    switch selectedTab {
                    case .stats:
                        statsTabContent
                    case .vsYou:
                        vsYouTabContent
                    case .showdowns:
                        showdownsTabContent
                    case .note:
                        privateNoteTabContent
                    }

                    if canManage {
                        hostManageSeatCard
                    }

                    Text(intel?.complianceNotice ?? STATS_COMPLIANCE_DEFAULT_NOTICE)
                        .font(.system(size: 10.5))
                        .foregroundStyle(PokerColors.textMuted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 20)
            }
        }
        .dismissKeyboardOnTap()
        .keyboardDoneToolbar()
    }

    private var intelTabBar: some View {
        HStack(spacing: 0) {
            ForEach(IntelTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 6) {
                        Text(tab.title)
                            .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? PokerColors.gold : PokerColors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Rectangle()
                            .fill(isSelected ? PokerColors.gold : Color.clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("intel_tab_\(tab.rawValue)")
            }
        }
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statsTabContent: some View {
        variantFilterRow
        if loading && intel == nil {
            intelLoadingView
        } else if let errorMessage {
            intelErrorView(errorMessage)
        } else if let intel {
            if intel.statsSuppressed || !intel.hudAllowed {
                suppressedCard
            } else {
                OpponentCoreStatsCardView(intel: intel) { activeStatInfo = $0 }
                if intel.proLocked {
                    proLockedTeaserCard
                } else {
                    if let tips = intel.exploitTips, !tips.isEmpty {
                        OpponentExploitTipsCardView(tips: tips)
                    }
                    if let adv = intel.advanced {
                        StatsTendenciesCardView(
                            title: "Preflop & Postflop Tendencies",
                            advanced: adv,
                            handsDealt: intel.handsDealt,
                            cardBackground: Color(hex: 0x0A1813),
                            cardPadding: 12
                        ) { activeStatInfo = $0 }
                    }
                    if let split = intel.profitSplit {
                        StatsProfitSplitCardView(
                            split: split,
                            handsDealt: intel.handsDealt,
                            cardBackground: Color(hex: 0x0A1813),
                            cardPadding: 12
                        ) { activeStatInfo = $0 }
                    }
                    if let sizing = intel.sizing {
                        StatsSizingCardView(
                            sizing: sizing,
                            handsDealt: intel.handsDealt,
                            cardBackground: Color(hex: 0x0A1813),
                            cardPadding: 12
                        ) { activeStatInfo = $0 }
                    }
                    if let pos = intel.byPosition, !pos.isEmpty {
                        StatsPositionsCardView(
                            rows: pos,
                            handsDealt: intel.handsDealt,
                            cardBackground: Color(hex: 0x0A1813),
                            cardPadding: 12
                        ) { activeStatInfo = $0 }
                    }
                    if let stk = intel.byStack, !stk.isEmpty {
                        StatsStackSplitsCardView(
                            rows: stk,
                            handsDealt: intel.handsDealt,
                            cardBackground: Color(hex: 0x0A1813),
                            cardPadding: 12
                        ) { activeStatInfo = $0 }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var vsYouTabContent: some View {
        if loading && intel == nil {
            intelLoadingView
        } else if let errorMessage {
            intelErrorView(errorMessage)
        } else if let intel {
            if intel.statsSuppressed || !intel.hudAllowed {
                intelEmptyMessageCard("Head-to-head history is available at Club tables with Opponent HUD enabled.")
            } else if intel.proLocked {
                proLockedTeaserCard
            } else if let h2h = intel.h2h, h2h.handsTogether > 0 {
                OpponentH2hCardView(h2h: h2h) { activeStatInfo = $0 }
            } else {
                intelEmptyMessageCard("No shared hands recorded against this player yet.")
            }
        }
    }

    @ViewBuilder
    private var showdownsTabContent: some View {
        if loading && intel == nil {
            intelLoadingView
        } else if let errorMessage {
            intelErrorView(errorMessage)
        } else if let intel {
            if intel.statsSuppressed || !intel.hudAllowed {
                intelEmptyMessageCard("Revealed showdown history is available at Club tables with Opponent HUD enabled.")
            } else if intel.proLocked {
                proLockedTeaserCard
            } else if let showdowns = intel.showdowns, !showdowns.isEmpty {
                StatsShowdownsCardView(
                    showdowns: showdowns,
                    handsDealt: intel.handsDealt,
                    maxCount: 10,
                    cardBackground: Color(hex: 0x0A1813),
                    cardPadding: 12
                ) { activeStatInfo = $0 }
            } else {
                intelEmptyMessageCard("No revealed showdowns recorded yet.")
            }
        }
    }

    private var intelLoadingView: some View {
        HStack(spacing: 8) {
            ProgressView().tint(PokerColors.gold)
            Text("Loading player intel…")
                .font(.system(size: 12.5))
                .foregroundStyle(PokerColors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
    }

    private func intelErrorView(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(PokerColors.errorTint)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.crimsonFold.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func intelEmptyMessageCard(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12))
            .foregroundStyle(PokerColors.textMuted)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private var headerCard: some View {
        let archColor = statsArchetypeColor(intel?.archetype?.key)
        HStack(spacing: 12) {
            PokerAvatarBadge(
                avatarId: seat.avatarId,
                displayName: playerName,
                size: 46,
                borderColor: selectedColorTag == .none ? PokerColors.gold : Color(hex: selectedColorTag.hexColor)
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Seat \(seat.seat + 1) • \(seat.stack.formatted()) chips")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                    if isTableHost {
                        Text("HOST")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PokerColors.gold, in: Capsule())
                    } else if isClubManager {
                        Text("MANAGER")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(PokerColors.signalGood)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PokerColors.signalGood.opacity(0.16), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.signalGood.opacity(0.45), lineWidth: 1))
                    }
                    if isCoHost {
                        Text("CO-HOST")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(isTableHost ? PokerColors.gold : PokerColors.onGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(isTableHost ? PokerColors.gold.opacity(0.16) : PokerColors.gold, in: Capsule())
                            .overlay(Capsule().strokeBorder(isTableHost ? PokerColors.gold.opacity(0.55) : Color.clear, lineWidth: 1))
                    }
                    if isPro {
                        Text("PRO")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }
                if let arch = intel?.archetype, !(intel?.statsSuppressed ?? false) {
                    HStack(spacing: 6) {
                        Button {
                            activeStatInfo = StatInfoRequest(key: "archetype", currentValue: arch.label, handsDealt: intel?.handsDealt)
                        } label: {
                            HStack(spacing: 3) {
                                Text(arch.label)
                                    .font(.system(size: 11, weight: .heavy))
                                Image(systemName: "info.circle")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(archColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(archColor.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            activeStatInfo = StatInfoRequest(
                                key: "sample_confidence",
                                currentValue: intel?.handsDealt.map { "\($0.formatted()) hands" },
                                handsDealt: intel?.handsDealt
                            )
                        } label: {
                            HStack(spacing: 3) {
                                Text("\(intel?.handsDealt ?? 0) hands • \(statsConfidenceLabel(intel?.sampleConfidence))")
                                    .font(.system(size: 10.5))
                                Image(systemName: "info.circle")
                                    .font(.system(size: 9.5))
                            }
                            .foregroundStyle(statsConfidenceColor(intel?.sampleConfidence))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer()
        }
        .padding(12)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    private var variantFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(variantOptions, id: \.id) { opt in
                    let active = selectedVariant == opt.id
                    Button {
                        selectedVariant = opt.id
                    } label: {
                        Text(opt.label)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(active ? PokerColors.onGold : PokerColors.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(active ? PokerColors.gold : PokerColors.deepBg, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var suppressedCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.slash.fill")
                .foregroundStyle(PokerColors.textMuted)
            Text("Opponent stats HUD is disabled for this table or club. Your private color tag and notes are still saved below.")
                .font(.system(size: 12))
                .foregroundStyle(PokerColors.textMuted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var colorTagSelectorRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                ForEach(StatsColorTag.allCases) { tag in
                    let locked = tag.isProOnly && !isPro
                    let selected = selectedColorTag == tag
                    Button {
                        if locked {
                            showPaywall = true
                        } else {
                            selectedColorTag = tag
                            Task { await saveNote(colorOnly: true) }
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(tag == .none ? PokerColors.surfaceElevated : Color(hex: tag.hexColor))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().strokeBorder(selected ? Color.white : Color.white.opacity(0.2), lineWidth: selected ? 2.5 : 1)
                                )
                            if locked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.white)
                            } else if tag == .none {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(PokerColors.textMuted)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(tag.label)\(locked ? " (Pro)" : "")")
                }
                Spacer()
                if selectedTab != .note {
                    if let noteStatus {
                        Text(noteStatus)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.signalGood)
                    } else if let noteError {
                        Text(noteError)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.errorTint)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var privateNoteTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatsProSectionHeader(title: "Private Note (only visible to you)", icon: "note.text")
            if isPro {
                TextField("Add a private scouting note (only you can see this)", text: $noteTextDraft, axis: .vertical)
                    .lineLimit(3...5)
                    .font(.system(size: 13))
                    .foregroundStyle(PokerColors.textPrimary)
                    .padding(10)
                    .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
                    .onChange(of: noteTextDraft) { _, next in
                        if next.count > 280 {
                            noteTextDraft = String(next.prefix(280))
                        }
                    }
                HStack {
                    if let noteStatus {
                        Text(noteStatus)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(PokerColors.signalGood)
                    } else if let noteError {
                        Text(noteError)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(PokerColors.errorTint)
                    }
                    Spacer()
                    Text("\(noteTextDraft.count)/280")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(noteTextDraft.count >= 260 ? PokerColors.signalFair : PokerColors.textMuted)
                    Button {
                        Task { await saveNote(colorOnly: false) }
                    } label: {
                        Text(savingNote ? "Saving…" : "Save Note")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(PokerColors.gold, in: Capsule())
                    }
                    .disabled(savingNote)
                }
            } else {
                Button {
                    showPaywall = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(PokerColors.gold)
                        Text("Unlock Yellow/Purple tags & private notes with Pro")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(PokerColors.gold)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11))
                            .foregroundStyle(PokerColors.gold)
                    }
                    .padding(10)
                    .background(PokerColors.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Color(hex: 0x0A1813), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }

    @ViewBuilder
    private var proLockedTeaserCard: some View {
        StatsLockedTeaserCard(
            title: "Unlock H2H, Tendencies & Sizing",
            icon: "sparkles",
            description: "See Head-to-Head results, Historical Tendencies, 3-Bet/C-Bet splits, Bet Sizing, Position splits, and revealed Showdowns.",
            ctaLabel: "Upgrade to Table Intel Pro",
            onInfoTap: { activeStatInfo = StatInfoRequest(key: "preflop_frequencies") },
            onUpgrade: { showPaywall = true }
        )
    }

    @ViewBuilder
    private var hostManageSeatCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showHostControls.toggle()
                }
            } label: {
                HStack {
                    Label("Manage Seat \(seat.seat + 1)", systemImage: "shield.lefthalf.filled")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                    Spacer()
                    Image(systemName: showHostControls ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
            .buttonStyle(.plain)

            if showHostControls {
                if canManageCoHosts {
                    Button(action: onToggleCoHost) {
                        Label(
                            isCoHost ? "Remove Co-Host" : "Make Co-Host",
                            systemImage: "person.badge.shield.checkmark"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(11)
                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(coHostBusy)
                }
                Button(action: onKick) {
                    Label("Kick from Seat (Allow Rejoin)", systemImage: "person.fill.xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(11)
                        .background(PokerColors.crimsonFold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Button(action: onForceSitOut) {
                    Label("Force Sit Out", systemImage: "pause.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PokerColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(11)
                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(12)
        .background(Color(hex: 0x0A1813), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
    }

    private func loadIntel() async {
        guard seat.userId > 0 else { return }
        loading = true
        defer { loading = false }
        errorMessage = nil
        async let intelTask = viewModel.fetchPlayerIntel(targetUserId: seat.userId, variant: selectedVariant)
        async let entTask = viewModel.getStatsEntitlement()
        let (intelRes, entRes) = await (intelTask, entTask)
        switch intelRes {
        case let .success(loaded):
            intel = loaded
            if let note = loaded.note {
                selectedColorTag = StatsColorTag.fromWire(note.colorTag)
                if let text = note.noteText {
                    noteTextDraft = String(text.prefix(280))
                }
            }
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Could not load opponent stats.")
        }
        if case let .success(ent) = entRes {
            entitlement = ent
        }
    }

    private func saveNote(colorOnly: Bool) async {
        savingNote = true
        noteStatus = nil
        noteError = nil
        defer { savingNote = false }
        let clampedDraft = String(noteTextDraft.prefix(280))
        let payloadNote: String? = colorOnly ? (isPro ? clampedDraft : nil) : clampedDraft
        let res = await viewModel.savePlayerNote(
            targetUserId: seat.userId,
            colorTag: selectedColorTag.rawValue,
            noteText: payloadNote
        )
        switch res {
        case let .success(saved):
            selectedColorTag = StatsColorTag.fromWire(saved.colorTag)
            if let text = saved.noteText {
                noteTextDraft = text
            }
            noteStatus = "Saved"
        case let .failure(err):
            let msg = err.userFriendlyMessage(fallback: "Could not save note.")
            noteError = msg
            if err.localizedDescription.localizedCaseInsensitiveContains("pro_required") {
                showPaywall = true
            }
        }
    }
}

private struct OpponentCoreStatsCardView: View {
    let intel: OpponentIntelResponse
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let b = intel.basics ?? PlayerBasicStats()
        let hands = intel.handsDealt
        let items: [StatsKpiGridItem] = [
            StatsKpiGridItem(key: "vpip", label: "VPIP", value: statsPctText(b.vpip), numericValue: b.vpip),
            StatsKpiGridItem(key: "pfr", label: "PFR", value: statsPctText(b.pfr), numericValue: b.pfr),
            StatsKpiGridItem(
                key: "bb_per_100",
                label: "BB/100",
                value: statsBb100Text(b.bbPer100),
                subtitle: "Play Chips",
                accent: b.bbPer100 >= 0 ? PokerColors.signalGood : PokerColors.signalPoor,
                numericValue: b.bbPer100,
                infoValue: "\(statsBb100Text(b.bbPer100)) BB/100"
            ),
            StatsKpiGridItem(key: "af", label: "Aggression (AF)", value: statsRatioText(b.af), accent: PokerColors.gold, numericValue: b.af),
            StatsKpiGridItem(key: "wtsd", label: "WTSD", value: statsPctText(b.wtsd), numericValue: b.wtsd),
            StatsKpiGridItem(key: "wsd", label: "W$SD", value: statsPctText(b.wsd), numericValue: b.wsd), // compliance-allow: standard poker stat acronym W$SD (Won at Showdown)
            StatsKpiGridItem(key: "wwsf", label: "WWSF", value: statsPctText(b.wwsf), numericValue: b.wwsf),
            StatsKpiGridItem(key: "afq", label: "AFq", value: statsPctText(b.afq), numericValue: b.afq),
        ]
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Core Stats",
                icon: "chart.bar.xaxis",
                onInfoTap: { onInfoTap(StatInfoRequest(key: "vpip", currentValue: statsPctText(b.vpip), numericValue: b.vpip, handsDealt: hands)) }
            )
            if let summary = intel.archetype?.summary, !summary.isEmpty {
                Text(summary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PokerColors.textMuted)
            }
            StatGuideHintRow(text: "Tap any stat for a plain-English guide")
            StatsHandsSummaryTile(handsDealt: hands, confidence: intel.sampleConfidence) {
                onInfoTap(StatInfoRequest(key: "hands", currentValue: hands.map { "\($0.formatted()) hands" }, handsDealt: hands))
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(items) { item in
                    StatsMiniKpiTile(label: item.label, value: item.value, subtitle: item.subtitle, accent: item.accent) {
                        onInfoTap(StatInfoRequest(
                            key: item.key,
                            currentValue: item.infoValue ?? item.value,
                            numericValue: item.numericValue,
                            handsDealt: hands
                        ))
                    }
                }
            }
            if let hands, let hint = StatGlossary.smallSampleHint(handsDealt: hands, bbPer100: b.bbPer100) {
                EarlySampleExplainerBanner(hint: hint) {
                    onInfoTap(StatInfoRequest(
                        key: "bb_per_100",
                        currentValue: "\(statsBb100Text(b.bbPer100)) BB/100",
                        numericValue: b.bbPer100,
                        handsDealt: hands
                    ))
                }
            }
        }
        .padding(12)
        .background(Color(hex: 0x0A1813), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

private struct OpponentExploitTipsCardView: View {
    let tips: [StatsExploitTip]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(title: "Historical Tendencies", icon: "lightbulb.fill", isProBadge: true)
            ForEach(tips) { tip in
                let tint: Color = tip.tone == "exploit" ? PokerColors.signalGood : (tip.tone == "caution" ? PokerColors.signalFair : Color(hex: 0x60A5FA))
                VStack(alignment: .leading, spacing: 3) {
                    Text(tip.title)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(tint)
                    Text(tip.body)
                        .font(.system(size: 11.5))
                        .foregroundStyle(PokerColors.textPrimary.opacity(0.9))
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 1))
            }
        }
        .padding(12)
        .background(Color(hex: 0x0A1813), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

private struct OpponentH2hCardView: View {
    let h2h: PlayerH2hStats
    let onInfoTap: (StatInfoRequest) -> Void

    var body: some View {
        let netChipsStr = h2h.heroNetChips >= 0 ? "+\(h2h.heroNetChips.formatted())" : h2h.heroNetChips.formatted()
        VStack(alignment: .leading, spacing: 8) {
            StatsProSectionHeader(
                title: "Head-to-Head vs You",
                icon: "arrow.left.arrow.right",
                subtitle: "\(h2h.handsTogether)h",
                isProBadge: true,
                onInfoTap: { onInfoTap(StatInfoRequest(key: "h2h", currentValue: "\(h2h.handsTogether) hands", handsDealt: h2h.handsTogether)) }
            )
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                StatsMiniKpiTile(
                    label: "Net Chips",
                    value: netChipsStr,
                    accent: h2h.heroNetChips >= 0 ? PokerColors.signalGood : PokerColors.signalPoor
                ) {
                    onInfoTap(StatInfoRequest(key: "h2h_net_chips", currentValue: netChipsStr, handsDealt: h2h.handsTogether))
                }
                StatsMiniKpiTile(
                    label: "Net BB/100",
                    value: statsBb100Text(h2h.heroNetBbPer100),
                    accent: h2h.heroNetBbPer100 >= 0 ? PokerColors.signalGood : PokerColors.signalPoor
                ) {
                    onInfoTap(StatInfoRequest(key: "bb_per_100", currentValue: "\(statsBb100Text(h2h.heroNetBbPer100)) BB/100", numericValue: h2h.heroNetBbPer100, handsDealt: h2h.handsTogether))
                }
                StatsMiniKpiTile(label: "Best Won", value: "+\(h2h.biggestPotWon.formatted())")
                StatsMiniKpiTile(label: "Worst Lost", value: "-\(abs(h2h.biggestPotLost).formatted())")
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                StatsMiniKpiTile(label: "3-Bet vs", value: statsPctText(h2h.hero3betVsPct)) {
                    onInfoTap(StatInfoRequest(key: "h2h_3bet", currentValue: statsPctText(h2h.hero3betVsPct), numericValue: h2h.hero3betVsPct, handsDealt: h2h.handsTogether))
                }
                StatsMiniKpiTile(label: "C-Bet Win", value: statsPctText(h2h.heroCbetWinPct)) {
                    onInfoTap(StatInfoRequest(key: "h2h_cbet_win", currentValue: statsPctText(h2h.heroCbetWinPct), numericValue: h2h.heroCbetWinPct, handsDealt: h2h.handsTogether))
                }
                StatsMiniKpiTile(label: "V Bluff", value: statsPctText(h2h.villainRiverBluffPct)) {
                    onInfoTap(StatInfoRequest(key: "river_bluff", currentValue: statsPctText(h2h.villainRiverBluffPct), numericValue: h2h.villainRiverBluffPct, handsDealt: h2h.handsTogether))
                }
            }
        }
        .padding(12)
        .background(Color(hex: 0x0A1813), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
    }
}

private struct HeroSeatActionSheet: View {
    let seat: SeatView
    let displayName: String
    let avatarId: String?
    var statsEnabled: Bool = false
    var heroHudPlayer: TableHudPlayer? = nil
    var isProHud: Bool = false
    var onOpenStats: (() -> Void)? = nil
    var straddleEnabled: Bool = false
    var straddleSubtitle: String = "Auto-post 2×BB when eligible"
    var heroStraddleOptIn: Bool = false
    var isTournamentMode: Bool = false
    var tournamentActionLabel: String? = nil
    var onTournamentAction: (() -> Void)? = nil
    var onToggleStraddle: (Bool) -> Void = { _ in }
    let onTopUp: () -> Void
    let onToggleSitOut: () -> Void
    let onStandUp: () -> Void
    let onDismiss: () -> Void

    @ViewBuilder
    private var heroTableStatsCard: some View {
        let cardContent = PokerSurfaceCard(accentBorder: false, cornerRadius: 12, padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("YOUR TABLE STATS")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(PokerColors.gold)
                    if let arch = heroHudPlayer?.archetype,
                       arch.key != "unknown",
                       !arch.label.isEmpty {
                        PokerStatusPill(text: arch.label, tone: .gold)
                    }
                    Spacer()
                    if onOpenStats != nil {
                        Text("Full Stats ›")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PokerColors.goldBright)
                    }
                }

                if let hp = heroHudPlayer, let hands = hp.handsDealt, hands > 0 {
                    let vpipText = hp.vpip.map { "\(Int($0))%" } ?? "—"
                    let pfrText = hp.pfr.map { "\(Int($0))%" } ?? "—"
                    let afText = hp.af.map { String(format: "%.1f", $0) } ?? "—"
                    HStack(spacing: 8) {
                        heroStatCell(label: "Hands", value: "\(hands)")
                        heroStatCell(label: "VPIP", value: vpipText)
                        heroStatCell(label: "PFR", value: pfrText)
                        heroStatCell(label: "AF", value: afText)
                    }
                    if isProHud && (hp.threebetPct != nil || hp.cbetFlopPct != nil || hp.wtsd != nil || hp.wsd != nil) {
                        HStack(spacing: 8) {
                            heroStatCell(label: "3-Bet", value: hp.threebetPct.map { "\(Int($0))%" } ?? "—")
                            heroStatCell(label: "C-Bet", value: hp.cbetFlopPct.map { "\(Int($0))%" } ?? "—")
                            heroStatCell(label: "WTSD", value: hp.wtsd.map { "\(Int($0))%" } ?? "—")
                            heroStatCell(label: "W$SD", value: hp.wsd.map { "\(Int($0))%" } ?? "—")
                        }
                    }
                    if hands < 5 {
                        Text("Building sample (< 5 hands)")
                            .font(.system(size: 11))
                            .foregroundStyle(PokerColors.textMuted)
                    }
                } else {
                    Text("Play hands to see your table VPIP, PFR & AF — tap for full career stats")
                        .font(.system(size: 12))
                        .foregroundStyle(PokerColors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if let onOpenStats {
            Button(action: onOpenStats) {
                cardContent
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hero_seat_stats_card")
        } else {
            cardContent
                .accessibilityIdentifier("hero_seat_stats_card")
        }
    }

    private func heroStatCell(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(PokerColors.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 14, weight: .bold).monospacedDigit())
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        let isSittingOut = seat.status == .sittingOut
        VStack(alignment: .leading, spacing: 0) {
            SheetHeaderBar(title: "Seat Actions", onDismiss: onDismiss)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    PokerSurfaceCard(accentBorder: true, cornerRadius: 14, padding: 12) {
                HStack(spacing: 12) {
                    PokerAvatarBadge(
                        avatarId: avatarId ?? seat.avatarId,
                        displayName: displayName.isEmpty ? "P" : displayName,
                        size: 42,
                        borderColor: PokerColors.gold
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(displayName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(PokerColors.textPrimary)
                            if isSittingOut {
                                PokerStatusPill(text: "SITTING OUT", tone: .gold)
                            }
                        }
                        Text("Seat \(seat.seat + 1) • Stack \(seat.stack) chips")
                            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(PokerColors.gold)
                    }
                    Spacer()
                }
            }

            if statsEnabled {
                heroTableStatsCard
            }

                if isTournamentMode {
                    if let tLabel = tournamentActionLabel, let onTournamentAction {
                        Button(action: onTournamentAction) {
                            HStack {
                                Label(tLabel, systemImage: "plus.circle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(PokerColors.gold)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(PokerColors.textMuted)
                            }
                            .padding(14)
                            .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                } else {
                    Button(action: onTopUp) {
                        HStack {
                            Label(seat.stack == 0 ? "Rebuy Chips" : "Add Chips / Top Up", systemImage: "plus.circle.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PokerColors.textMuted)
                        }
                        .padding(14)
                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                Button(action: onToggleSitOut) {
                    HStack {
                        Label(
                            isSittingOut ? "I'm Back" : "Sit Out Next Hand",
                            systemImage: isSittingOut ? "play.circle.fill" : "pause.circle.fill"
                        )
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(isSittingOut ? PokerColors.gold : PokerColors.textPrimary)
                        Spacer()
                    }
                    .padding(14)
                    .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if straddleEnabled {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto-Straddle (2×BB)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(PokerColors.textPrimary)
                            Text(straddleSubtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(PokerColors.textMuted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 8)
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { heroStraddleOptIn },
                                set: { onToggleStraddle($0) }
                            )
                        )
                        .labelsHidden()
                        .tint(Color(hex: 0x7C3AED))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if !isTournamentMode {
                    Button(action: onStandUp) {
                        HStack {
                            Label("Stand Up", systemImage: "figure.walk")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(PokerColors.textPrimary)
                            Spacer()
                        }
                        .padding(14)
                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .dismissKeyboardOnTap()
        .background(PokerColors.sheetBg.ignoresSafeArea())
        .keyboardDoneToolbar()
    }
}

private struct TournamentEndShareItem: Identifiable {
    let id = UUID()
    let text: String
}

private struct TournamentEndSheetView: View {
    let state: TableUiState
    let heroUserId: Int64
    let onReenter: () -> Void
    var onJoinClub: () -> Void = {}
    let onSpectate: () -> Void
    let onOpenLobby: () -> Void

    @State private var shareItem: TournamentEndShareItem? = nil

    private var shareText: String {
        if let res = state.tournamentResults {
            return formatTournamentResultsShareText(
                res,
                includeClubPool: state.tournamentLobby?.isDirector == true,
                shareUrl: state.tournamentLobby?.inviteUrl
            )
        } else if let fin = state.tournamentFinished {
            let bountySuffix = fin.winnerBountiesWonChips > 0
                ? " + \(fin.winnerBountiesWonChips.formatted()) bounty chips"
                : ""
            let link = state.tournamentLobby?.inviteUrl ?? "https://acekicker.app"
            return "🏆 \(state.tournamentName ?? "Tournament") — Champion: \(fin.winnerDisplayName) (+\(fin.winnerPayoutChips.formatted()) play chips\(bountySuffix))\nPlay on Ace Kicker: \(link)\nVirtual Play Chips • No Cash Value"
        } else if let elim = state.tournamentElimination {
            let rankLabel = elim.finishRank.map { formatOrdinalRank($0) } ?? "Finished"
            let link = state.tournamentLobby?.inviteUrl ?? "https://acekicker.app"
            return "♠️ \(state.tournamentName ?? "Tournament") — Finished \(rankLabel)\nPlay on Ace Kicker: \(link)\nVirtual Play Chips • No Cash Value"
        }
        return "🏆 \(state.tournamentName ?? "Club Tournament") — Shared from Ace Kicker"
    }

    var body: some View {
        let finished = state.tournamentFinished
        let elim = state.tournamentElimination
        let isWinner = finished?.winnerUserId == heroUserId
        let heroRank = elim?.finishRank ?? state.tournamentLobby?.myEntry?.finishRank ?? (isWinner ? 1 : nil)
        let prize = isWinner ? (finished?.winnerPayoutChips ?? 0) : (state.tournamentLobby?.myEntry?.payoutChips ?? 0)
        let bounties = isWinner ? (finished?.winnerBountiesWonChips ?? 0) : (state.tournamentLobby?.myEntry?.bountiesWonChips ?? 0)

        VStack(spacing: 16) {
            SheetHeaderBar(
                title: finished != nil ? (isWinner ? "Champion!" : "Tournament Complete") : "Eliminated",
                doneTitle: "Spectate",
                onDismiss: onSpectate
            )

            VStack(spacing: 10) {
                Image(systemName: isWinner ? "trophy.fill" : (finished != nil ? "rosette" : "flag.checkered"))
                    .font(.system(size: 42))
                    .foregroundStyle(isWinner ? PokerColors.gold : PokerColors.textMuted)

                Text(state.tournamentName ?? "Club Tournament")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .multilineTextAlignment(.center)

                if let fin = finished {
                    Text(isWinner ? "You won the tournament!" : "Winner: \(fin.winnerDisplayName)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                }

                if let rank = heroRank {
                    Text("Finished \(formatOrdinalRank(rank))")
                        .font(.system(size: 24, weight: .black, design: .monospaced))
                        .foregroundStyle(rank <= 3 ? PokerColors.gold : PokerColors.textPrimary)
                }

                HStack(spacing: 16) {
                    if prize > 0 {
                        VStack(spacing: 2) {
                            Text("Chip Prize")
                                .font(.system(size: 11))
                                .foregroundStyle(PokerColors.textMuted)
                            Text("+\(prize.formatted())")
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .foregroundStyle(PokerColors.signalGood)
                        }
                    }
                    if bounties > 0 {
                        VStack(spacing: 2) {
                            Text("Bounties Won")
                                .font(.system(size: 11))
                                .foregroundStyle(PokerColors.textMuted)
                            Text("+\(bounties.formatted())")
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .foregroundStyle(PokerColors.signalFair)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(Color(hex: 0x0E1B16), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))

            VStack(spacing: 10) {
                if state.tournamentLobby?.clubMembershipStatus == "none" {
                    let hostName = state.tournamentLobby?.clubName ?? "Host Club"
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Play Again with \(hostName)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                            Text("Join for future club tournament alerts")
                                .font(.system(size: 10.5))
                                .foregroundStyle(PokerColors.textMuted)
                        }
                        Spacer()
                        Button(action: onJoinClub) {
                            Text(state.tournamentLobby?.clubAutoApprove == true ? "Join" : "Request")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PokerColors.onGold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(PokerColors.gold, in: Capsule())
                        }
                    }
                    .padding(12)
                    .background(Color(hex: 0x132C24), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                }

                if finished == nil && state.canTournamentReenter {
                    Button(action: onReenter) {
                        Text(state.tournamentActionBusy ? "Re-entering…" : "Re-enter Tournament")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(state.tournamentActionBusy)
                }

                HStack(spacing: 10) {
                    Button(action: onOpenLobby) {
                        Label("Results & Lobby", systemImage: "list.bullet.rectangle")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                    }
                    Button {
                        shareItem = TournamentEndShareItem(text: shareText)
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PokerColors.sheetBg.ignoresSafeArea())
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(items: [item.text])
        }
    }
}

private struct TableGameSettingsSheet: View {
    let onSave: (
        _ variant: String,
        _ smallBlind: Int64,
        _ bigBlind: Int64,
        _ ante: Int64,
        _ minBuyin: Int64,
        _ maxBuyin: Int64,
        _ allowUtgStraddle: Bool,
        _ allowMississippiStraddle: Bool,
        _ requireBuyinApproval: Bool
    ) async -> Result<String, Error>
    let onDismiss: () -> Void

    @State private var variant: String
    @State private var smallBlindText: String
    @State private var bigBlindText: String
    @State private var anteText: String
    @State private var minBuyinText: String
    @State private var maxBuyinText: String
    @State private var allowUtgStraddle: Bool
    @State private var allowMississippiStraddle: Bool
    @State private var requireBuyinApproval: Bool
    @State private var saving = false
    @State private var errorMessage: String? = nil
    @State private var statusMessage: String? = nil

    init(
        initialVariant: String,
        initialSmallBlind: Int64,
        initialBigBlind: Int64,
        initialAnte: Int64,
        initialMinBuyin: Int64,
        initialMaxBuyin: Int64,
        initialAllowUtgStraddle: Bool,
        initialAllowMississippiStraddle: Bool,
        initialRequireBuyinApproval: Bool,
        onSave: @escaping (
            _ variant: String,
            _ smallBlind: Int64,
            _ bigBlind: Int64,
            _ ante: Int64,
            _ minBuyin: Int64,
            _ maxBuyin: Int64,
            _ allowUtgStraddle: Bool,
            _ allowMississippiStraddle: Bool,
            _ requireBuyinApproval: Bool
        ) async -> Result<String, Error>,
        onDismiss: @escaping () -> Void
    ) {
        self.onSave = onSave
        self.onDismiss = onDismiss
        _variant = State(initialValue: initialVariant)
        _smallBlindText = State(initialValue: String(max(1, initialSmallBlind)))
        _bigBlindText = State(initialValue: String(max(2, initialBigBlind)))
        _anteText = State(initialValue: String(max(0, initialAnte)))
        _minBuyinText = State(initialValue: String(max(1, initialMinBuyin)))
        _maxBuyinText = State(initialValue: String(max(1, initialMaxBuyin)))
        _allowUtgStraddle = State(initialValue: initialAllowUtgStraddle)
        _allowMississippiStraddle = State(initialValue: initialAllowMississippiStraddle)
        _requireBuyinApproval = State(initialValue: initialRequireBuyinApproval)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Game Variant") {
                    Picker("Variant", selection: $variant) {
                        Text("NLH").tag("nlh")
                        Text("PLO4").tag("plo4")
                        Text("PLO5").tag("plo5")
                        Text("ROE").tag("roe")
                    }
                    .pickerStyle(.segmented)
                }

                Section("Blinds & Buy-In") {
                    HStack {
                        Text("Small Blind")
                        Spacer()
                        TextField("SB", text: $smallBlindText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("Big Blind")
                        Spacer()
                        TextField("BB", text: $bigBlindText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("Ante")
                        Spacer()
                        TextField("0", text: $anteText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("Min Buy-In")
                        Spacer()
                        TextField("Min", text: $minBuyinText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("Max Buy-In")
                        Spacer()
                        TextField("Max", text: $maxBuyinText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                }

                Section("Table Rules") {
                    Toggle("UTG Straddle", isOn: $allowUtgStraddle)
                        .tint(PokerColors.gold)
                    Toggle("Mississippi Straddle", isOn: $allowMississippiStraddle)
                        .tint(PokerColors.gold)
                    Toggle("Require Buy-In Approval", isOn: $requireBuyinApproval)
                        .tint(PokerColors.gold)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(PokerColors.errorTint)
                    }
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(PokerColors.signalGood)
                    }
                }

                Section {
                    Text("Changes apply immediately between hands, or on the next hand if a hand is currently in progress.")
                        .font(.caption)
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .keyboardDoneToolbar()
            .background(PokerColors.sheetBg.ignoresSafeArea())
            .navigationTitle("Game Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                        .foregroundStyle(PokerColors.textMuted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving..." : "Save") {
                        Task { await saveRules() }
                    }
                    .disabled(saving)
                    .foregroundStyle(PokerColors.gold)
                    .fontWeight(.bold)
                }
            }
        }
    }

    private func saveRules() async {
        guard let sb = Int64(smallBlindText.trimmingCharacters(in: .whitespaces)), sb > 0,
              let bb = Int64(bigBlindText.trimmingCharacters(in: .whitespaces)), bb >= sb,
              let ante = Int64(anteText.trimmingCharacters(in: .whitespaces)), ante >= 0,
              let minB = Int64(minBuyinText.trimmingCharacters(in: .whitespaces)), minB > 0,
              let maxB = Int64(maxBuyinText.trimmingCharacters(in: .whitespaces)), maxB >= minB else {
            errorMessage = "Please enter valid blinds and buy-in limits."
            return
        }
        saving = true
        errorMessage = nil
        statusMessage = nil
        let res = await onSave(
            variant,
            sb,
            bb,
            ante,
            minB,
            maxB,
            allowUtgStraddle,
            allowMississippiStraddle,
            requireBuyinApproval
        )
        saving = false
        switch res {
        case let .success(msg):
            statusMessage = msg
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                onDismiss()
            }
        case let .failure(err):
            errorMessage = err.userFriendlyMessage(fallback: "Failed to save settings")
        }
    }
}

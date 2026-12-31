import ClubPokerCore
import SwiftUI

struct BottomControlsHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

private struct Tier1MatHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Real-World Split Table Layout (Felt Mat + Gold Rail + Radial Wheel)

struct RealWorldSplitTableLayout<TableContent: View>: View {
    let state: TableUiState
    let displayPrefs: GameplayDisplayPrefs
    let feedback: PokerFeedbackEngine
    let onAction: (ActionKind, Int64) -> Void
    let onActivateTimebank: () -> Void
    let onSitBackIn: () -> Void
    let onOpenGuide: () -> Void
    let onRit: (Bool) -> Void
    let onShowCards: (ShowMask, Int) -> Void
    let onRabbitHunt: () -> Void
    var onOpenTopUp: () -> Void
    var rebuyCtaLabel: String = "Rebuy Chips"
    let onSaveWheelPosition: (Float, Float) -> Void
    var onSetPreAction: (PreActionKind, Int64) -> Void = { _, _ in }
    var onHeroFoldKinematics: (FoldGestureKinematics) -> Void = { _ in }
    var onHeroChipActionKinematics: (ChipGestureKinematics) -> Void = { _ in }
    var onHeroChipTrain: ([BetLaunchChipItem]) -> Void = { _ in }
    var maskHoleCardsForScreenCapture: Bool = false
    @ViewBuilder let tableContent: () -> TableContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var raiseMode: Bool = false
    @State private var sliderValue: Double = 0
    @State private var matCheckRipple: CGFloat = 0
    @State private var matTapPoint: CGPoint = .zero
    @State private var lastDoubleTapCheckMs: Int64 = 0
    @State private var wheelDragX: CGFloat = 0
    @State private var wheelDragY: CGFloat = 0
    @State private var wheelTossRot: Double = 0
    @State private var wheelTossScale: CGFloat = 1
    @State private var wheelTossAlpha: Double = 1
    @State private var wheelDragBanner: String? = nil
    @State private var wheelOverTable: Bool = false
    @State private var tier1Height: CGFloat = 0
    @State private var cardPeekProgress: CGFloat = 0
    @State private var cardFoldDragging: Bool = false
    @State private var selectedShowMask: Int = 0
    @State private var showOverbetBank: Bool = false
    @State private var selectedWedgeIndex: Int? = nil
    @State private var isScrubbingArc: Bool = false
    @State private var hasActivelySizedBet: Bool = false
    @State private var customKeypadOpen: Bool = false
    @State private var stackRecoilSeq: Int = 0
    @State private var stackGainSeq: Int = 0
    @State private var isHeroStackShuffling: Bool = false
    @State private var externalShuffleHeld: Bool = false
    @State private var lastHeroAwardHandId: UInt64 = .max
    @State private var feltChipLaunches: [HeroFeltChipLaunch] = []
    @State private var nextFeltLaunchId: Int64 = 1
    @State private var lastStackCenter: CGPoint = .zero
    @State private var lastTotalWidth: CGFloat = 0
    @State private var lastDividerY: CGFloat = 0

    var body: some View {
        let hero = state.heroSeat
        let toCall: Int64 = hero.map { max(0, state.currentBet - $0.streetBet) } ?? 0
        let maxStackTotal: Int64 = hero.map { $0.stack + $0.streetBet } ?? 0
        let maxTotal: Int64 = hero.map {
            computeMaxLegalStreetBet(
                variant: state.variant,
                currentBet: state.currentBet,
                playerStreetBet: $0.streetBet,
                heroStack: $0.stack,
                potTotal: state.potTotal
            )
        } ?? 0
        let allowAllIn = maxTotal >= maxStackTotal
        let minRaise = min(maxTotal, max(state.minRaiseTo, state.currentBet + state.bigBlind))
        let canRaise = hero.map { h in
            computeCanRaise(
                maxTotal: maxTotal,
                currentBet: state.currentBet,
                heroSeat: h.seat,
                seats: state.seats
            )
        } ?? false
        let bbStep = max(1, state.bigBlind)
        let enabled = state.pendingActionMsgId == nil
        let clampedSelected = min(maxTotal, max(minRaise, Int64(sliderValue.rounded())))

        let presets: [BetSizingPreset] = canRaise
            ? computeBetSizingPresets(
                street: state.street,
                currentBet: state.currentBet,
                potTotal: state.potTotal,
                bigBlind: state.bigBlind,
                minRaise: minRaise,
                maxTotal: maxTotal,
                allowAllIn: allowAllIn,
                variant: state.variant,
                playerStreetBet: hero?.streetBet ?? 0,
                smallBlind: state.smallBlind,
                customPreflopMultipliers: displayPrefs.customPreflopPresets,
                customPostflopPotPcts: displayPrefs.customPostflopPresets
            )
            : []
        let isPlo4 = state.variant.isOmaha
        let potRaiseAmount = computePotRaiseAmount(
            currentBet: state.currentBet,
            potTotal: state.potTotal,
            playerStreetBet: hero?.streetBet ?? 0,
            bigBlind: bbStep
        )
        let standardWedges = state.isHeroTurn ? buildRadialPresetWedges(toCall: toCall, presets: presets) : []
        let overbetWedges = state.isHeroTurn
            ? buildOverbetPresetWedges(
                minRaise: minRaise,
                maxTotal: maxTotal,
                potRaiseAmount: potRaiseAmount,
                currentBet: state.currentBet,
                bigBlind: bbStep,
                isPlo4: isPlo4,
                smallBlind: state.smallBlind
            )
            : []
        let hasOverbetBank = !overbetWedges.isEmpty
        let wedges = (showOverbetBank && hasOverbetBank) ? overbetWedges : standardWedges
        let arcLandmarks = canRaise
            ? computeArcLandmarks(
                minRaise: minRaise,
                maxTotal: maxTotal,
                potRaiseAmount: potRaiseAmount,
                currentBet: state.currentBet,
                bigBlind: bbStep,
                street: state.street,
                isPlo4: isPlo4,
                smallBlind: state.smallBlind
            )
            : []
        let liveSizingBadge = formatLiveSizingBadge(
            amount: clampedSelected,
            currentBet: state.currentBet,
            potTotal: state.potTotal,
            playerStreetBet: hero?.streetBet ?? 0,
            bigBlind: bbStep,
            street: state.street,
            maxTotal: maxTotal,
            isPlo4: isPlo4,
            maxStackTotal: maxStackTotal
        )
        let preActionActive = state.canShowPreActions && hero != nil && enabled

        let chipSpec = computeTrayChipSpec(
            hero: hero,
            toCall: toCall,
            preActionActive: preActionActive,
            clampedSelected: clampedSelected,
            maxTotal: maxTotal,
            maxStackTotal: maxStackTotal,
            bbStep: bbStep,
            canRaise: canRaise
        )

        let hasHoleCards = hero.map { !$0.holeCards.isEmpty || $0.holeCardCount > 0 } ?? false
        let showRebuyCta = computeShowCashRebuyCta(
            inTournamentMode: state.isTournamentMode,
            isQuickSeat: state.isQuickSeat,
            heroStack: hero?.stack,
            heroStatus: hero?.status,
            isHeroTurn: state.isHeroTurn,
            isPaused: state.isPaused,
            tableTerminated: state.tableTerminated,
            street: state.street,
            heroHasHoleCards: hasHoleCards
        )
        let isRitEligible = hero.map { state.ritEligibleSeats.isEmpty || state.ritEligibleSeats.contains($0.seat) } ?? false
        let heroAlreadyShown = hero.map { state.showdownRevealedSeats.contains($0.seat) } ?? false
        let showMuckPending = computeShowMuckPending(state: state, hero: hero)
        let alreadyShownMask = computeShowMuckRevealedMask(state: state)
        let heroMucked = hero != nil &&
            state.street == .showdown &&
            state.showMuckDecidedHandId == state.handId &&
            state.showMuckChoice == .muck
        let canDoubleTapCheck = hero != nil && (state.isHeroTurn || preActionActive) && toCall == 0 && enabled
        let hasPrompt = (state.ritOffered && isRitEligible) || state.rabbitHuntAvailable || showMuckPending
        let showSittingOutCta = hero?.status == .sittingOut && !showRebuyCta && !state.isHeroTurn
        let showTimerBar = state.isHeroTurn && state.turnRemainingMs > 0
        let hasQueuedPreAction = preActionActive && state.viewerPreAction != .none
        let hasTier1 = showTimerBar || showSittingOutCta || hasQueuedPreAction || hasPrompt

        attachStateSyncModifiers(
            to: GeometryReader { proxy in
            let totalWidth = proxy.size.width
            let totalHeight = proxy.size.height
            let tableFraction: CGFloat = totalWidth > totalHeight ? 0.62 : 0.55
            let rawMatHeight = max(168, totalHeight - totalHeight * tableFraction - 2.5)
            let matHeight = min(300, min(rawMatHeight, max(150, totalHeight * 0.48)))
            let tableHeight = max(0, totalHeight - matHeight - 2.5)
            let dividerY = tableHeight
            let tier3Height: CGFloat = 24
            let minTier1H = computeMinTier1HeightDp(
                showSittingOutCta: showSittingOutCta,
                showMuckPending: showMuckPending,
                showRitPrompt: state.ritOffered && isRitEligible,
                showRabbitHunt: state.rabbitHuntAvailable,
                hasTier1: hasTier1
            )
            let effectiveTier1H: CGFloat = hasTier1 ? max(minTier1H, tier1Height) : 0
            let tier2TopY = dividerY + 2.5 + effectiveTier1H
            let tier2BottomY = totalHeight - tier3Height
            let rawTier2Height = max(72, tier2BottomY - tier2TopY)
            let cardCount = hero?.holeCards.count ?? 2
            let targetCardSize = computeFeltMatCardSize(
                matWidthDp: Float(totalWidth),
                matHeightDp: Float(rawTier2Height),
                cardCount: cardCount,
                hasContextualPrompt: hasPrompt || hasQueuedPreAction
            )
            let wheelActive = chipSpec != nil
            let avoidWheelOverlap = !displayPrefs.hideHoleCardsByDefault
            let hasHeroStack = (hero?.stack ?? 0) > 0 && !showRebuyCta
            let tier2Geo = computeRealWorldTier2Geometry(
                totalWidth: totalWidth,
                tier2Height: rawTier2Height,
                tier2TopY: tier2TopY,
                tier2BottomY: tier2BottomY,
                normX: displayPrefs.radialWheelPosX,
                normY: displayPrefs.radialWheelPosY,
                cardCount: cardCount,
                wheelActive: wheelActive,
                avoidWheelOverlap: avoidWheelOverlap,
                reserveChipStackSpace: hasHeroStack,
                targetCardSize: targetCardSize
            )
            let wheelSize = tier2Geo.wheelSize
            let minWheelX = tier2Geo.minWheelX
            let maxWheelX = tier2Geo.maxWheelX
            let minWheelY = tier2Geo.minWheelY
            let maxWheelY = tier2Geo.maxWheelY
            let restingWheelX = tier2Geo.restingWheelX
            let restingWheelY = tier2Geo.restingWheelY
            let stackPlacement = computeCurrentStackPlacement(
                totalWidth: totalWidth,
                tier2TopY: tier2TopY + (showSittingOutCta ? 14 : (showMuckPending ? 8 : 0)),
                tier2BottomY: tier2BottomY,
                tier2Geo: tier2Geo,
                wheelVisible: chipSpec != nil
            )
            let isTourneyChips = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
            let chipMinBuyin: Int64 = isTourneyChips ? 0 : state.minBuyin
            let chipMaxBuyin: Int64 = isTourneyChips ? 0 : state.maxBuyin
            let isSizingOrDragging = hasActivelySizedBet || isScrubbingArc || wheelOverTable || wheelDragY < -12
            let heroStackAmount: Int64 = hero?.stack ?? 0
            let baseStackColumns = computeHeroChipStackColumns(
                stack: heroStackAmount,
                bigBlind: bbStep,
                minBuyin: chipMinBuyin,
                maxBuyin: chipMaxBuyin,
                smallBlind: state.smallBlind
            )
            let stackSplit = computeHeroStackSplitForBet(
                baseColumns: baseStackColumns,
                heroStack: heroStackAmount,
                isHeroTurn: state.isHeroTurn,
                isSizingOrDragging: isSizingOrDragging,
                previewCommitAmount: chipSpec?.chipsFromStack ?? 0,
                smallBlind: state.smallBlind,
                bigBlind: bbStep,
                maxBuyin: chipMaxBuyin
            )
            let canShuffleHeroStack = hasHeroStack && !stackSplit.remainingColumns.isEmpty

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    // 1. Top Poker Table Arena (~55%)
                    tableContent()
                        .frame(width: totalWidth, height: tableHeight)
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            TapGesture(count: 2).onEnded {
                                triggerDoubleTapCheck(at: nil, canDoubleTapCheck: canDoubleTapCheck)
                            }
                        )

                    // 2. Crisp Metallic Gold Rail Divider + 3. Bottom Personal Felt Mat
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(hex: 0x5D4422),
                                        Color(hex: 0xE0BC72),
                                        Color(hex: 0xF6DCA0),
                                        Color(hex: 0xE0BC72),
                                        Color(hex: 0x5D4422),
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: totalWidth, height: 2.5)

                        ZStack {
                            LinearGradient(
                                colors: [
                                    Color(hex: 0x1F5A42),
                                    Color(hex: 0x164330),
                                    Color(hex: 0x0E2E20),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )

                            // First-person casino felt backdrop: warm overhead lamp pool, curved betting line, mahogany leather chair bolster & check ripple
                            PersonalFeltMatBackdropView(
                                matCheckRipple: matCheckRipple,
                                matTapPoint: matTapPoint
                            )
                            .allowsHitTesting(false)

                            // Disciplined 3-Tier Personal Felt Layout
                            VStack(spacing: 0) {
                                // Tier 1 (Top Strip): Reserved space; actual view is lifted above hero chip stack in outer ZStack
                                if hasTier1 {
                                    Color.clear
                                        .frame(height: effectiveTier1H)
                                }

                                // Tier 2 (Middle Play Zone): Cards dynamically placed & sized outside resting wheel bounds
                                tier2CardZone(
                                    hero: hero,
                                    tier2TopY: tier2TopY,
                                    tier2BottomY: tier2BottomY,
                                    cardCount: cardCount,
                                    wheelActive: wheelActive,
                                    avoidWheelOverlap: avoidWheelOverlap,
                                    reserveChipStackSpace: hasHeroStack,
                                    targetCardSize: targetCardSize,
                                    heroAlreadyShown: heroAlreadyShown,
                                    heroMucked: heroMucked,
                                    enabled: enabled,
                                    preActionActive: preActionActive,
                                    toCall: toCall,
                                    canDoubleTapCheck: canDoubleTapCheck,
                                    showMuckPending: showMuckPending,
                                    alreadyShownMask: alreadyShownMask,
                                    hasPrompt: hasPrompt,
                                    hasQueuedPreAction: hasQueuedPreAction,
                                    showRebuyCta: showRebuyCta
                                )

                                // Tier 3 (Dedicated Bottom Bar, 24pt): Persistent Hints + '?' Guide Button
                                tier3WhisperBar(hero: hero, toCall: toCall, tier3Height: tier3Height)
                            }
                        }
                        .frame(width: totalWidth, height: matHeight)
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            SpatialTapGesture(count: 2).onEnded { value in
                                triggerDoubleTapCheck(at: value.location, canDoubleTapCheck: canDoubleTapCheck)
                            }
                        )
                        .defersSystemGestures(on: .bottom)
                    }
                    .background(
                        GeometryReader { matGeo in
                            Color.clear.preference(key: BottomControlsHeightPreferenceKey.self, value: matGeo.size.height)
                        }
                    )
                }
                .onPreferenceChange(Tier1MatHeightPreferenceKey.self) { h in
                    tier1Height = h
                }
                .onChange(of: hasTier1) { _, active in
                    if !active { tier1Height = 0 }
                }

                // 3b. Hero's physical casino chip stacks on the personal felt mat (non-blocking)
                heroFeltChipStacksOverlay(
                    hero: hero,
                    bbStep: bbStep,
                    chipSpec: chipSpec,
                    showRebuyCta: showRebuyCta,
                    placement: stackPlacement,
                    externalShuffleHeld: externalShuffleHeld
                )

                // Tier 1 lifted into outer ZStack strictly above resting chip stacks (zIndex 28 > 22)
                if hasTier1 {
                    tier1PromptView(
                        hero: hero,
                        showTimerBar: showTimerBar,
                        showSittingOutCta: showSittingOutCta,
                        hasPrompt: hasPrompt,
                        hasQueuedPreAction: hasQueuedPreAction,
                        isRitEligible: isRitEligible,
                        showMuckPending: showMuckPending,
                        alreadyShownMask: alreadyShownMask
                    )
                    .frame(width: totalWidth, alignment: .top)
                    .offset(y: dividerY + 2.5)
                    .zIndex(28)
                }

                // 4. Movable Radial Casino Betting Wheel (or compact standalone Auto-Call casino chip off-turn)
                if let spec = chipSpec {
                    wheelSectionOverlay(
                        spec: spec,
                        wedges: wedges,
                        arcLandmarks: arcLandmarks,
                        liveSizingBadge: liveSizingBadge,
                        toCall: toCall,
                        minRaise: minRaise,
                        maxTotal: maxTotal,
                        potRaiseAmount: potRaiseAmount,
                        clampedSelected: clampedSelected,
                        bbStep: bbStep,
                        isPlo4: isPlo4,
                        canRaise: canRaise,
                        enabled: enabled,
                        preActionActive: preActionActive,
                        hasOverbetBank: hasOverbetBank,
                        wheelSize: wheelSize,
                        minWheelX: minWheelX,
                        maxWheelX: maxWheelX,
                        minWheelY: minWheelY,
                        maxWheelY: maxWheelY,
                        restingWheelX: restingWheelX,
                        restingWheelY: restingWheelY,
                        totalWidth: totalWidth,
                        totalHeight: totalHeight,
                        dividerY: dividerY,
                        stackPlacement: stackPlacement,
                        canShuffleHeroStack: canShuffleHeroStack
                    )
                }

                // 5. Floating Betting-Line Drop Indicator & 6. Felt-to-table chip launch animation
                dragBannerAndLaunchOverlays(
                    restingWheelX: restingWheelX,
                    restingWheelY: restingWheelY,
                    wheelSize: wheelSize,
                    totalWidth: totalWidth,
                    totalHeight: totalHeight,
                    dividerY: dividerY
                )

                // 7. Non-blocking In-Felt Casino Numpad (never covers board cards or opponent stacks)
                if customKeypadOpen && canRaise && state.isHeroTurn {
                    let matTopY = dividerY + 2.5
                    let matH = max(156, totalHeight - matTopY)
                    InFeltCasinoNumpadView(
                        initialAmount: clampedSelected,
                        minRaise: minRaise,
                        maxTotal: maxTotal,
                        potRaiseAmount: potRaiseAmount,
                        currentBet: state.currentBet,
                        potTotal: state.potTotal,
                        playerStreetBet: hero?.streetBet ?? 0,
                        bigBlind: bbStep,
                        smallBlind: state.smallBlind,
                        street: state.street,
                        isPlo4: isPlo4,
                        displayInBigBlinds: displayPrefs.displayInBigBlinds,
                        maxStackTotal: maxStackTotal,
                        onDismiss: { customKeypadOpen = false },
                        onApply: { amount in
                            raiseMode = true
                            hasActivelySizedBet = true
                            selectedWedgeIndex = nil
                            sliderValue = Double(min(maxTotal, max(minRaise, amount)))
                            customKeypadOpen = false
                            feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                        },
                        onCommitBet: { amount in
                            let clampedAmt = min(maxTotal, max(minRaise, amount))
                            let isAllInCommit = clampedAmt >= maxStackTotal
                            let kind: ActionKind = isAllInCommit ? .allIn : (state.currentBet > 0 ? .raiseTo : .bet)
                            let kin = ChipGestureKinematics.smoothSlide(isAllIn: isAllInCommit)
                            customKeypadOpen = false
                            if let specForLaunch = computeTrayChipSpec(
                                hero: hero,
                                toCall: toCall,
                                preActionActive: preActionActive,
                                clampedSelected: clampedAmt,
                                maxTotal: maxTotal,
                                maxStackTotal: maxStackTotal,
                                bbStep: bbStep,
                                canRaise: canRaise
                            ) {
                                feedback.play(
                                    resolveChipFeedbackCue(actionKind: kind, kinematics: kin),
                                    playSound: displayPrefs.soundEffectsEnabled,
                                    playHaptic: displayPrefs.hapticsEnabled
                                )
                                triggerHeroBetLaunch(
                                    spec: specForLaunch,
                                    kin: kin,
                                    stackPlacement: stackPlacement,
                                    totalWidth: totalWidth,
                                    dividerY: dividerY
                                )
                            }
                            onHeroChipActionKinematics(kin)
                            onAction(kind, clampedAmt)
                        }
                    )
                    .frame(width: totalWidth, height: matH)
                    .offset(y: matTopY)
                    .zIndex(48)
                }
            }
            .onPreferenceChange(Tier1MatHeightPreferenceKey.self) { h in
                tier1Height = h
            }
            .onChange(of: hasTier1) { _, active in
                if !active { tier1Height = 0 }
            }
            .onChange(of: state.handId) { _, _ in
                externalShuffleHeld = false
            }
            .onChange(of: enabled) { _, isEnabled in
                if !isEnabled { externalShuffleHeld = false }
            }
            .onDisappear {
                externalShuffleHeld = false
            }
            .coordinateSpace(name: "RealWorldSplitSpace")
        }
        .onChange(of: state.lastAwards) { _, awards in
            guard let heroSeat = state.heroSeat?.seat,
                  awards.contains(where: { $0.winnerSeats.contains(heroSeat) && $0.amountEach > 0 }),
                  state.handId != lastHeroAwardHandId
            else { return }
            lastHeroAwardHandId = state.handId
            stackGainSeq += 1
            if !reduceMotion && lastTotalWidth > 0 && lastStackCenter != .zero {
                let winnerAward = awards
                    .filter { $0.winnerSeats.contains(heroSeat) }
                    .reduce(Int64(0)) { $0 + $1.amountEach }
                let bbWin = max(1, state.bigBlind)
                let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
                let winColor = resolvePotSweepChipColor(
                    winnerAwardAmount: winnerAward,
                    potTotal: state.potTotal,
                    bigBlind: bbWin,
                    minBuyin: isTourney ? 0 : state.minBuyin,
                    maxBuyin: isTourney ? 0 : state.maxBuyin,
                    smallBlind: state.smallBlind
                )
                let winCols = computeBetChipColumns(
                    amount: winnerAward,
                    smallBlind: state.smallBlind,
                    bigBlind: bbWin,
                    maxBuyin: isTourney ? 0 : state.maxBuyin
                )
                let incoming = HeroFeltChipLaunch(
                    id: nextFeltLaunchId,
                    startX: lastTotalWidth / 2,
                    startY: max(0, lastDividerY - 10),
                    targetX: lastStackCenter.x,
                    targetY: lastStackCenter.y,
                    angleNorm: 0,
                    intensity: 0.5,
                    isAllIn: false,
                    isIncoming: true,
                    chips: buildBetLaunchChipTrain(
                        betOutColumns: winCols,
                        fallbackColor: winColor,
                        maxTotalChips: 10
                    )
                )
                nextFeltLaunchId += 1
                var updated = feltChipLaunches + [incoming]
                if updated.count > 6 { updated.removeFirst(updated.count - 6) }
                feltChipLaunches = updated
            }
        }
        .onChange(of: state.turnToken) { _, _ in
            showOverbetBank = false
            selectedWedgeIndex = nil
            isScrubbingArc = false
            hasActivelySizedBet = false
            customKeypadOpen = false
        },
            toCall: toCall,
            minRaise: minRaise,
            maxTotal: maxTotal,
            showMuckPending: showMuckPending
        )
    }

    private func attachStateSyncModifiers<V: View>(
        to view: V,
        toCall: Int64,
        minRaise: Int64,
        maxTotal: Int64,
        showMuckPending: Bool
    ) -> some View {
        view
            .onAppear {
                raiseMode = (toCall == 0)
                selectedWedgeIndex = nil
                sliderValue = Double(minRaise)
            }
            .onChange(of: state.handId) { _, _ in
                raiseMode = (toCall == 0)
                hasActivelySizedBet = false
                selectedWedgeIndex = nil
                sliderValue = Double(minRaise)
                cardPeekProgress = 0
                cardFoldDragging = false
                selectedShowMask = 0
                wheelDragX = 0
                wheelDragY = 0
                wheelTossRot = 0
                wheelTossScale = 1
                wheelTossAlpha = 1
                wheelDragBanner = nil
                wheelOverTable = false
            }
            .onChange(of: showMuckPending) { _, pending in
                if !pending {
                    selectedShowMask = 0
                }
            }
            .onChange(of: state.turnToken) { _, _ in
                raiseMode = (toCall == 0)
                hasActivelySizedBet = false
                selectedWedgeIndex = nil
                sliderValue = Double(minRaise)
            }
            .onChange(of: toCall) { _, newToCall in
                raiseMode = (newToCall == 0)
                hasActivelySizedBet = false
                selectedWedgeIndex = nil
            }
            .onChange(of: minRaise) { _, newMin in
                if Int64(sliderValue.rounded()) < newMin || Int64(sliderValue.rounded()) > maxTotal {
                    sliderValue = Double(newMin)
                }
            }
    }

    @ViewBuilder
    private func tier1PromptView(
        hero: SeatView?,
        showTimerBar: Bool,
        showSittingOutCta: Bool,
        hasPrompt: Bool,
        hasQueuedPreAction: Bool,
        isRitEligible: Bool,
        showMuckPending: Bool,
        alreadyShownMask: Int
    ) -> some View {
        VStack(spacing: 6) {
            if showTimerBar {
                HeroTurnTimerBarView(
                    state: state,
                    hero: hero,
                    onActivateTimebank: onActivateTimebank
                )
            }

            if showSittingOutCta {
                Button(action: onSitBackIn) {
                    Text("I'm Back")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PokerColors.onGold)
                        .padding(.horizontal, 22)
                        .frame(height: 34)
                        .background(PokerColors.gold, in: Capsule())
                }
            }

            if hasPrompt {
                ContextualTablePromptsView(
                    state: state,
                    hero: hero,
                    isRitEligible: isRitEligible,
                    showMuckPending: showMuckPending,
                    selectedShowMask: selectedShowMask,
                    alreadyShownMask: alreadyShownMask,
                    onRit: onRit,
                    onRabbitHunt: onRabbitHunt,
                    onShowCards: { mask, customMask in
                        onShowCards(mask, customMask)
                        selectedShowMask = 0
                    }
                )
            }

            if hasQueuedPreAction {
                QueuedPreActionPillView(
                    viewerPreAction: state.viewerPreAction,
                    viewerPreActionAmount: state.viewerPreActionAmount,
                    bigBlind: max(1, state.bigBlind),
                    displayInBigBlinds: displayPrefs.displayInBigBlinds,
                    onCancel: {
                        if displayPrefs.hapticsEnabled {
                            feedback.play(.cardPeek, playSound: false, playHaptic: true)
                        }
                        onSetPreAction(.none, 0)
                    }
                )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .padding(.horizontal, 12)
        .background(
            GeometryReader { t1Geo in
                Color.clear.preference(key: Tier1MatHeightPreferenceKey.self, value: t1Geo.size.height)
            }
        )
        .zIndex(20)
    }

    private func computeTrayChipSpec(
        hero: SeatView?,
        toCall: Int64,
        preActionActive: Bool,
        clampedSelected: Int64,
        maxTotal: Int64,
        maxStackTotal: Int64,
        bbStep: Int64,
        canRaise: Bool
    ) -> RealWorldChipActionSpec? {
        guard let hero else { return nil }
        let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
        let chipMinBuyin: Int64 = isTourney ? 0 : state.minBuyin
        let chipMaxBuyin: Int64 = isTourney ? 0 : state.maxBuyin
        if state.isHeroTurn {
            return computeRealWorldChipSpec(
                toCall: toCall,
                currentBet: state.currentBet,
                heroStack: hero.stack,
                selectedRaise: clampedSelected,
                maxTotal: maxTotal,
                maxStackTotal: maxStackTotal,
                bigBlind: bbStep,
                raiseMode: raiseMode,
                canRaise: canRaise,
                displayInBigBlinds: displayPrefs.displayInBigBlinds,
                potTotal: state.potTotal,
                minBuyin: chipMinBuyin,
                maxBuyin: chipMaxBuyin,
                smallBlind: state.smallBlind,
                heroStreetBet: hero.streetBet
            )
        }
        if preActionActive && toCall > 0 {
            return computeRealWorldChipSpec(
                toCall: toCall,
                currentBet: state.currentBet,
                heroStack: hero.stack,
                selectedRaise: clampedSelected,
                maxTotal: maxTotal,
                maxStackTotal: maxStackTotal,
                bigBlind: bbStep,
                raiseMode: false,
                canRaise: false,
                displayInBigBlinds: displayPrefs.displayInBigBlinds,
                potTotal: state.potTotal,
                minBuyin: chipMinBuyin,
                maxBuyin: chipMaxBuyin,
                smallBlind: state.smallBlind,
                heroStreetBet: hero.streetBet
            )
        }
        return nil
    }

    private func handleCenterDragMove(
        spec: RealWorldChipActionSpec,
        dx: CGFloat,
        dy: CGFloat,
        isMoving: Bool,
        isCompactPreAction: Bool,
        isAutoCallArmed: Bool,
        minWheelX: CGFloat,
        maxWheelX: CGFloat,
        maxWheelY: CGFloat,
        restingWheelX: CGFloat,
        restingWheelY: CGFloat,
        wheelSize: CGFloat,
        dividerY: CGFloat
    ) {
        let minDx = minWheelX - restingWheelX
        let maxDx = maxWheelX - restingWheelX
        let maxDy = maxWheelY - restingWheelY
        let minTableDy = (dividerY - wheelSize * 0.9) - restingWheelY
        let clampedDx = min(maxDx, max(minDx, dx))
        let clampedDy = min(maxDy, max(minTableDy, dy))
        let centerY = restingWheelY + wheelSize / 2 + clampedDy
        let overTable = isWheelBetDraggedOntoTable(
            wheelCenterY: Float(centerY),
            dividerY: Float(dividerY)
        )
        let currentCenterX = restingWheelX + wheelSize / 2 + clampedDx
        let midX = (minWheelX + maxWheelX + wheelSize) / 2
        let currentlyOnRight = (restingWheelX + wheelSize / 2) >= midX
        let crossedSide = (currentCenterX >= midX) != currentlyOnRight
        let targetSideLabel = currentlyOnRight ? "left" : "right"
        if overTable && !wheelOverTable {
            feedback.play(
                .dragThreshold,
                playSound: displayPrefs.soundEffectsEnabled,
                playHaptic: displayPrefs.hapticsEnabled
            )
        }
        wheelOverTable = overTable
        if !isMoving {
            wheelDragBanner = nil
        } else if isCompactPreAction && overTable {
            wheelDragBanner = isAutoCallArmed
                ? "✓ Release on table to Cancel Auto-Call"
                : "✓ Release on table to Auto-Call \(spec.amountLabel)"
        } else if isCompactPreAction && crossedSide {
            wheelDragBanner = "Release to dock chip on \(targetSideLabel)"
        } else if isCompactPreAction {
            wheelDragBanner = isAutoCallArmed
                ? "Flick up to cancel • Slide across to flip side"
                : "Flick up to Auto-Call • Slide across to flip side"
        } else if overTable {
            wheelDragBanner = "✓ Release on table to \(spec.title) \(spec.amountLabel)"
        } else if crossedSide {
            wheelDragBanner = "Release to dock wheel on \(targetSideLabel)"
        } else {
            wheelDragBanner = "Flick up to \(spec.title) • Slide across to flip side"
        }
        wheelDragX = clampedDx
        wheelDragY = clampedDy
    }

    private func handleCenterDragEnd(
        spec: RealWorldChipActionSpec,
        dx: CGFloat,
        dy: CGFloat,
        velX: CGFloat,
        upwardVel: CGFloat,
        wasQuickTap: Bool,
        preActionActive: Bool,
        toCall: Int64,
        minWheelX: CGFloat,
        maxWheelX: CGFloat,
        minWheelY: CGFloat,
        maxWheelY: CGFloat,
        restingWheelX: CGFloat,
        restingWheelY: CGFloat,
        wheelSize: CGFloat,
        dividerY: CGFloat,
        stackPlacement: HeroChipStackPlacement,
        totalWidth: CGFloat
    ) {
        let isAllInCommit = state.isHeroTurn && spec.actionKind == .allIn
        let finalCenterY = restingWheelY + wheelSize / 2 + wheelDragY
        let draggedOverTable = isWheelBetDraggedOntoTable(
            wheelCenterY: Float(finalCenterY),
            dividerY: Float(dividerY)
        )
        let flickCommitted = !isAllInCommit && isUpwardFlickCommit(
            dx: Float(dx),
            dy: Float(dy),
            upwardVelocityPxPerSec: Float(upwardVel),
            velocityThresholdPxPerSec: 720,
            minUpwardDistancePx: 24
        )
        let committed = draggedOverTable || flickCommitted
        wheelDragBanner = nil
        wheelOverTable = false

        if committed {
            let kin = classifyChipGesture(
                dxDp: Float(dx),
                dyDp: Float(dy),
                vxDpPerSec: Float(velX),
                vyDpPerSec: Float(-upwardVel),
                wasButtonOrQuickTap: false,
                draggedOverTable: draggedOverTable,
                isAllIn: isAllInCommit
            )
            feedback.play(
                resolveChipFeedbackCue(actionKind: spec.actionKind, kinematics: kin),
                playSound: displayPrefs.soundEffectsEnabled,
                playHaptic: displayPrefs.hapticsEnabled
            )
            let exitSec = reduceMotion ? 0.11 : Double(kin.exitDurationMs) / 1000.0
            if state.isHeroTurn {
                triggerHeroBetLaunch(
                    spec: spec,
                    kin: kin,
                    stackPlacement: stackPlacement,
                    totalWidth: totalWidth,
                    dividerY: dividerY
                )
            }
            if reduceMotion {
                withAnimation(.easeOut(duration: exitSec)) {
                    wheelTossAlpha = 0
                }
            } else {
                let targetX = wheelDragX + CGFloat(kin.angleNorm * (36 + kin.intensity * 56))
                let targetY = wheelDragY - CGFloat(84 + kin.intensity * 44)
                let targetRot = Double(kin.angleNorm * (6 + kin.intensity * 10))
                let targetScale = CGFloat(0.92 - kin.intensity * 0.08)
                withAnimation(.easeIn(duration: exitSec)) {
                    wheelDragX = targetX
                    wheelDragY = targetY
                    wheelTossRot = targetRot
                    wheelTossScale = targetScale
                    wheelTossAlpha = 0
                }
            }
            let commitHandId = state.handId
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64((exitSec + 0.01) * 1_000_000_000))
                if state.handId == commitHandId {
                    if state.isHeroTurn {
                        onHeroChipActionKinematics(kin)
                        onAction(spec.actionKind, spec.commitAmount)
                    } else if preActionActive && toCall > 0 {
                        let isSame = state.viewerPreAction == .call && state.viewerPreActionAmount >= state.currentBet
                        onSetPreAction(isSame ? .none : .call, isSame ? 0 : state.currentBet)
                    }
                }
                wheelDragX = 0
                wheelDragY = 0
                wheelTossRot = 0
                wheelTossScale = 1
                wheelTossAlpha = 1
            }
        } else if wasQuickTap && isAllInCommit {
            // Misclick safeguard: All-In requires physically dragging the wheel onto the table
            feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
            wheelDragX = 0
            wheelDragY = 0
            wheelTossRot = 0
            wheelTossScale = 1
            wheelDragBanner = "Drag wheel onto table to go All-In"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if wheelDragBanner == "Drag wheel onto table to go All-In" {
                    wheelDragBanner = nil
                }
            }
        } else if wasQuickTap {
            let kin = ChipGestureKinematics.smoothSlide(isAllIn: isAllInCommit)
            feedback.play(
                resolveChipFeedbackCue(actionKind: spec.actionKind, kinematics: kin),
                playSound: displayPrefs.soundEffectsEnabled,
                playHaptic: displayPrefs.hapticsEnabled
            )
            wheelDragX = 0
            wheelDragY = 0
            wheelTossRot = 0
            wheelTossScale = 1
            if state.isHeroTurn {
                triggerHeroBetLaunch(
                    spec: spec,
                    kin: kin,
                    stackPlacement: stackPlacement,
                    totalWidth: totalWidth,
                    dividerY: dividerY
                )
                onHeroChipActionKinematics(kin)
                onAction(spec.actionKind, spec.commitAmount)
            } else if preActionActive && toCall > 0 {
                let isSame = state.viewerPreAction == .call && state.viewerPreActionAmount >= state.currentBet
                onSetPreAction(isSame ? .none : .call, isSame ? 0 : state.currentBet)
            }
        } else {
            let droppedCenterX = restingWheelX + wheelSize / 2 + dx
            let newSideNormX: Float = droppedCenterX >= totalWidth / 2 ? 1.0 : 0.0
            let newRestingX = newSideNormX >= 0.5 ? maxWheelX : minWheelX
            let currentScreenX = restingWheelX + wheelDragX
            onSaveWheelPosition(newSideNormX, 1.0)
            wheelTossRot = 0
            wheelTossScale = 1
            if abs(newRestingX - restingWheelX) > 1 {
                wheelDragX = currentScreenX - newRestingX
            }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) {
                wheelDragX = 0
                wheelDragY = 0
            }
        }
    }

    private func triggerDoubleTapCheck(at location: CGPoint?, canDoubleTapCheck: Bool) {
        guard canDoubleTapCheck else { return }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        guard nowMs - lastDoubleTapCheckMs >= 400 else { return }
        lastDoubleTapCheckMs = nowMs
        feedback.play(
            .checkKnock,
            playSound: displayPrefs.soundEffectsEnabled,
            playHaptic: displayPrefs.hapticsEnabled
        )
        if let location {
            matTapPoint = location
            matCheckRipple = 0.05
            withAnimation(.easeOut(duration: 0.28)) {
                matCheckRipple = 1.0
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 290_000_000)
                matCheckRipple = 0
            }
        }
        let heroToCall = state.heroSeat.map { max(0, state.currentBet - $0.streetBet) } ?? 0
        if state.isHeroTurn {
            onAction(.check, 0)
        } else if state.canShowPreActions && heroToCall == 0 {
            let nextKind: PreActionKind = (state.viewerPreAction == .check) ? .none : .check
            onSetPreAction(nextKind, 0)
        }
    }

    private func footerWhisperText(state: TableUiState, hero: SeatView?, toCall: Int64) -> String {
        if state.isHeroTurn && toCall == 0 {
            return "Double-tap to check • Wheel ↑ Bet • Cards ↑ Fold"
        }
        if state.isHeroTurn && toCall > 0 {
            return "Wheel ↑ Call/Raise • Cards ↑ Fold"
        }
        if state.canShowPreActions {
            return toCall == 0
                ? "Double-tap: Auto-Check • Cards ↑: Fold"
                : "Chip ↑: Auto-Call • Cards ↑: Fold"
        }
        if state.tableTerminated { return "Table closed" }
        if state.isPaused { return "Table paused" }
        if state.heroSeat == nil { return "Tap any '+ Sit' seat to join the table" }
        if let hero, !hero.holeCards.isEmpty {
            return "Hold cards to peek"
        }
        if let actingSeat = state.actingSeat {
            let rawName = state.seats.first { $0.seat == actingSeat }?.displayName ?? ""
            let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = clean.isEmpty ? "Seat \(actingSeat + 1)" : clean
            return "Waiting for \(name) to act..."
        }
        if state.street == .showdown {
            let secs = formatCountdownSeconds(state.postHandRemainingMs)
            return secs > 0 ? "Next hand in \(secs)s" : "Hand complete • Next hand dealing shortly"
        }
        if state.seatedCount < 2 { return "Waiting for another player to sit..." }
        return "Waiting for next hand..."
    }
}

// MARK: - Hero Turn Timer Pill & +TB Button

struct HeroTurnTimerBarView: View {
    let state: TableUiState
    let hero: SeatView?
    let onActivateTimebank: () -> Void

    var body: some View {
        let secs = formatCountdownSeconds(state.turnRemainingMs)
        let chips = hero?.timebankChips ?? 0
        let perChipMs = state.timebankChipMs > 0
            ? state.timebankChipMs
            : ((hero?.timebankRemainingMs ?? 0) > 0 ? (hero?.timebankRemainingMs ?? 0) / max(1, chips) : 0)
        let tbSecs = formatCountdownSeconds(perChipMs)
        let showPlusTb = !state.isDisconnectGrace && chips > 0
        let plusTbLabel = tbSecs > 0 ? "+TB \(tbSecs)s ×\(chips)" : "+TB ×\(chips)"

        let pillLabel: String = {
            if state.isDisconnectGrace { return "RECONNECT • \(secs)s" }
            if state.isTimebankActive { return "TIMEBANK • \(secs)s" }
            return "YOUR TURN • \(secs)s"
        }()
        let pillBg: Color = {
            if state.isDisconnectGrace { return Color(hex: 0x92400E).opacity(0.90) }
            if state.isTimebankActive { return Color(hex: 0x78350F).opacity(0.90) }
            if secs <= 3 { return Color(hex: 0x7F1D1D).opacity(0.90) }
            if secs <= 5 { return Color(hex: 0x78350F).opacity(0.90) }
            return Color(hex: 0x0B291E).opacity(0.90)
        }()
        let pillFg: Color = state.isTimebankActive ? PokerColors.gold : Color.white
        let pillBorder: Color = {
            if state.isTimebankActive { return Color(hex: 0xF59E0B) }
            if state.isDisconnectGrace { return PokerColors.signalFair }
            if secs <= 3 { return PokerColors.crimsonFold }
            if secs <= 5 { return PokerColors.gold }
            return PokerColors.emeraldAction
        }()

        HStack(spacing: 6) {
            Text(pillLabel)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(pillFg)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(pillBg, in: Capsule())
                .overlay(Capsule().strokeBorder(pillBorder, lineWidth: 1.2))

            if showPlusTb {
                Button(action: onActivateTimebank) {
                    Text(plusTbLabel)
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(hex: 0x2E2208).opacity(0.90), in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1.2))
                }
            }
        }
    }
}

// MARK: - Contextual Prompts (RIT / Rabbit Hunt / Show-Muck)

struct ContextualTablePromptsView: View {
    let state: TableUiState
    let hero: SeatView?
    let isRitEligible: Bool
    let showMuckPending: Bool
    var selectedShowMask: Int = 0
    var alreadyShownMask: Int = 0
    let onRit: (Bool) -> Void
    let onRabbitHunt: () -> Void
    let onShowCards: (ShowMask, Int) -> Void

    var body: some View {
        let ritSecs = formatCountdownSeconds(state.ritRemainingMs)
        let postSecs = formatCountdownSeconds(state.postHandRemainingMs)

        VStack(spacing: 6) {
            if state.ritOffered && isRitEligible {
                let heroChoice = hero.flatMap { state.ritChoices[$0.seat] }
                let hasHeroVoted = heroChoice != nil && heroChoice != .pending
                VStack(spacing: 4) {
                    if hasHeroVoted, let heroChoice {
                        Text("You chose \(heroChoice == .twice ? "Twice (2x)" : "Once (1x)") • Waiting for others…")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                    } else {
                        HStack(spacing: 8) {
                            Text(ritSecs > 0 ? "Run It Twice? • \(ritSecs)s" : "Run It Twice?")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(PokerColors.gold)

                            Button {
                                onRit(true)
                            } label: {
                                Text("YES (2x)")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .frame(height: 28)
                                    .background(PokerColors.emeraldAction, in: Capsule())
                            }
                            .accessibilityIdentifier("rit_accept_btn")

                            Button {
                                onRit(false)
                            } label: {
                                Text("Once (1x)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .frame(height: 28)
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
                            }
                        }
                    }

                    if !state.ritChoices.isEmpty {
                        let summary = state.ritEligibleSeats.compactMap { seatIdx -> String? in
                            let seatName = state.seats.first(where: { $0.seat == seatIdx })?.displayName ?? "Seat \(seatIdx + 1)"
                            let firstName = seatName.split(separator: " ").first.map(String.init) ?? seatName
                            let ch = state.ritChoices[seatIdx] ?? .pending
                            let tag = ch == .twice ? "2x" : (ch == .once ? "1x" : "…")
                            return "\(firstName): \(tag)"
                        }.joined(separator: " • ")
                        if !summary.isEmpty {
                            Text(summary)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(PokerColors.textMuted)
                                .lineLimit(1)
                        }
                    }

                    if ritSecs > 0 {
                        let frac = CGFloat(min(1.0, max(0.0, Double(state.ritRemainingMs) / 8000.0)))
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.16))
                                Capsule().fill(PokerColors.gold).frame(width: barGeo.size.width * frac)
                            }
                        }
                        .frame(width: 180, height: 3)
                    }
                }
            }

            if state.rabbitHuntAvailable {
                Button(action: onRabbitHunt) {
                    Text(postSecs > 0 ? "Rabbit Hunt • \(postSecs)s" : "Rabbit Hunt Peek")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .background(Color(hex: 0x0A1C15).opacity(0.88), in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1))
                }
            }

            if showMuckPending {
                let rawCardCount = !(hero?.holeCards.isEmpty ?? true)
                    ? (hero?.holeCards.count ?? 2)
                    : Int(hero?.holeCardCount ?? 2)
                let cardCount = max(2, min(5, rawCardCount))
                let allMask = (1 << cardCount) - 1
                let unshownMask = allMask & ~alreadyShownMask
                let effectiveSelection = selectedShowMask & unshownMask
                let selectedCount = effectiveSelection.nonzeroBitCount
                let unshownCount = unshownMask.nonzeroBitCount

                let primaryTitle: String = {
                    if selectedCount == 0 {
                        return alreadyShownMask != 0 ? "Show Rest" : "Show All"
                    }
                    if selectedCount == unshownCount && alreadyShownMask == 0 {
                        return "Show All"
                    }
                    return selectedCount == 1 ? "Show 1 Card" : "Show \(selectedCount) Cards"
                }()

                VStack(spacing: 5) {
                    Text(postSecs > 0 ? "Tap cards to show • \(postSecs)s" : "Tap cards to show")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(PokerColors.gold)

                    HStack(spacing: 8) {
                        showChip("Muck", accent: false) {
                            onShowCards(.muck, 0)
                        }
                        showChip(primaryTitle, accent: true) {
                            if selectedCount == 0 {
                                if alreadyShownMask != 0 {
                                    onShowCards(.custom, unshownMask)
                                } else {
                                    onShowCards(.both, 0)
                                }
                            } else {
                                onShowCards(.custom, effectiveSelection)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(hex: 0x091913).opacity(0.88), in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func showChip(_ title: String, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(accent ? PokerColors.onGold : Color.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(accent ? PokerColors.gold : Color(hex: 0x132E23), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        accent ? PokerColors.gold : PokerColors.gold.opacity(0.30),
                        lineWidth: 1
                    )
                )
        }
    }
}

// MARK: - Circular Midnight Emerald & Champagne Gold Radial Betting Wheel

struct RadialBettingWheelView: View {
    let wheelSize: CGFloat
    let spec: RealWorldChipActionSpec
    let wedges: [RadialPresetWedge]
    let raiseMode: Bool
    var selectedAmount: Int64? = nil
    let selectedWedgeIndex: Int?
    let canRaise: Bool
    let sliderFraction: Float
    var landmarks: [ArcLandmark] = []
    var dialSensitivity: WheelDialSensitivity = .balanced
    let enabled: Bool
    let hapticsEnabled: Bool
    let feedback: PokerFeedbackEngine
    let coordinateSpaceName: String
    var onArcDragStateChange: (Bool) -> Void = { _ in }
    var onRotaryStep: ((_ currentAmount: Int64, _ currentRaiseMode: Bool, _ direction: Int, _ angularSpeedDegPerSec: Float, _ softStopConsumed: Bool) -> RotaryStepResult)? = nil
    let onSliderFractionChange: (Float) -> Void
    let onStepDown: () -> Void
    let onStepUp: () -> Void
    let onSelectWedge: (Int, RadialPresetWedge) -> Void
    let onCenterDragMove: (_ dx: CGFloat, _ dy: CGFloat, _ isMoving: Bool) -> Void
    let onCenterDragEnd: (_ dx: CGFloat, _ dy: CGFloat, _ velX: CGFloat, _ upwardVelocityPxPerSec: CGFloat, _ wasQuickTap: Bool) -> Void
    var canShuffleHeroStack: Bool = false
    var onShuffleHoldChanged: (Bool) -> Void = { _ in }

    private enum WheelDragZone {
        case none
        case centerChip
        case ring
    }

    @State private var activeZone: WheelDragZone = .none
    @State private var downDate: Date = Date()
    @State private var maxTravel: CGFloat = 0
    @State private var centerMoving: Bool = false
    @State private var centerScale: CGFloat = 1.0
    @State private var bezelRotationDeg: CGFloat = 0
    @State private var isSpinningBezel: Bool = false
    @State private var prevRingAngle: Float = 0
    @State private var prevRingTime: TimeInterval = 0
    @State private var totalAbsRotation: Float = 0
    @State private var tickAccumulator: Float = 0
    @State private var softStopUntil: TimeInterval = 0
    @State private var softStopConsumed: Bool = false
    @State private var liveRotaryAmount: Int64 = 0
    @State private var liveRotaryRaiseMode: Bool = false
    @State private var stepperRepeated: Bool = false
    @State private var stepperRepeatTask: Task<Void, Never>? = nil
    @State private var activeDragFraction: Float? = nil
    @State private var canShuffleState: Bool = false
    @State private var holdShuffleTriggered: Bool = false
    @State private var holdShuffleTask: Task<Void, Never>? = nil

    private let quickTapSlop: CGFloat = 14

    var body: some View {
        let labelRadius = wheelSize * 0.365
        let sideOffset = wheelSize * 0.365
        let centerChipSize = wheelSize * 0.42

        ZStack {
            // 1. Denomination-aligned metallic casing, pockets, preset wedges & top arc slider
            let wheelPalette = radialWheelRingPalette(chipColor: spec.chipColor)
            Canvas { context, size in
                let cx = size.width / 2
                let cy = size.height / 2
                let center = CGPoint(x: cx, y: cy)
                let outerR = min(size.width, size.height) / 2
                let innerR = outerR * 0.44
                let ringMidR = (outerR + innerR) / 2
                let ringThick = outerR - innerR - 4

                // Denomination-matched metallic casing
                let bgRect = CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2)
                context.fill(
                    Path(ellipseIn: bgRect),
                    with: .radialGradient(
                        Gradient(colors: wheelPalette.casingColors),
                        center: center,
                        startRadius: 0,
                        endRadius: outerR
                    )
                )

                // 36 rotating machined dial ticks for tactile 360° rotary feedback
                let microTickOuter = outerR - 3.0
                let microTickInnerMajor = outerR - 6.8
                let microTickInnerMinor = outerR - 4.8
                for k in 0..<36 {
                    let deg = CGFloat(k * 10) + bezelRotationDeg
                    let a = deg * .pi / 180.0
                    let ca = cos(a)
                    let sa = sin(a)
                    let isMajor = k % 6 == 0
                    let inner = isMajor ? microTickInnerMajor : microTickInnerMinor
                    var tick = Path()
                    tick.move(to: CGPoint(x: cx + ca * inner, y: cy + sa * inner))
                    tick.addLine(to: CGPoint(x: cx + ca * microTickOuter, y: cy + sa * microTickOuter))
                    context.stroke(
                        tick,
                        with: .color(isMajor ? Color(hex: 0xFAF0D4).opacity(0.42) : Color(hex: 0xFAF0D4).opacity(0.16)),
                        style: StrokeStyle(lineWidth: isMajor ? 2.2 : 1.0, lineCap: .round)
                    )
                }

                // Crisp champagne gold outer rim
                let rimWidth: CGFloat = 2.0
                let rimRect = bgRect.insetBy(dx: rimWidth / 2, dy: rimWidth / 2)
                context.stroke(Path(ellipseIn: rimRect), with: .color(PokerColors.gold.opacity(0.95)), lineWidth: rimWidth)
                context.stroke(
                    Path(ellipseIn: bgRect.insetBy(dx: 4, dy: 4)),
                    with: .color(PokerColors.gold.opacity(0.25)),
                    lineWidth: 0.8
                )

                // Left (−) and Right (+) pockets (only when Hero can raise)
                if canRaise {
                    var leftArc = Path()
                    leftArc.addArc(
                        center: center,
                        radius: ringMidR,
                        startAngle: .degrees(156),
                        endAngle: .degrees(198),
                        clockwise: false
                    )
                    context.stroke(leftArc, with: .color(wheelPalette.pocketColor), lineWidth: ringThick * 0.78)

                    var rightArc = Path()
                    rightArc.addArc(
                        center: center,
                        radius: ringMidR,
                        startAngle: .degrees(-18),
                        endAngle: .degrees(24),
                        clockwise: false
                    )
                    context.stroke(rightArc, with: .color(wheelPalette.pocketColor), lineWidth: ringThick * 0.78)
                }

                // Bottom curved preset wedges
                if !wedges.isEmpty {
                    let perWedge = Double(RADIAL_WEDGE_SWEEP_DEG) / Double(wedges.count)
                    let endDeg = Double(RADIAL_WEDGE_START_DEG + RADIAL_WEDGE_SWEEP_DEG)
                    for (idx, wedge) in wedges.enumerated() {
                        let startA = endDeg - Double(idx + 1) * perWedge
                        let sweep = max(4.0, perWedge - 2.8)
                        let isSelected = isRadialWedgeSelected(
                            index: idx,
                            wedge: wedge,
                            raiseMode: raiseMode,
                            selectedWedgeIndex: selectedWedgeIndex
                        )
                        var wedgeArc = Path()
                        wedgeArc.addArc(
                            center: center,
                            radius: ringMidR,
                            startAngle: .degrees(startA + 1.4),
                            endAngle: .degrees(startA + 1.4 + sweep),
                            clockwise: false
                        )
                        context.stroke(
                            wedgeArc,
                            with: .color(isSelected ? PokerColors.gold : wheelPalette.wedgeColor),
                            lineWidth: ringThick * 0.80
                        )
                    }
                }

                // Top Curved Arc Slider (205°...335°)
                let trackR = outerR * 0.74
                if canRaise {
                    var trackPath = Path()
                    trackPath.addArc(
                        center: center,
                        radius: trackR,
                        startAngle: .degrees(Double(RADIAL_ARC_START_DEG)),
                        endAngle: .degrees(Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG)),
                        clockwise: false
                    )
                    context.stroke(
                        trackPath,
                        with: .color(wheelPalette.grooveColor),
                        style: StrokeStyle(lineWidth: 8.5, lineCap: .round)
                    )
                }

                // Subtle poker landmark tick dots along the arc (Pot highlighted in gold)
                if canRaise {
                    for mark in landmarks {
                        let mDeg = Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG * mark.fraction)
                        let mRad = mDeg * .pi / 180.0
                        let mx = cx + CGFloat(cos(mRad)) * trackR
                        let my = cy + CGFloat(sin(mRad)) * trackR
                        let dotR: CGFloat = mark.isPrimary ? 2.6 : 1.5
                        context.fill(
                            Path(ellipseIn: CGRect(x: mx - dotR, y: my - dotR, width: dotR * 2, height: dotR * 2)),
                            with: .color(mark.isPrimary ? PokerColors.gold.opacity(0.95) : Color.white.opacity(0.38))
                        )
                    }
                }

                let displayFraction = activeDragFraction ?? sliderFraction
                let isSliding = activeDragFraction != nil

                if canRaise && displayFraction > 0.01 {
                    var fillPath = Path()
                    fillPath.addArc(
                        center: center,
                        radius: trackR,
                        startAngle: .degrees(Double(RADIAL_ARC_START_DEG)),
                        endAngle: .degrees(Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG * displayFraction)),
                        clockwise: false
                    )
                    context.stroke(
                        fillPath,
                        with: .color(PokerColors.gold),
                        style: StrokeStyle(lineWidth: 8.5, lineCap: .round)
                    )
                }

                if canRaise {
                    let knobDeg = Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG * displayFraction)
                    let knobRad = knobDeg * .pi / 180.0
                    let kx = cx + CGFloat(cos(knobRad)) * trackR
                    let ky = cy + CGFloat(sin(knobRad)) * trackR
                    let knobScale: CGFloat = isSliding ? 1.18 : 1.0

                    if isSliding {
                        let haloR: CGFloat = 16.5
                        context.fill(
                            Path(ellipseIn: CGRect(x: kx - haloR, y: ky - haloR, width: haloR * 2, height: haloR * 2)),
                            with: .color(PokerColors.gold.opacity(0.28))
                        )
                    }

                    let shadowR: CGFloat = 10.5 * knobScale
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: kx - shadowR,
                            y: ky + 1.5 - shadowR,
                            width: shadowR * 2,
                            height: shadowR * 2
                        )),
                        with: .color(Color.black.opacity(0.53))
                    )

                    let knobR: CGFloat = 9.5 * knobScale
                    let knobRect = CGRect(x: kx - knobR, y: ky - knobR, width: knobR * 2, height: knobR * 2)
                    context.fill(
                        Path(ellipseIn: knobRect),
                        with: .radialGradient(
                            Gradient(colors: [Color(hex: 0xFFF4CC), PokerColors.gold, Color(hex: 0x9C7224)]),
                            center: CGPoint(x: kx - 2, y: ky - 2),
                            startRadius: 0,
                            endRadius: 11 * knobScale
                        )
                    )
                    context.stroke(Path(ellipseIn: knobRect), with: .color(Color(hex: 0x0A1A13)), lineWidth: 1.2)
                }

                // Inner denomination bezel ring surrounding center chip button
                let bezelR = innerR + 3
                let bezelRect = CGRect(x: cx - bezelR, y: cy - bezelR, width: bezelR * 2, height: bezelR * 2)
                context.fill(
                    Path(ellipseIn: bezelRect),
                    with: .color(wheelPalette.grooveColor)
                )
                context.stroke(
                    Path(ellipseIn: bezelRect),
                    with: .color(PokerColors.gold.opacity(0.35)),
                    lineWidth: 0.8
                )
            }

            // 2. Side − and + labels (only when Hero can raise)
            let sideFont: CGFloat = wheelSize >= 180 ? 22 : 19
            let wedgeFont: CGFloat = wheelSize >= 180 ? 13 : 11.5
            if canRaise {
                Text("−")
                    .font(.system(size: sideFont, weight: .black))
                    .foregroundStyle(PokerColors.gold)
                    .offset(x: -sideOffset, y: 2)
                    .allowsHitTesting(false)

                Text("+")
                    .font(.system(size: sideFont, weight: .black))
                    .foregroundStyle(PokerColors.gold)
                    .offset(x: sideOffset, y: 2)
                    .allowsHitTesting(false)
            }

            // 3. Bottom preset wedge labels
            if !wedges.isEmpty {
                let perWedge = Double(RADIAL_WEDGE_SWEEP_DEG) / Double(wedges.count)
                let endDeg = Double(RADIAL_WEDGE_START_DEG + RADIAL_WEDGE_SWEEP_DEG)
                ForEach(Array(wedges.enumerated()), id: \.offset) { idx, wedge in
                    let midAngleDeg = endDeg - (Double(idx) + 0.5) * perWedge
                    let rad = midAngleDeg * .pi / 180.0
                    let lx = CGFloat(cos(rad)) * labelRadius
                    let ly = CGFloat(sin(rad)) * labelRadius
                    let isSelected = isRadialWedgeSelected(
                        index: idx,
                        wedge: wedge,
                        raiseMode: raiseMode,
                        selectedWedgeIndex: selectedWedgeIndex
                    )

                    Text(wedge.label)
                        .font(.system(size: wedgeFont, weight: .heavy))
                        .foregroundStyle(isSelected ? Color(hex: 0x08140F) : Color(hex: 0xE6EFEA))
                        .lineLimit(1)
                        .fixedSize()
                        .offset(x: lx, y: ly)
                        .allowsHitTesting(false)
                }
            }

            // 4. Center Glowing Action Chip Button
            CenterWheelChipButton(spec: spec, size: centerChipSize * centerScale)
                .allowsHitTesting(false)
        }
        .frame(width: wheelSize, height: wheelSize)
        .clipShape(Circle())
        .shadow(color: Color.black.opacity(0.65), radius: 10, x: 0, y: 5)
        .overlay(
            // Split hit-testing cleanly into Outer Ring (local coordinates) vs Center Chip (named parent coordinates)
            ZStack {
                // Outer ring (slider arc, −/+, bottom wedges) in local wheel coordinates
                RingOnlyShape(innerRadiusRatio: 0.44)
                    .fill(Color.clear)
                    .contentShape(RingOnlyShape(innerRadiusRatio: 0.44))
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                guard enabled else { return }
                                handleRingChanged(value)
                            }
                            .onEnded { value in
                                guard enabled else { return }
                                handleRingEnded(value)
                            }
                    )

                // Center chip in parent named coordinate space so wheel movement doesn't warp translation
                Circle()
                    .fill(Color.clear)
                    .frame(width: wheelSize * 0.44, height: wheelSize * 0.44)
                    .contentShape(Circle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinateSpaceName))
                            .onChanged { value in
                                guard enabled else { return }
                                handleCenterChanged(value)
                            }
                            .onEnded { value in
                                guard enabled else { return }
                                handleCenterEnded(value)
                            }
                    )
            }
        )
        .onAppear { canShuffleState = canShuffleHeroStack }
        .onChange(of: canShuffleHeroStack) { _, val in canShuffleState = val }
        .onDisappear {
            stepperRepeatTask?.cancel()
            stepperRepeatTask = nil
            holdShuffleTask?.cancel()
            holdShuffleTask = nil
            if holdShuffleTriggered {
                holdShuffleTriggered = false
                onShuffleHoldChanged(false)
            }
        }
    }

    private func startHoldShuffleTimer() {
        holdShuffleTask?.cancel()
        holdShuffleTriggered = false
        holdShuffleTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(WHEEL_HOLD_SHUFFLE_MS) * 1_000_000)
            guard !Task.isCancelled else { return }
            if shouldTriggerWheelHoldShuffle(
                holdDurationMs: WHEEL_HOLD_SHUFFLE_MS,
                maxTravelPx: maxTravel,
                slopPx: quickTapSlop,
                isMoving: centerMoving,
                canShuffle: canShuffleState
            ) {
                holdShuffleTriggered = true
                onShuffleHoldChanged(true)
            }
        }
    }

    private func handleCenterChanged(_ value: DragGesture.Value) {
        if activeZone == .none {
            activeZone = .centerChip
            downDate = value.time
            maxTravel = 0
            centerMoving = false
            startHoldShuffleTimer()
            withAnimation(.easeOut(duration: 0.055)) {
                centerScale = 0.93
            }
        }
        guard activeZone == .centerChip else { return }

        let dx = value.translation.width
        let dy = value.translation.height
        let dist = hypot(dx, dy)
        maxTravel = max(maxTravel, dist)
        if !holdShuffleTriggered {
            if !centerMoving && dist > quickTapSlop {
                centerMoving = true
                holdShuffleTask?.cancel()
                holdShuffleTask = nil
            }
            if centerMoving {
                onCenterDragMove(dx, dy, true)
            }
        }
    }

    private func handleCenterEnded(_ value: DragGesture.Value) {
        guard activeZone == .centerChip else { return }
        activeZone = .none
        holdShuffleTask?.cancel()
        holdShuffleTask = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
            centerScale = 1.0
        }
        if holdShuffleTriggered {
            holdShuffleTriggered = false
            onShuffleHoldChanged(false)
            return
        }
        let durationMs = max(0, Int64(value.time.timeIntervalSince(downDate) * 1000.0))
        let wasQuickTap = isQuickTap(
            durationMs: durationMs,
            maxTravelPx: Float(maxTravel),
            maxTravelThresholdPx: Float(quickTapSlop)
        )
        let upwardVel = -value.velocity.height
        onCenterDragEnd(value.translation.width, value.translation.height, value.velocity.width, upwardVel, wasQuickTap)
    }

    private func handleRingChanged(_ value: DragGesture.Value) {
        let cx = wheelSize / 2
        let cy = wheelSize / 2
        let pos = value.location
        let dx = pos.x - cx
        let dy = pos.y - cy
        let angleDeg = Float(((atan2(Double(dy), Double(dx)) * 180.0 / .pi) + 360.0).truncatingRemainder(dividingBy: 360.0))
        let now = value.time.timeIntervalSinceReferenceDate

        if activeZone == .none {
            activeZone = .ring
            prevRingAngle = angleDeg
            prevRingTime = now
            totalAbsRotation = 0
            tickAccumulator = 0
            isSpinningBezel = false
            softStopUntil = 0
            softStopConsumed = false
            liveRotaryAmount = selectedAmount ?? spec.commitAmount
            liveRotaryRaiseMode = raiseMode
            stepperRepeated = false
            stepperRepeatTask?.cancel()
            stepperRepeatTask = nil

            let isStepDownStart = canRaise && angleDeg >= 154 && angleDeg <= 205
            let isStepUpStart = canRaise && (angleDeg <= 26 || angleDeg >= 335)
            if isStepDownStart || isStepUpStart {
                stepperRepeatTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 320_000_000)
                    while !Task.isCancelled && activeZone == .ring && !isSpinningBezel {
                        stepperRepeated = true
                        if isStepDownStart { onStepDown() } else { onStepUp() }
                        feedback.playDetent(playHaptic: hapticsEnabled)
                        try? await Task.sleep(nanoseconds: 95_000_000)
                    }
                }
            }
            return
        }

        guard activeZone == .ring else { return }
        let deltaDeg = normalizeSignedAngleDeltaDeg(prevDeg: prevRingAngle, nextDeg: angleDeg)
        let dt = max(0.001, now - prevRingTime)
        let angularSpeed = abs(deltaDeg) / Float(dt)
        prevRingAngle = angleDeg
        prevRingTime = now

        totalAbsRotation += abs(deltaDeg)
        if !isSpinningBezel && canRaise && totalAbsRotation >= 7 {
            isSpinningBezel = true
            stepperRepeatTask?.cancel()
            stepperRepeatTask = nil
            onArcDragStateChange(true)
        }
        guard isSpinningBezel && canRaise else { return }
        bezelRotationDeg = (bezelRotationDeg + CGFloat(deltaDeg)).truncatingRemainder(dividingBy: 360)
        if now < softStopUntil {
            if deltaDeg < -3 {
                softStopUntil = 0
                softStopConsumed = false
            }
            return
        }
        tickAccumulator += deltaDeg
        let degPerTick = dialSensitivity.degreesPerTick
        var stepsFired = 0
        while abs(tickAccumulator) >= degPerTick && stepsFired < 6 {
            let dir = tickAccumulator > 0 ? 1 : -1
            tickAccumulator -= Float(dir) * degPerTick
            stepsFired += 1
            if let res = onRotaryStep?(liveRotaryAmount, liveRotaryRaiseMode, dir, angularSpeed, softStopConsumed) {
                liveRotaryAmount = res.amount
                liveRotaryRaiseMode = res.raiseMode
                if res.hitPotSoftStop {
                    softStopUntil = now + 0.09
                    softStopConsumed = true
                    tickAccumulator = 0
                    feedback.playDetent(playHaptic: hapticsEnabled)
                    break
                }
                if res.crossedToCall {
                    softStopConsumed = false
                    tickAccumulator = 0
                    feedback.playDetent(playHaptic: hapticsEnabled)
                    break
                }
            }
            feedback.playDetent(playHaptic: hapticsEnabled)
        }
    }

    private func handleRingEnded(_ value: DragGesture.Value) {
        stepperRepeatTask?.cancel()
        stepperRepeatTask = nil
        let wasSpinning = isSpinningBezel
        let didRepeat = stepperRepeated
        isSpinningBezel = false
        stepperRepeated = false
        let wasRing = (activeZone == .ring)
        activeZone = .none
        activeDragFraction = nil
        if wasSpinning {
            onArcDragStateChange(false)
            return
        }
        guard wasRing && !didRepeat else { return }
        let cx = wheelSize / 2
        let cy = wheelSize / 2
        let outerR = wheelSize / 2
        let innerR = outerR * 0.44
        let pos = value.location
        let dx = pos.x - cx
        let dy = pos.y - cy
        let r = hypot(dx, dy)
        guard r >= innerR * 0.82 && r <= outerR * 1.18 else { return }

        let a = Float(((atan2(Double(dy), Double(dx)) * 180.0 / .pi) + 360.0).truncatingRemainder(dividingBy: 360.0))
        let wedgeIdx = computeRadialWedgeIndex(a, wedgeCount: wedges.count)
        if wedgeIdx >= 0 && wedgeIdx < wedges.count {
            onSelectWedge(wedgeIdx, wedges[wedgeIdx])
        } else if canRaise && a >= 154 && a <= 205 {
            onStepDown()
        } else if canRaise && (a <= 26 || a >= 335) {
            onStepUp()
        }
    }
}

private struct RingOnlyShape: Shape {
    let innerRadiusRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let outerR = min(rect.width, rect.height) / 2
        let innerR = outerR * innerRadiusRatio
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addEllipse(in: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))
        p.addEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
        return p
    }
}

private struct CenterWheelChipButton: View {
    let spec: RealWorldChipActionSpec
    let size: CGFloat

    var body: some View {
        let isAllIn = spec.actionKind == .allIn
        let palette = preActionCasinoChipPalette(chipColor: spec.chipColor, isArmed: isAllIn)
        let titleColor = isAllIn ? Color(hex: 0xFFE599) : PokerColors.gold

        ZStack {
            Canvas { context, canvasSize in
                let cx = canvasSize.width / 2
                let cy = canvasSize.height / 2
                let r = min(canvasSize.width, canvasSize.height) / 2
                drawCasinoChipDisc(
                    in: &context,
                    center: CGPoint(x: cx, y: cy),
                    radius: r,
                    chipColor: spec.chipColor,
                    innerRadiusRatio: 0.68,
                    medallionColors: palette.medallionColors,
                    isHighlighted: isAllIn
                )
            }

            VStack(spacing: 1) {
                Text("↑ \(spec.title.uppercased())")
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(spec.amountLabel)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 8)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

private struct PreActionCasinoChipView: View {
    let chipSize: CGFloat
    let spec: RealWorldChipActionSpec
    let isArmed: Bool
    let enabled: Bool
    let coordinateSpaceName: String
    let onCenterDragMove: (_ dx: CGFloat, _ dy: CGFloat, _ isMoving: Bool) -> Void
    let onCenterDragEnd: (_ dx: CGFloat, _ dy: CGFloat, _ velX: CGFloat, _ upwardVelocityPxPerSec: CGFloat, _ wasQuickTap: Bool) -> Void
    var canShuffleHeroStack: Bool = false
    var onShuffleHoldChanged: (Bool) -> Void = { _ in }

    @State private var isDragging: Bool = false
    @State private var downDate: Date = Date()
    @State private var maxTravel: CGFloat = 0
    @State private var centerMoving: Bool = false
    @State private var centerScale: CGFloat = 1.0
    @State private var canShuffleState: Bool = false
    @State private var holdShuffleTriggered: Bool = false
    @State private var holdShuffleTask: Task<Void, Never>? = nil

    private let quickTapSlop: CGFloat = 14

    var body: some View {
        let isAllIn = spec.actionKind == .allIn
        let eyebrowText: String = {
            if isArmed && isAllIn { return "✓ ALL-IN" }
            if isArmed { return "✓ AUTO CALL" }
            if isAllIn { return "↑ AUTO ALL-IN" }
            return "↑ AUTO CALL"
        }()
        let eyebrowColor: Color = {
            if isArmed { return Color(hex: 0xFFE599) }
            if isAllIn { return Color(hex: 0xFFD6D9) }
            return PokerColors.gold
        }()

        ZStack {
            Canvas { context, size in
                let cx = size.width / 2
                let cy = size.height / 2
                let r = min(size.width, size.height) / 2
                let palette = preActionCasinoChipPalette(chipColor: spec.chipColor, isArmed: isArmed)
                drawCasinoChipDisc(
                    in: &context,
                    center: CGPoint(x: cx, y: cy),
                    radius: r,
                    chipColor: spec.chipColor,
                    innerRadiusRatio: 0.62,
                    medallionColors: palette.medallionColors,
                    isHighlighted: isArmed
                )
            }

            VStack(spacing: 1) {
                Text(eyebrowText)
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(eyebrowColor)
                    .lineLimit(1)
                    .fixedSize()
                Text(spec.amountLabel)
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 10)
        }
        .frame(width: chipSize, height: chipSize)
        .scaleEffect(centerScale)
        .clipShape(Circle())
        .shadow(color: Color.black.opacity(0.62), radius: 10, x: 0, y: 5)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinateSpaceName))
                .onChanged { value in
                    guard enabled else { return }
                    if !isDragging {
                        isDragging = true
                        downDate = value.time
                        maxTravel = 0
                        centerMoving = false
                        holdShuffleTriggered = false
                        holdShuffleTask?.cancel()
                        holdShuffleTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: UInt64(WHEEL_HOLD_SHUFFLE_MS) * 1_000_000)
                            guard !Task.isCancelled else { return }
                            if shouldTriggerWheelHoldShuffle(
                                holdDurationMs: WHEEL_HOLD_SHUFFLE_MS,
                                maxTravelPx: maxTravel,
                                slopPx: quickTapSlop,
                                isMoving: centerMoving,
                                canShuffle: canShuffleState
                            ) {
                                holdShuffleTriggered = true
                                onShuffleHoldChanged(true)
                            }
                        }
                        withAnimation(.easeOut(duration: 0.055)) {
                            centerScale = 0.93
                        }
                    }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let dist = hypot(dx, dy)
                    maxTravel = max(maxTravel, dist)
                    if !holdShuffleTriggered {
                        if !centerMoving && dist > quickTapSlop {
                            centerMoving = true
                            holdShuffleTask?.cancel()
                            holdShuffleTask = nil
                        }
                        if centerMoving {
                            onCenterDragMove(dx, dy, true)
                        }
                    }
                }
                .onEnded { value in
                    guard isDragging else { return }
                    isDragging = false
                    holdShuffleTask?.cancel()
                    holdShuffleTask = nil
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                        centerScale = 1.0
                    }
                    if holdShuffleTriggered {
                        holdShuffleTriggered = false
                        onShuffleHoldChanged(false)
                        return
                    }
                    let durationMs = max(0, Int64(value.time.timeIntervalSince(downDate) * 1000.0))
                    let wasQuickTap = isQuickTap(
                        durationMs: durationMs,
                        maxTravelPx: Float(maxTravel),
                        maxTravelThresholdPx: Float(quickTapSlop)
                    )
                    let upwardVel = -value.velocity.height
                    onCenterDragEnd(value.translation.width, value.translation.height, value.velocity.width, upwardVel, wasQuickTap)
                }
        )
        .onAppear { canShuffleState = canShuffleHeroStack }
        .onChange(of: canShuffleHeroStack) { _, val in canShuffleState = val }
        .onDisappear {
            holdShuffleTask?.cancel()
            holdShuffleTask = nil
            if holdShuffleTriggered {
                holdShuffleTriggered = false
                onShuffleHoldChanged(false)
            }
        }
    }
}

func isPreActionOptionSelected(
    option: PreActionOption,
    viewerPreAction: PreActionKind,
    viewerPreActionAmount: Int64,
    currentBet: Int64,
    allowCheckOrFoldAlias: Bool = true
) -> Bool {
    switch option.kind {
    case .call:
        return viewerPreAction == .call && viewerPreActionAmount >= currentBet
    case .fold:
        return viewerPreAction == .fold || (allowCheckOrFoldAlias && viewerPreAction == .checkOrFold)
    default:
        return viewerPreAction == option.kind
    }
}

private struct QueuedPreActionPillView: View {
    let viewerPreAction: PreActionKind
    let viewerPreActionAmount: Int64
    let bigBlind: Int64
    let displayInBigBlinds: Bool
    let onCancel: () -> Void

    private var labelText: String {
        switch viewerPreAction {
        case .none:
            return ""
        case .checkOrFold:
            return "AUTO: CHECK / FOLD"
        case .check:
            return "AUTO: CHECK"
        case .fold:
            return "AUTO: FOLD"
        case .call:
            let amt = formatChipAmount(chips: viewerPreActionAmount, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds)
            return "AUTO: CALL \(amt)"
        case .callAny:
            return "AUTO: CALL ANY"
        }
    }

    var body: some View {
        Button(action: onCancel) {
            HStack(spacing: 6) {
                Text(labelText)
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(PokerColors.gold)
                Text("✕")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(PokerColors.textMuted)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Color(hex: 0x0B291E).opacity(0.92), in: Capsule())
            .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1.2))
        }
    }
}

struct RealWorldTier2Geometry: Equatable {
    let wheelSize: CGFloat
    let restingWheelX: CGFloat
    let restingWheelY: CGFloat
    let minWheelX: CGFloat
    let maxWheelX: CGFloat
    let minWheelY: CGFloat
    let maxWheelY: CGFloat
    let cardsCenterX: CGFloat
    let cardsCenterY: CGFloat
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let cardSpacing: CGFloat
    let totalCardsWidth: CGFloat
}

func computeRealWorldTier2Geometry(
    totalWidth: CGFloat,
    tier2Height: CGFloat,
    tier2TopY: CGFloat,
    tier2BottomY: CGFloat,
    normX: Float,
    normY: Float,
    cardCount: Int,
    wheelActive: Bool,
    avoidWheelOverlap: Bool = false,
    reserveChipStackSpace: Bool = true,
    targetCardSize: (width: Float, height: Float)
) -> RealWorldTier2Geometry {
    _ = avoidWheelOverlap
    _ = normY
    _ = targetCardSize
    let safeW = max(240, totalWidth)
    let safeTier2H = max(64, tier2Height)
    let safeCards = min(5, max(1, cardCount))
    let isTwoCard = safeCards <= 2
    let isFivePlusCard = safeCards >= 5

    let padX: CGFloat = 8
    let padTop: CGFloat = 4
    let padBottom: CGFloat = safeTier2H >= 185 ? 24 : 4
    let maxCap: CGFloat = isFivePlusCard ? 154 : (isTwoCard ? 166 : 160)
    let widthRatio: CGFloat = isFivePlusCard ? 0.39 : (isTwoCard ? 0.42 : 0.41)
    let verticalReserve: CGFloat = safeTier2H >= 185 ? 28 : 8
    let rawWheelSize = min(maxCap, min(max(72, safeTier2H - verticalReserve), safeW * widthRatio))
    let wheelSize = min(maxCap, max(72, rawWheelSize))

    let minWheelX = padX
    let maxWheelX = max(minWheelX, safeW - wheelSize - padX)
    let minWheelY = min(tier2TopY + padTop, tier2BottomY - wheelSize - padBottom)
    let maxWheelY = max(minWheelY, tier2BottomY - wheelSize - padBottom)

    let snapped = snapWheelDockSide(normX)
    let restingWheelX = snapped.x >= 0.5 ? maxWheelX : minWheelX
    let restingWheelY = maxWheelY

    let aspect: CGFloat = isTwoCard ? 0.72 : (isFivePlusCard ? 0.62 : 0.66)
    let chipZoneH = computeHeroChipStackZoneHeightDp(playHeightDp: safeTier2H, reserveChipStackSpace: reserveChipStackSpace)
    let chipGap: CGFloat = chipZoneH > 0 ? 6 : 0
    let cardZoneTop = chipZoneH + chipGap
    let cardZoneBottom = safeTier2H - 8
    let cardZoneH = max(46, cardZoneBottom - cardZoneTop)
    let cardsCenterY = chipZoneH > 0 ? (cardZoneTop + cardZoneBottom) / 2 : safeTier2H / 2

    if !wheelActive {
        let maxCapH: CGFloat = isTwoCard ? 128 : (isFivePlusCard ? 108 : 116)
        let maxCardH = max(44, min(cardZoneH - 6, maxCapH))
        let cardSpacing: CGFloat = isTwoCard ? -4 : (isFivePlusCard ? 2 : 4)
        let fanSlack: CGFloat = 12
        let availableW = max(80, safeW - 20 - fanSlack)
        let maxWByZone = (availableW - CGFloat(safeCards - 1) * cardSpacing) / CGFloat(safeCards)
        let maxWByH = maxCardH * aspect
        let cardW = max(isTwoCard ? 42 : (isFivePlusCard ? 30 : 34), min(maxWByH, maxWByZone))
        let cardH = min(maxCardH, cardW / aspect)
        let totalW = CGFloat(safeCards) * cardW + CGFloat(safeCards - 1) * cardSpacing + fanSlack

        return RealWorldTier2Geometry(
            wheelSize: wheelSize,
            restingWheelX: restingWheelX,
            restingWheelY: restingWheelY,
            minWheelX: minWheelX,
            maxWheelX: maxWheelX,
            minWheelY: minWheelY,
            maxWheelY: maxWheelY,
            cardsCenterX: safeW / 2,
            cardsCenterY: cardsCenterY,
            cardWidth: cardW,
            cardHeight: cardH,
            cardSpacing: cardSpacing,
            totalCardsWidth: totalW
        )
    }

    let edgePad: CGFloat = 8
    let wheelGap: CGFloat = 8
    let wheelRight = restingWheelX + wheelSize
    let leftZoneLeft = edgePad
    let leftZoneRight = restingWheelX - wheelGap
    let leftFreeW = max(0, leftZoneRight - leftZoneLeft)
    let rightZoneLeft = wheelRight + wheelGap
    let rightZoneRight = safeW - edgePad
    let rightFreeW = max(0, rightZoneRight - rightZoneLeft)

    let useRightZone = rightFreeW >= leftFreeW
    let zoneLeft = useRightZone ? rightZoneLeft : leftZoneLeft
    let zoneRight = useRightZone ? rightZoneRight : leftZoneRight
    let zoneW = max(60, zoneRight - zoneLeft)

    let maxCapH: CGFloat = isTwoCard ? 122 : (isFivePlusCard ? 104 : 110)
    let maxCardH = max(44, min(cardZoneH - 4, maxCapH))

    let fanSlack: CGFloat = isTwoCard ? 8 : 4
    let usableW = max(56, zoneW - fanSlack)
    let idealSpacing: CGFloat = isTwoCard ? -6 : (isFivePlusCard ? 0 : 2)
    let maxOverlapFrac: CGFloat = isTwoCard ? 0.14 : (isFivePlusCard ? 0.42 : 0.36)
    let minCardW: CGFloat = isTwoCard ? 38 : (isFivePlusCard ? 28 : 32)
    let effectiveFactor: CGFloat = 1 + CGFloat(safeCards - 1) * (1 - maxOverlapFrac)

    let cardW = max(minCardW, min(maxCardH * aspect, usableW / effectiveFactor))
    let cardH = min(maxCardH, cardW / aspect)

    let spacing: CGFloat
    if safeCards == 1 {
        spacing = 0
    } else if CGFloat(safeCards) * cardW + CGFloat(safeCards - 1) * idealSpacing <= usableW {
        spacing = idealSpacing
    } else {
        let computed = (usableW - CGFloat(safeCards) * cardW) / CGFloat(safeCards - 1)
        let maxNeg = isFivePlusCard ? -cardW * 0.68 : -cardW * 0.65
        spacing = min(idealSpacing, max(maxNeg, computed))
    }

    let totalW = CGFloat(safeCards) * cardW + CGFloat(safeCards - 1) * spacing + fanSlack
    let rawCenter = (zoneLeft + zoneRight) / 2
    let cardsCenterX: CGFloat
    if zoneRight - zoneLeft >= totalW {
        cardsCenterX = min(zoneRight - totalW / 2, max(zoneLeft + totalW / 2, rawCenter))
    } else {
        cardsCenterX = rawCenter
    }

    return RealWorldTier2Geometry(
        wheelSize: wheelSize,
        restingWheelX: restingWheelX,
        restingWheelY: restingWheelY,
        minWheelX: minWheelX,
        maxWheelX: maxWheelX,
        minWheelY: minWheelY,
        maxWheelY: maxWheelY,
        cardsCenterX: cardsCenterX,
        cardsCenterY: cardsCenterY,
        cardWidth: cardW,
        cardHeight: cardH,
        cardSpacing: spacing,
        totalCardsWidth: totalW
    )
}

// MARK: - Exact Custom Bet Keypad Sheet

private struct InFeltCasinoNumpadView: View {
    let initialAmount: Int64
    let minRaise: Int64
    let maxTotal: Int64
    let potRaiseAmount: Int64
    let currentBet: Int64
    let potTotal: Int64
    let playerStreetBet: Int64
    let bigBlind: Int64
    var smallBlind: Int64 = 0
    let street: Street
    let isPlo4: Bool
    let displayInBigBlinds: Bool
    var maxStackTotal: Int64? = nil
    let onDismiss: () -> Void
    let onApply: (Int64) -> Void
    let onCommitBet: (Int64) -> Void

    @State private var bbMode: Bool = false
    @State private var inputText: String = ""

    var body: some View {
        let effectiveMaxStack = maxStackTotal ?? maxTotal
        let safeBb = max(1, bigBlind)
        let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
        let parsedChips: Int64? = {
            let t = inputText.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { return nil }
            if bbMode {
                return Double(t).map { Int64(($0 * Double(safeBb)).rounded()) }
            }
            return Int64(t)
        }()
        let rawVal = min(maxTotal, max(minRaise, parsedChips ?? initialAmount))
        let previewAmt = (rawVal >= maxTotal) ? maxTotal : min(maxTotal, max(minRaise, roundToChipUnit(rawVal, chipUnit: chipUnit)))
        let liveBadge = formatLiveSizingBadge(
            amount: previewAmt,
            currentBet: currentBet,
            potTotal: potTotal,
            playerStreetBet: playerStreetBet,
            bigBlind: safeBb,
            street: street,
            maxTotal: maxTotal,
            isPlo4: isPlo4,
            maxStackTotal: effectiveMaxStack
        )
        let isAllIn = previewAmt >= effectiveMaxStack
        let commitLabel: String = {
            if isAllIn { return "↑ ALL-IN" }
            let amt = formatChipAmount(chips: previewAmt, bigBlind: safeBb, displayInBigBlinds: displayInBigBlinds)
            return currentBet > 0 ? "↑ Raise \(amt)" : "↑ Bet \(amt)"
        }()

        VStack(spacing: 5) {
            HStack(spacing: 6) {
                HStack {
                    Text(
                        inputText.isEmpty
                            ? formatChipAmount(chips: previewAmt, bigBlind: safeBb, displayInBigBlinds: bbMode)
                            : (bbMode ? "\(inputText) BB" : inputText)
                    )
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(inputText.isEmpty ? PokerColors.textMuted : Color.white)
                    .lineLimit(1)
                    Spacer()
                    Text(liveBadge)
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(PokerColors.gold)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(hex: 0x07130E), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                )

                Button {
                    bbMode.toggle()
                    inputText = ""
                } label: {
                    Text(bbMode ? "BB" : "Chips")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0x163126), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onDismiss) {
                    Text("✕")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PokerColors.textMuted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0x163126), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                VStack(spacing: 4) {
                    let firstShortcut = isPlo4 ? "½ Pot" : "Min"
                    let secondShortcut = (isPlo4 && maxTotal >= effectiveMaxStack) ? "All" : "Pot"
                    let rows: [[String]] = [
                        ["1", "2", "3", "4", "5"],
                        ["6", "7", "8", "9", "0"],
                        ["C", bbMode ? "." : "00", "⌫", firstShortcut, secondShortcut],
                    ]
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(row, id: \.self) { key in
                                let isShortcut = (key == "Min" || key == "Pot" || key == "½ Pot" || key == "All")
                                Button {
                                    handleKey(key, safeBb: safeBb)
                                } label: {
                                    Text(key)
                                        .font(.system(size: isShortcut ? 11.5 : 14, weight: isShortcut ? .heavy : .bold))
                                        .foregroundStyle(isShortcut ? PokerColors.gold : Color.white)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(
                                            isShortcut ? Color(hex: 0x17362A) : Color(hex: 0x10241C),
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(
                                                    isShortcut ? PokerColors.gold.opacity(0.45) : Color.white.opacity(0.10),
                                                    lineWidth: 0.8
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1.65)

                VStack(spacing: 5) {
                    Button {
                        onApply(previewAmt)
                    } label: {
                        Text("Set Wheel")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(PokerColors.gold)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(hex: 0x163126), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        onCommitBet(previewAmt)
                    } label: {
                        Text(commitLabel)
                            .font(.system(size: 12.5, weight: .black))
                            .foregroundStyle(Color(hex: 0x1A1304))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 98)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: 0x0B1C15).opacity(0.96))
        .overlay(Rectangle().strokeBorder(PokerColors.gold.opacity(0.40), lineWidth: 1))
        .onAppear {
            bbMode = displayInBigBlinds
            inputText = ""
        }
    }

    private func handleKey(_ key: String, safeBb: Int64) {
        switch key {
        case "C":
            inputText = ""
        case "⌫":
            if !inputText.isEmpty { inputText.removeLast() }
        case ".":
            if bbMode && !inputText.contains(".") && inputText.count < 7 {
                inputText = inputText.isEmpty ? "0." : "\(inputText)."
            }
        case "Min":
            inputText = bbMode
                ? String(format: "%.1f", Double(minRaise) / Double(safeBb)).replacingOccurrences(of: ".0", with: "")
                : String(minRaise)
        case "½ Pot":
            let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
            let potUnit = max(safeBb, potRaiseAmount - currentBet)
            let target = min(maxTotal, max(minRaise, roundToChipUnit(currentBet + potUnit / 2, chipUnit: chipUnit)))
            inputText = bbMode
                ? String(format: "%.1f", Double(target) / Double(safeBb)).replacingOccurrences(of: ".0", with: "")
                : String(target)
        case "Pot", "All":
            let target = (key == "All") ? max(minRaise, maxTotal) : min(maxTotal, max(minRaise, potRaiseAmount))
            inputText = bbMode
                ? String(format: "%.1f", Double(target) / Double(safeBb)).replacingOccurrences(of: ".0", with: "")
                : String(target)
        case "00":
            if inputText.count < 7 {
                inputText = inputText == "0" ? "0" : "\(inputText)00"
            }
        default:
            if inputText.count < 8 {
                inputText = (inputText == "0") ? key : "\(inputText)\(key)"
            }
        }
    }
}

private struct CustomBetKeypadSheet: View {
    let initialAmount: Int64
    let minRaise: Int64
    let maxTotal: Int64
    let potRaiseAmount: Int64
    let currentBet: Int64
    let potTotal: Int64
    let playerStreetBet: Int64
    let bigBlind: Int64
    var smallBlind: Int64 = 0
    let street: Street
    let isPlo4: Bool
    let displayInBigBlinds: Bool
    let onApply: (Int64) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var inputText: String = ""
    @State private var bbMode: Bool = false

    private var parsedChips: Int64? {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if bbMode {
            guard let bbVal = Double(trimmed), bbVal.isFinite else { return nil }
            return Int64((bbVal * Double(max(1, bigBlind))).rounded())
        } else {
            return Int64(trimmed)
        }
    }

    private var clampedPreview: Int64 {
        let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: max(1, bigBlind))
        let rawClamped = min(maxTotal, max(minRaise, parsedChips ?? initialAmount))
        if rawClamped >= maxTotal { return maxTotal }
        return min(maxTotal, max(minRaise, roundToChipUnit(rawClamped, chipUnit: chipUnit)))
    }

    private var liveBadge: String {
        formatLiveSizingBadge(
            amount: clampedPreview,
            currentBet: currentBet,
            potTotal: potTotal,
            playerStreetBet: playerStreetBet,
            bigBlind: bigBlind,
            street: street,
            maxTotal: maxTotal,
            isPlo4: isPlo4
        )
    }

    private var quickOverbets: [RadialPresetWedge] {
        buildOverbetPresetWedges(
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaiseAmount,
            currentBet: currentBet,
            bigBlind: bigBlind,
            isPlo4: isPlo4,
            smallBlind: smallBlind
        )
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Custom Bet Size")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                Spacer()
                Button {
                    bbMode.toggle()
                    if bbMode {
                        let bb = Double(clampedPreview) / Double(max(1, bigBlind))
                        inputText = bb.truncatingRemainder(dividingBy: 1) == 0
                            ? String(Int64(bb))
                            : String(format: "%.1f", bb)
                    } else {
                        inputText = String(clampedPreview)
                    }
                } label: {
                    Text(bbMode ? "BB" : "Chips")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color(hex: 0x163126)))
                        .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                TextField(bbMode ? "Amount in BB" : "Exact chips", text: $inputText)
                    .keyboardType(bbMode ? .decimalPad : .numberPad)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x0B1813)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1.2))
                Text(liveBadge)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(PokerColors.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x163126)))
            }

            HStack {
                Text("Min: \(formatChipAmount(chips: minRaise, bigBlind: bigBlind, displayInBigBlinds: bbMode))")
                Spacer()
                Text("Max: \(formatChipAmount(chips: maxTotal, bigBlind: bigBlind, displayInBigBlinds: bbMode))")
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(PokerColors.textMuted)

            if !quickOverbets.isEmpty {
                HStack(spacing: 8) {
                    ForEach(quickOverbets, id: \.label) { w in
                        Button {
                            onApply(w.amount)
                        } label: {
                            Text(w.label)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x142C22)))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PokerColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x14241E)))
                }
                .buttonStyle(.plain)

                Button {
                    onApply(clampedPreview)
                } label: {
                    Text("Set \(formatChipAmount(chips: clampedPreview, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds))")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Color(hex: 0x1A1304))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(PokerColors.gold))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(hex: 0x0E1F18))
        .onAppear {
            bbMode = displayInBigBlinds
            if bbMode {
                let bb = Double(initialAmount) / Double(max(1, bigBlind))
                inputText = bb.truncatingRemainder(dividingBy: 1) == 0
                    ? String(Int64(bb))
                    : String(format: "%.1f", bb)
            } else {
                inputText = String(initialAmount)
            }
        }
    }
}

private extension RealWorldSplitTableLayout {
    var screenCaptureCardMaskOverlay: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(hex: 0x0A1C15).opacity(0.96))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
            )
            .overlay(
                VStack(spacing: 3) {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                    Text("Hidden")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(PokerColors.textPrimary)
                }
            )
            .contentShape(Rectangle())
            .accessibilityLabel("Hole cards hidden during screen recording")
    }

    @ViewBuilder
    func tier2CardZone(
        hero: SeatView?,
        tier2TopY: CGFloat,
        tier2BottomY: CGFloat,
        cardCount: Int,
        wheelActive: Bool,
        avoidWheelOverlap: Bool,
        reserveChipStackSpace: Bool,
        targetCardSize: (width: Float, height: Float),
        heroAlreadyShown: Bool,
        heroMucked: Bool,
        enabled: Bool,
        preActionActive: Bool,
        toCall: Int64,
        canDoubleTapCheck: Bool,
        showMuckPending: Bool,
        alreadyShownMask: Int,
        hasPrompt: Bool,
        hasQueuedPreAction: Bool,
        showRebuyCta: Bool
    ) -> some View {
        GeometryReader { playGeo in
            let playW = playGeo.size.width
            let playH = playGeo.size.height
            let isTwoCard = (hero?.holeCards.count ?? 2) <= 2
            let playCardGeo = computeRealWorldTier2Geometry(
                totalWidth: playW,
                tier2Height: playH,
                tier2TopY: tier2TopY,
                tier2BottomY: tier2BottomY,
                normX: displayPrefs.radialWheelPosX,
                normY: displayPrefs.radialWheelPosY,
                cardCount: cardCount,
                wheelActive: wheelActive,
                avoidWheelOverlap: avoidWheelOverlap,
                reserveChipStackSpace: reserveChipStackSpace,
                targetCardSize: targetCardSize
            )

            ZStack(alignment: .topLeading) {
                if let hero, !hero.holeCards.isEmpty {
                    let heroWinningCards: Set<Int> = (state.winningSeatIndices.contains(hero.seat) && !state.winningCardsAll.isEmpty)
                        ? state.winningCardsAll
                        : []
                    let visibility = resolveHeroShowdownCardVisibility(
                        hideByDefaultPref: (state.street == .showdown || (state.isAllInRunout && hero.status != .folded)) ? false : displayPrefs.hideHoleCardsByDefault,
                        heroAlreadyShown: heroAlreadyShown,
                        showMuckChoice: state.showMuckChoice,
                        decidedThisHand: state.street == .showdown && state.showMuckDecidedHandId == state.handId,
                        hasWinningCombo: !heroWinningCards.isEmpty,
                        showMuckCustomMask: state.showMuckCustomMask,
                        userHideHoleCardsPref: displayPrefs.hideHoleCardsByDefault,
                        isRabbitHuntRevealed: !state.rabbitHuntCards.isEmpty
                    )
                    let canDragToFold = canHeroDragToFold(
                        isHeroTurn: state.isHeroTurn,
                        isFolded: hero.status == .folded,
                        isAllIn: hero.status == .allIn,
                        isSittingOut: hero.status == .sittingOut,
                        isPending: !enabled
                    ) || preActionActive
                    let heroHandStrength: String? = (!maskHoleCardsForScreenCapture && displayPrefs.showHandStrength && !hero.holeCards.isEmpty && hero.status != .folded && !heroMucked)
                        ? PokerHandEvaluator.evaluateLabel(
                            holeCards: hero.holeCards,
                            boardA: state.boardA,
                            boardB: state.boardB,
                            variant: state.variant,
                            isDoubleBoard: state.isDoubleBoard
                        )
                        : nil

                    PeekableHoleCardTrayView(
                        cards: hero.holeCards,
                        handId: state.handId,
                        hideByDefault: maskHoleCardsForScreenCapture || visibility.hideByDefault,
                        dimmed: heroMucked,
                        fourColorDeck: displayPrefs.fourColorDeck,
                        hapticsEnabled: displayPrefs.hapticsEnabled,
                        soundEnabled: displayPrefs.soundEffectsEnabled,
                        feedback: feedback,
                        canDragToFold: canDragToFold,
                        onFoldByMuck: {
                            if state.isHeroTurn {
                                onAction(.fold, 0)
                            } else if preActionActive {
                                let targetKind: PreActionKind = (toCall == 0) ? .checkOrFold : .fold
                                let nextKind: PreActionKind = (state.viewerPreAction == targetKind) ? .none : targetKind
                                onSetPreAction(nextKind, 0)
                            }
                        },
                        onFoldByMuckKinematics: { kin in
                            if state.isHeroTurn {
                                onHeroFoldKinematics(kin)
                            }
                        },
                        canDoubleTapCheck: canDoubleTapCheck,
                        onDoubleTapCheck: {
                            triggerDoubleTapCheck(at: nil, canDoubleTapCheck: canDoubleTapCheck)
                        },
                        highlightedCards: heroWinningCards,
                        forcedRevealedIndices: maskHoleCardsForScreenCapture ? [] : visibility.shownIndices,
                        cardWidth: playCardGeo.cardWidth,
                        cardHeight: playCardGeo.cardHeight,
                        cardSpacing: playCardGeo.cardSpacing,
                        fanAngleDeg: isTwoCard ? 4.0 : 0.0,
                        showPeekHint: false,
                        showFoldCue: false,
                        handStrengthLabel: heroHandStrength,
                        selectableForShow: showMuckPending,
                        selectedShowMask: selectedShowMask,
                        alreadyShownMask: alreadyShownMask,
                        onToggleShowCardIndex: { idx in
                            selectedShowMask ^= (1 << idx)
                        },
                        onCardInteractionChanged: { progress, isFolding in
                            cardPeekProgress = progress
                            cardFoldDragging = isFolding
                        }
                    )
                    .overlay {
                        if maskHoleCardsForScreenCapture {
                            screenCaptureCardMaskOverlay
                        }
                    }
                    .accessibilityIdentifier("hole_cards_tray")
                    .opacity(showRebuyCta ? 0.42 : 1.0)
                    .position(x: playCardGeo.cardsCenterX, y: playCardGeo.cardsCenterY)
                    .animation(.easeInOut(duration: 0.18), value: playCardGeo)
                    .animation(.easeInOut(duration: 0.18), value: hasPrompt || hasQueuedPreAction)
                }
                if showRebuyCta {
                    Button(action: onOpenTopUp) {
                        Text(rebuyCtaLabel)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(PokerColors.gold, in: Capsule())
                            .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                    }
                    .accessibilityIdentifier("cash_rebuy_cta")
                    .position(x: playW / 2, y: playH / 2)
                    .zIndex(12)
                }
            }
            .frame(width: playW, height: playH, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zIndex(1)
    }

    @ViewBuilder
    func wheelSectionOverlay(
        spec: RealWorldChipActionSpec,
        wedges: [RadialPresetWedge],
        arcLandmarks: [ArcLandmark],
        liveSizingBadge: String,
        toCall: Int64,
        minRaise: Int64,
        maxTotal: Int64,
        potRaiseAmount: Int64,
        clampedSelected: Int64,
        bbStep: Int64,
        isPlo4: Bool,
        canRaise: Bool,
        enabled: Bool,
        preActionActive: Bool,
        hasOverbetBank: Bool,
        wheelSize: CGFloat,
        minWheelX: CGFloat,
        maxWheelX: CGFloat,
        minWheelY: CGFloat,
        maxWheelY: CGFloat,
        restingWheelX: CGFloat,
        restingWheelY: CGFloat,
        totalWidth: CGFloat,
        totalHeight: CGFloat,
        dividerY: CGFloat,
        stackPlacement: HeroChipStackPlacement,
        canShuffleHeroStack: Bool
    ) -> some View {
        let wheelFadeAlpha = CGFloat(
            computeWheelFadeAlpha(
                peekProgress: Float(cardPeekProgress),
                isFolding: cardFoldDragging
            )
        )
        let isCompactPreAction = isPreActionCompactChipMode(
            isHeroTurn: state.isHeroTurn,
            preActionActive: preActionActive,
            toCall: toCall
        )
        let isAutoCallArmed = state.viewerPreAction == .call && state.viewerPreActionAmount >= state.currentBet
        let compactChipSize = CGFloat(computePreActionChipSizeDp(wheelSizeDp: Float(wheelSize)))
        let sliderFraction: Float = (canRaise && maxTotal > minRaise && raiseMode)
            ? computeArcFractionFromAmount(
                amount: clampedSelected,
                minRaise: minRaise,
                maxTotal: maxTotal,
                potRaiseAmount: potRaiseAmount,
                currentBet: state.currentBet,
                bigBlind: bbStep,
                isPlo4: isPlo4
            )
            : 0

        ZStack {
            if state.isHeroTurn {
                RadialBettingWheelView(
                    wheelSize: wheelSize,
                    spec: spec,
                    wedges: wedges,
                    raiseMode: raiseMode,
                    selectedAmount: clampedSelected,
                    selectedWedgeIndex: selectedWedgeIndex,
                    canRaise: canRaise && state.isHeroTurn,
                    sliderFraction: sliderFraction,
                    landmarks: arcLandmarks,
                    dialSensitivity: displayPrefs.wheelDialSensitivity,
                    enabled: enabled && wheelFadeAlpha > 0.5,
                    hapticsEnabled: displayPrefs.hapticsEnabled,
                    feedback: feedback,
                    coordinateSpaceName: "RealWorldSplitSpace",
                    onArcDragStateChange: { dragging in
                        isScrubbingArc = dragging
                    },
                    onRotaryStep: { curAmount, curRaiseMode, dir, angularSpeed, softStopConsumed in
                        guard canRaise else {
                            return RotaryStepResult(amount: curAmount, raiseMode: curRaiseMode)
                        }
                        let res = computeRotaryWheelStep(
                            currentAmount: curAmount,
                            direction: dir,
                            angularSpeedDegPerSec: angularSpeed,
                            sensitivity: displayPrefs.wheelDialSensitivity,
                            minRaise: minRaise,
                            maxTotal: maxTotal,
                            potRaiseAmount: potRaiseAmount,
                            currentBet: state.currentBet,
                            bigBlind: bbStep,
                            smallBlind: state.smallBlind,
                            isPlo4: isPlo4,
                            toCall: toCall,
                            raiseMode: curRaiseMode,
                            softStopConsumed: softStopConsumed
                        )
                        selectedWedgeIndex = nil
                        raiseMode = res.raiseMode
                        hasActivelySizedBet = res.raiseMode
                        if res.raiseMode {
                            sliderValue = Double(res.amount)
                        }
                        return res
                    },
                    onSliderFractionChange: { frac in
                        if canRaise && maxTotal > minRaise {
                            raiseMode = true
                            hasActivelySizedBet = true
                            selectedWedgeIndex = nil
                            let amount = computeArcAmountFromFraction(
                                fraction: frac,
                                minRaise: minRaise,
                                maxTotal: maxTotal,
                                potRaiseAmount: potRaiseAmount,
                                currentBet: state.currentBet,
                                bigBlind: bbStep,
                                isPlo4: isPlo4,
                                street: state.street,
                                smallBlind: state.smallBlind
                            )
                            sliderValue = Double(min(maxTotal, max(minRaise, amount)))
                        }
                    },
                    onStepDown: {
                        selectedWedgeIndex = nil
                        if toCall > 0 && (!raiseMode || clampedSelected <= minRaise) {
                            raiseMode = false
                            hasActivelySizedBet = false
                        } else if canRaise {
                            raiseMode = true
                            hasActivelySizedBet = true
                            let next = computeAdaptiveStepAmount(
                                currentAmount: clampedSelected,
                                direction: -1,
                                minRaise: minRaise,
                                maxTotal: maxTotal,
                                potRaiseAmount: potRaiseAmount,
                                currentBet: state.currentBet,
                                bigBlind: bbStep,
                                isPlo4: isPlo4,
                                smallBlind: state.smallBlind
                            )
                            sliderValue = Double(next)
                        }
                        feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                    },
                    onStepUp: {
                        if canRaise {
                            selectedWedgeIndex = nil
                            hasActivelySizedBet = true
                            if !raiseMode {
                                raiseMode = true
                                sliderValue = Double(minRaise)
                            } else {
                                let next = computeAdaptiveStepAmount(
                                    currentAmount: clampedSelected,
                                    direction: 1,
                                    minRaise: minRaise,
                                    maxTotal: maxTotal,
                                    potRaiseAmount: potRaiseAmount,
                                    currentBet: state.currentBet,
                                    bigBlind: bbStep,
                                    isPlo4: isPlo4,
                                    smallBlind: state.smallBlind
                                )
                                sliderValue = Double(next)
                            }
                            feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                        }
                    },
                    onSelectWedge: { idx, wedge in
                        if wedge.isCall {
                            raiseMode = false
                            hasActivelySizedBet = false
                            selectedWedgeIndex = nil
                        } else if canRaise {
                            raiseMode = true
                            hasActivelySizedBet = true
                            selectedWedgeIndex = idx
                            sliderValue = Double(min(maxTotal, max(minRaise, wedge.amount)))
                        }
                        feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                    },
                    onCenterDragMove: { dx, dy, isMoving in
                        handleCenterDragMove(
                            spec: spec,
                            dx: dx,
                            dy: dy,
                            isMoving: isMoving,
                            isCompactPreAction: isCompactPreAction,
                            isAutoCallArmed: isAutoCallArmed,
                            minWheelX: minWheelX,
                            maxWheelX: maxWheelX,
                            maxWheelY: maxWheelY,
                            restingWheelX: restingWheelX,
                            restingWheelY: restingWheelY,
                            wheelSize: wheelSize,
                            dividerY: dividerY
                        )
                    },
                    onCenterDragEnd: { dx, dy, velX, upwardVel, wasQuickTap in
                        handleCenterDragEnd(
                            spec: spec,
                            dx: dx,
                            dy: dy,
                            velX: velX,
                            upwardVel: upwardVel,
                            wasQuickTap: wasQuickTap,
                            preActionActive: preActionActive,
                            toCall: toCall,
                            minWheelX: minWheelX,
                            maxWheelX: maxWheelX,
                            minWheelY: minWheelY,
                            maxWheelY: maxWheelY,
                            restingWheelX: restingWheelX,
                            restingWheelY: restingWheelY,
                            wheelSize: wheelSize,
                            dividerY: dividerY,
                            stackPlacement: stackPlacement,
                            totalWidth: totalWidth
                        )
                    },
                    canShuffleHeroStack: canShuffleHeroStack,
                    onShuffleHoldChanged: { externalShuffleHeld = $0 }
                )
                .accessibilityIdentifier("action_bet_raise")
                .accessibilityHint("Drag up to fold, tap to check or call, or rotate to size a bet or raise")
                .transition(.opacity.combined(with: .scale(scale: 0.56)))
            } else if isCompactPreAction {
                PreActionCasinoChipView(
                    chipSize: compactChipSize,
                    spec: spec,
                    isArmed: isAutoCallArmed,
                    enabled: enabled && wheelFadeAlpha > 0.5,
                    coordinateSpaceName: "RealWorldSplitSpace",
                    onCenterDragMove: { dx, dy, isMoving in
                        handleCenterDragMove(
                            spec: spec,
                            dx: dx,
                            dy: dy,
                            isMoving: isMoving,
                            isCompactPreAction: isCompactPreAction,
                            isAutoCallArmed: isAutoCallArmed,
                            minWheelX: minWheelX,
                            maxWheelX: maxWheelX,
                            maxWheelY: maxWheelY,
                            restingWheelX: restingWheelX,
                            restingWheelY: restingWheelY,
                            wheelSize: wheelSize,
                            dividerY: dividerY
                        )
                    },
                    onCenterDragEnd: { dx, dy, velX, upwardVel, wasQuickTap in
                        handleCenterDragEnd(
                            spec: spec,
                            dx: dx,
                            dy: dy,
                            velX: velX,
                            upwardVel: upwardVel,
                            wasQuickTap: wasQuickTap,
                            preActionActive: preActionActive,
                            toCall: toCall,
                            minWheelX: minWheelX,
                            maxWheelX: maxWheelX,
                            minWheelY: minWheelY,
                            maxWheelY: maxWheelY,
                            restingWheelX: restingWheelX,
                            restingWheelY: restingWheelY,
                            wheelSize: wheelSize,
                            dividerY: dividerY,
                            stackPlacement: stackPlacement,
                            totalWidth: totalWidth
                        )
                    },
                    canShuffleHeroStack: canShuffleHeroStack,
                    onShuffleHoldChanged: { externalShuffleHeld = $0 }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .frame(width: wheelSize, height: wheelSize)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: state.isHeroTurn)
        .position(
            x: restingWheelX + wheelSize / 2 + wheelDragX,
            y: restingWheelY + wheelSize / 2 + wheelDragY
        )
        .scaleEffect((wheelOverTable ? 1.07 : 1.0) * wheelTossScale)
        .rotationEffect(.degrees(wheelTossRot))
        .opacity(wheelTossAlpha * Double(wheelFadeAlpha))
        .allowsHitTesting(wheelFadeAlpha > 0.5)
        .animation(.easeOut(duration: 0.10), value: wheelFadeAlpha)
        .zIndex(30)

        // Always-on compact % Pot / xBB / Pot Odds crown badge above the betting wheel
        if state.isHeroTurn && canRaise && wheelFadeAlpha > 0.5 && wheelDragBanner == nil {
            let crownText: String = {
                if !raiseMode && toCall > 0 {
                    return formatCallPotOddsBadge(toCall: toCall, potTotal: state.potTotal, bigBlind: bbStep, displayInBigBlinds: displayPrefs.displayInBigBlinds)
                }
                if isScrubbingArc {
                    let amountStr = formatChipAmount(chips: clampedSelected, bigBlind: bbStep, displayInBigBlinds: displayPrefs.displayInBigBlinds)
                    return "\(amountStr) • \(liveSizingBadge)"
                }
                return liveSizingBadge
            }()
            Text(crownText)
                .font(.system(size: isScrubbingArc ? 11.5 : 10, weight: .heavy))
                .foregroundStyle((!raiseMode && toCall > 0) ? Color(hex: 0x93E2BE) : PokerColors.gold)
                .padding(.horizontal, isScrubbingArc ? 12 : 9)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(Color(hex: 0x0B1813).opacity(isScrubbingArc ? 0.96 : 0.86)))
                .overlay(
                    Capsule().strokeBorder(
                        PokerColors.gold.opacity(isScrubbingArc ? 0.85 : 0.50),
                        lineWidth: isScrubbingArc ? 1.2 : 0.9
                    )
                )
                .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
                .position(
                    x: min(max(82, restingWheelX + wheelSize / 2 + wheelDragX), max(82, totalWidth - 82)),
                    y: max(dividerY + 14, restingWheelY + wheelDragY - 14)
                )
                .allowsHitTesting(false)
                .zIndex(isScrubbingArc ? 42 : 31)
        }

        overbetAndExactControls(
            canRaise: canRaise,
            hasOverbetBank: hasOverbetBank,
            wheelFadeAlpha: wheelFadeAlpha,
            restingWheelX: restingWheelX,
            restingWheelY: restingWheelY,
            wheelSize: wheelSize,
            totalWidth: totalWidth,
            totalHeight: totalHeight
        )
    }

    @ViewBuilder
    func tier3WhisperBar(hero: SeatView?, toCall: Int64, tier3Height: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text(footerWhisperText(state: state, hero: hero, toCall: toCall))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(state.isHeroTurn ? PokerColors.gold.opacity(0.90) : PokerColors.textMuted)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onOpenGuide) {
                Text("?")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(PokerColors.gold)
                    .frame(width: 22, height: 22)
                    .background(Color(hex: 0x0A1C15).opacity(0.9), in: Circle())
                    .overlay(Circle().strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1))
            }
            .accessibilityLabel("Real Felt Gesture Guide")
        }
        .padding(.horizontal, 12)
        .frame(height: tier3Height)
        .background(Color.black.opacity(0.22))
    }

    @ViewBuilder
    func overbetAndExactControls(
        canRaise: Bool,
        hasOverbetBank: Bool,
        wheelFadeAlpha: CGFloat,
        restingWheelX: CGFloat,
        restingWheelY: CGFloat,
        wheelSize: CGFloat,
        totalWidth: CGFloat,
        totalHeight: CGFloat
    ) -> some View {
        if state.isHeroTurn && canRaise && wheelFadeAlpha > 0.5 && wheelDragBanner == nil {
            HStack(spacing: 6) {
                if hasOverbetBank {
                    Button {
                        showOverbetBank.toggle()
                        selectedWedgeIndex = nil
                        feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                    } label: {
                        Text(showOverbetBank ? "Std" : "1x+")
                            .font(.system(size: 10.5, weight: .heavy))
                            .foregroundStyle(PokerColors.gold)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color(hex: 0x0B1A14).opacity(0.92))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    customKeypadOpen = true
                    feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "number")
                            .font(.system(size: 10, weight: .bold))
                        Text("Exact")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundStyle(PokerColors.textPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(hex: 0x0B1A14).opacity(0.92)))
                    .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .position(
                x: min(max(68, restingWheelX + wheelSize / 2), max(68, totalWidth - 68)),
                y: (totalHeight - (restingWheelY + wheelSize)) >= 46
                    ? min(totalHeight - 36, restingWheelY + wheelSize + 12)
                    : min(totalHeight - 14, restingWheelY + wheelSize + 10)
            )
            .zIndex(32)
        }
    }

    @ViewBuilder
    func dragBannerAndLaunchOverlays(
        restingWheelX: CGFloat,
        restingWheelY: CGFloat,
        wheelSize: CGFloat,
        totalWidth: CGFloat,
        totalHeight: CGFloat,
        dividerY: CGFloat
    ) -> some View {
        if let banner = wheelDragBanner {
            let wheelCenterX = restingWheelX + wheelSize / 2 + wheelDragX
            let wheelCenterY = restingWheelY + wheelSize / 2 + wheelDragY
            let bannerX = wheelOverTable
                ? min(max(110, wheelCenterX), max(110, totalWidth - 110))
                : totalWidth / 2
            let bannerY = wheelOverTable
                ? min(max(24, wheelCenterY + wheelSize * 0.34), max(24, totalHeight - 40))
                : max(20, dividerY - 26)

            Text(banner)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(wheelOverTable ? Color.white : PokerColors.gold)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(wheelOverTable ? PokerColors.emeraldAction : Color(hex: 0x0B1C16).opacity(0.85))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(wheelOverTable ? PokerColors.gold : PokerColors.goldSoft, lineWidth: 1.5)
                )
                .position(x: bannerX, y: bannerY)
                .zIndex(40)
                .allowsHitTesting(false)
        }

        if !feltChipLaunches.isEmpty {
            HeroFeltBetLaunchOverlayView(
                launches: feltChipLaunches,
                onLaunchFinished: { finishedId in
                    feltChipLaunches.removeAll { $0.id == finishedId }
                }
            )
            .frame(width: totalWidth, height: totalHeight)
            .zIndex(45)
            .allowsHitTesting(false)
        }
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear {
                lastTotalWidth = totalWidth
                lastDividerY = dividerY
            }
            .onChange(of: totalWidth) { _, newW in lastTotalWidth = newW }
            .onChange(of: dividerY) { _, newD in lastDividerY = newD }
    }

    func computeCurrentStackPlacement(
        totalWidth: CGFloat,
        tier2TopY: CGFloat,
        tier2BottomY: CGFloat,
        tier2Geo: RealWorldTier2Geometry,
        wheelVisible: Bool
    ) -> HeroChipStackPlacement {
        let cardsLeftX = tier2Geo.cardsCenterX - tier2Geo.totalCardsWidth / 2
        let cardsRightX = tier2Geo.cardsCenterX + tier2Geo.totalCardsWidth / 2
        return computeHeroChipStackAnchor(
            totalWidth: totalWidth,
            tier2TopY: tier2TopY,
            tier2BottomY: tier2BottomY,
            wheelCenterX: tier2Geo.restingWheelX + tier2Geo.wheelSize / 2,
            wheelCenterY: tier2Geo.restingWheelY + tier2Geo.wheelSize / 2,
            wheelSize: tier2Geo.wheelSize,
            isWheelOrPreActionVisible: wheelVisible,
            cardsLeftX: cardsLeftX,
            cardsRightX: cardsRightX
        )
    }

    @ViewBuilder
    func heroFeltChipStacksOverlay(
        hero: SeatView?,
        bbStep: Int64,
        chipSpec: RealWorldChipActionSpec?,
        showRebuyCta: Bool,
        placement: HeroChipStackPlacement,
        externalShuffleHeld: Bool
    ) -> some View {
        let isTourneyChips = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
        let chipMinBuyin: Int64 = isTourneyChips ? 0 : state.minBuyin
        let chipMaxBuyin: Int64 = isTourneyChips ? 0 : state.maxBuyin
        let isSizingOrDragging = hasActivelySizedBet || isScrubbingArc || wheelOverTable || wheelDragY < -12
        let heroStackAmount: Int64 = hero?.stack ?? 0
        let baseStackColumns = computeHeroChipStackColumns(
            stack: heroStackAmount,
            bigBlind: bbStep,
            minBuyin: chipMinBuyin,
            maxBuyin: chipMaxBuyin,
            smallBlind: state.smallBlind
        )
        let stackSplit = computeHeroStackSplitForBet(
            baseColumns: baseStackColumns,
            heroStack: heroStackAmount,
            isHeroTurn: state.isHeroTurn,
            isSizingOrDragging: isSizingOrDragging,
            previewCommitAmount: chipSpec?.chipsFromStack ?? 0,
            smallBlind: state.smallBlind,
            bigBlind: bbStep,
            maxBuyin: chipMaxBuyin
        )
        let wheelOnRight = snapWheelDockSide(displayPrefs.radialWheelPosX).x >= 0.5
        let heroToCall = hero.map { max(0, state.currentBet - $0.streetBet) } ?? 0
        let preActionActive = state.canShowPreActions && hero != nil && !state.isPaused && !state.tableTerminated
        let canDoubleTapCheck = hero != nil && (state.isHeroTurn || preActionActive) && heroToCall == 0 && !state.isPaused && !state.tableTerminated
        if let hero, hero.stack > 0, !showRebuyCta, !baseStackColumns.isEmpty {
            HeroFeltChipStacksView(
                columns: stackSplit.remainingColumns,
                betOutColumns: stackSplit.betOutColumns,
                wheelOnRight: wheelOnRight,
                placement: placement,
                recoilTrigger: stackRecoilSeq,
                gainTrigger: stackGainSeq,
                feedback: feedback,
                soundEnabled: displayPrefs.soundEffectsEnabled,
                hapticsEnabled: displayPrefs.hapticsEnabled,
                canDoubleTapCheck: canDoubleTapCheck,
                externalShuffleHeld: externalShuffleHeld,
                onDoubleTapCheck: { triggerDoubleTapCheck(at: nil, canDoubleTapCheck: canDoubleTapCheck) },
                onShufflingChanged: { isHeroStackShuffling = $0 }
            )
            .zIndex(isHeroStackShuffling ? 35 : 22)
            .onAppear { lastStackCenter = CGPoint(x: placement.centerX, y: placement.centerY) }
            .onChange(of: placement) { _, next in lastStackCenter = CGPoint(x: next.centerX, y: next.centerY) }
        }
    }

    func triggerHeroBetLaunch(
        spec: RealWorldChipActionSpec,
        kin: ChipGestureKinematics,
        stackPlacement: HeroChipStackPlacement,
        totalWidth: CGFloat,
        dividerY: CGFloat
    ) {
        stackRecoilSeq += 1
        guard !reduceMotion else { return }
        let isAllInLaunch = spec.actionKind == .allIn
        let isTourney = state.isTournamentMode || state.tournamentHud != nil || state.tournamentId != nil
        let chipMaxBuyin: Int64 = isTourney ? 0 : state.maxBuyin
        let heroStack = state.heroSeat?.stack ?? 0
        let bbStep = max(1, state.bigBlind)
        let baseCols = computeHeroChipStackColumns(
            stack: heroStack,
            bigBlind: bbStep,
            minBuyin: isTourney ? 0 : state.minBuyin,
            maxBuyin: chipMaxBuyin,
            smallBlind: state.smallBlind
        )
        let split = computeHeroStackSplitForBet(
            baseColumns: baseCols,
            heroStack: heroStack,
            isHeroTurn: true,
            isSizingOrDragging: true,
            previewCommitAmount: spec.chipsFromStack,
            smallBlind: state.smallBlind,
            bigBlind: bbStep,
            maxBuyin: chipMaxBuyin
        )
        let wheelOnRight = snapWheelDockSide(displayPrefs.radialWheelPosX).x >= 0.5
        let sideOffset: CGFloat = wheelOnRight ? 46 : -46
        let launchOffset: CGFloat = split.betOutColumns.isEmpty ? sideOffset * 0.6 : sideOffset
        let train = buildBetLaunchChipTrain(
            betOutColumns: split.betOutColumns,
            fallbackColor: spec.chipColor
        )
        onHeroChipTrain(train)
        let launch = HeroFeltChipLaunch(
            id: nextFeltLaunchId,
            startX: stackPlacement.centerX + launchOffset,
            startY: stackPlacement.centerY,
            targetX: totalWidth / 2 + CGFloat(kin.angleNorm) * 36,
            targetY: max(24, dividerY - 54),
            angleNorm: CGFloat(kin.angleNorm),
            intensity: CGFloat(kin.intensity),
            isAllIn: isAllInLaunch,
            isIncoming: false,
            chips: train
        )
        nextFeltLaunchId += 1
        var updated = feltChipLaunches + [launch]
        if updated.count > 6 {
            updated.removeFirst(updated.count - 6)
        }
        feltChipLaunches = updated
    }
}

private struct PersonalFeltMatBackdropView: View {
    let matCheckRipple: CGFloat
    let matTapPoint: CGPoint

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            // 1. Warm overhead casino table lamp spotlight
            let spotRect = CGRect(x: 0, y: -h * 0.25, width: w, height: h * 1.15)
            context.fill(
                Path(ellipseIn: spotRect),
                with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xE8C87A).opacity(0.14), Color(hex: 0x1F5A42).opacity(0.04), .clear]),
                    center: CGPoint(x: w * 0.5, y: h * 0.34),
                    startRadius: 0,
                    endRadius: max(w, h) * 0.58
                )
            )
            // Deep top edge shadow vignette under gold rail
            context.fill(
                Path(CGRect(x: 0, y: 0, width: w, height: 22)),
                with: .linearGradient(
                    Gradient(colors: [Color.black.opacity(0.33), .clear]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: 22)
                )
            )

            // 2. Subtle curved champagne-gold felt betting line near top rail
            var betLine = Path()
            betLine.move(to: CGPoint(x: 0, y: 16))
            betLine.addQuadCurve(to: CGPoint(x: w, y: 16), control: CGPoint(x: w * 0.5, y: 30))
            context.stroke(betLine, with: .color(Color(hex: 0xD4AF37).opacity(0.22)), lineWidth: 1.2)

            // 3. Curved padded mahogany-leather armrest / chair bolster rail along the bottom edge
            let bolsterEdgeTop = h - 38
            let bolsterCenterTop = h - 26
            var bolster = Path()
            bolster.move(to: CGPoint(x: 0, y: bolsterEdgeTop))
            bolster.addQuadCurve(to: CGPoint(x: w, y: bolsterEdgeTop), control: CGPoint(x: w * 0.5, y: bolsterCenterTop))
            bolster.addLine(to: CGPoint(x: w, y: h))
            bolster.addLine(to: CGPoint(x: 0, y: h))
            bolster.closeSubpath()
            context.fill(
                bolster,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2E1A10), Color(hex: 0x170C07), Color(hex: 0x0A0503)]),
                    startPoint: CGPoint(x: 0, y: bolsterEdgeTop),
                    endPoint: CGPoint(x: 0, y: h)
                )
            )

            var bolsterRim = Path()
            bolsterRim.move(to: CGPoint(x: 0, y: bolsterEdgeTop))
            bolsterRim.addQuadCurve(to: CGPoint(x: w, y: bolsterEdgeTop), control: CGPoint(x: w * 0.5, y: bolsterCenterTop))
            context.stroke(bolsterRim, with: .color(Color(hex: 0x633C26).opacity(0.45)), lineWidth: 2.5)
            context.stroke(bolsterRim, with: .color(PokerColors.gold.opacity(0.48)), lineWidth: 1.2)

            if matCheckRipple > 0.01 {
                let center = matTapPoint == .zero ? CGPoint(x: w / 2, y: h / 2) : matTapPoint
                let radius = 18.0 + matCheckRipple * 58.0
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(PokerColors.gold.opacity((1.0 - matCheckRipple) * 0.7)),
                    lineWidth: 2.5
                )
            }
        }
    }
}

private struct HeroFeltChipLaunch: Identifiable, Equatable {
    let id: Int64
    let startX: CGFloat
    let startY: CGFloat
    let targetX: CGFloat
    let targetY: CGFloat
    let angleNorm: CGFloat
    let intensity: CGFloat
    let isAllIn: Bool
    var isIncoming: Bool = false
    var chips: [BetLaunchChipItem] = [BetLaunchChipItem(chipColor: Color(hex: 0x1E6BB8))]
}

private struct HeroFeltChipStacksView: View {
    let columns: [HeroChipStackColumn]
    let betOutColumns: [HeroChipStackColumn]
    let wheelOnRight: Bool
    let placement: HeroChipStackPlacement
    let recoilTrigger: Int
    let gainTrigger: Int
    let feedback: PokerFeedbackEngine
    let soundEnabled: Bool
    let hapticsEnabled: Bool
    let canDoubleTapCheck: Bool
    let externalShuffleHeld: Bool
    let onDoubleTapCheck: () -> Void
    let onShufflingChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recoilScale: CGFloat = 1.0
    @State private var gainScale: CGFloat = 1.0
    @State private var gainRingProgress: CGFloat = 0.0
    @State private var isDirectHoldingShuffle: Bool = false
    @State private var isExternalHoldingShuffle: Bool = false
    @State private var isShuffling: Bool = false
    @State private var shuffleInPlace: Bool = false
    @State private var shuffleCycleIndex: Int = 0
    @State private var shuffleCycleStartDate: Date = Date()
    @State private var activeShuffleHand: ChipShuffleHand? = nil
    @State private var shuffleLoopTask: Task<Void, Never>? = nil
    @State private var shuffleAllowed: Bool = true

    private var isHoldingAny: Bool { isDirectHoldingShuffle || isExternalHoldingShuffle }

    var body: some View {
        let canvasW: CGFloat = placement.isCompact ? 144 : 172
        let canvasH: CGFloat = placement.isCompact ? 66 : 84
        let mainShiftX: CGFloat = betOutColumns.isEmpty ? 0 : (wheelOnRight ? -32 : 32)
        let cycleDuration: TimeInterval = 0.78
        let r: CGFloat = placement.isCompact ? 14.5 : 19.0
        let scaleY: CGFloat = 0.54
        let ry = r * scaleY
        let edgeThick: CGFloat = placement.isCompact ? 3.2 : 3.8
        let stepY: CGFloat = placement.isCompact ? 3.1 : 3.6
        let showShuffleOverlay = isShuffling && activeShuffleHand != nil
        let bgAlpha: CGFloat = !showShuffleOverlay ? 1.0 : (shuffleInPlace ? 0.0 : 0.38)

        Canvas { context, size in
            let clusterCenterX = size.width / 2 + mainShiftX
            let baseRowY = size.height - ry - edgeThick - 4

            if gainRingProgress > 0.01 {
                let gp = gainRingProgress
                let rx = 46 + gp * 16
                let gRy = ry * 1.4 + gp * 12
                let ringRect = CGRect(x: clusterCenterX - rx, y: baseRowY - gRy, width: rx * 2, height: gRy * 2)
                context.stroke(
                    Path(ellipseIn: ringRect),
                    with: .color(PokerColors.gold.opacity(Double((1 - gp) * 0.78))),
                    lineWidth: 2.4
                )
            }

            let offsets: [(CGFloat, CGFloat)]
            switch columns.count {
            case 1: offsets = [(0, 0)]
            case 2: offsets = [(-0.82, -0.14), (0.82, 0.14)]
            case 3: offsets = [(-0.88, -0.24), (0.88, -0.18), (0, 0.24)]
            default: offsets = [(-0.92, -0.26), (0.82, -0.20), (-0.46, 0.26), (0.96, 0.28)]
            }

            for (idx, col) in columns.enumerated() {
                if col.discCount <= 0 { continue }
                let off = offsets[min(idx, offsets.count - 1)]
                let cx = clusterCenterX + off.0 * r
                let bottomY = baseRowY + off.1 * r

                let shadowRect = CGRect(
                    x: cx - r * 1.08,
                    y: bottomY - ry * 0.76 + edgeThick + 1.8,
                    width: r * 2.16,
                    height: ry * 1.72
                )
                context.fill(Path(ellipseIn: shadowRect), with: .color(Color.black.opacity(Double(0.38 * bgAlpha))))

                let rendered = min(10, max(1, col.discCount))
                let label: String? = col.denomValue > 0 ? formatChipDenomLabel(col.denomValue) : nil
                for d in 0..<rendered {
                    let jitterX = CGFloat(((idx * 7 + d * 13) % 5) - 2) * 0.28
                    let cy = bottomY - CGFloat(d) * stepY
                    draw3DCasinoChip(
                        in: &context,
                        center: CGPoint(x: cx + jitterX, y: cy),
                        radius: r,
                        chipColor: col.chipColor,
                        edgeThickness: edgeThick,
                        alpha: bgAlpha,
                        scaleY: scaleY,
                        denomLabel: d == rendered - 1 ? label : nil
                    )
                }
                if col.discCount > 10 {
                    let topY = bottomY - CGFloat(rendered - 1) * stepY - ry - 5
                    let tag = Text("×\(col.discCount)")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(Color(hex: 0xF6DCA0).opacity(Double(bgAlpha)))
                    context.draw(context.resolve(tag), at: CGPoint(x: cx, y: topY), anchor: .center)
                }
            }

            // Exact Side Bet Pile taken out while actively sizing a bet
            if !betOutColumns.isEmpty {
                let sideCenterX = size.width / 2 + (wheelOnRight ? 46 : -46)
                let bR: CGFloat = placement.isCompact ? 13.0 : 16.5
                let bRy = bR * scaleY
                let bEdge = edgeThick * 0.88
                let bStep = stepY * 0.90
                let bBaseY = size.height - bRy - bEdge - 6

                let ringRect = CGRect(
                    x: sideCenterX - bR * 1.55,
                    y: bBaseY - bRy * 1.15,
                    width: bR * 3.10,
                    height: bRy * 2.55
                )
                context.stroke(
                    Path(ellipseIn: ringRect),
                    with: .color(PokerColors.gold.opacity(0.34)),
                    lineWidth: 1.4
                )

                let bOffsets: [(CGFloat, CGFloat)]
                switch betOutColumns.count {
                case 1: bOffsets = [(0, 0)]
                case 2: bOffsets = [(-0.68, -0.10), (0.68, 0.14)]
                case 3: bOffsets = [(-0.74, -0.22), (0.74, -0.18), (0, 0.24)]
                default: bOffsets = [(-0.76, -0.24), (0.72, -0.20), (-0.40, 0.24), (0.76, 0.26)]
                }

                for (idx, col) in betOutColumns.enumerated() {
                    let off = bOffsets[min(idx, bOffsets.count - 1)]
                    let cx = sideCenterX + off.0 * bR
                    let bottomY = bBaseY + off.1 * bR
                    let pShadow = CGRect(
                        x: cx - bR * 1.05,
                        y: bottomY - bRy * 0.78 + bEdge + 1.5,
                        width: bR * 2.10,
                        height: bRy * 1.68
                    )
                    context.fill(Path(ellipseIn: pShadow), with: .color(Color.black.opacity(0.34)))
                    let rendered = min(10, max(1, col.discCount))
                    let label: String? = col.denomValue > 0 ? formatChipDenomLabel(col.denomValue) : nil
                    for d in 0..<rendered {
                        draw3DCasinoChip(
                            in: &context,
                            center: CGPoint(x: cx, y: bottomY - CGFloat(d) * bStep),
                            radius: bR,
                            chipColor: col.chipColor,
                            edgeThickness: bEdge,
                            scaleY: scaleY,
                            denomLabel: d == rendered - 1 ? label : nil
                        )
                    }
                    if col.discCount > 10 {
                        let topY = bottomY - CGFloat(rendered - 1) * bStep - bRy - 5
                        let tag = Text("×\(col.discCount)")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(Color(hex: 0xF6DCA0))
                        context.draw(context.resolve(tag), at: CGPoint(x: cx, y: topY), anchor: .center)
                    }
                }
            }
        }
        .frame(width: canvasW, height: canvasH)
        .overlay {
            ChipStackTouchOverlayView(
                onHoldStart: {
                    isDirectHoldingShuffle = true
                    startShuffleHold(inPlace: false)
                },
                onHoldEnd: { isDirectHoldingShuffle = false },
                onDoubleTap: {
                    if canDoubleTapCheck {
                        onDoubleTapCheck()
                    }
                }
            )
        }
        .overlay(alignment: .bottom) {
            if showShuffleOverlay, let hand = activeShuffleHand {
                // Unclipped overlay stage (in-place from wheel/pre-bet; popped above thumb on direct stack hold)
                TimelineView(.animation) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(shuffleCycleStartDate))
                    let cycleP = CGFloat(min(1.0, elapsed / cycleDuration))

                    Canvas { context, size in
                        let clusterCenterX = size.width / 2 + mainShiftX
                        let baseRowY = size.height - ry - edgeThick - 4
                        let popFactor = computeChipShufflePopFactor(
                            cycleIndex: shuffleCycleIndex,
                            cycleProgress: cycleP,
                            isHolding: isHoldingAny,
                            inPlace: shuffleInPlace
                        )
                        let popLift = popFactor * (placement.isCompact ? 48 : 58)
                        let chipScale = 1.0 + 0.15 * popFactor
                        let stageBaseY = baseRowY - popLift
                        let rPop = r * chipScale
                        let ryPop = rPop * scaleY
                        let edgePop = edgeThick * chipScale
                        let stepPop = stepY * 0.96 * chipScale

                        if popFactor > 0.01 {
                            let anchorShadow = CGRect(
                                x: clusterCenterX - r * 1.90,
                                y: baseRowY - ry * 0.95 + edgeThick,
                                width: r * 3.80,
                                height: ry * 2.10
                            )
                            context.fill(Path(ellipseIn: anchorShadow), with: .color(Color.black.opacity(Double(0.24 * popFactor))))

                            let haloRect = CGRect(
                                x: clusterCenterX - rPop * 2.28,
                                y: stageBaseY - ryPop * 1.48 - stepPop * 2.2,
                                width: rPop * 4.56,
                                height: ryPop * 3.35 + stepPop * 2.2
                            )
                            context.fill(Path(ellipseIn: haloRect), with: .color(Color(hex: 0x0A1F16).opacity(Double(0.72 * popFactor))))
                            context.stroke(
                                Path(ellipseIn: haloRect),
                                with: .color(PokerColors.gold.opacity(Double(0.34 * popFactor + 0.12))),
                                lineWidth: 1.5
                            )
                        }

                        let poses = computeChipShuffleDiscPoses(
                            hand: hand,
                            cycleProgress: reduceMotion ? 0.5 : cycleP,
                            chipRadius: rPop,
                            stepY: stepPop
                        )
                        for pose in poses {
                            let cx = clusterCenterX + pose.offsetX
                            let loftSoft = 1.0 - max(0, min(0.45, pose.liftAmount / (rPop * 1.6)))
                            let sRect = CGRect(
                                x: cx - rPop * 0.98,
                                y: stageBaseY - ryPop * 0.72 + edgePop + 1.5,
                                width: rPop * 1.96,
                                height: ryPop * 1.48
                            )
                            context.fill(Path(ellipseIn: sRect), with: .color(Color.black.opacity(Double(0.26 * loftSoft))))
                        }
                        for pose in poses {
                            draw3DCasinoChip(
                                in: &context,
                                center: CGPoint(x: clusterCenterX + pose.offsetX, y: stageBaseY + pose.offsetY),
                                radius: rPop,
                                chipColor: pose.chip.chipColor,
                                edgeThickness: edgePop,
                                alpha: 1.0,
                                inlayAngleRad: pose.inlayAngleRad,
                                scaleY: pose.scaleY,
                                denomLabel: pose.showDenomLabel ? pose.chip.denomLabel : nil
                            )
                        }
                    }
                    .frame(width: canvasW + 56, height: canvasH + 110)
                }
                .allowsHitTesting(false)
            }
        }
        .scaleEffect(placement.scale * recoilScale * gainScale)
        .offset(x: placement.centerX - canvasW / 2, y: placement.centerY - canvasH / 2)
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: placement)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: betOutColumns.isEmpty)
        .onAppear {
            isExternalHoldingShuffle = externalShuffleHeld
            shuffleAllowed = !columns.isEmpty
            if externalShuffleHeld && !columns.isEmpty {
                startShuffleHold(inPlace: true)
            }
        }
        .onChange(of: externalShuffleHeld) { _, held in
            isExternalHoldingShuffle = held
            if held {
                startShuffleHold(inPlace: true)
            }
        }
        .onChange(of: columns.isEmpty) { _, isEmpty in
            let allowed = !isEmpty
            shuffleAllowed = allowed
            if !allowed {
                stopShuffleImmediately()
            }
        }
        .onDisappear {
            stopShuffleImmediately()
        }
        .onChange(of: recoilTrigger) { _, newVal in
            guard newVal > 0 else { return }
            withAnimation(.easeOut(duration: 0.07)) { recoilScale = 0.88 }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 70_000_000)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.62)) { recoilScale = 1.0 }
            }
        }
        .onChange(of: gainTrigger) { _, newVal in
            guard newVal > 0 else { return }
            gainRingProgress = 0.05
            withAnimation(.easeOut(duration: 0.13)) { gainScale = 1.12 }
            withAnimation(.linear(duration: 0.42)) { gainRingProgress = 1.0 }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 130_000_000)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.68)) { gainScale = 1.0 }
                try? await Task.sleep(nanoseconds: 310_000_000)
                gainRingProgress = 0.0
            }
        }
    }

    private func startShuffleHold(inPlace: Bool) {
        guard !columns.isEmpty else { return }
        shuffleAllowed = true
        if isShuffling { return }
        let hand = buildChipShuffleHand(columns: columns)
        guard hand.totalCount > 0 else { return }
        shuffleInPlace = inPlace
        activeShuffleHand = hand
        shuffleCycleIndex = 0
        shuffleCycleStartDate = Date()
        isShuffling = true
        onShufflingChanged(true)
        feedback.playDetent(playHaptic: hapticsEnabled)
        shuffleLoopTask?.cancel()
        shuffleLoopTask = Task { @MainActor in
            var firstCycle = true
            while !Task.isCancelled && shuffleAllowed && (isHoldingAny || firstCycle) {
                firstCycle = false
                shuffleCycleStartDate = Date()
                try? await Task.sleep(nanoseconds: 305_000_000)
                guard !Task.isCancelled, shuffleAllowed else { break }
                feedback.play(.chipShuffle, playSound: soundEnabled, playHaptic: hapticsEnabled)
                try? await Task.sleep(nanoseconds: 475_000_000)
                guard !Task.isCancelled, shuffleAllowed, isHoldingAny else { break }
                shuffleCycleIndex += 1
            }
            isShuffling = false
            shuffleInPlace = false
            shuffleCycleIndex = 0
            activeShuffleHand = nil
            onShufflingChanged(false)
            shuffleLoopTask = nil
        }
    }

    private func stopShuffleImmediately() {
        shuffleAllowed = false
        isDirectHoldingShuffle = false
        isExternalHoldingShuffle = false
        shuffleLoopTask?.cancel()
        shuffleLoopTask = nil
        isShuffling = false
        shuffleInPlace = false
        shuffleCycleIndex = 0
        activeShuffleHand = nil
        onShufflingChanged(false)
    }
}

@MainActor
private final class ChipStackTouchUIView: UIView {
    var onHoldStart: (() -> Void)?
    var onHoldEnd: (() -> Void)?
    var onDoubleTap: (() -> Void)?

    private var startPoint: CGPoint = .zero
    private var maxMoveDist: CGFloat = 0
    private var downTime: CFTimeInterval = 0
    private var lastTapTime: CFTimeInterval = 0
    private var touchActive: Bool = false
    private var holdTriggered: Bool = false
    private var movedTooFar: Bool = false
    private var holdWorkItem: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = true
        isMultipleTouchEnabled = false
        isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        startPoint = touch.location(in: self)
        maxMoveDist = 0
        downTime = CACurrentMediaTime()
        touchActive = true
        holdTriggered = false
        movedTooFar = false
        holdWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.touchActive, !self.movedTooFar else { return }
            self.holdTriggered = true
            self.onHoldStart?()
        }
        holdWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touchActive, let touch = touches.first else { return }
        let pt = touch.location(in: self)
        let dist = hypot(pt.x - startPoint.x, pt.y - startPoint.y)
        if dist > maxMoveDist { maxMoveDist = dist }
        if !holdTriggered && maxMoveDist > 26 {
            movedTooFar = true
            holdWorkItem?.cancel()
            holdWorkItem = nil
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouch(cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouch(cancelled: true)
    }

    private func finishTouch(cancelled: Bool) {
        guard touchActive else { return }
        touchActive = false
        holdWorkItem?.cancel()
        holdWorkItem = nil
        if holdTriggered {
            holdTriggered = false
            onHoldEnd?()
            return
        }
        if !cancelled {
            let now = CACurrentMediaTime()
            if now - downTime < 0.24 && maxMoveDist <= 18 {
                if now - lastTapTime <= 0.30 {
                    lastTapTime = 0
                    onDoubleTap?()
                } else {
                    lastTapTime = now
                }
            }
        }
    }
}

private struct ChipStackTouchOverlayView: UIViewRepresentable {
    let onHoldStart: () -> Void
    let onHoldEnd: () -> Void
    let onDoubleTap: () -> Void

    func makeUIView(context: Context) -> ChipStackTouchUIView {
        let view = ChipStackTouchUIView()
        view.onHoldStart = onHoldStart
        view.onHoldEnd = onHoldEnd
        view.onDoubleTap = onDoubleTap
        return view
    }

    func updateUIView(_ uiView: ChipStackTouchUIView, context: Context) {
        uiView.onHoldStart = onHoldStart
        uiView.onHoldEnd = onHoldEnd
        uiView.onDoubleTap = onDoubleTap
    }
}

private struct HeroFeltBetLaunchOverlayView: View {
    let launches: [HeroFeltChipLaunch]
    let onLaunchFinished: (Int64) -> Void

    var body: some View {
        ZStack {
            ForEach(launches) { item in
                SingleHeroFeltBetLaunchView(
                    item: item,
                    onFinished: { onLaunchFinished(item.id) }
                )
            }
        }
    }
}

private struct SingleHeroFeltBetLaunchView: View {
    let item: HeroFeltChipLaunch
    let onFinished: () -> Void

    @State private var startDate = Date()
    @State private var didComplete = false

    var body: some View {
        let train = item.chips.isEmpty ? [BetLaunchChipItem(chipColor: Color(hex: 0x1E6BB8))] : item.chips
        let timing = computeChipTrainTiming(
            chipCount: train.count,
            baseSingleFlightMs: item.isIncoming ? 300 : 270,
            intensity: Float(item.intensity)
        )
        let durationSec: Double = Double(timing.totalDurationMs) / 1000.0
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)
            let rawP = CGFloat(min(1.0, max(0.0, elapsed / durationSec)))

            Canvas { context, _ in
                let sx = item.startX
                let sy = item.startY
                let tx = item.targetX
                let ty = item.targetY
                let ctrlX = (sx + tx) * 0.5 + item.angleNorm * 10
                let ctrlY = (sy + ty) * 0.5 - 10
                let baseRadius: CGFloat = item.isAllIn ? 15.8 : 14.8
                let dir: CGFloat = item.angleNorm >= 0 ? 1.0 : -1.0

                for i in stride(from: train.count - 1, through: 0, by: -1) {
                    let delay = timing.chipDelayFraction(index: i)
                    let t = max(0, min(1, (rawP - delay) / timing.flightSpanFraction))
                    if rawP < delay || t <= 0 || t >= 1 { continue }
                    let e = 1 - pow(1 - t, 2.3)
                    let pt = quadBezierPoint(sx: sx, sy: sy, cx: ctrlX, cy: ctrlY, tx: tx, ty: ty, t: e)
                    let px = pt.x
                    let py = pt.y
                    let lift = sin(.pi * e) * 4.5
                    let inAlpha = max(0, min(1, t / 0.08))
                    let outAlpha = 1 - max(0, min(1, (t - 0.82) / 0.18))
                    let alpha = min(inAlpha, outAlpha)
                    let perspScale: CGFloat = item.isIncoming ? (0.64 + 0.36 * e) : (1.0 - 0.36 * e)
                    let chipR = baseRadius * perspScale
                    let edgeThick = 3.2 * perspScale

                    let shadowRect = CGRect(
                        x: px - chipR * 0.94,
                        y: py - chipR * 0.54 + edgeThick + 1.5,
                        width: chipR * 1.88,
                        height: chipR * 1.08
                    )
                    context.fill(Path(ellipseIn: shadowRect), with: .color(Color.black.opacity(Double(0.24 * alpha))))
                    draw3DCasinoChip(
                        in: &context,
                        center: CGPoint(x: px, y: py - lift),
                        radius: chipR,
                        chipColor: train[i].chipColor,
                        edgeThickness: edgeThick,
                        alpha: alpha,
                        inlayAngleRad: e * dir * 0.35,
                        scaleY: 0.60,
                        denomLabel: train[i].denomLabel
                    )
                }
            }
            .onChange(of: rawP) { _, newVal in
                if newVal >= 1.0 && !didComplete {
                    didComplete = true
                    onFinished()
                }
            }
        }
        .onAppear {
            startDate = Date()
            didComplete = false
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64((durationSec + 0.05) * 1_000_000_000))
                if !didComplete {
                    didComplete = true
                    onFinished()
                }
            }
        }
    }
}

private func quadBezierPoint(
    sx: CGFloat,
    sy: CGFloat,
    cx: CGFloat,
    cy: CGFloat,
    tx: CGFloat,
    ty: CGFloat,
    t: CGFloat
) -> CGPoint {
    let inv = 1 - t
    let a = inv * inv
    let b = 2 * inv * t
    let c = t * t
    return CGPoint(
        x: a * sx + b * cx + c * tx,
        y: a * sy + b * cy + c * ty
    )
}

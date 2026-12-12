import ClubPokerCore
import SwiftUI

// MARK: - Real-World Split Table Layout (Felt Mat + Gold Rail + Radial Wheel)

struct RealWorldSplitTableLayout<TableContent: View>: View {
    let state: TableUiState
    let displayPrefs: GameplayDisplayPrefs
    let feedback: PokerFeedbackEngine
    let onAction: (ActionKind, Int64) -> Void
    let onRit: (Bool) -> Void
    let onShowCards: (ShowMask, Int) -> Void
    let onRabbitHunt: () -> Void
    let onOpenTopUp: () -> Void
    let onSaveWheelPosition: (Float, Float) -> Void
    @ViewBuilder let tableContent: () -> TableContent

    @State private var raiseMode: Bool = false
    @State private var sliderValue: Double = 0
    @State private var matCheckRipple: CGFloat = 0
    @State private var matTapPoint: CGPoint = .zero
    @State private var wheelDragX: CGFloat = 0
    @State private var wheelDragY: CGFloat = 0
    @State private var wheelTossAlpha: Double = 1
    @State private var wheelDragBanner: String? = nil
    @State private var wheelOverTable: Bool = false

    private let wheelSize: CGFloat = 168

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
        let canRaise = hero != nil && maxTotal > state.currentBet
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
                playerStreetBet: hero?.streetBet ?? 0
            )
            : []
        let wedges = buildRadialPresetWedges(toCall: toCall, presets: presets)

        let chipSpec: RealWorldChipActionSpec? = (hero != nil && state.isHeroTurn)
            ? computeRealWorldChipSpec(
                toCall: toCall,
                currentBet: state.currentBet,
                heroStack: hero?.stack ?? 0,
                selectedRaise: clampedSelected,
                maxTotal: maxTotal,
                maxStackTotal: maxStackTotal,
                bigBlind: bbStep,
                raiseMode: raiseMode,
                canRaise: canRaise,
                displayInBigBlinds: displayPrefs.displayInBigBlinds
            )
            : nil

        let isRitEligible = hero.map { state.ritEligibleSeats.isEmpty || state.ritEligibleSeats.contains($0.seat) } ?? false
        let hasCardsInHand = hero.map { !$0.holeCards.isEmpty || $0.holeCardCount > 0 } ?? false
        let heroAlreadyShown = hero.map { state.showdownRevealedSeats.contains($0.seat) } ?? false
        let showMuckPending = hero != nil &&
            state.street == .showdown &&
            hasCardsInHand &&
            !heroAlreadyShown &&
            state.showMuckDecidedHandId != state.handId
        let heroMucked = hero != nil &&
            state.street == .showdown &&
            state.showMuckDecidedHandId == state.handId &&
            state.showMuckChoice == .muck
        let showRebuyCta = (hero?.stack == 0) &&
            !state.isHeroTurn &&
            !state.isPaused &&
            !state.tableTerminated &&
            (state.street == .waiting || state.street == .showdown)
        let canDoubleTapCheck = hero != nil && state.isHeroTurn && toCall == 0 && enabled
        let hasPrompt = (state.ritOffered && isRitEligible) || state.rabbitHuntAvailable || showMuckPending

        GeometryReader { proxy in
            let totalWidth = proxy.size.width
            let totalHeight = proxy.size.height
            let tableFraction: CGFloat = 0.55
            let tableHeight = totalHeight * tableFraction
            let matHeight = max(140, totalHeight - tableHeight - 2.5)
            let dividerY = tableHeight

            let padX: CGFloat = 6
            let padTop: CGFloat = 6
            let padBottom: CGFloat = 24
            let minWheelX = padX
            let maxWheelX = max(minWheelX, totalWidth - wheelSize - padX)
            let minWheelY = dividerY + padTop
            let maxWheelY = max(minWheelY, totalHeight - wheelSize - padBottom)

            let clampedNorm = clampWheelNormalizedPos(displayPrefs.radialWheelPosX, displayPrefs.radialWheelPosY)
            let restingWheelX = minWheelX + CGFloat(clampedNorm.x) * (maxWheelX - minWheelX)
            let restingWheelY = minWheelY + CGFloat(clampedNorm.y) * (maxWheelY - minWheelY)

            let cardCount = hero?.holeCards.count ?? 2
            let targetCardSize = computeFeltMatCardSize(
                matWidthDp: Float(totalWidth),
                matHeightDp: Float(matHeight),
                cardCount: cardCount,
                hasContextualPrompt: hasPrompt
            )

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    // 1. Top Poker Table Arena (~55%)
                    tableContent()
                        .frame(width: totalWidth, height: tableHeight)

                    // 2. Crisp Metallic Gold Rail Divider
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

                    // 3. Bottom Personal Felt Mat (~45%)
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

                        // Top felt shadow vignette + double-tap check ripple
                        Canvas { context, size in
                            context.fill(
                                Path(CGRect(x: 0, y: 0, width: size.width, height: 20)),
                                with: .linearGradient(
                                    Gradient(colors: [Color.black.opacity(0.33), .clear]),
                                    startPoint: CGPoint(x: 0, y: 0),
                                    endPoint: CGPoint(x: 0, y: 20)
                                )
                            )
                            if matCheckRipple > 0.01 {
                                let center = matTapPoint == .zero
                                    ? CGPoint(x: size.width / 2, y: size.height / 2)
                                    : matTapPoint
                                let radius = 18.0 + matCheckRipple * 58.0
                                let rect = CGRect(
                                    x: center.x - radius,
                                    y: center.y - radius,
                                    width: radius * 2,
                                    height: radius * 2
                                )
                                context.stroke(
                                    Path(ellipseIn: rect),
                                    with: .color(PokerColors.gold.opacity((1.0 - matCheckRipple) * 0.7)),
                                    lineWidth: 2.5
                                )
                            }
                        }
                        .allowsHitTesting(false)

                        // Double-tap felt surface to check
                        if canDoubleTapCheck {
                            Color.clear
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { location in
                                    matTapPoint = location
                                    feedback.play(
                                        .checkKnock,
                                        playSound: displayPrefs.soundEffectsEnabled,
                                        playHaptic: displayPrefs.hapticsEnabled
                                    )
                                    matCheckRipple = 0.05
                                    withAnimation(.easeOut(duration: 0.28)) {
                                        matCheckRipple = 1.0
                                    }
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 290_000_000)
                                        matCheckRipple = 0
                                    }
                                    onAction(.check, 0)
                                }
                        }

                        // Contextual prompts docked at top of personal felt mat
                        if hasPrompt {
                            VStack(spacing: 4) {
                                ContextualTablePromptsView(
                                    state: state,
                                    hero: hero,
                                    isRitEligible: isRitEligible,
                                    showMuckPending: showMuckPending,
                                    onRit: onRit,
                                    onRabbitHunt: onRabbitHunt,
                                    onShowCards: onShowCards
                                )
                                Spacer(minLength: 0)
                            }
                            .padding(.top, 6)
                            .padding(.horizontal, 12)
                            .zIndex(20)
                        }

                        // Full-Area Fanned Hero Hole Cards (or Rebuy CTA)
                        if let hero, !hero.holeCards.isEmpty {
                            let heroWinningCards: Set<Int> = (state.winningSeatIndices.contains(hero.seat) && !state.winningCardsAll.isEmpty)
                                ? state.winningCardsAll
                                : []
                            let visibility = resolveHeroShowdownCardVisibility(
                                hideByDefaultPref: (state.isAllInRunout && hero.status != .folded) ? false : displayPrefs.hideHoleCardsByDefault,
                                heroAlreadyShown: heroAlreadyShown,
                                showMuckChoice: state.showMuckChoice,
                                decidedThisHand: state.street == .showdown && state.showMuckDecidedHandId == state.handId,
                                hasWinningCombo: !heroWinningCards.isEmpty,
                                showMuckCustomMask: state.showMuckCustomMask
                            )
                            let canDragToFold = state.isHeroTurn && toCall > 0 && enabled
                            let isTwoCard = hero.holeCards.count == 2

                            VStack {
                                Spacer(minLength: 0)
                                PeekableHoleCardTrayView(
                                    cards: hero.holeCards,
                                    handId: state.handId,
                                    hideByDefault: visibility.hideByDefault,
                                    dimmed: heroMucked,
                                    fourColorDeck: displayPrefs.fourColorDeck,
                                    hapticsEnabled: displayPrefs.hapticsEnabled,
                                    soundEnabled: displayPrefs.soundEffectsEnabled,
                                    feedback: feedback,
                                    canDragToFold: canDragToFold,
                                    onFoldByMuck: { onAction(.fold, 0) },
                                    canDoubleTapCheck: canDoubleTapCheck,
                                    onDoubleTapCheck: { onAction(.check, 0) },
                                    highlightedCards: heroWinningCards,
                                    forcedRevealedIndices: visibility.shownIndices,
                                    cardWidth: CGFloat(targetCardSize.width),
                                    cardHeight: CGFloat(targetCardSize.height),
                                    cardSpacing: isTwoCard ? -20 : -4,
                                    fanAngleDeg: isTwoCard ? 7.5 : 3.0,
                                    showPeekHint: false
                                )
                                .animation(.easeInOut(duration: 0.18), value: hasPrompt)
                                .padding(.bottom, 24)
                            }
                            .zIndex(5)
                        } else if showRebuyCta {
                            Button(action: onOpenTopUp) {
                                Text("Rebuy Chips")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(PokerColors.onGold)
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 10)
                                    .background(PokerColors.gold, in: Capsule())
                            }
                        }

                        // Subtle bottom-edge status or contextual gesture whisper
                        VStack {
                            Spacer(minLength: 0)
                            Text(footerWhisperText(state: state, toCall: toCall))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(state.isHeroTurn ? PokerColors.gold.opacity(0.85) : Color(hex: 0xDCE8E0).opacity(0.70))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.bottom, 6)
                                .padding(.horizontal, 12)
                        }
                    }
                    .frame(width: totalWidth, height: matHeight)
                }

                // 4. Movable Radial Casino Betting Wheel
                if let spec = chipSpec {
                    let sliderFraction: Float = (canRaise && maxTotal > minRaise && raiseMode)
                        ? min(1, max(0, Float(clampedSelected - minRaise) / Float(maxTotal - minRaise)))
                        : 0

                    RadialBettingWheelView(
                        wheelSize: wheelSize,
                        spec: spec,
                        wedges: wedges,
                        raiseMode: raiseMode,
                        selectedRaise: clampedSelected,
                        canRaise: canRaise,
                        sliderFraction: sliderFraction,
                        enabled: enabled,
                        hapticsEnabled: displayPrefs.hapticsEnabled,
                        feedback: feedback,
                        coordinateSpaceName: "RealWorldSplitSpace",
                        onSliderFractionChange: { frac in
                            if canRaise && maxTotal > minRaise {
                                raiseMode = true
                                let raw = minRaise + Int64((Double(maxTotal - minRaise) * Double(frac)).rounded())
                                let snapped: Int64
                                if raw >= maxTotal - bbStep / 2 {
                                    snapped = maxTotal
                                } else {
                                    snapped = ((raw - minRaise) / bbStep) * bbStep + minRaise
                                }
                                sliderValue = Double(min(maxTotal, max(minRaise, snapped)))
                            }
                        },
                        onStepDown: {
                            if toCall > 0 && (!raiseMode || clampedSelected <= minRaise) {
                                raiseMode = false
                            } else if canRaise {
                                raiseMode = true
                                sliderValue = Double(min(maxTotal, max(minRaise, clampedSelected - bbStep)))
                            }
                            feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                        },
                        onStepUp: {
                            if canRaise {
                                if !raiseMode {
                                    raiseMode = true
                                    sliderValue = Double(minRaise)
                                } else {
                                    sliderValue = Double(min(maxTotal, max(minRaise, clampedSelected + bbStep)))
                                }
                                feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                            }
                        },
                        onSelectWedge: { wedge in
                            if wedge.isCall {
                                raiseMode = false
                            } else if canRaise {
                                raiseMode = true
                                sliderValue = Double(min(maxTotal, max(minRaise, wedge.amount)))
                            }
                            feedback.playDetent(playHaptic: displayPrefs.hapticsEnabled)
                        },
                        onCenterDragMove: { dx, dy, isMoving in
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
                            } else if overTable {
                                wheelDragBanner = "✓ Release on table to \(spec.title) \(spec.amountLabel)"
                            } else {
                                wheelDragBanner = "Move wheel • Flick up to \(spec.title)"
                            }
                            wheelDragX = clampedDx
                            wheelDragY = clampedDy
                        },
                        onCenterDragEnd: { dx, dy, upwardVel, wasQuickTap in
                            let finalCenterY = restingWheelY + wheelSize / 2 + wheelDragY
                            let committed = isWheelBetDraggedOntoTable(
                                wheelCenterY: Float(finalCenterY),
                                dividerY: Float(dividerY)
                            ) || isUpwardFlickCommit(
                                dx: Float(dx),
                                dy: Float(dy),
                                upwardVelocityPxPerSec: Float(upwardVel),
                                velocityThresholdPxPerSec: 720,
                                minUpwardDistancePx: 24
                            )
                            wheelDragBanner = nil
                            wheelOverTable = false

                            if committed {
                                feedback.play(
                                    spec.commitCue,
                                    playSound: displayPrefs.soundEffectsEnabled,
                                    playHaptic: displayPrefs.hapticsEnabled
                                )
                                withAnimation(.easeIn(duration: 0.13)) {
                                    wheelDragY -= 92
                                    wheelTossAlpha = 0
                                }
                                Task { @MainActor in
                                    try? await Task.sleep(nanoseconds: 135_000_000)
                                    onAction(spec.actionKind, spec.commitAmount)
                                    wheelDragX = 0
                                    wheelDragY = 0
                                    wheelTossAlpha = 1
                                }
                            } else if wasQuickTap {
                                feedback.play(
                                    spec.commitCue,
                                    playSound: displayPrefs.soundEffectsEnabled,
                                    playHaptic: displayPrefs.hapticsEnabled
                                )
                                wheelDragX = 0
                                wheelDragY = 0
                                onAction(spec.actionKind, spec.commitAmount)
                            } else {
                                let targetX = min(maxWheelX, max(minWheelX, restingWheelX + dx))
                                let targetY = min(maxWheelY, max(minWheelY, restingWheelY + dy))
                                let spanX = max(1, maxWheelX - minWheelX)
                                let spanY = max(1, maxWheelY - minWheelY)
                                let clampedPos = clampWheelNormalizedPos(
                                    Float((targetX - minWheelX) / spanX),
                                    Float((targetY - minWheelY) / spanY)
                                )
                                onSaveWheelPosition(clampedPos.x, clampedPos.y)
                                wheelDragX = 0
                                wheelDragY = 0
                            }
                        }
                    )
                    .position(
                        x: restingWheelX + wheelSize / 2 + wheelDragX,
                        y: restingWheelY + wheelSize / 2 + wheelDragY
                    )
                    .scaleEffect(wheelOverTable ? 1.07 : 1.0)
                    .opacity(wheelTossAlpha)
                    .zIndex(30)
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                }

                // 5. Floating Betting-Line Drop Indicator above gold divider
                if let banner = wheelDragBanner {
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
                        .position(x: totalWidth / 2, y: max(20, dividerY - 26))
                        .zIndex(40)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "RealWorldSplitSpace")
        }
        .onAppear {
            raiseMode = (toCall == 0)
            sliderValue = Double(minRaise)
        }
        .onChange(of: state.handId) { _, _ in
            raiseMode = (toCall == 0)
            sliderValue = Double(minRaise)
        }
        .onChange(of: state.turnToken) { _, _ in
            raiseMode = (toCall == 0)
            sliderValue = Double(minRaise)
        }
        .onChange(of: toCall) { _, newToCall in
            raiseMode = (newToCall == 0)
        }
        .onChange(of: minRaise) { _, newMin in
            if Int64(sliderValue.rounded()) < newMin || Int64(sliderValue.rounded()) > maxTotal {
                sliderValue = Double(newMin)
            }
        }
    }

    private func footerWhisperText(state: TableUiState, toCall: Int64) -> String {
        if state.isHeroTurn && toCall == 0 {
            return "Double-tap felt to check • Flick or tap wheel to bet"
        }
        if state.isHeroTurn && toCall > 0 {
            return "Flick or tap wheel to call/raise • Flick cards up to fold"
        }
        if state.tableTerminated { return "Table closed" }
        if state.isPaused { return "Table paused" }
        if state.heroSeat == nil { return "Tap any '+ Sit' seat to join the table" }
        if let actingSeat = state.actingSeat {
            let rawName = state.seats.first { $0.seat == actingSeat }?.displayName ?? ""
            let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = clean.isEmpty ? "Seat \(actingSeat + 1)" : clean
            return "Waiting for \(name) to act..."
        }
        if state.street == .showdown { return "Hand complete • Next hand dealing shortly" }
        if state.seatedCount < 2 { return "Waiting for another player to sit..." }
        return "Waiting for next hand..."
    }
}

// MARK: - Contextual Prompts (RIT / Rabbit Hunt / Show-Muck)

struct ContextualTablePromptsView: View {
    let state: TableUiState
    let hero: SeatView?
    let isRitEligible: Bool
    let showMuckPending: Bool
    let onRit: (Bool) -> Void
    let onRabbitHunt: () -> Void
    let onShowCards: (ShowMask, Int) -> Void

    var body: some View {
        VStack(spacing: 4) {
            if state.ritOffered && isRitEligible {
                HStack(spacing: 8) {
                    Button {
                        onRit(true)
                    } label: {
                        Text("Run It Twice: YES")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(PokerColors.emeraldAction, in: Capsule())
                    }

                    Button {
                        onRit(false)
                    } label: {
                        Text("Once")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
                    }
                }
            }

            if state.rabbitHuntAvailable {
                Button(action: onRabbitHunt) {
                    Text("Rabbit Hunt Peek")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Color(hex: 0x0A1C15).opacity(0.85), in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1))
                }
            }

            if showMuckPending {
                let isPlo = state.variant == .plo4 || (hero?.holeCards.count ?? 0) > 2
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        showChip("Show 1") { onShowCards(.first, 0) }
                        showChip("Show 2") { onShowCards(.second, 0) }
                        if isPlo {
                            showChip("Show 3") { onShowCards(.custom, 0b0100) }
                            showChip("Show 4") { onShowCards(.custom, 0b1000) }
                        }
                        showChip(isPlo ? "Show All" : "Show Both") { onShowCards(.both, 0) }
                        showChip("Muck") { onShowCards(.muck, 0) }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0x091913).opacity(0.85), in: Capsule())
                }
            }
        }
    }

    private func showChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color(hex: 0x132E23), in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.30), lineWidth: 1))
        }
    }
}

// MARK: - Circular Midnight Emerald & Champagne Gold Radial Betting Wheel

struct RadialBettingWheelView: View {
    let wheelSize: CGFloat
    let spec: RealWorldChipActionSpec
    let wedges: [RadialPresetWedge]
    let raiseMode: Bool
    let selectedRaise: Int64
    let canRaise: Bool
    let sliderFraction: Float
    let enabled: Bool
    let hapticsEnabled: Bool
    let feedback: PokerFeedbackEngine
    let coordinateSpaceName: String
    let onSliderFractionChange: (Float) -> Void
    let onStepDown: () -> Void
    let onStepUp: () -> Void
    let onSelectWedge: (RadialPresetWedge) -> Void
    let onCenterDragMove: (_ dx: CGFloat, _ dy: CGFloat, _ isMoving: Bool) -> Void
    let onCenterDragEnd: (_ dx: CGFloat, _ dy: CGFloat, _ upwardVelocityPxPerSec: CGFloat, _ wasQuickTap: Bool) -> Void

    private enum WheelDragZone {
        case none
        case centerChip
        case arcSlider
        case rimButton
    }

    @State private var activeZone: WheelDragZone = .none
    @State private var downDate: Date = Date()
    @State private var maxTravel: CGFloat = 0
    @State private var centerMoving: Bool = false
    @State private var centerScale: CGFloat = 1.0
    @State private var lastHapticBucket: Int = -1
    @State private var arcStartPos: CGPoint = .zero
    @State private var lastRimPos: CGPoint = .zero

    private let quickTapSlop: CGFloat = 14

    var body: some View {
        let labelRadius = wheelSize * 0.355
        let sideOffset = wheelSize * 0.36
        let centerChipSize = wheelSize * 0.45

        ZStack {
            // 1. Metallic casing, pockets, preset wedges & top arc slider
            Canvas { context, size in
                let cx = size.width / 2
                let cy = size.height / 2
                let center = CGPoint(x: cx, y: cy)
                let outerR = min(size.width, size.height) / 2
                let innerR = outerR * 0.48
                let ringMidR = (outerR + innerR) / 2
                let ringThick = outerR - innerR - 4

                // Deep midnight emerald & obsidian metallic casing
                let bgRect = CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2)
                context.fill(
                    Path(ellipseIn: bgRect),
                    with: .radialGradient(
                        Gradient(colors: [Color(hex: 0x1A3E2F), Color(hex: 0x0E241B), Color(hex: 0x07140F)]),
                        center: center,
                        startRadius: 0,
                        endRadius: outerR
                    )
                )

                // Crisp champagne gold outer rim
                let rimRect = bgRect.insetBy(dx: 1.5, dy: 1.5)
                context.stroke(Path(ellipseIn: rimRect), with: .color(PokerColors.gold), lineWidth: 1.8)
                context.stroke(
                    Path(ellipseIn: bgRect.insetBy(dx: 4, dy: 4)),
                    with: .color(PokerColors.gold.opacity(0.25)),
                    lineWidth: 0.8
                )

                // Left (−) and Right (+) pockets
                var leftArc = Path()
                leftArc.addArc(
                    center: center,
                    radius: ringMidR,
                    startAngle: .degrees(152),
                    endAngle: .degrees(198),
                    clockwise: false
                )
                context.stroke(leftArc, with: .color(Color(hex: 0x133327)), lineWidth: ringThick * 0.78)

                var rightArc = Path()
                rightArc.addArc(
                    center: center,
                    radius: ringMidR,
                    startAngle: .degrees(-18),
                    endAngle: .degrees(28),
                    clockwise: false
                )
                context.stroke(rightArc, with: .color(Color(hex: 0x133327)), lineWidth: ringThick * 0.78)

                // Bottom curved preset wedges
                if !wedges.isEmpty {
                    let perWedge = Double(RADIAL_WEDGE_SWEEP_DEG) / Double(wedges.count)
                    let endDeg = Double(RADIAL_WEDGE_START_DEG + RADIAL_WEDGE_SWEEP_DEG)
                    for (idx, wedge) in wedges.enumerated() {
                        let startA = endDeg - Double(idx + 1) * perWedge
                        let sweep = max(4.0, perWedge - 2.8)
                        let isSelected = wedge.isCall
                            ? !raiseMode
                            : (raiseMode && selectedRaise == wedge.amount)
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
                            with: .color(isSelected ? PokerColors.gold : Color(hex: 0x102A20)),
                            lineWidth: ringThick * 0.80
                        )
                    }
                }

                // Top Curved Arc Slider (205°...335°)
                let trackR = outerR * 0.74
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
                    with: .color(Color(hex: 0x050E0A)),
                    style: StrokeStyle(lineWidth: 8.5, lineCap: .round)
                )

                if canRaise && sliderFraction > 0.01 {
                    var fillPath = Path()
                    fillPath.addArc(
                        center: center,
                        radius: trackR,
                        startAngle: .degrees(Double(RADIAL_ARC_START_DEG)),
                        endAngle: .degrees(Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG * sliderFraction)),
                        clockwise: false
                    )
                    context.stroke(
                        fillPath,
                        with: .color(PokerColors.gold),
                        style: StrokeStyle(lineWidth: 8.5, lineCap: .round)
                    )
                }

                if canRaise {
                    let knobDeg = Double(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG * sliderFraction)
                    let knobRad = knobDeg * .pi / 180.0
                    let kx = cx + CGFloat(cos(knobRad)) * trackR
                    let ky = cy + CGFloat(sin(knobRad)) * trackR

                    let shadowR: CGFloat = 10.5
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: kx - shadowR,
                            y: ky + 1.5 - shadowR,
                            width: shadowR * 2,
                            height: shadowR * 2
                        )),
                        with: .color(Color.black.opacity(0.53))
                    )

                    let knobR: CGFloat = 9.5
                    let knobRect = CGRect(x: kx - knobR, y: ky - knobR, width: knobR * 2, height: knobR * 2)
                    context.fill(
                        Path(ellipseIn: knobRect),
                        with: .radialGradient(
                            Gradient(colors: [Color(hex: 0xFFF4CC), PokerColors.gold, Color(hex: 0x9C7224)]),
                            center: CGPoint(x: kx - 2, y: ky - 2),
                            startRadius: 0,
                            endRadius: 11
                        )
                    )
                    context.stroke(Path(ellipseIn: knobRect), with: .color(Color(hex: 0x0A1A13)), lineWidth: 1.2)
                }

                // Inner obsidian bezel ring surrounding center chip button
                let bezelR = innerR + 3
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - bezelR, y: cy - bezelR, width: bezelR * 2, height: bezelR * 2)),
                    with: .color(Color(hex: 0x050D0A))
                )
            }

            // 2. Side − and + labels
            Text("−")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(PokerColors.gold)
                .offset(x: -sideOffset, y: 2)
                .allowsHitTesting(false)

            Text("+")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(PokerColors.gold)
                .offset(x: sideOffset, y: 2)
                .allowsHitTesting(false)

            // 3. Bottom preset wedge labels
            if !wedges.isEmpty {
                let perWedge = Double(RADIAL_WEDGE_SWEEP_DEG) / Double(wedges.count)
                let endDeg = Double(RADIAL_WEDGE_START_DEG + RADIAL_WEDGE_SWEEP_DEG)
                ForEach(Array(wedges.enumerated()), id: \.offset) { idx, wedge in
                    let midAngleDeg = endDeg - (Double(idx) + 0.5) * perWedge
                    let rad = midAngleDeg * .pi / 180.0
                    let lx = CGFloat(cos(rad)) * labelRadius
                    let ly = CGFloat(sin(rad)) * labelRadius
                    let isSelected = wedge.isCall
                        ? !raiseMode
                        : (raiseMode && selectedRaise == wedge.amount)

                    Text(wedge.label)
                        .font(.system(size: 12, weight: .heavy))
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
                RingOnlyShape(innerRadiusRatio: 0.48)
                    .fill(Color.clear)
                    .contentShape(RingOnlyShape(innerRadiusRatio: 0.48))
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
                    .frame(width: wheelSize * 0.48, height: wheelSize * 0.48)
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
    }

    private func handleCenterChanged(_ value: DragGesture.Value) {
        if activeZone == .none {
            activeZone = .centerChip
            downDate = value.time
            maxTravel = 0
            centerMoving = false
            withAnimation(.easeOut(duration: 0.055)) {
                centerScale = 0.93
            }
        }
        guard activeZone == .centerChip else { return }

        let dx = value.translation.width
        let dy = value.translation.height
        let dist = hypot(dx, dy)
        maxTravel = max(maxTravel, dist)
        if !centerMoving && dist > quickTapSlop {
            centerMoving = true
        }
        if centerMoving {
            onCenterDragMove(dx, dy, true)
        }
    }

    private func handleCenterEnded(_ value: DragGesture.Value) {
        guard activeZone == .centerChip else { return }
        activeZone = .none
        withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
            centerScale = 1.0
        }
        let durationMs = max(0, Int64(value.time.timeIntervalSince(downDate) * 1000.0))
        let wasQuickTap = isQuickTap(
            durationMs: durationMs,
            maxTravelPx: Float(maxTravel),
            maxTravelThresholdPx: Float(quickTapSlop)
        )
        let upwardVel = -value.velocity.height
        onCenterDragEnd(value.translation.width, value.translation.height, upwardVel, wasQuickTap)
    }

    private func handleRingChanged(_ value: DragGesture.Value) {
        let cx = wheelSize / 2
        let cy = wheelSize / 2
        let pos = value.location
        let dx = pos.x - cx
        let dy = pos.y - cy
        let angleDeg = Float(((atan2(Double(dy), Double(dx)) * 180.0 / .pi) + 360.0).truncatingRemainder(dividingBy: 360.0))

        if activeZone == .none {
            if canRaise, let initFrac = computeArcFractionFromAngle(angleDeg) {
                activeZone = .arcSlider
                onSliderFractionChange(initFrac)
                lastHapticBucket = Int((initFrac * 12).rounded())
            } else {
                activeZone = .rimButton
                lastRimPos = pos
            }
        } else if activeZone == .arcSlider {
            if let frac = computeArcFractionFromAngle(angleDeg) {
                onSliderFractionChange(frac)
                let bucket = Int((frac * 12).rounded())
                if bucket != lastHapticBucket {
                    lastHapticBucket = bucket
                    feedback.playDetent(playHaptic: hapticsEnabled)
                }
            }
        } else if activeZone == .rimButton {
            lastRimPos = pos
        }
    }

    private func handleRingEnded(_ value: DragGesture.Value) {
        defer { activeZone = .none }
        guard activeZone == .rimButton else { return }
        let cx = wheelSize / 2
        let cy = wheelSize / 2
        let outerR = wheelSize / 2
        let innerR = outerR * 0.48
        let pos = value.location
        let dx = pos.x - cx
        let dy = pos.y - cy
        let r = hypot(dx, dy)
        guard r >= innerR * 0.85 && r <= outerR * 1.15 else { return }

        let a = Float(((atan2(Double(dy), Double(dx)) * 180.0 / .pi) + 360.0).truncatingRemainder(dividingBy: 360.0))
        let wedgeIdx = computeRadialWedgeIndex(a, wedgeCount: wedges.count)
        if wedgeIdx >= 0 && wedgeIdx < wedges.count {
            onSelectWedge(wedges[wedgeIdx])
        } else if a >= 148 && a <= 205 {
            onStepDown()
        } else if a <= 32 || a >= 335 {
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
        let gradColors: [Color] = {
            switch spec.actionKind {
            case .allIn:
                return [Color(hex: 0x8B1D24), Color(hex: 0x4D0D12)]
            case .raiseTo, .bet:
                return [Color(hex: 0x2B220D), Color(hex: 0x151005)]
            default:
                return [Color(hex: 0x124633), Color(hex: 0x08241A)]
            }
        }()
        let borderColor: Color = {
            switch spec.actionKind {
            case .allIn: return PokerColors.crimsonFold
            case .raiseTo, .bet: return PokerColors.gold
            default: return Color(hex: 0x22C55E)
            }
        }()
        let titleColor: Color = {
            switch spec.actionKind {
            case .allIn: return Color(hex: 0xFFD6D9)
            case .raiseTo, .bet: return PokerColors.gold
            default: return Color(hex: 0x86EFAC)
            }
        }()

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: gradColors,
                        center: .center,
                        startRadius: 0,
                        endRadius: size / 2
                    )
                )
            Circle()
                .strokeBorder(borderColor, lineWidth: 3)

            VStack(spacing: 1) {
                Text(spec.title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                Text(spec.amountLabel)
                    .font(.system(size: 16.5, weight: .black))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 6)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Quick Buttons One-Handed Mode Components

struct HeroZoneView: View {
    let state: TableUiState
    let displayPrefs: GameplayDisplayPrefs
    let feedback: PokerFeedbackEngine
    let onRit: (Bool) -> Void
    let onShowCards: (ShowMask, Int) -> Void
    let onRabbitHunt: () -> Void
    let onFoldByMuck: () -> Void
    let onOpenTopUp: () -> Void

    var body: some View {
        if let hero = state.heroSeat {
            let isRitEligible = state.ritEligibleSeats.isEmpty || state.ritEligibleSeats.contains(hero.seat)
            let hasCardsInHand = !hero.holeCards.isEmpty || hero.holeCardCount > 0
            let heroAlreadyShown = state.showdownRevealedSeats.contains(hero.seat)
            let showMuckPending = state.street == .showdown &&
                hasCardsInHand &&
                !heroAlreadyShown &&
                state.showMuckDecidedHandId != state.handId
            let heroMucked = state.street == .showdown &&
                state.showMuckDecidedHandId == state.handId &&
                state.showMuckChoice == .muck
            let showRebuy = hero.stack == 0 &&
                !state.isHeroTurn &&
                !state.isPaused &&
                !state.tableTerminated &&
                (state.street == .waiting || state.street == .showdown)

            VStack(spacing: 6) {
                ContextualTablePromptsView(
                    state: state,
                    hero: hero,
                    isRitEligible: isRitEligible,
                    showMuckPending: showMuckPending,
                    onRit: onRit,
                    onRabbitHunt: onRabbitHunt,
                    onShowCards: onShowCards
                )

                if showRebuy {
                    Button(action: onOpenTopUp) {
                        Text("Rebuy Chips")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }

                if !hero.holeCards.isEmpty {
                    let heroWinningCards: Set<Int> = (state.winningSeatIndices.contains(hero.seat) && !state.winningCardsAll.isEmpty)
                        ? state.winningCardsAll
                        : []
                    let visibility = resolveHeroShowdownCardVisibility(
                        hideByDefaultPref: (state.isAllInRunout && hero.status != .folded) ? false : displayPrefs.hideHoleCardsByDefault,
                        heroAlreadyShown: heroAlreadyShown,
                        showMuckChoice: state.showMuckChoice,
                        decidedThisHand: state.street == .showdown && state.showMuckDecidedHandId == state.handId,
                        hasWinningCombo: !heroWinningCards.isEmpty,
                        showMuckCustomMask: state.showMuckCustomMask
                    )
                    let toCall = max(0, state.currentBet - hero.streetBet)
                    let canDragToFold = displayPrefs.controlMode == .realWorld &&
                        state.isHeroTurn &&
                        toCall > 0 &&
                        state.pendingActionMsgId == nil

                    PeekableHoleCardTrayView(
                        cards: hero.holeCards,
                        handId: state.handId,
                        hideByDefault: visibility.hideByDefault,
                        dimmed: heroMucked,
                        fourColorDeck: displayPrefs.fourColorDeck,
                        hapticsEnabled: displayPrefs.hapticsEnabled,
                        soundEnabled: displayPrefs.soundEffectsEnabled,
                        feedback: feedback,
                        canDragToFold: canDragToFold,
                        onFoldByMuck: onFoldByMuck,
                        highlightedCards: heroWinningCards,
                        forcedRevealedIndices: visibility.shownIndices
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 104, alignment: .bottom)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }
}

struct IdleActionDockFooterView: View {
    let state: TableUiState

    var body: some View {
        let actingName: String? = state.actingSeat.flatMap { seatIdx in
            let raw = state.seats.first { $0.seat == seatIdx }?.displayName ?? ""
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? "Seat \(seatIdx + 1)" : clean
        }
        let statusText: String = {
            if state.tableTerminated { return "Table closed" }
            if state.isPaused { return "Table paused" }
            if state.heroSeat == nil { return "Tap any '+ Sit' seat to join the table" }
            if let actingName { return "Waiting for \(actingName) to act..." }
            if state.street == .showdown { return "Hand complete • Next hand dealing shortly" }
            if state.seatedCount < 2 { return "Waiting for another player to sit..." }
            return "Waiting for next hand..."
        }()
        let showPulse = actingName != nil && !state.isPaused && !state.tableTerminated

        HStack(spacing: 8) {
            if showPulse {
                Circle()
                    .fill(PokerColors.gold)
                    .frame(width: 7, height: 7)
            }
            Text(statusText)
                .font(PokerTypography.labelMedium)
                .foregroundStyle(PokerColors.textMuted)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(hex: 0x0B1C16).opacity(0.60), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.surfaceElevated, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

struct OneHandedActionBarView: View {
    let state: TableUiState
    let displayPrefs: GameplayDisplayPrefs
    let onAction: (ActionKind, Int64) -> Void

    @State private var sliderValue: Double = 0

    var body: some View {
        if let hero = state.heroSeat {
            let toCall = max(0, state.currentBet - hero.streetBet)
            let maxStackTotal = hero.stack + hero.streetBet
            let maxTotal = computeMaxLegalStreetBet(
                variant: state.variant,
                currentBet: state.currentBet,
                playerStreetBet: hero.streetBet,
                heroStack: hero.stack,
                potTotal: state.potTotal
            )
            let allowAllIn = maxTotal >= maxStackTotal
            let minRaise = min(maxTotal, max(state.minRaiseTo, state.currentBet + state.bigBlind))
            let canRaise = maxTotal > state.currentBet
            let bbStep = max(1, state.bigBlind)
            let selectedRaise = min(maxTotal, max(minRaise, Int64(sliderValue.rounded())))
            let presets = computeBetSizingPresets(
                street: state.street,
                currentBet: state.currentBet,
                potTotal: state.potTotal,
                bigBlind: state.bigBlind,
                minRaise: minRaise,
                maxTotal: maxTotal,
                allowAllIn: allowAllIn,
                variant: state.variant,
                playerStreetBet: hero.streetBet
            )
            let isPending = state.pendingActionMsgId != nil
            let canFold = toCall > 0

            VStack(spacing: 8) {
                if canRaise {
                    HStack(spacing: 5) {
                        ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                            let isSelected = selectedRaise == preset.amount
                            Button {
                                sliderValue = Double(preset.amount)
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(isSelected ? Color(hex: 0x0A1611) : PokerColors.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? PokerColors.gold : Color(hex: 0x132D22))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(isSelected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1)
                                    )
                            }
                        }
                    }

                    if maxTotal > minRaise {
                        HStack(spacing: 6) {
                            Button {
                                sliderValue = Double(min(maxTotal, max(minRaise, selectedRaise - bbStep)))
                            } label: {
                                Text("−")
                                    .font(.system(size: 18, weight: .black))
                                    .foregroundStyle(PokerColors.gold)
                                    .frame(width: 40, height: 34)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                                    )
                            }

                            Slider(
                                value: Binding(
                                    get: { min(Double(maxTotal), max(Double(minRaise), sliderValue)) },
                                    set: { sliderValue = $0 }
                                ),
                                in: Double(minRaise)...Double(maxTotal)
                            )
                            .tint(PokerColors.gold)

                            Button {
                                sliderValue = Double(min(maxTotal, max(minRaise, selectedRaise + bbStep)))
                            } label: {
                                Text("+")
                                    .font(.system(size: 18, weight: .black))
                                    .foregroundStyle(PokerColors.gold)
                                    .frame(width: 40, height: 34)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1)
                                    )
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        onAction(.fold, 0)
                    } label: {
                        Text("Fold")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(canFold ? Color.white : PokerColors.textMuted.opacity(0.5))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(canFold ? PokerColors.crimsonFold : PokerColors.surfaceElevated)
                            )
                    }
                    .disabled(!canFold || isPending)

                    Button {
                        if toCall == 0 {
                            onAction(.check, 0)
                        } else {
                            onAction(.call, min(toCall, hero.stack))
                        }
                    } label: {
                        let callAmt = min(toCall, hero.stack)
                        let callText = toCall == 0
                            ? "Check"
                            : "Call \(formatChipAmount(chips: callAmt, bigBlind: bbStep, displayInBigBlinds: displayPrefs.displayInBigBlinds))"
                        Text(callText)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(PokerColors.callSlate)
                            )
                    }
                    .disabled(isPending)

                    if canRaise {
                        let isAllIn = selectedRaise >= maxStackTotal
                        let actionKind: ActionKind = isAllIn ? .allIn : (state.currentBet == 0 ? .bet : .raiseTo)
                        let formattedRaise = formatChipAmount(
                            chips: isAllIn ? maxStackTotal : selectedRaise,
                            bigBlind: bbStep,
                            displayInBigBlinds: displayPrefs.displayInBigBlinds
                        )
                        let actionLabel: String = isAllIn
                            ? "All-In \(formattedRaise)"
                            : (state.currentBet == 0 ? "Bet \(formattedRaise)" : "Raise \(formattedRaise)")

                        Button {
                            onAction(actionKind, selectedRaise)
                        } label: {
                            Text(actionLabel)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(PokerColors.emeraldAction)
                                )
                        }
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1.2)
                        .disabled(isPending)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 20,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 20,
                    style: .continuous
                )
                .fill(PokerColors.surfaceDark)
            )
            .onAppear {
                sliderValue = Double(minRaise)
            }
            .onChange(of: state.handId) { _, _ in
                sliderValue = Double(minRaise)
            }
            .onChange(of: state.turnToken) { _, _ in
                sliderValue = Double(minRaise)
            }
            .onChange(of: minRaise) { _, newMin in
                if Int64(sliderValue.rounded()) < newMin || Int64(sliderValue.rounded()) > maxTotal {
                    sliderValue = Double(newMin)
                }
            }
        }
    }
}

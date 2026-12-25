import ClubPokerCore
import SwiftUI
import UIKit

struct PeekableHoleCardTrayView: View {
    let cards: [PokerCard]
    let handId: UInt64
    let hideByDefault: Bool
    let dimmed: Bool
    let fourColorDeck: Bool
    let hapticsEnabled: Bool
    var soundEnabled: Bool = true
    var feedback: PokerFeedbackEngine = .shared
    var canDragToFold: Bool = false
    var onFoldByMuck: () -> Void = {}
    var onFoldByMuckKinematics: ((FoldGestureKinematics) -> Void)? = nil
    var canDoubleTapCheck: Bool = false
    var onDoubleTapCheck: () -> Void = {}
    var allowQuickTapToggle: Bool = false
    var highlightedCards: Set<Int> = []
    var forcedRevealedIndices: Set<Int> = []
    var cardWidth: CGFloat? = nil
    var cardHeight: CGFloat? = nil
    var cardSpacing: CGFloat? = nil
    var fanAngleDeg: Double? = nil
    var showPeekHint: Bool = true
    var showFoldCue: Bool = true
    var handStrengthLabel: String? = nil
    var selectableForShow: Bool = false
    var selectedShowMask: Int = 0
    var alreadyShownMask: Int = 0
    var onToggleShowCardIndex: ((Int) -> Void)? = nil
    var onCardInteractionChanged: (_ peekProgress: CGFloat, _ isFolding: Bool) -> Void = { _, _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var peekProgress: CGFloat = 0
    @State private var tapToggledOpen: Bool = false
    @State private var muckOffsetX: CGFloat = 0
    @State private var muckOffsetY: CGFloat = 0
    @State private var muckRotDeg: Double = 0
    @State private var muckSplay: CGFloat = 0
    @State private var muckAlpha: CGFloat = 1
    @State private var checkKnockScale: CGFloat = 1
    @State private var peelCorner: PeelCorner = .bottomRight
    @State private var hasPeekedThisHand: Bool = false
    @State private var muckDragging: Bool = false
    @State private var muckCommitted: Bool = false
    @State private var isFoldExiting: Bool = false
    @State private var lastQuickTapReleaseMs: Int64 = 0

    // Gesture tracking state
    @State private var gestureActive: Bool = false
    @State private var downDate: Date = Date()
    @State private var maxTravelPx: CGFloat = 0
    @State private var dragging: Bool = false
    @State private var holdPeekActive: Bool = false
    @State private var hapticFired: Bool = false
    @State private var muckHapticFired: Bool = false
    @State private var holdTask: Task<Void, Never>? = nil
    @State private var rowWidth: CGFloat = 180
    @State private var downLocalX: CGFloat = 0
    @State private var downContainerWidth: CGFloat = 180

    private let quickTapSlopPx: CGFloat = 20
    private let holdMoveSlopPx: CGFloat = 22
    private let muckEngagePx: CGFloat = 28
    private let muckCommitPx: CGFloat = 88
    private let muckFlickVelPxPerSec: CGFloat = 480
    private let muckFlickMinDistPx: CGFloat = 26
    private let muckFlyPx: CGFloat = 210
    private let holdPeelTarget: CGFloat = 0.88

    var body: some View {
        if cards.isEmpty {
            EmptyView()
        } else {
            let isTwoCard = cards.count == 2
            let resolvedW = cardWidth ?? (isTwoCard ? 66 : 48)
            let resolvedH = cardHeight ?? (isTwoCard ? 94 : 68)
            let resolvedSpacing = cardSpacing ?? (isTwoCard ? 8 : 5)
            let baseFan = fanAngleDeg ?? (isTwoCard ? 3.5 : 0)
            let midIdx = Double(cards.count - 1) / 2.0
            let orderedCards = orderHoleCardsForDisplay(cards)

            ZStack(alignment: .bottom) {
                VStack(spacing: 3) {
                    ZStack {
                        HStack(spacing: resolvedSpacing) {
                            ForEach(Array(orderedCards.enumerated()), id: \.offset) { displayIdx, entry in
                                let idx = entry.originalIndex
                                let card = entry.card
                                let tilt: Double = {
                                    guard cards.count > 1 && baseFan > 0 else { return 0 }
                                    let norm = (Double(displayIdx) - midIdx) / max(1.0, midIdx)
                                    return norm * baseFan
                                }()
                                let arcDropY: CGFloat = {
                                    guard cards.count > 1 && baseFan > 4 else { return 0 }
                                    let norm = abs(Double(displayIdx) - midIdx) / max(1.0, midIdx)
                                    return CGFloat(norm * 6.0)
                                }()
                                let hasHighlight = !highlightedCards.isEmpty
                                let inCombo = hasHighlight && highlightedCards.contains(card.raw)
                                let comboDimmed = hasHighlight && !inCombo
                                let isForcedRevealed = forcedRevealedIndices.contains(idx)
                                let isSelectedToShow = selectableForShow && ((selectedShowMask & (1 << idx)) != 0)
                                let isAlreadyShown = (alreadyShownMask & (1 << idx)) != 0
                                let cardProgress: CGFloat = ((!hideByDefault && !muckDragging && !isFoldExiting) || isForcedRevealed || isSelectedToShow || isAlreadyShown) ? 1.0 : peekProgress
                                let cardNorm: CGFloat = {
                                    guard cards.count > 1 else { return 0 }
                                    return CGFloat((Double(displayIdx) - midIdx) / max(1.0, midIdx))
                                }()

                                PeelableHoleCardView(
                                    card: card,
                                    animKey: "\(handId)_hero_\(idx)_\(card.raw)",
                                    peekProgress: cardProgress,
                                    peelCorner: peelCorner,
                                    showCornerCue: false,
                                    showTopRightIndex: isTwoCard && displayIdx == cards.count - 1,
                                    highlighted: inCombo || isSelectedToShow,
                                    isMultiCard: !isTwoCard,
                                    width: resolvedW,
                                    height: resolvedH,
                                    dimmed: dimmed,
                                    fourColorDeck: fourColorDeck,
                                    delayMs: idx * 65,
                                    rotationDeg: tilt
                                )
                                .overlay(alignment: .top) {
                                    if isSelectedToShow {
                                        Text("SHOW")
                                            .font(.system(size: 8.5, weight: .black))
                                            .foregroundStyle(PokerColors.onGold)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(PokerColors.gold, in: Capsule())
                                            .rotationEffect(.degrees(tilt))
                                            .offset(y: -7)
                                    } else if isAlreadyShown {
                                        Text("SHOWN")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(Color.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color(hex: 0x166534), in: Capsule())
                                            .rotationEffect(.degrees(tilt))
                                            .offset(y: -7)
                                    }
                                }
                                .offset(
                                    x: cardNorm * muckSplay * 14,
                                    y: arcDropY + (inCombo ? -6 : 0) + (isSelectedToShow ? -10 : 0) + CGFloat(abs(displayIdx)) * muckSplay * 10
                                )
                                .rotationEffect(.degrees(Double(cardNorm * muckSplay * 12)))
                                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isSelectedToShow)
                                .opacity(comboDimmed ? 0.45 : 1.0)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                        .background(
                            GeometryReader { proxy in
                                Color.clear
                                    .onAppear { rowWidth = proxy.size.width }
                                    .onChange(of: proxy.size.width) { _, w in rowWidth = w }
                            }
                        )
                        .allowsHitTesting(false)
                        .offset(x: muckOffsetX, y: muckOffsetY)
                        .scaleEffect(muckShrinkScale * checkKnockScale)
                        .rotationEffect(.degrees(muckRotDeg))
                        .opacity(muckAlpha)
                    }
                    .overlay(alignment: .bottom) {
                        let cardsRevealed = !hideByDefault ||
                            tapToggledOpen ||
                            peekProgress >= 0.5 ||
                            !forcedRevealedIndices.isEmpty ||
                            alreadyShownMask != 0
                        if let label = handStrengthLabel,
                           !label.isEmpty,
                           cardsRevealed,
                           !muckDragging
                        {
                            Text(label)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 2.5)
                                .background(Color(hex: 0x071711).opacity(0.88), in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 0.9)
                                )
                                .offset(y: 4)
                                .allowsHitTesting(false)
                                .accessibilityIdentifier("table_hand_strength_pill")
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .top) {
                        if showFoldCue && canDragToFold && !muckDragging && !holdPeekActive {
                            Text("↑ FOLD")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(PokerColors.textMuted.opacity(0.85))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 1.5)
                                .background(Color.black.opacity(0.32), in: Capsule())
                                .offset(y: -18)
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay {
                        HoleCardTouchOverlayView(
                            onTouchDown: { localX, containerWidth in
                                handleTouchDown(localX: localX, containerWidth: containerWidth)
                            },
                            onTouchMoved: { dx, dy, velocityY in
                                handleTouchMoved(dx: dx, dy: dy, cardHeightPx: resolvedH)
                                _ = velocityY
                            },
                            onTouchEnded: { dx, dy, velocityX, velocityY, durationMs, cancelled in
                                handleTouchEnded(
                                    dx: dx,
                                    dy: dy,
                                    velocityX: velocityX,
                                    upwardVelocityPxPerSec: -velocityY,
                                    durationMs: durationMs,
                                    cancelled: cancelled
                                )
                            }
                        )
                    }

                    if showPeekHint && hideByDefault && !hasPeekedThisHand && !tapToggledOpen {
                        Text("Tap & hold cards to peek")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(PokerColors.textMuted)
                            .transition(.opacity)
                    }
                }

                if muckDragging {
                    Text(muckCommitted ? "✓ Release to fold" : "↑ Slide up to fold")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(muckCommitted ? PokerColors.crimsonFold : Color(hex: 0x2A0E12).opacity(0.88))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(muckCommitted ? Color.white : PokerColors.crimsonFold, lineWidth: 1.5)
                        )
                        .offset(y: -(resolvedH + 4))
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .onAppear {
                syncRestingPeek(animated: false)
                onCardInteractionChanged(activePeekInteractionProgress, muckDragging)
            }
            .onDisappear {
                onCardInteractionChanged(0, false)
            }
            .onChange(of: handId) { _, _ in
                resetForNewHand()
            }
            .onChange(of: hideByDefault) { _, _ in
                tapToggledOpen = false
                syncRestingPeek(animated: true)
                onCardInteractionChanged(activePeekInteractionProgress, muckDragging)
            }
            .onChange(of: peekProgress) { _, _ in
                onCardInteractionChanged(activePeekInteractionProgress, muckDragging)
            }
            .onChange(of: holdPeekActive) { _, _ in
                onCardInteractionChanged(activePeekInteractionProgress, muckDragging)
            }
            .onChange(of: tapToggledOpen) { _, _ in
                onCardInteractionChanged(activePeekInteractionProgress, muckDragging)
            }
            .onChange(of: muckDragging) { _, isFoldDrag in
                onCardInteractionChanged(activePeekInteractionProgress, isFoldDrag)
            }
        }
    }

    private var activePeekInteractionProgress: CGFloat {
        CGFloat(
            computeActiveCardPeekInteraction(
                hideByDefault: hideByDefault,
                tapToggledOpen: tapToggledOpen,
                isHoldingPeek: holdPeekActive,
                peekProgress: Float(peekProgress)
            )
        )
    }

    private var muckShrinkScale: CGFloat {
        if muckOffsetY < 0 {
            return max(0.68, min(1.0, 1.0 + (muckOffsetY / (muckFlyPx * 3.2))))
        }
        return 1.0
    }

    private func resetForNewHand() {
        holdTask?.cancel()
        holdTask = nil
        gestureActive = false
        holdPeekActive = false
        dragging = false
        tapToggledOpen = false
        hasPeekedThisHand = false
        muckDragging = false
        muckCommitted = false
        isFoldExiting = false
        lastQuickTapReleaseMs = 0
        muckOffsetX = 0
        muckOffsetY = 0
        muckRotDeg = 0
        muckSplay = 0
        muckAlpha = 1
        checkKnockScale = 1
        syncRestingPeek(animated: false)
        onCardInteractionChanged(0, false)
    }

    private func syncRestingPeek(animated: Bool) {
        let target: CGFloat = (hideByDefault && !tapToggledOpen) ? 0.0 : 1.0
        if animated {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.92)) {
                peekProgress = target
            }
        } else {
            peekProgress = target
        }
    }

    private func handleTouchDown(localX: CGFloat, containerWidth: CGFloat) {
        let effectiveHide = hideByDefault && !tapToggledOpen
        guard effectiveHide || canDragToFold || canDoubleTapCheck || selectableForShow || (allowQuickTapToggle && hideByDefault) else {
            return
        }

        let widthForCorner = containerWidth > 1 ? containerWidth : rowWidth
        downLocalX = localX
        downContainerWidth = widthForCorner
        gestureActive = true
        downDate = Date()
        maxTravelPx = 0
        dragging = false
        holdPeekActive = false
        hapticFired = false
        muckHapticFired = false
        peelCorner = localX < widthForCorner * 0.42 ? .bottomLeft : .bottomRight

        if effectiveHide {
            holdTask?.cancel()
            holdTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 130_000_000)
                guard !Task.isCancelled, gestureActive, !dragging, hideByDefault && !tapToggledOpen else { return }
                holdPeekActive = true
                hasPeekedThisHand = true
                if !hapticFired {
                    hapticFired = true
                    feedback.play(.cardPeek, playSound: soundEnabled, playHaptic: hapticsEnabled)
                }
                let targetPeel: CGFloat = cards.count <= 2 ? holdPeelTarget : 1.0
                withAnimation(.easeOut(duration: 0.16)) {
                    peekProgress = targetPeel
                }
            }
        }
    }

    private func handleTouchMoved(dx: CGFloat, dy: CGFloat, cardHeightPx: CGFloat) {
        _ = cardHeightPx
        guard gestureActive else { return }

        let dist = hypot(dx, dy)
        maxTravelPx = max(maxTravelPx, dist)

        let upward = max(0, -dy)
        let isStraightUpwardMuck = canDragToFold &&
            upward >= muckEngagePx &&
            upward >= abs(dx) * 1.15

        if !dragging && !holdPeekActive && dist > holdMoveSlopPx {
            dragging = true
            holdTask?.cancel()
            holdTask = nil
        }

        if isStraightUpwardMuck || (muckDragging && canDragToFold && upward > holdMoveSlopPx) {
            holdPeekActive = false
            holdTask?.cancel()
            holdTask = nil
            dragging = true
            let wasMucking = muckDragging
            muckDragging = true
            let committed = isCardMuckCommitted(dragY: Float(dy), thresholdPx: Float(muckCommitPx))
            muckCommitted = committed
            if committed && !muckHapticFired {
                muckHapticFired = true
                feedback.play(.dragThreshold, playSound: soundEnabled, playHaptic: hapticsEnabled)
            } else if !committed {
                muckHapticFired = false
            }

            let glideY = -min(muckFlyPx * 0.85, max(0, upward - muckEngagePx * 0.7))
            let glideX = min(64, max(-64, dx * 0.42))
            let bankDeg = Double(min(11, max(-11, glideX / 6.5)))
            if !wasMucking && peekProgress > 0.02 {
                withAnimation(.easeOut(duration: 0.09)) {
                    peekProgress = 0
                }
            }
            muckOffsetX = reduceMotion ? 0 : glideX
            muckOffsetY = glideY
            muckRotDeg = reduceMotion ? 0 : bankDeg
        } else if muckDragging {
            muckDragging = false
            muckCommitted = false
            muckOffsetX = 0
            muckOffsetY = 0
            muckRotDeg = 0
            muckSplay = 0
            syncRestingPeek(animated: true)
        }
    }

    private func handleTouchEnded(
        dx: CGFloat,
        dy: CGFloat,
        velocityX: CGFloat,
        upwardVelocityPxPerSec: CGFloat,
        durationMs: Int64,
        cancelled: Bool
    ) {
        holdTask?.cancel()
        holdTask = nil
        let wasGestureActive = gestureActive
        let wasHoldPeek = holdPeekActive
        gestureActive = false
        holdPeekActive = false
        dragging = false

        if cancelled || !wasGestureActive {
            muckDragging = false
            muckCommitted = false
            lastQuickTapReleaseMs = 0
            withAnimation(.spring(response: 0.28, dampingFraction: 0.90)) {
                muckOffsetX = 0
                muckOffsetY = 0
                muckRotDeg = 0
                muckSplay = 0
            }
            syncRestingPeek(animated: true)
            return
        }

        let shouldFold = canDragToFold && (
            isCardMuckCommitted(dragY: Float(dy), thresholdPx: Float(muckCommitPx)) ||
            isCardMuckFlick(
                dx: Float(dx),
                dy: Float(dy),
                upwardVelocityPxPerSec: Float(upwardVelocityPxPerSec),
                velocityThresholdPxPerSec: Float(muckFlickVelPxPerSec),
                minUpwardDistancePx: Float(muckFlickMinDistPx)
            )
        )

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let quickTapEligible = isQuickTap(
            durationMs: durationMs,
            maxTravelPx: Float(maxTravelPx),
            maxTravelThresholdPx: Float(quickTapSlopPx)
        )
        let wasQuickTapForCheck = !shouldFold && quickTapEligible
        let wasQuickTap = !shouldFold && !wasHoldPeek && quickTapEligible

        muckDragging = false
        muckCommitted = false
        isFoldExiting = false

        if shouldFold {
            lastQuickTapReleaseMs = 0
            isFoldExiting = true
            let kin = classifyFoldGesture(
                dxDp: Float(dx),
                dyDp: Float(dy),
                vxDpPerSec: Float(velocityX),
                vyDpPerSec: Float(-upwardVelocityPxPerSec),
                fromButton: false
            )
            feedback.play(resolveFoldFeedbackCue(kin), playSound: soundEnabled, playHaptic: hapticsEnabled)
            let exitSec = Double(kin.exitDurationMs) / 1000.0
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.14)) {
                    muckAlpha = 0
                }
            } else {
                let targetX = muckOffsetX + CGFloat(kin.angleNorm * (68 + kin.intensity * 72))
                let targetY = -muckFlyPx * CGFloat(1.0 + kin.intensity * 0.25)
                let whipBonus: Double = kin.style == .powerWhip ? (kin.angleNorm >= 0 ? 14 : -14) : 0
                let targetRot = Double(kin.angleNorm * (18 + kin.intensity * 26)) + whipBonus
                let targetSplay = CGFloat(0.25 + kin.intensity * 0.75)
                withAnimation(.easeIn(duration: exitSec)) {
                    muckOffsetX = targetX
                    muckOffsetY = targetY
                    muckRotDeg = targetRot
                    muckAlpha = 0
                }
                withAnimation(.easeOut(duration: exitSec)) {
                    muckSplay = targetSplay
                }
            }
            Task { @MainActor in
                let delayNs = UInt64((reduceMotion ? 0.145 : exitSec + 0.01) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: delayNs)
                onFoldByMuckKinematics?(kin)
                onFoldByMuck()
                muckOffsetX = 0
                muckOffsetY = 0
                muckRotDeg = 0
                muckSplay = 0
                muckAlpha = 1
                isFoldExiting = false
                syncRestingPeek(animated: false)
            }
        } else if wasQuickTapForCheck && canDoubleTapCheck {
            if isDoubleTapWithinWindow(previousTapReleaseMs: lastQuickTapReleaseMs, currentTapReleaseMs: nowMs) {
                lastQuickTapReleaseMs = 0
                feedback.play(.checkKnock, playSound: soundEnabled, playHaptic: hapticsEnabled)
                withAnimation(.easeOut(duration: 0.06)) {
                    checkKnockScale = 0.93
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 60_000_000)
                    withAnimation(.easeOut(duration: 0.07)) { checkKnockScale = 1.03 }
                    try? await Task.sleep(nanoseconds: 70_000_000)
                    withAnimation(.easeOut(duration: 0.07)) { checkKnockScale = 1.0 }
                }
                onDoubleTapCheck()
            } else {
                lastQuickTapReleaseMs = nowMs
                withAnimation(.easeOut(duration: 0.05)) { checkKnockScale = 0.97 }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    withAnimation(.easeOut(duration: 0.06)) { checkKnockScale = 1.0 }
                }
            }
            syncRestingPeek(animated: true)
        } else if wasQuickTap && selectableForShow {
            lastQuickTapReleaseMs = 0
            let orderedCards = orderHoleCardsForDisplay(cards)
            let w = max(1, downContainerWidth)
            let displayIdx = min(orderedCards.count - 1, max(0, Int((downLocalX / w) * CGFloat(orderedCards.count))))
            let idx = orderedCards[displayIdx].originalIndex
            if (alreadyShownMask & (1 << idx)) == 0 {
                feedback.playDetent(playHaptic: hapticsEnabled)
                onToggleShowCardIndex?(idx)
            }
            syncRestingPeek(animated: true)
        } else if wasQuickTap && allowQuickTapToggle && hideByDefault {
            lastQuickTapReleaseMs = 0
            tapToggledOpen.toggle()
            hasPeekedThisHand = true
            feedback.play(.cardPeek, playSound: soundEnabled, playHaptic: hapticsEnabled)
            syncRestingPeek(animated: true)
        } else {
            lastQuickTapReleaseMs = 0
            withAnimation(.spring(response: 0.28, dampingFraction: 0.90)) {
                muckOffsetX = 0
                muckOffsetY = 0
                muckRotDeg = 0
                muckSplay = 0
            }
            syncRestingPeek(animated: true)
        }
    }
}

final class HoleCardTouchUIView: UIView {
    var onTouchDown: ((_ localX: CGFloat, _ containerWidth: CGFloat) -> Void)?
    var onTouchMoved: ((_ dx: CGFloat, _ dy: CGFloat, _ velocityY: CGFloat) -> Void)?
    var onTouchEnded: ((_ dx: CGFloat, _ dy: CGFloat, _ velocityX: CGFloat, _ velocityY: CGFloat, _ durationMs: Int64, _ cancelled: Bool) -> Void)?

    private weak var activeTouch: UITouch?
    private var startPoint: CGPoint = .zero
    private var startTime: TimeInterval = 0
    private var lastPoint: CGPoint = .zero
    private var lastTime: TimeInterval = 0
    private var currentVelocityX: CGFloat = 0
    private var currentVelocityY: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = true
        isMultipleTouchEnabled = false
        isExclusiveTouch = true
        accessibilityIdentifier = "HoleCardTouchSurface"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        let coordView = window ?? superview ?? self
        let pt = touch.location(in: coordView)
        startPoint = pt
        lastPoint = pt
        startTime = touch.timestamp
        lastTime = touch.timestamp
        currentVelocityX = 0
        currentVelocityY = 0

        let localX = touch.location(in: self).x
        onTouchDown?(localX, bounds.width)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        let coordView = window ?? superview ?? self
        let pt = touch.location(in: coordView)
        let dt = touch.timestamp - lastTime
        if dt > 0.001 {
            let instantVx = (pt.x - lastPoint.x) / CGFloat(dt)
            let instantVy = (pt.y - lastPoint.y) / CGFloat(dt)
            currentVelocityX = currentVelocityX * 0.35 + instantVx * 0.65
            currentVelocityY = currentVelocityY * 0.35 + instantVy * 0.65
            lastPoint = pt
            lastTime = touch.timestamp
        }
        onTouchMoved?(pt.x - startPoint.x, pt.y - startPoint.y, currentVelocityY)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches, cancelled: true)
    }

    private func finishTouches(_ touches: Set<UITouch>, cancelled: Bool) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        let coordView = window ?? superview ?? self
        let pt = touch.location(in: coordView)
        let dt = touch.timestamp - lastTime
        if dt > 0.001 && dt < 0.15 {
            let instantVx = (pt.x - lastPoint.x) / CGFloat(dt)
            let instantVy = (pt.y - lastPoint.y) / CGFloat(dt)
            currentVelocityX = currentVelocityX * 0.35 + instantVx * 0.65
            currentVelocityY = currentVelocityY * 0.35 + instantVy * 0.65
        } else if dt >= 0.15 {
            currentVelocityX = 0
            currentVelocityY = 0
        }
        let durationMs = max(0, Int64((touch.timestamp - startTime) * 1000.0))
        let dx = pt.x - startPoint.x
        let dy = pt.y - startPoint.y
        let finalVelX = currentVelocityX
        let finalVelY = currentVelocityY

        activeTouch = nil
        currentVelocityX = 0
        currentVelocityY = 0
        onTouchEnded?(dx, dy, finalVelX, finalVelY, durationMs, cancelled)
    }
}

private struct HoleCardTouchOverlayView: UIViewRepresentable {
    let onTouchDown: (_ localX: CGFloat, _ containerWidth: CGFloat) -> Void
    let onTouchMoved: (_ dx: CGFloat, _ dy: CGFloat, _ velocityY: CGFloat) -> Void
    let onTouchEnded: (_ dx: CGFloat, _ dy: CGFloat, _ velocityX: CGFloat, _ velocityY: CGFloat, _ durationMs: Int64, _ cancelled: Bool) -> Void

    func makeUIView(context: Context) -> HoleCardTouchUIView {
        let view = HoleCardTouchUIView()
        view.onTouchDown = onTouchDown
        view.onTouchMoved = onTouchMoved
        view.onTouchEnded = onTouchEnded
        return view
    }

    func updateUIView(_ uiView: HoleCardTouchUIView, context: Context) {
        uiView.onTouchDown = onTouchDown
        uiView.onTouchMoved = onTouchMoved
        uiView.onTouchEnded = onTouchEnded
    }
}

// MARK: - Single Peelable Card

private struct PeelableHoleCardView: View {
    let card: PokerCard
    let animKey: String
    let peekProgress: CGFloat
    let peelCorner: PeelCorner
    let showCornerCue: Bool
    var showTopRightIndex: Bool = false
    var highlighted: Bool = false
    var isMultiCard: Bool = false
    let width: CGFloat
    let height: CGFloat
    let dimmed: Bool
    let fourColorDeck: Bool
    let delayMs: Int
    let rotationDeg: Double

    @State private var appeared = false

    var body: some View {
        let p = max(0, min(1, peekProgress))
        let deal: CGFloat = appeared ? 1.0 : 0.0
        let dealScale: CGFloat = 0.78 + (0.22 * deal)
        let liftScale: CGFloat = 1.0 + ((isMultiCard ? 0.03 : 0.055) * p)
        let cornerRadius: CGFloat = 9
        let isPeelInFlight = p >= 0.005 && p < 0.995

        ZStack {
            if p >= 0.995 {
                HeroCardFaceView(
                    card: card,
                    dimmed: dimmed,
                    fourColorDeck: fourColorDeck,
                    compact: width < 58,
                    medium: width >= 68 && width <= 109,
                    large: width >= 110,
                    showTopRightIndex: showTopRightIndex
                )
            } else {
                AnimatableCardPeelView(
                    card: card,
                    peekProgress: p,
                    peelCorner: peelCorner,
                    showCornerCue: showCornerCue,
                    width: width,
                    height: height,
                    dimmed: dimmed,
                    fourColorDeck: fourColorDeck
                )
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(highlighted ? PokerColors.gold : Color.clear, lineWidth: highlighted ? 2.5 : 0)
        )
        .shadow(
            color: Color.black.opacity(isPeelInFlight ? 0 : (dimmed ? 0.22 : 0.42)),
            radius: isPeelInFlight ? 0 : (dimmed ? 2 : 5),
            x: 0,
            y: isPeelInFlight ? 0 : 2
        )
        .scaleEffect(dealScale * liftScale)
        .opacity(deal)
        .offset(y: ((1.0 - deal) * -14.0) - (p * (isMultiCard ? 26.0 : 6.0)))
        .rotationEffect(.degrees(rotationDeg * Double(deal) * (1.0 - 0.35 * Double(p))))
        .rotation3DEffect(.degrees(Double(p) * 6.0), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .onAppear {
            guard !appeared else { return }
            let delay = Double(max(0, delayMs)) / 1000.0
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72).delay(delay)) {
                appeared = true
            }
        }
        .onChange(of: animKey) { _, _ in
            appeared = false
            let delay = Double(max(0, delayMs)) / 1000.0
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72).delay(delay)) {
                appeared = true
            }
        }
    }
}

private struct HeroCardFaceView: View {
    let card: PokerCard
    let dimmed: Bool
    let fourColorDeck: Bool
    let compact: Bool
    let medium: Bool
    let large: Bool
    var showTopRightIndex: Bool = false

    var body: some View {
        let fg = cardForegroundColor(for: card, fourColorDeck: fourColorDeck)
        let bgColors: [Color] = dimmed
            ? [Color(hex: 0xDCDCDC), Color(hex: 0xC8C8C8)]
            : [Color.white, Color(hex: 0xF3F4F6)]

        let cornerRankSize: CGFloat = compact ? 12 : (large ? 24 : (medium ? 20 : 15))
        let cornerSuitSize: CGFloat = compact ? 10 : (large ? 20 : (medium ? 16 : 13))
        let centerSuitSize: CGFloat = compact ? 20 : (large ? 48 : (medium ? 36 : 26))
        let padH: CGFloat = compact ? 4 : (large ? 10 : (medium ? 7 : 5))
        let padV: CGFloat = compact ? 3 : (large ? 8 : (medium ? 6 : 4))

        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: bgColors, startPoint: .top, endPoint: .bottom))

            SuitIconView(suitIndex: card.suitIndex, color: fg, size: centerSuitSize)

            VStack {
                HStack {
                    VStack(spacing: 1) {
                        Text(card.rankText)
                            .font(.system(size: cornerRankSize, weight: .heavy))
                            .foregroundStyle(fg)
                            .lineLimit(1)
                        SuitIconView(suitIndex: card.suitIndex, color: fg, size: cornerSuitSize)
                    }
                    Spacer(minLength: 0)
                    if showTopRightIndex {
                        VStack(spacing: 1) {
                            Text(card.rankText)
                                .font(.system(size: cornerRankSize, weight: .heavy))
                                .foregroundStyle(fg)
                                .lineLimit(1)
                            SuitIconView(suitIndex: card.suitIndex, color: fg, size: cornerSuitSize)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    Spacer(minLength: 0)
                    VStack(spacing: 1) {
                        Text(card.rankText)
                            .font(.system(size: cornerRankSize, weight: .heavy))
                            .foregroundStyle(fg)
                            .lineLimit(1)
                        SuitIconView(suitIndex: card.suitIndex, color: fg, size: cornerSuitSize)
                    }
                }
            }
            .padding(.horizontal, padH)
            .padding(.vertical, padV)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.black.opacity(dimmed ? 0.20 : 0.16), lineWidth: 1)
        )
    }
}

private struct CardPeelGeometry {
    let isPeeling: Bool
    let isRight: Bool
    let effectiveP: CGFloat
    let backPath: Path
    let flapPath: Path
    let edgeA: CGPoint
    let edgeB: CGPoint
    let projPt: CGPoint
    let tipPt: CGPoint
    let anchorPt: CGPoint

    init(size: CGSize, peekProgress: CGFloat, peelCorner: PeelCorner, showCornerCue: Bool) {
        let w = max(1, size.width)
        let h = max(1, size.height)
        let p = max(0, min(1, peekProgress))
        let isRight = peelCorner == .bottomRight
        self.isRight = isRight

        if p >= 0.995 {
            self.isPeeling = false
            self.effectiveP = p
            self.backPath = Path()
            self.flapPath = Path()
            self.edgeA = .zero
            self.edgeB = .zero
            self.projPt = .zero
            self.tipPt = .zero
            self.anchorPt = .zero
            return
        }

        let effP: CGFloat = (p < 0.005 && showCornerCue) ? 0.09 : p
        self.effectiveP = effP
        self.isPeeling = effP >= 0.005

        if !self.isPeeling {
            self.backPath = Path(CGRect(x: 0, y: 0, width: w, height: h))
            self.flapPath = Path()
            self.edgeA = .zero
            self.edgeB = .zero
            self.projPt = .zero
            self.tipPt = .zero
            self.anchorPt = .zero
            return
        }

        let maxPeelD = min(w * 1.02, h * 0.84)
        let d = min(effP / 0.88, 1.0) * maxPeelD

        let cornerPt: CGPoint
        let edgeA: CGPoint
        let edgeB: CGPoint
        var backPath = Path()

        if isRight {
            cornerPt = CGPoint(x: w, y: h)
            edgeA = d <= w ? CGPoint(x: w - d, y: h) : CGPoint(x: 0, y: h - (d - w))
            edgeB = d <= h ? CGPoint(x: w, y: h - d) : CGPoint(x: w - (d - h), y: 0)

            backPath.move(to: CGPoint(x: 0, y: 0))
            if d <= h {
                backPath.addLine(to: CGPoint(x: w, y: 0))
                backPath.addLine(to: edgeB)
            } else {
                backPath.addLine(to: CGPoint(x: edgeB.x, y: 0))
            }
            backPath.addLine(to: edgeA)
            if d <= w {
                backPath.addLine(to: CGPoint(x: 0, y: h))
            }
            backPath.closeSubpath()
        } else {
            cornerPt = CGPoint(x: 0, y: h)
            edgeA = d <= w ? CGPoint(x: d, y: h) : CGPoint(x: w, y: h - (d - w))
            edgeB = d <= h ? CGPoint(x: 0, y: h - d) : CGPoint(x: d - h, y: 0)

            backPath.move(to: CGPoint(x: w, y: 0))
            if d <= h {
                backPath.addLine(to: CGPoint(x: 0, y: 0))
                backPath.addLine(to: edgeB)
            } else {
                backPath.addLine(to: CGPoint(x: edgeB.x, y: 0))
            }
            backPath.addLine(to: edgeA)
            if d <= w {
                backPath.addLine(to: CGPoint(x: w, y: h))
            }
            backPath.closeSubpath()
        }

        let vx = edgeB.x - edgeA.x
        let vy = edgeB.y - edgeA.y
        let lenSq = vx * vx + vy * vy

        func reflect(_ pt: CGPoint) -> (proj: CGPoint, refl: CGPoint) {
            guard lenSq > 1 else { return (edgeA, edgeA) }
            let t = ((pt.x - edgeA.x) * vx + (pt.y - edgeA.y) * vy) / lenSq
            let px = edgeA.x + t * vx
            let py = edgeA.y + t * vy
            return (
                CGPoint(x: px, y: py),
                CGPoint(x: px + (px - pt.x) * 0.85, y: py + (py - pt.y) * 0.85)
            )
        }

        let (proj, tip) = reflect(cornerPt)
        var flapPath = Path()
        flapPath.move(to: edgeA)
        if d > w {
            let secondCorner = isRight ? CGPoint(x: 0, y: h) : CGPoint(x: w, y: h)
            let (_, reflSecond) = reflect(secondCorner)
            flapPath.addLine(to: reflSecond)
        }
        flapPath.addLine(to: tip)
        flapPath.addLine(to: edgeB)
        flapPath.closeSubpath()

        self.backPath = backPath
        self.flapPath = flapPath
        self.edgeA = edgeA
        self.edgeB = edgeB
        self.projPt = proj
        self.tipPt = tip
        self.anchorPt = CGPoint(
            x: 0.25 * edgeA.x + 0.25 * edgeB.x + 0.50 * tip.x,
            y: 0.25 * edgeA.y + 0.25 * edgeB.y + 0.50 * tip.y
        )
    }
}

private struct CardPeelFlapShape: Shape {
    var peekProgress: CGFloat
    let peelCorner: PeelCorner
    let showCornerCue: Bool

    var animatableData: CGFloat {
        get { peekProgress }
        set { peekProgress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        CardPeelGeometry(
            size: rect.size,
            peekProgress: peekProgress,
            peelCorner: peelCorner,
            showCornerCue: showCornerCue
        ).flapPath
    }
}

private struct AnimatableCardPeelView: View, Animatable {
    let card: PokerCard
    var peekProgress: CGFloat
    let peelCorner: PeelCorner
    let showCornerCue: Bool
    let width: CGFloat
    let height: CGFloat
    let dimmed: Bool
    let fourColorDeck: Bool

    var animatableData: CGFloat {
        get { peekProgress }
        set { peekProgress = newValue }
    }

    var body: some View {
        let geo = CardPeelGeometry(
            size: CGSize(width: width, height: height),
            peekProgress: peekProgress,
            peelCorner: peelCorner,
            showCornerCue: showCornerCue
        )
        let rankAlpha = Double(max(0, min(1, (geo.effectiveP - 0.14) / 0.28)))
        let fg = cardForegroundColor(for: card, fourColorDeck: fourColorDeck)
        let rankFontSize = min(max(13, width * 0.21), 30)
        let suitSize = min(max(11, width * 0.17), 24)

        ZStack(alignment: .topLeading) {
            PeelingCardBackCanvas(
                peekProgress: peekProgress,
                peelCorner: peelCorner,
                showCornerCue: showCornerCue
            )

            if geo.isPeeling && rankAlpha > 0.01 {
                VStack(spacing: 1) {
                    Text(card.rankText)
                        .font(.system(size: rankFontSize, weight: .black))
                        .foregroundStyle(fg)
                        .lineLimit(1)
                    SuitIconView(suitIndex: card.suitIndex, color: fg, size: suitSize)
                }
                .rotationEffect(.degrees(geo.isRight ? 8 : -8))
                .position(geo.anchorPt)
                .opacity(rankAlpha * (dimmed ? 0.65 : 1.0))
                .clipShape(
                    CardPeelFlapShape(
                        peekProgress: peekProgress,
                        peelCorner: peelCorner,
                        showCornerCue: showCornerCue
                    )
                )
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }
}

private struct PeelingCardBackCanvas: View {
    let peekProgress: CGFloat
    let peelCorner: PeelCorner
    let showCornerCue: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let geo = CardPeelGeometry(
                size: size,
                peekProgress: peekProgress,
                peelCorner: peelCorner,
                showCornerCue: showCornerCue
            )
            if geo.effectiveP >= 0.995 { return }

            // 1. Soft shadow under the unpeeled card back against the felt
            if geo.isPeeling {
                context.drawLayer { shadowLayer in
                    shadowLayer.addFilter(.shadow(color: Color.black.opacity(0.36), radius: 4, x: 0, y: 2))
                    shadowLayer.fill(geo.backPath, with: .color(Color.black.opacity(0.08)))
                }
            }

            // 2. Royal Casino Navy & Gold card back clipped to unpeeled region
            context.drawLayer { layer in
                layer.clip(to: geo.backPath)

                // Ivory outer margin
                layer.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(Color(hex: 0xF5F0E4)))

                let margin: CGFloat = 3.5
                let innerW = max(1, w - margin * 2)
                let innerH = max(1, h - margin * 2)
                let navyRect = CGRect(x: margin, y: margin, width: innerW, height: innerH)
                layer.fill(
                    Path(roundedRect: navyRect, cornerRadius: 6),
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0x1F3E7A), Color(hex: 0x142A57), Color(hex: 0x0C1A3A)]),
                        startPoint: CGPoint(x: margin, y: margin),
                        endPoint: CGPoint(x: w - margin, y: h - margin)
                    )
                )

                let inset = margin + 3.5
                if w > inset * 2.2 && h > inset * 2.2 {
                    let frameRect = CGRect(x: inset, y: inset, width: w - inset * 2, height: h - inset * 2)
                    layer.stroke(
                        Path(roundedRect: frameRect, cornerRadius: 4),
                        with: .color(PokerColors.gold.opacity(0.72)),
                        lineWidth: 1.1
                    )
                }

                // Ornate center gold medallion
                let cx = w / 2
                let cy = h / 2
                let r = min(w, h) * 0.19
                var outerDiamond = Path()
                outerDiamond.move(to: CGPoint(x: cx, y: cy - r))
                outerDiamond.addLine(to: CGPoint(x: cx + r * 0.78, y: cy))
                outerDiamond.addLine(to: CGPoint(x: cx, y: cy + r))
                outerDiamond.addLine(to: CGPoint(x: cx - r * 0.78, y: cy))
                outerDiamond.closeSubpath()
                layer.stroke(outerDiamond, with: .color(PokerColors.gold.opacity(0.85)), lineWidth: 1.4)

                let innerR = r * 0.56
                var innerDiamond = Path()
                innerDiamond.move(to: CGPoint(x: cx, y: cy - innerR))
                innerDiamond.addLine(to: CGPoint(x: cx + innerR * 0.78, y: cy))
                innerDiamond.addLine(to: CGPoint(x: cx, y: cy + innerR))
                innerDiamond.addLine(to: CGPoint(x: cx - innerR * 0.78, y: cy))
                innerDiamond.closeSubpath()
                layer.fill(innerDiamond, with: .color(PokerColors.gold.opacity(0.78)))

                layer.stroke(
                    Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 9),
                    with: .color(Color.black.opacity(0.33)),
                    lineWidth: 1.0
                )

                // Soft crease / flap shadow cast onto the card back behind the folded flap
                if geo.isPeeling {
                    var flapShadow = Path()
                    flapShadow.addPath(geo.flapPath, transform: CGAffineTransform(translationX: geo.isRight ? -2.5 : 2.5, y: -3.0))
                    layer.fill(flapShadow, with: .color(Color.black.opacity(0.30)))
                }
            }

            // 3. Curled underside paper flap folded over the unpeeled back along the crease
            if geo.isPeeling && geo.effectiveP < 0.96 {
                context.fill(
                    geo.flapPath,
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xF1F5F3), Color(hex: 0xD8E0DC)]),
                        startPoint: geo.tipPt,
                        endPoint: geo.projPt
                    )
                )
                context.stroke(
                    geo.flapPath,
                    with: .color(Color(hex: 0xCBD5D0)),
                    lineWidth: 1.0
                )
            }
        }
        .allowsHitTesting(false)
    }
}

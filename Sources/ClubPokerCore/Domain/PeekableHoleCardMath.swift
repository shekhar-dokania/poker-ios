import Foundation

public let QUICK_TAP_MAX_DURATION_MS: Int64 = 260
public let DOUBLE_TAP_MAX_INTERVAL_MS: Int64 = 400

public enum PeelCorner: Sendable, Equatable {
    case bottomRight
    case bottomLeft
}

public func computePeelProgress(
    dragX: Float,
    dragY: Float,
    cardHeightPx: Float
) -> Float {
    guard cardHeightPx > 1 else { return 0 }
    let upward = max(0, -dragY)
    let lateral = abs(dragX) * 0.55
    let effective = upward + lateral
    return min(1, max(0, effective / (cardHeightPx * 1.15)))
}

public func resolvePeelCorner(dragX: Float) -> PeelCorner {
    dragX > 18 ? .bottomLeft : .bottomRight
}

public func isQuickTap(
    durationMs: Int64,
    maxTravelPx: Float,
    maxTravelThresholdPx: Float
) -> Bool {
    durationMs >= 0 &&
        durationMs <= QUICK_TAP_MAX_DURATION_MS &&
        maxTravelThresholdPx > 0 &&
        maxTravelPx >= 0 &&
        maxTravelPx <= maxTravelThresholdPx
}

public func isDoubleTapWithinWindow(
    previousTapReleaseMs: Int64,
    currentTapReleaseMs: Int64,
    maxIntervalMs: Int64 = DOUBLE_TAP_MAX_INTERVAL_MS
) -> Bool {
    previousTapReleaseMs > 0 &&
        currentTapReleaseMs >= previousTapReleaseMs &&
        (currentTapReleaseMs - previousTapReleaseMs) <= maxIntervalMs
}

public func isCardMuckFlick(
    dx: Float,
    dy: Float,
    upwardVelocityPxPerSec: Float,
    velocityThresholdPxPerSec: Float,
    minUpwardDistancePx: Float
) -> Bool {
    let upward = -dy
    return velocityThresholdPxPerSec > 0 &&
        minUpwardDistancePx > 0 &&
        upward >= minUpwardDistancePx &&
        upward >= abs(dx) * 1.1 &&
        upwardVelocityPxPerSec >= velocityThresholdPxPerSec
}

public enum FoldStyle: Sendable, Equatable {
    case buttonTap
    case gentleSlide
    case angledFlick
    case powerWhip
}

public struct FoldGestureKinematics: Sendable, Equatable {
    public let style: FoldStyle
    public let intensity: Float
    public let angleNorm: Float
    public let exitDurationMs: Int
    public let feltDurationMs: Int

    public init(
        style: FoldStyle,
        intensity: Float,
        angleNorm: Float,
        exitDurationMs: Int,
        feltDurationMs: Int
    ) {
        self.style = style
        self.intensity = intensity
        self.angleNorm = angleNorm
        self.exitDurationMs = exitDurationMs
        self.feltDurationMs = feltDurationMs
    }

    public static func buttonTap() -> FoldGestureKinematics {
        FoldGestureKinematics(
            style: .buttonTap,
            intensity: 0.15,
            angleNorm: 0,
            exitDurationMs: 150,
            feltDurationMs: 370
        )
    }

    public static let defaultSubtle = FoldGestureKinematics(
        style: .gentleSlide,
        intensity: 0.22,
        angleNorm: 0,
        exitDurationMs: 155,
        feltDurationMs: 380
    )
}

public func classifyFoldGesture(
    dxDp: Float,
    dyDp: Float,
    vxDpPerSec: Float,
    vyDpPerSec: Float,
    fromButton: Bool = false
) -> FoldGestureKinematics {
    if fromButton { return .buttonTap() }
    let upwardSpeed = max(0, -vyDpPerSec)
    let speed = hypot(vxDpPerSec, upwardSpeed)
    let rawLat: Float = upwardSpeed >= 220
        ? vxDpPerSec / max(upwardSpeed, 180)
        : dxDp / max(-dyDp, 40)
    let angleNorm = min(1, max(-1, rawLat / 0.85))
    let intensity = min(1, max(0.08, (speed - 180) / 1820))
    let style: FoldStyle
    if intensity >= 0.72 {
        style = .powerWhip
    } else if intensity >= 0.30 || (abs(angleNorm) >= 0.28 && speed >= 340) {
        style = .angledFlick
    } else {
        style = .gentleSlide
    }
    let exitDurationMs = min(165, max(110, Int((165 - intensity * 55).rounded())))
    let feltDurationMs = min(410, max(290, Int((410 - intensity * 120).rounded())))
    return FoldGestureKinematics(
        style: style,
        intensity: intensity,
        angleNorm: angleNorm,
        exitDurationMs: exitDurationMs,
        feltDurationMs: feltDurationMs
    )
}

public func resolveFoldFeedbackCue(_ kinematics: FoldGestureKinematics) -> PokerCue {
    if kinematics.style == .powerWhip ||
        (kinematics.style == .angledFlick && kinematics.intensity >= 0.52)
    {
        return .foldWhip
    }
    return .foldMuck
}

public enum ChipMotionStyle: Sendable, Equatable {
    case smoothSlide
    case placedPush
    case arcedToss
    case chipSplash
}

public struct ChipGestureKinematics: Sendable, Equatable {
    public let style: ChipMotionStyle
    public let intensity: Float
    public let angleNorm: Float
    public let exitDurationMs: Int
    public let feltDurationMs: Int

    public init(
        style: ChipMotionStyle,
        intensity: Float,
        angleNorm: Float,
        exitDurationMs: Int,
        feltDurationMs: Int
    ) {
        self.style = style
        self.intensity = intensity
        self.angleNorm = angleNorm
        self.exitDurationMs = exitDurationMs
        self.feltDurationMs = feltDurationMs
    }

    public static func smoothSlide(isAllIn: Bool = false) -> ChipGestureKinematics {
        ChipGestureKinematics(
            style: .smoothSlide,
            intensity: 0.12,
            angleNorm: 0,
            exitDurationMs: 0,
            feltDurationMs: isAllIn ? 620 : 480
        )
    }

    public static func defaultSubtle(isAllIn: Bool = false) -> ChipGestureKinematics {
        smoothSlide(isAllIn: isAllIn)
    }

    public static func opponentBet() -> ChipGestureKinematics {
        ChipGestureKinematics(
            style: .arcedToss,
            intensity: 0.42,
            angleNorm: 0,
            exitDurationMs: 120,
            feltDurationMs: 540
        )
    }

    public static func opponentAllIn() -> ChipGestureKinematics {
        ChipGestureKinematics(
            style: .chipSplash,
            intensity: 0.78,
            angleNorm: 0,
            exitDurationMs: 110,
            feltDurationMs: 720
        )
    }
}

public func classifyChipGesture(
    dxDp: Float,
    dyDp: Float,
    vxDpPerSec: Float,
    vyDpPerSec: Float,
    wasButtonOrQuickTap: Bool,
    draggedOverTable: Bool,
    isAllIn: Bool = false
) -> ChipGestureKinematics {
    if wasButtonOrQuickTap { return .smoothSlide(isAllIn: isAllIn) }
    let upwardSpeed = max(0, -vyDpPerSec)
    let speed = hypot(vxDpPerSec, upwardSpeed)
    let rawLat: Float = upwardSpeed >= 240
        ? vxDpPerSec / max(upwardSpeed, 200)
        : dxDp / max(-dyDp, 60)
    let angleNorm = min(1, max(-1, rawLat / 0.85))
    let rawIntensity = min(1, max(0.18, (speed - 220) / 1520))
    let style: ChipMotionStyle
    if isAllIn {
        style = rawIntensity >= 0.42 ? .chipSplash : .placedPush
    } else if rawIntensity >= 0.48 {
        style = .chipSplash
    } else if speed >= 420 {
        style = .arcedToss
    } else if draggedOverTable {
        style = .placedPush
    } else {
        style = .arcedToss
    }
    let intensity = (style == .placedPush && !isAllIn)
        ? min(0.34, max(0.18, rawIntensity))
        : rawIntensity
    let exitDurationMs = min(155, max(110, Int((155 - intensity * 45).rounded())))
    let feltDurationMs: Int
    switch style {
    case .smoothSlide: feltDurationMs = isAllIn ? 620 : 480
    case .placedPush: feltDurationMs = isAllIn ? 640 : 520
    case .arcedToss: feltDurationMs = 560
    case .chipSplash: feltDurationMs = isAllIn ? 720 : 660
    }
    return ChipGestureKinematics(
        style: style,
        intensity: intensity,
        angleNorm: angleNorm,
        exitDurationMs: exitDurationMs,
        feltDurationMs: feltDurationMs
    )
}

public func resolveChipFeedbackCue(
    actionKind: ActionKind,
    kinematics: ChipGestureKinematics
) -> PokerCue {
    if actionKind == .allIn { return .allIn }
    if kinematics.style == .chipSplash { return .chipSplash }
    if actionKind == .call {
        if kinematics.style == .arcedToss && kinematics.intensity >= 0.48 {
            return .chipBet
        }
        return .chipCall
    }
    return .chipBet
}

public func computeShowCashRebuyCta(
    inTournamentMode: Bool,
    isQuickSeat: Bool,
    heroStack: Int64?,
    heroStatus: SeatStatus?,
    isHeroTurn: Bool,
    isPaused: Bool,
    tableTerminated: Bool,
    street: Street,
    heroHasHoleCards: Bool = true
) -> Bool {
    guard !inTournamentMode, let heroStack, let heroStatus else { return false }
    guard heroStack == 0, !isHeroTurn, !isPaused, !tableTerminated else { return false }
    return street == .waiting ||
        street == .showdown ||
        !heroHasHoleCards ||
        (heroStatus != .active && heroStatus != .allIn)
}

public func resolveQuickReloadAmount(
    lastBuyInAmount: Int64?,
    minBuyin: Int64,
    maxBuyin: Int64,
    fallbackAmount: Int64
) -> Int64 {
    let safeMin = max(1, minBuyin)
    let safeMax = max(safeMin, maxBuyin)
    let preferred: Int64 = (lastBuyInAmount ?? 0) > 0 ? (lastBuyInAmount ?? fallbackAmount) : max(1, fallbackAmount)
    return min(safeMax, max(safeMin, preferred))
}

public func resolveHeroShowdownCardVisibility(
    hideByDefaultPref: Bool,
    heroAlreadyShown: Bool,
    showMuckChoice: ShowMask?,
    decidedThisHand: Bool,
    hasWinningCombo: Bool,
    showMuckCustomMask: Int = 0,
    userHideHoleCardsPref: Bool? = nil,
    isRabbitHuntRevealed: Bool = false
) -> (hideByDefault: Bool, shownIndices: Set<Int>) {
    let choice = decidedThisHand ? showMuckChoice : nil
    if choice == .muck {
        return ((userHideHoleCardsPref ?? hideByDefaultPref) && !isRabbitHuntRevealed, [])
    }
    if heroAlreadyShown || choice == .both || hasWinningCombo {
        return (false, [])
    }
    switch choice {
    case .first:
        return (hideByDefaultPref, [0])
    case .second:
        return (hideByDefaultPref, [1])
    case .custom:
        let revealed = Set((0..<5).filter { (showMuckCustomMask & (1 << $0)) != 0 })
        return (hideByDefaultPref, revealed)
    default:
        return (hideByDefaultPref, [])
    }
}

public struct OrderedHoleCard: Sendable, Equatable {
    public let originalIndex: Int
    public let card: PokerCard

    public init(originalIndex: Int, card: PokerCard) {
        self.originalIndex = originalIndex
        self.card = card
    }
}

/// Arranges PLO hole cards (> 2 cards) holistically for instant comprehension:
/// - Paired / trips / quads: keeps every rank group contiguous while maximizing adjacent
///   same-suit cards (e.g., A♥ A♠ Q♠ 9♦, K♠ A♠ A♥ Q♥, A♥ A♠ K♠ K♥, A♥ A♦ A♠ K♠).
/// - Unpaired connected rundowns (4 distinct ranks spanning <= 4 ranks, or wheel A-5-4-3):
///   preserves descending rank sequence (e.g., J♠ T♥ 9♦ 8♠) instead of scrambling the wrap.
/// - Other unpaired hands: groups suited cards together (suit count desc, strongest card
///   in suit desc, then rank desc), e.g., A♠ 8♠ K♥ 4♥, A♠ 9♠ K♦ 4♣.
/// Always preserves `originalIndex` for ShowMask bitmasks.
public func orderHoleCardsForDisplay(_ cards: [PokerCard]) -> [OrderedHoleCard] {
    let indexed = cards.enumerated().map { OrderedHoleCard(originalIndex: $0.offset, card: $0.element) }
    guard cards.count > 2 else { return indexed }
    var rankCounts: [Int: Int] = [:]
    for c in cards {
        rankCounts[c.rankIndex, default: 0] += 1
    }
    let hasPairs = rankCounts.values.contains { $0 >= 2 }
    if hasPairs {
        return orderPairedHoleCardsWithSuits(indexed, rankCounts: rankCounts)
    }

    // Preserve tight connected rundowns (e.g. J-T-9-8, Q-J-T-8, A-5-4-3) in rank order
    // so suit grouping does not scramble straight wraps.
    if isConnectedRundown(cards) {
        return indexed.sorted { a, b in
            if a.card.rankIndex != b.card.rankIndex { return a.card.rankIndex > b.card.rankIndex }
            if a.card.suitIndex != b.card.suitIndex { return a.card.suitIndex > b.card.suitIndex }
            return a.originalIndex < b.originalIndex
        }
    }

    var suitCounts: [Int: Int] = [:]
    var suitMaxRank: [Int: Int] = [:]
    for c in cards {
        suitCounts[c.suitIndex, default: 0] += 1
        suitMaxRank[c.suitIndex] = max(suitMaxRank[c.suitIndex, default: -1], c.rankIndex)
    }
    return indexed.sorted { a, b in
        let sa = suitCounts[a.card.suitIndex, default: 0]
        let sb = suitCounts[b.card.suitIndex, default: 0]
        if sa != sb { return sa > sb }
        let ma = suitMaxRank[a.card.suitIndex, default: -1]
        let mb = suitMaxRank[b.card.suitIndex, default: -1]
        if ma != mb { return ma > mb }
        if a.card.suitIndex != b.card.suitIndex { return a.card.suitIndex > b.card.suitIndex }
        if a.card.rankIndex != b.card.rankIndex { return a.card.rankIndex > b.card.rankIndex }
        return a.originalIndex < b.originalIndex
    }
}

private func isConnectedRundown(_ cards: [PokerCard]) -> Bool {
    let n = cards.count
    guard n == 4 || n == 5 else { return false }
    let ranks = cards.map(\.rankIndex).sorted(by: >)
    guard Set(ranks).count == n else { return false }
    if ranks[0] - ranks[n - 1] <= n { return true }
    // Wheel rundown: Ace (12) + low cards within 2..6 (indices 0..4 for 5 cards, 0..3 for 4 cards)
    let maxWheelLow = n == 5 ? 4 : 3
    if ranks[0] == 12 && ranks[1] <= maxWheelLow { return true }
    return false
}

private func orderPairedHoleCardsWithSuits(
    _ indexed: [OrderedHoleCard],
    rankCounts: [Int: Int]
) -> [OrderedHoleCard] {
    guard indexed.count <= 6 else {
        return indexed.sorted { a, b in
            let ca = rankCounts[a.card.rankIndex, default: 0]
            let cb = rankCounts[b.card.rankIndex, default: 0]
            if ca != cb { return ca > cb }
            if a.card.rankIndex != b.card.rankIndex { return a.card.rankIndex > b.card.rankIndex }
            if a.card.suitIndex != b.card.suitIndex { return a.card.suitIndex > b.card.suitIndex }
            return a.originalIndex < b.originalIndex
        }
    }

    let distinctRanks = rankCounts.count
    var best: [OrderedHoleCard]? = nil
    var working = indexed

    func isBetter(_ lhs: [OrderedHoleCard], than rhs: [OrderedHoleCard]) -> Bool {
        var lhsAdjSuit = 0
        var rhsAdjSuit = 0
        var lhsBridge = 0
        var rhsBridge = 0
        for i in 0..<(lhs.count - 1) {
            if lhs[i].card.suitIndex == lhs[i + 1].card.suitIndex {
                lhsAdjSuit += 1
                lhsBridge += (lhs[i].card.rankIndex + lhs[i + 1].card.rankIndex) * 4 + lhs[i].card.suitIndex
            }
            if rhs[i].card.suitIndex == rhs[i + 1].card.suitIndex {
                rhsAdjSuit += 1
                rhsBridge += (rhs[i].card.rankIndex + rhs[i + 1].card.rankIndex) * 4 + rhs[i].card.suitIndex
            }
        }
        if lhsAdjSuit != rhsAdjSuit { return lhsAdjSuit > rhsAdjSuit }
        if lhsBridge != rhsBridge { return lhsBridge > rhsBridge }

        for i in 0..<lhs.count {
            let lc = rankCounts[lhs[i].card.rankIndex, default: 0]
            let rc = rankCounts[rhs[i].card.rankIndex, default: 0]
            if lc != rc { return lc > rc }
            if lhs[i].card.rankIndex != rhs[i].card.rankIndex {
                return lhs[i].card.rankIndex > rhs[i].card.rankIndex
            }
        }
        for i in 0..<lhs.count {
            if lhs[i].card.suitIndex != rhs[i].card.suitIndex {
                return lhs[i].card.suitIndex > rhs[i].card.suitIndex
            }
        }
        for i in 0..<lhs.count {
            if lhs[i].originalIndex != rhs[i].originalIndex {
                return lhs[i].originalIndex < rhs[i].originalIndex
            }
        }
        return false
    }

    func permute(_ start: Int) {
        if start == working.count {
            var runs = 1
            for i in 1..<working.count where working[i].card.rankIndex != working[i - 1].card.rankIndex {
                runs += 1
            }
            guard runs == distinctRanks else { return }
            if let currentBest = best {
                if isBetter(working, than: currentBest) {
                    best = working
                }
            } else {
                best = working
            }
            return
        }
        for i in start..<working.count {
            working.swapAt(start, i)
            permute(start + 1)
            working.swapAt(start, i)
        }
    }

    permute(0)
    return best ?? indexed
}

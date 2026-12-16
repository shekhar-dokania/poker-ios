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

public func resolveHeroShowdownCardVisibility(
    hideByDefaultPref: Bool,
    heroAlreadyShown: Bool,
    showMuckChoice: ShowMask?,
    decidedThisHand: Bool,
    hasWinningCombo: Bool,
    showMuckCustomMask: Int = 0
) -> (hideByDefault: Bool, shownIndices: Set<Int>) {
    let choice = decidedThisHand ? showMuckChoice : nil
    if choice == .muck {
        return (true, [])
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
        let revealed = Set((0..<4).filter { (showMuckCustomMask & (1 << $0)) != 0 })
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

/// Arranges PLO hole cards (> 2 cards) for instant comprehension:
/// - If any pairs/trips/quads exist: groups matching ranks together (multiplicity desc, rank desc).
/// - If all ranks are distinct (no pairs/trips): groups suited cards together (suit count desc,
///   strongest card in suit desc, then rank desc), which also orders rainbow hands by sequence.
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
        return indexed.sorted { a, b in
            let ca = rankCounts[a.card.rankIndex, default: 0]
            let cb = rankCounts[b.card.rankIndex, default: 0]
            if ca != cb { return ca > cb }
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

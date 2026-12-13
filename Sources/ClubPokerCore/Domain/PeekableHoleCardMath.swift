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

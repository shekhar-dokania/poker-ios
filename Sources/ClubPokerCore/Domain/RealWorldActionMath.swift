import SwiftUI

public let RADIAL_ARC_START_DEG: Float = 205
public let RADIAL_ARC_SWEEP_DEG: Float = 130
public let RADIAL_WEDGE_START_DEG: Float = 26
public let RADIAL_WEDGE_SWEEP_DEG: Float = 128

public func isChipTossCommitted(dragY: Float, thresholdPx: Float) -> Bool {
    thresholdPx > 0 && (-dragY) >= thresholdPx
}

public func isCardMuckCommitted(dragY: Float, thresholdPx: Float) -> Bool {
    thresholdPx > 0 && (-dragY) >= thresholdPx
}

public func clampWheelNormalizedPos(_ normX: Float, _ normY: Float) -> (x: Float, y: Float) {
    (min(1, max(0, normX)), min(1, max(0, normY)))
}

public func computeWheelFadeAlpha(peekProgress: Float, isFolding: Bool) -> Float {
    if isFolding { return 0 }
    if peekProgress <= 0.05 { return 1 }
    if peekProgress >= 0.55 { return 0 }
    return min(1, max(0, 1 - (peekProgress - 0.05) / 0.50))
}

public func computeActiveCardPeekInteraction(
    hideByDefault: Bool,
    tapToggledOpen: Bool,
    isHoldingPeek: Bool,
    peekProgress: Float
) -> Float {
    guard hideByDefault, !tapToggledOpen, isHoldingPeek else { return 0 }
    return min(1, max(0, peekProgress))
}

public func isWheelBetDraggedOntoTable(wheelCenterY: Float, dividerY: Float) -> Bool {
    dividerY > 0 && wheelCenterY < dividerY
}

public func isUpwardFlickCommit(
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
        upward >= abs(dx) * 0.9 &&
        upwardVelocityPxPerSec >= velocityThresholdPxPerSec
}

public func computeFeltMatCardSize(
    matWidthDp: Float,
    matHeightDp: Float,
    cardCount: Int,
    hasContextualPrompt: Bool,
    squeezeForWheel: Bool = false
) -> (width: Float, height: Float) {
    _ = squeezeForWheel
    let safeW = max(180, matWidthDp)
    let safeH = max(140, matHeightDp)
    if cardCount <= 2 {
        let targetH: Float = hasContextualPrompt
            ? min(176, max(110, safeH - 86))
            : min(240, max(156, safeH - 34))
        let maxWByMat = (safeW - 22) / 1.84
        let targetW = max(78, min(targetH * 0.72, maxWByMat))
        let finalH = min(targetH, targetW / 0.72)
        return (targetW, finalH)
    } else {
        let targetH: Float = hasContextualPrompt
            ? min(162, max(112, safeH - 90))
            : min(224, max(156, safeH - 36))
        let maxWByMat = (safeW - 16) / 3.82
        let targetW = max(68, min(targetH * 0.62, maxWByMat))
        let finalH = min(targetH, targetW / 0.50)
        return (targetW, finalH)
    }
}

public func computeBlindSeats(
    dealerSeat: Int,
    activeSeatIndices: [Int]
) -> (sb: Int?, bb: Int?) {
    let sorted = Array(Set(activeSeatIndices)).sorted()
    guard sorted.count >= 2 else { return (nil, nil) }
    let dealerIdx = sorted.firstIndex(of: dealerSeat) ?? 0
    if sorted.count == 2 {
        let sb = sorted[dealerIdx]
        let bb = sorted[(dealerIdx + 1) % 2]
        return (sb, bb)
    } else {
        let sb = sorted[(dealerIdx + 1) % sorted.count]
        let bb = sorted[(dealerIdx + 2) % sorted.count]
        return (sb, bb)
    }
}

public struct RealWorldChipActionSpec: Sendable, Equatable {
    public let title: String
    public let amountLabel: String
    public let actionKind: ActionKind
    public let commitAmount: Int64
    public let chipColor: Color
    public let accentColor: Color
    public let stackLayers: Int
    public let commitCue: PokerCue

    public init(
        title: String,
        amountLabel: String,
        actionKind: ActionKind,
        commitAmount: Int64,
        chipColor: Color,
        accentColor: Color,
        stackLayers: Int,
        commitCue: PokerCue
    ) {
        self.title = title
        self.amountLabel = amountLabel
        self.actionKind = actionKind
        self.commitAmount = commitAmount
        self.chipColor = chipColor
        self.accentColor = accentColor
        self.stackLayers = stackLayers
        self.commitCue = commitCue
    }
}

public struct RadialPresetWedge: Sendable, Equatable {
    public let label: String
    public let isCall: Bool
    public let amount: Int64

    public init(label: String, isCall: Bool, amount: Int64) {
        self.label = label
        self.isCall = isCall
        self.amount = amount
    }
}

public func computeRealWorldChipSpec(
    toCall: Int64,
    currentBet: Int64,
    heroStack: Int64,
    selectedRaise: Int64,
    maxTotal: Int64,
    maxStackTotal: Int64? = nil,
    bigBlind: Int64,
    raiseMode: Bool,
    canRaise: Bool,
    displayInBigBlinds: Bool
) -> RealWorldChipActionSpec? {
    let effectiveMaxStack = maxStackTotal ?? maxTotal
    let bbStep = max(1, bigBlind)

    if toCall <= 0 {
        guard canRaise else { return nil }
        let isAllIn = selectedRaise >= effectiveMaxStack
        let isRaise = currentBet > 0
        let actionKind: ActionKind
        let title: String
        if isAllIn {
            actionKind = .allIn
            title = "All-In"
        } else if isRaise {
            actionKind = .raiseTo
            title = "Raise"
        } else {
            actionKind = .bet
            title = "Bet"
        }
        let amountLabel = formatChipAmount(chips: selectedRaise, bigBlind: bbStep, displayInBigBlinds: displayInBigBlinds)
        let chipColor: Color
        if isAllIn {
            chipColor = PokerColors.crimsonFold
        } else if selectedRaise >= bbStep * 10 {
            chipColor = PokerColors.gold
        } else {
            chipColor = PokerColors.emeraldAction
        }
        let accentColor = isAllIn ? PokerColors.gold : Color(hex: 0x4ADE80)
        let layers: Int
        if isAllIn {
            layers = 4
        } else if selectedRaise >= bbStep * 8 {
            layers = 3
        } else if selectedRaise >= bbStep * 3 {
            layers = 2
        } else {
            layers = 1
        }
        return RealWorldChipActionSpec(
            title: title,
            amountLabel: amountLabel,
            actionKind: actionKind,
            commitAmount: selectedRaise,
            chipColor: chipColor,
            accentColor: accentColor,
            stackLayers: layers,
            commitCue: isAllIn ? .allIn : .chipBet
        )
    }

    let isRaising = raiseMode && canRaise
    let callAmt = min(toCall, heroStack)
    let isAllIn = isRaising ? (selectedRaise >= effectiveMaxStack) : (callAmt >= heroStack)
    let actionKind: ActionKind
    let title: String
    if isAllIn {
        actionKind = .allIn
        title = "All-In"
    } else if isRaising {
        actionKind = .raiseTo
        title = "Raise"
    } else {
        actionKind = .call
        title = "Call"
    }
    let commitAmt = isRaising ? selectedRaise : callAmt
    let amountLabel = formatChipAmount(chips: commitAmt, bigBlind: bbStep, displayInBigBlinds: displayInBigBlinds)
    let chipColor: Color
    if isAllIn {
        chipColor = PokerColors.crimsonFold
    } else if !isRaising {
        chipColor = PokerColors.emeraldAction
    } else if selectedRaise >= bbStep * 10 {
        chipColor = PokerColors.gold
    } else {
        chipColor = PokerColors.emeraldAction
    }
    let accentColor: Color
    if isAllIn {
        accentColor = PokerColors.gold
    } else if !isRaising {
        accentColor = Color(hex: 0x34D399)
    } else {
        accentColor = PokerColors.gold
    }
    let layers: Int
    if isAllIn {
        layers = 4
    } else if commitAmt >= bbStep * 8 {
        layers = 3
    } else if commitAmt >= bbStep * 3 {
        layers = 2
    } else {
        layers = 1
    }
    let commitCue: PokerCue
    if isAllIn {
        commitCue = .allIn
    } else if isRaising {
        commitCue = .chipBet
    } else {
        commitCue = .chipCall
    }
    return RealWorldChipActionSpec(
        title: title,
        amountLabel: amountLabel,
        actionKind: actionKind,
        commitAmount: commitAmt,
        chipColor: chipColor,
        accentColor: accentColor,
        stackLayers: layers,
        commitCue: commitCue
    )
}

public func computeArcFractionFromAngle(_ angleDeg: Float) -> Float? {
    let norm = ((angleDeg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
    if norm < 185 || norm > 355 { return nil }
    let clamped = min(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG, max(RADIAL_ARC_START_DEG, norm))
    return min(1, max(0, (clamped - RADIAL_ARC_START_DEG) / RADIAL_ARC_SWEEP_DEG))
}

public func computeContinuousArcDragFraction(_ angleDeg: Float) -> Float {
    let norm = ((angleDeg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
    if norm >= 90 && norm <= RADIAL_ARC_START_DEG {
        return 0.0
    }
    if norm > RADIAL_ARC_START_DEG && norm < RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG {
        return min(1, max(0, (norm - RADIAL_ARC_START_DEG) / RADIAL_ARC_SWEEP_DEG))
    }
    return 1.0
}

public func computeRadialWedgeIndex(_ angleDeg: Float, wedgeCount: Int) -> Int {
    guard wedgeCount > 0 else { return -1 }
    let norm = ((angleDeg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
    let endDeg = RADIAL_WEDGE_START_DEG + RADIAL_WEDGE_SWEEP_DEG
    if norm < RADIAL_WEDGE_START_DEG || norm > endDeg { return -1 }
    let fromLeft = (endDeg - norm) / RADIAL_WEDGE_SWEEP_DEG
    return min(wedgeCount - 1, max(0, Int(fromLeft * Float(wedgeCount))))
}

public func buildRadialPresetWedges(
    toCall: Int64,
    presets: [BetSizingPreset]
) -> [RadialPresetWedge] {
    func compact(_ label: String) -> String {
        switch label {
        case "⅓ Pot": return "1/3"
        case "½ Pot": return "1/2"
        case "¾ Pot": return "3/4"
        case "All-In": return "All"
        default: return label
        }
    }

    if toCall > 0 {
        let picked: [BetSizingPreset]
        if presets.count <= 3 {
            picked = presets
        } else if presets.count == 4 {
            picked = Array(presets.dropFirst())
        } else {
            picked = [presets[1], presets[presets.count - 2], presets[presets.count - 1]]
        }
        var out = [RadialPresetWedge(label: "Call", isCall: true, amount: toCall)]
        for p in picked {
            out.append(RadialPresetWedge(label: compact(p.label), isCall: false, amount: p.amount))
        }
        return out
    } else {
        let picked: [BetSizingPreset]
        if presets.count <= 4 {
            picked = presets
        } else {
            picked = [presets[0], presets[1], presets[presets.count - 2], presets[presets.count - 1]]
        }
        return picked.map { RadialPresetWedge(label: compact($0.label), isCall: false, amount: $0.amount) }
    }
}

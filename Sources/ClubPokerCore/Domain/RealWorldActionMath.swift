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
    } else if cardCount >= 5 {
        let targetH: Float = hasContextualPrompt
            ? min(152, max(106, safeH - 90))
            : min(210, max(148, safeH - 36))
        let maxWByMat = (safeW - 16) / 4.45
        let targetW = max(52, min(targetH * 0.62, maxWByMat))
        let finalH = min(targetH, targetW / 0.50)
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

public func pokerBetChipColor(amount: Int64, bigBlind: Int64) -> Color {
    let bb = max(1, bigBlind)
    if amount >= bb * 10 { return Color(hex: 0xD99B26) }
    if amount >= bb * 3 { return Color(hex: 0xC62828) }
    return Color(hex: 0x1E6BB8)
}

public struct PreActionCasinoChipPalette: Sendable, Equatable {
    public let bodyColors: [Color]
    public let medallionColors: [Color]

    public init(bodyColors: [Color], medallionColors: [Color]) {
        self.bodyColors = bodyColors
        self.medallionColors = medallionColors
    }
}

public func preActionCasinoChipPalette(chipColor: Color, isArmed: Bool) -> PreActionCasinoChipPalette {
    if chipColor == Color(hex: 0xD99B26) {
        return PreActionCasinoChipPalette(
            bodyColors: [Color(hex: 0xF0BA4B), Color(hex: 0xD99B26), Color(hex: 0x80560D)],
            medallionColors: isArmed
                ? [Color(hex: 0x38290C), Color(hex: 0x1E1606), Color(hex: 0x0F0B03)]
                : [Color(hex: 0x2B1F09), Color(hex: 0x161004), Color(hex: 0x0B0802)]
        )
    }
    if chipColor == Color(hex: 0xC62828) {
        return PreActionCasinoChipPalette(
            bodyColors: [Color(hex: 0xE03A3A), Color(hex: 0xC62828), Color(hex: 0x6E1212)],
            medallionColors: isArmed
                ? [Color(hex: 0x451214), Color(hex: 0x24080A), Color(hex: 0x130405)]
                : [Color(hex: 0x360C0E), Color(hex: 0x1C0607), Color(hex: 0x0F0304)]
        )
    }
    return PreActionCasinoChipPalette(
        bodyColors: [Color(hex: 0x2D84DB), Color(hex: 0x1E6BB8), Color(hex: 0x0E3A6B)],
        medallionColors: isArmed
            ? [Color(hex: 0x192E47), Color(hex: 0x0D1A2B), Color(hex: 0x060D17)]
            : [Color(hex: 0x0F2640), Color(hex: 0x081626), Color(hex: 0x040B14)]
    )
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
        let chipColor = pokerBetChipColor(amount: selectedRaise, bigBlind: bbStep)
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
    let chipColor = pokerBetChipColor(amount: isRaising ? selectedRaise : max(currentBet, callAmt), bigBlind: bbStep)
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
        let hasMinAndAll = presets.count == 4 && presets.first?.label == "Min" && presets.last?.label == "All-In"
        let picked: [BetSizingPreset]
        if presets.count <= 3 {
            picked = presets
        } else if hasMinAndAll {
            picked = [presets[0], presets[1], presets[3]]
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
            picked = [presets[1], presets[2], presets[presets.count - 2], presets[presets.count - 1]]
        }
        return picked.map { RadialPresetWedge(label: compact($0.label), isCall: false, amount: $0.amount) }
    }
}

public func isRadialWedgeSelected(
    index: Int,
    wedge: RadialPresetWedge,
    raiseMode: Bool,
    selectedWedgeIndex: Int?
) -> Bool {
    wedge.isCall ? !raiseMode : (raiseMode && selectedWedgeIndex == index)
}

public func isPreActionCompactChipMode(
    isHeroTurn: Bool,
    preActionActive: Bool,
    toCall: Int64
) -> Bool {
    !isHeroTurn && preActionActive && toCall > 0
}

public func computePreActionChipSizeDp(wheelSizeDp: Float) -> Float {
    min(wheelSizeDp, min(128, max(112, wheelSizeDp * 0.72)))
}

// MARK: - Poker-Pro Non-Linear Wheel Sizing Math

public struct ArcLandmark: Sendable, Equatable {
    public let label: String
    public let amount: Int64
    public let fraction: Float
    public let isPrimary: Bool

    public init(label: String, amount: Int64, fraction: Float, isPrimary: Bool = false) {
        self.label = label
        self.amount = amount
        self.fraction = fraction
        self.isPrimary = isPrimary
    }
}

/// Computes the exact legal pot-sized raise target (`currentBet + potAfterCall`).
public func computePotRaiseAmount(
    currentBet: Int64,
    potTotal: Int64,
    playerStreetBet: Int64,
    bigBlind: Int64
) -> Int64 {
    let safeBb = max(1, bigBlind)
    let callAmt = max(0, currentBet - playerStreetBet)
    let potAfterCall = max(safeBb, potTotal + callAmt)
    return currentBet + potAfterCall
}

private func roundToStep(_ value: Int64, step: Int64) -> Int64 {
    guard step > 1 else { return value }
    return ((value + step / 2) / step) * step
}

private func arcBreakpoints(
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isPlo4: Bool
) -> (usePiecewise: Bool, p1: Int64, p25: Int64, f1: Float, f2: Float) {
    if isPlo4 || maxTotal <= minRaise || potRaiseAmount <= minRaise || maxTotal <= potRaiseAmount {
        return (false, maxTotal, maxTotal, 1.0, 1.0)
    }
    let potUnit = max(max(1, bigBlind), potRaiseAmount - currentBet)
    let p25 = currentBet + Int64((Double(potUnit) * 2.5).rounded())
    if maxTotal <= p25 {
        return (true, potRaiseAmount, maxTotal, 0.60, 1.0)
    }
    return (true, potRaiseAmount, p25, 0.45, 0.82)
}

/// Exact inverse mapping: converts a bet amount to the `[0, 1]` arc knob fraction.
public func computeArcFractionFromAmount(
    amount: Int64,
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isPlo4: Bool
) -> Float {
    guard maxTotal > minRaise else { return 0 }
    let clamped = min(maxTotal, max(minRaise, amount))
    let bp = arcBreakpoints(
        minRaise: minRaise,
        maxTotal: maxTotal,
        potRaiseAmount: potRaiseAmount,
        currentBet: currentBet,
        bigBlind: bigBlind,
        isPlo4: isPlo4
    )
    if !bp.usePiecewise {
        return min(1, max(0, Float(clamped - minRaise) / Float(maxTotal - minRaise)))
    }
    if clamped <= bp.p1 {
        let denom = max(1, bp.p1 - minRaise)
        return Float(clamped - minRaise) / Float(denom) * bp.f1
    }
    if clamped <= bp.p25 || bp.f2 >= 1.0 {
        let denom = max(1, bp.p25 - bp.p1)
        return bp.f1 + Float(clamped - bp.p1) / Float(denom) * (bp.f2 - bp.f1)
    }
    let denom = max(1, maxTotal - bp.p25)
    return bp.f2 + Float(clamped - bp.p25) / Float(denom) * (1.0 - bp.f2)
}

/// Returns key poker landmarks lying strictly inside `(minRaise, maxTotal)` with their arc fractions.
public func computeArcLandmarks(
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    street: Street,
    isPlo4: Bool
) -> [ArcLandmark] {
    guard maxTotal > minRaise else { return [] }
    let safeBb = max(1, bigBlind)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    var candidates: [(String, Int64, Bool)] = []

    if street == .preflop && !isPlo4 {
        if currentBet <= safeBb {
            candidates = [
                ("2.2x", roundToStep((safeBb * 22) / 10, step: max(1, safeBb / 10)), false),
                ("2.5x", roundToStep((safeBb * 25) / 10, step: max(1, safeBb / 10)), false),
                ("3x", safeBb * 3, false),
                ("4x", safeBb * 4, true),
                ("1.5x Pot", currentBet + Int64((Double(potUnit) * 1.5).rounded()), false),
                ("2x Pot", currentBet + potUnit * 2, false),
            ]
        } else {
            candidates = [
                ("2.5x", (currentBet * 25) / 10, false),
                ("3x", currentBet * 3, false),
                ("Pot", potRaiseAmount, true),
                ("1.5x", currentBet + Int64((Double(potUnit) * 1.5).rounded()), false),
                ("2x", currentBet + potUnit * 2, false),
            ]
        }
    } else {
        candidates = [
            ("1/3", currentBet + potUnit / 3, false),
            ("1/2", currentBet + potUnit / 2, false),
            ("2/3", currentBet + (potUnit * 2) / 3, false),
            ("3/4", currentBet + (potUnit * 3) / 4, false),
            ("Pot", potRaiseAmount, true),
        ]
        if !isPlo4 {
            candidates.append(("1.25x", currentBet + Int64((Double(potUnit) * 1.25).rounded()), false))
            candidates.append(("1.5x", currentBet + Int64((Double(potUnit) * 1.5).rounded()), false))
            candidates.append(("2x", currentBet + potUnit * 2, false))
        }
    }

    var seen: Set<Int64> = []
    var result: [ArcLandmark] = []
    for (label, rawAmt, isPrimary) in candidates {
        guard rawAmt > minRaise && rawAmt < maxTotal && !seen.contains(rawAmt) else { continue }
        seen.insert(rawAmt)
        let frac = computeArcFractionFromAmount(
            amount: rawAmt,
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaiseAmount,
            currentBet: currentBet,
            bigBlind: safeBb,
            isPlo4: isPlo4
        )
        result.append(ArcLandmark(label: label, amount: rawAmt, fraction: frac, isPrimary: isPrimary))
    }
    return result.sorted { $0.fraction < $1.fraction }
}

/// Forward piecewise mapping with clean rounding & soft magnetic snapping on poker landmarks.
public func computeArcAmountFromFraction(
    fraction: Float,
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isPlo4: Bool,
    street: Street,
    enableMagneticSnap: Bool = true
) -> Int64 {
    guard maxTotal > minRaise else { return minRaise }
    let f = min(1, max(0, fraction))
    if f <= 0.002 { return minRaise }
    if f >= 0.998 { return maxTotal }

    if enableMagneticSnap {
        let landmarks = computeArcLandmarks(
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaiseAmount,
            currentBet: currentBet,
            bigBlind: bigBlind,
            street: street,
            isPlo4: isPlo4
        )
        if let nearest = landmarks.min(by: { abs($0.fraction - f) < abs($1.fraction - f) }),
           abs(nearest.fraction - f) <= 0.015 {
            return min(maxTotal, max(minRaise, nearest.amount))
        }
    }

    let safeBb = max(1, bigBlind)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    let bp = arcBreakpoints(
        minRaise: minRaise,
        maxTotal: maxTotal,
        potRaiseAmount: potRaiseAmount,
        currentBet: currentBet,
        bigBlind: safeBb,
        isPlo4: isPlo4
    )

    let raw: Int64
    let step: Int64
    if !bp.usePiecewise {
        raw = minRaise + Int64((Double(maxTotal - minRaise) * Double(f)).rounded())
        step = safeBb
    } else if f <= bp.f1 {
        let localF = Double(f / bp.f1)
        raw = minRaise + Int64((Double(bp.p1 - minRaise) * localF).rounded())
        step = safeBb
    } else if f <= bp.f2 || bp.f2 >= 1.0 {
        let spanF = max(0.001, bp.f2 - bp.f1)
        let localF = Double((f - bp.f1) / spanF)
        raw = bp.p1 + Int64((Double(bp.p25 - bp.p1) * localF).rounded())
        let fivePctPot = Int64((Double(potUnit) * 0.05).rounded())
        step = max(safeBb, roundToStep(fivePctPot, step: safeBb))
    } else {
        let localF = Double((f - bp.f2) / max(0.001, 1.0 - bp.f2))
        raw = bp.p25 + Int64((Double(maxTotal - bp.p25) * localF).rounded())
        let fifteenPctPot = Int64((Double(potUnit) * 0.15).rounded())
        step = max(safeBb, roundToStep(fifteenPctPot, step: safeBb))
    }

    if raw >= maxTotal - step / 2 {
        return maxTotal
    }
    let snapped = minRaise + ((raw - minRaise + step / 2) / step) * step
    return min(maxTotal, max(minRaise, snapped))
}

/// Adaptive `-` / `+` stepper: `1 BB` below Pot / preflop, landmark hops (`1.25x`, `1.5x`, `1.75x`, `2x`, `2.5x`, `3x`) above Pot.
public func computeAdaptiveStepAmount(
    currentAmount: Int64,
    direction: Int,
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isPlo4: Bool
) -> Int64 {
    guard maxTotal > minRaise else { return minRaise }
    let safeBb = max(1, bigBlind)
    let clamped = min(maxTotal, max(minRaise, currentAmount))
    if isPlo4 || maxTotal <= potRaiseAmount {
        return min(maxTotal, max(minRaise, clamped + Int64(direction) * safeBb))
    }

    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    let overbetStops: [Int64] = [1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0].map { mult in
        min(maxTotal, currentBet + Int64((Double(potUnit) * mult).rounded()))
    } + [maxTotal]

    if direction > 0 {
        if clamped < potRaiseAmount {
            return min(potRaiseAmount, clamped + safeBb)
        }
        if let nextStop = overbetStops.first(where: { $0 > clamped }) {
            return min(maxTotal, nextStop)
        }
        return maxTotal
    } else {
        if clamped <= potRaiseAmount {
            return max(minRaise, clamped - safeBb)
        }
        if let prevStop = overbetStops.reversed().first(where: { $0 < clamped }) {
            return max(potRaiseAmount, prevStop)
        }
        return max(minRaise, potRaiseAmount)
    }
}

/// Returns NLH overbet preset wedges (`1.25x`, `1.5x`, `2x`, `All`) when `maxTotal > potRaiseAmount`.
public func buildOverbetPresetWedges(
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isPlo4: Bool
) -> [RadialPresetWedge] {
    if isPlo4 || maxTotal <= potRaiseAmount {
        return []
    }
    let safeBb = max(1, bigBlind)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    let candidates: [(String, Int64)] = [
        ("1.25x", currentBet + Int64((Double(potUnit) * 1.25).rounded())),
        ("1.5x", currentBet + Int64((Double(potUnit) * 1.5).rounded())),
        ("2x", currentBet + potUnit * 2),
    ]
    var out: [RadialPresetWedge] = []
    var seen: Set<Int64> = []
    for (label, amt) in candidates {
        if amt > minRaise && amt < maxTotal && !seen.contains(amt) {
            seen.insert(amt)
            out.append(RadialPresetWedge(label: label, isCall: false, amount: amt))
        }
    }
    out.append(RadialPresetWedge(label: "All", isCall: false, amount: maxTotal))
    return out
}

/// Compact live readout label shown while scrubbing the arc or inside the custom keypad.
public func formatLiveSizingBadge(
    amount: Int64,
    currentBet: Int64,
    potTotal: Int64,
    playerStreetBet: Int64,
    bigBlind: Int64,
    street: Street,
    maxTotal: Int64,
    isPlo4: Bool
) -> String {
    if amount >= maxTotal && !isPlo4 {
        return "ALL-IN"
    }
    let safeBb = max(1, bigBlind)
    let callAmt = max(0, currentBet - playerStreetBet)
    let potAfterCall = max(safeBb, potTotal + callAmt)

    if street == .preflop && !isPlo4 {
        if currentBet <= safeBb {
            let mult = Double(amount) / Double(safeBb)
            return String(format: "%.1fx BB", mult).replacingOccurrences(of: ".0x", with: "x")
        } else {
            let mult = Double(amount) / Double(max(1, currentBet))
            let potPct = Int((Double(amount - currentBet) / Double(potAfterCall) * 100.0).rounded())
            return String(format: "%.1fx • %d%% Pot", mult, max(0, potPct)).replacingOccurrences(of: ".0x", with: "x")
        }
    }

    let ratio = Double(max(0, amount - currentBet)) / Double(potAfterCall)
    if ratio >= 0.99 {
        if abs(ratio - 1.0) <= 0.02 { return "Pot" }
        let formatted = String(format: "%.2fx Pot", ratio)
            .replacingOccurrences(of: ".00x", with: "x")
            .replacingOccurrences(of: "0x", with: "x")
        return formatted
    }
    let pct = max(0, Int((ratio * 100.0).rounded()))
    return "\(pct)% Pot"
}

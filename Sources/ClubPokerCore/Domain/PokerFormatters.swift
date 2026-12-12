import Foundation

public struct BetSizingPreset: Sendable, Equatable {
    public let label: String
    public let amount: Int64

    public init(label: String, amount: Int64) {
        self.label = label
        self.amount = amount
    }
}

/// Formats chip counts either as raw chips (`970`) or in Big Blinds (`48.5 BB`, `50 BB`).
public func formatChipAmount(
    chips: Int64,
    bigBlind: Int64,
    displayInBigBlinds: Bool
) -> String {
    if !displayInBigBlinds || bigBlind <= 0 {
        return String(chips)
    }
    let tenths = Int64((Double(chips) / Double(bigBlind) * 10.0).rounded())
    let whole = tenths / 10
    let frac = abs(tenths % 10)
    if frac == 0 {
        return "\(whole) BB"
    }
    if tenths < 0 && whole == 0 {
        return "-0.\(frac) BB"
    }
    return "\(whole).\(frac) BB"
}

/// Exact Pot-Limit Omaha (PLO4) maximum legal street bet total, mirroring `poker_eval::plo_max_street_bet`.
public func computePloMaxStreetBet(
    currentBet: Int64,
    playerStreetBet: Int64,
    totalPotIncludingStreetBets: Int64
) -> Int64 {
    let callAmount = max(0, currentBet - playerStreetBet)
    let potAfterCall = totalPotIncludingStreetBets + callAmount
    return currentBet + potAfterCall
}

/// Maximum legal street bet total for the given `variant`:
/// - NLH: entire stack (`heroStack + playerStreetBet`).
/// - PLO4: Pot-Limit max capped by Hero's stack.
public func computeMaxLegalStreetBet(
    variant: GameVariant,
    currentBet: Int64,
    playerStreetBet: Int64,
    heroStack: Int64,
    potTotal: Int64
) -> Int64 {
    let maxStackTotal = heroStack + playerStreetBet
    switch variant {
    case .nlh:
        return maxStackTotal
    case .plo4:
        return min(
            maxStackTotal,
            computePloMaxStreetBet(
                currentBet: currentBet,
                playerStreetBet: playerStreetBet,
                totalPotIncludingStreetBets: potTotal
            )
        )
    }
}

/// Context-aware bet sizing presets:
/// - NLH Preflop unopened/limped: `2.2x`, `2.5x`, `3x`, `All-In`
/// - NLH Preflop facing a raise: `2.5x`, `3x`, `Pot`, `All-In`
/// - PLO4 (all streets including Preflop): pot-relative fractions (`1/3`, `1/2`, `3/4`, `Pot`, plus `All-In` only if legal)
/// - NLH Postflop: `1/3`, `1/2`, `3/4`, `Pot`, `All-In`
public func computeBetSizingPresets(
    street: Street,
    currentBet: Int64,
    potTotal: Int64,
    bigBlind: Int64,
    minRaise: Int64,
    maxTotal: Int64,
    allowAllIn: Bool = true,
    variant: GameVariant = .nlh,
    playerStreetBet: Int64 = 0
) -> [BetSizingPreset] {
    let safeBb = max(1, bigBlind)
    let safePot = max(safeBb, potTotal)

    var raw: [(String, Int64)] = []
    if variant == .plo4 {
        let callAmt = max(0, currentBet - playerStreetBet)
        let potAfterCall = max(safeBb, safePot + callAmt)
        raw.append(("1/3", currentBet + potAfterCall / 3))
        raw.append(("1/2", currentBet + potAfterCall / 2))
        raw.append(("3/4", currentBet + (potAfterCall * 3) / 4))
        raw.append(("Pot", maxTotal))
        if allowAllIn {
            raw.append(("All-In", maxTotal))
        }
    } else if street == .preflop {
        if currentBet <= safeBb {
            raw.append(("2.2x", (safeBb * 22) / 10))
            raw.append(("2.5x", (safeBb * 25) / 10))
            raw.append(("3x", safeBb * 3))
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            } else {
                raw.append(("Pot", maxTotal))
            }
        } else {
            raw.append(("2.5x", (currentBet * 25) / 10))
            raw.append(("3x", currentBet * 3))
            raw.append(("Pot", allowAllIn ? (currentBet + safePot) : maxTotal))
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            }
        }
    } else {
        raw.append(("1/3", currentBet + safePot / 3))
        raw.append(("1/2", currentBet + safePot / 2))
        raw.append(("3/4", currentBet + (safePot * 3) / 4))
        raw.append(("Pot", allowAllIn ? (currentBet + safePot) : maxTotal))
        if allowAllIn {
            raw.append(("All-In", maxTotal))
        }
    }

    let lowerBound = min(minRaise, maxTotal)
    let mapped = raw.map { label, target in
        let clamped = min(maxTotal, max(lowerBound, target))
        return BetSizingPreset(label: label, amount: clamped)
    }

    if allowAllIn && variant != .plo4 {
        return mapped
    }

    // Deduplicate clamped amounts while preserving order and preferring 1/2 over 1/3, and Pot/All-In at top
    var result: [BetSizingPreset] = []
    var indexByAmount: [Int64: Int] = [:]
    for preset in mapped {
        if let existingIdx = indexByAmount[preset.amount] {
            let existing = result[existingIdx]
            let shouldReplace = preset.label == "Pot" ||
                preset.label == "All-In" ||
                (existing.label == "1/3" && preset.label == "1/2")
            if shouldReplace {
                result[existingIdx] = preset
            }
        } else {
            indexByAmount[preset.amount] = result.count
            result.append(preset)
        }
    }
    return result
}

// MARK: - Table Ring & Wager Pill Geometry

public struct SeatPosition: Sendable, Equatable {
    public let visualSlot: Int
    public let centerX: Float
    public let centerY: Float
    public let left: Float
    public let top: Float
    public let right: Float
    public let bottom: Float

    public init(
        visualSlot: Int,
        centerX: Float,
        centerY: Float,
        left: Float,
        top: Float,
        right: Float,
        bottom: Float
    ) {
        self.visualSlot = visualSlot
        self.centerX = centerX
        self.centerY = centerY
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }
}

public struct SeatRingGeometry: Sendable, Equatable {
    public let cx: Float
    public let cy: Float
    public let rx: Float
    public let ry: Float
    public let badgeWidth: Float
    public let badgeHeight: Float
    public let compact: Bool
    public let seats: [SeatPosition]

    public init(
        cx: Float,
        cy: Float,
        rx: Float,
        ry: Float,
        badgeWidth: Float,
        badgeHeight: Float,
        compact: Bool,
        seats: [SeatPosition]
    ) {
        self.cx = cx
        self.cy = cy
        self.rx = rx
        self.ry = ry
        self.badgeWidth = badgeWidth
        self.badgeHeight = badgeHeight
        self.compact = compact
        self.seats = seats
    }
}

public func computeSeatRingGeometry(
    widthDp: Float,
    heightDp: Float,
    totalSeats: Int,
    heroSeat: Int = 0,
    edgeMarginDp: Float = 4,
    bottomMarginDp: Float? = nil
) -> SeatRingGeometry {
    _ = heroSeat
    let resolvedBottomMargin = bottomMarginDp ?? edgeMarginDp
    let seatCount = max(2, totalSeats)
    let compact = seatCount >= 7
    let badgeW: Float = compact ? 64 : 84
    let badgeH: Float = compact ? 56 : 78
    let halfW = badgeW / 2
    let halfH = badgeH / 2

    let usableHeight = max(badgeH, heightDp - max(0, resolvedBottomMargin - edgeMarginDp))
    let cx = widthDp / 2
    let cy = usableHeight * 0.50

    let minX = edgeMarginDp + halfW
    let maxX = max(minX, widthDp - edgeMarginDp - halfW)
    let minY = edgeMarginDp + halfH
    let maxY = max(minY, heightDp - resolvedBottomMargin - halfH)

    let rx = max(0, (maxX - minX) / 2)
    let ry = max(0, (maxY - minY) / 2)

    let normalizedAnchors: [(Float, Float)]?
    switch seatCount {
    case 2:
        normalizedAnchors = [
            (0.50, 0.92),
            (0.50, 0.13),
        ]
    case 6:
        normalizedAnchors = [
            (0.50, 0.92),
            (0.13, 0.78),
            (0.13, 0.23),
            (0.50, 0.10),
            (0.87, 0.23),
            (0.87, 0.78),
        ]
    case 9:
        normalizedAnchors = [
            (0.50, 0.91),
            (0.11, 0.78),
            (0.10, 0.56),
            (0.11, 0.34),
            (0.32, 0.12),
            (0.68, 0.12),
            (0.89, 0.34),
            (0.90, 0.56),
            (0.89, 0.78),
        ]
    default:
        normalizedAnchors = nil
    }

    let positions: [SeatPosition]
    if let anchors = normalizedAnchors {
        positions = anchors.enumerated().map { visualSlot, norm in
            let x = min(maxX, max(minX, widthDp * norm.0))
            let y = min(maxY, max(minY, heightDp * norm.1))
            return SeatPosition(
                visualSlot: visualSlot,
                centerX: x,
                centerY: y,
                left: x - halfW,
                top: y - halfH,
                right: x + halfW,
                bottom: y + halfH
            )
        }
    } else {
        let ellipseRx = min(rx, widthDp * 0.43)
        let ellipseRy = min(ry, usableHeight * 0.40)
        positions = (0..<seatCount).map { visualSlot in
            let angle = (Double.pi / 2.0) + (2.0 * Double.pi * Double(visualSlot) / Double(seatCount))
            let x = min(maxX, max(minX, cx + ellipseRx * Float(cos(angle))))
            let y = min(maxY, max(minY, cy + ellipseRy * Float(sin(angle))))
            return SeatPosition(
                visualSlot: visualSlot,
                centerX: x,
                centerY: y,
                left: x - halfW,
                top: y - halfH,
                right: x + halfW,
                bottom: y + halfH
            )
        }
    }

    return SeatRingGeometry(
        cx: cx,
        cy: cy,
        rx: rx,
        ry: ry,
        badgeWidth: badgeW,
        badgeHeight: badgeH,
        compact: compact,
        seats: positions
    )
}

public func computeBetChipCenter(
    pos: SeatPosition,
    geom: SeatRingGeometry,
    heroInDock: Bool = false,
    hasDualBoard: Bool = false
) -> (x: Float, y: Float) {
    let dx = pos.centerX - geom.cx
    let dy = pos.centerY - geom.cy
    let pillHalfW: Float = 39
    let pillHalfH: Float = 13

    let keepOutLeft = geom.cx - 122
    let keepOutRight = geom.cx + 122
    let keepOutTop = geom.cy - 70
    let keepOutBottom = geom.cy + (hasDualBoard ? 92 : 56)

    var bx: Float
    var by: Float
    if pos.visualSlot == 0 {
        bx = geom.cx
        if heroInDock {
            by = max(keepOutBottom + pillHalfH + 6, pos.centerY - 12)
        } else {
            by = max(keepOutBottom + pillHalfH + 4, pos.top - pillHalfH - 10)
        }
    } else if abs(dx) < geom.rx * 0.25 && dy < 0 {
        bx = pos.centerX
        by = min(keepOutTop - pillHalfH - 4, pos.bottom + pillHalfH + 6)
    } else if dy < 0 {
        bx = geom.cx + dx * 0.56
        by = pos.centerY + 30
    } else {
        bx = geom.cx + dx * 0.56
        by = pos.centerY + 22
    }

    let hitsX = (bx + pillHalfW) > keepOutLeft && (bx - pillHalfW) < keepOutRight
    let hitsY = (by + pillHalfH) > keepOutTop && (by - pillHalfH) < keepOutBottom
    if hitsX && hitsY {
        if pos.centerY < geom.cy {
            by = keepOutTop - pillHalfH - 6
        } else {
            by = keepOutBottom + pillHalfH + 6
        }
    }

    return (bx, by)
}

public func formatCompactTableCode(roomCode: String?, tableIdOrCode: String) -> String {
    let trimmedRoom = roomCode?.trimmingCharacters(in: .whitespacesAndNewlines)
    let hasRoom = trimmedRoom.map { !$0.isEmpty } ?? false
    let raw = (hasRoom ? trimmedRoom : nil) ?? tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
    if !hasRoom && raw.count > 8 && raw.allSatisfy({ $0.isASCII && $0.isNumber }) {
        return "ID …\(raw.suffix(4))"
    }
    return raw
}

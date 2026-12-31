import Foundation

/// Minimum WCAG 2.2 AA / Apple HIG touch target dimension (in points) for table top-bar controls.
public let tableTopBarMinTouchTarget: CGFloat = 44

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

/// Exact Pot-Limit Omaha (PLO4 / PLO5) maximum legal street bet total, mirroring `poker_eval::plo_max_street_bet`.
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
/// - PLO4 / PLO5: Pot-Limit max capped by Hero's stack.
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
    case .plo4, .plo5:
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

/// True only when Hero can legally put in a bet/raise above `currentBet` AND at least one
/// other player still has chips behind and can act (not empty/folded/sittingOut/allIn).
public func computeCanRaise(
    maxTotal: Int64,
    currentBet: Int64,
    heroSeat: Int,
    seats: [SeatView]
) -> Bool {
    guard maxTotal > currentBet else { return false }
    return seats.contains { s in
        s.seat != heroSeat &&
            s.status != .empty &&
            s.status != .folded &&
            s.status != .sittingOut &&
            s.status != .allIn &&
            s.stack > 0 &&
            (s.holeCardCount > 0 || !s.holeCards.isEmpty || s.streetBet > 0)
    }
}

/// Context-aware bet sizing presets:
/// - NLH Preflop unopened/limped: `2.2x`, `2.5x`, `3x`, `All-In`
/// - NLH Preflop facing a raise: `2.5x`, `3x`, `Pot`, `All-In`
/// - PLO4 (all streets including Preflop): pot-relative fractions (`1/3`, `1/2`, `3/4`, `Pot`, plus `All-In` only if legal)
/// - NLH Postflop: `1/3`, `1/2`, `3/4`, `Pot`, `All-In`
private func gcdInt64(_ a: Int64, _ b: Int64) -> Int64 {
    var x = abs(a)
    var y = abs(b)
    while y != 0 {
        let r = x % y
        x = y
        y = r
    }
    return x
}

public func computeTableChipUnit(smallBlind: Int64, bigBlind: Int64, ante: Int64 = 0) -> Int64 {
    let safeBb = max(1, bigBlind)
    let base = smallBlind > 0 ? gcdInt64(smallBlind, safeBb) : max(1, safeBb / 2)
    let withAnte = ante > 0 ? gcdInt64(base, ante) : base
    return max(1, withAnte)
}

public func roundToChipUnit(_ amount: Int64, chipUnit: Int64) -> Int64 {
    guard chipUnit > 1 else { return amount }
    return ((amount + chipUnit / 2) / chipUnit) * chipUnit
}

public func computeBetSizingPresets(
    street: Street,
    currentBet: Int64,
    potTotal: Int64,
    bigBlind: Int64,
    minRaise: Int64,
    maxTotal: Int64,
    allowAllIn: Bool = true,
    variant: GameVariant = .nlh,
    playerStreetBet: Int64 = 0,
    smallBlind: Int64 = 0,
    customPreflopMultipliers: [Float]? = nil,
    customPostflopPotPcts: [Int]? = nil
) -> [BetSizingPreset] {
    let safeBb = max(1, bigBlind)
    let safePot = max(safeBb, potTotal)
    let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
    let validPreflop: [Float]? = {
        guard let list = customPreflopMultipliers, list.count == 3, list.allSatisfy({ $0 > 0 }) else { return nil }
        return list.sorted()
    }()
    let validPostflop: [Int]? = {
        guard let list = customPostflopPotPcts, list.count == 3, list.allSatisfy({ $0 > 0 }) else { return nil }
        return list.sorted()
    }()
    let formatMultLabel: (Float) -> String = { m in
        let tenths = Int((m * 10).rounded())
        return (tenths % 10 == 0) ? "\(tenths / 10)x" : "\(tenths / 10).\(tenths % 10)x"
    }

    var raw: [(String, Int64)] = []
    if variant.isOmaha {
        let callAmt = max(0, currentBet - playerStreetBet)
        let potAfterCall = max(safeBb, safePot + callAmt)
        let filteredPloPcts = validPostflop?.filter { (1...99).contains($0) }
        let ploPcts = (filteredPloPcts?.count ?? 0) >= 2 ? filteredPloPcts! : [33, 50, 75]
        let pickedPcts = callAmt > 0 ? Array(ploPcts.suffix(2)) : Array(ploPcts.prefix(3))
        for pct in pickedPcts {
            raw.append(("\(pct)%", roundToChipUnit(currentBet + (potAfterCall * Int64(pct)) / 100, chipUnit: chipUnit)))
        }
        if allowAllIn {
            raw.append(("All-In", maxTotal))
        } else {
            raw.append(("Pot", maxTotal))
        }
    } else if street == .preflop {
        if currentBet <= safeBb {
            if let validPreflop {
                for mult in validPreflop {
                    let target = roundToChipUnit(Int64(Double(safeBb) * Double(mult)), chipUnit: chipUnit)
                    let label = (target == safeBb * 2 && mult > 2.0 && mult < 2.3) ? "2x" : formatMultLabel(mult)
                    raw.append((label, target))
                }
            } else {
                let open22 = roundToChipUnit((safeBb * 22) / 10, chipUnit: chipUnit)
                let open22Label = (open22 == safeBb * 2) ? "2x" : "2.2x"
                raw.append((open22Label, open22))
                raw.append(("2.5x", roundToChipUnit((safeBb * 25) / 10, chipUnit: chipUnit)))
                raw.append(("3x", safeBb * 3))
            }
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            } else {
                raw.append(("Pot", maxTotal))
            }
        } else {
            raw.append(("2.5x", roundToChipUnit((currentBet * 25) / 10, chipUnit: chipUnit)))
            raw.append(("3x", currentBet * 3))
            raw.append(("Pot", allowAllIn ? roundToChipUnit(currentBet + safePot, chipUnit: chipUnit) : maxTotal))
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            }
        }
    } else {
        let callAmt = max(0, currentBet - playerStreetBet)
        if callAmt > 0 {
            // Facing a postflop bet in NLH: raise in bet multiples + true pot-sized raise
            raw.append(("Min", minRaise))
            raw.append(("3x", currentBet * 3))
            raw.append(("Pot", allowAllIn ? roundToChipUnit(currentBet + safePot + callAmt, chipUnit: chipUnit) : maxTotal))
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            }
        } else {
            if let validPostflop {
                for pct in validPostflop {
                    raw.append(("\(pct)%", roundToChipUnit(currentBet + (safePot * Int64(pct)) / 100, chipUnit: chipUnit)))
                }
            } else {
                raw.append(("1/3", roundToChipUnit(currentBet + safePot / 3, chipUnit: chipUnit)))
                raw.append(("1/2", roundToChipUnit(currentBet + safePot / 2, chipUnit: chipUnit)))
                raw.append(("3/4", roundToChipUnit(currentBet + (safePot * 3) / 4, chipUnit: chipUnit)))
            }
            raw.append(("Pot", allowAllIn ? roundToChipUnit(currentBet + safePot, chipUnit: chipUnit) : maxTotal))
            if allowAllIn {
                raw.append(("All-In", maxTotal))
            }
        }
    }

    let lowerBound = min(minRaise, maxTotal)
    let mapped = raw.map { label, target in
        let clamped = min(maxTotal, max(lowerBound, target))
        return BetSizingPreset(label: label, amount: clamped)
    }

    if allowAllIn && !variant.isOmaha {
        return mapped
    }

    // Deduplicate clamped amounts while preserving order and preferring Pot/All-In at top and higher % over lower %
    var result: [BetSizingPreset] = []
    var indexByAmount: [Int64: Int] = [:]
    for preset in mapped {
        if let existingIdx = indexByAmount[preset.amount] {
            let existing = result[existingIdx]
            let shouldReplace = preset.label == "Pot" ||
                preset.label == "All-In" ||
                (existing.label == "1/3" && preset.label == "1/2") ||
                (existing.label.hasSuffix("%") && preset.label.hasSuffix("%"))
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
    bottomMarginDp: Float? = nil,
    isReplay: Bool = false
) -> SeatRingGeometry {
    _ = heroSeat
    let resolvedBottomMargin = bottomMarginDp ?? edgeMarginDp
    let seatCount = max(2, totalSeats)
    let compact = seatCount >= 7
    let badgeW: Float = isReplay
        ? (compact ? 60 : 68)
        : (compact ? 64 : (widthDp < 400 ? 74 : 84))
    let badgeH: Float = isReplay ? 50 : (compact ? 56 : 78)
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
            (0.50, 0.91),
            (0.11, 0.69),
            (0.11, 0.31),
            (0.50, 0.10),
            (0.89, 0.31),
            (0.89, 0.69),
        ]
    case 9:
        normalizedAnchors = [
            (0.50, 0.91),
            (0.16, 0.81),
            (0.09, 0.54),
            (0.11, 0.28),
            (0.32, 0.08),
            (0.68, 0.08),
            (0.89, 0.28),
            (0.91, 0.54),
            (0.84, 0.81),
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
    hasDualBoard: Bool = false,
    isReplay: Bool = false
) -> (x: Float, y: Float) {
    let dx = pos.centerX - geom.cx
    let dy = pos.centerY - geom.cy

    if isReplay {
        let pillHalfW: Float = 26
        let pillHalfH: Float = 9
        let isCompactReplay = geom.cy < 125 || geom.cx < 182.5
        let keepOutHalfW: Float = isCompactReplay ? 62 : 76
        let keepOutHalfTop: Float = hasDualBoard
            ? (isCompactReplay ? 36 : 45)
            : (isCompactReplay ? 26 : 32)
        let keepOutHalfBottom: Float = keepOutHalfTop

        let keepOutLeft = geom.cx - keepOutHalfW
        let keepOutRight = geom.cx + keepOutHalfW
        let keepOutTop = geom.cy - keepOutHalfTop
        let keepOutBottom = geom.cy + keepOutHalfBottom

        var bx: Float
        var by: Float

        if pos.visualSlot == 0 {
            // In replay mode Hero's hole cards sit directly above the avatar, so place
            // the wager chip cleanly to the left of Hero's pod instead of over the cards.
            bx = max(pillHalfW + 4, pos.left - pillHalfW - 3)
            by = max(keepOutBottom + pillHalfH + 2, pos.centerY - 4)
        } else if abs(dx) < geom.rx * 0.25 && dy < 0 {
            let upperVisualBottom = pos.centerY + 23
            bx = pos.centerX
            by = min(
                keepOutTop - pillHalfH - 2,
                max(upperVisualBottom + pillHalfH + 2, (upperVisualBottom + keepOutTop) * 0.5)
            )
        } else {
            let sideSeatClearX = dx < 0
                ? (pos.right + pillHalfW + 3)
                : (pos.left - pillHalfW - 3)
            let centerLimitX = dx < 0
                ? max(sideSeatClearX, geom.cx - 34 - pillHalfW - 2)
                : min(sideSeatClearX, geom.cx + 34 + pillHalfW + 2)
            bx = dx < 0 ? min(sideSeatClearX, centerLimitX) : max(sideSeatClearX, centerLimitX)

            if dy < 0 {
                by = min(keepOutTop - pillHalfH - 2, pos.centerY + 12)
            } else if abs(dy) < 22 {
                // Middle-side seats (e.g. 9-max Slots 2 & 7): drop cleanly below the board & clear adjacent lower corner seat
                bx = dx < 0
                    ? max(bx, geom.cx - 34 - pillHalfW)
                    : min(bx, geom.cx + 34 + pillHalfW)
                by = keepOutBottom + pillHalfH + 3
            } else {
                by = max(keepOutBottom + pillHalfH + 2, pos.centerY - 8)
            }
        }

        let hitsX = (bx + pillHalfW) > keepOutLeft && (bx - pillHalfW) < keepOutRight
        let hitsY = (by + pillHalfH) > keepOutTop && (by - pillHalfH) < keepOutBottom
        if hitsX && hitsY && pos.visualSlot != 0 {
            if pos.centerY < geom.cy {
                by = keepOutTop - pillHalfH - 3
            } else {
                by = keepOutBottom + pillHalfH + 3
            }
        }

        let minSafeY = pillHalfH + 3
        let maxHeroBottom = geom.seats.first(where: { $0.visualSlot == 0 })?.bottom ?? (geom.cy * 2 - 4)
        let maxSafeY = max(minSafeY, maxHeroBottom - pillHalfH - 2)
        by = min(maxSafeY, max(minSafeY, by))

        return (bx, by)
    }

    let pillHalfW: Float = 39
    let pillHalfH: Float = 13

    let keepOutLeft = geom.cx - 122
    let keepOutRight = geom.cx + 122
    let dualHalfH = max(82, min(106, geom.ry * 0.84))
    let singleKeepOutTopOffset: Float = geom.cy >= 215 ? 74 : min(60, max(44, geom.cy * 0.24))
    let singleKeepOutBottomOffset: Float = geom.cy >= 215 ? 56 : min(56, max(44, geom.cy * 0.25))
    let keepOutTop: Float = geom.cy - (hasDualBoard ? dualHalfH : singleKeepOutTopOffset)
    let keepOutBottom: Float = geom.cy + (hasDualBoard ? dualHalfH + 4 : singleKeepOutBottomOffset)

    var bx: Float
    var by: Float
    let extraBottom: Float = geom.compact ? 16 : 14
    let seatHalfW: Float = geom.badgeWidth / 2
    let visPillHalfW: Float = geom.compact ? 28 : 31
    let isMidSideNineMax = geom.compact && pos.visualSlot != 0 && abs(dy) < geom.ry * 0.30
    let isUpperSideNineMax = geom.compact && pos.visualSlot != 0 && dy < 0 && !isMidSideNineMax && pos.centerY >= geom.cy * 0.50 && abs(dx) >= geom.rx * 0.25
    let seatVisualBottom = pos.bottom + extraBottom
    let hasTopCenter = geom.seats.contains { other in
        other.visualSlot != pos.visualSlot &&
            abs(other.centerX - geom.cx) < geom.rx * 0.25 &&
            other.centerY < geom.cy
    }

    var potCornerClear = false
    if pos.visualSlot == 0 {
        let minClearY = keepOutBottom + pillHalfH + 2
        if heroInDock {
            bx = geom.cx
            by = max(minClearY, pos.centerY - 12)
        } else {
            let heroAvatarHalfW: Float = geom.compact ? 21 : 27
            let maxClearY = pos.top - pillHalfH - 2
            if minClearY <= maxClearY {
                bx = geom.cx
                by = min(maxClearY, max(minClearY, pos.top - pillHalfH - 10))
            } else {
                // Compact dual-board: place Hero's chip diagonally right of Hero avatar & below R2
                bx = min(geom.cx * 2 - pillHalfW - 6, geom.cx + heroAvatarHalfW + pillHalfW + 3)
                by = minClearY
            }
        }
    } else if abs(dx) < geom.rx * 0.25 && dy < 0 {
        let minClearY = seatVisualBottom + pillHalfH + 4
        let maxClearY = keepOutTop - pillHalfH - 2
        if minClearY <= maxClearY {
            bx = pos.centerX
            by = minClearY + (maxClearY - minClearY) * 0.45
        } else {
            bx = pos.centerX
            by = max(seatVisualBottom + pillHalfH + 1, min(keepOutTop - pillHalfH + 4, (seatVisualBottom + keepOutTop) * 0.5))
        }
    } else if dy < 0 && pos.centerY < geom.cy * 0.50 {
        // Top-row corner/side seats (9-max slots 4/5 & 6-max slots 2/4): cleanly BELOW stack pill
        let inwardShift: Float = (geom.compact && !hasTopCenter) ? 18 : 6
        bx = pos.centerX + (dx > 0 ? -inwardShift : inwardShift)
        by = seatVisualBottom + pillHalfH + (geom.compact ? 2 : 4)
        if hasTopCenter, let tc = geom.seats.first(where: {
            $0.visualSlot != pos.visualSlot && abs($0.centerX - geom.cx) < geom.rx * 0.25 && $0.centerY < geom.cy
        }) {
            let tcLeft = tc.centerX - seatHalfW
            let tcRight = tc.centerX + seatHalfW
            if dx < 0 && bx + pillHalfW > tcLeft - 4 {
                bx = min(bx, tcLeft - pillHalfW - 4)
            } else if dx > 0 && bx - pillHalfW < tcRight + 4 {
                bx = max(bx, tcRight + pillHalfW + 4)
            }
        }
        if by + pillHalfH > keepOutTop - 2 {
            by = max(seatVisualBottom + pillHalfH + 2, keepOutTop - pillHalfH - 2)
        }
    } else if isMidSideNineMax {
        // 9-max Mid-Left / Mid-Right seats (slots 2/7): on single-board, place ABOVE-INWARD of the player
        // in the open felt corner beside the POT pill and cleanly above the 5 community cards.
        // On compact widths where the pill would collide with the POT pill, drop cleanly below the board.
        if !hasDualBoard {
            let candidateX = dx < 0 ? (pos.centerX + seatHalfW + visPillHalfW) : (pos.centerX - seatHalfW - visPillHalfW)
            let hitsPotX = (candidateX + visPillHalfW) > (geom.cx - 50) && (candidateX - visPillHalfW) < (geom.cx + 50)
            bx = candidateX
            if hitsPotX {
                by = max(pos.centerY + 16, keepOutBottom + pillHalfH + 2)
            } else {
                by = geom.cy - 24
                potCornerClear = true
            }
        } else {
            bx = dx < 0 ? (pos.centerX + seatHalfW + visPillHalfW + 2) : (pos.centerX - seatHalfW - visPillHalfW - 2)
            by = max(pos.centerY + 16, keepOutBottom + pillHalfH + 2)
        }
    } else if dy < 0 {
        // Mid-upper side seats (9-max slots 3/6): strictly inward beside avatar
        let candidateX = dx < 0 ? (pos.centerX + seatHalfW + visPillHalfW + 1) : (pos.centerX - seatHalfW - visPillHalfW - 1)
        bx = candidateX
        if isUpperSideNineMax && !hasDualBoard {
            let hitsPotX = (candidateX + visPillHalfW) > (geom.cx - 50) && (candidateX - visPillHalfW) < (geom.cx + 50)
            if hitsPotX {
                by = min(geom.cy - 52, keepOutTop - pillHalfH - 2)
            } else {
                by = min(geom.cy - 52, max(134, max(pos.centerY + 24, keepOutTop - pillHalfH - 2)))
                potCornerClear = true
            }
        } else {
            by = min(keepOutTop - pillHalfH - 2, pos.centerY + (geom.compact ? 20 : 4))
        }
    } else if geom.compact && pos.visualSlot != 0 && pos.centerY > geom.cy * 1.4 && (pos.top - pillHalfH - 1) >= (keepOutBottom + pillHalfH + 2) {
        // 9-max lower corner seats (slots 1/8): place above-inward of avatar (clearing hole cards & forming an arc with Hero)
        bx = pos.centerX + (dx < 0 ? 54 : -54)
        by = max(keepOutBottom + pillHalfH + 2, pos.top - pillHalfH - 1)
    } else if !geom.compact && pos.centerY > geom.cy * 1.4 && (pos.top - pillHalfH - 4) >= (keepOutBottom + pillHalfH + 2) {
        // 6-max lower corner seats: cleanly ABOVE own avatar, slid away from Hero
        bx = pos.centerX
        by = pos.top - pillHalfH - 8
        if let hero = geom.seats.first(where: { $0.visualSlot == 0 }) {
            let heroLeft = hero.centerX - seatHalfW
            let heroRight = hero.centerX + seatHalfW
            if dx < 0 && bx + pillHalfW > heroLeft - 4 {
                bx = heroLeft - pillHalfW - 4
            } else if dx > 0 && bx - pillHalfW < heroRight + 4 {
                bx = heroRight + pillHalfW + 4
            }
        }
    } else {
        // 9-max lower/mid side seats & tight 6-max lower seats: strictly inward beside avatar
        bx = dx < 0 ? (pos.centerX + seatHalfW + visPillHalfW + 2) : (pos.centerX - seatHalfW - visPillHalfW - 2)
        by = pos.centerY > geom.cy * 1.4 ? (pos.centerY - 10) : (pos.centerY - 8)
    }

    bx = min(max(pillHalfW + 4, geom.cx * 2 - pillHalfW - 4), max(pillHalfW + 4, bx))
    by = min(max(pillHalfH + 4, geom.cy * 2 - pillHalfH - 4), max(pillHalfH + 4, by))

    let inSingleBoardPotCorner = potCornerClear && !hasDualBoard
    let hitsX = (bx + pillHalfW) > keepOutLeft && (bx - pillHalfW) < keepOutRight
    let hitsY = (by + pillHalfH) > keepOutTop && (by - pillHalfH) < keepOutBottom
    if !inSingleBoardPotCorner && hitsX && hitsY && pos.visualSlot != 0 {
        if pos.centerY < geom.cy {
            by = keepOutTop - pillHalfH - 4
        } else {
            by = min(geom.cy * 2 - pillHalfH - 4, keepOutBottom + pillHalfH + 2)
        }
    }

    // Final safety pass: never overlap own seat's avatar or stack pill (nudge horizontally so board keep-out stays intact)
    if pos.visualSlot != 0 {
        let ownLeft = pos.centerX - seatHalfW
        let ownRight = pos.centerX + seatHalfW
        let ownVisualBottom = isMidSideNineMax ? (pos.bottom + 2) : seatVisualBottom
        let overlapsOwn = (bx + visPillHalfW) > ownLeft &&
            (bx - visPillHalfW) < ownRight &&
            (by + pillHalfH) > pos.top &&
            (by - pillHalfH) < ownVisualBottom
        if overlapsOwn {
            if abs(dx) < geom.rx * 0.25 {
                let candX = ownRight + visPillHalfW + 4
                bx = candX + pillHalfW <= geom.cx * 2 - 4 ? candX : max(pillHalfW + 4, ownLeft - visPillHalfW - 4)
            } else {
                let inwardX = dx < 0 ? (ownRight + visPillHalfW + 3) : (ownLeft - visPillHalfW - 3)
                let hitsInwardBoard = (inwardX + pillHalfW) > keepOutLeft &&
                    (inwardX - pillHalfW) < keepOutRight &&
                    (by + pillHalfH) > keepOutTop &&
                    (by - pillHalfH) < keepOutBottom
                if !hitsInwardBoard {
                    bx = min(max(pillHalfW + 4, geom.cx * 2 - pillHalfW - 4), max(pillHalfW + 4, inwardX))
                } else {
                    let altX = dx < 0 ? (ownLeft - visPillHalfW - 3) : (ownRight + visPillHalfW + 3)
                    bx = min(max(pillHalfW + 4, geom.cx * 2 - pillHalfW - 4), max(pillHalfW + 4, altX))
                }
            }
        }
    }

    let minSafeY = pillHalfH + 4
    let maxHeroBottom = geom.seats.first(where: { $0.visualSlot == 0 })?.bottom ?? (geom.cy * 2 - 4)
    let maxSafeY = max(minSafeY, maxHeroBottom - pillHalfH - 2)
    by = min(maxSafeY, max(minSafeY, by))

    if pos.visualSlot != 0 && dy > 0 && !inSingleBoardPotCorner {
        if let hero = geom.seats.first(where: { $0.visualSlot == 0 }) {
            let heroMinClearY = keepOutBottom + pillHalfH + 2
            let heroMaxClearY = hero.top - pillHalfH - 2
            if heroMinClearY <= heroMaxClearY {
                let heroChipY = min(heroMaxClearY, max(heroMinClearY, hero.top - pillHalfH - 10))
                let hitsHeroChipX = (bx + visPillHalfW) > (geom.cx - visPillHalfW) && (bx - visPillHalfW) < (geom.cx + visPillHalfW)
                let hitsHeroChipY = abs(by - heroChipY) < (pillHalfH * 2 + 2)
                if hitsHeroChipX && hitsHeroChipY {
                    by = min(geom.cy * 2 - pillHalfH - 4, heroChipY + pillHalfH * 2 + 4)
                }
            }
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

public func formatReadableVariantName(_ variant: String) -> String {
    switch variant.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "PLO5": return "5-Card Omaha"
    case "PLO4", "OMAHA": return "Omaha"
    case "ROE", "MIXED": return "Mixed"
    default: return "Hold'em"
    }
}

public func formatAutoTableName(
    variant: String,
    smallBlind: Int64 = 0,
    bigBlind: Int64 = 0,
    date: Date = Date()
) -> String {
    _ = smallBlind
    _ = bigBlind
    let cal = Calendar.current
    let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    let weekdayIdx = max(0, min(6, cal.component(.weekday, from: date) - 1))
    let day = dayNames[weekdayIdx]
    let hour = cal.component(.hour, from: date)
    let timeOfDay: String
    switch hour {
    case 5...11: timeOfDay = "Morning"
    case 12...16: timeOfDay = "Afternoon"
    case 17...20: timeOfDay = "Evening"
    default: timeOfDay = "Night"
    }
    let game = formatReadableVariantName(variant)
    return "\(day) \(timeOfDay) \(game)"
}

public func disambiguateTableName(
    baseName: String,
    existingNamesOnSameDay: [String]
) -> String {
    let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanBase = trimmed.isEmpty ? "Poker Table" : trimmed
    let taken = Set(existingNamesOnSameDay.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
    if !taken.contains(cleanBase.lowercased()) {
        return cleanBase
    }
    var n = 2
    while taken.contains("\(cleanBase) #\(n)".lowercased()) {
        n += 1
    }
    return "\(cleanBase) #\(n)"
}

public func isSameLocalCalendarDay(_ aMillis: Int64, _ bMillis: Int64) -> Bool {
    guard aMillis > 0, bMillis > 0 else { return false }
    let aDate = Date(timeIntervalSince1970: Double(aMillis) / 1000.0)
    let bDate = Date(timeIntervalSince1970: Double(bMillis) / 1000.0)
    return Calendar.current.isDate(aDate, inSameDayAs: bDate)
}

public struct OpponentCardOverlayLayout: Sendable, Equatable {
    public let cardWidth: CGFloat
    public let cardHeight: CGFloat
    public let cardSpacing: CGFloat
    public let cardsOffsetX: CGFloat
    public let cardsOffsetY: CGFloat
    public let pillOffsetX: CGFloat
    public let pillOffsetY: CGFloat

    public init(
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        cardSpacing: CGFloat,
        cardsOffsetX: CGFloat,
        cardsOffsetY: CGFloat,
        pillOffsetX: CGFloat,
        pillOffsetY: CGFloat
    ) {
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.cardSpacing = cardSpacing
        self.cardsOffsetX = cardsOffsetX
        self.cardsOffsetY = cardsOffsetY
        self.pillOffsetX = pillOffsetX
        self.pillOffsetY = pillOffsetY
    }
}

public func computeOpponentCardOverlayLayout(
    seatCenterX: CGFloat,
    seatTopY: CGFloat,
    arenaWidth: CGFloat,
    cardCount: Int,
    isRevealed: Bool,
    hasOpponentCards: Bool,
    compact: Bool,
    hasFloatingPill: Bool,
    hasStatusTag: Bool
) -> OpponentCardOverlayLayout {
    let clampedCount = max(0, min(5, cardCount))
    let isMultiCard = clampedCount > 2
    let isFiveCard = clampedCount >= 5
    let cardSpacing: CGFloat
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    if isRevealed {
        if isFiveCard {
            cardSpacing = compact ? -10 : -11
            cardWidth = compact ? 23 : 27
            cardHeight = compact ? 33 : 38
        } else if isMultiCard {
            cardSpacing = compact ? -7 : -8
            cardWidth = compact ? 26 : 30
            cardHeight = compact ? 37 : 42
        } else {
            cardSpacing = compact ? 2 : 3
            cardWidth = compact ? 36 : 44
            cardHeight = compact ? 50 : 62
        }
    } else if isFiveCard {
        cardSpacing = compact ? -11 : -12
        cardWidth = compact ? 17 : 19
        cardHeight = compact ? 24 : 27
    } else if isMultiCard {
        cardSpacing = compact ? -10 : -11
        cardWidth = compact ? 18 : 20
        cardHeight = compact ? 25 : 28
    } else {
        cardSpacing = 2
        cardWidth = compact ? 22 : 26
        cardHeight = compact ? 30 : 36
    }

    let safeMargin: CGFloat = 6
    let rowWidth: CGFloat = clampedCount > 0
        ? CGFloat(clampedCount) * cardWidth + CGFloat(clampedCount - 1) * cardSpacing
        : 0
    let clampedCardsCenterX: CGFloat
    if hasOpponentCards && rowWidth > 0 && arenaWidth > safeMargin * 2 {
        let halfRow = rowWidth / 2
        let minCenter = safeMargin + halfRow
        let maxCenter = max(minCenter, arenaWidth - safeMargin - halfRow)
        clampedCardsCenterX = min(maxCenter, max(minCenter, seatCenterX))
    } else {
        clampedCardsCenterX = seatCenterX
    }
    let cardsOffsetX = clampedCardsCenterX - seatCenterX

    // SwiftUI `.position(x: centerX, y: centerY)` vertically centers the ZStack;
    // an extra bottom status line (e.g. ALL-IN) shifts the ZStack top upward by ~10pt.
    let effectiveTopY = seatTopY - (hasStatusTag ? 10 : 0)
    let desiredCardsOffsetY: CGFloat = isRevealed
        ? (compact ? -28 : -34)
        : (compact ? -18 : -22)
    let minCardsTop: CGFloat = hasFloatingPill ? 22 : 4
    let cardsOffsetY = max(desiredCardsOffsetY, minCardsTop - effectiveTopY)

    let pillHalfWidth: CGFloat = 28
    let desiredPillCenterX = hasOpponentCards ? clampedCardsCenterX : seatCenterX
    let clampedPillCenterX: CGFloat
    if arenaWidth > (safeMargin + pillHalfWidth) * 2 {
        let minPillX = safeMargin + pillHalfWidth
        let maxPillX = arenaWidth - safeMargin - pillHalfWidth
        clampedPillCenterX = min(maxPillX, max(minPillX, desiredPillCenterX))
    } else {
        clampedPillCenterX = desiredPillCenterX
    }
    let pillOffsetX = clampedPillCenterX - seatCenterX

    let desiredPillOffsetY: CGFloat = hasOpponentCards ? (cardsOffsetY - 20) : -18
    let pillOffsetY = max(desiredPillOffsetY, 2 - effectiveTopY)

    return OpponentCardOverlayLayout(
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        cardSpacing: cardSpacing,
        cardsOffsetX: cardsOffsetX,
        cardsOffsetY: cardsOffsetY,
        pillOffsetX: pillOffsetX,
        pillOffsetY: pillOffsetY
    )
}

public func unwrapShortestAngle(from current: Double, to target: Double) -> Double {
    var delta = (target - current).truncatingRemainder(dividingBy: 2.0 * .pi)
    if delta > .pi {
        delta -= 2.0 * .pi
    } else if delta <= -.pi {
        delta += 2.0 * .pi
    }
    return current + delta
}

public func actingSeatOpacity(
    isActing: Bool,
    isHero: Bool,
    isFolded: Bool,
    hasActiveActor: Bool,
    wonAmount: Int64
) -> Double {
    if isActing || isHero || wonAmount > 0 || !hasActiveActor || isFolded {
        return 1.0
    }
    return 0.80
}

// MARK: - Fair Deal & Hand Security Copy

public struct FairDealLiveHandContext: Equatable, Sendable {
    public let handId: UInt64
    public let fairnessHash: String
    public let isQuickSeat: Bool
    public let heroParticipatedInShuffle: Bool
    public let contributorCount: Int
    public let serverSeedCommitHex: String
    public let heroClientCommitHex: String

    public init(
        handId: UInt64,
        fairnessHash: String,
        isQuickSeat: Bool,
        heroParticipatedInShuffle: Bool,
        contributorCount: Int,
        serverSeedCommitHex: String,
        heroClientCommitHex: String
    ) {
        self.handId = handId
        self.fairnessHash = fairnessHash
        self.isQuickSeat = isQuickSeat
        self.heroParticipatedInShuffle = heroParticipatedInShuffle
        self.contributorCount = contributorCount
        self.serverSeedCommitHex = serverSeedCommitHex
        self.heroClientCommitHex = heroClientCommitHex
    }
}

public enum FairDealCopy {
    public static func liveHeaderTitle(_ ctx: FairDealLiveHandContext?) -> String {
        if let ctx, ctx.handId > 0, !ctx.fairnessHash.isEmpty {
            return "Hand #\(ctx.handId) is Sealed"
        }
        return "Fair Deal Protection"
    }

    public static func liveStatusPills(_ ctx: FairDealLiveHandContext?) -> [String] {
        guard let ctx, !ctx.fairnessHash.isEmpty else {
            return [
                "Multi-Player Shuffle",
                "Board Sealed Pre-Flop",
                "Mucked Cards Private",
            ]
        }
        var pills: [String] = ["Board Locked Pre-Flop"]
        if ctx.heroParticipatedInShuffle {
            if !ctx.isQuickSeat && ctx.contributorCount > 1 {
                let others = ctx.contributorCount - 1
                let label = others == 1 ? "Player" : "Players"
                pills.append("Your Device + \(others) \(label) Cut the Deck")
            } else {
                pills.append("Your Device Cut the Deck")
            }
        }
        return pills
    }

    public static func replayHeadline(verified: Bool) -> String {
        verified ? "Fair Deal Verified ✓" : "Verification Failed"
    }

    public static func replaySubtitle(
        verified: Bool,
        hasRunoutProof: Bool,
        hasSeedProof: Bool,
        verifiedContributors: Int,
        failureReason: String?
    ) -> String {
        if !verified {
            return failureReason ?? "Verification check did not pass"
        }
        var parts: [String] = []
        if hasRunoutProof {
            parts.append("Community cards matched pre-flop seal")
        }
        if hasSeedProof {
            if verifiedContributors > 1 {
                parts.append("\(verifiedContributors) players helped cut the deck")
            } else {
                parts.append("Deck shuffle verified")
            }
        }
        let joined = parts.joined(separator: " • ")
        return joined.isEmpty ? "Fair deal checks passed" : joined
    }

    public static func replayChecklist(
        runoutVerified: Bool,
        hasRunoutProof: Bool,
        seedVerified: Bool,
        hasSeedProof: Bool,
        verifiedContributors: Int
    ) -> [(label: String, ok: Bool)] {
        var items: [(label: String, ok: Bool)] = []
        if hasSeedProof {
            let label = verifiedContributors > 1
                ? "Deck cut by \(verifiedContributors) players & dealer"
                : "Deck shuffle verified"
            items.append((label: label, ok: seedVerified))
        }
        if hasRunoutProof {
            items.append((label: "Flop, Turn & River matched the pre-flop seal", ok: runoutVerified))
        }
        items.append((label: "Folded & mucked cards stayed private", ok: true))
        return items
    }
}

// MARK: - Live Hand-Strength Evaluator (NLH, PLO4, Double-Board)

public enum PokerHandEvaluator {
    public enum HandCategory: Int, Sendable, Equatable, Comparable {
        case highCard = 0
        case onePair = 1
        case twoPair = 2
        case threeOfAKind = 3
        case straight = 4
        case flush = 5
        case fullHouse = 6
        case fourOfAKind = 7
        case straightFlush = 8
        case royalFlush = 9

        public static func < (lhs: HandCategory, rhs: HandCategory) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public struct Evaluation: Sendable, Equatable, Comparable {
        public let category: HandCategory
        public let primaryRank: Int
        public let secondaryRank: Int
        public let score: Int
        public let detailLabel: String?
        public let shortDetailLabel: String?

        public init(
            category: HandCategory,
            primaryRank: Int,
            secondaryRank: Int,
            score: Int,
            detailLabel: String? = nil,
            shortDetailLabel: String? = nil
        ) {
            self.category = category
            self.primaryRank = primaryRank
            self.secondaryRank = secondaryRank
            self.score = score
            self.detailLabel = detailLabel
            self.shortDetailLabel = shortDetailLabel
        }

        public static func < (lhs: Evaluation, rhs: Evaluation) -> Bool {
            lhs.score < rhs.score
        }

        public var label: String {
            if let detailLabel, !detailLabel.isEmpty {
                return detailLabel
            }
            switch category {
            case .royalFlush: return "Royal Flush"
            case .straightFlush: return "Straight Flush"
            case .fourOfAKind: return "Quad \(PokerHandEvaluator.rankPlural(primaryRank))"
            case .fullHouse: return "Full House • \(PokerHandEvaluator.rankPlural(primaryRank)) full of \(PokerHandEvaluator.rankPlural(secondaryRank))"
            case .flush: return "\(PokerHandEvaluator.rankSingular(primaryRank))-High Flush"
            case .straight: return "\(PokerHandEvaluator.rankSingular(primaryRank))-High Straight"
            case .threeOfAKind: return "Three \(PokerHandEvaluator.rankPlural(primaryRank))"
            case .twoPair: return "Two Pair • \(PokerHandEvaluator.rankPlural(primaryRank)) & \(PokerHandEvaluator.rankPlural(secondaryRank))"
            case .onePair: return "Pair of \(PokerHandEvaluator.rankPlural(primaryRank))"
            case .highCard: return "\(PokerHandEvaluator.rankSingular(primaryRank)) High"
            }
        }

        public var shortLabel: String {
            if let shortDetailLabel, !shortDetailLabel.isEmpty {
                return shortDetailLabel
            }
            switch category {
            case .royalFlush: return "Royal Flush"
            case .straightFlush: return "Straight Flush"
            case .fourOfAKind: return "Quads"
            case .fullHouse: return "Full House"
            case .flush: return "Flush"
            case .straight: return "Straight"
            case .threeOfAKind: return "Trips"
            case .twoPair: return "Two Pair"
            case .onePair: return "Pair"
            case .highCard: return "\(PokerHandEvaluator.rankSingular(primaryRank)) High"
            }
        }
    }

    /// Evaluates the player's current made hand into a beginner-friendly display label.
    /// Supports NLH (2 hole + 0/3/4/5 board), exact PLO4 (`C(4,2) × C(board,3)`),
    /// wheel straights (`A-2-3-4-5`), and Double-Board Bomb Pots / dual runouts.
    public static func evaluateLabel(
        holeCards: [PokerCard],
        boardA: [PokerCard],
        boardB: [PokerCard] = [],
        variant: GameVariant = .nlh,
        isDoubleBoard: Bool = false
    ) -> String? {
        let validHole = holeCards.filter { (0...51).contains($0.raw) }
        guard !validHole.isEmpty else { return nil }

        let validA = boardA.filter { (0...51).contains($0.raw) }
        let validB = boardB.filter { (0...51).contains($0.raw) }

        if validA.isEmpty && validB.isEmpty {
            return evaluatePreflopLabel(holeCards: validHole, variant: variant)
        }

        if (isDoubleBoard || !validB.isEmpty), validA.count >= 3, validB.count >= 3 {
            guard let evalA = evaluateBestHand(holeCards: validHole, board: validA, variant: variant),
                  let evalB = evaluateBestHand(holeCards: validHole, board: validB, variant: variant)
            else {
                return nil
            }
            return "A: \(evalA.shortLabel) • B: \(evalB.shortLabel)"
        }

        if validA.count >= 3 {
            return evaluateBestHand(holeCards: validHole, board: validA, variant: variant)?.label
        }
        return nil
    }

    public static func evaluateBestHand(
        holeCards: [PokerCard],
        board: [PokerCard],
        variant: GameVariant = .nlh
    ) -> Evaluation? {
        let validHole = holeCards.filter { (0...51).contains($0.raw) }
        let validBoard = board.filter { (0...51).contains($0.raw) }
        guard validBoard.count >= 3 else { return nil }

        var best: Evaluation? = nil
        var bestHoleRanks: [Int] = []
        let isOmaha = variant.isOmaha || validHole.count >= 4
        if isOmaha {
            guard validHole.count >= 2 else { return nil }
            let hCount = validHole.count
            let bCount = validBoard.count
            for h1 in 0..<(hCount - 1) {
                for h2 in (h1 + 1)..<hCount {
                    for b1 in 0..<(bCount - 2) {
                        for b2 in (b1 + 1)..<(bCount - 1) {
                            for b3 in (b2 + 1)..<bCount {
                                let eval = evaluateFive(
                                    validHole[h1],
                                    validHole[h2],
                                    validBoard[b1],
                                    validBoard[b2],
                                    validBoard[b3]
                                )
                                if best == nil || eval > best! || (eval == best! && 2 > bestHoleRanks.count) {
                                    best = eval
                                    bestHoleRanks = [validHole[h1].rankIndex, validHole[h2].rankIndex]
                                }
                            }
                        }
                    }
                }
            }
        } else {
            let hCount = validHole.count
            let pool = validHole + validBoard
            guard pool.count >= 5 else { return nil }
            let n = pool.count
            for i in 0..<(n - 4) {
                for j in (i + 1)..<(n - 3) {
                    for k in (j + 1)..<(n - 2) {
                        for l in (k + 1)..<(n - 1) {
                            for m in (l + 1)..<n {
                                let eval = evaluateFive(pool[i], pool[j], pool[k], pool[l], pool[m])
                                var usedCount = 0
                                if i < hCount { usedCount += 1 }
                                if j < hCount { usedCount += 1 }
                                if k < hCount { usedCount += 1 }
                                if l < hCount { usedCount += 1 }
                                if m < hCount { usedCount += 1 }
                                if best == nil || eval > best! || (eval == best! && usedCount > bestHoleRanks.count) {
                                    best = eval
                                    var used: [Int] = []
                                    if i < hCount { used.append(pool[i].rankIndex) }
                                    if j < hCount { used.append(pool[j].rankIndex) }
                                    if k < hCount { used.append(pool[k].rankIndex) }
                                    if l < hCount { used.append(pool[l].rankIndex) }
                                    if m < hCount { used.append(pool[m].rankIndex) }
                                    bestHoleRanks = used
                                }
                            }
                        }
                    }
                }
            }
        }

        guard let best else { return nil }
        var boardCounts = [Int](repeating: 0, count: 13)
        for c in validBoard {
            boardCounts[c.rankIndex] += 1
        }
        let formatted = formatRelativeLabel(eval: best, boardCounts: boardCounts, holeUsedRanks: bestHoleRanks)
        return Evaluation(
            category: best.category,
            primaryRank: best.primaryRank,
            secondaryRank: best.secondaryRank,
            score: best.score,
            detailLabel: formatted.label,
            shortDetailLabel: formatted.shortLabel
        )
    }

    private static func formatRelativeLabel(eval: Evaluation, boardCounts: [Int], holeUsedRanks: [Int]) -> (label: String, shortLabel: String) {
        let t0 = eval.primaryRank
        let t1 = eval.secondaryRank
        let holeUsedCount = holeUsedRanks.count
        func holeCount(_ r: Int) -> Int {
            holeUsedRanks.reduce(0) { $0 + ($1 == r ? 1 : 0) }
        }
        func kickerRanks(excluding ex0: Int, _ ex1: Int = -1) -> (Int, Int) {
            let ks = holeUsedRanks.filter { $0 != ex0 && $0 != ex1 }.sorted(by: >)
            let k0 = ks.count >= 1 ? ks[0] : -1
            let k1 = ks.count >= 2 ? ks[1] : -1
            return (k0, k1)
        }
        func fullKickers(_ k0: Int, _ k1: Int) -> String {
            if k0 >= 0 && k1 >= 0 { return "\(rankSingular(k0)) & \(rankSingular(k1)) kickers" }
            if k0 >= 0 { return "\(rankSingular(k0)) kicker" }
            return ""
        }
        func boardKickers(_ k0: Int, _ k1: Int, context: String) -> (String, String) {
            if k0 >= 0 && k1 >= 0 {
                return ("\(context) • \(rankSingular(k0)) & \(rankSingular(k1)) kickers", "\(rankSingular(k0)) Kicker")
            }
            if k0 >= 0 {
                return ("\(context) • \(rankSingular(k0)) kicker", "\(rankSingular(k0)) Kicker")
            }
            return ("Playing the Board • \(context)", "Board")
        }
        switch eval.category {
        case .highCard:
            let (k0, k1) = kickerRanks(excluding: t0)
            let base = "\(rankSingular(t0)) High"
            if holeCount(t0) > 0 {
                let ks = fullKickers(k0, k1)
                return (ks.isEmpty ? base : "\(base) • \(ks)", "\(rankSingular(t0))-High")
            }
            return boardKickers(k0, k1, context: base)
        case .onePair:
            let hPair = holeCount(t0)
            let (k0, k1) = kickerRanks(excluding: t0)
            if boardCounts[t0] >= 2 && hPair == 0 {
                if k0 >= 0 {
                    return boardKickers(k0, k1, context: "Board Pair of \(rankPlural(t0))")
                }
                return ("Playing the Board • \(rankPlural(t0))", "Board")
            }
            if hPair == 2 {
                return ("Pocket \(rankPlural(t0))", "Pair")
            }
            let ks = fullKickers(k0, k1)
            let kSuffix = ks.isEmpty ? "" : " • \(ks)"
            return ("Pair of \(rankPlural(t0))\(kSuffix)", "Pair")
        case .twoPair:
            let h0 = holeCount(t0)
            let h1 = holeCount(t1)
            if boardCounts[t0] >= 2 && boardCounts[t1] >= 2 && h0 == 0 && h1 == 0 {
                let (k0, _) = kickerRanks(excluding: t0, t1)
                if k0 >= 0 {
                    return ("Board Two Pair • \(rankSingular(k0)) kicker", "\(rankSingular(k0)) Kicker")
                }
                return ("Playing the Board • Two Pair", "Board")
            }
            return ("Two Pair • \(rankPlural(t0)) & \(rankPlural(t1))", "Two Pair")
        case .threeOfAKind:
            let hTrips = holeCount(t0)
            let (k0, k1) = kickerRanks(excluding: t0)
            if hTrips == 2 {
                return ("Set of \(rankPlural(t0))", "Trips")
            }
            if boardCounts[t0] >= 3 && hTrips == 0 {
                if k0 >= 0 {
                    return boardKickers(k0, k1, context: "Board Trips of \(rankPlural(t0))")
                }
                return ("Playing the Board • Trips", "Board")
            }
            if boardCounts[t0] >= 2 && hTrips == 1 {
                let ks = fullKickers(k0, k1)
                let kSuffix = ks.isEmpty ? "" : " • \(ks)"
                return ("Trips (\(rankPlural(t0)))\(kSuffix)", "Trips")
            }
            return ("Three \(rankPlural(t0))", "Trips")
        case .straight:
            let base = "\(rankSingular(t0))-High Straight"
            return holeUsedCount == 0 ? ("Playing the Board • Straight", "Board") : (base, "Straight")
        case .flush:
            let base = "\(rankSingular(t0))-High Flush"
            return holeUsedCount == 0 ? ("Playing the Board • Flush", "Board") : (base, "Flush")
        case .fullHouse:
            let base = "Full House • \(rankPlural(t0)) full of \(rankPlural(t1))"
            return holeUsedCount == 0 ? ("Playing the Board • Full House", "Board") : (base, "Full House")
        case .fourOfAKind:
            if boardCounts[t0] >= 4 && holeCount(t0) == 0 {
                let (k0, _) = kickerRanks(excluding: t0)
                if k0 >= 0 {
                    return ("Board Quads • \(rankSingular(k0)) kicker", "\(rankSingular(k0)) Kicker")
                }
                return ("Playing the Board • Quads", "Board")
            }
            return ("Quad \(rankPlural(t0))", "Quads")
        case .straightFlush:
            return holeUsedCount == 0 ? ("Playing the Board • Straight Flush", "Board") : ("Straight Flush", "Straight Flush")
        case .royalFlush:
            return holeUsedCount == 0 ? ("Playing the Board • Royal Flush", "Board") : ("Royal Flush", "Royal Flush")
        }
    }

    private static func rankShort(_ rank: Int) -> String {
        switch rank {
        case 0: return "2"
        case 1: return "3"
        case 2: return "4"
        case 3: return "5"
        case 4: return "6"
        case 5: return "7"
        case 6: return "8"
        case 7: return "9"
        case 8: return "T"
        case 9: return "J"
        case 10: return "Q"
        case 11: return "K"
        case 12: return "A"
        default: return "?"
        }
    }

    private static func evaluatePreflopLabel(holeCards: [PokerCard], variant: GameVariant) -> String? {
        guard !holeCards.isEmpty else { return nil }
        let isOmaha = variant.isOmaha || holeCards.count >= 4
        if isOmaha && holeCards.count >= 2 {
            var bestPairRank = -1
            var highestRank = -1
            for i in 0..<holeCards.count {
                let ri = holeCards[i].rankIndex
                if ri > highestRank { highestRank = ri }
                for j in (i + 1)..<holeCards.count where holeCards[j].rankIndex == ri {
                    if ri > bestPairRank { bestPairRank = ri }
                }
            }
            if bestPairRank >= 0 {
                return "Pocket \(rankPlural(bestPairRank))"
            }
            return "\(rankSingular(highestRank)) High"
        }
        if holeCards.count == 2 && holeCards[0].rankIndex == holeCards[1].rankIndex {
            return "Pocket \(rankPlural(holeCards[0].rankIndex))"
        }
        let maxRank = holeCards.map(\.rankIndex).max() ?? 0
        return "\(rankSingular(maxRank)) High"
    }

    private static func evaluateFive(
        _ c0: PokerCard,
        _ c1: PokerCard,
        _ c2: PokerCard,
        _ c3: PokerCard,
        _ c4: PokerCard
    ) -> Evaluation {
        let cards = [c0, c1, c2, c3, c4]
        let s0 = c0.suitIndex
        let isFlush = c1.suitIndex == s0 && c2.suitIndex == s0 && c3.suitIndex == s0 && c4.suitIndex == s0

        var counts = [Int](repeating: 0, count: 13)
        var rankMask: UInt16 = 0
        for card in cards {
            let r = card.rankIndex
            counts[r] += 1
            rankMask |= UInt16(1 << r)
        }

        var straightHigh: Int? = nil
        for high in stride(from: 12, through: 4, by: -1) {
            let window: UInt16 = 0x1F << (high - 4)
            if (rankMask & window) == window {
                straightHigh = high
                break
            }
        }
        if straightHigh == nil {
            let wheelMask: UInt16 = (1 << 12) | 0x0F // A-2-3-4-5
            if (rankMask & wheelMask) == wheelMask {
                straightHigh = 3 // 5-high straight
            }
        }

        if isFlush, let sh = straightHigh {
            let cat: HandCategory = (sh == 12) ? .royalFlush : .straightFlush
            return Evaluation(category: cat, primaryRank: sh, secondaryRank: 0, score: packScore(cat, [sh]))
        }

        var groups: [(count: Int, rank: Int)] = []
        groups.reserveCapacity(5)
        for rank in stride(from: 12, through: 0, by: -1) {
            if counts[rank] > 0 {
                groups.append((count: counts[rank], rank: rank))
            }
        }
        groups.sort { a, b in
            if a.count != b.count { return a.count > b.count }
            return a.rank > b.rank
        }

        if groups[0].count == 4 {
            let quad = groups[0].rank
            let kicker = groups[1].rank
            return Evaluation(category: .fourOfAKind, primaryRank: quad, secondaryRank: kicker, score: packScore(.fourOfAKind, [quad, kicker]))
        }
        if groups[0].count == 3 && groups[1].count == 2 {
            let trips = groups[0].rank
            let pair = groups[1].rank
            return Evaluation(category: .fullHouse, primaryRank: trips, secondaryRank: pair, score: packScore(.fullHouse, [trips, pair]))
        }
        if isFlush {
            let ranksDesc = groups.map(\.rank)
            return Evaluation(category: .flush, primaryRank: ranksDesc[0], secondaryRank: ranksDesc[1], score: packScore(.flush, ranksDesc))
        }
        if let sh = straightHigh {
            return Evaluation(category: .straight, primaryRank: sh, secondaryRank: 0, score: packScore(.straight, [sh]))
        }
        if groups[0].count == 3 {
            let trips = groups[0].rank
            let k0 = groups[1].rank
            let k1 = groups[2].rank
            return Evaluation(category: .threeOfAKind, primaryRank: trips, secondaryRank: k0, score: packScore(.threeOfAKind, [trips, k0, k1]))
        }
        if groups[0].count == 2 && groups[1].count == 2 {
            let highPair = groups[0].rank
            let lowPair = groups[1].rank
            let kicker = groups[2].rank
            return Evaluation(category: .twoPair, primaryRank: highPair, secondaryRank: lowPair, score: packScore(.twoPair, [highPair, lowPair, kicker]))
        }
        if groups[0].count == 2 {
            let pair = groups[0].rank
            let kickers = [pair, groups[1].rank, groups[2].rank, groups[3].rank]
            return Evaluation(category: .onePair, primaryRank: pair, secondaryRank: groups[1].rank, score: packScore(.onePair, kickers))
        }

        let ranksDesc = groups.map(\.rank)
        return Evaluation(category: .highCard, primaryRank: ranksDesc[0], secondaryRank: ranksDesc[1], score: packScore(.highCard, ranksDesc))
    }

    private static func packScore(_ category: HandCategory, _ kickers: [Int]) -> Int {
        var score = category.rawValue << 20
        for idx in 0..<min(5, kickers.count) {
            score |= (kickers[idx] & 0x0F) << ((4 - idx) * 4)
        }
        return score
    }

    private static func rankSingular(_ rank: Int) -> String {
        switch rank {
        case 0: return "Two"
        case 1: return "Three"
        case 2: return "Four"
        case 3: return "Five"
        case 4: return "Six"
        case 5: return "Seven"
        case 6: return "Eight"
        case 7: return "Nine"
        case 8: return "Ten"
        case 9: return "Jack"
        case 10: return "Queen"
        case 11: return "King"
        case 12: return "Ace"
        default: return "?"
        }
    }

    private static func rankPlural(_ rank: Int) -> String {
        switch rank {
        case 0: return "Twos"
        case 1: return "Threes"
        case 2: return "Fours"
        case 3: return "Fives"
        case 4: return "Sixes"
        case 5: return "Sevens"
        case 6: return "Eights"
        case 7: return "Nines"
        case 8: return "Tens"
        case 9: return "Jacks"
        case 10: return "Queens"
        case 11: return "Kings"
        case 12: return "Aces"
        default: return "?"
        }
    }
}

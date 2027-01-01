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

public func snapWheelDockSide(_ normX: Float) -> (x: Float, y: Float) {
    (normX >= 0.5 ? 1.0 : 0.0, 1.0)
}

public func computeHeroChipStackZoneHeightDp(
    playHeightDp: CGFloat,
    reserveChipStackSpace: Bool = true
) -> CGFloat {
    guard reserveChipStackSpace else { return 0 }
    if playHeightDp >= 190 { return min(92, max(76, playHeightDp * 0.36)) }
    if playHeightDp >= 140 { return min(74, max(54, playHeightDp * 0.34)) }
    return min(52, max(40, playHeightDp * 0.32))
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

public let pokerOversizedAllInChipColor = Color(hex: 0x7B2CBF)

public func isOversizedAllIn(
    amount: Int64,
    potTotal: Int64,
    bigBlind: Int64,
    isAllIn: Bool
) -> Bool {
    guard isAllIn, potTotal > 0 else { return false }
    let bb = max(1, bigBlind)
    let potBaseline = max(potTotal, bb * 2)
    return amount >= potBaseline * 2
}

public struct TableChipThresholds: Sendable, Equatable {
    public let crimsonMin: Int64
    public let goldMin: Int64
    public let purpleMin: Int64

    public init(crimsonMin: Int64, goldMin: Int64, purpleMin: Int64) {
        self.crimsonMin = crimsonMin
        self.goldMin = goldMin
        self.purpleMin = purpleMin
    }
}

public func computeTableChipThresholds(
    bigBlind: Int64,
    minBuyin: Int64 = 0,
    maxBuyin: Int64 = 0,
    smallBlind: Int64 = 0
) -> TableChipThresholds {
    let denoms = computeTableChipDenominations(
        smallBlind: smallBlind,
        bigBlind: bigBlind,
        maxBuyin: maxBuyin
    )
    return TableChipThresholds(
        crimsonMin: denoms.crimson,
        goldMin: denoms.gold,
        purpleMin: denoms.purple
    )
}

public func pokerBetChipColor(
    amount: Int64,
    bigBlind: Int64,
    minBuyin: Int64 = 0,
    maxBuyin: Int64 = 0,
    isOversizedAllIn: Bool = false,
    smallBlind: Int64 = 0
) -> Color {
    let thresholds = computeTableChipThresholds(bigBlind: bigBlind, minBuyin: minBuyin, maxBuyin: maxBuyin, smallBlind: smallBlind)
    if isOversizedAllIn || amount >= thresholds.purpleMin { return pokerOversizedAllInChipColor }
    if amount >= thresholds.goldMin { return Color(hex: 0xD99B26) }
    if amount >= thresholds.crimsonMin { return Color(hex: 0xC62828) }
    return Color(hex: 0x1E6BB8)
}

public func resolveChipFlightAmount(
    seatStreetBet: Int64,
    actionAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    isAllIn: Bool
) -> Int64 {
    let bb = max(1, bigBlind)
    let direct = max(seatStreetBet, actionAmount)
    if direct > 0 { return direct }
    if currentBet > 0 { return currentBet }
    if isAllIn { return bb * 10 }
    return bb
}

public func resolvePotSweepChipColor(
    winnerAwardAmount: Int64,
    potTotal: Int64,
    bigBlind: Int64,
    minBuyin: Int64 = 0,
    maxBuyin: Int64 = 0,
    smallBlind: Int64 = 0
) -> Color {
    let bb = max(1, bigBlind)
    let amt = winnerAwardAmount > 0 ? winnerAwardAmount : max(bb, potTotal)
    return pokerBetChipColor(amount: amt, bigBlind: bb, minBuyin: minBuyin, maxBuyin: maxBuyin, smallBlind: smallBlind)
}

public struct TableChipDenominations: Sendable, Equatable {
    public let blue: Int64
    public let crimson: Int64
    public let gold: Int64
    public let purple: Int64

    public init(blue: Int64, crimson: Int64, gold: Int64, purple: Int64) {
        self.blue = blue
        self.crimson = crimson
        self.gold = gold
        self.purple = purple
    }
}

public func computeTableChipDenominations(
    smallBlind: Int64,
    bigBlind: Int64,
    maxBuyin: Int64 = 0
) -> TableChipDenominations {
    let u = computeTableChipUnit(smallBlind: smallBlind, bigBlind: bigBlind)
    let blue: Int64
    let crimson: Int64
    let gold: Int64
    var purple: Int64
    if u == 25 {
        blue = 25
        crimson = 100
        gold = 500
        purple = 2500
    } else {
        blue = u
        crimson = u * 5
        gold = u * 20
        purple = u * 100
    }
    if maxBuyin >= purple * 12 {
        purple = u * 500
    }
    return TableChipDenominations(blue: blue, crimson: crimson, gold: gold, purple: purple)
}

public func formatChipDenomLabel(_ value: Int64) -> String {
    if value >= 1_000_000 && value % 1_000_000 == 0 { return "\(value / 1_000_000)M" }
    if value >= 1_000_000 && value % 500_000 == 0 { return "\(value / 1_000_000).5M" }
    if value >= 1_000 && value % 1_000 == 0 { return "\(value / 1_000)K" }
    if value >= 1_000 && value % 500 == 0 { return "\(value / 1_000).5K" }
    return "\(value)"
}

public struct HeroChipStackColumn: Sendable, Equatable {
    public let chipColor: Color
    public let discCount: Int
    public let denomValue: Int64

    public init(chipColor: Color, discCount: Int, denomValue: Int64 = 0) {
        self.chipColor = chipColor
        self.discCount = discCount
        self.denomValue = denomValue
    }
}

public func computeHeroChipStackColumns(
    stack: Int64,
    bigBlind: Int64,
    minBuyin: Int64 = 0,
    maxBuyin: Int64 = 0,
    smallBlind: Int64 = 0
) -> [HeroChipStackColumn] {
    guard stack > 0 else { return [] }
    _ = minBuyin
    let denoms = computeTableChipDenominations(smallBlind: smallBlind, bigBlind: bigBlind, maxBuyin: maxBuyin)
    let tiers: [(Color, Int64)] = [
        (pokerOversizedAllInChipColor, denoms.purple),
        (Color(hex: 0xD99B26), denoms.gold),
        (Color(hex: 0xC62828), denoms.crimson),
        (Color(hex: 0x1E6BB8), denoms.blue),
    ]
    var remaining = stack
    var out: [HeroChipStackColumn] = []
    out.reserveCapacity(4)
    for (idx, (color, unit)) in tiers.enumerated() {
        guard unit > 0 else { continue }
        let isBaseTier = idx == tiers.count - 1
        let count: Int64
        if isBaseTier {
            count = remaining / unit
        } else if remaining >= unit * 2 {
            count = (remaining - unit) / unit
        } else {
            count = 0
        }
        if count > 0 {
            out.append(HeroChipStackColumn(chipColor: color, discCount: max(1, Int(count)), denomValue: unit))
            remaining -= count * unit
        }
    }
    if out.isEmpty {
        out.append(HeroChipStackColumn(chipColor: Color(hex: 0x1E6BB8), discCount: 1, denomValue: denoms.blue))
    }
    return out
}

public func computeHeroDisplayStack(
    heroStack: Int64,
    isHeroTurn: Bool,
    isSizingOrDragging: Bool,
    previewCommitAmount: Int64
) -> Int64 {
    let safeStack = max(0, heroStack)
    guard isHeroTurn && isSizingOrDragging else { return safeStack }
    return max(0, safeStack - max(0, previewCommitAmount))
}

public struct HeroStackBetPreviewSplit: Sendable, Equatable {
    public let remainingColumns: [HeroChipStackColumn]
    public let betOutColumns: [HeroChipStackColumn]

    public init(remainingColumns: [HeroChipStackColumn], betOutColumns: [HeroChipStackColumn]) {
        self.remainingColumns = remainingColumns
        self.betOutColumns = betOutColumns
    }
}

public func computeHeroStackSplitForBet(
    baseColumns: [HeroChipStackColumn],
    heroStack: Int64,
    isHeroTurn: Bool,
    isSizingOrDragging: Bool,
    previewCommitAmount: Int64,
    smallBlind: Int64 = 0,
    bigBlind: Int64 = 1,
    maxBuyin: Int64 = 0
) -> HeroStackBetPreviewSplit {
    guard !baseColumns.isEmpty, heroStack > 0, isHeroTurn, isSizingOrDragging, previewCommitAmount > 0 else {
        return HeroStackBetPreviewSplit(remainingColumns: baseColumns, betOutColumns: [])
    }
    let denoms = computeTableChipDenominations(smallBlind: smallBlind, bigBlind: bigBlind, maxBuyin: maxBuyin)
    let colors: [Color] = [
        pokerOversizedAllInChipColor,
        Color(hex: 0xD99B26),
        Color(hex: 0xC62828),
        Color(hex: 0x1E6BB8),
    ]
    let units: [Int64] = [denoms.purple, denoms.gold, denoms.crimson, denoms.blue]
    var remCounts = [0, 0, 0, 0]
    var betCounts = [0, 0, 0, 0]
    for col in baseColumns {
        let tierIdx = units.firstIndex(of: col.denomValue) ?? colors.firstIndex(of: col.chipColor)
        if let idx = tierIdx {
            remCounts[idx] += max(0, col.discCount)
        }
    }

    let clampedCommit = min(heroStack, max(0, previewCommitAmount))
    if clampedCommit >= heroStack {
        for i in 0..<4 {
            betCounts[i] = remCounts[i]
            remCounts[i] = 0
        }
    } else {
        var need = clampedCommit
        for i in 0..<4 {
            let u = units[i]
            guard u > 0, need >= u, remCounts[i] > 0 else { continue }
            let take = Int(min(Int64(remCounts[i]), need / u))
            if take > 0 {
                remCounts[i] -= take
                betCounts[i] += take
                need -= Int64(take) * u
            }
        }
        if need > 0 {
            if let breakIdx = (0..<4).reversed().first(where: { remCounts[$0] > 0 && units[$0] > need }) {
                remCounts[breakIdx] -= 1
                let changeTotal = units[breakIdx] - need
                var betNeed = need
                for i in (breakIdx + 1)..<4 {
                    let u = units[i]
                    guard u > 0, betNeed >= u else { continue }
                    let take = Int(betNeed / u)
                    betCounts[i] += take
                    betNeed -= Int64(take) * u
                }
                var changeNeed = changeTotal
                for i in (breakIdx + 1)..<4 {
                    let u = units[i]
                    guard u > 0, changeNeed >= u else { continue }
                    let put = Int(changeNeed / u)
                    remCounts[i] += put
                    changeNeed -= Int64(put) * u
                }
            }
        }
    }

    var usedTiers = [false, false, false, false]
    var remainingCols: [HeroChipStackColumn] = []
    remainingCols.reserveCapacity(4)
    for col in baseColumns {
        if let idx = units.firstIndex(of: col.denomValue) ?? colors.firstIndex(of: col.chipColor), !usedTiers[idx] {
            usedTiers[idx] = true
            remainingCols.append(HeroChipStackColumn(chipColor: colors[idx], discCount: remCounts[idx], denomValue: units[idx]))
        }
    }
    for i in 0..<4 where !usedTiers[i] && remCounts[i] > 0 {
        remainingCols.append(HeroChipStackColumn(chipColor: colors[i], discCount: remCounts[i], denomValue: units[i]))
    }
    var betOutCols: [HeroChipStackColumn] = []
    betOutCols.reserveCapacity(4)
    for i in 0..<4 where betCounts[i] > 0 {
        betOutCols.append(HeroChipStackColumn(chipColor: colors[i], discCount: betCounts[i], denomValue: units[i]))
    }
    return HeroStackBetPreviewSplit(remainingColumns: remainingCols, betOutColumns: betOutCols)
}

public struct BetLaunchChipItem: Sendable, Equatable {
    public let chipColor: Color
    public let denomLabel: String?

    public init(chipColor: Color, denomLabel: String? = nil) {
        self.chipColor = chipColor
        self.denomLabel = denomLabel
    }
}

public struct ChipTrainTiming: Sendable, Equatable {
    public let totalDurationMs: Int
    public let singleFlightMs: Int
    public let perChipMs: CGFloat

    public init(totalDurationMs: Int, singleFlightMs: Int, perChipMs: CGFloat) {
        self.totalDurationMs = totalDurationMs
        self.singleFlightMs = singleFlightMs
        self.perChipMs = perChipMs
    }

    public func chipDelayFraction(index: Int) -> CGFloat {
        guard totalDurationMs > 0 else { return 0 }
        return (CGFloat(index) * perChipMs) / CGFloat(totalDurationMs)
    }

    public var flightSpanFraction: CGFloat {
        guard totalDurationMs > 0 else { return 1 }
        return max(0.15, min(1.0, CGFloat(singleFlightMs) / CGFloat(totalDurationMs)))
    }
}

public func computeChipTrainTiming(
    chipCount: Int,
    baseSingleFlightMs: Int = 270,
    intensity: Float = 0
) -> ChipTrainTiming {
    let n = max(1, chipCount)
    let clampedIntensity = max(0, min(1, intensity))
    let singleRaw = Int((Float(baseSingleFlightMs) * (1 - 0.12 * clampedIntensity)).rounded())
    let singleMs = max(220, min(320, singleRaw))
    let perChip: CGFloat
    if n <= 1 {
        perChip = 0
    } else if n <= 5 {
        perChip = 38
    } else if n <= 10 {
        perChip = 28
    } else {
        perChip = max(14, 240 / CGFloat(n - 1))
    }
    let totalRaw = Int((CGFloat(singleMs) + CGFloat(n - 1) * perChip).rounded())
    let totalMs = max(240, min(560, totalRaw))
    return ChipTrainTiming(
        totalDurationMs: totalMs,
        singleFlightMs: singleMs,
        perChipMs: perChip
    )
}

public func computeBetChipColumns(
    amount: Int64,
    smallBlind: Int64 = 0,
    bigBlind: Int64 = 1,
    maxBuyin: Int64 = 0
) -> [HeroChipStackColumn] {
    guard amount > 0 else { return [] }
    let denoms = computeTableChipDenominations(smallBlind: smallBlind, bigBlind: bigBlind, maxBuyin: maxBuyin)
    let tiers: [(Color, Int64)] = [
        (pokerOversizedAllInChipColor, denoms.purple),
        (Color(hex: 0xD99B26), denoms.gold),
        (Color(hex: 0xC62828), denoms.crimson),
        (Color(hex: 0x1E6BB8), denoms.blue),
    ]
    var remaining = amount
    var out: [HeroChipStackColumn] = []
    out.reserveCapacity(4)
    for (color, unit) in tiers {
        guard unit > 0, remaining >= unit else { continue }
        let count = remaining / unit
        if count > 0 {
            out.append(HeroChipStackColumn(chipColor: color, discCount: max(1, Int(count)), denomValue: unit))
            remaining -= count * unit
        }
    }
    if out.isEmpty {
        out.append(HeroChipStackColumn(chipColor: Color(hex: 0x1E6BB8), discCount: 1, denomValue: denoms.blue))
    }
    return out
}

public func buildBetLaunchChipTrain(
    betOutColumns: [HeroChipStackColumn],
    fallbackColor: Color,
    fallbackDenomLabel: String? = nil,
    maxChipsPerColumn: Int = 10,
    maxTotalChips: Int? = nil
) -> [BetLaunchChipItem] {
    var out: [BetLaunchChipItem] = []
    for col in betOutColumns {
        let label: String? = col.denomValue > 0 ? formatChipDenomLabel(col.denomValue) : nil
        let discs = max(1, min(maxChipsPerColumn, col.discCount))
        for _ in 0..<discs {
            if let maxTotalChips, out.count >= maxTotalChips { break }
            out.append(BetLaunchChipItem(chipColor: col.chipColor, denomLabel: label))
        }
    }
    if out.isEmpty {
        return [BetLaunchChipItem(chipColor: fallbackColor, denomLabel: fallbackDenomLabel)]
    }
    return out
}

public struct ChipShuffleHand: Sendable, Equatable {
    public let left: [BetLaunchChipItem]
    public let right: [BetLaunchChipItem]

    public var totalCount: Int { left.count + right.count }
    public var isSingleChipRoll: Bool { totalCount == 1 }

    public init(left: [BetLaunchChipItem], right: [BetLaunchChipItem]) {
        self.left = left
        self.right = right
    }
}

public struct ChipShuffleDiscPose: Sendable, Equatable {
    public let chip: BetLaunchChipItem
    public let offsetX: CGFloat
    public let offsetY: CGFloat
    public let liftAmount: CGFloat
    public let inlayAngleRad: CGFloat
    public let scaleY: CGFloat
    public let showDenomLabel: Bool

    public init(
        chip: BetLaunchChipItem,
        offsetX: CGFloat,
        offsetY: CGFloat,
        liftAmount: CGFloat,
        inlayAngleRad: CGFloat,
        scaleY: CGFloat,
        showDenomLabel: Bool
    ) {
        self.chip = chip
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.liftAmount = liftAmount
        self.inlayAngleRad = inlayAngleRad
        self.scaleY = scaleY
        self.showDenomLabel = showDenomLabel
    }
}

public func buildChipShuffleHand(
    columns: [HeroChipStackColumn],
    maxPerHalf: Int = 5
) -> ChipShuffleHand {
    let valid = columns.filter { $0.discCount > 0 }
    guard !valid.isEmpty else { return ChipShuffleHand(left: [], right: []) }

    func toItem(_ col: HeroChipStackColumn) -> BetLaunchChipItem {
        BetLaunchChipItem(
            chipColor: col.chipColor,
            denomLabel: col.denomValue > 0 ? formatChipDenomLabel(col.denomValue) : nil
        )
    }

    if valid.count == 1 {
        let item = toItem(valid[0])
        let total = min(maxPerHalf * 2, valid[0].discCount)
        if total == 1 {
            return ChipShuffleHand(left: [item], right: [])
        }
        let leftCount = (total + 1) / 2
        let rightCount = total / 2
        return ChipShuffleHand(
            left: Array(repeating: item, count: leftCount),
            right: Array(repeating: item, count: rightCount)
        )
    }

    let sorted = valid.sorted { $0.discCount > $1.discCount }
    let leftItem = toItem(sorted[0])
    let rightItem = toItem(sorted[1])
    var leftList = Array(repeating: leftItem, count: min(maxPerHalf, sorted[0].discCount))
    var rightList = Array(repeating: rightItem, count: min(maxPerHalf, sorted[1].discCount))

    if rightList.count < leftList.count && sorted.count >= 3 {
        for idx in 2..<sorted.count {
            let extraItem = toItem(sorted[idx])
            var avail = sorted[idx].discCount
            while rightList.count < leftList.count && rightList.count < maxPerHalf && avail > 0 {
                rightList.append(extraItem)
                avail -= 1
            }
        }
    }
    while leftList.count - rightList.count > 1 && rightList.count < maxPerHalf {
        rightList.append(leftList.removeLast())
    }
    return ChipShuffleHand(
        left: Array(leftList.prefix(maxPerHalf)),
        right: Array(rightList.prefix(maxPerHalf))
    )
}

public func computeChipShuffleDiscPoses(
    hand: ChipShuffleHand,
    cycleProgress: CGFloat,
    chipRadius: CGFloat,
    stepY: CGFloat
) -> [ChipShuffleDiscPose] {
    let p = max(0, min(1, cycleProgress))
    guard hand.totalCount > 0 else { return [] }

    if hand.isSingleChipRoll {
        let chip = hand.left.first ?? hand.right[0]
        let arc = sin(.pi * p)
        let offsetX = sin(2 * .pi * p) * chipRadius * 0.45
        let lift = arc * chipRadius * 1.15
        let scaleY = 0.54 + 0.22 * arc
        let inlay = p * 2 * .pi
        return [
            ChipShuffleDiscPose(
                chip: chip,
                offsetX: offsetX,
                offsetY: -lift,
                liftAmount: lift,
                inlayAngleRad: inlay,
                scaleY: scaleY,
                showDenomLabel: true
            ),
        ]
    }

    struct ShuffleEntry {
        let chip: BetLaunchChipItem
        let side: CGFloat
        let slot: Int
        let rawOrder: Int
        var order: Int = 0
    }

    var rawEntries: [ShuffleEntry] = []
    rawEntries.reserveCapacity(hand.totalCount)
    for (idx, chip) in hand.left.enumerated() {
        rawEntries.append(ShuffleEntry(chip: chip, side: -1, slot: idx, rawOrder: idx * 2))
    }
    for (idx, chip) in hand.right.enumerated() {
        rawEntries.append(ShuffleEntry(chip: chip, side: 1, slot: idx, rawOrder: idx * 2 + 1))
    }
    var ordered = rawEntries.sorted { $0.rawOrder < $1.rawOrder }
    for idx in ordered.indices {
        ordered[idx].order = idx
    }
    let total = ordered.count

    func smooth(_ x: CGFloat) -> CGFloat { x * x * (3 - 2 * x) }

    let drawOrdered: [ShuffleEntry]
    if p < 0.42 {
        drawOrdered = ordered.sorted { a, b in
            if a.slot != b.slot { return a.slot < b.slot }
            return a.side < b.side
        }
    } else {
        drawOrdered = ordered.sorted { $0.order < $1.order }
    }

    return drawOrdered.map { entry in
        let side = entry.side
        let slot = CGFloat(entry.slot)
        let order = CGFloat(entry.order)
        if p < 0.22 {
            let u = smooth(max(0, min(1, p / 0.22)))
            let ox = side * chipRadius * 1.06 * u
            let lift = chipRadius * 0.14 * u
            let oy = -slot * stepY - lift
            let showLabel = (side < 0 && entry.slot == hand.left.count - 1) || (side > 0 && entry.slot == hand.right.count - 1)
            return ChipShuffleDiscPose(
                chip: entry.chip,
                offsetX: ox,
                offsetY: oy,
                liftAmount: lift,
                inlayAngleRad: side * 0.16 * u,
                scaleY: 0.54,
                showDenomLabel: showLabel
            )
        } else if p < 0.42 {
            let t = max(0, min(1, (p - 0.22) / 0.20))
            let u = 1 - pow(1 - t, 2)
            let ox = side * chipRadius * (1.06 - 0.28 * u)
            let lift = chipRadius * 0.14 + (chipRadius * 0.56 + slot * stepY * 0.35) * u
            let oy = -slot * stepY - lift
            let showLabel = (side < 0 && entry.slot == hand.left.count - 1) || (side > 0 && entry.slot == hand.right.count - 1)
            return ChipShuffleDiscPose(
                chip: entry.chip,
                offsetX: ox,
                offsetY: oy,
                liftAmount: lift,
                inlayAngleRad: side * (0.16 + 0.12 * u),
                scaleY: 0.54 + 0.05 * u,
                showDenomLabel: showLabel
            )
        } else if p < 0.80 {
            let startX = side * chipRadius * 0.78
            let startLift = chipRadius * 0.70 + slot * stepY * 0.35
            let startY = -slot * stepY - startLift
            let landY = -order * stepY
            let chipStart = 0.42 + (order / CGFloat(max(1, total - 1))) * 0.22
            let d = max(0, min(1, (p - chipStart) / 0.16))
            let e = 1 - pow(1 - d, 2.4)
            let lipArc = sin(.pi * d) * chipRadius * 0.14
            let ox = startX * (1 - e)
            let oy = startY + (landY - startY) * e - lipArc
            let lift = max(0, startLift * (1 - e) + lipArc)
            let targetInlay: CGFloat = entry.order % 2 == 0 ? 0 : 0.52
            return ChipShuffleDiscPose(
                chip: entry.chip,
                offsetX: ox,
                offsetY: oy,
                liftAmount: lift,
                inlayAngleRad: side * 0.28 * (1 - e) + targetInlay * e,
                scaleY: 0.59 - 0.05 * e,
                showDenomLabel: entry.order == total - 1
            )
        } else {
            let u = max(0, min(1, (p - 0.80) / 0.20))
            let bounce = sin(.pi * max(0, min(1, u / 0.55)))
            return ChipShuffleDiscPose(
                chip: entry.chip,
                offsetX: 0,
                offsetY: -order * stepY * (1 - 0.07 * bounce),
                liftAmount: 0,
                inlayAngleRad: entry.order % 2 == 0 ? 0 : 0.52,
                scaleY: 0.54 - 0.03 * bounce,
                showDenomLabel: entry.order == total - 1
            )
        }
    }
}

public let WHEEL_HOLD_SHUFFLE_MS: Int64 = 260

public func shouldTriggerWheelHoldShuffle(
    holdDurationMs: Int64,
    maxTravelPx: CGFloat,
    slopPx: CGFloat,
    isMoving: Bool,
    canShuffle: Bool
) -> Bool {
    canShuffle &&
        !isMoving &&
        holdDurationMs >= WHEEL_HOLD_SHUFFLE_MS &&
        slopPx > 0 &&
        maxTravelPx >= 0 &&
        maxTravelPx <= slopPx
}

public func computeMinTier1HeightDp(
    showSittingOutCta: Bool,
    showMuckPending: Bool,
    showRitPrompt: Bool,
    showRabbitHunt: Bool,
    hasTier1: Bool
) -> CGFloat {
    if showMuckPending && showRabbitHunt { return 108 }
    if showMuckPending || showRitPrompt { return 74 }
    if showSittingOutCta { return 52 }
    if hasTier1 { return 44 }
    return 0
}

public func computeChipShufflePopFactor(
    cycleIndex: Int,
    cycleProgress: CGFloat,
    isHolding: Bool,
    inPlace: Bool = false
) -> CGFloat {
    if inPlace { return 0 }
    let p = max(0, min(1, cycleProgress))
    if cycleIndex <= 0 && p < 0.16 {
        let t = max(0, min(1, p / 0.16))
        return 1 - (1 - t) * (1 - t)
    }
    if !isHolding && p > 0.82 {
        let t = max(0, min(1, (p - 0.82) / 0.18))
        return 1 - t * t
    }
    return 1
}

public struct HeroChipStackPlacement: Sendable, Equatable {
    public let centerX: CGFloat
    public let centerY: CGFloat
    public let scale: CGFloat
    public let isCompact: Bool

    public init(centerX: CGFloat, centerY: CGFloat, scale: CGFloat, isCompact: Bool) {
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
        self.isCompact = isCompact
    }
}

public enum ProCardFaceStyle: Sendable, Equatable {
    case auto
    case boardCentered
    case holeJumbo
}

public struct ProCardFaceMetrics: Sendable, Equatable {
    public let isCenteredTwoElement: Bool
    public let cornerRadiusDp: CGFloat
    public let padStartDp: CGFloat
    public let padTopDp: CGFloat
    public let padEndDp: CGFloat
    public let padBottomDp: CGFloat
    public let rankFontSp: CGFloat
    public let rankLetterSpacingEm: CGFloat
    public let indexSuitDp: CGFloat
    public let indexGapDp: CGFloat
    public let heroSuitDp: CGFloat
    public let indexColumnWidthDp: CGFloat

    public init(
        isCenteredTwoElement: Bool,
        cornerRadiusDp: CGFloat,
        padStartDp: CGFloat,
        padTopDp: CGFloat,
        padEndDp: CGFloat,
        padBottomDp: CGFloat,
        rankFontSp: CGFloat,
        rankLetterSpacingEm: CGFloat,
        indexSuitDp: CGFloat,
        indexGapDp: CGFloat,
        heroSuitDp: CGFloat,
        indexColumnWidthDp: CGFloat
    ) {
        self.isCenteredTwoElement = isCenteredTwoElement
        self.cornerRadiusDp = cornerRadiusDp
        self.padStartDp = padStartDp
        self.padTopDp = padTopDp
        self.padEndDp = padEndDp
        self.padBottomDp = padBottomDp
        self.rankFontSp = rankFontSp
        self.rankLetterSpacingEm = rankLetterSpacingEm
        self.indexSuitDp = indexSuitDp
        self.indexGapDp = indexGapDp
        self.heroSuitDp = heroSuitDp
        self.indexColumnWidthDp = indexColumnWidthDp
    }
}

public func computeProCardFaceMetrics(
    width: CGFloat,
    height: CGFloat,
    isTen: Bool = false,
    style: ProCardFaceStyle = .auto
) -> ProCardFaceMetrics {
    let w = max(16, width)
    let h = max(22, height)
    let cornerRadius = min(10, max(4.5, w * 0.125))
    let useCentered: Bool
    switch style {
    case .boardCentered:
        useCentered = true
    case .holeJumbo:
        useCentered = false
    case .auto:
        useCentered = w < 56
    }
    if useCentered {
        let baseRank = min(24, max(10, w * 0.46))
        let suitSize = min(25, max(9, w * 0.50))
        let padH = max(1.5, w * 0.04)
        let padV = max(1.5, h * 0.05)
        return ProCardFaceMetrics(
            isCenteredTwoElement: true,
            cornerRadiusDp: cornerRadius,
            padStartDp: padH,
            padTopDp: padV,
            padEndDp: padH,
            padBottomDp: padV,
            rankFontSp: isTen ? baseRank * 0.84 : baseRank,
            rankLetterSpacingEm: isTen ? -0.07 : -0.02,
            indexSuitDp: suitSize,
            indexGapDp: min(5.0, max(1.5, h * 0.06)),
            heroSuitDp: 0,
            indexColumnWidthDp: 0
        )
    }
    let baseRank = min(38, max(16, w * 0.41))
    let rankSp = isTen ? baseRank * 0.84 : baseRank
    let padStart = max(4.0, w * 0.095)
    let padTop = max(2.5, h * 0.045)
    let padEnd = padStart
    let padBottom = max(6.0, h * 0.125)
    let indexColumnWidth = baseRank * 0.94
    let rankBottomY = padTop + rankSp * 1.05
    let availableH = max(16, h - padBottom - rankBottomY - 4)
    let heroSuit = min(min(52, max(20, w * 0.50)), availableH)
    return ProCardFaceMetrics(
        isCenteredTwoElement: false,
        cornerRadiusDp: cornerRadius,
        padStartDp: padStart,
        padTopDp: padTop,
        padEndDp: padEnd,
        padBottomDp: padBottom,
        rankFontSp: rankSp,
        rankLetterSpacingEm: isTen ? -0.08 : -0.02,
        indexSuitDp: 0,
        indexGapDp: 0,
        heroSuitDp: heroSuit,
        indexColumnWidthDp: indexColumnWidth
    )
}

public func computeHeroChipStackAnchor(
    totalWidth: CGFloat,
    tier2TopY: CGFloat,
    tier2BottomY: CGFloat,
    wheelCenterX: CGFloat,
    wheelCenterY: CGFloat,
    wheelSize: CGFloat,
    isWheelOrPreActionVisible: Bool,
    cardsLeftX: CGFloat,
    cardsRightX: CGFloat
) -> HeroChipStackPlacement {
    _ = wheelCenterY
    _ = cardsLeftX
    _ = cardsRightX
    let playH = max(64, tier2BottomY - tier2TopY)
    let chipZoneH = computeHeroChipStackZoneHeightDp(playHeightDp: playH, reserveChipStackSpace: true)
    let centerX: CGFloat
    if !isWheelOrPreActionVisible {
        centerX = totalWidth / 2
    } else {
        let wheelOnRight = wheelCenterX >= totalWidth / 2
        let seatLeft: CGFloat
        let seatRight: CGFloat
        if wheelOnRight {
            seatLeft = 8
            seatRight = max(seatLeft + 76, wheelCenterX - wheelSize / 2 - 8)
        } else {
            seatLeft = min(max(8, totalWidth - 84), wheelCenterX + wheelSize / 2 + 8)
            seatRight = max(seatLeft, totalWidth - 8)
        }
        centerX = (seatLeft + seatRight) / 2
    }
    let isCompact = chipZoneH < 72
    let baseScale: CGFloat = !isCompact
        ? min(1.0, max(0.84, chipZoneH / 92))
        : min(0.85, max(0.68, chipZoneH / 68))
    let rawHalfBox: CGFloat = isCompact ? 33 : 42
    let maxScaleToFit = min(1.0, max(0.48, (chipZoneH - 2) / (rawHalfBox * 2)))
    let scale = min(baseScale, maxScaleToFit)
    let halfBox = rawHalfBox * scale
    let centerY = tier2TopY + halfBox + 1
    return HeroChipStackPlacement(
        centerX: centerX,
        centerY: centerY,
        scale: scale,
        isCompact: isCompact
    )
}

public struct RadialWheelRingPalette: Sendable, Equatable {
    public let casingColors: [Color]
    public let pocketColor: Color
    public let wedgeColor: Color
    public let grooveColor: Color

    public init(
        casingColors: [Color],
        pocketColor: Color,
        wedgeColor: Color,
        grooveColor: Color
    ) {
        self.casingColors = casingColors
        self.pocketColor = pocketColor
        self.wedgeColor = wedgeColor
        self.grooveColor = grooveColor
    }
}

public func radialWheelRingPalette(chipColor: Color) -> RadialWheelRingPalette {
    if chipColor == pokerOversizedAllInChipColor {
        return RadialWheelRingPalette(
            casingColors: [Color(hex: 0x43176B), Color(hex: 0x290D42), Color(hex: 0x150624)],
            pocketColor: Color(hex: 0x38125A),
            wedgeColor: Color(hex: 0x2F0F4C),
            grooveColor: Color(hex: 0x0E0418)
        )
    }
    if chipColor == Color(hex: 0xD99B26) {
        return RadialWheelRingPalette(
            casingColors: [Color(hex: 0x4A3510), Color(hex: 0x2C1F09), Color(hex: 0x161004)],
            pocketColor: Color(hex: 0x3D2C0D),
            wedgeColor: Color(hex: 0x33240B),
            grooveColor: Color(hex: 0x100B03)
        )
    }
    if chipColor == Color(hex: 0xC62828) {
        return RadialWheelRingPalette(
            casingColors: [Color(hex: 0x52181B), Color(hex: 0x320E10), Color(hex: 0x1A0708)],
            pocketColor: Color(hex: 0x451417),
            wedgeColor: Color(hex: 0x3A1013),
            grooveColor: Color(hex: 0x120506)
        )
    }
    return RadialWheelRingPalette(
        casingColors: [Color(hex: 0x16375E), Color(hex: 0x0D223C), Color(hex: 0x071324)],
        pocketColor: Color(hex: 0x123054),
        wedgeColor: Color(hex: 0x0F2847),
        grooveColor: Color(hex: 0x050D17)
    )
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
    if chipColor == pokerOversizedAllInChipColor {
        return PreActionCasinoChipPalette(
            bodyColors: [Color(hex: 0x9D4EDD), pokerOversizedAllInChipColor, Color(hex: 0x4A1578)],
            medallionColors: isArmed
                ? [Color(hex: 0x3B125E), Color(hex: 0x210936), Color(hex: 0x11041C)]
                : [Color(hex: 0x2E0E4A), Color(hex: 0x190729), Color(hex: 0x0D0317)]
        )
    }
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
    public let chipsFromStack: Int64

    public init(
        title: String,
        amountLabel: String,
        actionKind: ActionKind,
        commitAmount: Int64,
        chipColor: Color,
        accentColor: Color,
        stackLayers: Int,
        commitCue: PokerCue,
        chipsFromStack: Int64? = nil
    ) {
        self.title = title
        self.amountLabel = amountLabel
        self.actionKind = actionKind
        self.commitAmount = commitAmount
        self.chipColor = chipColor
        self.accentColor = accentColor
        self.stackLayers = stackLayers
        self.commitCue = commitCue
        self.chipsFromStack = chipsFromStack ?? commitAmount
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
    displayInBigBlinds: Bool,
    potTotal: Int64 = 0,
    minBuyin: Int64 = 0,
    maxBuyin: Int64 = 0,
    smallBlind: Int64 = 0,
    heroStreetBet: Int64 = 0
) -> RealWorldChipActionSpec? {
    let effectiveMaxStack = maxStackTotal ?? maxTotal
    let bbStep = max(1, bigBlind)
    let thresholds = computeTableChipThresholds(bigBlind: bbStep, minBuyin: minBuyin, maxBuyin: maxBuyin, smallBlind: smallBlind)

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
        let chipsFromStack = max(0, min(heroStack, selectedRaise - heroStreetBet))
        let colorAmount = max(1, chipsFromStack)
        let oversizedAllIn = isOversizedAllIn(
            amount: selectedRaise,
            potTotal: potTotal,
            bigBlind: bbStep,
            isAllIn: isAllIn
        )
        let chipColor = pokerBetChipColor(
            amount: colorAmount,
            bigBlind: bbStep,
            minBuyin: minBuyin,
            maxBuyin: maxBuyin,
            isOversizedAllIn: oversizedAllIn,
            smallBlind: smallBlind
        )
        let accentColor = isAllIn ? PokerColors.gold : Color(hex: 0x4ADE80)
        let layers: Int
        if isAllIn || colorAmount >= thresholds.purpleMin {
            layers = 4
        } else if colorAmount >= thresholds.goldMin {
            layers = 3
        } else if colorAmount >= thresholds.crimsonMin {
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
            commitCue: isAllIn ? .allIn : .chipBet,
            chipsFromStack: chipsFromStack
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
    let chipsFromStack = isRaising ? max(0, min(heroStack, selectedRaise - heroStreetBet)) : callAmt
    let colorAmount = max(1, chipsFromStack)
    let oversizedAllIn = isOversizedAllIn(
        amount: colorAmount,
        potTotal: potTotal,
        bigBlind: bbStep,
        isAllIn: isAllIn
    )
    let chipColor = pokerBetChipColor(
        amount: colorAmount,
        bigBlind: bbStep,
        minBuyin: minBuyin,
        maxBuyin: maxBuyin,
        isOversizedAllIn: oversizedAllIn,
        smallBlind: smallBlind
    )
    let accentColor: Color
    if isAllIn {
        accentColor = PokerColors.gold
    } else if !isRaising {
        accentColor = Color(hex: 0x34D399)
    } else {
        accentColor = PokerColors.gold
    }
    let layers: Int
    if isAllIn || colorAmount >= thresholds.purpleMin {
        layers = 4
    } else if colorAmount >= thresholds.goldMin {
        layers = 3
    } else if colorAmount >= thresholds.crimsonMin {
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
        commitCue: commitCue,
        chipsFromStack: chipsFromStack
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
    isPlo4: Bool,
    smallBlind: Int64 = 0
) -> [ArcLandmark] {
    guard maxTotal > minRaise else { return [] }
    let safeBb = max(1, bigBlind)
    let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    var candidates: [(String, Int64, Bool)] = []

    if street == .preflop && !isPlo4 {
        if currentBet <= safeBb {
            let open22 = roundToChipUnit((safeBb * 22) / 10, chipUnit: chipUnit)
            let open22Label = (open22 == safeBb * 2) ? "2x" : "2.2x"
            candidates = [
                (open22Label, open22, false),
                ("2.5x", roundToChipUnit((safeBb * 25) / 10, chipUnit: chipUnit), false),
                ("3x", safeBb * 3, false),
                ("4x", safeBb * 4, true),
                ("1.5x Pot", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.5).rounded()), chipUnit: chipUnit), false),
                ("2x Pot", roundToChipUnit(currentBet + potUnit * 2, chipUnit: chipUnit), false),
            ]
        } else {
            candidates = [
                ("2.5x", roundToChipUnit((currentBet * 25) / 10, chipUnit: chipUnit), false),
                ("3x", currentBet * 3, false),
                ("Pot", roundToChipUnit(potRaiseAmount, chipUnit: chipUnit), true),
                ("1.5x", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.5).rounded()), chipUnit: chipUnit), false),
                ("2x", roundToChipUnit(currentBet + potUnit * 2, chipUnit: chipUnit), false),
            ]
        }
    } else {
        candidates = [
            ("1/3", roundToChipUnit(currentBet + potUnit / 3, chipUnit: chipUnit), false),
            ("1/2", roundToChipUnit(currentBet + potUnit / 2, chipUnit: chipUnit), isPlo4),
            ("2/3", roundToChipUnit(currentBet + (potUnit * 2) / 3, chipUnit: chipUnit), false),
            ("3/4", roundToChipUnit(currentBet + (potUnit * 3) / 4, chipUnit: chipUnit), false),
            ("Pot", roundToChipUnit(potRaiseAmount, chipUnit: chipUnit), true),
        ]
        if !isPlo4 {
            candidates.append(("1.25x", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.25).rounded()), chipUnit: chipUnit), false))
            candidates.append(("1.5x", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.5).rounded()), chipUnit: chipUnit), false))
            candidates.append(("2x", roundToChipUnit(currentBet + potUnit * 2, chipUnit: chipUnit), false))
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
    enableMagneticSnap: Bool = true,
    smallBlind: Int64 = 0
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
            isPlo4: isPlo4,
            smallBlind: smallBlind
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
    isPlo4: Bool,
    smallBlind: Int64 = 0
) -> Int64 {
    guard maxTotal > minRaise else { return minRaise }
    let safeBb = max(1, bigBlind)
    let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
    let clamped = min(maxTotal, max(minRaise, currentAmount))
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    if isPlo4 {
        let ploStep = potUnit <= safeBb * 10
            ? safeBb
            : max(safeBb, roundToChipUnit(Int64((Double(potUnit) * 0.05).rounded()), chipUnit: chipUnit))
        return min(maxTotal, max(minRaise, clamped + Int64(direction) * ploStep))
    }
    if maxTotal <= potRaiseAmount {
        return min(maxTotal, max(minRaise, clamped + Int64(direction) * safeBb))
    }
    let overbetStops: [Int64] = [1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0].map { mult in
        min(maxTotal, roundToChipUnit(currentBet + Int64((Double(potUnit) * mult).rounded()), chipUnit: chipUnit))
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
    isPlo4: Bool,
    smallBlind: Int64 = 0
) -> [RadialPresetWedge] {
    if isPlo4 || maxTotal <= potRaiseAmount {
        return []
    }
    let safeBb = max(1, bigBlind)
    let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    let candidates: [(String, Int64)] = [
        ("1.25x", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.25).rounded()), chipUnit: chipUnit)),
        ("1.5x", roundToChipUnit(currentBet + Int64((Double(potUnit) * 1.5).rounded()), chipUnit: chipUnit)),
        ("2x", roundToChipUnit(currentBet + potUnit * 2, chipUnit: chipUnit)),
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
public func normalizeSignedAngleDeltaDeg(prevDeg: Float, nextDeg: Float) -> Float {
    var delta = (nextDeg - prevDeg).truncatingRemainder(dividingBy: 360)
    if delta > 180 { delta -= 360 }
    if delta < -180 { delta += 360 }
    return delta
}

public struct RotaryStepResult: Sendable, Equatable {
    public let amount: Int64
    public let raiseMode: Bool
    public let hitPotSoftStop: Bool
    public let crossedToCall: Bool

    public init(
        amount: Int64,
        raiseMode: Bool,
        hitPotSoftStop: Bool = false,
        crossedToCall: Bool = false
    ) {
        self.amount = amount
        self.raiseMode = raiseMode
        self.hitPotSoftStop = hitPotSoftStop
        self.crossedToCall = crossedToCall
    }
}

public func computeRotaryWheelStep(
    currentAmount: Int64,
    direction: Int,
    angularSpeedDegPerSec: Float,
    sensitivity: WheelDialSensitivity,
    minRaise: Int64,
    maxTotal: Int64,
    potRaiseAmount: Int64,
    currentBet: Int64,
    bigBlind: Int64,
    smallBlind: Int64,
    isPlo4: Bool,
    toCall: Int64,
    raiseMode: Bool,
    softStopConsumed: Bool
) -> RotaryStepResult {
    if direction == 0 || maxTotal < minRaise {
        let clamped = min(max(minRaise, maxTotal), max(minRaise, currentAmount))
        return RotaryStepResult(amount: clamped, raiseMode: raiseMode)
    }
    if toCall > 0 && !raiseMode && direction > 0 {
        return RotaryStepResult(amount: minRaise, raiseMode: true)
    }
    if toCall > 0 && !raiseMode && direction < 0 {
        return RotaryStepResult(amount: minRaise, raiseMode: false, crossedToCall: false)
    }
    if toCall > 0 && raiseMode && direction < 0 && currentAmount <= minRaise {
        return RotaryStepResult(amount: minRaise, raiseMode: false, crossedToCall: true)
    }
    let safeBb = max(1, bigBlind)
    let chipUnit = computeTableChipUnit(smallBlind: smallBlind, bigBlind: safeBb)
    let potUnit = max(safeBb, potRaiseAmount - currentBet)
    let fineUnit = (potUnit <= safeBb * 4 && chipUnit < safeBb) ? chipUnit : safeBb
    let effectiveSpeed = abs(angularSpeedDegPerSec) * sensitivity.speedMultiplier
    var step: Int64
    if effectiveSpeed < 140 {
        step = fineUnit
    } else if effectiveSpeed <= 420 {
        step = max(safeBb, roundToChipUnit(Int64((Double(potUnit) * 0.05).rounded()), chipUnit: chipUnit))
    } else {
        step = max(safeBb * 2, roundToChipUnit(Int64((Double(potUnit) * 0.15).rounded()), chipUnit: chipUnit))
    }
    if !isPlo4 && maxTotal > potRaiseAmount && (currentAmount > potRaiseAmount || (direction > 0 && currentAmount == potRaiseAmount)) {
        let overbetSpan = max(safeBb, maxTotal - potRaiseAmount)
        let overbetStep: Int64
        if effectiveSpeed < 140 {
            overbetStep = max(safeBb, roundToChipUnit(Int64((Double(overbetSpan) * 0.03).rounded()), chipUnit: chipUnit))
        } else if effectiveSpeed <= 420 {
            overbetStep = max(safeBb, roundToChipUnit(Int64((Double(overbetSpan) * 0.07).rounded()), chipUnit: chipUnit))
        } else {
            overbetStep = max(safeBb * 2, roundToChipUnit(Int64((Double(overbetSpan) * 0.14).rounded()), chipUnit: chipUnit))
        }
        step = max(step, overbetStep)
    }
    let rawNext = currentAmount + Int64(direction) * step
    if toCall > 0 && raiseMode && direction < 0 && rawNext < minRaise && effectiveSpeed >= 140 {
        return RotaryStepResult(amount: minRaise, raiseMode: false, crossedToCall: true)
    }
    if direction < 0 && !isPlo4 && currentAmount > potRaiseAmount && rawNext < potRaiseAmount && currentAmount - potRaiseAmount > safeBb * 2 && effectiveSpeed < 140 {
        return RotaryStepResult(amount: potRaiseAmount, raiseMode: true)
    }
    if isPlo4 && !softStopConsumed && (maxTotal - minRaise) >= safeBb * 4 {
        let halfPot = roundToChipUnit(currentBet + potUnit / 2, chipUnit: chipUnit)
        if halfPot > minRaise && halfPot < maxTotal {
            let crossedUp = direction > 0 && currentAmount < halfPot && rawNext > halfPot
            let crossedDown = direction < 0 && currentAmount > halfPot && rawNext < halfPot
            if crossedUp || crossedDown {
                return RotaryStepResult(amount: halfPot, raiseMode: true, hitPotSoftStop: true)
            }
        }
    }
    if !isPlo4 &&
        direction > 0 &&
        maxTotal > potRaiseAmount &&
        potRaiseAmount > minRaise &&
        currentAmount < potRaiseAmount &&
        rawNext > potRaiseAmount &&
        !softStopConsumed
    {
        return RotaryStepResult(amount: potRaiseAmount, raiseMode: true, hitPotSoftStop: true)
    }
    let clamped: Int64
    if direction > 0 && rawNext >= maxTotal - step / 2 {
        clamped = maxTotal
    } else {
        clamped = min(maxTotal, max(minRaise, rawNext))
    }
    return RotaryStepResult(amount: clamped, raiseMode: true)
}

public func formatCallPotOddsBadge(
    toCall: Int64,
    potTotal: Int64,
    bigBlind: Int64,
    displayInBigBlinds: Bool
) -> String {
    let safeCall = max(0, toCall)
    let amt = formatChipAmount(chips: safeCall, bigBlind: max(1, bigBlind), displayInBigBlinds: displayInBigBlinds)
    let denom = max(1, max(0, potTotal) + safeCall)
    let pct = min(100, max(0, Int(((Double(safeCall) / Double(denom)) * 100.0).rounded())))
    return "Call \(amt) • \(pct)% Odds"
}

public func formatLiveSizingBadge(
    amount: Int64,
    currentBet: Int64,
    potTotal: Int64,
    playerStreetBet: Int64,
    bigBlind: Int64,
    street: Street,
    maxTotal: Int64,
    isPlo4: Bool,
    maxStackTotal: Int64? = nil
) -> String {
    let effectiveMaxStack = maxStackTotal ?? maxTotal
    let safeBb = max(1, bigBlind)
    let callAmt = max(0, currentBet - playerStreetBet)
    let potAfterCall = max(safeBb, potTotal + callAmt)
    let potRaiseTarget = currentBet + potAfterCall

    if amount >= effectiveMaxStack {
        if !isPlo4 { return "ALL-IN" }
        if effectiveMaxStack >= potRaiseTarget { return "POT • ALL-IN" }
        let pct = max(0, Int((Double(max(0, amount - currentBet)) / Double(potAfterCall) * 100.0).rounded()))
        return pct > 0 ? "ALL-IN • \(pct)% Pot" : "ALL-IN"
    }
    if isPlo4 && amount >= maxTotal {
        return "MAX POT"
    }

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

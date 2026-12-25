import ClubPokerCore
import SwiftUI

enum FeltEffectKind: Equatable, Sendable {
    case checkKnock(seatIdx: Int)
    case chipFlight(seatIdx: Int, isAllIn: Bool, chipColor: Color = Color(hex: 0x1E6BB8), kinematics: ChipGestureKinematics = .defaultSubtle())
    case cardMuck(seatIdx: Int, kinematics: FoldGestureKinematics = .defaultSubtle)
    case potSweep(toSeatIdx: Int)

    var targetSeatIdx: Int {
        switch self {
        case let .checkKnock(seatIdx): return seatIdx
        case let .chipFlight(seatIdx, _, _, _): return seatIdx
        case let .cardMuck(seatIdx, _): return seatIdx
        case let .potSweep(toSeatIdx): return toSeatIdx
        }
    }

    var durationSeconds: Double {
        switch self {
        case .checkKnock: return 0.44
        case let .chipFlight(_, _, _, kinematics): return Double(kinematics.feltDurationMs) / 1000.0
        case let .cardMuck(_, kinematics): return Double(kinematics.feltDurationMs) / 1000.0
        case .potSweep: return 0.50
        }
    }
}

private let splashScatterOffsets: [(CGFloat, CGFloat)] = [
    (-0.95, 0.30),
    (0.18, -0.68),
    (0.98, 0.22),
    (-0.42, 0.88),
    (0.58, -0.25),
    (-0.12, 0.08),
]

private func quadBezier(_ p0: CGFloat, _ p1: CGFloat, _ p2: CGFloat, _ t: CGFloat) -> CGFloat {
    let inv = 1.0 - t
    return inv * inv * p0 + 2.0 * inv * t * p1 + t * t * p2
}

private func drawChipTrailRibbon(
    in context: inout GraphicsContext,
    points: [CGPoint],
    color: Color,
    maxWidth: CGFloat,
    alpha: CGFloat
) {
    guard points.count >= 2, alpha > 0.01 else { return }
    let segs = points.count - 1
    for s in 0..<segs {
        let frac = CGFloat(s + 1) / CGFloat(segs)
        var seg = Path()
        seg.move(to: points[s])
        seg.addLine(to: points[s + 1])
        context.stroke(
            seg,
            with: .color(color.opacity(Double(alpha * frac * frac))),
            style: StrokeStyle(lineWidth: max(1.0, maxWidth * (0.28 + 0.72 * frac)), lineCap: .round)
        )
    }
}

func drawCasinoChipDisc(
    in context: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    chipColor: Color,
    alpha: CGFloat = 1.0,
    inlayAngleRad: CGFloat = 0.0,
    scaleY: CGFloat = 1.0
) {
    guard alpha > 0.005 else { return }
    let r = radius
    let ry = r * scaleY
    let chipRect = CGRect(x: center.x - r, y: center.y - ry, width: r * 2.0, height: ry * 2.0)
    context.fill(Path(ellipseIn: chipRect), with: .color(chipColor.opacity(Double(alpha))))
    let tickInner = r * 0.64
    let tickOuter = r * 0.96
    let tickStroke = max(1.2, r * 0.22)
    let tickColor = Color(hex: 0xFAF0D4).opacity(Double(alpha) * 0.90)
    for k in 0..<6 {
        let a = inlayAngleRad + CGFloat(k) * (.pi / 3.0)
        let ca = cos(a)
        let sa = sin(a)
        var tick = Path()
        tick.move(to: CGPoint(x: center.x + ca * tickInner, y: center.y + sa * tickInner * scaleY))
        tick.addLine(to: CGPoint(x: center.x + ca * tickOuter, y: center.y + sa * tickOuter * scaleY))
        context.stroke(tick, with: .color(tickColor), lineWidth: tickStroke)
    }
    let innerR = r * 0.54
    let innerRy = ry * 0.54
    let innerRect = CGRect(x: center.x - innerR, y: center.y - innerRy, width: innerR * 2.0, height: innerRy * 2.0)
    context.fill(Path(ellipseIn: innerRect), with: .color(Color.black.opacity(Double(alpha) * 0.25)))
    context.stroke(Path(ellipseIn: innerRect), with: .color(PokerColors.gold.opacity(Double(alpha) * 0.78)), lineWidth: max(0.8, r * 0.11))
    context.stroke(
        Path(ellipseIn: chipRect),
        with: .color(PokerColors.gold.opacity(Double(alpha) * 0.95)),
        lineWidth: max(1.0, r * 0.14)
    )
}

private func drawCasinoChip(
    in context: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    chipColor: Color,
    alpha: CGFloat,
    shadowOffsetY: CGFloat,
    inlayAngleRad: CGFloat,
    scaleY: CGFloat = 1.0
) {
    guard alpha > 0.005 else { return }
    let r = radius
    let ry = r * scaleY
    let depthPx: CGFloat = 2.2 * scaleY
    let loftSoft = 1.0 - max(0.0, min(0.45, shadowOffsetY / 42.0))
    let shadowRect = CGRect(
        x: center.x - (r + 1.4),
        y: center.y + shadowOffsetY - ry * 0.84,
        width: (r + 1.4) * 2.0,
        height: ry * 1.68
    )
    context.fill(
        Path(ellipseIn: shadowRect),
        with: .color(Color.black.opacity(Double(alpha * 0.44 * loftSoft)))
    )
    let sideRect = CGRect(x: center.x - r, y: center.y - ry + depthPx, width: r * 2.0, height: ry * 2.0)
    context.fill(Path(ellipseIn: sideRect), with: .color(Color(hex: 0x07130E).opacity(Double(alpha) * 0.92)))
    drawCasinoChipDisc(
        in: &context,
        center: center,
        radius: r,
        chipColor: chipColor,
        alpha: alpha,
        inlayAngleRad: inlayAngleRad,
        scaleY: scaleY
    )
}

struct FeltEffect: Identifiable, Equatable, Sendable {
    let id: Int64
    let kind: FeltEffectKind
}

struct ActionEffectEvent: Identifiable, Equatable, Sendable {
    let id: Int64
    let seatIdx: Int?
    let label: String
    let accentColor: Color
}

struct TableActionEffectsOverlay: View {
    let effects: [FeltEffect]
    let geom: SeatRingGeometry
    let rotationOffset: Int
    let totalSeats: Int
    let onEffectFinished: (Int64) -> Void
    var floatingEvents: [ActionEffectEvent] = []
    var seatReactions: [Int: SeatReactionUi] = [:]

    var body: some View {
        ZStack {
            ForEach(effects) { effect in
                SingleFeltEffectView(
                    effect: effect,
                    geom: geom,
                    seatPos: seatPositionFor(effect.kind.targetSeatIdx),
                    onFinished: { onEffectFinished(effect.id) }
                )
            }

            ForEach(floatingEvents) { ev in
                FloatingActionBannerView(
                    event: ev,
                    geom: geom,
                    seatPos: ev.seatIdx.flatMap { seatPositionFor($0) }
                )
            }
        }
        .allowsHitTesting(false)
    }

    private func seatPositionFor(_ actualSeatIdx: Int) -> SeatPosition? {
        let safeTotal = max(2, totalSeats)
        let visualSlot = ((actualSeatIdx - rotationOffset) % safeTotal + safeTotal) % safeTotal
        return geom.seats.first { $0.visualSlot == visualSlot }
    }
}

private struct FloatingActionBannerView: View {
    let event: ActionEffectEvent
    let geom: SeatRingGeometry
    let seatPos: SeatPosition?

    @State private var rise = false

    var body: some View {
        let anchorX = CGFloat(seatPos?.centerX ?? geom.cx)
        let anchorY = CGFloat(seatPos?.top ?? (geom.cy - 54))

        Text(event.label)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(event.accentColor.opacity(0.92), in: Capsule())
            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.7), lineWidth: 1))
            .position(x: anchorX, y: anchorY - (rise ? 22 : 8))
            .opacity(rise ? 0.0 : 1.0)
            .scaleEffect(rise ? 0.94 : 1.0)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                    rise = true
                }
            }
    }
}

private struct SingleFeltEffectView: View {
    let effect: FeltEffect
    let geom: SeatRingGeometry
    let seatPos: SeatPosition?
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate: Date = Date()
    @State private var didComplete = false

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)
            let duration = effect.kind.durationSeconds
            let rawP = min(1.0, max(0.0, elapsed / duration))
            let p = fastOutSlowIn(rawP)

            Canvas { context, _ in
                guard let seatPos else { return }
                let seatX = CGFloat(seatPos.centerX)
                let seatY = CGFloat(seatPos.centerY)
                let cx = CGFloat(geom.cx)
                let cy = CGFloat(geom.cy)

                switch effect.kind {
                case .checkKnock:
                    // Two staggered concentric gold knock ripples (double-knock feel)
                    let r1 = 18.0 + p * 34.0
                    let a1 = max(0.0, min(1.0, 1.0 - p)) * 0.78
                    let rect1 = CGRect(x: seatX - r1, y: seatY - r1, width: r1 * 2, height: r1 * 2)
                    context.stroke(
                        Path(ellipseIn: rect1),
                        with: .color(PokerColors.gold.opacity(a1)),
                        lineWidth: 2.5
                    )

                    let p2 = max(0.0, min(1.0, (p - 0.22) / 0.78))
                    if p2 > 0 {
                        let r2 = 16.0 + p2 * 30.0
                        let a2 = (1.0 - p2) * 0.85
                        let rect2 = CGRect(x: seatX - r2, y: seatY - r2, width: r2 * 2, height: r2 * 2)
                        context.stroke(
                            Path(ellipseIn: rect2),
                            with: .color(Color.white.opacity(a2)),
                            lineWidth: 2.0
                        )
                    }

                case let .chipFlight(_, isAllIn, chipColor, kinematics):
                    let effKin = reduceMotion ? ChipGestureKinematics.smoothSlide(isAllIn: isAllIn) : kinematics
                    let targetX = cx + (seatX - cx) * 0.42
                    let targetY = cy + (seatY - cy) * 0.46
                    let chipR: CGFloat = isAllIn ? 12.5 : 10.5
                    let rawF = CGFloat(rawP)
                    let intensity = CGFloat(effKin.intensity)
                    let angleNorm = CGFloat(effKin.angleNorm)

                    switch effKin.style {
                    case .smoothSlide:
                        let moveT = max(0.0, min(1.0, rawF / 0.74))
                        let e = 1.0 - pow(1.0 - moveT, 2.8)
                        let lift = sin(.pi * e) * 5.0
                        let curX = seatX + (targetX - seatX) * e
                        let curY = seatY + (targetY - seatY) * e - lift
                        let alpha = 1.0 - max(0.0, min(1.0, (rawF - 0.86) / 0.14))
                        if rawF < 0.78 {
                            let trailFade = max(0.0, min(1.0, 1.0 - rawF / 0.78))
                            let tailE = max(0.0, e - 0.34)
                            let pts: [CGPoint] = (0...4).map { step in
                                let f = tailE + (e - tailE) * (CGFloat(step) / 4.0)
                                return CGPoint(
                                    x: seatX + (targetX - seatX) * f,
                                    y: seatY + (targetY - seatY) * f
                                )
                            }
                            drawChipTrailRibbon(in: &context, points: pts, color: PokerColors.gold, maxWidth: 7.0, alpha: 0.22 * trailFade)
                        }
                        let count = isAllIn ? 4 : 3
                        for i in stride(from: count - 1, through: 0, by: -1) {
                            let yOff = CGFloat(i) * 3.0
                            drawCasinoChip(
                                in: &context,
                                center: CGPoint(x: curX, y: curY + yOff),
                                radius: chipR,
                                chipColor: chipColor,
                                alpha: alpha,
                                shadowOffsetY: 2.6 + lift * 0.16,
                                inlayAngleRad: 0
                            )
                        }

                    case .placedPush:
                        let moveT = max(0.0, min(1.0, rawF / 0.72))
                        let e = 1.0 - pow(1.0 - moveT, 2.3)
                        let startX = seatX + angleNorm * 24.0
                        let lift = sin(.pi * e) * 9.0
                        let curX = startX + (targetX - startX) * e
                        let curY = seatY + (targetY - seatY) * e - lift
                        let compressY: CGFloat = (rawF >= 0.70 && rawF <= 0.86)
                            ? (1.0 - 0.12 * sin(.pi * ((rawF - 0.70) / 0.16)))
                            : 1.0
                        let alpha = 1.0 - max(0.0, min(1.0, (rawF - 0.86) / 0.14))
                        if rawF >= 0.68 && rawF <= 0.94 {
                            let rP = max(0.0, min(1.0, (rawF - 0.68) / 0.26))
                            let rr = chipR + rP * 16.0
                            let rRect = CGRect(x: targetX - rr, y: targetY + 3.0 - rr, width: rr * 2, height: rr * 2)
                            context.stroke(
                                Path(ellipseIn: rRect),
                                with: .color(PokerColors.gold.opacity(Double((1.0 - rP) * 0.28))),
                                lineWidth: 1.6
                            )
                        }
                        let count = isAllIn ? 4 : 3
                        for i in stride(from: count - 1, through: 0, by: -1) {
                            let yOff = CGFloat(i) * 3.0 * compressY
                            drawCasinoChip(
                                in: &context,
                                center: CGPoint(x: curX, y: curY + yOff),
                                radius: chipR,
                                chipColor: chipColor,
                                alpha: alpha,
                                shadowOffsetY: 2.6 + lift * 0.20,
                                inlayAngleRad: angleNorm * 0.45,
                                scaleY: compressY
                            )
                        }

                    case .arcedToss:
                        let count = isAllIn ? 4 : 3
                        let ctrlX = (seatX + targetX) * 0.5 + angleNorm * (38.0 + 24.0 * intensity)
                        let ctrlY = (seatY + targetY) * 0.5 - 10.0
                        let peakLoft = 34.0 + 10.0 * intensity
                        let airEnd: CGFloat = 0.66
                        let b1End: CGFloat = 0.80
                        let b2End: CGFloat = 0.88
                        for i in stride(from: count - 1, through: 0, by: -1) {
                            let delay = CGFloat(i) * 0.05
                            let tChip = max(0.0, min(1.0, (rawF - delay) / (1.0 - delay)))
                            if tChip <= 0 { continue }
                            let horizT: CGFloat = tChip <= airEnd ? (1.0 - pow(1.0 - tChip / airEnd, 2.0)) : 1.0
                            let lift: CGFloat
                            if tChip <= airEnd {
                                lift = sin(.pi * max(0.0, min(1.0, tChip / airEnd))) * peakLoft
                            } else if tChip <= b1End {
                                let b = max(0.0, min(1.0, (tChip - airEnd) / (b1End - airEnd)))
                                lift = sin(.pi * b) * 9.5
                            } else if tChip <= b2End {
                                let b = max(0.0, min(1.0, (tChip - b1End) / (b2End - b1End)))
                                lift = sin(.pi * b) * 3.0
                            } else {
                                lift = 0
                            }
                            let groundX = quadBezier(seatX, ctrlX, targetX, horizT)
                            let groundY = quadBezier(seatY, ctrlY, targetY, horizT) + CGFloat(i) * 2.2
                            let alpha = 1.0 - max(0.0, min(1.0, (tChip - 0.88) / 0.12))
                            if i == 0 && tChip >= 0.05 && tChip <= 0.72 {
                                let trailAlpha = 0.26 * (1.0 - max(0.0, min(1.0, (tChip - 0.45) / 0.27)))
                                let tStart = max(0.0, tChip - 0.24)
                                let pts: [CGPoint] = (0...5).map { step in
                                    let ts = tStart + (tChip - tStart) * (CGFloat(step) / 5.0)
                                    let hs: CGFloat = ts <= airEnd ? (1.0 - pow(1.0 - ts / airEnd, 2.0)) : 1.0
                                    let ls: CGFloat = ts <= airEnd ? (sin(.pi * max(0.0, min(1.0, ts / airEnd))) * peakLoft) : 0.0
                                    return CGPoint(
                                        x: quadBezier(seatX, ctrlX, targetX, hs),
                                        y: quadBezier(seatY, ctrlY, targetY, hs) - ls
                                    )
                                }
                                drawChipTrailRibbon(in: &context, points: pts, color: Color(hex: 0xF6E7C1), maxWidth: 5.5, alpha: trailAlpha)
                            }
                            let spin = horizT * (angleNorm >= 0 ? 1.0 : -1.0) * (2.2 + CGFloat(i) * 0.45)
                            drawCasinoChip(
                                in: &context,
                                center: CGPoint(x: groundX, y: groundY - lift),
                                radius: chipR,
                                chipColor: chipColor,
                                alpha: alpha,
                                shadowOffsetY: 2.6 + lift * 0.34,
                                inlayAngleRad: spin
                            )
                        }
                        if !isAllIn && rawF >= 0.62 && rawF <= 0.90 {
                            let rP = max(0.0, min(1.0, (rawF - 0.62) / 0.28))
                            let rr = 9.0 + rP * 18.0
                            let rRect = CGRect(x: targetX - rr, y: targetY - rr, width: rr * 2, height: rr * 2)
                            context.stroke(
                                Path(ellipseIn: rRect),
                                with: .color(PokerColors.gold.opacity(Double((1.0 - rP) * 0.26))),
                                lineWidth: 1.5
                            )
                        }

                    case .chipSplash:
                        let count = isAllIn ? 6 : 5
                        let clusterCx = targetX + angleNorm * 22.0
                        let clusterCy = targetY
                        let dir: CGFloat = angleNorm >= 0 ? 1.0 : -1.0
                        let airEnd: CGFloat = 0.58
                        let bounce1End: CGFloat = 0.74
                        let bounce2End: CGFloat = 0.84
                        for i in stride(from: count - 1, through: 0, by: -1) {
                            let delay = CGFloat(i) * 0.045
                            let tChip = max(0.0, min(1.0, (rawF - delay) / (1.0 - delay)))
                            if tChip <= 0 { continue }
                            let offset = splashScatterOffsets[i % splashScatterOffsets.count]
                            let landX = clusterCx + offset.0 * 26.0
                            let landY = clusterCy + offset.1 * 14.0
                            let skidSign: CGFloat = angleNorm == 0 ? (i % 2 == 0 ? 0.7 : -0.7) : dir
                            let skidDist = (8.0 + CGFloat(i % 3) * 2.5) * skidSign
                            let ctrlX = (seatX + landX) * 0.5 + angleNorm * (36.0 + 22.0 * intensity + CGFloat(i) * 5.0)
                            let ctrlY = (seatY + landY) * 0.5 - (12.0 + CGFloat(i % 3) * 4.0)
                            let chipPeak = 28.0 + CGFloat(i % 4) * 5.5
                            let posX: CGFloat
                            let posY: CGFloat
                            let lift: CGFloat
                            if tChip <= airEnd {
                                let u = max(0.0, min(1.0, tChip / airEnd))
                                let eu = 1.0 - pow(1.0 - u, 1.85)
                                posX = quadBezier(seatX, ctrlX, landX, eu)
                                posY = quadBezier(seatY, ctrlY, landY, eu)
                                lift = sin(.pi * u) * chipPeak
                            } else {
                                let s = max(0.0, min(1.0, (tChip - airEnd) / (bounce2End - airEnd)))
                                let skidEase = 1.0 - pow(1.0 - s, 2.4)
                                posX = landX + skidDist * skidEase
                                posY = landY - 2.5 * skidEase
                                if tChip <= bounce1End {
                                    let b1 = max(0.0, min(1.0, (tChip - airEnd) / (bounce1End - airEnd)))
                                    lift = sin(.pi * b1) * (9.0 + CGFloat(i % 3) * 1.6)
                                } else if tChip <= bounce2End {
                                    let b2 = max(0.0, min(1.0, (tChip - bounce1End) / (bounce2End - bounce1End)))
                                    lift = sin(.pi * b2) * 3.0
                                } else {
                                    lift = 0
                                }
                            }
                            if i < 3 && tChip >= 0.04 && tChip <= 0.64 {
                                let trailAlpha = 0.24 * (1.0 - max(0.0, min(1.0, (tChip - 0.36) / 0.28)))
                                let tStart = max(0.0, tChip - 0.22)
                                let pts: [CGPoint] = (0...4).map { step in
                                    let ts = min(airEnd, tStart + (tChip - tStart) * (CGFloat(step) / 4.0))
                                    let us = max(0.0, min(1.0, ts / airEnd))
                                    let eus = 1.0 - pow(1.0 - us, 1.85)
                                    let ls = sin(.pi * us) * chipPeak
                                    return CGPoint(
                                        x: quadBezier(seatX, ctrlX, landX, eus),
                                        y: quadBezier(seatY, ctrlY, landY, eus) - ls
                                    )
                                }
                                drawChipTrailRibbon(in: &context, points: pts, color: Color(hex: 0xF6E7C1), maxWidth: 4.5, alpha: trailAlpha)
                            }
                            let alpha = 1.0 - max(0.0, min(1.0, (tChip - 0.88) / 0.12))
                            let spin = tChip * dir * (3.4 + CGFloat(i) * 0.65)
                            drawCasinoChip(
                                in: &context,
                                center: CGPoint(x: posX, y: posY - lift),
                                radius: chipR,
                                chipColor: chipColor,
                                alpha: alpha,
                                shadowOffsetY: 2.6 + lift * 0.34,
                                inlayAngleRad: spin
                            )
                        }
                        if !isAllIn && rawF >= 0.54 && rawF <= 0.88 {
                            let rP = max(0.0, min(1.0, (rawF - 0.54) / 0.34))
                            let rr = 10.0 + rP * 24.0
                            let rRect = CGRect(x: clusterCx - rr, y: clusterCy - rr, width: rr * 2, height: rr * 2)
                            context.stroke(
                                Path(ellipseIn: rRect),
                                with: .color(PokerColors.gold.opacity(Double((1.0 - rP) * 0.34))),
                                lineWidth: 1.8
                            )
                        }
                    }

                    if isAllIn && rawF > 0.52 {
                        let shockP = max(0.0, min(1.0, (rawF - 0.52) / 0.48))
                        let shockR = 14.0 + shockP * 48.0
                        let shockRect = CGRect(
                            x: targetX - shockR,
                            y: targetY - shockR,
                            width: shockR * 2,
                            height: shockR * 2
                        )
                        context.stroke(
                            Path(ellipseIn: shockRect),
                            with: .color(PokerColors.gold.opacity(Double((1.0 - shockP) * 0.9))),
                            lineWidth: 3.0
                        )
                    }

                case let .cardMuck(_, kinematics):
                    let effKin = reduceMotion ? FoldGestureKinematics.buttonTap() : kinematics
                    let muckX = cx
                    let muckY = cy + 10.0
                    let rawF = CGFloat(rawP)
                    let intensity = CGFloat(effKin.intensity)
                    let angleNorm = CGFloat(effKin.angleNorm)

                    switch effKin.style {
                    case .buttonTap:
                        let e = 1.0 - pow(1.0 - rawF, 3.0)
                        let curX = seatX + (muckX - seatX) * e
                        let curY = seatY + (muckY - seatY) * e
                        let cardAlpha = Double(1.0 - max(0.0, min(1.0, (rawF - 0.72) / 0.28)))
                        let scale = max(0.68, min(1.0, 1.0 - 0.32 * e))
                        let cw = 18.0 * scale
                        let ch = 26.0 * scale
                        let spreadMag = 5.0 - 3.0 * e
                        for idx in 0...1 {
                            let spread: CGFloat = idx == 0 ? -spreadMag : spreadMag
                            let rotDeg = Double(idx == 0 ? (-8.0 - 14.0 * e) : (8.0 + 10.0 * e))
                            var ctx = context
                            ctx.translateBy(x: curX + spread, y: curY)
                            ctx.rotate(by: .degrees(rotDeg))
                            let rect = CGRect(x: -cw / 2.0, y: -ch / 2.0, width: cw, height: ch)
                            let shadowRect = CGRect(x: -cw / 2.0, y: -ch / 2.0 + 2.0, width: cw, height: ch)
                            ctx.fill(Path(roundedRect: shadowRect, cornerRadius: 3.0), with: .color(Color.black.opacity(cardAlpha * 0.20)))
                            let rr = Path(roundedRect: rect, cornerRadius: 3.0)
                            ctx.fill(rr, with: .color(Color(hex: 0x122645).opacity(cardAlpha)))
                            ctx.stroke(rr, with: .color(PokerColors.gold.opacity(cardAlpha)), lineWidth: 1.2)
                        }

                    case .gentleSlide:
                        let e = 1.0 - pow(1.0 - rawF, 2.6)
                        let ctrlX = (seatX + muckX) * 0.5 + angleNorm * 26.0
                        let ctrlY = (seatY + muckY) * 0.5 - 4.0
                        let curX = quadBezier(seatX, ctrlX, muckX, e)
                        let curY = quadBezier(seatY, ctrlY, muckY, e)
                        let cardAlpha = Double(1.0 - max(0.0, min(1.0, (rawF - 0.65) / 0.35)))
                        let scale = max(0.66, min(1.0, 1.0 - 0.34 * e))
                        let cw = 18.0 * scale
                        let ch = 26.0 * scale
                        for idx in 0...1 {
                            let spread: CGFloat = idx == 0 ? -5.5 : 5.5
                            let rotDeg = Double((idx == 0 ? -12.0 : 12.0) + e * (angleNorm * 32.0 + (idx == 0 ? -14.0 : 14.0)))
                            var ctx = context
                            ctx.translateBy(x: curX + spread, y: curY)
                            ctx.rotate(by: .degrees(rotDeg))
                            let rect = CGRect(x: -cw / 2.0, y: -ch / 2.0, width: cw, height: ch)
                            let shadowRect = CGRect(x: -cw / 2.0, y: -ch / 2.0 + 2.5, width: cw, height: ch)
                            ctx.fill(Path(roundedRect: shadowRect, cornerRadius: 3.0), with: .color(Color.black.opacity(cardAlpha * 0.22)))
                            let rr = Path(roundedRect: rect, cornerRadius: 3.0)
                            ctx.fill(rr, with: .color(Color(hex: 0x122645).opacity(cardAlpha)))
                            ctx.stroke(rr, with: .color(PokerColors.gold.opacity(cardAlpha)), lineWidth: 1.2)
                        }

                    case .angledFlick, .powerWhip:
                        let isWhip = effKin.style == .powerWhip
                        let lag: CGFloat = isWhip ? 0.085 : 0.06
                        let power: CGFloat = isWhip ? 3.8 : 3.1
                        let endX = muckX + angleNorm * (isWhip ? 20.0 : 8.0) * intensity
                        let endY = muckY
                        let ctrlX = (seatX + endX) * 0.5 + angleNorm * (40.0 + 30.0 * intensity)
                        let ctrlY = (seatY + endY) * 0.5 - (10.0 + 8.0 * intensity)
                        let dir: CGFloat = angleNorm >= 0 ? 1.0 : -1.0
                        let baseSpin: CGFloat = isWhip ? (225.0 + 80.0 * intensity) : (125.0 + 65.0 * intensity)
                        for idx in 0...1 {
                            let tCard = max(0.0, min(1.0, (rawF - CGFloat(idx) * lag) / (1.0 - lag)))
                            let e = 1.0 - pow(1.0 - tCard, power)
                            let bloom = sin(.pi * tCard) * (9.0 + 9.0 * intensity)
                            let spread: CGFloat = (idx == 0 ? -1.0 : 1.0) * (5.0 + bloom)
                            let curX = quadBezier(seatX, ctrlX, endX, e) + spread
                            let curY = quadBezier(seatY, ctrlY, endY, e)
                            let cardAlpha = Double(1.0 - max(0.0, min(1.0, (tCard - 0.62) / 0.38)))
                            let scale = max(0.62, min(1.0, 1.0 - 0.36 * e))
                            let cw = 18.0 * scale
                            let ch = 26.0 * scale
                            let spinDelta: CGFloat = idx == 0 ? -16.0 : 22.0
                            let rotDeg = Double((idx == 0 ? -12.0 : 12.0) + e * (dir * baseSpin + spinDelta))
                            let shadowDrop = 1.5 + (1.0 - tCard) * 4.0

                            if isWhip && tCard >= 0.08 && tCard <= 0.44 {
                                let ghostE = 1.0 - pow(1.0 - max(0.0, tCard - 0.07), power)
                                let ghostX = quadBezier(seatX, ctrlX, endX, ghostE) + spread * 0.85
                                let ghostY = quadBezier(seatY, ctrlY, endY, ghostE)
                                var gCtx = context
                                gCtx.translateBy(x: ghostX, y: ghostY)
                                gCtx.rotate(by: .degrees(rotDeg * 0.85))
                                let gRect = CGRect(x: -cw / 2.0, y: -ch / 2.0, width: cw, height: ch)
                                gCtx.fill(
                                    Path(roundedRect: gRect, cornerRadius: 3.0),
                                    with: .color(Color(hex: 0x122645).opacity(cardAlpha * 0.14))
                                )
                            }

                            var ctx = context
                            ctx.translateBy(x: curX, y: curY)
                            ctx.rotate(by: .degrees(rotDeg))
                            let shadowRect = CGRect(x: -cw / 2.0, y: -ch / 2.0 + shadowDrop, width: cw, height: ch)
                            ctx.fill(Path(roundedRect: shadowRect, cornerRadius: 3.0), with: .color(Color.black.opacity(cardAlpha * 0.24)))
                            let rect = CGRect(x: -cw / 2.0, y: -ch / 2.0, width: cw, height: ch)
                            let rr = Path(roundedRect: rect, cornerRadius: 3.0)
                            ctx.fill(rr, with: .color(Color(hex: 0x122645).opacity(cardAlpha)))
                            ctx.stroke(rr, with: .color(PokerColors.gold.opacity(cardAlpha)), lineWidth: 1.2)
                        }
                    }

                case .potSweep:
                    let potX = cx
                    let potY = cy - 34.0
                    for i in 0..<4 {
                        let delayFrac = Double(i) * 0.08
                        let cp = max(0.0, min(1.0, (p - delayFrac) / (1.0 - delayFrac)))
                        if cp <= 0 { continue }
                        let arc = sin(.pi * cp) * (14.0 + Double(i) * 4.0)
                        let x = potX + (seatX - potX) * cp + (Double(i) - 1.5) * 4.0 * (1.0 - cp)
                        let y = potY + (seatY - potY) * cp - arc
                        let a = 1.0 - max(0.0, min(1.0, (cp - 0.82) / 0.18))
                        drawCasinoChip(
                            in: &context,
                            center: CGPoint(x: x, y: y),
                            radius: 7.5,
                            chipColor: Color(hex: 0xD99B26),
                            alpha: CGFloat(a),
                            shadowOffsetY: CGFloat(arc * 0.35 + 2.0),
                            inlayAngleRad: CGFloat(cp * 4.0 + Double(i) * 0.8)
                        )
                    }
                }
            }
            .onChange(of: rawP) { _, newVal in
                if newVal >= 1.0 && !didComplete {
                    didComplete = true
                    onFinished()
                }
            }
        }
        .onAppear {
            startDate = Date()
            didComplete = false
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64((effect.kind.durationSeconds + 0.05) * 1_000_000_000))
                if !didComplete {
                    didComplete = true
                    onFinished()
                }
            }
        }
    }

    private func fastOutSlowIn(_ t: Double) -> Double {
        let clamped = max(0.0, min(1.0, t))
        // Smooth cubic approximation of FastOutSlowInEasing
        return clamped * clamped * (3.0 - 2.0 * clamped)
    }
}

import ClubPokerCore
import SwiftUI
import UIKit

enum FeltEffectKind: Equatable, Sendable {
    case checkKnock(seatIdx: Int)
    case chipFlight(seatIdx: Int, isAllIn: Bool, chipColor: Color = Color(hex: 0x1E6BB8), kinematics: ChipGestureKinematics = .defaultSubtle(), chipTrain: [BetLaunchChipItem] = [])
    case cardMuck(seatIdx: Int, kinematics: FoldGestureKinematics = .defaultSubtle)
    case potSweep(toSeatIdx: Int, chipColor: Color = Color(hex: 0xD99B26))

    var targetSeatIdx: Int {
        switch self {
        case let .checkKnock(seatIdx): return seatIdx
        case let .chipFlight(seatIdx, _, _, _, _): return seatIdx
        case let .cardMuck(seatIdx, _): return seatIdx
        case let .potSweep(toSeatIdx, _): return toSeatIdx
        }
    }

    var durationSeconds: Double {
        switch self {
        case .checkKnock: return 0.44
        case let .chipFlight(_, _, _, kinematics, chipTrain):
            return Double(computeChipTrainTiming(chipCount: max(1, chipTrain.count), baseSingleFlightMs: 260, intensity: kinematics.intensity).totalDurationMs) / 1000.0
        case let .cardMuck(_, kinematics): return Double(kinematics.feltDurationMs) / 1000.0
        case .potSweep: return 0.50
        }
    }
}

private func quadBezier(_ p0: CGFloat, _ p1: CGFloat, _ p2: CGFloat, _ t: CGFloat) -> CGFloat {
    let inv = 1.0 - t
    return inv * inv * p0 + 2.0 * inv * t * p1 + t * t * p2
}

func drawCasinoChipDisc(
    in context: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    chipColor: Color,
    alpha: CGFloat = 1.0,
    inlayAngleRad: CGFloat = 0.0,
    scaleY: CGFloat = 1.0,
    innerRadiusRatio: CGFloat = 0.56,
    medallionColors: [Color]? = nil,
    isHighlighted: Bool = false
) {
    guard alpha > 0.005 else { return }
    let r = radius
    let ry = r * scaleY
    let chipRect = CGRect(x: center.x - r, y: center.y - ry, width: r * 2.0, height: ry * 2.0)
    context.fill(Path(ellipseIn: chipRect), with: .color(chipColor.opacity(Double(alpha))))
    let tickInner = r * (innerRadiusRatio + 0.04)
    let tickOuter = r * 0.94
    let tickStroke = max(1.15, r * 0.17)
    let tickColor = Color(hex: 0xFAF0D4).opacity(Double(alpha) * (isHighlighted ? 0.95 : 0.90))
    for k in 0..<6 {
        let a = inlayAngleRad + CGFloat(k) * (.pi / 3.0)
        let ca = cos(a)
        let sa = sin(a)
        var tick = Path()
        tick.move(to: CGPoint(x: center.x + ca * tickInner, y: center.y + sa * tickInner * scaleY))
        tick.addLine(to: CGPoint(x: center.x + ca * tickOuter, y: center.y + sa * tickOuter * scaleY))
        context.stroke(tick, with: .color(tickColor), style: StrokeStyle(lineWidth: tickStroke, lineCap: .butt))
    }
    let innerR = r * innerRadiusRatio
    let innerRy = ry * innerRadiusRatio
    let innerRect = CGRect(x: center.x - innerR, y: center.y - innerRy, width: innerR * 2.0, height: innerRy * 2.0)
    if let medallionColors, medallionColors.count >= 2 {
        context.fill(
            Path(ellipseIn: innerRect),
            with: .radialGradient(
                Gradient(colors: medallionColors.map { $0.opacity(Double(alpha)) }),
                center: CGPoint(x: center.x, y: center.y - innerRy * 0.14),
                startRadius: 0,
                endRadius: max(innerR, innerRy) * 1.1
            )
        )
    } else {
        context.fill(Path(ellipseIn: innerRect), with: .color(Color.black.opacity(Double(alpha) * 0.40)))
    }
    let innerStrokeWidth: CGFloat = isHighlighted
        ? max(1.8, r * 0.048)
        : min(1.8, max(0.75, r * 0.085))
    context.stroke(
        Path(ellipseIn: innerRect),
        with: .color(isHighlighted ? Color(hex: 0xFFE599).opacity(Double(alpha)) : PokerColors.gold.opacity(Double(alpha) * 0.80)),
        lineWidth: innerStrokeWidth
    )
    if isHighlighted {
        let glowInset: CGFloat = 2.5
        let glowRx = max(0.5, r - glowInset)
        let glowRy = max(0.5, ry - glowInset * scaleY)
        let glowRect = CGRect(x: center.x - glowRx, y: center.y - glowRy, width: glowRx * 2.0, height: glowRy * 2.0)
        context.stroke(
            Path(ellipseIn: glowRect),
            with: .color(PokerColors.gold.opacity(Double(alpha) * 0.42)),
            lineWidth: 5.0
        )
    }
    let rimWidth: CGFloat = isHighlighted
        ? max(2.8, r * 0.06)
        : min(2.6, max(0.95, r * 0.105))
    let outerRx = max(0.5, r - rimWidth / 2.0)
    let outerRy = max(0.5, ry - rimWidth / 2.0)
    let outerRect = CGRect(x: center.x - outerRx, y: center.y - outerRy, width: outerRx * 2.0, height: outerRy * 2.0)
    context.stroke(
        Path(ellipseIn: outerRect),
        with: .color(isHighlighted ? Color(hex: 0xFFE599).opacity(Double(alpha)) : PokerColors.gold.opacity(Double(alpha) * 0.95)),
        lineWidth: rimWidth
    )
}

private func darkenChipClay(_ color: Color) -> Color {
    let ui = UIColor(color)
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
        return Color(red: Double(r * 0.58), green: Double(g * 0.58), blue: Double(b * 0.58), opacity: Double(a))
    }
    return color.opacity(0.85)
}

func draw3DCasinoChip(
    in context: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    chipColor: Color,
    edgeThickness: CGFloat,
    alpha: CGFloat = 1.0,
    inlayAngleRad: CGFloat = 0.0,
    scaleY: CGFloat = 0.54,
    denomLabel: String? = nil
) {
    guard alpha > 0.005 else { return }
    let r = radius
    let ry = r * scaleY
    let sideColor = darkenChipClay(chipColor).opacity(Double(alpha))

    // 1. Cylindrical 3D clay side wall (bottom curved ellipse + vertical side band)
    let bottomRect = CGRect(x: center.x - r, y: center.y - ry + edgeThickness, width: r * 2.0, height: ry * 2.0)
    context.fill(Path(ellipseIn: bottomRect), with: .color(sideColor))
    let sideBand = CGRect(x: center.x - r, y: center.y, width: r * 2.0, height: edgeThickness)
    context.fill(Path(sideBand), with: .color(sideColor))

    // 2. Three vertical warm-ivory clay edge stripes wrapping down the front cylinder wall
    let stripeColor = Color(hex: 0xFAF0D4).opacity(Double(alpha) * 0.86)
    let stripeW = max(1.4, r * 0.16)
    let stripeOffsets: [CGFloat] = [-0.62, 0.0, 0.62]
    for fx in stripeOffsets {
        let sx = center.x + r * fx
        let curveOffset = ry * sqrt(max(0.0, 1.0 - fx * fx))
        var stripe = Path()
        stripe.move(to: CGPoint(x: sx, y: center.y + curveOffset * 0.88))
        stripe.addLine(to: CGPoint(x: sx, y: center.y + edgeThickness + curveOffset * 0.88))
        context.stroke(stripe, with: .color(stripeColor), style: StrokeStyle(lineWidth: stripeW, lineCap: .butt))
    }

    // 3. Canonical top face disc
    drawCasinoChipDisc(
        in: &context,
        center: center,
        radius: r,
        chipColor: chipColor,
        alpha: alpha,
        inlayAngleRad: inlayAngleRad,
        scaleY: scaleY,
        innerRadiusRatio: 0.54
    )

    // 4. Subtle top-left directional highlight crescent for tactile clay depth
    var sheen = Path()
    sheen.addEllipse(in: CGRect(x: center.x - r * 0.86, y: center.y - ry * 0.86, width: r * 1.72, height: ry * 1.72))
    let trimmed = sheen.trimmedPath(from: 0.54, to: 0.85)
    context.stroke(
        trimmed,
        with: .color(Color.white.opacity(Double(alpha) * 0.14)),
        style: StrokeStyle(lineWidth: max(0.8, r * 0.08), lineCap: .round)
    )

    // 5. Crisp denomination value centered inside the top chip's dark medallion
    if let denomLabel, !denomLabel.isEmpty, r >= 10 {
        let fontFactor: CGFloat = denomLabel.count >= 4 ? 0.34 : (denomLabel.count == 3 ? 0.40 : 0.46)
        let text = Text(denomLabel)
            .font(.system(size: r * fontFactor, weight: .bold))
            .foregroundColor(Color(hex: 0xFAF0D4).opacity(Double(alpha) * 0.96))
        context.draw(context.resolve(text), at: center, anchor: .center)
    }
}

private func drawCasinoChip(
    in context: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    chipColor: Color,
    alpha: CGFloat,
    shadowOffsetY: CGFloat,
    inlayAngleRad: CGFloat,
    scaleY: CGFloat = 1.0,
    drawShadow: Bool = true
) {
    guard alpha > 0.005 else { return }
    let r = radius
    let ry = r * scaleY
    if drawShadow {
        let loftSoft = 1.0 - max(0.0, min(0.45, shadowOffsetY / 42.0))
        let shadowRect = CGRect(
            x: center.x - r * 0.96,
            y: center.y + shadowOffsetY - ry * 0.78,
            width: r * 1.92,
            height: ry * 1.56
        )
        context.fill(
            Path(ellipseIn: shadowRect),
            with: .color(Color.black.opacity(Double(alpha * 0.30 * loftSoft)))
        )
    }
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

                case let .chipFlight(_, isAllIn, chipColor, kinematics, chipTrain):
                    let effKin = reduceMotion ? ChipGestureKinematics.smoothSlide(isAllIn: isAllIn) : kinematics
                    let targetX = cx + (seatX - cx) * 0.42
                    let targetY = cy + (seatY - cy) * 0.46
                    let rawF = CGFloat(rawP)
                    let angleNorm = reduceMotion ? 0 : CGFloat(effKin.angleNorm)
                    let train = chipTrain.isEmpty ? [BetLaunchChipItem(chipColor: chipColor)] : chipTrain
                    let timing = computeChipTrainTiming(
                        chipCount: train.count,
                        baseSingleFlightMs: 260,
                        intensity: effKin.intensity
                    )
                    let ctrlX = (seatX + targetX) * 0.5 + angleNorm * 10.0
                    let ctrlY = (seatY + targetY) * 0.5 - 6.0
                    let dir: CGFloat = angleNorm >= 0 ? 1.0 : -1.0
                    let chipR: CGFloat = isAllIn ? 9.2 : 8.4

                    for i in stride(from: train.count - 1, through: 0, by: -1) {
                        let delay = timing.chipDelayFraction(index: i)
                        let t = max(0.0, min(1.0, (rawF - delay) / timing.flightSpanFraction))
                        if rawF < delay || t <= 0 || t >= 1 { continue }
                        let e = 1.0 - pow(1.0 - t, 2.3)
                        let px = quadBezier(seatX, ctrlX, targetX, e)
                        let py = quadBezier(seatY, ctrlY, targetY, e)
                        let lift: CGFloat = reduceMotion ? 0 : sin(.pi * e) * 3.5
                        let inAlpha = max(0.0, min(1.0, t / 0.10))
                        let outAlpha = 1.0 - max(0.0, min(1.0, (t - 0.80) / 0.20))
                        let alpha = min(inAlpha, outAlpha)
                        drawCasinoChip(
                            in: &context,
                            center: CGPoint(x: px, y: py - lift),
                            radius: chipR,
                            chipColor: train[i].chipColor,
                            alpha: alpha,
                            shadowOffsetY: 2.0 + lift * 0.22,
                            inlayAngleRad: e * dir * 0.30
                        )
                    }

                    if isAllIn && rawF > 0.60 {
                        let shockP = max(0.0, min(1.0, (rawF - 0.60) / 0.40))
                        let shockR = 12.0 + shockP * 38.0
                        let shockRect = CGRect(
                            x: targetX - shockR,
                            y: targetY - shockR,
                            width: shockR * 2,
                            height: shockR * 2
                        )
                        context.stroke(
                            Path(ellipseIn: shockRect),
                            with: .color(PokerColors.gold.opacity(Double((1.0 - shockP) * 0.72))),
                            lineWidth: 2.5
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

                case let .potSweep(_, chipColor):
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
                            radius: 8.0,
                            chipColor: chipColor,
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

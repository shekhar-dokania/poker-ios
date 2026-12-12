import ClubPokerCore
import SwiftUI

enum FeltEffectKind: Equatable, Sendable {
    case checkKnock(seatIdx: Int)
    case chipFlight(seatIdx: Int, isAllIn: Bool)
    case cardMuck(seatIdx: Int)
    case potSweep(toSeatIdx: Int)

    var targetSeatIdx: Int {
        switch self {
        case let .checkKnock(seatIdx): return seatIdx
        case let .chipFlight(seatIdx, _): return seatIdx
        case let .cardMuck(seatIdx): return seatIdx
        case let .potSweep(toSeatIdx): return toSeatIdx
        }
    }

    var durationSeconds: Double {
        switch self {
        case .checkKnock: return 0.44
        case let .chipFlight(_, isAllIn): return isAllIn ? 0.46 : 0.36
        case .cardMuck: return 0.38
        case .potSweep: return 0.50
        }
    }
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

                case let .chipFlight(_, isAllIn):
                    let targetX = cx + (seatX - cx) * 0.56
                    let targetY = cy + (seatY - cy) * 0.64
                    let arcLift = sin(.pi * p) * 24.0
                    let curX = seatX + (targetX - seatX) * p
                    let curY = seatY + (targetY - seatY) * p - arcLift

                    let chipColor = isAllIn ? PokerColors.crimsonFold : PokerColors.emeraldAction
                    let chipR: CGFloat = isAllIn ? 10.0 : 8.0
                    let alpha = 1.0 - max(0.0, min(1.0, (p - 0.8) / 0.2))
                    let count = isAllIn ? 3 : 2

                    for i in stride(from: count - 1, through: 0, by: -1) {
                        let yOff = CGFloat(i) * 2.5
                        let shadowR = chipR + 1.0
                        context.fill(
                            Path(ellipseIn: CGRect(
                                x: curX - shadowR,
                                y: curY + yOff + 2.0 - shadowR,
                                width: shadowR * 2,
                                height: shadowR * 2
                            )),
                            with: .color(Color.black.opacity(0.30 * alpha))
                        )
                        let chipRect = CGRect(
                            x: curX - chipR,
                            y: curY + yOff - chipR,
                            width: chipR * 2,
                            height: chipR * 2
                        )
                        context.fill(Path(ellipseIn: chipRect), with: .color(chipColor.opacity(alpha)))
                        context.stroke(
                            Path(ellipseIn: chipRect),
                            with: .color(PokerColors.gold.opacity(alpha)),
                            lineWidth: 1.6
                        )
                    }

                    if isAllIn && p > 0.55 {
                        let shockP = max(0.0, min(1.0, (p - 0.55) / 0.45))
                        let shockR = 12.0 + shockP * 44.0
                        let shockRect = CGRect(
                            x: targetX - shockR,
                            y: targetY - shockR,
                            width: shockR * 2,
                            height: shockR * 2
                        )
                        context.stroke(
                            Path(ellipseIn: shockRect),
                            with: .color(PokerColors.gold.opacity((1.0 - shockP) * 0.9)),
                            lineWidth: 3.0
                        )
                    }

                case .cardMuck:
                    let muckX = cx
                    let muckY = cy + 10.0
                    let curX = seatX + (muckX - seatX) * p
                    let curY = seatY + (muckY - seatY) * p
                    let cardAlpha = max(0.0, min(1.0, 1.0 - p * 0.95))
                    let scale = max(0.6, min(1.0, 1.0 - 0.35 * p))
                    let cw = 18.0 * scale
                    let ch = 26.0 * scale

                    for idx in 0...1 {
                        let spread: CGFloat = idx == 0 ? -6.0 : 6.0
                        let rotDeg = (idx == 0 ? -14.0 : 14.0) + p * (idx == 0 ? -135.0 : 155.0)
                        var ctx = context
                        ctx.translateBy(x: curX + spread, y: curY)
                        ctx.rotate(by: .degrees(rotDeg))
                        let rect = CGRect(x: -cw / 2.0, y: -ch / 2.0, width: cw, height: ch)
                        let rr = Path(roundedRect: rect, cornerRadius: 3.0)
                        ctx.fill(rr, with: .color(Color(hex: 0x122645).opacity(cardAlpha)))
                        ctx.stroke(rr, with: .color(PokerColors.gold.opacity(cardAlpha)), lineWidth: 1.2)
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
                        let r: CGFloat = 7.0
                        let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(PokerColors.gold.opacity(a)))
                        context.stroke(
                            Path(ellipseIn: rect),
                            with: .color(Color.white.opacity(a * 0.9)),
                            lineWidth: 1.3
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

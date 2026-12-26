import ClubPokerCore
import SwiftUI

// MARK: - Vector Suit Shapes (♣ ♦ ♥ ♠)

struct ClubSuitShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let r = w * 0.22
        var path = Path()
        path.addEllipse(in: CGRect(x: w * 0.50 - r, y: h * 0.29 - r, width: r * 2, height: r * 2))
        path.addEllipse(in: CGRect(x: w * 0.27 - r, y: h * 0.56 - r, width: r * 2, height: r * 2))
        path.addEllipse(in: CGRect(x: w * 0.73 - r, y: h * 0.56 - r, width: r * 2, height: r * 2))
        let centerR = w * 0.14
        path.addEllipse(in: CGRect(x: w * 0.50 - centerR, y: h * 0.50 - centerR, width: centerR * 2, height: centerR * 2))
        path.move(to: CGPoint(x: w * 0.44, y: h * 0.58))
        path.addLine(to: CGPoint(x: w * 0.56, y: h * 0.58))
        path.addLine(to: CGPoint(x: w * 0.65, y: h * 0.94))
        path.addLine(to: CGPoint(x: w * 0.35, y: h * 0.94))
        path.closeSubpath()
        return path
    }
}

struct DiamondSuitShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.05))
        path.addLine(to: CGPoint(x: w * 0.88, y: h * 0.50))
        path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.95))
        path.addLine(to: CGPoint(x: w * 0.12, y: h * 0.50))
        path.closeSubpath()
        return path
    }
}

struct HeartSuitShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.92))
        path.addCurve(
            to: CGPoint(x: w * 0.06, y: h * 0.30),
            control1: CGPoint(x: w * 0.16, y: h * 0.68),
            control2: CGPoint(x: w * 0.04, y: h * 0.46)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.42, y: h * 0.16),
            control1: CGPoint(x: w * 0.08, y: h * 0.11),
            control2: CGPoint(x: w * 0.28, y: h * 0.05)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.29),
            control1: CGPoint(x: w * 0.46, y: h * 0.20),
            control2: CGPoint(x: w * 0.49, y: h * 0.25)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.58, y: h * 0.16),
            control1: CGPoint(x: w * 0.51, y: h * 0.25),
            control2: CGPoint(x: w * 0.54, y: h * 0.20)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.94, y: h * 0.30),
            control1: CGPoint(x: w * 0.72, y: h * 0.05),
            control2: CGPoint(x: w * 0.92, y: h * 0.11)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.92),
            control1: CGPoint(x: w * 0.96, y: h * 0.46),
            control2: CGPoint(x: w * 0.84, y: h * 0.68)
        )
        path.closeSubpath()
        return path
    }
}

struct SpadeSuitShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.06))
        path.addCurve(
            to: CGPoint(x: w * 0.92, y: h * 0.64),
            control1: CGPoint(x: w * 0.84, y: h * 0.30),
            control2: CGPoint(x: w * 0.95, y: h * 0.48)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.56, y: h * 0.71),
            control1: CGPoint(x: w * 0.89, y: h * 0.79),
            control2: CGPoint(x: w * 0.70, y: h * 0.83)
        )
        path.addLine(to: CGPoint(x: w * 0.53, y: h * 0.68))
        path.addLine(to: CGPoint(x: w * 0.65, y: h * 0.94))
        path.addLine(to: CGPoint(x: w * 0.35, y: h * 0.94))
        path.addLine(to: CGPoint(x: w * 0.47, y: h * 0.68))
        path.addLine(to: CGPoint(x: w * 0.44, y: h * 0.71))
        path.addCurve(
            to: CGPoint(x: w * 0.08, y: h * 0.64),
            control1: CGPoint(x: w * 0.30, y: h * 0.83),
            control2: CGPoint(x: w * 0.11, y: h * 0.79)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.06),
            control1: CGPoint(x: w * 0.05, y: h * 0.48),
            control2: CGPoint(x: w * 0.16, y: h * 0.30)
        )
        path.closeSubpath()
        return path
    }
}

/// Vector-drawn poker suit symbol so suit color ALWAYS matches the rank color exactly
/// (never overridden by system color emoji glyphs).
/// `suitIndex`: `0 = Clubs`, `1 = Diamonds`, `2 = Hearts`, `3 = Spades`.
struct SuitIconView: View {
    let suitIndex: Int
    let color: Color
    let size: CGFloat

    var body: some View {
        Group {
            switch suitIndex {
            case 0:
                ClubSuitShape().fill(color)
            case 1:
                DiamondSuitShape().fill(color)
            case 2:
                HeartSuitShape().fill(color)
            default:
                SpadeSuitShape().fill(color)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Royal Navy & Champagne Gold Card Back

struct RoyalNavyCardBack: View {
    var cornerRadius: CGFloat = 8
    var compact: Bool = false

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let margin = compact ? 1.8 : 3.0
            let inset = margin + (compact ? 1.8 : 3.0)

            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(hex: 0xF5F0E4))

                RoundedRectangle(cornerRadius: max(2, cornerRadius - 2), style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x1F3E7A), Color(hex: 0x142A57), Color(hex: 0x0C1A3A)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .padding(margin)

                if w > inset * 2.2 && h > inset * 2.2 {
                    RoundedRectangle(cornerRadius: max(1.5, cornerRadius - 4), style: .continuous)
                        .strokeBorder(PokerColors.gold.opacity(0.75), lineWidth: compact ? 0.8 : 1.1)
                        .padding(inset)
                }

                let r = min(w, h) * 0.20
                ZStack {
                    DiamondOutlineShape()
                        .stroke(PokerColors.gold.opacity(0.85), lineWidth: compact ? 1.0 : 1.4)
                        .frame(width: r * 1.56, height: r * 2.0)

                    DiamondOutlineShape()
                        .fill(PokerColors.gold.opacity(0.78))
                        .frame(width: r * 0.88, height: r * 1.12)
                }

                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1.0)
            }
        }
    }
}

private struct DiamondOutlineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

// MARK: - PlayingCardView & AnimatedPlayingCardView

func cardForegroundColor(for card: PokerCard, fourColorDeck: Bool) -> Color {
    if fourColorDeck {
        switch card.suitIndex {
        case 0: return PokerColors.fourColorClubs
        case 1: return PokerColors.fourColorDiamonds
        case 2: return PokerColors.cardRed
        default: return PokerColors.cardBlack
        }
    } else {
        return card.isRed ? PokerColors.cardRed : PokerColors.cardBlack
    }
}

struct AnimatedPlayingCardView: View {
    let card: PokerCard?
    let animKey: String
    var width: CGFloat = 46
    var height: CGFloat = 66
    var dimmed: Bool = false
    var fourColorDeck: Bool = true
    var isWinningHighlight: Bool = false
    var delayMs: Int = 0
    var rotationDeg: Double = 0
    var dramaticFlip: Bool = false
    var flipDuration: Double = 0.46

    @State private var appeared = false
    @State private var flipProgress: Double = 0

    var body: some View {
        let content: AnyView = {
            if dramaticFlip, let card {
                let p = flipProgress
                let rotY = (1.0 - p) * 180.0
                let showFront = rotY <= 90.0
                let pop = 1.0 + 0.08 * sin(p * .pi)
                return AnyView(
                    PlayingCardView(
                        card: showFront ? card : nil,
                        width: width,
                        height: height,
                        dimmed: dimmed,
                        fourColorDeck: fourColorDeck,
                        isWinningHighlight: isWinningHighlight
                    )
                    .rotation3DEffect(
                        .degrees(showFront ? rotY : rotY - 180.0),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.45
                    )
                    .scaleEffect(pop)
                    .rotationEffect(.degrees(rotationDeg * p))
                )
            } else {
                return AnyView(
                    PlayingCardView(
                        card: card,
                        width: width,
                        height: height,
                        dimmed: dimmed,
                        fourColorDeck: fourColorDeck,
                        isWinningHighlight: isWinningHighlight
                    )
                    .scaleEffect(appeared ? 1.0 : 0.78)
                    .opacity(appeared ? 1.0 : 0.0)
                    .offset(y: appeared ? 0 : -14)
                    .rotationEffect(.degrees(appeared ? rotationDeg : 0))
                )
            }
        }()

        content
            .onAppear {
                triggerAnimation(reset: false)
            }
            .onChange(of: animKey) { _, _ in
                triggerAnimation(reset: true)
            }
            .onChange(of: dramaticFlip) { _, _ in
                // The render mode switched for a card that is already on the felt
                // (e.g. all-in runout ended at showdown, or a runout began after the
                // flop was dealt). Settle both animation states to "fully shown" so
                // the card never becomes invisible or flips back face-down.
                settleShown()
            }
    }

    private func settleShown() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            appeared = true
            flipProgress = 1.0
        }
    }

    private func triggerAnimation(reset: Bool) {
        let delay = Double(max(0, delayMs)) / 1000.0
        if dramaticFlip && card != nil {
            if reset || flipProgress > 0 {
                flipProgress = 0
            }
            // Keep the non-dramatic path's state in sync so a later switch to
            // dramaticFlip == false still renders the card.
            appeared = true
            withAnimation(.easeInOut(duration: flipDuration).delay(delay)) {
                flipProgress = 1.0
            }
        } else {
            if reset {
                appeared = false
            } else if appeared {
                return
            }
            flipProgress = 1.0
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72).delay(delay)) {
                appeared = true
            }
        }
    }
}

/// Pulsing face-down community card slot used while players are sweating the next turn or river card.
struct SweatCardBackSlotView: View {
    let width: CGFloat
    let height: CGFloat
    let isRiver: Bool

    @State private var pulsing = false

    var body: some View {
        let glowColor = pulsing
            ? (isRiver ? Color(hex: 0xE5534B) : Color(hex: 0xFFE599))
            : PokerColors.gold
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        PlayingCardView(card: nil, width: width, height: height)
            .overlay(
                shape.strokeBorder(glowColor, lineWidth: 1.8)
            )
            .shadow(color: glowColor.opacity(0.75), radius: isRiver ? 9 : 6, x: 0, y: 0)
            .scaleEffect(pulsing ? 1.05 : 1.0)
            .onAppear {
                withAnimation(
                    .easeInOut(duration: isRiver ? 0.58 : 0.76)
                        .repeatForever(autoreverses: true)
                ) {
                    pulsing = true
                }
            }
    }
}

struct ProPlayingCardFaceView: View {
    let card: PokerCard
    let width: CGFloat
    let height: CGFloat
    var dimmed: Bool = false
    var fourColorDeck: Bool = true
    var cornerRadius: CGFloat = 8

    var body: some View {
        let metrics = computeProCardFaceMetrics(
            width: width,
            height: height,
            isTen: card.rankText == "10"
        )
        let fg = cardForegroundColor(for: card, fourColorDeck: fourColorDeck)
        let bgColors: [Color] = dimmed
            ? [Color(hex: 0xD6D9DD), Color(hex: 0xC3C7CC)]
            : [Color.white, Color(hex: 0xFAFBFD), Color(hex: 0xF1F3F6)]
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            shape.fill(
                LinearGradient(
                    colors: bgColors,
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            if !dimmed {
                VStack {
                    Rectangle()
                        .fill(Color.white.opacity(0.65))
                        .frame(height: 0.75)
                        .padding(.horizontal, cornerRadius * 0.5)
                    Spacer(minLength: 0)
                }
            }

            if metrics.isMiniCentered {
                VStack(spacing: metrics.indexGapDp) {
                    Text(card.rankText)
                        .font(.system(size: metrics.rankFontSp, weight: .heavy))
                        .tracking(metrics.rankFontSp * metrics.rankLetterSpacingEm)
                        .foregroundStyle(fg)
                        .lineLimit(1)
                        .fixedSize()
                    SuitIconView(suitIndex: card.suitIndex, color: fg, size: metrics.suitSizeDp)
                }
                .padding(.horizontal, metrics.padHorizontalDp)
                .padding(.vertical, metrics.padVerticalDp)
            } else {
                let cornerIndex = VStack(alignment: .center, spacing: metrics.indexGapDp) {
                    Text(card.rankText)
                        .font(.system(size: metrics.rankFontSp, weight: .heavy))
                        .tracking(metrics.rankFontSp * metrics.rankLetterSpacingEm)
                        .foregroundStyle(fg)
                        .lineLimit(1)
                        .fixedSize()
                    SuitIconView(suitIndex: card.suitIndex, color: fg, size: metrics.suitSizeDp)
                }
                .frame(minWidth: metrics.indexColumnWidthDp)

                // Option 3: Uniform 3-suit layout with upright bottom-right corner index
                cornerIndex
                    .padding(.leading, metrics.padHorizontalDp)
                    .padding(.top, metrics.padVerticalDp)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if metrics.showCenterSuit {
                    SuitIconView(suitIndex: card.suitIndex, color: fg, size: metrics.suitSizeDp)
                }

                cornerIndex
                    .padding(.trailing, metrics.padHorizontalDp)
                    .padding(.bottom, metrics.padVerticalDp)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                Color.black.opacity(dimmed ? 0.20 : 0.13),
                lineWidth: 1.0
            )
        )
    }
}

struct PlayingCardView: View {
    let card: PokerCard?
    var width: CGFloat = 46
    var height: CGFloat = 66
    var dimmed: Bool = false
    var fourColorDeck: Bool = true
    var isWinningHighlight: Bool = false

    var body: some View {
        let cornerRadius = computeProCardFaceMetrics(
            width: width,
            height: height,
            isTen: card?.rankText == "10"
        ).cornerRadiusDp

        if let card {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ProPlayingCardFaceView(
                card: card,
                width: width,
                height: height,
                dimmed: dimmed,
                fourColorDeck: fourColorDeck,
                cornerRadius: cornerRadius
            )
            .overlay(
                shape.strokeBorder(
                    isWinningHighlight ? PokerColors.gold : Color.clear,
                    lineWidth: isWinningHighlight ? 2.0 : 0
                )
            )
            .shadow(
                color: isWinningHighlight ? PokerColors.gold.opacity(0.60) : Color.black.opacity(dimmed ? 0.18 : 0.35),
                radius: isWinningHighlight ? 6 : (dimmed ? 2 : 4),
                x: 0,
                y: 2
            )
        } else {
            RoyalNavyCardBack(cornerRadius: cornerRadius, compact: width < 34)
                .frame(width: width, height: height)
                .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 2)
        }
    }
}

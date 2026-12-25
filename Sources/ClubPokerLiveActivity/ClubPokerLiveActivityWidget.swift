import ActivityKit
import SwiftUI
import WidgetKit

@main
struct ClubPokerLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        PokerTurnLiveActivityWidget()
    }
}

private enum LiveActivityPalette {
    static let bgDeep = Color(red: 7.0 / 255.0, green: 19.0 / 255.0, blue: 16.0 / 255.0)
    static let surface = Color(red: 14.0 / 255.0, green: 33.0 / 255.0, blue: 27.0 / 255.0)
    static let gold = Color(red: 217.0 / 255.0, green: 178.0 / 255.0, blue: 95.0 / 255.0)
    static let emerald = Color(red: 22.0 / 255.0, green: 122.0 / 255.0, blue: 82.0 / 255.0)
    static let signalGood = Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0)
    static let textPrimary = Color(red: 243.0 / 255.0, green: 248.0 / 255.0, blue: 245.0 / 255.0)
    static let textMuted = Color(red: 155.0 / 255.0, green: 184.0 / 255.0, blue: 172.0 / 255.0)
    static let suitRed = Color(red: 208.0 / 255.0, green: 42.0 / 255.0, blue: 52.0 / 255.0)
    static let suitBlue = Color(red: 29.0 / 255.0, green: 109.0 / 255.0, blue: 216.0 / 255.0)
    static let suitGreen = Color(red: 22.0 / 255.0, green: 130.0 / 255.0, blue: 76.0 / 255.0)
    static let suitBlack = Color(red: 20.0 / 255.0, green: 24.0 / 255.0, blue: 28.0 / 255.0)
}

private struct ParsedLiveCard {
    let rank: String
    let symbol: String
    let color: Color
}

private func parseLiveCard(_ code: String, fourColorDeck: Bool) -> ParsedLiveCard? {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count == 2 else { return nil }
    let chars = Array(trimmed)
    let rawRank = chars[0].uppercased()
    let rank = rawRank == "T" ? "10" : rawRank
    let suit = chars[1].lowercased()
    switch suit {
    case "s":
        return ParsedLiveCard(rank: rank, symbol: "♠", color: LiveActivityPalette.suitBlack)
    case "h":
        return ParsedLiveCard(rank: rank, symbol: "♥", color: LiveActivityPalette.suitRed)
    case "d":
        return ParsedLiveCard(
            rank: rank,
            symbol: "♦",
            color: fourColorDeck ? LiveActivityPalette.suitBlue : LiveActivityPalette.suitRed
        )
    case "c":
        return ParsedLiveCard(
            rank: rank,
            symbol: "♣",
            color: fourColorDeck ? LiveActivityPalette.suitGreen : LiveActivityPalette.suitBlack
        )
    default:
        return nil
    }
}

private func formatCompactChips(_ value: Int64) -> String {
    let absVal = abs(value)
    if absVal >= 1_000_000 {
        let millions = Double(value) / 1_000_000.0
        return String(format: "%.1fM", millions)
    } else if absVal >= 10_000 {
        let thousands = Double(value) / 1_000.0
        return String(format: "%.1fK", thousands)
    }
    return NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
}

private struct MiniLiveCardView: View {
    let code: String?
    let fourColorDeck: Bool
    var width: CGFloat = 22
    var height: CGFloat = 30

    var body: some View {
        if let code, let parsed = parseLiveCard(code, fourColorDeck: fourColorDeck) {
            VStack(spacing: -1) {
                Text(parsed.rank)
                    .font(.system(size: width <= 19 ? 8.5 : 9.5, weight: .heavy, design: .rounded))
                    .foregroundColor(parsed.color)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(parsed.symbol)
                    .font(.system(size: width <= 19 ? 8 : 9, weight: .bold))
                    .foregroundColor(parsed.color)
                    .lineLimit(1)
            }
            .frame(width: width, height: height)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.18), lineWidth: 0.6)
            )
        } else {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LiveActivityPalette.emerald)
                .frame(width: width, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(LiveActivityPalette.gold.opacity(0.7), lineWidth: 0.8)
                )
                .overlay(
                    Image(systemName: "suit.spade.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(LiveActivityPalette.gold.opacity(0.65))
                )
        }
    }
}

private struct LiveCardsStripView: View {
    let state: PokerTurnActivityAttributes.ContentState
    var compactHeight: Bool = false

    var body: some View {
        let hasHoleCards = !state.holeCards.isEmpty
        let hasBoard = !state.boardCards.isEmpty
        let showBackCount = !hasHoleCards && state.holeCardCount > 0
        if hasHoleCards || showBackCount || hasBoard {
            let resolvedHoleCount = hasHoleCards ? state.holeCards.count : state.holeCardCount
            let isFiveCardHero = resolvedHoleCount >= 5
            let isFourCardHero = resolvedHoleCount >= 4
            let cardW: CGFloat = isFiveCardHero ? 16 : ((isFourCardHero || compactHeight) ? 19 : 22)
            let cardH: CGFloat = isFiveCardHero ? 23 : ((isFourCardHero || compactHeight) ? 26 : 30)
            let cardGap: CGFloat = isFiveCardHero ? 1.5 : 2
            let groupGap: CGFloat = isFiveCardHero ? 4 : 6

            HStack(spacing: groupGap) {
                if hasHoleCards {
                    HStack(spacing: cardGap) {
                        ForEach(Array(state.holeCards.prefix(5).enumerated()), id: \.offset) { _, code in
                            MiniLiveCardView(code: code, fourColorDeck: state.fourColorDeck, width: cardW, height: cardH)
                        }
                    }
                    .privacySensitive()
                } else if showBackCount {
                    HStack(spacing: cardGap) {
                        ForEach(0..<min(5, state.holeCardCount), id: \.self) { _ in
                            MiniLiveCardView(code: nil, fourColorDeck: state.fourColorDeck, width: cardW, height: cardH)
                        }
                    }
                }

                if (hasHoleCards || showBackCount) && (hasBoard || state.handNumber > 0) {
                    Rectangle()
                        .fill(LiveActivityPalette.textMuted.opacity(0.35))
                        .frame(width: 1, height: cardH - 4)
                }

                if hasBoard {
                    HStack(spacing: cardGap) {
                        ForEach(Array(state.boardCards.prefix(5).enumerated()), id: \.offset) { _, code in
                            MiniLiveCardView(code: code, fourColorDeck: state.fourColorDeck, width: cardW, height: cardH)
                        }
                        if state.isDoubleBoard {
                            Text("2x")
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundColor(LiveActivityPalette.gold)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(LiveActivityPalette.surface, in: Capsule())
                        }
                    }
                } else if state.handNumber > 0 {
                    Text("Preflop")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(LiveActivityPalette.textMuted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(LiveActivityPalette.surface, in: Capsule())
                }
            }
        }
    }
}

struct PokerTurnLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PokerTurnActivityAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
                .activityBackgroundTint(LiveActivityPalette.bgDeep)
                .activitySystemActionForegroundColor(LiveActivityPalette.gold)
                .widgetURL(URL(string: "clubpoker://table/\(context.attributes.tableId)"))
        } dynamicIsland: { context in
            let deepLink = URL(string: "clubpoker://table/\(context.attributes.tableId)")
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.emerald)
                                .frame(width: 24, height: 24)
                            Image(systemName: "suit.spade.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.bgDeep : LiveActivityPalette.textPrimary)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.attributes.tableName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(LiveActivityPalette.textPrimary)
                                .lineLimit(1)
                            Text("\(context.attributes.blindsLabel) • Hand #\(context.state.handNumber)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LiveActivityPalette.textMuted)
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isHeroTurn, let deadline = context.state.turnDeadline, deadline > Date.now {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("TURN")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundColor(LiveActivityPalette.gold)
                            Text(timerInterval: Date.now...deadline, countsDown: true)
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(LiveActivityPalette.gold)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.trailing, 4)
                    } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("POT")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundColor(LiveActivityPalette.textMuted)
                            Text(formatCompactChips(context.state.potChips))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(LiveActivityPalette.textPrimary)
                        }
                        .padding(.trailing, 4)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        LiveCardsStripView(state: context.state, compactHeight: true)
                        HStack(spacing: 8) {
                            Text(context.state.promptText)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            HStack(spacing: 6) {
                                Text("Pot \(formatCompactChips(context.state.potChips))")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(LiveActivityPalette.textMuted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(LiveActivityPalette.surface)
                                    .clipShape(Capsule())
                                Text("Stack \(formatCompactChips(context.state.heroStack))")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(LiveActivityPalette.signalGood)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(LiveActivityPalette.surface)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                if context.state.holeCards.count == 2,
                   let c0 = parseLiveCard(context.state.holeCards[0], fourColorDeck: context.state.fourColorDeck),
                   let c1 = parseLiveCard(context.state.holeCards[1], fourColorDeck: context.state.fourColorDeck)
                {
                    HStack(spacing: 2) {
                        Text("\(c0.rank)\(c0.symbol)")
                            .foregroundColor(c0.color == LiveActivityPalette.suitBlack ? .white : c0.color)
                        Text("\(c1.rank)\(c1.symbol)")
                            .foregroundColor(c1.color == LiveActivityPalette.suitBlack ? .white : c1.color)
                    }
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .privacySensitive()
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "suit.spade.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.signalGood)
                        if context.state.isHeroTurn {
                            Text("TURN")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundColor(LiveActivityPalette.gold)
                        }
                    }
                }
            } compactTrailing: {
                if context.state.isHeroTurn, let deadline = context.state.turnDeadline, deadline > Date.now {
                    Text(timerInterval: Date.now...deadline, countsDown: true)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(LiveActivityPalette.gold)
                        .frame(maxWidth: 46)
                } else {
                    VStack(alignment: .trailing, spacing: -1.5) {
                        Text("POT")
                            .font(.system(size: 7.5, weight: .heavy))
                            .tracking(0.3)
                            .foregroundColor(LiveActivityPalette.gold)
                            .lineLimit(1)
                        Text(formatCompactChips(context.state.potChips))
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.75)
                            .foregroundColor(LiveActivityPalette.textPrimary)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Pot \(formatCompactChips(context.state.potChips))")
                }
            } minimal: {
                Image(systemName: "suit.spade.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.signalGood)
            }
            .widgetURL(deepLink)
            .keylineTint(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.emerald)
        }
    }
}

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<PokerTurnActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.emerald)
                        .frame(width: 34, height: 34)
                    Image(systemName: "suit.spade.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.bgDeep : LiveActivityPalette.textPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(context.attributes.tableName)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(LiveActivityPalette.textPrimary)
                            .lineLimit(1)
                        Text(context.attributes.blindsLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(LiveActivityPalette.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(LiveActivityPalette.surface)
                            .clipShape(Capsule())
                    }
                    Text("\(context.state.promptText) • Pot \(formatCompactChips(context.state.potChips)) • Stack \(formatCompactChips(context.state.heroStack))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if context.state.isHeroTurn, let deadline = context.state.turnDeadline, deadline > Date.now {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("YOUR TURN")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundColor(LiveActivityPalette.gold)
                        Text(timerInterval: Date.now...deadline, countsDown: true)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(LiveActivityPalette.gold)
                            .multilineTextAlignment(.trailing)
                    }
                } else {
                    Text("AT TABLE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(LiveActivityPalette.signalGood)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(LiveActivityPalette.surface)
                        .clipShape(Capsule())
                }
            }

            LiveCardsStripView(state: context.state)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

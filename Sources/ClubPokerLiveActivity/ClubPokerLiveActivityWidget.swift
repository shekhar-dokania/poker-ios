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
                    HStack(spacing: 8) {
                        Text(context.state.promptText)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        HStack(spacing: 6) {
                            Label(formatCompactChips(context.state.potChips), systemImage: "circle.grid.2x1.fill")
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
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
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
            } compactTrailing: {
                if context.state.isHeroTurn, let deadline = context.state.turnDeadline, deadline > Date.now {
                    Text(timerInterval: Date.now...deadline, countsDown: true)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(LiveActivityPalette.gold)
                        .frame(maxWidth: 46)
                } else {
                    Text(formatCompactChips(context.state.potChips))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(LiveActivityPalette.textPrimary)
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
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.emerald)
                    .frame(width: 42, height: 42)
                Image(systemName: "suit.spade.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.bgDeep : LiveActivityPalette.textPrimary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(context.attributes.tableName)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(LiveActivityPalette.textPrimary)
                        .lineLimit(1)
                    Text(context.attributes.blindsLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(LiveActivityPalette.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(LiveActivityPalette.surface)
                        .clipShape(Capsule())
                }
                Text(context.state.promptText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(context.state.isHeroTurn ? LiveActivityPalette.gold : LiveActivityPalette.textMuted)
                    .lineLimit(1)
                Text("Pot \(formatCompactChips(context.state.potChips)) • Stack \(formatCompactChips(context.state.heroStack)) • Play Chips")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(LiveActivityPalette.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if context.state.isHeroTurn, let deadline = context.state.turnDeadline, deadline > Date.now {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("YOUR TURN")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(LiveActivityPalette.gold)
                    Text(timerInterval: Date.now...deadline, countsDown: true)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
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
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

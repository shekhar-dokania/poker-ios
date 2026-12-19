import ClubPokerCore
import SwiftUI

struct RealFeltGuideOverlayView: View {
    let onDismiss: () -> Void

    private struct GuideItem: Identifiable {
        let id: Int
        let icon: String
        let title: String
        let detail: String
    }

    private let items: [GuideItem] = [
        GuideItem(
            id: 1,
            icon: "hand.tap.fill",
            title: "Peek Cards",
            detail: "Tap & hold anywhere on your cards to peek (when Hide Hole Cards is on)."
        ),
        GuideItem(
            id: 2,
            icon: "hand.point.up.left.fill",
            title: "Double-Tap to Check",
            detail: "Double-tap your cards or personal felt to Check when no bet is facing you."
        ),
        GuideItem(
            id: 3,
            icon: "arrow.up.circle.fill",
            title: "Flick Cards Up to Fold",
            detail: "Drag or flick your hole cards upward to Fold anytime on your turn."
        ),
        GuideItem(
            id: 4,
            icon: "dial.medium.fill",
            title: "Bet / Call / Raise Wheel",
            detail: "Drag the chip wheel upward onto the table to Bet, Call, or Raise. Tap arc wedges or slide along the arc to size."
        ),
        GuideItem(
            id: 5,
            icon: "arrow.left.and.right",
            title: "Reposition Wheel",
            detail: "Drag the wheel left or right inside the mat for comfortable one-handed play."
        ),
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    onDismiss()
                }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(PokerColors.gold)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Real Felt Gesture Guide")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(PokerColors.gold)
                        Text("Tactile casino controls on your personal felt mat")
                            .font(.system(size: 11.5))
                            .foregroundStyle(PokerColors.textMuted)
                    }

                    Spacer()

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PokerColors.textMuted)
                            .frame(width: 28, height: 28)
                            .background(PokerColors.surfaceElevated, in: Circle())
                    }
                    .accessibilityLabel("Close Real Felt Guide")
                }

                Divider().overlay(PokerColors.goldSoft)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(items) { item in
                            HStack(alignment: .top, spacing: 10) {
                                ZStack {
                                    Circle()
                                        .fill(PokerColors.gold.opacity(0.16))
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle().strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                                        )
                                    Image(systemName: item.icon)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(PokerColors.gold)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(item.id). \(item.title)")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(PokerColors.textPrimary)
                                    Text(item.detail)
                                        .font(.system(size: 12))
                                        .foregroundStyle(PokerColors.textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(hex: 0x0B1C16).opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                            )
                        }
                    }
                }
                .frame(maxHeight: 360)

                Button(action: onDismiss) {
                    Text("Got it")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
            .padding(18)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(PokerColors.gold, lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.6), radius: 18, y: 8)
            .frame(maxWidth: 460)
            .padding(.horizontal, 20)
        }
    }
}

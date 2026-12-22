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

// MARK: - Fair Deal & Hand Security

struct FairDealSecuritySheetView: View {
    let liveContext: FairDealLiveHandContext?
    let onDismiss: () -> Void
    var onOpenHandHistory: (() -> Void)? = nil

    @State private var techExpanded = false
    @State private var copiedKey: String? = nil

    private var headline: String { FairDealCopy.liveHeaderTitle(liveContext) }
    private var pills: [String] { FairDealCopy.liveStatusPills(liveContext) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeaderBar(title: "Fair Deal & Security", onDismiss: onDismiss)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Header
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(PokerColors.signalGood.opacity(0.16))
                                .frame(width: 44, height: 44)
                                .overlay(
                                    Circle().strokeBorder(PokerColors.signalGood.opacity(0.45), lineWidth: 1)
                                )
                            Image(systemName: "checkmark.shield.fill")
                                .font(.system(size: 21))
                                .foregroundStyle(PokerColors.signalGood)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headline)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(PokerColors.textPrimary)
                            Text("Every hand is shuffled with your device and locked before betting begins.")
                                .font(.system(size: 12))
                                .foregroundStyle(PokerColors.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    // Status pills
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 145), spacing: 8, alignment: .leading)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        ForEach(pills, id: \.self) { label in
                            HStack(spacing: 5) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(PokerColors.signalGood)
                                Text(label)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(PokerColors.signalGood)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.signalGood.opacity(0.13), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.signalGood.opacity(0.35), lineWidth: 1))
                        }
                    }

                    Divider().overlay(PokerColors.surfaceElevated)

                    Text("HOW EVERY HAND STAYS FAIR")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(PokerColors.gold)

                    stepCard(
                        number: "1",
                        icon: "shuffle",
                        title: "Players Cut the Deck",
                        body: "Just like cutting the deck at a home game, your device mixes a secret random number with the dealer's shuffle before cards are dealt. Neither the house nor any player can choose the deck."
                    )
                    stepCard(
                        number: "2",
                        icon: "lock.fill",
                        title: "Board Sealed Before Betting",
                        body: "Before the flop is dealt, the upcoming Flop, Turn, and River are locked inside a tamper-proof digital envelope. Bets, raises, or all-ins can never alter the runout."
                    )
                    stepCard(
                        number: "3",
                        icon: "clock.arrow.circlepath",
                        title: "Verify Anytime, Mucked Cards Stay Private",
                        body: "After any hand ends, open Hand Replay to verify that the dealt board matched its pre-flop seal. Folded and mucked cards remain strictly private."
                    )

                    // Collapsible Technical Details
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                techExpanded.toggle()
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Technical Details")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(PokerColors.textPrimary)
                                    Text("Cryptographic proofs & SHA-256 seals")
                                        .font(.system(size: 11))
                                        .foregroundStyle(PokerColors.textMuted)
                                }
                                Spacer()
                                Image(systemName: techExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(PokerColors.textMuted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        if techExpanded {
                            Divider().overlay(PokerColors.surfaceElevated)
                            VStack(alignment: .leading, spacing: 10) {
                                if let ctx = liveContext, !ctx.fairnessHash.isEmpty {
                                    techProofRow(label: "Board Seal (SHA-256)", value: ctx.fairnessHash, key: "hash")
                                    if !ctx.serverSeedCommitHex.isEmpty {
                                        techProofRow(label: "Server Shuffle Commit", value: ctx.serverSeedCommitHex, key: "server")
                                    }
                                    if !ctx.heroClientCommitHex.isEmpty {
                                        techProofRow(label: "Your Device Commit", value: ctx.heroClientCommitHex, key: "client")
                                    }
                                    Text("Full CP_SEED_V1 mix and SHA-256 preimage verification run automatically when you open a completed hand in Hand Replay.")
                                        .font(.system(size: 11))
                                        .foregroundStyle(PokerColors.textMuted)
                                } else if liveContext != nil {
                                    Text("Live SHA-256 board seals and shuffle commits appear here automatically once the next hand is dealt.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(PokerColors.textMuted)
                                } else {
                                    Text("Before each deal, seated devices run a CP_SEED_V1 commit-reveal shuffle mixed with the server's committed seed. Before the flop, the server publishes a SHA-256 commitment over the remaining board runout and a 256-bit salt (v1:runout=...:salt=...). Completed hands are automatically checked on-device in Hand Replay while keeping raw deck seeds withheld so folded hands stay private.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(PokerColors.textMuted)
                                }
                            }
                            .padding(14)
                        }
                    }
                    .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )

                    HStack(spacing: 10) {
                        if let onOpenHandHistory {
                            Button {
                                onDismiss()
                                onOpenHandHistory()
                            } label: {
                                Text("View Hand History")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(PokerColors.gold)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1)
                                    )
                            }
                        }

                        Button(action: onDismiss) {
                            Text("Got It")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(PokerColors.emeraldAction, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PokerColors.surfaceDark.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func stepCard(number: String, icon: String, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(PokerColors.signalGood.opacity(0.14))
                    .frame(width: 34, height: 34)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(PokerColors.signalGood.opacity(0.3), lineWidth: 1)
                    )
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PokerColors.signalGood)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("\(number). \(title)")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                Text(body)
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func techProofRow(label: String, value: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
                Spacer()
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = value
                    #endif
                    copiedKey = key
                } label: {
                    Text(copiedKey == key ? "Copied!" : "Copy")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(copiedKey == key ? PokerColors.signalGood : PokerColors.gold)
                }
                .buttonStyle(.plain)
            }
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(PokerColors.gold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(PokerColors.signalGood.opacity(0.25), lineWidth: 1)
                )
        }
    }
}

struct FairDealTrustPill: View {
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(PokerColors.signalGood)
                Text("Fair-Deal Verified Shuffles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                Text("Learn how ›")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(PokerColors.signalGood.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(PokerColors.signalGood.opacity(0.35), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}


struct RemoteConfigGateOverlayView: View {
    let gate: AppGateState
    let onDismissSoftUpdate: (Int) -> Void

    var body: some View {
        switch gate {
        case .none:
            EmptyView()
        case let .softUpdate(recommendedBuild, message, storeUrl):
            VStack {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(PokerColors.gold)
                    Text(message)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Later") {
                        onDismissSoftUpdate(recommendedBuild)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PokerColors.textMuted)
                    if let url = URL(string: storeUrl) {
                        Link("Update", destination: url)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PokerColors.goldSoft, lineWidth: 1))
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
            }
        case let .forceUpdate(title, message, storeUrl, supportUrl):
            blockingGate(
                isMaintenance: false,
                title: title,
                message: message,
                primaryTitle: "Update Now",
                primaryUrlString: storeUrl,
                supportUrlString: supportUrl
            )
        case let .maintenance(title, message, supportUrl):
            blockingGate(
                isMaintenance: true,
                title: title,
                message: message,
                primaryTitle: nil,
                primaryUrlString: nil,
                supportUrlString: supportUrl
            )
        }
    }

    private func blockingGate(
        isMaintenance: Bool,
        title: String,
        message: String,
        primaryTitle: String?,
        primaryUrlString: String?,
        supportUrlString: String
    ) -> some View {
        ZStack {
            PokerColors.deepBg.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: isMaintenance ? "wrench.and.screwdriver.fill" : "arrow.down.app.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(PokerColors.gold)
                Text(title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.system(size: 14))
                    .foregroundStyle(PokerColors.textMuted)
                    .multilineTextAlignment(.center)
                if let primaryTitle, let primaryUrlString, let url = URL(string: primaryUrlString) {
                    Link(destination: url) {
                        Text(primaryTitle)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.top, 4)
                }
                if let supportUrl = URL(string: supportUrlString), !supportUrlString.isEmpty {
                    Link("Contact Support", destination: supportUrl)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                }
            }
            .padding(24)
            .frame(maxWidth: 380)
            .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(PokerColors.goldSoft, lineWidth: 1))
            .padding(24)
        }
    }
}

enum TopBannerTone {
    case error
    case notice
    case success
}

struct TopMessageBannerView: View {
    let message: String
    var tone: TopBannerTone = .error
    var opaqueBackground: Bool = false
    var actionLabel: String? = nil
    var actionStylePill: Bool = false
    var onAction: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil

    private var backgroundColor: Color {
        switch tone {
        case .error:
            return opaqueBackground ? Color(hex: 0x2B1417) : PokerColors.crimsonFold.opacity(0.22)
        case .notice:
            return opaqueBackground ? Color(hex: 0x15221C) : PokerColors.surfaceDark
        case .success:
            return opaqueBackground ? Color(hex: 0x132A20) : PokerColors.emeraldAction.opacity(0.20)
        }
    }

    private var borderColor: Color {
        switch tone {
        case .error: return PokerColors.crimsonFold.opacity(0.55)
        case .notice: return PokerColors.goldSoft
        case .success: return PokerColors.emeraldAction.opacity(0.55)
        }
    }

    private var textColor: Color {
        switch tone {
        case .error: return PokerColors.errorTint
        case .notice: return PokerColors.gold
        case .success: return PokerColors.signalGood
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.system(size: 12.5, weight: tone == .notice ? .medium : .regular))
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionLabel, let onAction {
                if actionStylePill {
                    Button(action: onAction) {
                        Text(actionLabel)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(actionLabel, action: onAction)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .buttonStyle(.plain)
                }
            }

            if let onDismiss {
                Button(action: onDismiss) {
                    Text("×")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(backgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1)
        )
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

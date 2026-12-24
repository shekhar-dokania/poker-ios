import ClubPokerCore
import SwiftUI
import UIKit

private struct HandStorySharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct HandReplayScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let handId: Int64?
    let shareSlug: String?
    let onBack: () -> Void

    init(
        api: PokerApiClient,
        session: UserSession,
        handId: Int64? = nil,
        shareSlug: String? = nil,
        onBack: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.handId = handId
        self.shareSlug = shareSlug
        self.onBack = onBack
    }

    @State private var replay: HandReplayView?
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var showShareSheet: Bool = false
    @State private var storySharePayload: HandStorySharePayload?
    @State private var showTextLog: Bool = false

    @State private var stepIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var fastSpeed: Bool = false
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
    @State private var displayInBigBlinds: Bool = UserPreferencesStore().loadDisplayPrefs().displayInBigBlinds

    private var effectiveHandId: Int64? {
        replay?.handId ?? handId
    }

    private var totalSteps: Int {
        replay?.timeline.count ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    actionLabel: "Retry",
                    onAction: { Task { await loadReplayAsync() } },
                    onDismiss: { self.errorMessage = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                VStack(spacing: 12) {
                    if loading && replay == nil {
                        ProgressView()
                            .tint(PokerColors.gold)
                            .padding(.vertical, 48)
                    } else if let r = replay {
                        let frame = computeReplayFrame(r, stepCount: stepIndex)

                        topWinnerTile(r)
                            .padding(.horizontal, 14)

                        // Visual Table Replay Arena (full-width matching live TableScreen)
                        ReplayPokerTableView(
                            replay: r,
                            frame: frame,
                            heroUserId: session.userId,
                            fourColorDeck: fourColorDeck,
                            displayInBigBlinds: displayInBigBlinds
                        )
                        .frame(height: 420)

                        // Street Jump Pills + Tappable Action Sequence Strip
                        streetAndActionStrip(r)
                            .padding(.horizontal, 14)

                        // Play / Pause / Step / Speed Transport Bar
                        transportBar(frame: frame)
                            .padding(.horizontal, 14)

                        // Provably Fair Commit-Reveal Verification Card
                        if r.fairness != nil || r.seedCeremony != nil {
                            ReplayFairnessCardView(
                                replay: r,
                                proof: r.fairness,
                                seedProof: r.seedCeremony,
                                fourColorDeck: fourColorDeck
                            )
                            .padding(.horizontal, 14)
                        }

                        // Collapsible Text Action Log
                        Button {
                            showTextLog.toggle()
                        } label: {
                            Text(showTextLog ? "Hide Text Action Log" : "Show Text Action Log")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(PokerColors.textMuted)
                                .padding(.vertical, 4)
                        }

                        if showTextLog {
                            Text(r.textSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No text log available." : r.textSummary)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(PokerColors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(PokerColors.surfaceDark)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .padding(.horizontal, 14)
                        }
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(handId ?? 0)|\(shareSlug ?? "")|\(session.userId)|\(session.serverUrl)") {
            let prefs = UserPreferencesStore().loadDisplayPrefs()
            fourColorDeck = prefs.fourColorDeck
            displayInBigBlinds = prefs.displayInBigBlinds
            stepIndex = 0
            isPlaying = false
            await loadReplayAsync()
        }
        .task(id: "\(isPlaying)|\(stepIndex)|\(totalSteps)|\(fastSpeed)") {
            guard isPlaying, totalSteps > 0 else { return }
            if stepIndex >= totalSteps {
                isPlaying = false
                return
            }
            let delayNs: UInt64 = fastSpeed ? 550_000_000 : 1_100_000_000
            try? await Task.sleep(nanoseconds: delayNs)
            guard !Task.isCancelled, isPlaying else { return }
            if stepIndex < totalSteps {
                stepIndex += 1
            } else {
                isPlaying = false
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareHandId = effectiveHandId {
                ShareHandSheet(
                    api: api,
                    session: session,
                    handId: shareHandId,
                    onDismiss: { showShareSheet = false }
                )
            }
        }
        .sheet(item: $storySharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(!((shareSlug ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? "Shared Hand Replay" : "Hand Replay")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                if let r = replay {
                    Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind) • Pot \(r.totalPot)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                } else {
                    Text("Loading hand...")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.gold)
                }
            }
            Spacer()
            if let r = replay, effectiveHandId != nil {
                Button {
                    shareStoryCard(for: r)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Story Card")
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                    }
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(PokerColors.gold.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1))
                }
                .accessibilityIdentifier("replay_share_story_btn")
                .accessibilityLabel("Share story card")

                Button {
                    showShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Share hand")
            }
            Button {
                Task { await loadReplayAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 32, height: 32)
            }
            .disabled(loading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    @ViewBuilder
    private func topWinnerTile(_ r: HandReplayView) -> some View {
        let isRunItTwice = !(r.boardB?.isEmpty ?? true)
        let winnerHeadline: String = {
            if !r.winnerNames.isEmpty {
                let names = r.winnerNames.joined(separator: " & ")
                return r.winnerNames.count > 1 ? "Split Pot: \(names)" : "\(names) won \(r.totalPot)"
            }
            if let top = r.participants.max(by: { $0.netDelta < $1.netDelta }), top.netDelta > 0 {
                return "\(top.displayName) won \(r.totalPot)"
            }
            return "Pot \(r.totalPot)"
        }()
        let revealedCount = r.participants.filter { $0.holeCards.contains(where: { $0 != nil }) }.count
        let trimmedHand = r.winningHand.trimmingCharacters(in: .whitespacesAndNewlines)
        let winningHandLabel: String = {
            if trimmedHand.caseInsensitiveCompare("Won without showdown") == .orderedSame,
               r.boardA.count >= 5,
               revealedCount >= 2,
               !r.winningCards.isEmpty {
                return "Showdown"
            }
            if !trimmedHand.isEmpty { return trimmedHand }
            if r.boardA.count >= 5 && revealedCount >= 2 { return "Showdown" }
            return "Hand complete"
        }()

        let run1WinnerNames = r.boardAWinnerNames.isEmpty ? r.winnerNames : r.boardAWinnerNames
        let run1Winner = r.participants.first { p in
            run1WinnerNames.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame }
        } ?? r.participants.max(by: { $0.netDelta < $1.netDelta })

        let run1HoleCards: [Int?] = {
            if let cards = run1Winner?.holeCards, cards.contains(where: { $0 != nil }) {
                return cards
            }
            return r.participants.first(where: { $0.userId == session.userId })?.holeCards ?? []
        }()
        let run1OwnerSeat: Int? = {
            if let w = run1Winner, w.holeCards.contains(where: { $0 != nil }) {
                return w.seat
            }
            return r.participants.first(where: { $0.userId == session.userId })?.seat
        }()

        let run2WinnerNames = r.boardBWinnerNames
        let run2Winner: ReplayParticipant? = isRunItTwice ? (
            r.participants.first { p in
                run2WinnerNames.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame }
            } ?? run1Winner
        ) : nil
        let run2HoleCards: [Int?] = {
            if let cards = run2Winner?.holeCards, cards.contains(where: { $0 != nil }) {
                return cards
            }
            return run1HoleCards
        }()
        let run2OwnerSeat: Int? = {
            if isRunItTwice, let w = run2Winner, w.holeCards.contains(where: { $0 != nil }) {
                return w.seat
            }
            return nil
        }()

        let shownWinnerSeats = Set([run1OwnerSeat, run2OwnerSeat].compactMap { $0 })
        let otherVisibleHands = r.participants
            .filter { p in !shownWinnerSeats.contains(p.seat) && p.holeCards.contains(where: { $0 != nil }) }
            .sorted { $0.netDelta > $1.netDelta }

        let seatShowdownCategory: [Int: String] = {
            var map: [Int: String] = [:]
            for ev in r.timeline where ev.kind == "showdown" {
                if let seat = ev.seat, let cat = ev.category, !cat.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    map[seat] = cat
                }
            }
            return map
        }()

        let compactTileCards = run1HoleCards.count + r.boardA.count > 7
        let tileCardW: CGFloat = compactTileCards ? 24 : 28
        let tileCardH: CGFloat = compactTileCards ? 34 : 40

        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(winnerHeadline)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(PokerColors.gold)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if isRunItTwice {
                        Text("RUN IT TWICE")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(PokerColors.gold.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    } else {
                        Text(winningHandLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.signalGood)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(PokerColors.emeraldAction.opacity(0.22))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .lineLimit(1)
                    }
                    Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind)")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
            }

            if isRunItTwice {
                let run1Title = run1WinnerNames.isEmpty ? (run1Winner?.displayName ?? "Winner") : run1WinnerNames.joined(separator: " & ")
                let run2Title = run2WinnerNames.isEmpty ? (run2Winner?.displayName ?? "Winner") : run2WinnerNames.joined(separator: " & ")
                ReplayBoardComboStrip(
                    runTag: "RUN 1",
                    runWinnerLabel: run1Title,
                    runHandLabel: winningHandLabel,
                    handOwnerLabel: (run1Winner?.displayName ?? "HAND").uppercased(),
                    holeCards: run1HoleCards,
                    boardCards: r.boardA,
                    winningCards: r.winningCards,
                    cardW: tileCardW,
                    cardH: tileCardH,
                    fourColorDeck: fourColorDeck
                )
                Divider().overlay(PokerColors.surfaceElevated.opacity(0.7))
                ReplayBoardComboStrip(
                    runTag: "RUN 2",
                    runWinnerLabel: run2Title,
                    runHandLabel: r.winningHandB ?? "Showdown",
                    handOwnerLabel: (run2Winner?.displayName ?? "HAND").uppercased(),
                    holeCards: run2HoleCards,
                    boardCards: r.boardB ?? [],
                    winningCards: r.winningCardsB,
                    cardW: tileCardW,
                    cardH: tileCardH,
                    fourColorDeck: fourColorDeck
                )
            } else if !run1HoleCards.isEmpty || !r.boardA.isEmpty {
                let tileOwnerName = r.participants.first(where: { $0.seat == run1OwnerSeat })?.displayName
                let ownerLabel = (!otherVisibleHands.isEmpty && !(tileOwnerName ?? "").isEmpty) ? tileOwnerName!.uppercased() : "HAND"
                ReplayBoardComboStrip(
                    runTag: nil,
                    runWinnerLabel: nil,
                    runHandLabel: nil,
                    handOwnerLabel: ownerLabel,
                    holeCards: run1HoleCards,
                    boardCards: r.boardA,
                    winningCards: r.winningCards,
                    cardW: tileCardW,
                    cardH: tileCardH,
                    fourColorDeck: fourColorDeck
                )
            }

            if !otherVisibleHands.isEmpty {
                Divider().overlay(PokerColors.surfaceElevated.opacity(0.7))
                VStack(alignment: .leading, spacing: 6) {
                    Text("OTHER HANDS")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(PokerColors.textMuted)

                    ForEach(otherVisibleHands, id: \.seat) { loser in
                        let handCat = seatShowdownCategory[loser.seat]
                        let isWinnerShare = loser.netDelta > 0
                        let deltaText = loser.netDelta > 0 ? "+\(loser.netDelta)" : "\(loser.netDelta)"
                        let deltaColor: Color = loser.netDelta > 0 ? PokerColors.signalGood : (loser.netDelta < 0 ? PokerColors.errorTint : PokerColors.textMuted)
                        let subtitle: String = {
                            if let handCat { return handCat }
                            if isWinnerShare { return "Split pot" }
                            if loser.revealedMask != 0 { return "Shown" }
                            if loser.userId == session.userId { return "Your hand" }
                            return "Shown"
                        }()

                        HStack {
                            HStack(spacing: 8) {
                                HStack(spacing: 2) {
                                    ForEach(Array(loser.holeCards.enumerated()), id: \.offset) { _, raw in
                                        let card = raw.flatMap { (0...51).contains($0) ? PokerCard($0) : nil }
                                        PlayingCardView(
                                            card: card,
                                            width: 22,
                                            height: 31,
                                            fourColorDeck: fourColorDeck
                                        )
                                    }
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(loser.displayName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PokerColors.textPrimary)
                                        .lineLimit(1)
                                    Text(subtitle)
                                        .font(.system(size: 10))
                                        .foregroundColor(PokerColors.textMuted)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Text(deltaText)
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(deltaColor)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(PokerColors.feltEdge)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
        )
    }

    private func transportBar(frame: ReplayFrame) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(totalSteps == 0 ? "Summary only (no action steps)" : "\(frame.streetLabel) • \(frame.caption)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text("\(stepIndex) / \(totalSteps)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(PokerColors.gold)
            }

            if totalSteps > 0 {
                Slider(
                    value: Binding(
                        get: { Double(min(totalSteps, max(0, stepIndex))) },
                        set: { newVal in
                            isPlaying = false
                            stepIndex = min(totalSteps, max(0, Int(newVal.rounded())))
                        }
                    ),
                    in: 0...Double(totalSteps),
                    step: 1
                )
                .tint(PokerColors.gold)
            }

            HStack {
                Button {
                    isPlaying = false
                    stepIndex = 0
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 16))
                        .foregroundColor(totalSteps > 0 ? PokerColors.textPrimary : PokerColors.textMuted)
                        .frame(width: 40, height: 40)
                }
                .disabled(totalSteps == 0)

                Spacer()

                Button {
                    isPlaying = false
                    stepIndex = max(0, stepIndex - 1)
                } label: {
                    Image(systemName: "chevron.left.to.line")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(stepIndex > 0 ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.4))
                        .frame(width: 40, height: 40)
                }
                .disabled(stepIndex <= 0)

                Spacer()

                Button {
                    if isPlaying {
                        isPlaying = false
                    } else {
                        if stepIndex >= totalSteps {
                            stepIndex = 0
                        }
                        isPlaying = true
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(PokerColors.gold)
                            .frame(width: 48, height: 48)
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                    }
                }
                .disabled(totalSteps == 0)
                .opacity(totalSteps > 0 ? 1.0 : 0.45)

                Spacer()

                Button {
                    isPlaying = false
                    stepIndex = min(totalSteps, stepIndex + 1)
                } label: {
                    Image(systemName: "chevron.right.to.line")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(stepIndex < totalSteps ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.4))
                        .frame(width: 40, height: 40)
                }
                .disabled(stepIndex >= totalSteps)

                Spacer()

                Button {
                    fastSpeed.toggle()
                } label: {
                    Text(fastSpeed ? "2x" : "1x")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 40, height: 40)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func streetAndActionStrip(_ r: HandReplayView) -> some View {
        let activeTab: PreviewStreetTab = {
            if stepIndex >= totalSteps && totalSteps > 0 { return .showdown }
            if stepIndex <= 0 { return .pre }
            let street = r.timeline[stepIndex - 1].street.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch street {
            case "flop": return .flop
            case "turn": return .turn
            case "river": return .river
            case "showdown": return .showdown
            default: return .pre
            }
        }()

        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PreviewStreetTab.allCases) { tab in
                        let available: Bool = {
                            switch tab {
                            case .pre, .showdown: return true
                            case .flop: return !r.boardA.isEmpty || r.timeline.contains { $0.street.caseInsensitiveCompare("Flop") == .orderedSame }
                            case .turn: return r.boardA.count >= 4 || r.timeline.contains { $0.street.caseInsensitiveCompare("Turn") == .orderedSame }
                            case .river: return r.boardA.count >= 5 || r.timeline.contains { $0.street.caseInsensitiveCompare("River") == .orderedSame }
                            }
                        }()
                        let isSelected = activeTab == tab
                        Button {
                            isPlaying = false
                            stepIndex = computePreviewStepCount(for: tab, in: r)
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: isSelected ? .bold : .semibold))
                                .foregroundColor(
                                    !available
                                        ? PokerColors.textMuted.opacity(0.35)
                                        : (isSelected ? PokerColors.onGold : PokerColors.textPrimary)
                                )
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule().fill(
                                        isSelected && available
                                            ? PokerColors.gold
                                            : PokerColors.surfaceDark.opacity(available ? 1 : 0.4)
                                    )
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? PokerColors.gold : PokerColors.surfaceElevated.opacity(available ? 1 : 0.4),
                                        lineWidth: 1
                                    )
                                )
                        }
                        .disabled(!available)
                    }
                }
            }

            let actions = computeReplayStreetActions(for: activeTab, in: r)
            if !actions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(actions) { chip in
                            let isChipSelected = chip.stepIndex == stepIndex
                            let accent: Color = {
                                switch chip.kind {
                                case "fold", "auto_fold": return PokerColors.crimsonFold
                                case "bet", "raise", "raise_to": return PokerColors.emeraldAction
                                case "call": return PokerColors.callSlate
                                default: return Color(hex: 0x475569)
                                }
                            }()
                            Button {
                                isPlaying = false
                                stepIndex = chip.stepIndex
                            } label: {
                                Text("\(chip.playerName) \(chip.label)")
                                    .font(.system(size: 10.5, weight: isChipSelected ? .bold : .medium))
                                    .foregroundColor(isChipSelected ? PokerColors.gold : PokerColors.textPrimary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule().fill(
                                            isChipSelected
                                                ? PokerColors.gold.opacity(0.22)
                                                : accent.opacity(0.24)
                                        )
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            isChipSelected ? PokerColors.gold : accent.opacity(0.75),
                                            lineWidth: isChipSelected ? 1.25 : 0.75
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private struct ReplayStreetActionChip: Identifiable {
        let id: Int
        let stepIndex: Int
        let playerName: String
        let label: String
        let kind: String
    }

    private func computeReplayStreetActions(for tab: PreviewStreetTab, in replay: HandReplayView) -> [ReplayStreetActionChip] {
        let targetKey: String
        switch tab {
        case .pre: targetKey = "preflop"
        case .flop: targetKey = "flop"
        case .turn: targetKey = "turn"
        case .river: targetKey = "river"
        case .showdown: return []
        }

        let nameBySeat = Dictionary(uniqueKeysWithValues: replay.participants.map { p -> (Int, String) in
            let trimmed = p.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let first = trimmed.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? trimmed
            let short = first.isEmpty ? "Seat" : (first.count > 9 ? String(first.prefix(8)) + "…" : first)
            return (p.seat, short)
        })
        var aggressionCount = tab == .pre ? 1 : 0
        var result: [ReplayStreetActionChip] = []

        for (idx, ev) in replay.timeline.enumerated() {
            guard ev.street.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetKey else { continue }
            let kind = ev.kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let label: String
            switch kind {
            case "check":
                label = "X"
            case "fold", "auto_fold":
                label = "F"
            case "call":
                label = ev.amount > 0 ? "C \(ev.amount)" : "C"
            case "bet":
                aggressionCount += 1
                label = ev.amount > 0 ? "B \(ev.amount)" : "B"
            case "raise_to", "raise":
                aggressionCount += 1
                let prefix = aggressionCount == 1 ? "B" : (aggressionCount == 2 ? "R" : "\(aggressionCount)B")
                label = ev.amount > 0 ? "\(prefix) \(ev.amount)" : prefix
            default:
                continue
            }
            let seat = ev.seat ?? -1
            let playerName = nameBySeat[seat] ?? (seat >= 0 ? "S\(seat + 1)" : "Player")
            result.append(ReplayStreetActionChip(id: idx + 1, stepIndex: idx + 1, playerName: playerName, label: label, kind: kind))
        }
        return result
    }

    private func loadReplayAsync() async {
        loading = true
        errorMessage = nil
        let res: Result<HandReplayView, Error>
        if let slug = shareSlug?.trimmingCharacters(in: .whitespacesAndNewlines), !slug.isEmpty {
            res = await api.getSharedHandReplay(serverUrl: session.serverUrl, slug: slug)
        } else if let handId {
            res = await api.getHandReplay(serverUrl: session.serverUrl, token: session.accessToken, handId: handId)
        } else {
            res = .failure(NSError(domain: "HandReplay", code: 0, userInfo: [NSLocalizedDescriptionKey: "Missing hand ID or share slug"]))
        }
        switch res {
        case let .success(loaded):
            replay = loaded
            stepIndex = 0
            isPlaying = false
        case let .failure(err):
            if !isBenignCancellationError(err) {
                let raw = err.localizedDescription
                let isNotFound = raw.contains("404") ||
                    raw.localizedCaseInsensitiveContains("not_found") ||
                    raw.localizedCaseInsensitiveContains("hand not found") ||
                    raw.localizedCaseInsensitiveContains("table not found")
                errorMessage = isNotFound
                    ? "This table has ended and this hand replay is no longer available."
                    : (raw.isEmpty ? "Failed to load hand replay" : raw)
            }
        }
        loading = false
    }

    @MainActor
    private func shareStoryCard(for r: HandReplayView) {
        let poster = HandStoryCardView(
            replay: r,
            heroUserId: session.userId,
            fourColorDeck: fourColorDeck
        )
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 2.0
        renderer.proposedSize = .init(width: 540, height: 960)
        guard let image = renderer.uiImage, let pngData = image.pngData() else {
            errorMessage = "Could not render story card image."
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hand_\(r.handId)_story.png")
        do {
            try pngData.write(to: url, options: .atomic)
            storySharePayload = HandStorySharePayload(items: [url])
        } catch {
            errorMessage = "Could not save story card image."
        }
    }
}

private struct HandStoryCardView: View {
    let replay: HandReplayView
    let heroUserId: Int64
    let fourColorDeck: Bool

    var body: some View {
        let isDoubleBoard = !(replay.boardB?.isEmpty ?? true)
        let winningSet = Set(replay.winningCards)
        let hasWinningCombo = !winningSet.isEmpty

        let winnerNameList = replay.boardAWinnerNames.isEmpty ? replay.winnerNames : replay.boardAWinnerNames
        let primaryWinner = replay.participants.first { p in
            winnerNameList.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame }
        } ?? replay.participants.max(by: { $0.netDelta < $1.netDelta })

        let winnerDisplayName: String = {
            if !replay.winnerNames.isEmpty {
                return replay.winnerNames.joined(separator: " & ")
            }
            if let primaryWinner {
                return primaryWinner.displayName
            }
            return "Winner"
        }()

        let featuredParticipant: ReplayParticipant? = {
            if let w = primaryWinner, w.holeCards.contains(where: { $0 != nil }) {
                return w
            }
            if let hero = replay.participants.first(where: { $0.userId == heroUserId }),
               hero.holeCards.contains(where: { $0 != nil }) {
                return hero
            }
            return replay.participants.first(where: { $0.holeCards.contains(where: { $0 != nil }) })
        }()

        let featuredHoleCards = featuredParticipant?.holeCards ?? []
        let handLabel: String = {
            let trimmed = replay.winningHand.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            return replay.boardA.count >= 5 ? "Showdown" : "Hand Complete"
        }()

        let potText: String = {
            let base = "\(replay.totalPot) Play Chips"
            guard replay.bigBlind > 0 else { return base }
            let bb = Double(replay.totalPot) / Double(replay.bigBlind)
            let formattedBb = bb.rounded() == bb ? String(Int(bb)) : String(format: "%.1f", bb)
            return "\(base) (\(formattedBb) BB)"
        }()

        ZStack {
            LinearGradient(
                colors: [PokerColors.feltCenter, PokerColors.feltEdge, PokerColors.deepBg],
                startPoint: .top,
                endPoint: .bottom
            )

            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [PokerColors.gold.opacity(0.85), PokerColors.goldSoft, PokerColors.gold.opacity(0.75)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 3
                )
                .padding(20)

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.28), lineWidth: 1)
                .padding(28)

            VStack(spacing: 24) {
                // Header
                VStack(spacing: 10) {
                    Text("ACE KICKER")
                        .font(.system(size: 18, weight: .heavy))
                        .tracking(5)
                        .foregroundColor(PokerColors.gold)

                    Text("HAND OF THE NIGHT")
                        .font(.system(size: 30, weight: .black))
                        .tracking(1.5)
                        .foregroundColor(PokerColors.textPrimary)

                    HStack(spacing: 10) {
                        Text("\(replay.variant.uppercased()) • \(replay.smallBlind)/\(replay.bigBlind)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("•")
                            .foregroundColor(PokerColors.gold)
                        Text("Hand #\(replay.handId)")
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .foregroundColor(PokerColors.gold)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.32), in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1))
                }
                .padding(.top, 26)

                Spacer(minLength: 8)

                // Winning hand badge + Winner
                VStack(spacing: 10) {
                    Text(winnerDisplayName)
                        .font(.system(size: 32, weight: .heavy))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 44)

                    Text(handLabel)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PokerColors.signalGood)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(PokerColors.emeraldAction.opacity(0.28), in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.signalGood.opacity(0.6), lineWidth: 1.2))
                }

                // Community Board(s)
                VStack(spacing: 18) {
                    if !replay.boardA.isEmpty {
                        VStack(spacing: 8) {
                            Text(isDoubleBoard ? "BOARD A" : "BOARD")
                                .font(.system(size: 12, weight: .heavy))
                                .tracking(2)
                                .foregroundColor(PokerColors.gold)
                            HStack(spacing: 10) {
                                ForEach(Array(replay.boardA.enumerated()), id: \.offset) { _, raw in
                                    let card = (0...51).contains(raw) ? PokerCard(raw) : nil
                                    let inCombo = hasWinningCombo && winningSet.contains(raw)
                                    let dimmed = hasWinningCombo && !inCombo
                                    PlayingCardView(
                                        card: card,
                                        width: 72,
                                        height: 104,
                                        dimmed: dimmed,
                                        fourColorDeck: fourColorDeck,
                                        isWinningHighlight: inCombo
                                    )
                                    .offset(y: inCombo ? -6 : 0)
                                }
                            }
                        }
                    }

                    if let boardB = replay.boardB, !boardB.isEmpty {
                        let winSetB = Set(replay.winningCardsB)
                        let hasWinB = !winSetB.isEmpty
                        VStack(spacing: 8) {
                            Text("BOARD B")
                                .font(.system(size: 12, weight: .heavy))
                                .tracking(2)
                                .foregroundColor(PokerColors.gold)
                            HStack(spacing: 10) {
                                ForEach(Array(boardB.enumerated()), id: \.offset) { _, raw in
                                    let card = (0...51).contains(raw) ? PokerCard(raw) : nil
                                    let inCombo = hasWinB && winSetB.contains(raw)
                                    let dimmed = hasWinB && !inCombo
                                    PlayingCardView(
                                        card: card,
                                        width: 72,
                                        height: 104,
                                        dimmed: dimmed,
                                        fourColorDeck: fourColorDeck,
                                        isWinningHighlight: inCombo
                                    )
                                    .offset(y: inCombo ? -6 : 0)
                                }
                            }
                        }
                    }
                }

                // Featured hole cards
                if !featuredHoleCards.isEmpty {
                    VStack(spacing: 8) {
                        Text("\(featuredParticipant?.displayName.uppercased() ?? "HOLE CARDS")")
                            .font(.system(size: 12, weight: .heavy))
                            .tracking(2)
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                        HStack(spacing: 12) {
                            ForEach(Array(featuredHoleCards.enumerated()), id: \.offset) { _, raw in
                                let card = raw.flatMap { (0...51).contains($0) ? PokerCard($0) : nil }
                                let inCombo = hasWinningCombo && raw != nil && winningSet.contains(raw!)
                                let dimmed = hasWinningCombo && !inCombo
                                PlayingCardView(
                                    card: card,
                                    width: featuredHoleCards.count > 2 ? 70 : 84,
                                    height: featuredHoleCards.count > 2 ? 100 : 120,
                                    dimmed: dimmed,
                                    fourColorDeck: fourColorDeck,
                                    isWinningHighlight: inCombo
                                )
                                .offset(y: inCombo ? -6 : 0)
                            }
                        }
                    }
                }

                // Pot callout
                VStack(spacing: 4) {
                    Text("TOTAL POT")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(2.5)
                        .foregroundColor(PokerColors.textMuted)
                    Text(potText)
                        .font(.system(size: 26, weight: .heavy, design: .monospaced))
                        .foregroundColor(PokerColors.gold)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(Color.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(PokerColors.goldSoft, lineWidth: 1.2)
                )

                Spacer(minLength: 8)

                // Footer (strict compliance copy)
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(PokerColors.gold.opacity(0.35))
                        .frame(width: 180, height: 1)
                    Text("Verified Fair Deal • Play Chips (No Cash Value) • acekicker.app")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(.bottom, 30)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 28)
        }
        .frame(width: 540, height: 960)
    }
}

private struct ReplayBoardComboStrip: View {
    let runTag: String?
    let runWinnerLabel: String?
    let runHandLabel: String?
    let handOwnerLabel: String
    let holeCards: [Int?]
    let boardCards: [Int]
    let winningCards: [Int]
    let cardW: CGFloat
    let cardH: CGFloat
    let fourColorDeck: Bool

    var body: some View {
        let winningSet = Set(winningCards)
        let hasWinningCombo = !winningSet.isEmpty

        VStack(alignment: .leading, spacing: 6) {
            if let runTag {
                HStack(spacing: 6) {
                    Text(runTag)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(PokerColors.gold)
                    if let runWinnerLabel, !runWinnerLabel.isEmpty {
                        Text(runWinnerLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                    }
                    if let runHandLabel, !runHandLabel.isEmpty {
                        Text(runHandLabel)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PokerColors.signalGood)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(PokerColors.emeraldAction.opacity(0.22))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .lineLimit(1)
                    }
                }
            }

            if !holeCards.isEmpty || !boardCards.isEmpty {
                HStack(alignment: .bottom, spacing: 10) {
                    if !holeCards.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(handOwnerLabel)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(PokerColors.textMuted)
                                .lineLimit(1)
                            HStack(spacing: 3) {
                                ForEach(Array(holeCards.enumerated()), id: \.offset) { _, raw in
                                    let card = raw.flatMap { (0...51).contains($0) ? PokerCard($0) : nil }
                                    let inCombo = hasWinningCombo && raw != nil && winningSet.contains(raw!)
                                    let dimmed = hasWinningCombo && !inCombo
                                    PlayingCardView(
                                        card: card,
                                        width: cardW,
                                        height: cardH,
                                        dimmed: dimmed,
                                        fourColorDeck: fourColorDeck,
                                        isWinningHighlight: inCombo
                                    )
                                    .offset(y: inCombo ? -3 : 0)
                                }
                            }
                        }
                    }

                    if !holeCards.isEmpty && !boardCards.isEmpty {
                        Rectangle()
                            .fill(PokerColors.surfaceElevated)
                            .frame(width: 1, height: cardH)
                    }

                    if !boardCards.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hasWinningCombo ? "BOARD • BEST 5 HIGHLIGHTED" : "BOARD")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(hasWinningCombo ? PokerColors.gold : PokerColors.textMuted)
                            HStack(spacing: 3) {
                                ForEach(Array(boardCards.enumerated()), id: \.offset) { _, raw in
                                    let card = (0...51).contains(raw) ? PokerCard(raw) : nil
                                    let inCombo = hasWinningCombo && winningSet.contains(raw)
                                    let dimmed = hasWinningCombo && !inCombo
                                    PlayingCardView(
                                        card: card,
                                        width: cardW,
                                        height: cardH,
                                        dimmed: dimmed,
                                        fourColorDeck: fourColorDeck,
                                        isWinningHighlight: inCombo
                                    )
                                    .offset(y: inCombo ? -3 : 0)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ShareHandSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let handId: Int64
    let onDismiss: () -> Void

    @State private var anonymizeNames: Bool = false
    @State private var showSharerHoleCards: Bool = true
    @State private var generating: Bool = false
    @State private var shareUrl: String?
    @State private var copied: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeaderBar(title: "Share Hand", onDismiss: onDismiss)

            Toggle(isOn: $anonymizeNames) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Anonymize player names")
                            .font(.system(size: 15))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Replaces names with Seat 1, Seat 2, etc.")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
                .tint(PokerColors.gold)

                Toggle(isOn: $showSharerHoleCards) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show my hole cards")
                            .font(.system(size: 15))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Include your dealt cards in the shared replay")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
                .tint(PokerColors.gold)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.errorTint)
                }

                Button {
                    createShareLink()
                } label: {
                    HStack {
                        if generating { ProgressView().tint(PokerColors.onGold) }
                        Text(generating ? "Generating Link..." : "Create Share Link")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(PokerColors.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(PokerColors.gold)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(generating)

                if let shareUrl {
                    Divider().overlay(PokerColors.surfaceElevated)

                    Text(shareUrl)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(PokerColors.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                        )

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = shareUrl
                            copied = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.on.doc")
                                    .foregroundColor(PokerColors.gold)
                                Text(copied ? "Copied!" : "Copy Link")
                                    .foregroundColor(PokerColors.textPrimary)
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if let urlObj = URL(string: shareUrl) {
                            ShareLink(item: urlObj, subject: Text("Ace Kicker Hand Replay")) {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.arrow.up")
                                    Text("Share")
                                        .fontWeight(.bold)
                                }
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(PokerColors.emeraldAction)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private func createShareLink() {
        Task {
            generating = true
            errorMessage = nil
            copied = false
            let res = await api.shareHand(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                handId: handId,
                anonymizeNames: anonymizeNames,
                showSharerHoleCards: showSharerHoleCards
            )
            generating = false
            switch res {
            case let .success(resp):
                let cleanPath = resp.path.hasPrefix("/") ? resp.path : "/\(resp.path)"
                let base = canonicalShareBaseUrl(session.serverUrl)
                shareUrl = "\(base)\(cleanPath)"
            case let .failure(err):
                errorMessage = err.localizedDescription.isEmpty ? "Failed to create share link" : err.localizedDescription
            }
        }
    }
}

private struct ReplayFairnessCardView: View {
    let replay: HandReplayView
    let proof: HandFairnessProof?
    let seedProof: SeedCeremonyProof?
    let fourColorDeck: Bool

    @State private var expanded: Bool
    @State private var showTechnical: Bool
    @State private var copiedKind: String?

    private let result: HandFairnessVerificationResult?
    private let seedResult: SeedCeremonyVerificationResult?

    init(
        replay: HandReplayView,
        proof: HandFairnessProof?,
        seedProof: SeedCeremonyProof?,
        fourColorDeck: Bool
    ) {
        self.replay = replay
        self.proof = proof
        self.seedProof = seedProof
        self.fourColorDeck = fourColorDeck
        let check = proof != nil ? verifyHandFairness(replay) : nil
        let seedCheck = seedProof != nil ? verifySeedCeremony(replay) : nil
        self.result = check
        self.seedResult = seedCheck
        let runoutOk = check == nil || check?.status == .verified
        let seedOk = seedCheck == nil || seedCheck?.status == .verified
        _expanded = State(initialValue: !(runoutOk && seedOk))
        _showTechnical = State(initialValue: !(runoutOk && seedOk))
    }

    private var runoutVerified: Bool {
        result == nil || result?.status == .verified
    }

    private var seedVerified: Bool {
        seedResult == nil || seedResult?.status == .verified
    }

    private var verified: Bool {
        runoutVerified && seedVerified
    }

    private var accentColor: Color {
        verified ? PokerColors.signalGood : PokerColors.crimsonFold
    }

    private var verifiedContributors: Int {
        seedResult?.verifiedContributors ?? 0
    }

    private var failureReason: String? {
        if let seedResult, seedResult.status != .verified {
            return seedResult.reason
        }
        return result?.reason
    }

    private var headlineText: String {
        FairDealCopy.replayHeadline(verified: verified)
    }

    private var subtitleText: String {
        FairDealCopy.replaySubtitle(
            verified: verified,
            hasRunoutProof: proof != nil,
            hasSeedProof: seedProof != nil,
            verifiedContributors: verifiedContributors,
            failureReason: failureReason
        )
    }

    private var checklistItems: [(label: String, ok: Bool)] {
        FairDealCopy.replayChecklist(
            runoutVerified: runoutVerified,
            hasRunoutProof: proof != nil,
            seedVerified: seedVerified,
            hasSeedProof: seedProof != nil,
            verifiedContributors: verifiedContributors
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: verified ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(accentColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(headlineText)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(accentColor)
                        Text(subtitleText)
                            .font(.system(size: 11))
                            .foregroundStyle(PokerColors.textMuted)
                            .multilineTextAlignment(.leading)
                    }

                    Spacer()

                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
            .buttonStyle(.plain)

            if expanded {
                Divider().overlay(PokerColors.surfaceElevated)

                // Plain-English verification checklist
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(checklistItems.enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 6) {
                            Image(systemName: item.ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(item.ok ? PokerColors.signalGood : PokerColors.crimsonFold)
                            Text(item.label)
                                .font(.system(size: 11.5))
                                .foregroundStyle(PokerColors.textPrimary)
                        }
                    }
                }

                // Sealed Board Cards visual row
                if let proof, !proof.runoutCards.isEmpty {
                    Text("Sealed Board Cards (\(proof.runoutCards.count) cards)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(Array(proof.runoutCards.enumerated()), id: \.offset) { _, raw in
                                let card = (0...51).contains(raw) ? PokerCard(raw) : nil
                                PlayingCardView(
                                    card: card,
                                    width: 30,
                                    height: 42,
                                    fourColorDeck: fourColorDeck
                                )
                            }
                        }
                    }
                }

                // Nested collapsible Technical Details drawer
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showTechnical.toggle()
                        }
                    } label: {
                        HStack {
                            Text("Technical Details")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PokerColors.textPrimary)
                            Spacer()
                            Image(systemName: showTechnical ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PokerColors.textMuted)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)

                    if showTechnical {
                        Divider().overlay(PokerColors.surfaceElevated)
                        VStack(alignment: .leading, spacing: 8) {
                            if let proof {
                                fairnessMonoBlock(title: "SHA-256 Hash", value: proof.hash, color: PokerColors.gold)
                                fairnessMonoBlock(title: "Salt (256-bit)", value: proof.salt, color: PokerColors.textPrimary)
                                fairnessMonoBlock(title: "Canonical Preimage", value: proof.preimage, color: PokerColors.textPrimary)

                                HStack(spacing: 8) {
                                    Button {
                                        UIPasteboard.general.string = proof.hash
                                        copiedKind = "hash"
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "doc.on.doc")
                                                .foregroundStyle(PokerColors.gold)
                                            Text(copiedKind == "hash" ? "Hash Copied" : "Copy Hash")
                                                .foregroundStyle(PokerColors.textPrimary)
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(PokerColors.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }

                                    Button {
                                        UIPasteboard.general.string = proof.preimage
                                        copiedKind = "preimage"
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "doc.on.doc")
                                                .foregroundStyle(PokerColors.gold)
                                            Text(copiedKind == "preimage" ? "Preimage Copied" : "Copy Preimage")
                                                .foregroundStyle(PokerColors.textPrimary)
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(PokerColors.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                }
                            }

                            if let seedProof, let seedResult {
                                if proof != nil {
                                    Divider().overlay(PokerColors.surfaceElevated)
                                }
                                Text(
                                    seedVerified
                                        ? "Multi-Party Seed Ceremony • Verified (\(seedResult.verifiedContributors)/\(seedResult.totalContributors) players)"
                                        : "Multi-Party Seed Ceremony • Failed (\(seedResult.reason ?? "Mismatch"))"
                                )
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(seedVerified ? PokerColors.signalGood : PokerColors.crimsonFold)

                                fairnessMonoBlock(title: "Server Commit", value: seedProof.serverCommit, color: PokerColors.textPrimary)
                                fairnessMonoBlock(title: "Server Seed (Revealed)", value: seedProof.serverSeed, color: PokerColors.gold)
                                fairnessMonoBlock(title: "Final Mixed Seed (CP_SEED_V1)", value: seedProof.finalSeed, color: PokerColors.textPrimary)

                                ForEach(Array(seedProof.contributions.sorted { $0.seat < $1.seat }.enumerated()), id: \.offset) { _, c in
                                    let statusTag: String = {
                                        if c.verified { return "Verified ✓" }
                                        if c.clientSecret != nil { return "Hash Mismatch (Excluded)" }
                                        return "Timed Out (Excluded)"
                                    }()
                                    let bodyText = c.clientSecret.map { "commit: \(c.clientCommit)\nsecret: \($0)" } ?? "commit: \(c.clientCommit)"
                                    fairnessMonoBlock(
                                        title: "Seat \(c.seat + 1) Commit • \(statusTag)",
                                        value: bodyText,
                                        color: c.verified ? PokerColors.signalGood : PokerColors.textMuted
                                    )
                                }
                            }
                        }
                        .padding(10)
                    }
                }
                .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(PokerColors.surfaceElevated.opacity(0.7), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(accentColor.opacity(0.4), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func fairnessMonoBlock(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

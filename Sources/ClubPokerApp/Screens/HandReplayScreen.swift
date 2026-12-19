import ClubPokerCore
import SwiftUI
import UIKit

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
    @State private var showTextLog: Bool = false

    @State private var stepIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var fastSpeed: Bool = false
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck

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

            ScrollView {
                VStack(spacing: 12) {
                    if let errorMessage {
                        HStack {
                            Text(errorMessage)
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.errorTint)
                            Spacer()
                            Button("Retry") {
                                Task { await loadReplayAsync() }
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                        }
                        .padding(12)
                        .background(PokerColors.crimsonFold.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if loading && replay == nil {
                        ProgressView()
                            .tint(PokerColors.gold)
                            .padding(.vertical, 48)
                    } else if let r = replay {
                        let frame = computeReplayFrame(r, stepCount: stepIndex)

                        topWinnerTile(r)

                        // Visual Table Replay Arena
                        ReplayPokerTableView(
                            replay: r,
                            frame: frame,
                            heroUserId: session.userId,
                            fourColorDeck: fourColorDeck
                        )
                        .frame(height: 360)

                        // Play / Pause / Step / Speed Transport Bar
                        transportBar(frame: frame)

                        // Provably Fair Commit-Reveal Verification Card
                        if r.fairness != nil || r.seedCeremony != nil {
                            ReplayFairnessCardView(
                                replay: r,
                                proof: r.fairness,
                                seedProof: r.seedCeremony,
                                fourColorDeck: fourColorDeck
                            )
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
                        }
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
                .padding(14)
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(handId ?? 0)|\(shareSlug ?? "")|\(session.accessToken)|\(session.serverUrl)") {
            fourColorDeck = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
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
            if replay != nil, effectiveHandId != nil {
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
        let winningHandLabel = r.winningHand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Hand complete" : r.winningHand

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
                Text("\(frame.streetLabel) • \(frame.caption)")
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
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(width: 40, height: 40)
                }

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
            isPlaying = !loaded.timeline.isEmpty
        case let .failure(err):
            errorMessage = err.localizedDescription.isEmpty ? "Failed to load hand replay" : err.localizedDescription
        }
        loading = false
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

private struct ShareHandSheet: View {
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
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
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
            .padding(20)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Share Hand")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDismiss)
                        .foregroundColor(PokerColors.textMuted)
                }
            }
        }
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
                var base = session.serverUrl
                while base.hasSuffix("/") { base.removeLast() }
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

    private var subtitleText: String {
        if verified {
            var parts: [String] = []
            if proof != nil {
                parts.append("SHA-256 runout commitment matches dealt boards")
            }
            if let seedResult {
                parts.append("Multi-party seed verified (\(seedResult.verifiedContributors)/\(seedResult.totalContributors) seats)")
            }
            return parts.joined(separator: " • ")
        }
        if let seedResult, seedResult.status != .verified {
            return seedResult.reason ?? "Seed ceremony verification failed"
        }
        return result?.reason ?? "Commitment check did not pass"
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
                        Text(verified ? "Provably Fair • Verified ✓" : "Fairness Verification Failed")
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

                if let proof {
                    if !proof.runoutCards.isEmpty {
                        Text("Committed Post-Hole-Card Runout (\(proof.runoutCards.count) cards)")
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

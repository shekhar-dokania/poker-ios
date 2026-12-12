import ClubPokerCore
import SwiftUI
import UIKit

struct HandReplayScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let handId: Int64
    let onBack: () -> Void

    @State private var replay: HandReplayView?
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var showShareSheet: Bool = false
    @State private var showTextLog: Bool = false

    @State private var stepIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var fastSpeed: Bool = false
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck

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
                .padding(14)
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(handId)|\(session.accessToken)|\(session.serverUrl)") {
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
            ShareHandSheet(
                api: api,
                session: session,
                handId: handId,
                onDismiss: { showShareSheet = false }
            )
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
                Text("Hand #\(handId) Replay")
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
            if replay != nil {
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
        let res = await api.getHandReplay(serverUrl: session.serverUrl, token: session.accessToken, handId: handId)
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

private struct ReplayPokerTableView: View {
    let replay: HandReplayView
    let frame: ReplayFrame
    let heroUserId: Int64
    let fourColorDeck: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxSeatIdx = max(1, replay.participants.map(\.seat).max() ?? 1)
            let totalSlots = maxSeatIdx >= 6 ? 9 : (maxSeatIdx >= 2 ? 6 : 2)
            let heroSeatNum = replay.participants.first(where: { $0.userId == heroUserId })?.seat ?? 0
            let geom = computeSeatRingGeometry(
                widthDp: Float(w),
                heightDp: Float(h),
                totalSeats: totalSlots
            )
            let isDualReplay = !(replay.boardB?.isEmpty ?? true)
            let cardW: CGFloat = isDualReplay ? 30 : 32
            let cardH: CGFloat = isDualReplay ? 43 : 46
            let dealtCountA = frame.boardA.compactMap { $0 }.count

            ZStack(alignment: .topLeading) {
                // Felt Oval
                ovalTableBackground(width: w, height: h)

                // Center Pot + Community Board + Rabbit Hunt
                VStack(spacing: 6) {
                    Text("POT \(frame.potTotal)")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.6))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                        )

                    HStack(spacing: 3) {
                        if frame.hasBoardB {
                            Text("R1")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundColor(PokerColors.gold)
                                .frame(width: 16)
                        }
                        ForEach(0..<5, id: \.self) { i in
                            let card = i < frame.boardA.count ? frame.boardA[i] : nil
                            let rabbitIdx = i - dealtCountA
                            let rabbit = (card == nil && rabbitIdx >= 0 && rabbitIdx < frame.rabbitHunt.count)
                                ? frame.rabbitHunt[rabbitIdx]
                                : nil
                            if let card {
                                PlayingCardView(
                                    card: card,
                                    width: cardW,
                                    height: cardH,
                                    fourColorDeck: fourColorDeck
                                )
                            } else if let rabbit {
                                PlayingCardView(
                                    card: rabbit,
                                    width: cardW,
                                    height: cardH,
                                    dimmed: true,
                                    fourColorDeck: fourColorDeck
                                )
                            } else {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                                    .frame(width: cardW, height: cardH)
                            }
                        }
                    }

                    if frame.hasBoardB {
                        HStack(spacing: 3) {
                            Text("R2")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundColor(PokerColors.gold)
                                .frame(width: 16)
                            ForEach(0..<5, id: \.self) { i in
                                let card = i < frame.boardB.count ? frame.boardB[i] : nil
                                if let card {
                                    PlayingCardView(
                                        card: card,
                                        width: cardW,
                                        height: cardH,
                                        fourColorDeck: fourColorDeck
                                    )
                                } else {
                                    // Street-aligned spacer for Board 2 Turn/River under Board 1
                                    Spacer().frame(width: cardW, height: cardH)
                                }
                            }
                        }
                    }
                }
                .position(x: w / 2, y: h / 2)

                // Seats + Street Bet Chip Pills
                ForEach(geom.seats, id: \.visualSlot) { pos in
                    let seatIdx = (pos.visualSlot + heroSeatNum) % totalSlots
                    if let st = frame.seats[seatIdx] {
                        let isActing = frame.actingSeat == seatIdx
                        let participantAvatar = replay.participants.first(where: { $0.seat == seatIdx })?.avatarId

                        seatPod(st: st, seatIdx: seatIdx, isActing: isActing, avatarId: participantAvatar, badgeWidth: CGFloat(geom.badgeWidth))
                            .position(x: CGFloat(pos.centerX), y: CGFloat(pos.centerY))

                        if st.streetBet > 0 {
                            let dx = pos.centerX - geom.cx
                            let dy = pos.centerY - geom.cy
                            let betCx = geom.cx + dx * 0.54
                            let betCy = geom.cy + dy * 0.62
                            betChipPill(amount: st.streetBet)
                                .position(x: CGFloat(betCx), y: CGFloat(betCy))
                        }
                    }
                }
            }
        }
    }

    private func ovalTableBackground(width: CGFloat, height: CGFloat) -> some View {
        let padX = width * 0.11
        let padY = height * 0.10
        let ovalW = max(40, width - padX * 2)
        let ovalH = max(40, height - padY * 2)
        let corner = min(ovalW, ovalH) * 0.48

        return ZStack {
            RoundedRectangle(cornerRadius: corner + 12)
                .fill(PokerColors.railWood)
                .frame(width: ovalW + 24, height: ovalH + 24)
            RoundedRectangle(cornerRadius: corner + 3)
                .strokeBorder(PokerColors.goldSoft, lineWidth: 2)
                .frame(width: ovalW + 6, height: ovalH + 6)
            RoundedRectangle(cornerRadius: corner)
                .fill(
                    RadialGradient(
                        colors: [PokerColors.feltCenter, PokerColors.feltEdge],
                        center: .center,
                        startRadius: 0,
                        endRadius: max(ovalW, ovalH) * 0.65
                    )
                )
                .frame(width: ovalW, height: ovalH)
        }
        .position(x: width / 2, y: height / 2)
    }

    private func seatPod(
        st: ReplaySeatState,
        seatIdx: Int,
        isActing: Bool,
        avatarId: String?,
        badgeWidth: CGFloat
    ) -> some View {
        VStack(spacing: 2) {
            if st.wonAmount > 0 {
                Text("+\(st.wonAmount)")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(PokerColors.emeraldAction)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
            } else if let actionLabel = st.actionLabel {
                let badgeColor: Color = {
                    if actionLabel.hasPrefix("FOLD") || actionLabel.hasPrefix("AUTO FOLD") { return PokerColors.crimsonFold }
                    if actionLabel.hasPrefix("RAISE") || actionLabel.hasPrefix("BET") { return PokerColors.emeraldAction }
                    if actionLabel.hasPrefix("CALL") { return PokerColors.callSlate }
                    return Color(hex: 0x475569)
                }()
                Text(actionLabel)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(badgeColor)
                    .clipShape(Capsule())
            }

            if !st.holeCards.isEmpty {
                HStack(spacing: 2) {
                    ForEach(Array(st.holeCards.enumerated()), id: \.offset) { _, card in
                        PlayingCardView(
                            card: card,
                            width: 24,
                            height: 34,
                            fourColorDeck: fourColorDeck
                        )
                    }
                }
            }

            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    PokerAvatarBadge(
                        avatarId: avatarId,
                        displayName: st.displayName,
                        size: 26,
                        borderColor: st.wonAmount > 0 ? PokerColors.gold : (isActing ? PokerColors.signalGood : nil)
                    )
                    VStack(spacing: 1) {
                        Text(st.displayName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        Text("\(st.stack)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(PokerColors.gold)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0x0B1C16).opacity(0.87))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(
                                st.wonAmount > 0 ? PokerColors.gold : (isActing ? PokerColors.signalGood : PokerColors.surfaceElevated),
                                lineWidth: (st.wonAmount > 0 || isActing) ? 1.5 : 1
                            )
                    )
                }

                if replay.dealerSeat == seatIdx {
                    Text("D")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundColor(.black)
                        .frame(width: 15, height: 15)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
                        .offset(x: 5, y: -5)
                }
            }
        }
        .frame(width: max(badgeWidth, 72))
        .opacity(st.folded ? 0.45 : 1.0)
    }

    private func betChipPill(amount: Int64) -> some View {
        HStack(spacing: 3) {
            ZStack {
                Circle()
                    .fill(PokerColors.gold)
                    .frame(width: 10, height: 10)
                Circle()
                    .strokeBorder(Color.white, lineWidth: 1)
                    .frame(width: 5, height: 5)
            }
            Text("\(amount)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(PokerColors.deepBg.opacity(0.85))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.7), lineWidth: 1))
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
                            ShareLink(item: urlObj, subject: Text("Club Poker Hand #\(handId)")) {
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
            .navigationTitle("Share Hand #\(handId)")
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

import ClubPokerCore
import SwiftUI
import UIKit

private struct HandStoryPreview: Identifiable {
    let id = UUID()
    let handId: Int64
    let image: UIImage
    let url: URL
}

private struct HandStoryCardPreviewView: View {
    let preview: HandStoryPreview
    let onDismiss: () -> Void

    @State private var showShareSheet = false
    @State private var copied = false

    var body: some View {
        ZStack {
            PokerColors.deepBg.ignoresSafeArea()

            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Story Card")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Hand #\(preview.handId) • 9:16 Preview")
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundColor(PokerColors.gold)
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(PokerColors.surfaceElevated, in: Circle())
                            .overlay(Circle().strokeBorder(PokerColors.borderSubtle, lineWidth: 1))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("story_preview_close_btn")
                    .accessibilityLabel("Close story card preview")
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                Image(uiImage: preview.image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(PokerColors.borderGold, lineWidth: 1.2)
                    )
                    .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 10)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("story_preview_image")

                HStack(spacing: 12) {
                    PokerSecondaryButton(
                        copied ? "Copied!" : "Copy",
                        systemImage: copied ? "checkmark" : "doc.on.doc",
                        accentColor: copied ? PokerColors.signalGood : PokerColors.textPrimary
                    ) {
                        UIPasteboard.general.image = preview.image
                        withAnimation(.easeInOut(duration: 0.16)) {
                            copied = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                copied = false
                            }
                        }
                    }
                    .accessibilityIdentifier("story_preview_copy_btn")

                    PokerPrimaryButton(
                        "Share",
                        systemImage: "square.and.arrow.up"
                    ) {
                        showShareSheet = true
                    }
                    .accessibilityIdentifier("story_preview_share_btn")
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ActivityShareSheet(items: [preview.url])
        }
    }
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
    @State private var bookmarked: Bool = false
    @State private var bookmarkBusy: Bool = false
    @State private var errorMessage: String?
    @State private var showShareSheet: Bool = false
    @State private var storyPreview: HandStoryPreview?
    @State private var showTextLog: Bool = false

    @State private var stepIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var fastSpeed: Bool = false
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
    @State private var displayInBigBlinds: Bool = UserPreferencesStore().loadDisplayPrefs().displayInBigBlinds

    private var effectiveHandId: Int64? {
        replay?.handId ?? handId
    }

    private var isSharedReplay: Bool {
        !((shareSlug ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var totalSteps: Int {
        replay?.timeline.count ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            PokerHairlineDivider()

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    actionLabel: replay == nil ? "Retry" : nil,
                    onAction: replay == nil ? { Task { await loadReplayAsync() } } : nil,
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
                .pokerSheetChrome()
            }
        }
        .fullScreenCover(item: $storyPreview) { preview in
            HandStoryCardPreviewView(
                preview: preview,
                onDismiss: { storyPreview = nil }
            )
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 4) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(isSharedReplay ? "Shared Hand Replay" : "Hand Replay")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let r = replay {
                    Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind) • Pot \(r.totalPot)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundColor(PokerColors.goldBright)
                        .lineLimit(1)
                } else {
                    Text("Loading hand...")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.gold)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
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
                    .foregroundColor(PokerColors.goldBright)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 32)
                    .background(PokerColors.gold.opacity(0.14), in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("replay_share_story_btn")
                .accessibilityLabel("Share story card")

                if !isSharedReplay {
                    Button {
                        toggleBookmark()
                    } label: {
                        Image(systemName: bookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(bookmarked ? PokerColors.goldBright : PokerColors.textMuted)
                            .frame(width: 34, height: 44)
                            .contentShape(Rectangle())
                    }
                    .disabled(bookmarkBusy)
                    .accessibilityIdentifier("replay_bookmark_btn")
                    .accessibilityLabel(bookmarked ? "Remove bookmark" : "Bookmark hand")
                }

                Button {
                    showShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 34, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Share hand")
            }
            Button {
                Task { await loadReplayAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(loading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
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
        let isShowdown = trimmedHand.caseInsensitiveCompare("Won without showdown") != .orderedSame || revealedCount >= 2
        let replayVariant: GameVariant = {
            let trimmed = r.variant.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if trimmed == "PLO5" ||
                r.participants.contains(where: { p in p.holeCards.compactMap { $0 }.filter { (0...51).contains($0) }.count >= 5 })
            {
                return .plo5
            }
            if trimmed == "PLO4" ||
                trimmed == "PLO" ||
                r.participants.contains(where: { p in p.holeCards.compactMap { $0 }.filter { (0...51).contains($0) }.count >= 4 })
            {
                return .plo4
            }
            return .nlh
        }()
        let replayBoardA = r.boardA.filter { (0...51).contains($0) }.map { PokerCard($0) }
        let replayBoardB = (r.boardB ?? []).filter { (0...51).contains($0) }.map { PokerCard($0) }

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

        let run1EvalLabel: String? = {
            let validWinnerHole = (run1Winner?.holeCards ?? []).compactMap { $0 }.filter { (0...51).contains($0) }
            guard isShowdown, validWinnerHole.count >= 2, replayBoardA.count >= 3 else { return nil }
            return PokerHandEvaluator.evaluateLabel(
                holeCards: validWinnerHole.map { PokerCard($0) },
                boardA: replayBoardA,
                variant: replayVariant
            )
        }()
        let run2EvalLabel: String? = {
            let validWinnerHole = (run2Winner?.holeCards ?? []).compactMap { $0 }.filter { (0...51).contains($0) }
            guard isRunItTwice, isShowdown, validWinnerHole.count >= 2, replayBoardB.count >= 3 else { return nil }
            return PokerHandEvaluator.evaluateLabel(
                holeCards: validWinnerHole.map { PokerCard($0) },
                boardA: replayBoardB,
                variant: replayVariant
            )
        }()
        let winningHandLabel: String = {
            if let run1EvalLabel, !run1EvalLabel.isEmpty { return run1EvalLabel }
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
        let winningHandBLabel = (run2EvalLabel.flatMap { $0.isEmpty ? nil : $0 }) ?? r.winningHandB ?? "Showdown"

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

        PokerSurfaceCard(accentBorder: true, cornerRadius: 16, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(winnerHeadline)
                        .font(.system(size: 17, weight: .heavy).monospacedDigit())
                        .foregroundColor(PokerColors.goldBright)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    HStack(spacing: 8) {
                        if isRunItTwice {
                            PokerStatusPill(
                                text: "RUN IT TWICE",
                                tone: .gold,
                                systemImage: "repeat"
                            )
                        } else {
                            PokerStatusPill(
                                text: winningHandLabel,
                                tone: .live,
                                systemImage: "trophy.fill"
                            )
                        }
                        Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind)")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(PokerColors.textMuted)
                            .fixedSize(horizontal: true, vertical: false)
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
                    PokerHairlineDivider()
                    ReplayBoardComboStrip(
                        runTag: "RUN 2",
                        runWinnerLabel: run2Title,
                        runHandLabel: winningHandBLabel,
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
                    PokerHairlineDivider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OTHER HANDS")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(PokerColors.textMuted)

                        ForEach(otherVisibleHands, id: \.seat) { loser in
                            let loserValidHole = loser.holeCards.compactMap { $0 }.filter { (0...51).contains($0) }
                            let loserEvalLabel: String? = (loserValidHole.count >= 2 && replayBoardA.count >= 3)
                                ? PokerHandEvaluator.evaluateLabel(
                                    holeCards: loserValidHole.map { PokerCard($0) },
                                    boardA: replayBoardA,
                                    variant: replayVariant
                                )
                                : nil
                            let handCat = (loserEvalLabel.flatMap { $0.isEmpty ? nil : $0 }) ?? seatShowdownCategory[loser.seat]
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
                                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                                    .foregroundColor(deltaColor)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }

    private func transportBar(frame: ReplayFrame) -> some View {
        PokerSurfaceCard(accentBorder: false, cornerRadius: 16, padding: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    if totalSteps > 0 {
                        PokerStatusPill(
                            text: frame.streetLabel.uppercased(),
                            tone: .gold
                        )
                    }
                    Text(totalSteps == 0 ? "Summary only (no action steps)" : frame.caption)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(stepIndex) / \(totalSteps)")
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .foregroundColor(PokerColors.goldBright)
                        .lineLimit(1)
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
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(totalSteps > 0 ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.4))
                            .frame(width: 44, height: 44)
                            .background(PokerColors.surfaceElevated.opacity(0.6), in: Circle())
                            .overlay(Circle().strokeBorder(PokerColors.borderSubtle, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .disabled(totalSteps == 0)

                    Spacer()

                    Button {
                        isPlaying = false
                        stepIndex = max(0, stepIndex - 1)
                    } label: {
                        Image(systemName: "chevron.left.to.line")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(stepIndex > 0 ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.4))
                            .frame(width: 44, height: 44)
                            .background(PokerColors.surfaceElevated.opacity(0.6), in: Circle())
                            .overlay(Circle().strokeBorder(PokerColors.borderSubtle, lineWidth: 1))
                            .contentShape(Circle())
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
                                .fill(
                                    LinearGradient(
                                        colors: [PokerColors.goldBright, PokerColors.gold],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: 54, height: 54)
                                .shadow(color: PokerColors.gold.opacity(totalSteps > 0 ? 0.34 : 0), radius: 8, y: 2)
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 21, weight: .bold))
                                .foregroundColor(PokerColors.onGold)
                                .offset(x: isPlaying ? 0 : 1.5)
                        }
                        .contentShape(Circle())
                    }
                    .disabled(totalSteps == 0)
                    .opacity(totalSteps > 0 ? 1.0 : 0.45)

                    Spacer()

                    Button {
                        isPlaying = false
                        stepIndex = min(totalSteps, stepIndex + 1)
                    } label: {
                        Image(systemName: "chevron.right.to.line")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(stepIndex < totalSteps ? PokerColors.textPrimary : PokerColors.textMuted.opacity(0.4))
                            .frame(width: 44, height: 44)
                            .background(PokerColors.surfaceElevated.opacity(0.6), in: Circle())
                            .overlay(Circle().strokeBorder(PokerColors.borderSubtle, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .disabled(stepIndex >= totalSteps)

                    Spacer()

                    Button {
                        fastSpeed.toggle()
                    } label: {
                        Text(fastSpeed ? "2x" : "1x")
                            .font(.system(size: 13.5, weight: .heavy).monospacedDigit())
                            .foregroundColor(PokerColors.goldBright)
                            .frame(width: 44, height: 44)
                            .background(
                                fastSpeed ? PokerColors.gold.opacity(0.20) : PokerColors.surfaceElevated.opacity(0.6),
                                in: Circle()
                            )
                            .overlay(
                                Circle().strokeBorder(
                                    fastSpeed ? PokerColors.borderGold : PokerColors.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                            .contentShape(Circle())
                    }
                }
            }
        }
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
                                    .font(.system(size: 10.5, weight: isChipSelected ? .bold : .medium).monospacedDigit())
                                    .foregroundColor(isChipSelected ? PokerColors.goldBright : PokerColors.textPrimary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule().fill(
                                            isChipSelected
                                                ? PokerColors.gold.opacity(0.22)
                                                : accent.opacity(0.24)
                                        )
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            isChipSelected ? PokerColors.borderGold : accent.opacity(0.75),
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
            bookmarked = loaded.bookmarked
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

    private func toggleBookmark() {
        guard let targetHandId = effectiveHandId, !bookmarkBusy, !isSharedReplay else { return }
        let prev = bookmarked
        let next = !prev
        bookmarked = next
        replay?.bookmarked = next
        bookmarkBusy = true
        errorMessage = nil
        Task {
            let res = next
                ? await api.bookmarkHand(serverUrl: session.serverUrl, token: session.accessToken, handId: targetHandId)
                : await api.unbookmarkHand(serverUrl: session.serverUrl, token: session.accessToken, handId: targetHandId)
            bookmarkBusy = false
            switch res {
            case let .success(confirmed):
                bookmarked = confirmed
                replay?.bookmarked = confirmed
            case let .failure(err):
                bookmarked = prev
                replay?.bookmarked = prev
                if !isBenignCancellationError(err) {
                    errorMessage = err.userFriendlyMessage(
                        fallback: next ? "Unable to save bookmark." : "Unable to remove bookmark."
                    )
                }
            }
        }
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
            storyPreview = HandStoryPreview(handId: r.handId, image: image, url: url)
        } catch {
            errorMessage = "Could not save story card image."
        }
    }
}

private struct HandStoryCardView: View {
    let replay: HandReplayView
    let heroUserId: Int64
    let fourColorDeck: Bool

    private let goldGradient = LinearGradient(
        colors: [Color(hex: 0xFDE69C), Color(hex: 0xD9B25F), Color(hex: 0xA87F2E)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        let data = HandStoryCardData.from(replay: replay, heroUserId: heroUserId)
        let isRit = data.hasBoardB
        let isPlo = data.featuredHoleCards.count >= 4
        let winAll = data.winningCardsA.union(data.winningCardsB)
        let hasRunnerUp = data.runnerUpName != nil && !data.runnerUpHoleCards.isEmpty

        ZStack {
            // 1. Broadcast emerald-to-obsidian background
            LinearGradient(
                colors: [Color(hex: 0x0F4635), Color(hex: 0x09241B), Color(hex: 0x040B09)],
                startPoint: .top,
                endPoint: .bottom
            )

            // Overhead spotlight cone
            Path { path in
                path.move(to: CGPoint(x: 150, y: 0))
                path.addLine(to: CGPoint(x: 390, y: 0))
                path.addLine(to: CGPoint(x: 540, y: 540))
                path.addLine(to: CGPoint(x: 0, y: 540))
                path.closeSubpath()
            }
            .fill(
                RadialGradient(
                    colors: [Color(hex: 0x2AD695).opacity(0.32), Color(hex: 0x0F4635).opacity(0.08), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.28),
                    startRadius: 10,
                    endRadius: 340
                )
            )

            // Curved poker felt rail arc
            Ellipse()
                .fill(Color(hex: 0x0B3326).opacity(0.55))
                .frame(width: 680, height: 460)
                .overlay(
                    Ellipse()
                        .strokeBorder(goldGradient.opacity(0.45), lineWidth: 5)
                )
                .overlay(
                    Ellipse()
                        .strokeBorder(Color(hex: 0x34D399).opacity(0.18), lineWidth: 2)
                        .padding(16)
                )
                .position(x: 270, y: 545)

            // Outer gold rounded border
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(goldGradient.opacity(0.6), lineWidth: 2)
                .padding(16)

            // Content stack
            VStack(spacing: isRit ? 12 : 16) {
                // 2. Top broadcast ribbon + stakes line
                VStack(spacing: isRit ? 7 : 10) {
                    Text(data.headlineRibbon)
                        .font(.system(size: isRit ? 14 : 15.5, weight: .black))
                        .tracking(1.3)
                        .foregroundColor(Color(hex: 0x171204))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 22)
                        .frame(height: isRit ? 34 : 38)
                        .background(goldGradient, in: Capsule())

                    Text(data.stakesLine)
                        .font(.system(size: 14, weight: .bold))
                        .tracking(1.4)
                        .foregroundColor(Color(hex: 0xB7CEC4))
                        .lineLimit(1)
                }
                .padding(.top, isRit ? 28 : 42)

                // 3. Winner + Monumental Gold-Gradient Pot Burst + Hand Rank Pill
                VStack(spacing: isRit ? 4 : 6) {
                    Text(data.winnerDisplayName.uppercased())
                        .font(.system(size: isRit ? 28 : 36, weight: .black))
                        .tracking(0.8)
                        .foregroundColor(Color(hex: 0xF6F9F7))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(.horizontal, 36)

                    Text(data.potChipsFormatted)
                        .font(.system(size: isRit ? 42 : 50, weight: .black))
                        .foregroundStyle(goldGradient)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    Text(data.potSubtitle)
                        .font(.system(size: isRit ? 12.5 : 13.5, weight: .heavy))
                        .tracking(2.0)
                        .foregroundColor(Color(hex: 0x9FB8AE))

                    Text(data.handRankLabel.uppercased())
                        .font(.system(size: isRit ? 13 : 15, weight: .black))
                        .tracking(0.9)
                        .foregroundColor(Color(hex: 0x4ADE80))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 20)
                        .frame(height: isRit ? 32 : 38)
                        .background(Color(hex: 0x0B3B2B), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(Color(hex: 0x34D399), lineWidth: 1.8)
                        )
                        .padding(.top, isRit ? 4 : 8)
                }

                // 4. Fanned Winner Hole Cards
                if !data.featuredHoleCards.isEmpty {
                    let count = data.featuredHoleCards.count
                    let isFiveCard = count >= 5
                    let mid = Double(count - 1) / 2.0
                    let cardW: CGFloat = isRit ? (isFiveCard ? 60 : (isPlo ? 68 : 78)) : (isFiveCard ? 70 : (isPlo ? 80 : 96))
                    let cardH: CGFloat = isRit ? (isFiveCard ? 85 : (isPlo ? 96 : 110)) : (isFiveCard ? 100 : (isPlo ? 114 : 136))
                    let gap: CGFloat = isFiveCard ? 6 : (isPlo ? 10 : 14)
                    let hasWin = !winAll.isEmpty
                    HStack(spacing: gap) {
                        ForEach(Array(data.featuredHoleCards.enumerated()), id: \.offset) { idx, raw in
                            let inCombo = hasWin && winAll.contains(raw)
                            let dimmed = hasWin && !inCombo
                            let angle = (Double(idx) - mid) * (count > 2 ? 4.5 : 6.5)
                            let dy = abs(Double(idx) - mid) * (count > 2 ? 4 : 5)
                            StoryPlayingCardView(
                                card: PokerCard(raw),
                                width: cardW,
                                height: cardH,
                                dimmed: dimmed,
                                fourColorDeck: fourColorDeck,
                                isWinningHighlight: inCombo
                            )
                            .shadow(color: .black.opacity(0.45), radius: 6, x: 1, y: 6)
                            .offset(y: CGFloat(dy) + (inCombo ? -7 : 0))
                            .rotationEffect(.degrees(angle))
                        }
                    }
                    .padding(.top, isRit ? 6 : 12)
                }

                // Runner-Up VS Showdown Dock
                if hasRunnerUp, let runnerName = data.runnerUpName {
                    let isRunnerFive = data.runnerUpHoleCards.count >= 5
                    let isRunnerPlo = data.runnerUpHoleCards.count >= 4
                    HStack(spacing: 10) {
                        Text("VS")
                            .font(.system(size: 12, weight: .black))
                            .foregroundColor(Color(hex: 0x171204))
                            .frame(width: 34, height: 26)
                            .background(Color(hex: 0xD9B25F), in: Capsule())

                        HStack(spacing: isRunnerFive ? 2.5 : 4) {
                            ForEach(Array(data.runnerUpHoleCards.enumerated()), id: \.offset) { _, raw in
                                MiniStoryPlayingCardView(
                                    card: PokerCard(raw),
                                    width: isRunnerFive ? 21 : (isRunnerPlo ? 24 : 28),
                                    height: isRunnerFive ? 30 : (isRunnerPlo ? 34 : 40),
                                    fourColorDeck: fourColorDeck
                                )
                            }
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            let extra = data.extraShowdownOpponents > 0 ? " (+\(data.extraShowdownOpponents))" : ""
                            Text("\(runnerName)\(extra)")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(Color(hex: 0xF6F9F7))
                                .lineLimit(1)
                            if !data.runnerUpHandLabel.isEmpty {
                                Text(data.runnerUpHandLabel)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(Color(hex: 0x9FB8AE))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 452, height: isRit ? 56 : 62)
                    .background(Color(hex: 0x061410).opacity(0.86), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color(hex: 0xD9B25F).opacity(0.42), lineWidth: 1.4)
                    )
                }

                // 5. Community Board(s)
                if isRit {
                    VStack(spacing: 16) {
                        if !data.boardA.isEmpty {
                            storyBoardRow(
                                label: "BOARD A \u{2022} RUN 1",
                                cards: data.boardA,
                                winningSet: data.winningCardsA,
                                cardW: 64,
                                cardH: 90,
                                gap: 9
                            )
                        }
                        if !data.boardB.isEmpty {
                            storyBoardRow(
                                label: "BOARD B \u{2022} RUN 2",
                                cards: data.boardB,
                                winningSet: data.winningCardsB,
                                cardW: 64,
                                cardH: 90,
                                gap: 9
                            )
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        if !data.boardA.isEmpty {
                            storyBoardRow(
                                label: "COMMUNITY BOARD",
                                cards: data.boardA,
                                winningSet: data.winningCardsA,
                                cardW: 76,
                                cardH: 108,
                                gap: 10
                            )
                        }
                        if let actionLine = data.actionLine, !actionLine.isEmpty {
                            Text(actionLine)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(Color(hex: 0xB7CEC4))
                                .lineLimit(1)
                                .padding(.top, 6)
                        }
                    }
                }

                Spacer(minLength: 4)

                // 6. Promotional Ace Kicker Brand Card Footer
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\u{2660} ACE KICKER")
                            .font(.system(size: 22, weight: .black))
                            .tracking(2.2)
                            .foregroundStyle(goldGradient)
                        Text("Private Poker Nights \u{2022} Verified Fair Deal")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(Color(hex: 0xC4D8D0))
                        Text("Play Chips \u{2022} No Cash Value")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(Color(hex: 0x8FA99F))
                    }
                    Spacer(minLength: 4)
                    Text("acekicker.app")
                        .font(.system(size: 14, weight: .black))
                        .foregroundColor(Color(hex: 0x171204))
                        .frame(width: 138, height: 42)
                        .background(goldGradient, in: Capsule())
                }
                .padding(.horizontal, 22)
                .frame(width: 484, height: 94)
                .background(Color(hex: 0x050F0C).opacity(0.95), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(goldGradient.opacity(0.52), lineWidth: 1.5)
                )
                .padding(.bottom, 30)
            }
        }
        .frame(width: 540, height: 960)
        .clipped()
    }

    private func storyBoardRow(
        label: String,
        cards: [Int],
        winningSet: Set<Int>,
        cardW: CGFloat,
        cardH: CGFloat,
        gap: CGFloat
    ) -> some View {
        let hasWin = !winningSet.isEmpty
        return VStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12.5, weight: .heavy))
                .tracking(2.0)
                .foregroundColor(Color(hex: 0xD9B25F))
            HStack(spacing: gap) {
                ForEach(Array(cards.enumerated()), id: \.offset) { _, raw in
                    let inCombo = hasWin && winningSet.contains(raw)
                    let dimmed = hasWin && !inCombo
                    StoryPlayingCardView(
                        card: PokerCard(raw),
                        width: cardW,
                        height: cardH,
                        dimmed: dimmed,
                        fourColorDeck: fourColorDeck,
                        isWinningHighlight: inCombo
                    )
                    .shadow(color: .black.opacity(0.45), radius: 5, x: 1, y: 5)
                    .offset(y: inCombo ? -6 : 0)
                }
            }
        }
    }
}

private struct StoryPlayingCardView: View {
    let card: PokerCard
    let width: CGFloat
    let height: CGFloat
    var dimmed: Bool = false
    var fourColorDeck: Bool = true
    var isWinningHighlight: Bool = false

    private var suitColor: Color {
        if fourColorDeck {
            switch card.suitIndex {
            case 0: return Color(hex: 0x16803C) // Clubs emerald
            case 1: return Color(hex: 0x1D4ED8) // Diamonds royal blue
            case 2: return Color(hex: 0xC81E1E) // Hearts crimson
            default: return Color(hex: 0x14171A) // Spades obsidian
            }
        }
        return card.isRed ? Color(hex: 0xC81E1E) : Color(hex: 0x14171A)
    }

    var body: some View {
        let cornerRadius = max(width * 0.11, 5)
        let stockColors: [Color] = dimmed
            ? [Color(hex: 0xD5D9D7), Color(hex: 0xC1C7C4)]
            : [Color.white, Color(hex: 0xFAF8F2), Color(hex: 0xEDEAE0)]

        ZStack {
            if isWinningHighlight {
                RoundedRectangle(cornerRadius: cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(Color(hex: 0xF5D37A).opacity(0.94), lineWidth: 3.5)
                    .padding(-3)
            }

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(LinearGradient(colors: stockColors, startPoint: .topLeading, endPoint: .bottomTrailing))

            if !dimmed {
                RoundedRectangle(cornerRadius: max(cornerRadius - 1, 3), style: .continuous)
                    .strokeBorder(Color.white.opacity(0.66), lineWidth: 1)
                    .padding(1.5)
            }

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(isWinningHighlight ? Color(hex: 0xD9B25F) : Color.black.opacity(0.16), lineWidth: isWinningHighlight ? 2.4 : 1.2)

            // Dual corner indices (top-left + 180-degree rotated bottom-right)
            cornerIndex
            cornerIndex
                .rotationEffect(.degrees(180))

            // Authentic center artwork
            switch card.rankIndex {
            case 12:
                aceCenter
            case 9, 10, 11:
                courtCardFace
            default:
                pipLayout
            }
        }
        .frame(width: width, height: height)
    }

    private var cornerIndex: some View {
        VStack(spacing: 1) {
            Text(card.rankText)
                .font(.system(size: width * 0.205, weight: .bold, design: .serif))
                .foregroundColor(suitColor)
                .scaleEffect(x: card.rankIndex == 8 ? 0.80 : 1.0, y: 1.0)
                .lineLimit(1)
                .fixedSize()
            SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: width * 0.135)
        }
        .position(x: width * 0.135, y: height * 0.185)
    }

    private var aceCenter: some View {
        let size = width * 0.48
        return ZStack {
            SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: size)
            if card.suitIndex == 3 {
                // Iconic gold filigree accent on the Ace of Spades
                Rectangle()
                    .strokeBorder(Color(hex: 0xD4A43A), lineWidth: max(width * 0.022, 1.4))
                    .frame(width: size * 0.24, height: size * 0.24)
                    .rotationEffect(.degrees(45))
                Circle()
                    .fill(Color(hex: 0xD4A43A))
                    .frame(width: size * 0.09, height: size * 0.09)
            }
        }
        .position(x: width * 0.50, y: height * 0.50)
    }

    private var pipLayout: some View {
        let specs = storyCardPipSpecs(rankIndex: card.rankIndex)
        let pipSize: CGFloat = {
            if card.rankIndex <= 4 { return width * 0.205 }
            if card.rankIndex <= 6 { return width * 0.185 }
            return width * 0.160
        }()
        return ZStack {
            ForEach(Array(specs.enumerated()), id: \.offset) { _, spec in
                SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: pipSize)
                    .rotationEffect(.degrees(spec.inverted ? 180 : 0))
                    .position(x: width * CGFloat(spec.x), y: height * CGFloat(spec.y))
            }
        }
    }

    private var courtCardFace: some View {
        let panelW = width * 0.57
        let panelH = height * 0.75
        let gold = Color(hex: 0xD9A73E)
        let goldDark = Color(hex: 0x8B6214)
        let miniSuit = width * 0.11

        return ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(dimmed ? Color(hex: 0xC7CCC9) : Color(hex: 0xF6EFE0))

            // Subtle diagonal royal tint band + top/bottom gold banner bars
            Path { path in
                path.move(to: CGPoint(x: 0, y: panelH * 0.72))
                path.addLine(to: CGPoint(x: panelW, y: panelH * 0.18))
                path.addLine(to: CGPoint(x: panelW, y: panelH * 0.44))
                path.addLine(to: CGPoint(x: 0, y: panelH * 0.96))
                path.closeSubpath()
            }
            .fill(suitColor.opacity(0.07))

            VStack(spacing: 0) {
                Rectangle().fill(Color(hex: 0xD4A43A).opacity(0.22)).frame(height: panelH * 0.085)
                Spacer()
                Rectangle().fill(Color(hex: 0xD4A43A).opacity(0.22)).frame(height: panelH * 0.085)
            }

            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(suitColor.opacity(0.45), lineWidth: 1.1)
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(Color(hex: 0xC99D38).opacity(0.65), lineWidth: 0.9)
                .padding(2.5)

            // Opposing inner corner mini suits
            SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: miniSuit)
                .position(x: panelW - miniSuit * 0.72, y: panelH * 0.165)
            SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: miniSuit)
                .rotationEffect(.degrees(180))
                .position(x: miniSuit * 0.72, y: panelH * 0.835)

            // Heraldic centerpiece
            if card.rankIndex == 11 {
                // King: 3-peak gold crown + center suit + diamond ornament
                ZStack {
                    StoryCrownShape()
                        .fill(gold)
                    StoryCrownShape()
                        .stroke(goldDark, lineWidth: 1.0)
                    Circle()
                        .fill(Color(hex: 0xC81E1E))
                        .frame(width: panelW * 0.10, height: panelW * 0.10)
                        .offset(y: panelH * 0.05)
                }
                .frame(width: panelW * 0.62, height: panelH * 0.21)
                .position(x: panelW * 0.50, y: panelH * 0.295)

                SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: width * 0.30)
                    .position(x: panelW * 0.50, y: panelH * 0.57)

                Rectangle()
                    .fill(gold)
                    .overlay(Rectangle().stroke(goldDark, lineWidth: 0.9))
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(45))
                    .position(x: panelW * 0.50, y: panelH * 0.82)
            } else if card.rankIndex == 10 {
                // Queen: 5-peak coronet tiara + gold-ringed suit + diamond ornament
                ZStack {
                    StoryCoronetShape()
                        .fill(gold)
                    StoryCoronetShape()
                        .stroke(goldDark, lineWidth: 1.0)
                }
                .frame(width: panelW * 0.64, height: panelH * 0.19)
                .position(x: panelW * 0.50, y: panelH * 0.305)

                ZStack {
                    Circle()
                        .strokeBorder(goldDark.opacity(0.67), lineWidth: 1.2)
                        .frame(width: width * 0.39, height: width * 0.39)
                    SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: width * 0.28)
                }
                .position(x: panelW * 0.50, y: panelH * 0.56)

                Rectangle()
                    .fill(gold)
                    .overlay(Rectangle().stroke(goldDark, lineWidth: 0.9))
                    .frame(width: 8, height: 8)
                    .rotationEffect(.degrees(45))
                    .position(x: panelW * 0.50, y: panelH * 0.83)
            } else {
                // Jack: heraldic shield framing center suit
                ZStack {
                    StoryShieldShape()
                        .fill(gold.opacity(0.20))
                    StoryShieldShape()
                        .stroke(gold, lineWidth: 1.6)
                    SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: width * 0.28)
                        .offset(y: panelH * 0.02)
                }
                .frame(width: panelW * 0.68, height: panelH * 0.50)
                .position(x: panelW * 0.50, y: panelH * 0.50)
            }
        }
        .frame(width: panelW, height: panelH)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .position(x: width * 0.50, y: height * 0.50)
    }
}

private struct StoryCrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: w * 0.04, y: h * 0.22))
        p.addLine(to: CGPoint(x: w * 0.28, y: h * 0.62))
        p.addLine(to: CGPoint(x: w * 0.50, y: 0))
        p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.62))
        p.addLine(to: CGPoint(x: w * 0.96, y: h * 0.22))
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

private struct StoryCoronetShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.04, y: h))
        p.addLine(to: CGPoint(x: 0, y: h * 0.36))
        p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.66))
        p.addLine(to: CGPoint(x: w * 0.26, y: h * 0.18))
        p.addLine(to: CGPoint(x: w * 0.40, y: h * 0.56))
        p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.06))
        p.addLine(to: CGPoint(x: w * 0.60, y: h * 0.56))
        p.addLine(to: CGPoint(x: w * 0.74, y: h * 0.18))
        p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.66))
        p.addLine(to: CGPoint(x: w, y: h * 0.36))
        p.addLine(to: CGPoint(x: w * 0.96, y: h))
        p.closeSubpath()
        return p
    }
}

private struct StoryShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: w, y: 0))
        p.addLine(to: CGPoint(x: w, y: h * 0.55))
        p.addQuadCurve(to: CGPoint(x: w * 0.50, y: h), control: CGPoint(x: w, y: h * 0.85))
        p.addQuadCurve(to: CGPoint(x: 0, y: h * 0.55), control: CGPoint(x: 0, y: h * 0.85))
        p.closeSubpath()
        return p
    }
}

private struct MiniStoryPlayingCardView: View {
    let card: PokerCard
    let width: CGFloat
    let height: CGFloat
    let fourColorDeck: Bool

    private var suitColor: Color {
        if fourColorDeck {
            switch card.suitIndex {
            case 0: return Color(hex: 0x16803C)
            case 1: return Color(hex: 0x1D4ED8)
            case 2: return Color(hex: 0xC81E1E)
            default: return Color(hex: 0x14171A)
            }
        }
        return card.isRed ? Color(hex: 0xC81E1E) : Color(hex: 0x14171A)
    }

    var body: some View {
        VStack(spacing: 1) {
            Text(card.rankText)
                .font(.system(size: width * 0.42, weight: .bold))
                .foregroundColor(suitColor)
                .scaleEffect(x: card.rankIndex == 8 ? 0.80 : 1.0, y: 1.0)
                .lineLimit(1)
                .fixedSize()
            SuitIconView(suitIndex: card.suitIndex, color: suitColor, size: width * 0.44)
        }
        .frame(width: width, height: height)
        .background(
            LinearGradient(
                colors: [Color.white, Color(hex: 0xFAF8F2), Color(hex: 0xEDEAE0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.black.opacity(0.20), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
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
                    PokerStatusPill(text: runTag, tone: .gold)
                    if let runWinnerLabel, !runWinnerLabel.isEmpty {
                        Text(runWinnerLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                    }
                    if let runHandLabel, !runHandLabel.isEmpty {
                        PokerStatusPill(text: runHandLabel, tone: .live)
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
                            .fill(PokerColors.borderSubtle)
                            .frame(width: 0.75, height: cardH)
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

                PokerPrimaryButton(
                    generating ? "Generating Link..." : "Create Share Link",
                    systemImage: "link.badge.plus",
                    isLoading: generating,
                    isDisabled: generating,
                    action: createShareLink
                )

                if let shareUrl {
                    PokerHairlineDivider()

                    Text(shareUrl)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(PokerColors.goldBright)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(PokerColors.borderGold, lineWidth: 1)
                        )

                    HStack(spacing: 10) {
                        PokerSecondaryButton(
                            copied ? "Copied!" : "Copy Link",
                            systemImage: copied ? "checkmark" : "doc.on.doc",
                            accentColor: copied ? PokerColors.signalGood : PokerColors.gold
                        ) {
                            UIPasteboard.general.string = shareUrl
                            copied = true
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
                                .frame(minHeight: 48)
                                .background(PokerColors.emeraldAction, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            .background(PokerColors.sheetBg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .pokerSheetChrome()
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
                PokerHairlineDivider()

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
                        PokerHairlineDivider()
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
                                    PokerHairlineDivider()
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

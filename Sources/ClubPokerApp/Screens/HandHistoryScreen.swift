import ClubPokerCore
import SwiftUI

enum PreviewStreetTab: String, CaseIterable, Identifiable {
    case pre = "Pre"
    case flop = "Flop"
    case turn = "Turn"
    case river = "River"
    case showdown = "Showdown"

    var id: String { rawValue }
}

func computePreviewStepCount(for tab: PreviewStreetTab, in replay: HandReplayView) -> Int {
    let timeline = replay.timeline
    guard !timeline.isEmpty else { return 0 }
    if tab == .showdown { return timeline.count }

    let targetKey: String
    switch tab {
    case .pre: targetKey = "preflop"
    case .flop: targetKey = "flop"
    case .turn: targetKey = "turn"
    case .river: targetKey = "river"
    case .showdown: targetKey = "showdown"
    }

    if let lastIdx = timeline.lastIndex(where: { ev in
        ev.street.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetKey &&
            ev.kind != "pot_award" &&
            ev.kind != "showdown"
    }) {
        return lastIdx + 1
    }
    return tab == .pre ? 0 : timeline.count
}

struct HandHistoryScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let tableIdOrCode: String
    let tableName: String
    let onOpenReplay: (_ handId: Int64) -> Void
    let onBack: () -> Void

    @State private var hands: [HandHistorySummary] = []
    @State private var selectedHandId: Int64? = nil
    @State private var replayCache: [Int64: HandReplayView] = [:]
    @State private var loadingPreviewId: Int64? = nil
    @State private var previewError: String? = nil
    @State private var selectedStreet: PreviewStreetTab = .showdown
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck

    @State private var loadingInitial: Bool = false
    @State private var loadingOlder: Bool = false
    @State private var hasMore: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            GeometryReader { geo in
                let previewHeight = max(210, min(380, geo.size.height * 0.45))

                VStack(spacing: 0) {
                    if !hands.isEmpty {
                        realTablePreviewSection
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                            .frame(height: previewHeight)
                            .clipped()

                        Divider().overlay(PokerColors.goldSoft.opacity(0.6))
                    }

                    handsListSection
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(tableIdOrCode)|\(session.accessToken)|\(session.serverUrl)") {
            fourColorDeck = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
            await loadFirstPageAsync()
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
                Text("Hand History")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                let durationSuffix: String = {
                    guard let created = hands.first?.tableCreatedAtMs, created > 0 else { return "" }
                    let endMs = hands.first?.tableTerminatedAtMs ?? Int64(Date().timeIntervalSince1970 * 1000.0)
                    return " • \(formatTableDuration(fromMs: created, toMs: endMs))"
                }()
                Text("\(tableName)\(durationSuffix)")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                    .lineLimit(1)
            }
            Spacer()
            ActiveServerTag(serverUrl: session.serverUrl)
            Button {
                Task { await loadFirstPageAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 32, height: 32)
            }
            .disabled(loadingInitial)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    // MARK: - Top Real-Table Preview Section (~46%)

    @ViewBuilder
    private var realTablePreviewSection: some View {
        let activeId = selectedHandId ?? hands.first?.handId
        let activeItem = hands.first { $0.handId == activeId } ?? hands.first
        let activeReplay = activeId.flatMap { replayCache[$0] }
        let previewTitle: String = {
            let numPrefix: String = {
                guard let item = activeItem else { return "" }
                let num = item.handNumber > 0 ? item.handNumber : item.handId
                return num > 0 ? "Hand #\(num)" : ""
            }()
            if let ts = activeItem?.timestampMs, ts > 0 {
                return numPrefix.isEmpty ? formatHandTimestamp(ts) : "\(numPrefix) • \(formatHandTimestamp(ts))"
            }
            return numPrefix.isEmpty ? "Hand Preview" : numPrefix
        }()

        VStack(spacing: 6) {
            if let activeId {
                HStack(spacing: 8) {
                    Text(previewTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)

                    if let r = activeReplay {
                        Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        onOpenReplay(activeId)
                    } label: {
                        Text("Step Replay ›")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            if let r = activeReplay {
                let stepCount = stepCountForStreet(selectedStreet, in: r)
                let frame = computeReplayFrame(r, stepCount: stepCount)

                ReplayPokerTableView(
                    replay: r,
                    frame: frame,
                    heroUserId: session.userId,
                    fourColorDeck: fourColorDeck
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)

                // Compact street selector pills
                HStack(spacing: 6) {
                    ForEach(PreviewStreetTab.allCases) { tab in
                        let available = isStreetAvailable(tab, in: r)
                        let selected = selectedStreet == tab
                        Button {
                            selectedStreet = tab
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: selected ? .bold : .semibold))
                                .foregroundColor(
                                    !available
                                        ? PokerColors.textMuted.opacity(0.35)
                                        : (selected ? PokerColors.onGold : PokerColors.textPrimary)
                                )
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(
                                        selected && available
                                            ? PokerColors.gold
                                            : PokerColors.surfaceElevated.opacity(available ? 1 : 0.4)
                                    )
                                )
                        }
                        .disabled(!available)
                    }
                }
                .padding(.bottom, 8)
                .padding(.horizontal, 12)
            } else if let previewError {
                VStack(spacing: 8) {
                    Spacer()
                    Text(previewError)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.errorTint)
                        .multilineTextAlignment(.center)
                    if let activeId {
                        Button("Retry Preview") {
                            Task { await selectHandAsync(activeId, forceReload: true) }
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: 8) {
                    Spacer()
                    ProgressView().tint(PokerColors.gold)
                    Text("Loading table preview...")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                }
            }
        }
        .background(Color(hex: 0x07130F))
    }

    // MARK: - Bottom Scrollable Hands List

    private var handsListSection: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if let errorMessage {
                    HStack {
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.errorTint)
                        Spacer()
                        Button("Retry") {
                            Task { await loadFirstPageAsync() }
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                    }
                    .padding(12)
                    .background(PokerColors.crimsonFold.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                if loadingInitial && hands.isEmpty {
                    ProgressView()
                        .tint(PokerColors.gold)
                        .padding(.vertical, 40)
                } else if hands.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No Hands Recorded Yet")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Completed hands at this table will appear here with pot totals, chip results, and full street-by-street replays.")
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                } else {
                    ForEach(hands, id: \.handId) { item in
                        let isSelected = (selectedHandId ?? hands.first?.handId) == item.handId
                        HandSummaryCardView(
                            item: item,
                            isSelected: isSelected,
                            onSelect: {
                                Task { await selectHandAsync(item.handId) }
                            },
                            onOpenReplay: {
                                onOpenReplay(item.handId)
                            }
                        )
                    }

                    if hasMore {
                        Button {
                            loadOlderHands()
                        } label: {
                            HStack {
                                if loadingOlder {
                                    ProgressView().tint(PokerColors.gold)
                                } else {
                                    Text("Load Older Hands")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(PokerColors.gold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.surfaceDark)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                            )
                        }
                        .disabled(loadingOlder)
                        .padding(.vertical, 6)
                    }
                }

                Spacer().frame(height: 16)
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.top, 10)
        }
        .refreshable {
            await loadFirstPageAsync()
        }
    }

    // MARK: - Helpers & Loading

    private func isStreetAvailable(_ tab: PreviewStreetTab, in replay: HandReplayView) -> Bool {
        switch tab {
        case .pre, .showdown:
            return true
        case .flop:
            return !replay.boardA.isEmpty || replay.timeline.contains { $0.street.caseInsensitiveCompare("Flop") == .orderedSame }
        case .turn:
            return replay.boardA.count >= 4 || replay.timeline.contains { $0.street.caseInsensitiveCompare("Turn") == .orderedSame }
        case .river:
            return replay.boardA.count >= 5 || replay.timeline.contains { $0.street.caseInsensitiveCompare("River") == .orderedSame }
        }
    }

    private func stepCountForStreet(_ tab: PreviewStreetTab, in replay: HandReplayView) -> Int {
        computePreviewStepCount(for: tab, in: replay)
    }

    private func selectHandAsync(_ handId: Int64, forceReload: Bool = false) async {
        selectedHandId = handId
        selectedStreet = .showdown
        previewError = nil

        if !forceReload, replayCache[handId] != nil {
            return
        }
        loadingPreviewId = handId
        let res = await api.getHandReplay(serverUrl: session.serverUrl, token: session.accessToken, handId: handId)
        if loadingPreviewId == handId {
            loadingPreviewId = nil
        }
        switch res {
        case let .success(loaded):
            replayCache[handId] = loaded
            if selectedHandId == handId {
                previewError = nil
            }
        case let .failure(err):
            if selectedHandId == handId {
                previewError = err.localizedDescription.isEmpty ? "Unable to load preview" : err.localizedDescription
            }
        }
    }

    private func loadFirstPageAsync() async {
        loadingInitial = true
        errorMessage = nil
        let res = await api.listTableHands(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            tableIdOrCode: tableIdOrCode,
            cursor: nil
        )
        switch res {
        case let .success(list):
            hands = list
            hasMore = hasMoreHandHistoryPages(returnedCount: list.count)
            let targetId = selectedHandId.flatMap { cur in list.contains(where: { $0.handId == cur }) ? cur : nil } ?? list.first?.handId
            if let targetId {
                await selectHandAsync(targetId)
            }
        case let .failure(err):
            errorMessage = err.localizedDescription.isEmpty ? "Failed to load hand history" : err.localizedDescription
        }
        loadingInitial = false
    }

    private func loadOlderHands() {
        guard let lastId = hands.last?.handId, !loadingOlder, hasMore else { return }
        Task {
            loadingOlder = true
            errorMessage = nil
            let res = await api.listTableHands(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                tableIdOrCode: tableIdOrCode,
                cursor: lastId
            )
            loadingOlder = false
            switch res {
            case let .success(older):
                let existingIds = Set(hands.map(\.handId))
                let fresh = older.filter { !existingIds.contains($0.handId) }
                if fresh.isEmpty {
                    hasMore = false
                } else {
                    hands.append(contentsOf: fresh)
                    hasMore = hasMoreHandHistoryPages(returnedCount: older.count)
                }
            case let .failure(err):
                errorMessage = err.localizedDescription.isEmpty ? "Failed to load older hands" : err.localizedDescription
            }
        }
    }
}

private struct HandSummaryCardView: View {
    let item: HandHistorySummary
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpenReplay: () -> Void

    var body: some View {
        let deltaText: String = {
            guard let delta = item.viewerNetDelta else { return "—" }
            if delta > 0 { return "+\(delta) chips" }
            if delta < 0 { return "\(delta) chips" }
            return "0 chips"
        }()
        let deltaColor: Color = {
            guard let delta = item.viewerNetDelta, delta != 0 else { return PokerColors.textMuted }
            return delta > 0 ? PokerColors.signalGood : PokerColors.signalPoor
        }()

        let displayNum = item.handNumber > 0 ? item.handNumber : item.handId
        let handTitle: String = {
            let numLabel = displayNum > 0 ? "Hand #\(displayNum)" : "Hand"
            if item.timestampMs > 0 {
                return "\(numLabel) • \(formatHandTimestamp(item.timestampMs))"
            }
            return numLabel
        }()

        HStack(spacing: 10) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        HStack(spacing: 6) {
                            Text(handTitle)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(isSelected ? PokerColors.gold : PokerColors.textPrimary)
                            if item.bookmarked {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(PokerColors.gold)
                            }
                        }
                        Spacer()
                        Text(deltaText)
                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                            .foregroundColor(deltaColor)
                    }

                    HStack {
                        Text("Pot: \(item.totalPot) chips")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(PokerColors.gold)
                        Spacer()
                    }

                    if item.wentToShowdown || item.hasRabbitHunt || item.bookmarked {
                        HStack(spacing: 6) {
                            if item.wentToShowdown {
                                historyBadge("Showdown", bg: PokerColors.emeraldAction, fg: .white)
                            }
                            if item.hasRabbitHunt {
                                historyBadge("Rabbit Hunt", bg: PokerColors.callSlate, fg: .white)
                            }
                            if item.bookmarked {
                                historyBadge("Bookmarked", bg: PokerColors.goldSoft, fg: PokerColors.gold)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button(action: onOpenReplay) {
                Text("Replay")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isSelected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: isSelected ? 1.5 : 1)
        )
    }

    private func historyBadge(_ label: String, bg: Color, fg: Color) -> some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(bg.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(bg.opacity(0.6), lineWidth: 1)
            )
    }

    private func formatTimestamp(_ ms: Int64) -> String {
        formatHandTimestamp(ms)
    }
}

private func formatHandTimestamp(_ ms: Int64) -> String {
    let fmt = DateFormatter()
    fmt.dateFormat = "MMM d, HH:mm"
    return fmt.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
}

private func formatTableDuration(fromMs: Int64, toMs: Int64) -> String {
    let diffSec = max(0, (toMs - fromMs) / 1000)
    let hours = diffSec / 3600
    let mins = (diffSec % 3600) / 60
    if hours > 0 {
        return "\(hours)h \(mins)m"
    }
    return "\(max(1, mins))m"
}

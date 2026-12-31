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

func mergeFreshHandHistoryPage(
    fresh: [HandHistorySummary],
    existing: [HandHistorySummary]
) -> [HandHistorySummary] {
    if existing.isEmpty { return fresh }
    let freshIds = Set(fresh.map(\.handId))
    let older = existing.filter { !freshIds.contains($0.handId) }
    return fresh + older
}

@MainActor
private final class HandHistoryListMemoryCache {
    static let shared = HandHistoryListMemoryCache()
    private static let maxEntries = 20

    struct Entry {
        var hands: [HandHistorySummary]
        var hasMore: Bool
        var anchorHandId: Int64?
    }

    private var entries: [String: Entry] = [:]
    private var order: [String] = []

    func get(_ key: String) -> Entry? {
        entries[key]
    }

    func put(_ key: String, hands: [HandHistorySummary], hasMore: Bool, anchorHandId: Int64? = nil, preserveAnchor: Bool = false) {
        let resolvedAnchor = preserveAnchor ? entries[key]?.anchorHandId : anchorHandId
        entries[key] = Entry(hands: hands, hasMore: hasMore, anchorHandId: resolvedAnchor)
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > Self.maxEntries {
            let oldest = order.removeFirst()
            entries.removeValue(forKey: oldest)
        }
    }

    func clearAnchor(_ key: String) {
        entries[key]?.anchorHandId = nil
    }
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
    @State private var selectedActionStep: Int? = nil
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck

    @State private var loadingInitial: Bool = false
    @State private var loadingOlder: Bool = false
    @State private var hasMore: Bool = false
    @State private var bookmarkBusyIds: Set<Int64> = []
    @State private var errorMessage: String?
    @State private var shareHandId: ShareTarget?
    @State private var showFairDealGuide = false
    @State private var hasRestoredScroll = false

    private var cacheKey: String {
        "\(session.serverUrl)|\(session.userId)|\(tableIdOrCode)"
    }

    private func openReplayPreservingScroll(_ handId: Int64) {
        HandHistoryListMemoryCache.shared.put(cacheKey, hands: hands, hasMore: hasMore, anchorHandId: handId)
        onOpenReplay(handId)
    }

    private struct ShareTarget: Identifiable {
        let id: Int64
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            PokerHairlineDivider()

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    actionLabel: "Retry",
                    onAction: { Task { await loadFirstPageAsync() } },
                    onDismiss: { self.errorMessage = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            Button {
                showFairDealGuide = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.signalGood)
                    Text("Every hand is sealed before the flop — open Step Replay to verify.")
                        .font(PokerTypography.labelSmall)
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PokerColors.signalGood.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(PokerColors.borderEmerald, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 4)

            handsListSection
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(tableIdOrCode)|\(session.userId)|\(session.serverUrl)") {
            fourColorDeck = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
            if hands.isEmpty, let cached = HandHistoryListMemoryCache.shared.get(cacheKey) {
                hands = cached.hands
                hasMore = cached.hasMore
            }
            await loadFirstPageAsync(mergeExisting: !hands.isEmpty)
        }
        .sheet(isPresented: $showFairDealGuide) {
            FairDealSecuritySheetView(
                liveContext: nil,
                onDismiss: { showFairDealGuide = false }
            )
        }
        .sheet(item: $shareHandId) { target in
            ShareHandSheet(
                api: api,
                session: session,
                handId: target.id,
                onDismiss: { shareHandId = nil }
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Hand History")
                    .font(PokerTypography.titleLarge)
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                let durationSuffix: String = {
                    guard let created = hands.first?.tableCreatedAtMs, created > 0 else { return "" }
                    let endMs = hands.first?.tableTerminatedAtMs ?? Int64(Date().timeIntervalSince1970 * 1000.0)
                    return " • \(formatTableDuration(fromMs: created, toMs: endMs))"
                }()
                Text("\(tableName)\(durationSuffix)")
                    .font(PokerTypography.labelSmall.monospacedDigit())
                    .foregroundColor(PokerColors.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            ActiveServerTag(serverUrl: session.serverUrl)
            Button {
                showFairDealGuide = true
            } label: {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 15))
                    .foregroundColor(PokerColors.signalGood)
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Fair Deal & Hand Security")
            Button {
                Task { await loadFirstPageAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(loadingInitial)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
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
                        .font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundColor(PokerColors.goldBright)
                        .lineLimit(1)

                    if let r = activeReplay {
                        Text("\(r.variant.uppercased()) • \(r.smallBlind)/\(r.bigBlind)")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        shareHandId = ShareTarget(id: activeId)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 28, height: 28)
                            .background(PokerColors.surfaceElevated, in: Circle())
                    }
                    .accessibilityLabel("Share Hand")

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
                let streetActions = computeStreetActions(for: selectedStreet, in: r)
                let defaultStep = stepCountForStreet(selectedStreet, in: r)
                let stepCount = selectedActionStep ?? defaultStep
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
                            selectedActionStep = nil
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
                .padding(.bottom, streetActions.isEmpty ? 8 : 4)
                .padding(.horizontal, 12)

                if !streetActions.isEmpty {
                    let activeChipStep = selectedActionStep ?? streetActions.last!.stepIndex
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(streetActions) { chip in
                                let isChipSelected = chip.stepIndex == activeChipStep
                                let accent: Color = {
                                    switch chip.kind {
                                    case "fold", "auto_fold": return PokerColors.crimsonFold
                                    case "bet", "raise", "raise_to": return PokerColors.emeraldAction
                                    case "call": return PokerColors.callSlate
                                    default: return Color(hex: 0x475569)
                                    }
                                }()
                                Button {
                                    selectedActionStep = chip.stepIndex
                                } label: {
                                    Text("\(chip.playerName) \(chip.label)")
                                        .font(.system(size: 10, weight: isChipSelected ? .bold : .medium))
                                        .foregroundColor(isChipSelected ? PokerColors.gold : PokerColors.textPrimary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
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
                        .padding(.horizontal, 12)
                    }
                    .padding(.bottom, 8)
                }
            } else if let previewError {
                PokerStateCardView(
                    kind: .error,
                    title: "Preview Unavailable",
                    message: previewError,
                    retryTitle: activeId != nil ? "Retry Preview" : nil,
                    onRetry: activeId.map { id in { Task { await selectHandAsync(id, forceReload: true) } } }
                )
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
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if loadingInitial && hands.isEmpty {
                        PokerStateCardView(
                            kind: .loading,
                            title: "Loading Hands",
                            message: "Fetching completed hands for this table…"
                        )
                    } else if let errorMessage, hands.isEmpty {
                        PokerStateCardView(
                            kind: .error,
                            title: "Couldn't Load Hand History",
                            message: errorMessage,
                            retryTitle: "Retry",
                            onRetry: { Task { await loadFirstPageAsync() } }
                        )
                    } else if hands.isEmpty {
                        PokerStateCardView(
                            kind: .empty,
                            title: "No Hands Recorded Yet",
                            message: "Completed hands at this table will appear here with pot totals, chip results, and full street-by-street replays.",
                            systemImage: "suit.spade.fill"
                        )
                    } else {
                        let topSwings = selectSessionTopSwings(hands: hands)
                        if !topSwings.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                PokerSectionHeader(
                                    title: "Key Hands",
                                    systemImage: "flame.fill",
                                    badgeText: "\(topSwings.count)"
                                )
                                .padding(.horizontal, 2)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(topSwings) { item in
                                            let pillTone: PokerPillTone = {
                                                switch item.toneKey {
                                                case "win": return .live
                                                case "loss": return .danger
                                                default: return .gold
                                                }
                                            }()
                                            let accent: Color = {
                                                switch item.toneKey {
                                                case "win": return PokerColors.borderEmerald
                                                case "loss": return PokerColors.crimsonFold.opacity(0.55)
                                                default: return PokerColors.borderGold
                                                }
                                            }()
                                            let displayNum = item.hand.handNumber > 0 ? item.hand.handNumber : item.hand.handId
                                            Button {
                                                openReplayPreservingScroll(item.hand.handId)
                                            } label: {
                                                PokerSurfaceCard(
                                                    accentBorder: item.toneKey == "gold",
                                                    cornerRadius: 14,
                                                    padding: 11
                                                ) {
                                                    VStack(alignment: .leading, spacing: 5) {
                                                        PokerStatusPill(
                                                            text: item.tag.uppercased(),
                                                            tone: pillTone
                                                        )
                                                        Text(item.statLabel)
                                                            .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                                                            .foregroundColor(PokerColors.textPrimary)
                                                            .lineLimit(1)
                                                        Text("Hand #\(displayNum)")
                                                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                                                            .foregroundColor(PokerColors.textMuted)
                                                            .lineLimit(1)
                                                    }
                                                }
                                                .frame(width: 148)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .strokeBorder(accent, lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityIdentifier("history_swing_card_\(item.hand.handId)")
                                        }
                                    }
                                }
                                .accessibilityIdentifier("history_top_swings_strip")
                            }
                            .padding(.bottom, 4)
                        }

                        ForEach(hands, id: \.handId) { item in
                            HandSummaryCardView(
                                item: item,
                                isSelected: false,
                                fourColorDeck: fourColorDeck,
                                bookmarkBusy: bookmarkBusyIds.contains(item.handId),
                                onSelect: {
                                    openReplayPreservingScroll(item.handId)
                                },
                                onToggleBookmark: {
                                    toggleBookmark(for: item)
                                },
                                onShare: {
                                    shareHandId = ShareTarget(id: item.handId)
                                },
                                onOpenReplay: {
                                    openReplayPreservingScroll(item.handId)
                                }
                            )
                            .id(item.handId)
                        }

                        if hasMore {
                            PokerSecondaryButton(
                                "Load Older Hands",
                                isLoading: loadingOlder,
                                isDisabled: loadingOlder,
                                action: loadOlderHands
                            )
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
                HandHistoryListMemoryCache.shared.clearAnchor(cacheKey)
                await loadFirstPageAsync(mergeExisting: false)
            }
            .onAppear {
                if !hasRestoredScroll,
                   let anchor = HandHistoryListMemoryCache.shared.get(cacheKey)?.anchorHandId,
                   hands.contains(where: { $0.handId == anchor }) {
                    hasRestoredScroll = true
                    DispatchQueue.main.async {
                        proxy.scrollTo(anchor, anchor: .center)
                    }
                }
            }
            .onChange(of: hands.count) { _, _ in
                if !hasRestoredScroll,
                   let anchor = HandHistoryListMemoryCache.shared.get(cacheKey)?.anchorHandId,
                   hands.contains(where: { $0.handId == anchor }) {
                    hasRestoredScroll = true
                    DispatchQueue.main.async {
                        proxy.scrollTo(anchor, anchor: .center)
                    }
                }
            }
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

    private struct StreetActionChip: Identifiable {
        let id: Int
        let stepIndex: Int
        let seat: Int
        let playerName: String
        let label: String
        let kind: String
    }

    private func shortPlayerName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Seat" }
        let first = trimmed.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? trimmed
        if first.count > 9 {
            return String(first.prefix(8)) + "…"
        }
        return first
    }

    private func computeStreetActions(for tab: PreviewStreetTab, in replay: HandReplayView) -> [StreetActionChip] {
        let targetKey: String
        switch tab {
        case .pre: targetKey = "preflop"
        case .flop: targetKey = "flop"
        case .turn: targetKey = "turn"
        case .river: targetKey = "river"
        case .showdown: return []
        }

        let nameBySeat = Dictionary(uniqueKeysWithValues: replay.participants.map { ($0.seat, shortPlayerName($0.displayName)) })
        var aggressionCount = tab == .pre ? 1 : 0
        var result: [StreetActionChip] = []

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
                let prefix: String
                switch aggressionCount {
                case 1: prefix = "B"
                case 2: prefix = "R"
                default: prefix = "\(aggressionCount)B"
                }
                label = ev.amount > 0 ? "\(prefix) \(ev.amount)" : prefix
            default:
                continue
            }
            let seat = ev.seat ?? -1
            let playerName = nameBySeat[seat] ?? (seat >= 0 ? "S\(seat + 1)" : "Player")
            result.append(StreetActionChip(id: idx + 1, stepIndex: idx + 1, seat: seat, playerName: playerName, label: label, kind: kind))
        }
        return result
    }

    private func selectHandAsync(_ handId: Int64, forceReload: Bool = false) async {
        selectedHandId = handId
        selectedStreet = .showdown
        selectedActionStep = nil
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
            if selectedHandId == handId && !isBenignCancellationError(err) {
                previewError = err.localizedDescription.isEmpty ? "Unable to load preview" : err.localizedDescription
            }
        }
    }

    private func loadFirstPageAsync(mergeExisting: Bool = false) async {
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
            let resolved = (mergeExisting && !hands.isEmpty) ? mergeFreshHandHistoryPage(fresh: list, existing: hands) : list
            hands = resolved
            hasMore = (mergeExisting && resolved.count > list.count)
                ? (hasMore || hasMoreHandHistoryPages(returnedCount: list.count))
                : hasMoreHandHistoryPages(returnedCount: list.count)
            HandHistoryListMemoryCache.shared.put(cacheKey, hands: resolved, hasMore: hasMore, preserveAnchor: mergeExisting)
            let targetId = selectedHandId.flatMap { cur in resolved.contains(where: { $0.handId == cur }) ? cur : nil } ?? resolved.first?.handId
            if let targetId {
                await selectHandAsync(targetId)
            }
        case let .failure(err):
            if !isBenignCancellationError(err) {
                let raw = err.localizedDescription
                let isNotFound = raw.contains("404") ||
                    raw.localizedCaseInsensitiveContains("not_found") ||
                    raw.localizedCaseInsensitiveContains("table not found")
                errorMessage = isNotFound
                    ? "This table has ended and its hand history is no longer available."
                    : (raw.isEmpty ? "Failed to load hand history" : raw)
            }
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
                    HandHistoryListMemoryCache.shared.put(cacheKey, hands: hands, hasMore: hasMore, preserveAnchor: true)
                }
            case let .failure(err):
                if !isBenignCancellationError(err) {
                    let raw = err.localizedDescription
                    let isNotFound = raw.contains("404") ||
                        raw.localizedCaseInsensitiveContains("not_found") ||
                        raw.localizedCaseInsensitiveContains("table not found")
                    errorMessage = isNotFound
                        ? "This table has ended and its hand history is no longer available."
                        : (raw.isEmpty ? "Failed to load older hands" : raw)
                }
            }
        }
    }

    private func toggleBookmark(for item: HandHistorySummary) {
        let handId = item.handId
        guard !bookmarkBusyIds.contains(handId),
              let idx = hands.firstIndex(where: { $0.handId == handId }) else { return }
        let prev = hands[idx].bookmarked
        let next = !prev
        hands[idx].bookmarked = next
        bookmarkBusyIds.insert(handId)
        errorMessage = nil
        Task {
            let res = next
                ? await api.bookmarkHand(serverUrl: session.serverUrl, token: session.accessToken, handId: handId)
                : await api.unbookmarkHand(serverUrl: session.serverUrl, token: session.accessToken, handId: handId)
            bookmarkBusyIds.remove(handId)
            switch res {
            case let .success(confirmed):
                if let currentIdx = hands.firstIndex(where: { $0.handId == handId }) {
                    hands[currentIdx].bookmarked = confirmed
                    HandHistoryListMemoryCache.shared.put(cacheKey, hands: hands, hasMore: hasMore, preserveAnchor: true)
                }
            case let .failure(err):
                if let currentIdx = hands.firstIndex(where: { $0.handId == handId }) {
                    hands[currentIdx].bookmarked = prev
                }
                if !isBenignCancellationError(err) {
                    errorMessage = err.userFriendlyMessage(
                        fallback: next ? "Unable to bookmark hand." : "Unable to remove bookmark."
                    )
                }
            }
        }
    }
}

struct SavedHandsScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let onOpenReplay: (_ handId: Int64) -> Void
    let onBack: () -> Void

    @State private var hands: [HandHistorySummary] = []
    @State private var limit: Int = 50
    @State private var loading: Bool = false
    @State private var hasLoadedOnce: Bool = false
    @State private var bookmarkBusyIds: Set<Int64> = []
    @State private var fourColorDeck: Bool = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
    @State private var errorMessage: String?
    @State private var shareHandId: ShareTarget?

    private struct ShareTarget: Identifiable {
        let id: Int64
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            PokerHairlineDivider()

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    actionLabel: hands.isEmpty ? "Retry" : nil,
                    onAction: hands.isEmpty ? { Task { await loadBookmarksAsync() } } : nil,
                    onDismiss: { self.errorMessage = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    if loading && hands.isEmpty {
                        PokerStateCardView(
                            kind: .loading,
                            title: "Loading Saved Hands",
                            message: "Fetching your bookmarked hands…"
                        )
                    } else if let errorMessage, hands.isEmpty {
                        PokerStateCardView(
                            kind: .error,
                            title: "Couldn't Load Saved Hands",
                            message: errorMessage,
                            retryTitle: "Retry",
                            onRetry: { Task { await loadBookmarksAsync() } }
                        )
                    } else if hands.isEmpty {
                        PokerStateCardView(
                            kind: .empty,
                            title: "No Saved Hands Yet",
                            message: "Tap the bookmark icon in any table's Hand History or Hand Replay to save up to \(limit) key hands for quick review and sharing.",
                            systemImage: "bookmark"
                        )
                    } else {
                        ForEach(hands, id: \.handId) { item in
                            HandSummaryCardView(
                                item: item,
                                isSelected: false,
                                fourColorDeck: fourColorDeck,
                                showContextSubtitle: true,
                                bookmarkBusy: bookmarkBusyIds.contains(item.handId),
                                onSelect: {
                                    onOpenReplay(item.handId)
                                },
                                onToggleBookmark: {
                                    unbookmark(item)
                                },
                                onShare: {
                                    shareHandId = ShareTarget(id: item.handId)
                                },
                                onOpenReplay: {
                                    onOpenReplay(item.handId)
                                }
                            )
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
                await loadBookmarksAsync()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(session.userId)|\(session.serverUrl)") {
            fourColorDeck = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
            await loadBookmarksAsync()
        }
        .onAppear {
            if hasLoadedOnce && !loading {
                fourColorDeck = UserPreferencesStore().loadDisplayPrefs().fourColorDeck
                Task { await loadBookmarksAsync() }
            }
        }
        .sheet(item: $shareHandId) { target in
            ShareHandSheet(
                api: api,
                session: session,
                handId: target.id,
                onDismiss: { shareHandId = nil }
            )
            .presentationDetents([.medium, .large])
            .pokerSheetChrome()
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            HStack(spacing: 8) {
                Text("Saved Hands")
                    .font(PokerTypography.titleLarge)
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                PokerStatusPill(
                    text: "\(hands.count) / \(limit)",
                    tone: .gold
                )
                .accessibilityIdentifier("saved_hands_count_pill")
            }
            Spacer(minLength: 4)
            ActiveServerTag(serverUrl: session.serverUrl)
            Button {
                Task { await loadBookmarksAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(loading)
            .accessibilityLabel("Refresh saved hands")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(PokerColors.surfaceDark)
    }

    private func loadBookmarksAsync() async {
        loading = true
        errorMessage = nil
        let res = await api.listBookmarkedHands(serverUrl: session.serverUrl, token: session.accessToken)
        switch res {
        case let .success(payload):
            hands = payload.hands
            limit = payload.limit
            hasLoadedOnce = true
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load saved hands.")
            }
        }
        loading = false
    }

    private func unbookmark(_ item: HandHistorySummary) {
        let handId = item.handId
        guard !bookmarkBusyIds.contains(handId),
              let originalIndex = hands.firstIndex(where: { $0.handId == handId }) else { return }
        let removed = hands.remove(at: originalIndex)
        bookmarkBusyIds.insert(handId)
        errorMessage = nil
        Task {
            let res = await api.unbookmarkHand(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                handId: handId
            )
            bookmarkBusyIds.remove(handId)
            if case let .failure(err) = res {
                if !hands.contains(where: { $0.handId == handId }) {
                    let insertIndex = min(originalIndex, hands.count)
                    hands.insert(removed, at: insertIndex)
                }
                if !isBenignCancellationError(err) {
                    errorMessage = err.userFriendlyMessage(fallback: "Unable to remove bookmark.")
                }
            }
        }
    }
}

private struct HandSummaryCardView: View {
    let item: HandHistorySummary
    let isSelected: Bool
    let fourColorDeck: Bool
    var showContextSubtitle: Bool = false
    var bookmarkBusy: Bool = false
    let onSelect: () -> Void
    var onToggleBookmark: () -> Void = {}
    let onShare: () -> Void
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

        let contextSubtitle: String = {
            guard showContextSubtitle else { return "" }
            let club = item.clubName.trimmingCharacters(in: .whitespacesAndNewlines)
            let table = item.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !club.isEmpty && !table.isEmpty {
                return "\(club) • \(table)"
            }
            if !club.isEmpty { return club }
            if !table.isEmpty { return table }
            if item.tableId > 0 { return "Table #\(item.tableId)" }
            return ""
        }()

        let displayNum = item.handNumber > 0 ? item.handNumber : item.handId
        let handTitle: String = {
            let numLabel = displayNum > 0 ? "Hand #\(displayNum)" : "Hand"
            let variantPart = item.variant.isEmpty ? "" : " • \(item.variant)"
            let stakesPart = (item.smallBlind > 0 && item.bigBlind > 0) ? " \(item.smallBlind)/\(item.bigBlind)" : ""
            return "\(numLabel)\(variantPart)\(stakesPart)"
        }()
        let outcomeText: String = {
            let head: String
            if !item.winnerNames.isEmpty {
                let names = item.winnerNames.joined(separator: " & ")
                head = item.winnerNames.count > 1 ? "Split: \(names)" : "\(names) won \(item.totalPot)"
            } else {
                head = "Pot: \(item.totalPot) chips"
            }
            return item.winningHand.isEmpty ? head : "\(head) • \(item.winningHand)"
        }()
        let heroCards = item.viewerHoleCards.compactMap { $0 }.filter { (0...51).contains($0) }
        let boardCards = item.boardA.filter { (0...51).contains($0) }

        PokerSurfaceCard(
            accentBorder: isSelected || item.bookmarked,
            cornerRadius: 15,
            padding: 0
        ) {
            HStack(spacing: 0) {
                Button(action: onSelect) {
                    VStack(alignment: .leading, spacing: 6) {
                        if !contextSubtitle.isEmpty {
                            Text(contextSubtitle)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        HStack(spacing: 6) {
                            HStack(spacing: 6) {
                                Text(handTitle)
                                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                                    .foregroundColor(isSelected ? PokerColors.goldBright : PokerColors.textPrimary)
                                    .lineLimit(1)
                                if item.bookmarked && !showContextSubtitle {
                                    Image(systemName: "bookmark.fill")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(PokerColors.goldBright)
                                }
                            }
                            Spacer(minLength: 6)
                            Text(deltaText)
                                .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                .foregroundColor(deltaColor)
                                .lineLimit(1)
                        }

                        Text(outcomeText)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(PokerColors.goldBright)
                            .lineLimit(1)

                        if !heroCards.isEmpty || !boardCards.isEmpty {
                            HStack(spacing: 8) {
                                if !heroCards.isEmpty {
                                    HStack(spacing: 2) {
                                        ForEach(Array(heroCards.enumerated()), id: \.offset) { _, c in
                                            PlayingCardView(card: PokerCard(c), width: 19, height: 27, fourColorDeck: fourColorDeck)
                                        }
                                    }
                                }
                                if !heroCards.isEmpty && !boardCards.isEmpty {
                                    Rectangle()
                                        .fill(PokerColors.borderSubtle)
                                        .frame(width: 0.75, height: 20)
                                }
                                if !boardCards.isEmpty {
                                    HStack(spacing: 2) {
                                        ForEach(Array(boardCards.enumerated()), id: \.offset) { _, c in
                                            PlayingCardView(card: PokerCard(c), width: 19, height: 27, fourColorDeck: fourColorDeck)
                                        }
                                    }
                                }
                            }
                        }

                        HStack(spacing: 6) {
                            if item.timestampMs > 0 {
                                Text(formatHandTimestamp(item.timestampMs))
                                    .font(.system(size: 11).monospacedDigit())
                                    .foregroundColor(PokerColors.textMuted)
                                    .lineLimit(1)
                            }
                            if item.wentToShowdown {
                                PokerStatusPill(text: "Showdown", tone: .live)
                            }
                            if item.hasRabbitHunt {
                                PokerStatusPill(text: "Rabbit Hunt", tone: .info)
                            }
                            if item.bookmarked && !showContextSubtitle {
                                PokerStatusPill(text: "Bookmarked", tone: .gold, systemImage: "bookmark.fill")
                            }
                        }
                    }
                    .padding(.leading, 13)
                    .padding(.trailing, 8)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(PokerColors.borderSubtle)
                    .frame(width: 0.75)
                    .padding(.vertical, 10)

                VStack(spacing: 2) {
                    Button(action: onToggleBookmark) {
                        Image(systemName: item.bookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(item.bookmarked ? PokerColors.goldBright : PokerColors.textMuted)
                            .frame(width: 34, height: 34)
                            .background(
                                item.bookmarked ? PokerColors.gold.opacity(0.16) : PokerColors.surfaceElevated.opacity(0.75),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        item.bookmarked ? PokerColors.borderGold : PokerColors.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(bookmarkBusy)
                    .accessibilityIdentifier("hand_bookmark_btn_\(item.handId)")
                    .accessibilityLabel(item.bookmarked ? "Remove bookmark" : "Bookmark hand")

                    Button(action: onShare) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .frame(width: 34, height: 34)
                            .background(
                                PokerColors.surfaceElevated.opacity(0.75),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                            )
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share Hand")
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
        }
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

import ClubPokerCore
import SwiftUI

struct HandHistoryScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let tableIdOrCode: String
    let tableName: String
    let onOpenReplay: (_ handId: Int64) -> Void
    let onBack: () -> Void

    @State private var hands: [HandHistorySummary] = []
    @State private var loadingInitial: Bool = false
    @State private var loadingOlder: Bool = false
    @State private var hasMore: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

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
                            Button {
                                onOpenReplay(item.handId)
                            } label: {
                                HandSummaryCardView(item: item)
                            }
                            .buttonStyle(.plain)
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
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .refreshable {
                await loadFirstPageAsync()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(tableIdOrCode)|\(session.accessToken)|\(session.serverUrl)") {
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
                Text("\(tableName) • Table \(tableIdOrCode) • \(ServerEnvironment.shortLabel(session.serverUrl))")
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

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Text("Hand #\(item.handId)")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(PokerColors.textPrimary)
                    if item.bookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.gold)
                    }
                }
                Spacer()
                Text(deltaText)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(deltaColor)
            }

            HStack {
                Text("Pot: \(item.totalPot) chips")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PokerColors.gold)
                Spacer()
                if item.timestampMs > 0 {
                    Text(formatTimestamp(item.timestampMs))
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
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
        .padding(14)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func historyBadge(_ label: String, bg: Color, fg: Color) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(bg.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(bg.opacity(0.6), lineWidth: 1)
            )
    }

    private func formatTimestamp(_ ms: Int64) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d, HH:mm"
        return fmt.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }
}

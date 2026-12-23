import ClubPokerCore
import SwiftUI
import UIKit

private enum LedgerViewMode: String, CaseIterable {
    case summary = "Summary"
    case card = "Share Card"
}

private struct ExportSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct ClubLedgerScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let clubId: Int64
    let clubName: String
    let tableIds: [Int64]
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onBack: () -> Void

    @State private var mode: LedgerViewMode = .summary
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var ledger: CombinedLedgerResponse?
    @State private var sharePayload: ExportSharePayload?

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    actionLabel: "Retry",
                    onAction: { Task { await loadCombinedLedgerAsync() } },
                    onDismiss: { self.errorMessage = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Summary vs Share Card toggle
                    HStack(spacing: 4) {
                        ForEach(LedgerViewMode.allCases, id: \.self) { item in
                            let selected = mode == item
                            Button {
                                mode = item
                            } label: {
                                Text(item.rawValue)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(selected ? PokerColors.onGold : PokerColors.textMuted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(selected ? PokerColors.gold : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )

                    if loading && ledger == nil {
                        HStack {
                            Spacer()
                            ProgressView().tint(PokerColors.gold)
                            Spacer()
                        }
                        .padding(.vertical, 44)
                    } else if let data = ledger {
                        switch mode {
                        case .summary:
                            summaryContent(data)
                        case .card:
                            shareCardContent(data)
                        }
                    } else if errorMessage == nil {
                        Text("No ledger data found for the selected tables.")
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(PokerColors.surfaceDark)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .refreshable {
                await loadCombinedLedgerAsync()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(clubId)|\(tableIds.map(String.init).joined(separator: ","))|\(session.accessToken)|\(session.serverUrl)") {
            await loadCombinedLedgerAsync()
        }
        .sheet(item: $sharePayload) { payload in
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
                Text("\(clubName) Ledger")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                Text("Combined from \(tableIds.count) table\(tableIds.count == 1 ? "" : "s")")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
            }
            Spacer()

            if let data = ledger {
                Menu {
                    Button {
                        let text = formatCombinedLedgerShareText(data)
                        sharePayload = ExportSharePayload(items: [text])
                    } label: {
                        Label("Share Summary Text", systemImage: "text.alignleft")
                    }
                    Button {
                        exportCsv(formatCombinedLedgerCsv(data))
                    } label: {
                        Label("Export CSV", systemImage: "doc.text")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
            }

            Button {
                Task { await loadCombinedLedgerAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 32, height: 32)
            }
            .disabled(loading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    @ViewBuilder
    private func summaryContent(_ data: CombinedLedgerResponse) -> some View {
        let sortedRows = data.rows.sorted { lhs, rhs in
            if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
            return lhs.displayName.lowercased() < rhs.displayName.lowercased()
        }

        if data.hasLiveTables {
            HStack {
                Text("INCLUDES LIVE STACKS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PokerColors.signalGood)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(PokerColors.signalGood.opacity(0.16))
                    .clipShape(Capsule())
                Spacer()
                Text("Live stacks reflect current chip counts")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
            }
        }

        // KPI Summary Card
        if data.showSummaryTotals {
            HStack {
                if let pool = data.totalClubPoolChips, pool > 0 {
                    statBlock(label: "Players", value: "\(sortedRows.count)")
                    Spacer()
                    statBlock(label: "Buy-In", value: data.totalBuyIn.formatted())
                    Spacer()
                    statBlock(label: data.hasLiveTables ? "Out/Stack" : "Out", value: data.totalChipsOut.formatted())
                    Spacer()
                    statBlock(label: "Club Pool", value: pool.formatted(), valueColor: PokerColors.gold)
                } else {
                    statBlock(label: "Players", value: "\(sortedRows.count)")
                    Spacer()
                    statBlock(label: "Total Buy-In", value: data.totalBuyIn.formatted())
                    Spacer()
                    statBlock(label: "Total Chips Out", value: data.totalChipsOut.formatted())
                }
            }
            .padding(14)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }

        if data.showSummaryTotals && data.netCheck != 0 {
            let diff = data.netCheck > 0 ? "+\(data.netCheck.formatted())" : data.netCheck.formatted()
            Text("Warning: Totals are unbalanced by \(diff) chips.")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(PokerColors.signalFair)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PokerColors.signalFair.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }

        if sortedRows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("No Player Sessions")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                Text("None of the selected tables have recorded player buy-ins yet.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text("Player")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Buy-In")
                        .frame(width: 68, alignment: .trailing)
                    Text("Out")
                        .frame(width: 68, alignment: .trailing)
                    Text("Net")
                        .frame(width: 72, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(PokerColors.surfaceElevated)

                Divider().overlay(Color.white.opacity(0.14))

                ForEach(Array(sortedRows.enumerated()), id: \.element.userId) { idx, row in
                    playerLedgerRow(row)
                    if idx < sortedRows.count - 1 {
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                }
            }
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }

        Text("Tables Included (\(data.tables.count))")
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(PokerColors.textPrimary)
            .padding(.top, 4)

        ForEach(data.tables) { tbl in
            includedTableRow(tbl)
        }
    }

    private func statBlock(label: String, value: String, valueColor: Color = PokerColors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundColor(valueColor)
        }
    }

    private func playerLedgerRow(_ row: CombinedLedgerPlayerRow) -> some View {
        let netColor: Color = row.netDelta > 0
            ? PokerColors.signalGood
            : (row.netDelta < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
        let netText = row.netDelta > 0 ? "+\(row.netDelta.formatted())" : row.netDelta.formatted()

        var subtitleParts: [String] = []
        if row.tablesPlayed > 0 {
            subtitleParts.append("\(row.tablesPlayed) table\(row.tablesPlayed == 1 ? "" : "s")")
        }
        if row.handsPlayed > 0 {
            subtitleParts.append("\(row.handsPlayed) hands")
        }
        if row.isSeated {
            subtitleParts.append("Live")
        }

        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.displayName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                if !subtitleParts.isEmpty {
                    Text(subtitleParts.joined(separator: " • "))
                        .font(.system(size: 10))
                        .foregroundColor(row.isSeated ? PokerColors.signalGood : PokerColors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(row.chipsIn.formatted())
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(PokerColors.textMuted)
                .frame(width: 68, alignment: .trailing)

            Text(row.chipsOut.formatted())
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .frame(width: 68, alignment: .trailing)

            Text(netText)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(netColor)
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func includedTableRow(_ tbl: CombinedLedgerTableItem) -> some View {
        let isLive = tbl.isLive
        let gameLabel = formatReadableVariantName(tbl.variant)
        return HStack(spacing: 8) {
            Button {
                onOpenTableLedger(String(tbl.tableId), tbl.tableName)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(tbl.tableName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        Text(isLive ? "Live" : "Ended")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isLive ? PokerColors.signalGood : PokerColors.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(isLive ? PokerColors.emeraldAction.opacity(0.2) : PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    let subtitleParts: [String] = {
                        var parts = ["\(gameLabel) • \(tbl.smallBlind)/\(tbl.bigBlind)"]
                        if tbl.playerCount > 0 {
                            parts.append("\(tbl.playerCount) \(tbl.playerCount == 1 ? "player" : "players")")
                        }
                        if tbl.handsPlayed > 0 {
                            parts.append("\(tbl.handsPlayed) \(tbl.handsPlayed == 1 ? "hand" : "hands")")
                        }
                        return parts
                    }()
                    Text(subtitleParts.joined(separator: " • "))
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button {
                    onOpenHandHistory(String(tbl.tableId), tbl.tableName)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 11))
                        Text("Hands")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(PokerColors.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    onOpenTableLedger(String(tbl.tableId), tbl.tableName)
                } label: {
                    Text("Ledger")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func shareCardContent(_ data: CombinedLedgerResponse) -> some View {
        let sortedRows = data.rows.sorted { lhs, rhs in
            if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
            return lhs.displayName.lowercased() < rhs.displayName.lowercased()
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Shareable Combined Scorecard")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                Spacer()
                Button {
                    exportNativeScorecard(data: data, rows: sortedRows)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Share Image")
                            .fontWeight(.bold)
                    }
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.onGold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(PokerColors.gold)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            ClubScorecardCardView(
                clubName: data.clubName,
                hasLiveTables: data.hasLiveTables,
                tableCount: data.tableCount,
                totalBuyIn: data.totalBuyIn,
                totalChipsOut: data.totalChipsOut,
                clubPoolChips: data.totalClubPoolChips ?? 0,
                showSummaryTotals: data.showSummaryTotals,
                rows: sortedRows
            )
        }
        .padding(14)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func loadCombinedLedgerAsync() async {
        guard !tableIds.isEmpty else {
            errorMessage = "Select at least one table to generate a ledger."
            return
        }
        loading = true
        errorMessage = nil
        let res = await api.getCombinedClubLedger(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            tableIds: tableIds
        )
        loading = false
        switch res {
        case let .success(resp):
            ledger = resp
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to generate combined ledger")
            }
        }
    }

    @MainActor
    private func exportNativeScorecard(data: CombinedLedgerResponse, rows: [CombinedLedgerPlayerRow]) {
        let cardView = ClubScorecardCardView(
            clubName: data.clubName,
            hasLiveTables: data.hasLiveTables,
            tableCount: data.tableCount,
            totalBuyIn: data.totalBuyIn,
            totalChipsOut: data.totalChipsOut,
            clubPoolChips: data.totalClubPoolChips ?? 0,
            showSummaryTotals: data.showSummaryTotals,
            rows: rows
        )
        .frame(width: 380)
        .padding(12)
        .background(PokerColors.deepBg)

        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        if let pngData = renderer.uiImage?.pngData() {
            exportPng(pngData)
        } else {
            errorMessage = "Unable to render scorecard image."
        }
    }

    private func exportCsv(_ csv: String) {
        let filename = "club_\(clubId)_combined_ledger.csv"
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try Data(csv.utf8).write(to: tempUrl, options: .atomic)
            sharePayload = ExportSharePayload(items: [tempUrl])
        } catch {
            errorMessage = error.userFriendlyMessage(fallback: "Unable to export CSV. Please try again.")
        }
    }

    private func exportPng(_ data: Data) {
        let filename = "club_\(clubId)_combined_ledger.png"
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: tempUrl, options: .atomic)
            sharePayload = ExportSharePayload(items: [tempUrl])
        } catch {
            errorMessage = error.userFriendlyMessage(fallback: "Unable to export PNG. Please try again.")
        }
    }
}

private struct ClubScorecardCardView: View {
    let clubName: String
    let hasLiveTables: Bool
    let tableCount: Int
    let totalBuyIn: Int64
    let totalChipsOut: Int64
    var clubPoolChips: Int64 = 0
    var showSummaryTotals: Bool = true
    let rows: [CombinedLedgerPlayerRow]

    var body: some View {
        let clubInitial = String(clubName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(clubInitial.isEmpty ? "C" : clubInitial)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 34, height: 34)
                    .background(PokerColors.feltCenter)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(PokerColors.gold.opacity(0.6), lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text(clubName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Text("Combined Ledger Scorecard")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                }

                Spacer(minLength: 4)

                Text(hasLiveTables ? "LIVE" : "SETTLED")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(hasLiveTables ? PokerColors.signalGood : PokerColors.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(hasLiveTables ? PokerColors.signalGood.opacity(0.16) : PokerColors.surfaceElevated)
                    .clipShape(Capsule())
            }

            if showSummaryTotals {
                HStack {
                    if clubPoolChips > 0 {
                        scorecardStat(label: "Players", value: "\(rows.count)")
                        Spacer()
                        scorecardStat(label: "Buy-In", value: totalBuyIn.formatted())
                        Spacer()
                        scorecardStat(label: "Out", value: totalChipsOut.formatted())
                        Spacer()
                        scorecardStat(label: "Club Pool", value: clubPoolChips.formatted(), valueColor: PokerColors.gold)
                    } else {
                        scorecardStat(label: "Players", value: "\(rows.count)")
                        Spacer()
                        scorecardStat(label: "Total Buy-In", value: totalBuyIn.formatted())
                        Spacer()
                        scorecardStat(label: "Total Chips Out", value: totalChipsOut.formatted())
                    }
                }
                .padding(12)
                .background(Color.black.opacity(0.24))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(spacing: 0) {
                HStack {
                    Text("Player")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("In")
                        .frame(width: 58, alignment: .trailing)
                    Text("Out")
                        .frame(width: 58, alignment: .trailing)
                    Text("Net")
                        .frame(width: 66, alignment: .trailing)
                }
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.05))

                ForEach(Array(rows.enumerated()), id: \.element.userId) { idx, row in
                    let netColor: Color = row.netDelta > 0
                        ? PokerColors.signalGood
                        : (row.netDelta < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
                    let netText = row.netDelta > 0 ? "+\(row.netDelta.formatted())" : row.netDelta.formatted()

                    HStack {
                        Text(row.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.chipsIn.formatted())
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(PokerColors.textMuted)
                            .frame(width: 58, alignment: .trailing)
                        Text(row.chipsOut.formatted())
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(PokerColors.textMuted)
                            .frame(width: 58, alignment: .trailing)
                        Text(netText)
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundColor(netColor)
                            .frame(width: 66, alignment: .trailing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)

                    if idx < rows.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07))
                    }
                }
            }
            .background(Color.black.opacity(0.20))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("\(tableCount) table\(tableCount == 1 ? "" : "s") combined")
                Spacer()
                Text("Ace Kicker")
                    .fontWeight(.bold)
                    .foregroundColor(PokerColors.gold.opacity(0.85))
            }
            .font(.system(size: 10.5))
            .foregroundColor(PokerColors.textMuted)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x0E261C), Color(hex: 0x08150F)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.gold.opacity(0.75), lineWidth: 1.5)
        )
    }

    private func scorecardStat(label: String, value: String, valueColor: Color = PokerColors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(valueColor)
        }
    }
}

struct TournamentScorecardCardView: View {
    let results: TournamentResultsResponse
    var includeClubPool: Bool = false

    var body: some View {
        let sorted = results.rankings.sorted { lhs, rhs in
            let lRank = lhs.finishRank ?? Int.max
            let rRank = rhs.finishRank ?? Int.max
            if lRank != rRank { return lRank < rRank }
            if lhs.payoutChips != rhs.payoutChips { return lhs.payoutChips > rhs.payoutChips }
            return lhs.displayName.lowercased() < rhs.displayName.lowercased()
        }
        let displayed = Array(sorted.prefix(10))

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 34, height: 34)
                    .background(PokerColors.feltCenter)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(PokerColors.gold.opacity(0.6), lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text(results.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    Text("Tournament Results Scorecard")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                }

                Spacer(minLength: 4)

                Text(results.status.displayLabel.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PokerColors.gold.opacity(0.16))
                    .clipShape(Capsule())
            }

            HStack {
                scorecardStat(label: "Entries", value: "\(results.totalEntries)")
                Spacer()
                scorecardStat(label: "Prize Pool", value: results.prizePoolChips.formatted(), valueColor: PokerColors.gold)
                if results.bountyPoolChips > 0 {
                    Spacer()
                    scorecardStat(label: "Bounties", value: results.bountyPoolChips.formatted())
                }
                if includeClubPool, let pool = results.clubPoolChips, pool > 0 {
                    Spacer()
                    scorecardStat(label: "Club Pool", value: pool.formatted(), valueColor: PokerColors.signalGood)
                }
            }
            .padding(12)
            .background(Color.black.opacity(0.24))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(spacing: 0) {
                HStack {
                    Text("#")
                        .frame(width: 28, alignment: .leading)
                    Text("Player")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if results.bountyPoolChips > 0 {
                        Text("KO")
                            .frame(width: 52, alignment: .trailing)
                    }
                    Text("Prize")
                        .frame(width: 68, alignment: .trailing)
                }
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.05))

                ForEach(Array(displayed.enumerated()), id: \.element.userId) { idx, row in
                    let rankStr = row.finishRank.map { "#\($0)" } ?? "—"
                    let medalColor: Color = {
                        switch row.finishRank {
                        case 1: return PokerColors.gold
                        case 2: return Color(red: 0.78, green: 0.82, blue: 0.86)
                        case 3: return Color(red: 0.80, green: 0.50, blue: 0.25)
                        default: return PokerColors.textMuted
                        }
                    }()

                    HStack {
                        Text(rankStr)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundColor(medalColor)
                            .frame(width: 28, alignment: .leading)
                        Text(row.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if results.bountyPoolChips > 0 {
                            Text(row.bountiesWonChips > 0 ? row.bountiesWonChips.formatted() : "—")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(row.bountiesWonChips > 0 ? PokerColors.signalFair : PokerColors.textMuted)
                                .frame(width: 52, alignment: .trailing)
                        }
                        Text(row.payoutChips > 0 ? row.payoutChips.formatted() : "—")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(row.payoutChips > 0 ? PokerColors.signalGood : PokerColors.textMuted)
                            .frame(width: 68, alignment: .trailing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)

                    if idx < displayed.count - 1 {
                        Divider().overlay(Color.white.opacity(0.07))
                    }
                }
            }
            .background(Color.black.opacity(0.20))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text(sorted.count > displayed.count ? "Top \(displayed.count) of \(sorted.count) • Play Chips" : "Play Chips • Virtual Prize Pool")
                Spacer()
                Text("Ace Kicker")
                    .fontWeight(.bold)
                    .foregroundColor(PokerColors.gold.opacity(0.85))
            }
            .font(.system(size: 10.5))
            .foregroundColor(PokerColors.textMuted)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x0E261C), Color(hex: 0x08150F)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.gold.opacity(0.75), lineWidth: 1.5)
        )
    }

    private func scorecardStat(label: String, value: String, valueColor: Color = PokerColors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(valueColor)
        }
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

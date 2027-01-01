import ClubPokerCore
import SwiftUI
import UIKit

private enum LedgerViewMode: String, CaseIterable {
    case summary = "Summary"
    case card = "Share Card"
    case book = "Club Book"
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
    var clubBookEnabled: Bool = false
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onBack: () -> Void

    @State private var mode: LedgerViewMode = .summary
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var ledger: CombinedLedgerResponse?
    @State private var sharePayload: ExportSharePayload?
    @State private var clubBook: ClubBookResponse?
    @State private var clubBookLoading: Bool = false
    @State private var clubBookError: String?
    @State private var clubBookStatus: String?
    @State private var cycles: [ClubLedgerCycleItem] = []
    @State private var selectedPeriodId: Int64?
    @State private var showClosePeriodSheet: Bool = false
    @State private var closeCarryForward: Bool = true
    @State private var closeBusy: Bool = false
    @State private var bookSubTab: Int = 0
    @State private var auditItems: [ClubBookAdjustmentItem] = []
    @State private var auditLoading: Bool = false
    @State private var activeBookMember: ClubBookMemberRow?
    @State private var bookActionBusy: Bool = false
    @State private var clubBankroll: ClubBankrollResponse?
    @State private var showIssueBankrollSheet: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            PokerHairlineDivider()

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
            if mode == .book, let status = clubBookStatus, !status.isEmpty {
                TopMessageBannerView(
                    message: status,
                    tone: .success,
                    onDismiss: { clubBookStatus = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            if mode == .book, let err = clubBookError, !err.isEmpty {
                TopMessageBannerView(
                    message: err,
                    tone: .error,
                    actionLabel: "Retry",
                    onAction: { Task { await loadClubBookAsync(periodOverride: selectedPeriodId) } },
                    onDismiss: { clubBookError = nil }
                )
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !isDirectBookMode {
                        let visibleModes: [LedgerViewMode] = clubBookEnabled ? LedgerViewMode.allCases : [.summary, .card]
                        HStack(spacing: 4) {
                            ForEach(visibleModes, id: \.self) { item in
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
                    }

                    if clubBookEnabled && mode == .book {
                        bookContent
                    } else if loading && ledger == nil {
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
                        case .book:
                            bookContent
                        }
                    } else if errorMessage == nil {
                        PokerSurfaceCard(padding: 16) {
                            Text(tableIds.isEmpty
                                ? "Select tables in Club Detail to view Summary or Share Card, or tap Club Book."
                                : "No ledger data found for the selected tables.")
                                .font(.system(size: 14))
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .refreshable {
                if mode == .book {
                    await loadClubBookAsync(periodOverride: selectedPeriodId)
                } else {
                    await loadCombinedLedgerAsync()
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(clubId)|\(tableIds.map(String.init).joined(separator: ","))|\(session.accessToken)|\(session.serverUrl)|\(clubBookEnabled)") {
            if clubBookEnabled && tableIds.isEmpty {
                mode = .book
                await loadClubBookAsync(periodOverride: selectedPeriodId)
            } else if !tableIds.isEmpty {
                await loadCombinedLedgerAsync()
            }
        }
        .onChange(of: mode) { _, next in
            if clubBookEnabled && next == .book {
                Task { await loadClubBookAsync(periodOverride: selectedPeriodId) }
            }
        }
        .onChange(of: selectedPeriodId) { _, next in
            if clubBookEnabled && mode == .book {
                Task { await loadClubBookAsync(periodOverride: next) }
            }
        }
        .task(id: clubBookStatus) {
            guard let status = clubBookStatus, !status.isEmpty else { return }
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled {
                clubBookStatus = nil
            }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .sheet(isPresented: $showClosePeriodSheet) {
            closePeriodSheetView
        }
        .sheet(isPresented: $showIssueBankrollSheet) {
            IssueClubBankrollSheet(
                members: clubBankroll?.members ?? [],
                busy: bookActionBusy,
                onSubmit: { userId, delta, reason in
                    Task { await issueBankrollAsync(userId: userId, delta: delta, reason: reason) }
                }
            )
        }
        .sheet(item: $activeBookMember) { member in
            ClubBookMemberActionSheet(
                member: member,
                allMembers: clubBook?.rows ?? [],
                busy: bookActionBusy,
                onSaveReconcile: { reconciled, note in
                    Task { await saveReconcile(userId: member.userId, reconciled: reconciled, note: note) }
                },
                onSaveAdjustment: { delta, reason in
                    Task { await saveAdjustment(userId: member.userId, delta: delta, reason: reason) }
                },
                onSaveTransfer: { toUserId, chips, reason in
                    Task { await saveTransfer(fromUserId: member.userId, toUserId: toUserId, chips: chips, reason: reason) }
                },
                onSaveLimits: { autoLimit, maxDeficit in
                    Task { await saveLimits(member: member, autoLimit: autoLimit, maxDeficit: maxDeficit) }
                }
            )
        }
    }

    private var isDirectBookMode: Bool {
        clubBookEnabled && tableIds.isEmpty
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
                Text(isDirectBookMode ? "\(clubName) Club Book" : "\(clubName) Ledger")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                Text(isDirectBookMode
                    ? (clubBook.map { "Period #\($0.periodId) • \($0.status)" } ?? "Ledger Period")
                    : "Combined from \(tableIds.count) table\(tableIds.count == 1 ? "" : "s")")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(PokerColors.goldBright)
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
                Task {
                    if mode == .book {
                        await loadClubBookAsync(periodOverride: selectedPeriodId)
                    } else {
                        await loadCombinedLedgerAsync()
                    }
                }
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
        .background(PokerColors.sheetBg)
    }

    @ViewBuilder
    private func summaryContent(_ data: CombinedLedgerResponse) -> some View {
        let sortedRows = data.rows.sorted { lhs, rhs in
            if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
            return lhs.displayName.lowercased() < rhs.displayName.lowercased()
        }

        if data.hasLiveTables {
            HStack(spacing: 8) {
                PokerStatusPill(text: "INCLUDES LIVE STACKS", tone: .live, leadingDot: true)
                Spacer(minLength: 4)
                Text("Live stacks reflect current chip counts")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                    .lineLimit(1)
            }
        }

        // KPI Summary Card
        if data.showSummaryTotals {
            PokerSurfaceCard(accentBorder: true, cornerRadius: 16, padding: 14) {
                HStack(spacing: 8) {
                    if let pool = data.totalClubPoolChips, pool > 0 {
                        statBlock(label: "Players", value: "\(sortedRows.count)")
                        Spacer(minLength: 4)
                        statBlock(label: "Chips In", value: data.totalBuyIn.formatted())
                        Spacer(minLength: 4)
                        statBlock(label: data.hasLiveTables ? "Out/Stack" : "Chips Out", value: data.totalChipsOut.formatted())
                        Spacer(minLength: 4)
                        statBlock(label: "Club Pool", value: pool.formatted(), valueColor: PokerColors.goldBright)
                    } else {
                        statBlock(label: "Players", value: "\(sortedRows.count)")
                        Spacer(minLength: 4)
                        statBlock(label: "Chips In", value: data.totalBuyIn.formatted())
                        Spacer(minLength: 4)
                        statBlock(label: "Chips Out", value: data.totalChipsOut.formatted())
                    }
                }
            }
        }

        if data.showSummaryTotals && data.netCheck != 0 {
            let diff = data.netCheck > 0 ? "+\(data.netCheck.formatted())" : data.netCheck.formatted()
            PokerStatusPill(text: "Unbalanced by \(diff) Play Chips", tone: .danger, systemImage: "exclamationmark.triangle.fill")
        }

        if sortedRows.isEmpty {
            PokerSurfaceCard(padding: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Player Sessions")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    Text("None of the selected tables have recorded player buy-ins yet.")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
        } else {
            PokerSurfaceCard(cornerRadius: 16, padding: 0) {
                VStack(spacing: 0) {
                    HStack {
                        Text("Player")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Chips In")
                            .frame(width: 68, alignment: .trailing)
                        Text("Chips Out")
                            .frame(width: 68, alignment: .trailing)
                        Text("Net Delta")
                            .frame(width: 72, alignment: .trailing)
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(PokerColors.goldBright)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(PokerColors.surfaceElevated.opacity(0.65))

                    PokerHairlineDivider(color: PokerColors.borderGold.opacity(0.35))

                    ForEach(Array(sortedRows.enumerated()), id: \.element.userId) { idx, row in
                        playerLedgerRow(row)
                        if idx < sortedRows.count - 1 {
                            PokerHairlineDivider()
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }

        if clubBookEnabled {
            let plan = data.balancePlan.isEmpty
                ? computeBalancePlan(data.rows.map { ($0.userId, $0.displayName, $0.netDelta) })
                : data.balancePlan
            if !plan.isEmpty {
                BalancePlanCollapsibleCardView(
                    title: data.clubName,
                    transfers: plan,
                    onShare: { text in
                        sharePayload = ExportSharePayload(items: [text])
                    }
                )
            }
        }

        PokerSectionHeader(
            title: "Tables Included",
            systemImage: "tablecells",
            badgeText: "\(data.tables.count)"
        )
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
                .font(.system(size: 16, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
                .font(.system(size: 12, design: .monospaced).monospacedDigit())
                .foregroundColor(PokerColors.textMuted)
                .frame(width: 68, alignment: .trailing)

            Text(row.chipsOut.formatted())
                .font(.system(size: 12, design: .monospaced).monospacedDigit())
                .foregroundColor(PokerColors.textPrimary)
                .frame(width: 68, alignment: .trailing)

            Text(netText)
                .font(.system(size: 14, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundColor(netColor)
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func includedTableRow(_ tbl: CombinedLedgerTableItem) -> some View {
        let isLive = tbl.isLive
        let gameLabel = formatReadableVariantName(tbl.variant)
        return PokerSurfaceCard(accentBorder: isLive, cornerRadius: 14, padding: 12) {
            HStack(spacing: 8) {
                Button {
                    onOpenTableLedger(String(tbl.tableId), tbl.tableName)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(tbl.tableName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(PokerColors.textPrimary)
                                .lineLimit(1)
                            PokerStatusPill(
                                text: isLive ? "Live" : "Ended",
                                tone: isLive ? .live : .neutral,
                                leadingDot: isLive
                            )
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
                            .font(.system(size: 11).monospacedDigit())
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
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        onOpenTableLedger(String(tbl.tableId), tbl.tableName)
                    } label: {
                        Text("Ledger")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.goldBright)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(PokerColors.borderGold, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func shareCardContent(_ data: CombinedLedgerResponse) -> some View {
        let sortedRows = data.rows.sorted { lhs, rhs in
            if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
            return lhs.displayName.lowercased() < rhs.displayName.lowercased()
        }
        PokerSurfaceCard(cornerRadius: 16, padding: 14) {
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
                        .padding(.vertical, 8)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        }
    }

    private func loadCombinedLedgerAsync() async {
        guard !tableIds.isEmpty else {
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

                PokerStatusPill(
                    text: hasLiveTables ? "LIVE" : "SETTLED",
                    tone: hasLiveTables ? .live : .neutral,
                    leadingDot: hasLiveTables
                )
            }

            if showSummaryTotals {
                HStack {
                    if clubPoolChips > 0 {
                        scorecardStat(label: "Players", value: "\(rows.count)")
                        Spacer()
                        scorecardStat(label: "Chips In", value: totalBuyIn.formatted())
                        Spacer()
                        scorecardStat(label: "Chips Out", value: totalChipsOut.formatted())
                        Spacer()
                        scorecardStat(label: "Club Pool", value: clubPoolChips.formatted(), valueColor: PokerColors.goldBright)
                    } else {
                        scorecardStat(label: "Players", value: "\(rows.count)")
                        Spacer()
                        scorecardStat(label: "Chips In", value: totalBuyIn.formatted())
                        Spacer()
                        scorecardStat(label: "Chips Out", value: totalChipsOut.formatted())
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
                        PokerHairlineDivider()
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

                PokerStatusPill(text: results.status.displayLabel.uppercased(), tone: .gold)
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
                        PokerHairlineDivider()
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

private extension ClubLedgerScreen {
    @ViewBuilder
    var bookContent: some View {
        if !cycles.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(cycles, id: \.periodId) { cycle in
                        let selected = (selectedPeriodId == nil && cycle.status.caseInsensitiveCompare("Active") == .orderedSame) || selectedPeriodId == cycle.periodId
                        let isActive = cycle.status.caseInsensitiveCompare("Active") == .orderedSame
                        Button {
                            selectedPeriodId = isActive ? nil : cycle.periodId
                        } label: {
                            Text(isActive ? "Active #\(cycle.periodId)" : "Period #\(cycle.periodId)")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(selected ? PokerColors.goldBright : PokerColors.textMuted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(selected ? PokerColors.gold.opacity(0.16) : PokerColors.surfaceDark, in: Capsule())
                                .overlay(Capsule().strokeBorder(selected ? PokerColors.gold : PokerColors.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }

        if clubBookLoading && clubBook == nil {
            HStack {
                Spacer()
                ProgressView().tint(PokerColors.gold)
                Spacer()
            }
            .padding(.vertical, 40)
        } else if let data = clubBook {
            let reconciledCount = data.rows.filter(\.reconciled).count

            if data.canManageBook {
                HStack(spacing: 8) {
                    ForEach([(0, "Standings"), (1, "Audit Log")], id: \.0) { idx, label in
                        let selected = bookSubTab == idx
                        Button {
                            bookSubTab = idx
                            if idx == 1 {
                                Task { await loadAuditLogAsync() }
                            }
                        } label: {
                            Text(label)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(selected ? PokerColors.goldBright : PokerColors.textMuted)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(selected ? PokerColors.gold.opacity(0.16) : PokerColors.surfaceDark, in: Capsule())
                                .overlay(Capsule().strokeBorder(selected ? PokerColors.gold : PokerColors.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if data.status.caseInsensitiveCompare("Active") == .orderedSame {
                        Button {
                            closeCarryForward = true
                            showClosePeriodSheet = true
                        } label: {
                            Text("Close Period")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(PokerColors.onGold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if data.canManageBook && bookSubTab == 1 {
                PokerSurfaceCard(cornerRadius: 16, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Audit Log • Period #\(data.periodId)")
                            .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                            .foregroundColor(PokerColors.goldBright)
                        if auditLoading {
                            ProgressView().tint(PokerColors.gold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else if auditItems.isEmpty {
                            Text("No adjustments recorded in this period.")
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.textMuted)
                        } else {
                            ForEach(auditItems) { item in
                                let color = item.deltaChips >= 0 ? PokerColors.signalGood : PokerColors.signalPoor
                                let deltaStr = item.deltaChips > 0 ? "+\(item.deltaChips.formatted())" : item.deltaChips.formatted()
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(item.targetDisplayName)
                                            .font(.system(size: 13.5, weight: .bold))
                                            .foregroundColor(PokerColors.textPrimary)
                                        Spacer()
                                        Text(deltaStr)
                                            .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                                            .foregroundColor(color)
                                    }
                                    Text("\(item.adjustmentKind.replacingOccurrences(of: "_", with: " ")) • by \(item.actorDisplayName)")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(PokerColors.gold)
                                    if !item.reason.isEmpty {
                                        Text(item.reason)
                                            .font(.system(size: 11.5))
                                            .foregroundColor(PokerColors.textMuted)
                                    }
                                }
                                .padding(11)
                                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
            } else {

            PokerSurfaceCard(accentBorder: data.status.caseInsensitiveCompare("Active") == .orderedSame, cornerRadius: 16, padding: 14) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        statBlock(label: "Members", value: "\(data.rows.count)")
                        Spacer(minLength: 4)
                        statBlock(label: "Chips In", value: data.totalChipsIn.formatted())
                        Spacer(minLength: 4)
                        statBlock(label: "Chips Out", value: data.totalChipsOut.formatted())
                        Spacer(minLength: 4)
                        statBlock(label: "Reconciled", value: "\(reconciledCount)/\(data.rows.count)")
                    }
                    if let pool = data.totalClubPoolChips, pool > 0 {
                        PokerHairlineDivider()
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Club Pool")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(PokerColors.gold)
                                Text("Owner/Manager private • Play Chips")
                                    .font(.system(size: 10))
                                    .foregroundColor(PokerColors.textMuted)
                            }
                            Spacer()
                            Text(pool.formatted())
                                .font(.system(size: 16, weight: .bold, design: .monospaced).monospacedDigit())
                                .foregroundColor(PokerColors.goldBright)
                        }
                    }
                }
            }

            if let bankroll = clubBankroll, bankroll.clubBankrollEnabled {
                PokerSurfaceCard(accentBorder: true, cornerRadius: 16, padding: 14) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Club Play Chips Bankroll")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                            Text("Your Balance: \(bankroll.myBalanceChips.formatted()) Play Chips")
                                .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                                .foregroundColor(PokerColors.textPrimary)
                            if let issued = bankroll.totalIssuedChips {
                                Text("Total Issued: \(issued.formatted()) Play Chips")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundColor(PokerColors.textMuted)
                            }
                        }
                        Spacer()
                        if bankroll.canManageBankroll {
                            Button {
                                showIssueBankrollSheet = true
                            } label: {
                                Text("Issue / Reclaim")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(PokerColors.onGold)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if !data.balancePlan.isEmpty {
                BalancePlanCollapsibleCardView(
                    title: "\(clubName) • Period #\(data.periodId)",
                    transfers: data.balancePlan,
                    onShare: { text in
                        sharePayload = ExportSharePayload(items: [text])
                    },
                    onApplyTransfer: (data.canManageBook && data.status.caseInsensitiveCompare("Active") == .orderedSame)
                        ? { item in Task { await applyBalancePlanTransferAsync(item) } }
                        : nil,
                    applyBusy: bookActionBusy
                )
            }

            if data.rows.isEmpty {
                PokerSurfaceCard(padding: 16) {
                    Text("No member standings recorded for this Ledger Period yet.")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.textMuted)
                }
            } else {
                PokerSurfaceCard(cornerRadius: 16, padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(data.rows.enumerated()), id: \.element.userId) { idx, row in
                            bookMemberRowView(row, canManage: data.canManageBook, periodId: data.periodId)
                            if idx < data.rows.count - 1 {
                                PokerHairlineDivider()
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }

            Text("Play Chips • No Cash Value")
                .font(.system(size: 11))
                .foregroundColor(PokerColors.textMuted.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    func bookMemberRowView(_ row: ClubBookMemberRow, canManage: Bool, periodId: Int64) -> some View {
        let standingColor: Color = row.standingChips > 0
            ? PokerColors.signalGood
            : (row.standingChips < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
        let standingText = row.standingChips > 0 ? "+\(row.standingChips.formatted())" : row.standingChips.formatted()

        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.displayName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                let sessSign = row.sessionsNet > 0 ? "+" : ""
                let adjSign = row.adjustmentsNet > 0 ? "+" : ""
                Text("Open \(row.openingChips.formatted()) • Sess \(sessSign)\(row.sessionsNet.formatted()) • Adj \(adjSign)\(row.adjustmentsNet.formatted())")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(PokerColors.textMuted)
                    .lineLimit(1)
                let badges = [
                    row.autoApproveLimit.map { "Auto ≤ \($0.formatted())" },
                    row.maxPeriodDeficit.map { "Max Deficit \($0.formatted())" },
                ].compactMap { $0 }
                if !badges.isEmpty {
                    Text(badges.joined(separator: " • "))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundColor(PokerColors.gold)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                Text(standingText)
                    .font(.system(size: 14, weight: .bold, design: .monospaced).monospacedDigit())
                    .foregroundColor(standingColor)
                if canManage {
                    Button {
                        Task {
                            await saveReconcile(userId: row.userId, reconciled: !row.reconciled, note: row.reconciledNote)
                        }
                    } label: {
                        Text(row.reconciled ? "Reconciled" : "Mark Reconciled")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(row.reconciled ? PokerColors.signalGood : PokerColors.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(row.reconciled ? PokerColors.signalGood.opacity(0.18) : PokerColors.surfaceElevated, in: Capsule())
                            .overlay(Capsule().strokeBorder(row.reconciled ? PokerColors.signalGood : PokerColors.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                } else if row.reconciled {
                    Text("Reconciled")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(PokerColors.signalGood)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .onTapGesture {
            if canManage {
                activeBookMember = row
            }
        }
    }

    var closePeriodSheetView: some View {
        let unreconciledCount = clubBook?.rows.filter { !$0.reconciled && $0.standingChips != 0 }.count ?? 0
        return NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(unreconciledCount == 0
                    ? "All members with non-zero Play Chips standings are reconciled."
                    : "\(unreconciledCount) member\(unreconciledCount == 1 ? "" : "s") still have unreconciled Play Chips balances.")
                    .font(.system(size: 13.5))
                    .foregroundColor(PokerColors.textMuted)

                Toggle(isOn: $closeCarryForward) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Carry forward unreconciled balances")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                        Text("Off starts the next Ledger Period at 0.")
                            .font(.system(size: 11.5))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
                .tint(PokerColors.gold)

                Button {
                    Task { await confirmClosePeriodAsync() }
                } label: {
                    Text(closeBusy ? "Closing..." : "Close Period")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(closeBusy)

                Spacer()
            }
            .padding(18)
            .background(PokerColors.deepBg.ignoresSafeArea())
            .navigationTitle("Close Ledger Period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showClosePeriodSheet = false }
                        .disabled(closeBusy)
                }
            }
        }
        .presentationDetents([.medium])
    }

    @MainActor
    func loadClubBookAsync(periodOverride: Int64?) async {
        clubBookLoading = true
        clubBookError = nil
        async let cyclesRes = api.listClubLedgerCycles(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId)
        async let bankrollRes = api.getClubBankroll(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId)
        async let bookRes = api.getClubBook(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId, periodId: periodOverride)
        if case let .success(c) = await cyclesRes {
            cycles = c.cycles
        }
        if case let .success(br) = await bankrollRes {
            clubBankroll = br
        }
        switch await bookRes {
        case let .success(b):
            clubBook = b
        case let .failure(err):
            if !isBenignCancellationError(err) {
                clubBookError = err.userFriendlyMessage(fallback: "Failed to load Club Book")
            }
        }
        clubBookLoading = false
    }

    @MainActor
    func loadAuditLogAsync() async {
        auditLoading = true
        let res = await api.listClubBookAdjustments(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId, periodId: selectedPeriodId)
        if case let .success(items) = res {
            auditItems = items
        } else if case let .failure(err) = res, !isBenignCancellationError(err) {
            clubBookError = err.userFriendlyMessage(fallback: "Unable to load audit log")
        }
        auditLoading = false
    }

    @MainActor
    func confirmClosePeriodAsync() async {
        closeBusy = true
        let res = await api.closeClubLedgerCycle(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            carryForwardUnreconciled: closeCarryForward
        )
        closeBusy = false
        switch res {
        case let .success(resp):
            showClosePeriodSheet = false
            selectedPeriodId = nil
            clubBookStatus = resp.carriedForwardCount > 0
                ? "Opened Period #\(resp.newPeriodId) • Carried forward \(resp.carriedForwardCount) balances"
                : "Opened Period #\(resp.newPeriodId)"
            await loadClubBookAsync(periodOverride: nil)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to close Ledger Period")
        }
    }

    @MainActor
    func saveReconcile(userId: Int64, reconciled: Bool, note: String) async {
        bookActionBusy = true
        let res = await api.setClubBookReconciled(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            periodId: clubBook?.periodId,
            userId: userId,
            reconciled: reconciled,
            note: note
        )
        bookActionBusy = false
        switch res {
        case .success:
            activeBookMember = nil
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to update reconciliation")
        }
    }

    @MainActor
    func saveAdjustment(userId: Int64, delta: Int64, reason: String) async {
        bookActionBusy = true
        let res = await api.createClubBookAdjustment(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            targetUserId: userId,
            deltaChips: delta,
            reason: reason
        )
        bookActionBusy = false
        switch res {
        case .success:
            activeBookMember = nil
            clubBookStatus = "Chip adjustment recorded"
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to record chip adjustment")
        }
    }

    @MainActor
    func saveTransfer(fromUserId: Int64, toUserId: Int64, chips: Int64, reason: String) async {
        bookActionBusy = true
        let res = await api.createClubBookMemberTransfer(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            fromUserId: fromUserId,
            toUserId: toUserId,
            chips: chips,
            reason: reason
        )
        bookActionBusy = false
        switch res {
        case .success:
            activeBookMember = nil
            clubBookStatus = "Member transfer recorded"
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to record transfer")
        }
    }

    @MainActor
    func saveLimits(member: ClubBookMemberRow, autoLimit: Int64?, maxDeficit: Int64?) async {
        bookActionBusy = true
        let res = await api.updateMemberChipLimit(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            userId: member.userId,
            limitScope: member.limitScope,
            autoApproveLimit: autoLimit,
            maxPeriodDeficit: maxDeficit
        )
        bookActionBusy = false
        switch res {
        case .success:
            activeBookMember = nil
            clubBookStatus = "Updated Chip Limits for \(member.displayName)"
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to update Chip Limits")
        }
    }

    @MainActor
    func applyBalancePlanTransferAsync(_ item: BalanceTransferItem) async {
        bookActionBusy = true
        let res = await api.transferClubBankroll(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            fromUserId: item.fromUserId,
            toUserId: item.toUserId,
            chips: item.chips,
            reason: "Balance Plan transfer",
            applyToClubBook: true
        )
        bookActionBusy = false
        switch res {
        case .success:
            clubBookStatus = "Applied \(item.chips.formatted()) Play Chips: \(item.fromDisplayName) → \(item.toDisplayName)"
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to apply transfer")
        }
    }

    @MainActor
    func issueBankrollAsync(userId: Int64, delta: Int64, reason: String) async {
        bookActionBusy = true
        let res = await api.issueClubBankroll(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            userId: userId,
            deltaChips: delta,
            reason: reason
        )
        bookActionBusy = false
        switch res {
        case .success:
            showIssueBankrollSheet = false
            clubBookStatus = delta > 0
                ? "Issued \(delta.formatted()) Play Chips"
                : "Reclaimed \((-delta).formatted()) Play Chips"
            await loadClubBookAsync(periodOverride: selectedPeriodId)
        case let .failure(err):
            clubBookError = err.userFriendlyMessage(fallback: "Unable to update Play Chips balance")
        }
    }
}

private struct IssueClubBankrollSheet: View {
    let members: [ClubBankrollMemberRow]
    let busy: Bool
    let onSubmit: (Int64, Int64, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedUserId: Int64?
    @State private var amountText: String = ""
    @State private var reason: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if members.isEmpty {
                    Text("No active members found.")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.textMuted)
                } else {
                    Picker("Member", selection: Binding(
                        get: { selectedUserId ?? members[0].userId },
                        set: { selectedUserId = $0 }
                    )) {
                        ForEach(members) { m in
                            Text("\(m.displayName) (\(m.balanceChips.formatted()))").tag(m.userId)
                        }
                    }
                    TextField("Play Chips (+ issue, - reclaim)", text: $amountText)
                        .keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.roundedBorder)
                    TextField("Reason (optional)", text: $reason)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        guard let uid = selectedUserId ?? members.first?.userId,
                              let d = Int64(amountText.trimmingCharacters(in: .whitespaces)), d != 0 else { return }
                        onSubmit(uid, d, reason.trimmingCharacters(in: .whitespacesAndNewlines))
                    } label: {
                        Text(busy ? "Saving..." : "Save")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(busy)
                }
                Spacer()
            }
            .padding(18)
            .background(PokerColors.deepBg.ignoresSafeArea())
            .navigationTitle("Issue / Reclaim Play Chips")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct ClubBookMemberActionSheet: View {
    let member: ClubBookMemberRow
    let allMembers: [ClubBookMemberRow]
    let busy: Bool
    let onSaveReconcile: (Bool, String) -> Void
    let onSaveAdjustment: (Int64, String) -> Void
    let onSaveTransfer: (Int64, Int64, String) -> Void
    let onSaveLimits: (Int64?, Int64?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tab: Int = 0
    @State private var reconciled: Bool
    @State private var note: String
    @State private var adjDelta: String = ""
    @State private var adjReason: String = ""
    @State private var selectedToId: Int64?
    @State private var transferChips: String = ""
    @State private var transferReason: String = ""
    @State private var autoLimitText: String
    @State private var maxDeficitText: String

    init(
        member: ClubBookMemberRow,
        allMembers: [ClubBookMemberRow],
        busy: Bool,
        onSaveReconcile: @escaping (Bool, String) -> Void,
        onSaveAdjustment: @escaping (Int64, String) -> Void,
        onSaveTransfer: @escaping (Int64, Int64, String) -> Void,
        onSaveLimits: @escaping (Int64?, Int64?) -> Void
    ) {
        self.member = member
        self.allMembers = allMembers
        self.busy = busy
        self.onSaveReconcile = onSaveReconcile
        self.onSaveAdjustment = onSaveAdjustment
        self.onSaveTransfer = onSaveTransfer
        self.onSaveLimits = onSaveLimits
        _reconciled = State(initialValue: member.reconciled)
        _note = State(initialValue: member.reconciledNote)
        _selectedToId = State(initialValue: allMembers.first { $0.userId != member.userId }?.userId)
        _autoLimitText = State(initialValue: member.autoApproveLimit.map(String.init) ?? "")
        _maxDeficitText = State(initialValue: member.maxPeriodDeficit.map(String.init) ?? "")
    }

    var body: some View {
        let others = allMembers.filter { $0.userId != member.userId }
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Action", selection: $tab) {
                    Text("Reconcile").tag(0)
                    Text("Adjust").tag(1)
                    Text("Transfer").tag(2)
                    Text("Limits").tag(3)
                }
                .pickerStyle(.segmented)

                switch tab {
                case 0:
                    Toggle("Marked Reconciled", isOn: $reconciled).tint(PokerColors.gold)
                    TextField("Note (optional)", text: $note)
                        .textFieldStyle(.roundedBorder)
                case 1:
                    TextField("Play Chips delta (e.g. -500 or 500)", text: $adjDelta)
                        .keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.roundedBorder)
                    TextField("Reason", text: $adjReason)
                        .textFieldStyle(.roundedBorder)
                case 2:
                    if others.isEmpty {
                        Text("No other members in this period.")
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.textMuted)
                    } else {
                        Picker("To Member", selection: Binding(
                            get: { selectedToId ?? others[0].userId },
                            set: { selectedToId = $0 }
                        )) {
                            ForEach(others) { m in
                                Text(m.displayName).tag(m.userId)
                            }
                        }
                        TextField("Play Chips to transfer", text: $transferChips)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                        TextField("Reason", text: $transferReason)
                            .textFieldStyle(.roundedBorder)
                    }
                default:
                    Text("Exceeding limits routes buy-ins to Floor Approval.")
                        .font(.system(size: 11.5))
                        .foregroundColor(PokerColors.textMuted)
                    TextField("Auto-Approve Limit (blank = unlimited)", text: $autoLimitText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                    TextField("Max Period Deficit (blank = unlimited)", text: $maxDeficitText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                }

                Button {
                    switch tab {
                    case 0:
                        onSaveReconcile(reconciled, note.trimmingCharacters(in: .whitespacesAndNewlines))
                    case 1:
                        guard let d = Int64(adjDelta.trimmingCharacters(in: .whitespaces)), d != 0 else { return }
                        let r = adjReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !r.isEmpty else { return }
                        onSaveAdjustment(d, r)
                    case 2:
                        guard let toId = selectedToId ?? others.first?.userId,
                              let chips = Int64(transferChips.trimmingCharacters(in: .whitespaces)), chips > 0 else { return }
                        let r = transferReason.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !r.isEmpty else { return }
                        onSaveTransfer(toId, chips, r)
                    default:
                        let autoL = Int64(autoLimitText.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
                        let maxD = Int64(maxDeficitText.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
                        onSaveLimits(autoL, maxD)
                    }
                } label: {
                    Text(busy ? "Saving..." : "Save")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(busy)

                Spacer()
            }
            .padding(18)
            .background(PokerColors.deepBg.ignoresSafeArea())
            .navigationTitle(member.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(busy)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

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
    let onOpenTableLedger: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    let onBack: () -> Void

    @State private var mode: LedgerViewMode = .summary
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var statusNotice: String?
    @State private var ledgerData: ClubLedgerData?
    @State private var memberNames: [Int64: String] = [:]
    @State private var cycles: [ClubLedgerCycleItem] = []
    @State private var cycleTables: [ClubCycleTableItem] = []
    @State private var selectedPeriodId: Int64?
    @State private var canCloseCycle: Bool = false
    @State private var runningClubTables: Int = 0
    @State private var showEndCycleDialog: Bool = false
    @State private var closingCycle: Bool = false
    @State private var ledgerPngData: Data?
    @State private var ledgerImage: UIImage?
    @State private var sharePayload: ExportSharePayload?

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Summary vs Share Card toggle
                    HStack(spacing: 4) {
                        ForEach(LedgerViewMode.allCases, id: \.self) { item in
                            let selected = mode == item
                            Button {
                                if mode != item {
                                    mode = item
                                    if ledgerData == nil {
                                        Task { await loadLedgerAsync(targetMode: item, targetPeriodId: selectedPeriodId) }
                                    }
                                }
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

                    // Settlement Cycle selector chips
                    if !cycles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(cycles, id: \.periodId) { cycle in
                                    let isSelected = selectedPeriodId == nil ? cycle.isActive : (selectedPeriodId == cycle.periodId)
                                    Button {
                                        let nextPid = cycle.isActive ? nil : cycle.periodId
                                        selectedPeriodId = nextPid
                                        Task { await loadLedgerAsync(targetMode: mode, targetPeriodId: nextPid) }
                                    } label: {
                                        Text(formatCycleChipLabel(cycle))
                                            .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                            .foregroundColor(isSelected ? PokerColors.onGold : PokerColors.textPrimary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(isSelected ? PokerColors.gold : PokerColors.surfaceDark)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .strokeBorder(isSelected ? PokerColors.gold : PokerColors.surfaceElevated, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if let statusNotice {
                        HStack {
                            Text(statusNotice)
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.signalGood)
                            Spacer()
                            Button("OK") { self.statusNotice = nil }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                        }
                        .padding(12)
                        .background(PokerColors.emeraldAction.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if let errorMessage {
                        HStack {
                            Text(errorMessage)
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.errorTint)
                            Spacer()
                            Button("Retry") {
                                Task { await loadLedgerAsync(targetMode: mode, targetPeriodId: selectedPeriodId) }
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                        }
                        .padding(12)
                        .background(PokerColors.crimsonFold.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if loading && ledgerData == nullGuard && ledgerImage == nil {
                        HStack {
                            Spacer()
                            ProgressView().tint(PokerColors.gold)
                            Spacer()
                        }
                        .padding(.vertical, 44)
                    } else {
                        switch mode {
                        case .summary:
                            summaryContent
                        case .card:
                            shareCardContent
                        }
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .refreshable {
                await loadLedgerAsync(targetMode: mode, targetPeriodId: selectedPeriodId)
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(clubId)|\(session.accessToken)|\(session.serverUrl)") {
            await loadLedgerAsync(targetMode: mode, targetPeriodId: selectedPeriodId)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .alert("End Current Settlement Cycle?", isPresented: $showEndCycleDialog) {
            Button("Cancel", role: .cancel) {}
            Button(closingCycle ? "Archiving…" : "End & Start New") {
                closeSettlementCycle()
            }
            .disabled(closingCycle)
        } message: {
            if runningClubTables > 0 {
                Text("This will archive the current cycle's totals and open a fresh settlement cycle starting at 0. Heads-up: \(runningClubTables) club table(s) are currently running and players still seated will settle into the new cycle unless terminated first.")
            } else {
                Text("This will archive the current cycle's totals (so you can still review or share them anytime) and open a fresh settlement cycle starting at 0.")
            }
        }
    }

    private var nullGuard: ClubLedgerData? { nil }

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
                Text("All tables • Settlement cycle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
            }
            Spacer()

            if mode == .summary, let data = ledgerData {
                Menu {
                    Button {
                        let text = formatClubLedgerShareText(clubName: clubName, data: data, nameFor: resolvePlayerName)
                        sharePayload = ExportSharePayload(items: [text])
                    } label: {
                        Label("Share Summary Text", systemImage: "text.alignleft")
                    }
                    Button {
                        exportCsv(data.rawCsv)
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
                Task { await loadLedgerAsync(targetMode: mode, targetPeriodId: selectedPeriodId) }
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
    private var summaryContent: some View {
        if let data = ledgerData {
            let sortedRows = data.rows.sorted { $0.netDelta > $1.netDelta }
            let totalIn = sortedRows.reduce(Int64(0)) { $0 + $1.chipsIn }
            let totalOut = sortedRows.reduce(Int64(0)) { $0 + $1.chipsOut }
            let viewingActive = selectedPeriodId == nil ||
                (cycles.first { $0.periodId == selectedPeriodId }?.isActive == true)

            HStack {
                Text(viewingActive ? "ACTIVE SETTLEMENT CYCLE" : "ARCHIVED CYCLE")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(viewingActive ? PokerColors.signalGood : PokerColors.textMuted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(viewingActive ? PokerColors.signalGood.opacity(0.16) : PokerColors.surfaceElevated)
                    .clipShape(Capsule())

                Spacer()

                if canCloseCycle && viewingActive {
                    Button {
                        showEndCycleDialog = true
                    } label: {
                        Text("End Cycle & Reset")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(PokerColors.gold.opacity(0.7), lineWidth: 1)
                            )
                    }
                } else {
                    Text("Spans all club tables")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
            }

            // KPI Summary Card
            HStack {
                statBlock(label: "Players", value: "\(sortedRows.count)")
                Spacer()
                statBlock(label: "Total Buy-In", value: "\(totalIn)")
                Spacer()
                statBlock(label: "Total Cash-Out", value: "\(totalOut)")
            }
            .padding(14)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))

            if sortedRows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Completed Sessions Yet")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    Text("Player totals across all club tables will appear here once players stand up or a table is terminated.")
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

                    ForEach(Array(sortedRows.enumerated()), id: \.offset) { idx, row in
                        playerLedgerRow(playerName: resolvePlayerName(row.userId), row: row)
                        if idx < sortedRows.count - 1 {
                            Divider().overlay(Color.white.opacity(0.08))
                        }
                    }
                }
                .background(PokerColors.surfaceDark)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            // Tables Included in Cycle
            Text("Tables Included in Cycle (\(cycleTables.count))")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(PokerColors.textPrimary)
                .padding(.top, 4)

            if cycleTables.isEmpty {
                Text("No settled table sessions recorded in this cycle yet.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(PokerColors.surfaceDark)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(cycleTables, id: \.tableId) { tbl in
                    cycleTableRow(tbl)
                }
            }
        }
    }

    private func statBlock(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
        }
    }

    private func playerLedgerRow(playerName: String, row: ClubLedgerRow) -> some View {
        let netColor: Color = row.netDelta > 0 ? PokerColors.signalGood : (row.netDelta < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
        let netText = row.netDelta > 0 ? "+\(row.netDelta)" : "\(row.netDelta)"

        var subtitleParts: [String] = []
        if row.handsPlayed > 0 { subtitleParts.append("\(row.handsPlayed) hands") }
        if row.manualAdjustments != 0 {
            let adj = row.manualAdjustments > 0 ? "+\(row.manualAdjustments)" : "\(row.manualAdjustments)"
            subtitleParts.append("Adj \(adj)")
        }

        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(playerName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                if !subtitleParts.isEmpty {
                    Text(subtitleParts.joined(separator: " • "))
                        .font(.system(size: 10))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(row.chipsIn)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(PokerColors.textMuted)
                .frame(width: 68, alignment: .trailing)

            Text("\(row.chipsOut)")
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

    private func cycleTableRow(_ tbl: ClubCycleTableItem) -> some View {
        let isLive = tbl.status.caseInsensitiveCompare("Active") == .orderedSame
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
                        Text(isLive ? "Running" : "Terminated")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isLive ? PokerColors.signalGood : PokerColors.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(isLive ? PokerColors.emeraldAction.opacity(0.2) : PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Text("\(tbl.playerCount) players • In \(tbl.totalBuyIn) • Out \(tbl.totalCashOut)")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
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
            }
        }
        .padding(12)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var shareCardContent: some View {
        if let ledgerData {
            let sortedRows = ledgerData.rows.sorted { $0.netDelta > $1.netDelta }
            let selectedCycle = cycles.first { cycle in
                selectedPeriodId == nil ? cycle.isActive : (cycle.periodId == selectedPeriodId)
            }
            let cycleBadgeText = selectedCycle.map { formatCycleChipLabel($0) } ?? "Current Cycle"
            let viewingActive = selectedCycle?.isActive ?? (selectedPeriodId == nil)
            let namedRows = sortedRows.map { r in
                (name: resolvePlayerName(r.userId), chipsIn: r.chipsIn, chipsOut: r.chipsOut, netDelta: r.netDelta)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Shareable Club Scorecard")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    Spacer()
                    Button {
                        exportNativeScorecard(
                            clubName: clubName,
                            cycleLabel: cycleBadgeText,
                            isActive: viewingActive,
                            tableCount: cycleTables.count,
                            rows: namedRows
                        )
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
                    clubName: clubName,
                    cycleLabel: cycleBadgeText,
                    isActive: viewingActive,
                    tableCount: cycleTables.count,
                    rows: namedRows
                )
            }
            .padding(14)
            .background(PokerColors.surfaceDark)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        } else if errorMessage == nil {
            Text("No settlement data available yet.")
                .font(.system(size: 14))
                .foregroundColor(PokerColors.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(PokerColors.surfaceDark)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    private func resolvePlayerName(_ userId: Int64) -> String {
        if let name = memberNames[userId], !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return "Club Member"
    }

    private func loadLedgerAsync(targetMode: LedgerViewMode, targetPeriodId: Int64?) async {
        loading = true
        errorMessage = nil

        async let membersTask = api.listClubMembers(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId)
        async let cyclesTask = api.listClubLedgerCycles(serverUrl: session.serverUrl, token: session.accessToken, clubId: clubId)
        async let tablesTask = api.listClubCycleTables(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            periodId: targetPeriodId
        )

        let (membersRes, cyclesRes, tablesRes) = await (membersTask, cyclesTask, tablesTask)
        if case let .success(resp) = membersRes {
            var map: [Int64: String] = [:]
            for m in resp.members + resp.pendingRequests {
                let clean = m.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                map[m.userId] = clean.isEmpty ? "Club Member" : m.nickname
            }
            memberNames = map
        }
        if case let .success(cResp) = cyclesRes {
            cycles = cResp.cycles
            canCloseCycle = cResp.canCloseCycle
            runningClubTables = cResp.runningClubTables
        }
        if case let .success(tList) = tablesRes {
            cycleTables = tList
        }

        let csvRes = await api.getClubLedgerCsv(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            clubId: clubId,
            periodId: targetPeriodId
        )
        switch csvRes {
        case let .success(rawCsv):
            ledgerData = parseClubLedgerCsv(rawCsv)
        case let .failure(err):
            errorMessage = err.localizedDescription.isEmpty ? "Failed to load club ledger" : err.localizedDescription
        }
        loading = false
    }

    @MainActor
    private func exportNativeScorecard(
        clubName: String,
        cycleLabel: String,
        isActive: Bool,
        tableCount: Int,
        rows: [(name: String, chipsIn: Int64, chipsOut: Int64, netDelta: Int64)]
    ) {
        let cardView = ClubScorecardCardView(
            clubName: clubName,
            cycleLabel: cycleLabel,
            isActive: isActive,
            tableCount: tableCount,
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

    private func closeSettlementCycle() {
        Task {
            closingCycle = true
            let res = await api.closeClubLedgerCycle(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: clubId
            )
            closingCycle = false
            showEndCycleDialog = false
            switch res {
            case .success:
                selectedPeriodId = nil
                statusNotice = "Previous cycle archived. Fresh cycle started!"
                await loadLedgerAsync(targetMode: mode, targetPeriodId: nil)
            case let .failure(err):
                errorMessage = err.localizedDescription.isEmpty ? "Failed to close settlement cycle" : err.localizedDescription
            }
        }
    }

    private func exportCsv(_ csv: String) {
        let filename = "club_\(clubId)_ledger.csv"
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try Data(csv.utf8).write(to: tempUrl, options: .atomic)
            sharePayload = ExportSharePayload(items: [tempUrl])
        } catch {
            errorMessage = "Unable to export CSV: \(error.localizedDescription)"
        }
    }

    private func exportPng(_ data: Data) {
        let filename = "club_\(clubId)_ledger.png"
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: tempUrl, options: .atomic)
            sharePayload = ExportSharePayload(items: [tempUrl])
        } catch {
            errorMessage = "Unable to export PNG: \(error.localizedDescription)"
        }
    }

    private func formatCycleChipLabel(_ cycle: ClubLedgerCycleItem) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US")
        fmt.dateFormat = "MMM d"
        let opened = cycle.openedAtMs > 0 ? fmt.string(from: Date(timeIntervalSince1970: Double(cycle.openedAtMs) / 1000.0)) : ""
        if cycle.isActive {
            return opened.isEmpty ? "Current Cycle" : "Current (Since \(opened))"
        } else {
            let closed = cycle.closedAtMs.map { fmt.string(from: Date(timeIntervalSince1970: Double($0) / 1000.0)) } ?? ""
            if !opened.isEmpty && !closed.isEmpty {
                return "\(opened) – \(closed)"
            }
            return "Archived Cycle"
        }
    }

    private func formatClubLedgerShareText(
        clubName: String,
        data: ClubLedgerData,
        nameFor: (Int64) -> String
    ) -> String {
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.locale = Locale(identifier: "en_US_POSIX")
        let n: (Int64) -> String = { fmt.string(from: NSNumber(value: $0)) ?? "\($0)" }

        let sorted = data.rows.sorted { lhs, rhs in
            if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
            return nameFor(lhs.userId).lowercased() < nameFor(rhs.userId).lowercased()
        }
        let totalIn = sorted.reduce(Int64(0)) { $0 + $1.chipsIn }
        let totalOut = sorted.reduce(Int64(0)) { $0 + $1.chipsOut }
        var lines: [String] = [
            "♠️ \(clubName) — Club Settlement Ledger",
            "\(sorted.count) player\(sorted.count == 1 ? "" : "s") • Total \(n(totalIn))",
            "",
        ]
        for r in sorted {
            let dot = r.netDelta > 0 ? "🟢" : (r.netDelta < 0 ? "🔴" : "⚪️")
            let net = r.netDelta > 0 ? "+\(n(r.netDelta))" : n(r.netDelta)
            lines.append("\(dot) \(nameFor(r.userId)): \(net)")
            lines.append("   In \(n(r.chipsIn)) → Out \(n(r.chipsOut))")
        }
        let diff = totalOut - totalIn
        if diff != 0 {
            let diffText = diff > 0 ? "+\(n(diff))" : n(diff)
            lines.append("")
            lines.append("⚠️ Unbalanced: \(diffText)")
        }
        lines.append("")
        lines.append("Shared from Ace Kicker")
        return lines.joined(separator: "\n")
    }
}

private struct ClubScorecardCardView: View {
    let clubName: String
    let cycleLabel: String
    let isActive: Bool
    let tableCount: Int
    let rows: [(name: String, chipsIn: Int64, chipsOut: Int64, netDelta: Int64)]

    var body: some View {
        let totalIn = rows.reduce(Int64(0)) { $0 + $1.chipsIn }
        let totalOut = rows.reduce(Int64(0)) { $0 + $1.chipsOut }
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
                    Text("Settlement Scorecard")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                }

                Spacer(minLength: 4)

                Text(isActive ? "ACTIVE" : "ARCHIVED")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(isActive ? PokerColors.signalGood : PokerColors.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isActive ? PokerColors.signalGood.opacity(0.16) : PokerColors.surfaceElevated)
                    .clipShape(Capsule())
            }

            HStack {
                scorecardStat(label: "Players", value: "\(rows.count)")
                Spacer()
                scorecardStat(label: "Total Buy-In", value: totalIn.formatted())
                Spacer()
                scorecardStat(label: "Total Cash-Out", value: totalOut.formatted())
            }
            .padding(12)
            .background(Color.black.opacity(0.24))
            .clipShape(RoundedRectangle(cornerRadius: 10))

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

                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    let netColor: Color = row.netDelta > 0
                        ? PokerColors.signalGood
                        : (row.netDelta < 0 ? PokerColors.signalPoor : PokerColors.textMuted)
                    let netText = row.netDelta > 0 ? "+\(row.netDelta.formatted())" : "\(row.netDelta.formatted())"

                    HStack {
                        Text(row.name)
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
                Text("\(cycleLabel) • \(tableCount) table\(tableCount == 1 ? "" : "s")")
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

    private func scorecardStat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(PokerColors.textMuted)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
        }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

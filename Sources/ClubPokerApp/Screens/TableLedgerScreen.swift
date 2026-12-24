import ClubPokerCore
import SwiftUI
import UIKit

struct TableLedgerScreen: View {
    private let api: PokerApiClient
    private let session: UserSession
    private let tableIdOrCode: String
    private let initialTableName: String
    private let onOpenHandHistory: (_ tableIdOrCode: String, _ tableName: String) -> Void
    private let onOpenTable: ((_ tableIdOrCode: String, _ tableName: String) -> Void)?
    private let onBack: () -> Void

    @State private var ledger: TableLedgerResponse? = nil
    @State private var awardsResponse: TableAwardsResponse? = nil
    @State private var loading: Bool = true
    @State private var rematchLoading: Bool = false
    @State private var rematchMessage: String? = nil
    @State private var errorMessage: String? = nil
    @State private var awardsSharePayload: AwardsSharePayload? = nil

    init(
        api: PokerApiClient,
        session: UserSession,
        tableIdOrCode: String,
        initialTableName: String,
        onOpenHandHistory: @escaping (_ tableIdOrCode: String, _ tableName: String) -> Void,
        onOpenTable: ((_ tableIdOrCode: String, _ tableName: String) -> Void)? = nil,
        onBack: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.tableIdOrCode = tableIdOrCode
        self.initialTableName = initialTableName
        self.onOpenHandHistory = onOpenHandHistory
        self.onOpenTable = onOpenTable
        self.onBack = onBack
    }

    private var titleName: String {
        if let name = ledger?.tableName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return initialTableName
    }

    var body: some View {
        ZStack {
            PokerColors.deepBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                if let rematchMessage {
                    TopMessageBannerView(
                        message: rematchMessage,
                        tone: .success,
                        onDismiss: { self.rematchMessage = nil }
                    )
                    .frame(maxWidth: 760)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }

                if let errorMessage, ledger != nil {
                    TopMessageBannerView(
                        message: errorMessage,
                        tone: .error,
                        onDismiss: { self.errorMessage = nil }
                    )
                    .frame(maxWidth: 760)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }

                Group {
                    if loading && ledger == nil {
                        VStack {
                            Spacer()
                            ProgressView()
                                .tint(PokerColors.gold)
                            Spacer()
                        }
                    } else if let errorMessage, ledger == nil {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(errorMessage)
                                .font(PokerTypography.bodyMedium)
                                .foregroundStyle(PokerColors.signalPoor)
                            Button("Retry") {
                                Task { await loadLedger() }
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(16)
                        Spacer()
                    } else if let data = ledger {
                        ledgerContent(data)
                    } else {
                        Spacer()
                    }
                }
            }
        }
        .task(id: tableIdOrCode) {
            await loadLedger()
        }
        .sheet(item: $awardsSharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .frame(width: 36, height: 36)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("\(titleName) Ledger")
                    .font(PokerTypography.titleMedium)
                    .foregroundStyle(PokerColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let info = ledger {
                    Text("\(info.variant.uppercased()) • \(info.smallBlind)/\(info.bigBlind)")
                        .font(PokerTypography.labelSmall)
                        .foregroundStyle(PokerColors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                let target = ledger.map { String($0.tableId) } ?? tableIdOrCode
                onOpenHandHistory(target, titleName)
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PokerColors.textPrimary)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Hand History")

            if let data = ledger {
                ShareLink(
                    item: formatTableLedgerShareText(data),
                    subject: Text("\(data.tableName) Table Ledger")
                ) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Share Ledger")
            }

            Button {
                Task { await loadLedger() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PokerColors.gold)
                    .frame(width: 36, height: 36)
            }
            .disabled(loading)
            .accessibilityLabel("Refresh")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(PokerColors.surfaceDark)
    }

    @ViewBuilder
    private func ledgerContent(_ data: TableLedgerResponse) -> some View {
        let lowerStatus = data.status.lowercased()
        let statusColor: Color = {
            switch lowerStatus {
            case "running": return PokerColors.signalGood
            case "terminating": return PokerColors.gold
            default: return PokerColors.signalPoor
            }
        }()
        let statusLabel: String = {
            switch lowerStatus {
            case "running": return "RUNNING • LIVE"
            case "terminating": return "CLOSING AFTER HAND"
            default: return "TERMINATED • FINAL"
            }
        }()
        let isTerminated = data.status.caseInsensitiveCompare("Terminated") == .orderedSame

        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(statusLabel)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(statusColor.opacity(0.18), in: Capsule())

                if data.createdAtMs > 0 {
                    let endMs = data.terminatedAtMs ?? Int64(Date().timeIntervalSince1970 * 1000.0)
                    let diffSec = max(0, (endMs - data.createdAtMs) / 1000)
                    let hours = diffSec / 3600
                    let mins = (diffSec % 3600) / 60
                    let durLabel = hours > 0 ? "\(hours)h \(mins)m" : "\(max(1, mins))m"
                    HStack(spacing: 3) {
                        Image(systemName: "clock")
                            .font(.system(size: 10, weight: .semibold))
                        Text(durLabel)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(PokerColors.textMuted)
                }

                Spacer()

                if data.clubId != nil {
                    let cleanClub = data.clubName?.trimmingCharacters(in: .whitespacesAndNewlines)
                    Text((cleanClub?.isEmpty == false) ? cleanClub! : "Club")
                        .font(PokerTypography.labelMedium)
                        .foregroundStyle(PokerColors.gold)
                }

                if canShowRunItBack(data) {
                    Button {
                        Task { await runItBack(data) }
                    } label: {
                        HStack(spacing: 4) {
                            if rematchLoading {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(PokerColors.deepBg)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text(rematchLoading ? "Starting..." : "Run It Back")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(PokerColors.deepBg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PokerColors.gold, in: Capsule())
                    }
                    .disabled(rematchLoading)
                    .accessibilityIdentifier("ledger_run_it_back_btn")
                }
            }

            if let awardsResp = awardsResponse, !awardsResp.awards.isEmpty {
                awardsNightSection(awardsResp)
            }

            // Summary KPI Card
            if data.showSummaryTotals {
                VStack(spacing: 10) {
                    HStack {
                        ledgerStat(label: "Players", value: "\(data.rows.count)")
                        Spacer()
                        ledgerStat(label: "Total Buy-In", value: "\(data.totalBuyIn)")
                        Spacer()
                        ledgerStat(label: isTerminated ? "Total Out" : "Total Stack", value: "\(data.totalChipsOut)")
                        Spacer()
                        ledgerStat(
                            label: "Net Check",
                            value: data.netCheck == 0 ? "0 ✓" : "\(data.netCheck)",
                            valueColor: data.netCheck == 0 ? PokerColors.signalGood : PokerColors.signalFair
                        )
                    }
                    if let pool = data.totalClubPoolChips, pool > 0 {
                        Divider().overlay(Color.white.opacity(0.08))
                        HStack {
                            Text("Club Pool (Play Chips)")
                                .font(PokerTypography.labelSmall)
                                .foregroundStyle(PokerColors.textMuted)
                            Spacer()
                            Text("\(pool)")
                                .font(PokerTypography.titleMedium)
                                .fontWeight(.bold)
                                .foregroundStyle(PokerColors.gold)
                        }
                    }
                }
                .padding(14)
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if data.rows.isEmpty {
                Text("No players have bought into this table yet.")
                    .font(PokerTypography.bodyMedium)
                    .foregroundStyle(PokerColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Spacer()
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("Player")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Buy-In")
                            .frame(width: 68, alignment: .trailing)
                        Text(isTerminated ? "Out" : "Stack")
                            .frame(width: 68, alignment: .trailing)
                        Text("Net")
                            .frame(width: 72, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(PokerColors.surfaceElevated)

                    Divider().overlay(Color.white.opacity(0.14))

                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(data.rows, id: \.userId) { row in
                                TableLedgerRowView(row: row)
                                Divider().overlay(Color.white.opacity(0.08))
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func ledgerStat(
        label: String,
        value: String,
        valueColor: Color = PokerColors.textPrimary
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(PokerTypography.labelSmall)
                .foregroundStyle(PokerColors.textMuted)
            Text(value)
                .font(PokerTypography.titleMedium)
                .fontWeight(.bold)
                .foregroundStyle(valueColor)
        }
    }

    private func canShowRunItBack(_ data: TableLedgerResponse) -> Bool {
        guard onOpenTable != nil, !data.isTournamentMode, !data.isQuickSeat else { return false }
        if let ownerId = data.ownerId {
            return ownerId == session.userId
        }
        return data.totalClubPoolChips != nil || data.clubId == nil
    }

    @ViewBuilder
    private func awardsNightSection(_ resp: TableAwardsResponse) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                Text("Awards Night")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                if resp.totalHands > 0 {
                    Text("• \(resp.totalHands) hands")
                        .font(PokerTypography.labelSmall)
                        .foregroundStyle(PokerColors.textMuted)
                }
                Spacer()
                Button {
                    shareAwardsPoster(resp)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 10, weight: .bold))
                        Text("Share Awards")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(PokerColors.deepBg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PokerColors.gold, in: Capsule())
                }
                .accessibilityIdentifier("ledger_share_awards_btn")
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(resp.awards) { award in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(award.title)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PokerColors.gold)
                            .lineLimit(1)
                        Text(award.winnerName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(PokerColors.textPrimary)
                            .lineLimit(1)
                        Text(award.statLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PokerColors.signalGood)
                            .lineLimit(1)
                        if !award.subtitle.isEmpty {
                            Text(award.subtitle)
                                .font(.system(size: 10))
                                .foregroundStyle(PokerColors.textMuted)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(PokerColors.surfaceElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PokerColors.surfaceDark)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1.2)
        )
        .accessibilityIdentifier("ledger_awards_section")
    }

    @MainActor
    private func shareAwardsPoster(_ resp: TableAwardsResponse) {
        let poster = AwardsNightPosterView(response: resp)
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 2.0
        var items: [Any] = []
        if let uiImage = renderer.uiImage,
           let pngData = uiImage.pngData(),
           let pngImage = UIImage(data: pngData) {
            items.append(pngImage)
        }
        let shareLines = resp.awards.map { "\($0.title): \($0.winnerName) (\($0.statLabel))" }
        let summary = "🏆 \(resp.tableName) — Awards Night\n" +
            shareLines.joined(separator: "\n") +
            "\nPlay Chips (No Cash Value) • acekicker.app"
        items.append(summary)
        awardsSharePayload = AwardsSharePayload(items: items)
    }

    @MainActor
    private func runItBack(_ data: TableLedgerResponse) async {
        guard !rematchLoading else { return }
        rematchLoading = true
        errorMessage = nil
        rematchMessage = nil
        let res = await api.rematchTable(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            tableIdOrCode: tableIdOrCode
        )
        switch res {
        case let .success(resp):
            let invited = resp.invitedCount
            let suffix = invited > 0 ? " (\(invited) invited)" : ""
            rematchMessage = "Rematch ready: \(resp.tableName)\(suffix)"
            let target = resp.roomCode?.isEmpty == false ? resp.roomCode! : String(resp.tableId)
            onOpenTable?(target, resp.tableName)
        case let .failure(err):
            if !isBenignCancellationError(err) {
                let raw = err.localizedDescription
                errorMessage = raw.isEmpty ? "Could not start rematch" : raw
            }
        }
        rematchLoading = false
    }

    @MainActor
    private func loadLedger() async {
        loading = true
        errorMessage = nil
        async let ledgerTask = api.getTableLedger(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            tableIdOrCode: tableIdOrCode
        )
        async let awardsTask = api.getTableAwards(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            tableIdOrCode: tableIdOrCode
        )
        let (res, awardsRes) = await (ledgerTask, awardsTask)
        switch res {
        case let .success(resp):
            ledger = resp
        case let .failure(err):
            if !isBenignCancellationError(err) {
                let raw = err.localizedDescription
                let isNotFound = raw.contains("404") ||
                    raw.localizedCaseInsensitiveContains("not_found") ||
                    raw.localizedCaseInsensitiveContains("table not found")
                errorMessage = isNotFound
                    ? "This table has ended and its ledger is no longer available."
                    : (raw.isEmpty ? "Failed to load table ledger" : raw)
            }
        }
        if case let .success(awards) = awardsRes {
            awardsResponse = awards.awards.isEmpty ? nil : awards
        } else {
            // Silent N-1 fallback when endpoint returns 404 or is unavailable.
            awardsResponse = nil
        }
        loading = false
    }
}

private struct AwardsSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

private struct AwardsNightPosterView: View {
    let response: TableAwardsResponse

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AWARDS NIGHT")
                        .font(.system(size: 11, weight: .black))
                        .tracking(1.2)
                        .foregroundStyle(PokerColors.gold)
                    Text(response.tableName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                if response.totalHands > 0 {
                    Text("\(response.totalHands) hands")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                }
            }

            Divider().overlay(PokerColors.gold.opacity(0.4))

            VStack(spacing: 8) {
                ForEach(response.awards) { award in
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(award.title)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                            Text(award.subtitle)
                                .font(.system(size: 10))
                                .foregroundStyle(PokerColors.textMuted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(award.winnerName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                            Text(award.statLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PokerColors.signalGood)
                        }
                    }
                    .padding(10)
                    .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }
            }

            Text("Play Chips (No Cash Value) • acekicker.app")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PokerColors.textMuted)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 360)
        .background(PokerColors.deepBg)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.75), lineWidth: 1.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct TableLedgerRowView: View {
    let row: TableLedgerPlayerRow

    var body: some View {
        let netColor: Color = {
            if row.netDelta > 0 { return PokerColors.signalGood }
            if row.netDelta < 0 { return PokerColors.signalPoor }
            return PokerColors.textMuted
        }()
        let netText = row.netDelta > 0 ? "+\(row.netDelta)" : "\(row.netDelta)"

        HStack(alignment: .center) {
            HStack(spacing: 6) {
                if row.isSeated {
                    Circle()
                        .fill(PokerColors.signalGood)
                        .frame(width: 7, height: 7)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if row.handsPlayed > 0 {
                        Text("\(row.handsPlayed) hands")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(PokerColors.textMuted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(row.chipsIn)")
                .font(.system(size: 12.5))
                .foregroundStyle(PokerColors.textMuted)
                .frame(width: 68, alignment: .trailing)

            Text("\(row.chipsOut)")
                .font(.system(size: 12.5))
                .foregroundStyle(PokerColors.textPrimary)
                .frame(width: 68, alignment: .trailing)

            Text(netText)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(netColor)
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

private func formatLedgerChips(_ value: Int64) -> String {
    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    fmt.locale = Locale(identifier: "en_US_POSIX")
    return fmt.string(from: NSNumber(value: value)) ?? "\(value)"
}

private func formatTableLedgerShareText(_ data: TableLedgerResponse) -> String {
    let statusUpper = data.status.uppercased()
    let isLiveOrPaused = statusUpper == "RUNNING" || statusUpper == "ACTIVE" || statusUpper == "PAUSED"
    let statusLabel: String
    switch statusUpper {
    case "RUNNING", "ACTIVE": statusLabel = "Live"
    case "PAUSED": statusLabel = "Paused"
    case "TERMINATED", "CLOSED", "SETTLED": statusLabel = "Final"
    default: statusLabel = data.status.capitalized
    }
    let outLabel = isLiveOrPaused ? "Stack" : "Out"
    let sorted = data.rows.sorted { lhs, rhs in
        if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
        return lhs.displayName.lowercased() < rhs.displayName.lowercased()
    }

    var lines: [String] = [
        "♠️ \(data.tableName) (\(statusLabel))",
    ]
    var metaParts: [String] = []
    if let club = data.clubName?.trimmingCharacters(in: .whitespacesAndNewlines), !club.isEmpty {
        metaParts.append(club)
    }
    metaParts.append("\(sorted.count) player\(sorted.count == 1 ? "" : "s")")
    if data.showSummaryTotals {
        metaParts.append("Total \(formatLedgerChips(data.totalBuyIn))")
        if let pool = data.totalClubPoolChips, pool > 0 {
            metaParts.append("Club Pool \(formatLedgerChips(pool))")
        }
    }
    lines.append(metaParts.joined(separator: " • "))
    lines.append("")

    for r in sorted {
        let dot = r.netDelta > 0 ? "🟢" : (r.netDelta < 0 ? "🔴" : "⚪️")
        let net = r.netDelta > 0 ? "+\(formatLedgerChips(r.netDelta))" : formatLedgerChips(r.netDelta)
        lines.append("\(dot) \(r.displayName): \(net)")
        let handsSuffix = r.handsPlayed > 0 ? " • \(r.handsPlayed)h" : ""
        lines.append("   In \(formatLedgerChips(r.chipsIn)) → \(outLabel) \(formatLedgerChips(r.chipsOut))\(handsSuffix)")
    }

    if data.showSummaryTotals && data.netCheck != 0 {
        let diff = data.netCheck > 0 ? "+\(formatLedgerChips(data.netCheck))" : formatLedgerChips(data.netCheck)
        lines.append("")
        lines.append("⚠️ Unbalanced: \(diff)")
    }
    lines.append("")
    lines.append("Shared from Ace Kicker")
    return lines.joined(separator: "\n")
}

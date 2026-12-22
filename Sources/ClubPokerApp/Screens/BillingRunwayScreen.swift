import ClubPokerCore
import SwiftUI

struct BillingRunwayScreen: View {
    let api: PokerApiClient
    let session: UserSession
    @ObservedObject var storeBilling: StoreKitBillingService
    let onBack: () -> Void
    var remoteConfig: RemoteConfig = .default

    @State private var wallet: WalletSnapshot?
    @State private var runway: RunwayEstimate?
    @State private var catalog: CreditCatalogResponse?
    @State private var history: CreditHistoryResponse?
    @State private var historyEntries: [CreditLedgerEntryItem] = []
    @State private var selectedFilter: BillingHistoryFilter = .all

    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var catalogError: String?

    // Promo state
    @State private var promoInput: String = ""
    @State private var promoSubmitting: Bool = false
    @State private var promoError: String?
    @State private var promoSuccess: String?

    // Top-up pack state
    @State private var idempotencyTracker = TopUpIdempotencyTracker()
    @State private var confirmPack: CreditPackItem?
    @State private var purchasingSku: String?
    @State private var purchaseError: String?
    @State private var purchaseSuccess: String?

    // History pagination state
    @State private var historyLoading: Bool = false
    @State private var historyLoadingMore: Bool = false
    @State private var historyError: String?

    private let promoHints = ["HOMEGAME10", "BETA20", "FRIENDS50"]

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            ScrollView {
                VStack(spacing: 14) {
                    if let errorMessage {
                        HStack {
                            Text(errorMessage)
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.errorTint)
                            Spacer()
                            Button("Retry") {
                                Task { await loadBillingAsync() }
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                        }
                        .padding(12)
                        .background(PokerColors.crimsonFold.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if loading && wallet == nil && runway == nil {
                        ProgressView()
                            .tint(PokerColors.gold)
                            .padding(.vertical, 48)
                    } else {
                        walletHeroCard
                        runwayWarningBanner(warning: runway?.warning ?? "None")
                        runwayEstimateCard
                        if ALLOW_DEV_BILLING_OPTIONS || remoteConfig.billing.promoRedemptionEnabled.ios {
                            promoRedeemCard
                        }
                        creditPacksCard
                        transactionHistoryCard
                        activeHostedTablesCard
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .refreshable {
                await loadBillingAsync()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(session.accessToken)|\(session.serverUrl)") {
            idempotencyTracker = TopUpIdempotencyTracker()
            await loadBillingAsync()
        }
        .onChange(of: storeBilling.lastCreditedPurchase) { _, credited in
            guard credited != nil else { return }
            Task { await refreshWalletRunwayAndHistoryAsync() }
        }
        .alert(
            "Confirm Beta Top-Up",
            isPresented: Binding(
                get: { ALLOW_DEV_BILLING_OPTIONS && confirmPack != nil },
                set: { presented in
                    if !presented && purchasingSku == nil { confirmPack = nil }
                }
            ),
            presenting: confirmPack
        ) { pack in
            Button("Cancel", role: .cancel) {
                confirmPack = nil
            }
            Button("Top Up +\(pack.credits) cr") {
                confirmPack = nil
                if ALLOW_DEV_BILLING_OPTIONS {
                    executeBetaPackPurchase(pack)
                }
            }
        } message: { pack in
            let rateCenti = catalog?.hourlyRateCentiCredits ?? DEFAULT_HOURLY_RATE_CENTI_CREDITS
            let hours = pack.estimatedHours > 0 ? pack.estimatedHours : computePackHostingHours(pack.centiCredits, hourlyRateCentiCredits: rateCenti)
            let displayPrice = resolvePackDisplayPrice(
                storeDisplayPrice: storeBilling.storeProducts[pack.sku]?.displayPrice,
                catalogDisplayPrice: pack.displayPrice
            )
            Text("\(pack.title): +\(formatCredits(pack.centiCredits)) Credits (\(hours)h table hosting)\nList price: \(displayPrice) (\(pack.currency)). Beta sandbox purchases enabled — no real payment will be charged.")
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
                Text("Hosting Credits & Runway")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                    .lineLimit(1)
                #if DEBUG
                Text("Table hosting meter • \(ServerEnvironment.shortLabel(session.serverUrl))")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                #else
                Text("Table hosting meter")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                #endif
            }
            Spacer()
            ActiveServerTag(serverUrl: session.serverUrl)
            Button {
                Task { await loadBillingAsync() }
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

    private var walletHeroCard: some View {
        let balanceCenti = runway?.balanceCentiCredits ?? wallet?.balanceCentiCredits ?? 0
        let creditsFormatted = formatCredits(balanceCenti)
        let hourlyRateCenti = catalog?.hourlyRateCentiCredits ?? DEFAULT_HOURLY_RATE_CENTI_CREDITS
        let tickCostCenti = catalog?.tickCostCentiCredits ?? DEFAULT_TICK_COST_CENTI_CREDITS
        let starterClaimed = wallet?.starterGrantClaimed ?? false

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Hosting Credits Balance")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                Spacer()
                Text(starterClaimed ? "Starter Grant Claimed" : "Starter Grant Pending")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(starterClaimed ? PokerColors.gold : PokerColors.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(starterClaimed ? PokerColors.goldSoft : PokerColors.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Text("\(creditsFormatted) Credits")
                .font(.system(size: 32, weight: .heavy))
                .foregroundColor(PokerColors.gold)

            let tickDurationSecs = (catalog?.tickDurationSecs ?? 0) > 0
                ? (catalog?.tickDurationSecs ?? remoteConfig.billing.rates.tickDurationSecs)
                : remoteConfig.billing.rates.tickDurationSecs
            Text(
                formatHourlyRateSubtitle(
                    hourlyRateCentiCredits: hourlyRateCenti,
                    tickCostCentiCredits: tickCostCenti,
                    tickDurationSecs: tickDurationSecs
                )
            )
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(PokerColors.textPrimary)

            let accountName = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            Text("\(balanceCenti) CentiCredits • \(accountName.isEmpty ? "Account" : accountName)")
                .font(.system(size: 12))
                .foregroundColor(PokerColors.textMuted)
        }
        .padding(18)
        .background(PokerColors.feltEdge)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
        )
    }

    private func runwayWarningBanner(warning: String) -> some View {
        let style: (bg: Color, border: Color, fg: Color, title: String, subtitle: String, healthy: Bool) = {
            switch warning {
            case "Exhausted":
                return (
                    PokerColors.crimsonFold.opacity(0.22),
                    PokerColors.crimsonFold,
                    PokerColors.errorTint,
                    "Hosting Credits Exhausted",
                    "Active hosted tables will pause until Hosting Credits are replenished.",
                    false
                )
            case "FiveMinutes":
                return (
                    Color(hex: 0xE65100).opacity(0.22),
                    Color(hex: 0xFF7043),
                    Color(hex: 0xFFAB91),
                    "Critical Runway Warning (< 5 min)",
                    "Less than 5 minutes of table hosting runway remaining.",
                    false
                )
            case "FifteenMinutes":
                return (
                    Color(hex: 0xFBBF24).opacity(0.2),
                    PokerColors.signalFair,
                    PokerColors.signalFair,
                    "Low Runway Warning (< 15 min)",
                    "Less than 15 minutes of table hosting runway remaining.",
                    false
                )
            default:
                return (
                    PokerColors.emeraldAction.opacity(0.16),
                    PokerColors.signalGood.opacity(0.5),
                    PokerColors.signalGood,
                    "Runway Status: Healthy",
                    "Your Hosting Credits balance is sufficient for current table activity.",
                    true
                )
            }
        }()

        return HStack(spacing: 10) {
            Image(systemName: style.healthy ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundColor(style.fg)
            VStack(alignment: .leading, spacing: 2) {
                Text(style.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(style.fg)
                Text(style.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textPrimary)
            }
            Spacer()
        }
        .padding(14)
        .background(style.bg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(style.border, lineWidth: 1)
        )
    }

    private var runwayEstimateCard: some View {
        let burn = runway?.totalHourlyBurn ?? 0
        let burnFormatted = formatCredits(burn)
        let runwayLabel: String = {
            if burn <= 0 || runway?.remainingMinutes == nil {
                return "Unlimited"
            }
            return formatMinutes(runway?.remainingMinutes ?? 0)
        }()

        return VStack(alignment: .leading, spacing: 12) {
            Text("Hosting Runway Estimate")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(PokerColors.textPrimary)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Total Hourly Burn")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                    Text("\(burnFormatted) Credits/hr")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    Text("\(burn) CentiCredits/hr")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(PokerColors.textMuted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Remaining Runway")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                    Text(runwayLabel)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(runwayLabel == "Unlimited" ? PokerColors.signalGood : PokerColors.gold)
                    if burn > 0, let remSecs = runway?.remainingSeconds {
                        Text("\(remSecs)s remaining")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
            }
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private var promoRedeemCard: some View {
        let hasAnyStoreProduct = catalog?.packs.contains { storeBilling.storeProducts[$0.sku] != nil } ?? false
        let highlightForBeta = !hasAnyStoreProduct

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "ticket.fill")
                    .foregroundColor(PokerColors.gold)
                Text("Redeem Promo / Voucher Code")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                Spacer()
                if highlightForBeta {
                    Text("Beta Credits")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(PokerColors.goldSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            if highlightForBeta {
                Text("Playing in the Friends Beta? Redeem a promo code below to add free hosting credits right away.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            }

            HStack(spacing: 8) {
                TextField(remoteConfig.billing.promoPlaceholder, text: $promoInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(PokerColors.textPrimary)
                    .padding(12)
                    .background(PokerColors.deepBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                    .disabled(promoSubmitting)
                    .onChange(of: promoInput) { _, newValue in
                        let upper = newValue.uppercased()
                        if upper != newValue { promoInput = upper }
                        promoError = nil
                    }
                    .onSubmit {
                        if !promoSubmitting { submitPromo() }
                    }

                Button {
                    submitPromo()
                } label: {
                    HStack {
                        if promoSubmitting {
                            ProgressView()
                                .tint(PokerColors.onGold)
                        } else {
                            Text("Redeem")
                                .font(.system(size: 14, weight: .bold))
                        }
                    }
                    .foregroundColor(PokerColors.onGold)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(
                        promoInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? PokerColors.gold.opacity(0.45)
                            : PokerColors.gold
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(promoSubmitting || promoInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            let activeHints = remoteConfig.billing.promoHints.isEmpty
                ? (ALLOW_DEV_BILLING_OPTIONS ? promoHints : [])
                : remoteConfig.billing.promoHints
            if !activeHints.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("Try:")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                        ForEach(activeHints, id: \.self) { hint in
                            Button {
                                promoInput = hint
                                promoError = nil
                            } label: {
                                Text(hint)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(PokerColors.gold)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(PokerColors.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .disabled(promoSubmitting)
                        }
                    }
                }
            }

            if let promoError {
                inlineFeedbackPill(text: promoError, isSuccess: false)
            }
            if let promoSuccess {
                inlineFeedbackPill(text: promoSuccess, isSuccess: true)
            }
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(highlightForBeta ? PokerColors.gold.opacity(0.65) : PokerColors.surfaceElevated, lineWidth: highlightForBeta ? 1.5 : 1)
        )
    }

    private var creditPacksCard: some View {
        let hasAnyStoreProduct = catalog?.packs.contains { storeBilling.storeProducts[$0.sku] != nil } ?? false
        let effectiveBetaEnabled = ALLOW_DEV_BILLING_OPTIONS && (catalog?.betaPurchaseEnabled == true)
        let showBetaBadge = effectiveBetaEnabled && !hasAnyStoreProduct

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "cart.fill")
                        .foregroundColor(PokerColors.gold)
                    Text("Top-Up Credit Packs")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                if hasAnyStoreProduct {
                    Text("App Store")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.signalGood)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(PokerColors.emeraldAction.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                } else if showBetaBadge {
                    Text("Beta Sandbox")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(PokerColors.goldSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            if let purchaseError {
                inlineFeedbackPill(text: purchaseError, isSuccess: false)
            }
            if let purchaseSuccess {
                inlineFeedbackPill(text: purchaseSuccess, isSuccess: true)
            }

            if let currentCatalog = catalog {
                if !effectiveBetaEnabled && !hasAnyStoreProduct {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: ALLOW_DEV_BILLING_OPTIONS ? "sparkles" : "info.circle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.top, 1)
                        Text(
                            ALLOW_DEV_BILLING_OPTIONS
                                ? "App Store in-app purchases are coming soon. During the Friends Beta, use Redeem Promo / Voucher Code above to add hosting credits."
                                : remoteConfig.billing.iapUnavailableCopy.ios
                        )
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textPrimary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PokerColors.goldSoft.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                    )
                }

                ForEach(currentCatalog.packs, id: \.sku) { pack in
                    let hours = pack.estimatedHours > 0
                        ? pack.estimatedHours
                        : computePackHostingHours(pack.centiCredits, hourlyRateCentiCredits: currentCatalog.hourlyRateCentiCredits)
                    creditPackRow(
                        pack: pack,
                        estimatedHours: hours,
                        betaEnabled: effectiveBetaEnabled
                    )
                }

                Text(remoteConfig.billing.hostingCreditsDisclosure)
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                    .padding(.top, 2)
            } else if let catalogError {
                HStack {
                    Text(catalogError)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.signalPoor)
                    Spacer()
                    Button("Retry") {
                        Task { await loadBillingAsync() }
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(PokerColors.gold)
                }
            } else {
                Text("Loading credit pack catalog…")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            }
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func creditPackRow(pack: CreditPackItem, estimatedHours: Int64, betaEnabled: Bool) -> some View {
        let isBuyingThis = purchasingSku == pack.sku
        let storeProduct = storeBilling.storeProducts[pack.sku]
        let purchaseMode = resolvePurchaseMode(
            hasStoreProduct: storeProduct != nil,
            betaPurchaseEnabled: betaEnabled
        )
        let isEnabled = purchaseMode != .unavailable
        let displayPrice = resolvePackDisplayPrice(
            storeDisplayPrice: storeProduct?.displayPrice,
            catalogDisplayPrice: pack.displayPrice
        )

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pack.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    if let badge = pack.badge, !badge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(badge)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PokerColors.goldSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                Text("\(pack.credits) Credits • \(estimatedHours)h hosting • \(displayPrice)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
                if !pack.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(pack.subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
            Spacer()
            Button {
                purchaseError = nil
                purchaseSuccess = nil
                switch purchaseMode {
                case .storeIap:
                    executeStoreKitPurchase(pack)
                case .betaSandbox:
                    if ALLOW_DEV_BILLING_OPTIONS {
                        confirmPack = pack
                    }
                case .unavailable:
                    break
                }
            } label: {
                HStack {
                    if isBuyingThis {
                        ProgressView().tint(.white)
                    } else {
                        Text(isEnabled ? "Top Up" : (ALLOW_DEV_BILLING_OPTIONS ? "IAP Soon" : remoteConfig.billing.iapUnavailableButtonLabel))
                            .font(.system(size: 13, weight: .bold))
                    }
                }
                .foregroundColor(isEnabled ? .white : PokerColors.textMuted)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(isEnabled ? PokerColors.emeraldAction : PokerColors.surfaceDark)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(!isEnabled || purchasingSku != nil)
        }
        .padding(12)
        .background(PokerColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(pack.badge != nil ? PokerColors.goldSoft : Color.clear, lineWidth: 1)
        )
    }

    private var transactionHistoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundColor(PokerColors.gold)
                Text("Credit Transaction History")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
            }

            HStack(spacing: 8) {
                ForEach(BillingHistoryFilter.allCases, id: \.self) { filter in
                    let selected = filter == selectedFilter
                    Button {
                        switchHistoryFilter(filter)
                    } label: {
                        Text(filter.label)
                            .font(.system(size: 12, weight: selected ? .bold : .medium))
                            .foregroundColor(selected ? PokerColors.gold : PokerColors.textMuted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? PokerColors.goldSoft : PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(selected ? PokerColors.gold.opacity(0.6) : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if let historyError {
                inlineFeedbackPill(text: historyError, isSuccess: false)
            }

            if historyLoading {
                HStack {
                    Spacer()
                    ProgressView().tint(PokerColors.gold)
                    Spacer()
                }
                .padding(.vertical, 16)
            } else if historyEntries.isEmpty {
                Text("No credit transactions recorded for this filter yet.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(historyEntries.enumerated()), id: \.element.entryId) { idx, entry in
                        creditHistoryRow(entry)
                        if idx < historyEntries.count - 1 {
                            Divider().overlay(PokerColors.surfaceElevated)
                        }
                    }
                }
            }

            if history?.hasMore == true && history?.nextCursor != nil {
                Button {
                    loadMoreHistory()
                } label: {
                    HStack(spacing: 6) {
                        if historyLoadingMore {
                            ProgressView().tint(PokerColors.gold)
                        }
                        Text(historyLoadingMore ? "Loading…" : "Load More")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PokerColors.gold)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                }
                .disabled(historyLoadingMore)
            }
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func creditHistoryRow(_ entry: CreditLedgerEntryItem) -> some View {
        let isCredit = entry.deltaCentiCredits >= 0
        let deltaColor = isCredit ? PokerColors.signalGood : PokerColors.signalPoor

        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? entry.kind : entry.reason)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                HStack(spacing: 6) {
                    Text(formatBillingTimestamp(entry.createdAtSecs))
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                    let cleanTableName = entry.tableName?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasTable = !(entry.tableId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                        || !(cleanTableName?.isEmpty ?? true)
                    if hasTable {
                        Text((cleanTableName?.isEmpty == false) ? cleanTableName! : "Poker Table")
                            .font(.system(size: 10))
                            .foregroundColor(PokerColors.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatSignedCreditDelta(entry.deltaCentiCredits))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(deltaColor)
                Text("Bal: \(formatCredits(entry.balanceAfterCentiCredits)) cr")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(PokerColors.textMuted)
            }
        }
        .padding(.vertical, 4)
    }

    private var activeHostedTablesCard: some View {
        let activeTables = wallet?.activeTables ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text("Active Hosted Tables (\(activeTables.count))")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(PokerColors.textPrimary)
            if activeTables.isEmpty {
                Text("No active hosted tables currently consuming Hosting Credits.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            } else {
                ForEach(activeTables, id: \.self) { tableRef in
                    Text(tableRef)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(PokerColors.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
    }

    private func inlineFeedbackPill(text: String, isSuccess: Bool) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(isSuccess ? PokerColors.signalGood : PokerColors.errorTint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSuccess ? PokerColors.emeraldAction.opacity(0.18) : PokerColors.crimsonFold.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func loadBillingAsync() async {
        loading = true
        errorMessage = nil
        catalogError = nil

        async let walletTask = api.getWallet(serverUrl: session.serverUrl, token: session.accessToken)
        async let runwayTask = api.getRunway(serverUrl: session.serverUrl, token: session.accessToken)
        async let catalogTask = api.getBillingCatalog(serverUrl: session.serverUrl, token: session.accessToken)
        async let historyTask = api.getBillingHistory(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            limit: BILLING_HISTORY_PAGE_SIZE,
            beforeEntryId: nil,
            kind: selectedFilter.apiKind
        )
        async let storeProductsTask: Void = storeBilling.loadProducts()

        let (wRes, rRes, cRes, hRes, _) = await (walletTask, runwayTask, catalogTask, historyTask, storeProductsTask)

        if case let .success(w) = wRes { wallet = w }
        if case let .success(r) = rRes { runway = r }
        switch cRes {
        case let .success(c): catalog = c
        case let .failure(err): catalogError = formatBillingErrorMessage(err.localizedDescription)
        }
        switch hRes {
        case let .success(page):
            history = page
            historyEntries = page.entries
            historyError = nil
        case let .failure(err):
            historyError = formatBillingErrorMessage(err.localizedDescription)
        }

        if case let .failure(err) = wRes {
            errorMessage = err.userFriendlyMessage(fallback: "Failed to load Hosting Credits")
        } else if case let .failure(err) = rRes {
            errorMessage = err.userFriendlyMessage(fallback: "Failed to load Hosting Credits")
        }
        loading = false
    }

    private func refreshWalletRunwayAndHistoryAsync() async {
        async let walletTask = api.getWallet(serverUrl: session.serverUrl, token: session.accessToken)
        async let runwayTask = api.getRunway(serverUrl: session.serverUrl, token: session.accessToken)
        async let historyTask = api.getBillingHistory(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            limit: BILLING_HISTORY_PAGE_SIZE,
            beforeEntryId: nil,
            kind: selectedFilter.apiKind
        )
        let (wRes, rRes, hRes) = await (walletTask, runwayTask, historyTask)
        if case let .success(w) = wRes { wallet = w }
        if case let .success(r) = rRes { runway = r }
        switch hRes {
        case let .success(page):
            history = page
            historyEntries = page.entries
            historyError = nil
        case let .failure(err):
            historyError = formatBillingErrorMessage(err.localizedDescription)
        }
    }

    private func switchHistoryFilter(_ filter: BillingHistoryFilter) {
        if filter == selectedFilter && history != nil { return }
        selectedFilter = filter
        Task {
            historyLoading = true
            historyError = nil
            let res = await api.getBillingHistory(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                limit: BILLING_HISTORY_PAGE_SIZE,
                beforeEntryId: nil,
                kind: filter.apiKind
            )
            historyLoading = false
            switch res {
            case let .success(page):
                history = page
                historyEntries = page.entries
            case let .failure(err):
                historyError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    private func loadMoreHistory() {
        guard let cursor = history?.nextCursor, !historyLoadingMore, history?.hasMore == true else { return }
        Task {
            historyLoadingMore = true
            historyError = nil
            let res = await api.getBillingHistory(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                limit: BILLING_HISTORY_PAGE_SIZE,
                beforeEntryId: cursor,
                kind: selectedFilter.apiKind
            )
            historyLoadingMore = false
            switch res {
            case let .success(page):
                history = page
                let seenIds = Set(historyEntries.map(\.entryId))
                let appended = page.entries.filter { !seenIds.contains($0.entryId) }
                historyEntries.append(contentsOf: appended)
            case let .failure(err):
                historyError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    private func submitPromo() {
        if let validationErr = validatePromoCodeInput(promoInput) {
            promoError = validationErr
            promoSuccess = nil
            return
        }
        let codeToRedeem = normalizePromoCodeInput(promoInput)
        Task {
            promoSubmitting = true
            promoError = nil
            promoSuccess = nil
            let res = await api.redeemPromoCode(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                code: codeToRedeem
            )
            promoSubmitting = false
            switch res {
            case let .success(resp):
                promoInput = ""
                promoSuccess = "Redeemed \(resp.code): +\(formatCredits(resp.creditedCentiCredits)) Credits (Balance: \(formatCredits(resp.newBalanceCentiCredits)) Credits)"
                await refreshWalletRunwayAndHistoryAsync()
            case let .failure(err):
                promoError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    private func executeStoreKitPurchase(_ pack: CreditPackItem) {
        Task {
            purchasingSku = pack.sku
            purchaseError = nil
            purchaseSuccess = nil
            let outcome = await storeBilling.purchase(sku: pack.sku, session: session)
            purchasingSku = nil
            switch outcome {
            case let .purchased(resp):
                idempotencyTracker.markResolved(pack.sku)
                if resp.alreadyProcessed {
                    purchaseSuccess = "\(pack.title) already credited (Balance: \(formatCredits(resp.newBalanceCentiCredits)) Credits)"
                } else {
                    purchaseSuccess = "Added +\(formatCredits(resp.creditedCentiCredits)) Credits from \(pack.title) (Balance: \(formatCredits(resp.newBalanceCentiCredits)) Credits)"
                }
                await refreshWalletRunwayAndHistoryAsync()
            case .cancelled:
                break
            case .pending:
                purchaseError = "Purchase is pending approval. Credits will be added once approved."
            case .unavailable:
                if ALLOW_DEV_BILLING_OPTIONS && catalog?.betaPurchaseEnabled == true {
                    confirmPack = pack
                } else {
                    purchaseError = "In-app purchase is unavailable for \(pack.title)."
                }
            case let .failed(reason):
                purchaseError = formatBillingErrorMessage(reason)
            }
        }
    }

    private func executeBetaPackPurchase(_ pack: CreditPackItem) {
        let idempotencyKey = idempotencyTracker.keyForAttempt(pack.sku)
        Task {
            purchasingSku = pack.sku
            purchaseError = nil
            purchaseSuccess = nil
            let res = await api.purchaseCreditPack(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                productSku: pack.sku,
                idempotencyKey: idempotencyKey
            )
            purchasingSku = nil
            switch res {
            case let .success(resp):
                idempotencyTracker.markResolved(pack.sku)
                if resp.alreadyProcessed {
                    purchaseSuccess = "\(pack.title) already credited (Balance: \(formatCredits(resp.newBalanceCentiCredits)) Credits)"
                } else {
                    purchaseSuccess = "Added +\(formatCredits(resp.creditedCentiCredits)) Credits from \(pack.title) (Balance: \(formatCredits(resp.newBalanceCentiCredits)) Credits)"
                }
                await refreshWalletRunwayAndHistoryAsync()
            case let .failure(err):
                purchaseError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    private func formatMinutes(_ minutes: Int64) -> String {
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        let mins = minutes % 60
        return mins == 0 ? "\(hours)h" : "\(hours)h \(mins)m"
    }
}

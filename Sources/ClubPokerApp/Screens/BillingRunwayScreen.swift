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
            PokerHairlineDivider()

            let activeTopError = errorMessage ?? purchaseError ?? promoError ?? catalogError
            if let activeTopError {
                TopMessageBannerView(
                    message: activeTopError,
                    tone: .error,
                    actionLabel: errorMessage != nil ? "Retry" : nil,
                    onAction: errorMessage != nil ? { Task { await loadBillingAsync() } } : nil,
                    onDismiss: {
                        if errorMessage != nil { errorMessage = nil }
                        else if purchaseError != nil { purchaseError = nil }
                        else if promoError != nil { promoError = nil }
                        else if catalogError != nil { catalogError = nil }
                    }
                )
                .frame(maxWidth: 680)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                VStack(spacing: 14) {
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
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
                    .foregroundColor(loading ? PokerColors.gold : PokerColors.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(loading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(PokerColors.surfaceDark)
    }

    private var walletHeroCard: some View {
        let balanceCenti = runway?.balanceCentiCredits ?? wallet?.balanceCentiCredits ?? 0
        let creditsFormatted = formatCredits(balanceCenti)
        let hourlyRateCenti = catalog?.hourlyRateCentiCredits ?? DEFAULT_HOURLY_RATE_CENTI_CREDITS
        let tickCostCenti = catalog?.tickCostCentiCredits ?? DEFAULT_TICK_COST_CENTI_CREDITS
        let starterClaimed = wallet?.starterGrantClaimed ?? false
        let tickDurationSecs = (catalog?.tickDurationSecs ?? 0) > 0
            ? (catalog?.tickDurationSecs ?? remoteConfig.billing.rates.tickDurationSecs)
            : remoteConfig.billing.rates.tickDurationSecs
        let accountName = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        return PokerSurfaceCard(accentBorder: true, cornerRadius: 18, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    Text("Hosting Credits Balance")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                        .textCase(.uppercase)
                        .tracking(0.5)
                    Spacer()
                    PokerStatusPill(
                        text: starterClaimed ? "Starter Grant Claimed" : "Starter Grant Pending",
                        tone: starterClaimed ? .gold : .neutral,
                        systemImage: starterClaimed ? "checkmark.seal.fill" : "clock"
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(creditsFormatted)
                        .font(.system(size: 36, weight: .heavy).monospacedDigit())
                        .foregroundStyle(
                            LinearGradient(
                                colors: [PokerColors.goldBright, PokerColors.gold],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Text("Credits")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(PokerColors.gold.opacity(0.85))
                }

                Text(
                    formatHourlyRateSubtitle(
                        hourlyRateCentiCredits: hourlyRateCenti,
                        tickCostCentiCredits: tickCostCenti,
                        tickDurationSecs: tickDurationSecs
                    )
                )
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundColor(PokerColors.textPrimary)

                PokerHairlineDivider(color: PokerColors.borderGold.opacity(0.28))

                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                    Text("\(creditsFormatted) Credits • \(accountName.isEmpty ? "Account" : accountName)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(1)
                }
            }
        }
    }

    private func runwayWarningBanner(warning: String) -> some View {
        let style: (bg: Color, border: Color, fg: Color, icon: String, title: String, subtitle: String) = {
            switch warning {
            case "Exhausted":
                return (
                    PokerColors.crimsonFold.opacity(0.2),
                    PokerColors.crimsonFold.opacity(0.75),
                    PokerColors.errorTint,
                    "exclamationmark.octagon.fill",
                    "Hosting Credits Exhausted",
                    "Active hosted tables will pause until Hosting Credits are replenished."
                )
            case "FiveMinutes":
                return (
                    Color(hex: 0xE65100).opacity(0.2),
                    Color(hex: 0xFF7043).opacity(0.75),
                    Color(hex: 0xFFAB91),
                    "exclamationmark.triangle.fill",
                    "Critical Runway Warning (< 5 min)",
                    "Less than 5 minutes of table hosting runway remaining."
                )
            case "FifteenMinutes":
                return (
                    Color(hex: 0xFBBF24).opacity(0.16),
                    PokerColors.signalFair.opacity(0.65),
                    PokerColors.signalFair,
                    "exclamationmark.triangle.fill",
                    "Low Runway Warning (< 15 min)",
                    "Less than 15 minutes of table hosting runway remaining."
                )
            default:
                return (
                    PokerColors.emeraldAction.opacity(0.16),
                    PokerColors.borderEmerald,
                    PokerColors.signalGood,
                    "checkmark.circle.fill",
                    "Runway Status: Healthy",
                    "Your Hosting Credits balance is sufficient for current table activity."
                )
            }
        }()

        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 12) {
            Image(systemName: style.icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(style.fg)
                .frame(width: 34, height: 34)
                .background(style.fg.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(style.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(style.fg)
                Text(style.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textPrimary.opacity(0.92))
            }
            Spacer(minLength: 4)
        }
        .padding(14)
        .background(style.bg, in: shape)
        .overlay(shape.strokeBorder(style.border, lineWidth: 1))
    }

    private var runwayEstimateCard: some View {
        let burn = runway?.totalHourlyBurn ?? 0
        let burnFormatted = formatCredits(burn)
        let warning = runway?.warning ?? "None"
        let remMinutes = runway?.remainingMinutes
        let runwayLabel: String = {
            if burn <= 0 || remMinutes == nil {
                return "Unlimited"
            }
            return formatMinutes(remMinutes ?? 0)
        }()
        let meterFraction: Double = {
            if burn <= 0 || remMinutes == nil { return 1.0 }
            if warning == "Exhausted" { return 0.0 }
            // Scale smoothly against a 2-hour healthy runway window.
            return min(1.0, max(0.05, Double(remMinutes ?? 0) / 120.0))
        }()
        let meterColor: Color = {
            switch warning {
            case "Exhausted": return PokerColors.signalPoor
            case "FiveMinutes": return Color(hex: 0xFF7043)
            case "FifteenMinutes": return PokerColors.signalFair
            default: return burn <= 0 ? PokerColors.signalGood : PokerColors.gold
            }
        }()
        let statusPill: (text: String, tone: PokerPillTone) = {
            switch warning {
            case "Exhausted": return ("Exhausted", .danger)
            case "FiveMinutes": return ("< 5m Left", .danger)
            case "FifteenMinutes": return ("Low", .gold)
            default: return burn <= 0 ? ("Idle", .live) : ("Active", .live)
            }
        }()

        return PokerSurfaceCard(cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    PokerSectionHeader(
                        title: "Hosting Runway Estimate",
                        systemImage: "gauge.with.dots.needle.33percent"
                    )
                    PokerStatusPill(text: statusPill.text, tone: statusPill.tone, leadingDot: true)
                        .fixedSize(horizontal: true, vertical: false)
                }

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Total Hourly Burn")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                        Text("\(burnFormatted) Credits/hr")
                            .font(.system(size: 17, weight: .bold).monospacedDigit())
                            .foregroundColor(PokerColors.textPrimary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("Remaining Runway")
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textMuted)
                        Text(runwayLabel)
                            .font(.system(size: 17, weight: .bold).monospacedDigit())
                            .foregroundColor(runwayLabel == "Unlimited" ? PokerColors.signalGood : meterColor)
                        if burn > 0, let remSecs = runway?.remainingSeconds {
                            Text("\(remSecs)s remaining")
                                .font(.system(size: 11, design: .monospaced).monospacedDigit())
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }
                }

                VStack(spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(PokerColors.deepBg)
                                .overlay(Capsule().strokeBorder(PokerColors.borderSubtle, lineWidth: 0.75))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [meterColor.opacity(0.8), meterColor],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, geo.size.width * meterFraction))
                                .animation(.easeOut(duration: 0.35), value: meterFraction)
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text(burn <= 0 ? "No active burn" : "0m")
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundColor(PokerColors.textMuted)
                        Spacer()
                        Text(burn <= 0 ? "Ready for hosting" : "2h+ target")
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundColor(PokerColors.textMuted)
                    }
                }
            }
        }
    }

    private var promoRedeemCard: some View {
        let hasAnyStoreProduct = catalog?.packs.contains { storeBilling.storeProducts[$0.sku] != nil } ?? false
        let highlightForBeta = !hasAnyStoreProduct
        let promoEmpty = promoInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return PokerSurfaceCard(accentBorder: highlightForBeta, cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                PokerSectionHeader(
                    title: "Redeem Promo / Voucher Code",
                    systemImage: "ticket.fill",
                    badgeText: highlightForBeta ? "Beta Credits" : nil
                )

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
                        .frame(minHeight: 28)
                        .pokerTextFieldChrome(isError: promoError != nil)
                        .disabled(promoSubmitting)
                        .onChange(of: promoInput) { _, newValue in
                            let upper = newValue.uppercased()
                            if upper != newValue { promoInput = upper }
                            promoError = nil
                        }
                        .onSubmit {
                            if !promoSubmitting { submitPromo() }
                        }

                    PokerPrimaryButton(
                        "Redeem",
                        isLoading: promoSubmitting,
                        isDisabled: promoEmpty
                    ) {
                        submitPromo()
                    }
                    .frame(width: 108)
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
                                        .foregroundColor(PokerColors.goldBright)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 32)
                                        .background(PokerColors.gold.opacity(0.1), in: Capsule())
                                        .overlay(Capsule().strokeBorder(PokerColors.borderGold.opacity(0.45), lineWidth: 1))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .disabled(promoSubmitting)
                            }
                        }
                    }
                }

                if let promoSuccess {
                    inlineFeedbackPill(text: promoSuccess, isSuccess: true)
                }
            }
        }
    }

    private var creditPacksCard: some View {
        let hasAnyStoreProduct = catalog?.packs.contains { storeBilling.storeProducts[$0.sku] != nil } ?? false
        let effectiveBetaEnabled = ALLOW_DEV_BILLING_OPTIONS && (catalog?.betaPurchaseEnabled == true)
        let showBetaBadge = effectiveBetaEnabled && !hasAnyStoreProduct

        return PokerSurfaceCard(cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    PokerSectionHeader(title: "Top-Up Credit Packs", systemImage: "cart.fill")
                    if hasAnyStoreProduct {
                        PokerStatusPill(text: "App Store", tone: .live, leadingDot: true)
                            .fixedSize(horizontal: true, vertical: false)
                    } else if showBetaBadge {
                        PokerStatusPill(text: "Beta Sandbox", tone: .gold)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if let purchaseSuccess {
                    inlineFeedbackPill(text: purchaseSuccess, isSuccess: true)
                }

                if let currentCatalog = catalog {
                    if !effectiveBetaEnabled && !hasAnyStoreProduct {
                        let noteShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: ALLOW_DEV_BILLING_OPTIONS ? "sparkles" : "info.circle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(PokerColors.goldBright)
                                .padding(.top, 1)
                            Text(
                                ALLOW_DEV_BILLING_OPTIONS
                                    ? "App Store in-app purchases are coming soon. During the Friends Beta, use Redeem Promo / Voucher Code above to add hosting credits."
                                    : remoteConfig.billing.iapUnavailableCopy.ios
                            )
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.textPrimary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PokerColors.gold.opacity(0.12), in: noteShape)
                        .overlay(noteShape.strokeBorder(PokerColors.borderGold.opacity(0.6), lineWidth: 1))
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
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                } else {
                    Text("Loading credit pack catalog…")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
        }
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
        let cleanBadge = pack.badge?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBadge = !(cleanBadge?.isEmpty ?? true)
        let rowShape = RoundedRectangle(cornerRadius: 13, style: .continuous)

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(pack.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    if let badge = cleanBadge, hasBadge {
                        PokerStatusPill(text: badge, tone: .gold)
                    }
                }
                Text("\(pack.credits) Credits • \(estimatedHours)h hosting • \(displayPrice)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(PokerColors.goldBright)
                if !pack.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(pack.subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                }
            }
            Spacer(minLength: 4)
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
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Text(isEnabled ? "Top Up" : (ALLOW_DEV_BILLING_OPTIONS ? "IAP Soon" : remoteConfig.billing.iapUnavailableButtonLabel))
                            .font(.system(size: 13, weight: .bold))
                            .lineLimit(1)
                    }
                }
                .foregroundColor(isEnabled ? .white : PokerColors.textMuted)
                .padding(.horizontal, 14)
                .frame(minWidth: 86, minHeight: 44)
                .background(
                    isEnabled ? PokerColors.emeraldAction : PokerColors.surfaceElevated,
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isEnabled ? PokerColors.borderEmerald : PokerColors.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled || purchasingSku != nil)
        }
        .padding(12)
        .background(PokerColors.deepBg.opacity(0.52), in: rowShape)
        .overlay(
            rowShape.strokeBorder(hasBadge ? PokerColors.borderGold : PokerColors.borderSubtle, lineWidth: 1)
        )
    }

    private var transactionHistoryCard: some View {
        PokerSurfaceCard(cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                PokerSectionHeader(title: "Credit Transaction History", systemImage: "clock.arrow.circlepath")

                HStack(spacing: 8) {
                    ForEach(BillingHistoryFilter.allCases, id: \.self) { filter in
                        let selected = filter == selectedFilter
                        Button {
                            switchHistoryFilter(filter)
                        } label: {
                            Text(filter.label)
                                .font(.system(size: 12, weight: selected ? .bold : .medium))
                                .foregroundColor(selected ? PokerColors.goldBright : PokerColors.textMuted)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .background(
                                    selected ? PokerColors.gold.opacity(0.16) : PokerColors.deepBg.opacity(0.5),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? PokerColors.borderGold : PokerColors.borderSubtle, lineWidth: 1)
                                )
                                .contentShape(Capsule())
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
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 6) {
                        ForEach(Array(historyEntries.enumerated()), id: \.element.entryId) { idx, entry in
                            creditHistoryRow(entry)
                            if idx < historyEntries.count - 1 {
                                PokerHairlineDivider()
                            }
                        }
                    }
                }

                if history?.hasMore == true && history?.nextCursor != nil {
                    PokerSecondaryButton(
                        historyLoadingMore ? "Loading…" : "Load More",
                        isLoading: historyLoadingMore,
                        isDisabled: historyLoadingMore
                    ) {
                        loadMoreHistory()
                    }
                }
            }
        }
    }

    private func creditHistoryRow(_ entry: CreditLedgerEntryItem) -> some View {
        let isCredit = entry.deltaCentiCredits >= 0
        let deltaColor = isCredit ? PokerColors.signalGood : PokerColors.signalPoor

        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: isCredit ? "arrow.down.left" : "arrow.up.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(deltaColor)
                .frame(width: 28, height: 28)
                .background(deltaColor.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? entry.kind : entry.reason)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                HStack(spacing: 6) {
                    Text(formatBillingTimestamp(entry.createdAtSecs))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(PokerColors.textMuted)
                    let cleanTableName = entry.tableName?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasTable = !(entry.tableId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                        || !(cleanTableName?.isEmpty ?? true)
                    if hasTable {
                        Text((cleanTableName?.isEmpty == false) ? cleanTableName! : "Poker Table")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(PokerColors.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PokerColors.surfaceElevated, in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.borderSubtle, lineWidth: 0.5))
                    }
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatSignedCreditDelta(entry.deltaCentiCredits))
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundColor(deltaColor)
                Text("Bal: \(formatCredits(entry.balanceAfterCentiCredits)) cr")
                    .font(.system(size: 11, design: .monospaced).monospacedDigit())
                    .foregroundColor(PokerColors.textMuted)
            }
        }
        .padding(.vertical, 6)
    }

    private var activeHostedTablesCard: some View {
        let activeTables = wallet?.activeTables ?? []
        return PokerSurfaceCard(cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                PokerSectionHeader(
                    title: "Active Hosted Tables",
                    systemImage: "suit.spade.fill",
                    badgeText: "\(activeTables.count)"
                )
                if activeTables.isEmpty {
                    Text("No active hosted tables currently consuming Hosting Credits.")
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                } else {
                    ForEach(activeTables, id: \.self) { tableRef in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(PokerColors.signalGood)
                                .frame(width: 7, height: 7)
                            Text(tableRef)
                                .font(.system(size: 13, design: .monospaced).monospacedDigit())
                                .foregroundColor(PokerColors.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(PokerColors.deepBg.opacity(0.52), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    private func inlineFeedbackPill(text: String, isSuccess: Bool) -> some View {
        let fg = isSuccess ? PokerColors.signalGood : PokerColors.errorTint
        let bg = isSuccess ? PokerColors.emeraldAction.opacity(0.18) : PokerColors.crimsonFold.opacity(0.22)
        let border = isSuccess ? PokerColors.borderEmerald : PokerColors.crimsonFold.opacity(0.5)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(fg)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12).monospacedDigit())
                .foregroundColor(fg)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(bg, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: 1))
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

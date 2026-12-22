import Foundation

public enum BillingHistoryFilter: String, CaseIterable, Sendable, Equatable {
    case all = "all"
    case credits = "credits"
    case charges = "charges"

    public var apiKind: String { rawValue }

    public var label: String {
        switch self {
        case .all: return "All"
        case .credits: return "Credits"
        case .charges: return "Charges"
        }
    }
}

public let DEFAULT_HOURLY_RATE_CENTI_CREDITS: Int64 = 100
public let DEFAULT_TICK_COST_CENTI_CREDITS: Int64 = 25
public let BILLING_HISTORY_PAGE_SIZE: Int = 30
public let HOSTING_CREDITS_DISCLOSURE_COPY: String =
    "Hosting Credits pay for private table hosting time only; no cash value, cannot be exchanged for chips or cash"

public let ALLOW_DEV_BILLING_OPTIONS: Bool = {
    #if DEBUG || CLUBPOKER_SANDBOX_BUILD
    return true
    #else
    return false
    #endif
}()

public enum PurchaseMode: String, Sendable, Equatable {
    case storeIap
    case betaSandbox
    case unavailable
}

public func resolvePurchaseMode(
    hasStoreProduct: Bool,
    betaPurchaseEnabled: Bool,
    allowDevBilling: Bool = ALLOW_DEV_BILLING_OPTIONS
) -> PurchaseMode {
    if hasStoreProduct {
        return .storeIap
    }
    if allowDevBilling && betaPurchaseEnabled {
        return .betaSandbox
    }
    return .unavailable
}

public func resolvePackDisplayPrice(storeDisplayPrice: String?, catalogDisplayPrice: String) -> String {
    if let storeDisplayPrice {
        let trimmed = storeDisplayPrice.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
    }
    return catalogDisplayPrice
}

public func formatCredits(_ centiCredits: Int64) -> String {
    let negative = centiCredits < 0
    let absVal: UInt64 = negative
        ? (centiCredits == Int64.min ? UInt64(Int64.max) + 1 : UInt64(-centiCredits))
        : UInt64(centiCredits)
    let whole = absVal / 100
    let frac = absVal % 100
    let formatted = String(format: "%llu.%02llu", whole, frac)
    return negative ? "-\(formatted)" : formatted
}

public func formatSignedCreditDelta(_ deltaCentiCredits: Int64) -> String {
    if deltaCentiCredits > 0 {
        return "+\(formatCredits(deltaCentiCredits)) Credits"
    } else if deltaCentiCredits < 0 {
        return "\(formatCredits(deltaCentiCredits)) Credits"
    } else {
        return "0.00 Credits"
    }
}

public func formatHourlyRateSubtitle(
    hourlyRateCentiCredits: Int64 = DEFAULT_HOURLY_RATE_CENTI_CREDITS,
    tickCostCentiCredits: Int64 = DEFAULT_TICK_COST_CENTI_CREDITS,
    tickDurationSecs: Int64 = 900
) -> String {
    let hourly = formatCredits(hourlyRateCentiCredits)
    let tick = formatCredits(tickCostCentiCredits)
    let mins = max(1, tickDurationSecs / 60)
    return "Rate: \(hourly) Credit/hr (\(tick) / \(mins)m)"
}

public func computePackHostingHours(
    _ centiCredits: Int64,
    hourlyRateCentiCredits: Int64 = DEFAULT_HOURLY_RATE_CENTI_CREDITS
) -> Int64 {
    guard centiCredits > 0 else { return 0 }
    let rate = hourlyRateCentiCredits > 0 ? hourlyRateCentiCredits : DEFAULT_HOURLY_RATE_CENTI_CREDITS
    return centiCredits / rate
}

public func normalizePromoCodeInput(_ raw: String) -> String {
    raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
}

public func validatePromoCodeInput(_ raw: String) -> String? {
    let normalized = normalizePromoCodeInput(raw)
    if normalized.isEmpty {
        return "Enter a promo or voucher code."
    }
    if normalized.count > 64 {
        return "Promo code must be 64 characters or fewer."
    }
    let valid = normalized.unicodeScalars.allSatisfy { scalar in
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 48 && v <= 57) || scalar == "_" || scalar == "-"
    }
    if !valid {
        return "Promo code may only contain letters, numbers, '-' and '_'."
    }
    return nil
}

public func formatBillingTimestamp(
    _ createdAtSecs: Int64,
    timeZone: TimeZone = .current
) -> String {
    guard createdAtSecs > 0 else { return "—" }
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.timeZone = timeZone
    fmt.dateFormat = "MMM d, yyyy • HH:mm"
    return fmt.string(from: Date(timeIntervalSince1970: TimeInterval(createdAtSecs)))
}

public func formatBillingErrorMessage(_ raw: String?) -> String {
    let msg = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if msg.isEmpty {
        return "Request failed. Please try again."
    }
    let lower = msg.lowercased()
    if lower.contains("promo_already_redeemed") {
        return "You have already redeemed this promo code."
    }
    if lower.contains("promo_not_found") {
        return "Promo code not found. Check the spelling and try again."
    }
    if lower.contains("promo_exhausted") {
        return "This promo code has reached its redemption limit."
    }
    if lower.contains("promo_expired") {
        return "This promo code has expired."
    }
    if lower.contains("promo_inactive") {
        return "This promo code is no longer active."
    }
    if lower.contains("invalid_promo_code") {
        return "Invalid promo code."
    }
    if lower.contains("beta_purchase_disabled") {
        return "Beta credit pack purchases are disabled on this server."
    }
    if lower.contains("receipt_conflict") {
        return "This purchase receipt conflicts with an existing transaction."
    }
    if lower.contains("invalid_receipt") {
        return "Credit pack or receipt could not be verified."
    }
    return formatUserFriendlyError(msg, fallback: "Unable to complete billing request. Please try again.")
}

public final class TopUpIdempotencyTracker {
    private let keyGenerator: () -> String
    private var pendingKeys: [String: String] = [:]

    public init(keyGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.keyGenerator = keyGenerator
    }

    public func keyForAttempt(_ sku: String) -> String {
        if let existing = pendingKeys[sku] {
            return existing
        }
        let generated = keyGenerator()
        pendingKeys[sku] = generated
        return generated
    }

    public func markResolved(_ sku: String) {
        pendingKeys.removeValue(forKey: sku)
    }

    public func peekKey(_ sku: String) -> String? {
        pendingKeys[sku]
    }

    public func clearAll() {
        pendingKeys.removeAll()
    }
}

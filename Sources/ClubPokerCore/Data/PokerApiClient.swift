import Foundation
import Sentry

/// Redacts bearer tokens, JWTs, cookies, and sensitive URL query/fragment parameters
/// before telemetry leaves the device via Sentry or local diagnostic buffers.
public enum SentryScrubber {
    private static let bearerRegex = try? NSRegularExpression(
        pattern: "Bearer(?:\\s+|%20)[A-Za-z0-9._~%+/=-]+",
        options: [.caseInsensitive]
    )
    private static let jwtRegex = try? NSRegularExpression(
        pattern: "eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9._-]+",
        options: []
    )
    private static let sensitiveQueryParamRegex = try? NSRegularExpression(
        pattern: "([?&](?:token|access_token|refresh_token|id_token|auth_token|jwt|invite_code|authorization|api_key|apikey|client_secret|secret|password|passwd|code|sig|signature|nonce|otp|otp_code|verification_code|phone|phone_number|e164|state)=)[^&#\\s\"'<>)]*",
        options: [.caseInsensitive]
    )
    private static let sensitiveFragmentParamRegex = try? NSRegularExpression(
        pattern: "(#(?:token|access_token|refresh_token|id_token|auth_token|jwt|code|otp|otp_code|verification_code|phone|phone_number|e164|state)=)[^&#\\s\"'<>)]*",
        options: [.caseInsensitive]
    )
    private static let sensitiveHeaderLineRegex = try? NSRegularExpression(
        pattern: "\\b((?:proxy-)?authorization|set-cookie|cookie)\\s*:\\s*[^\\r\\n\"'}\\]]+",
        options: [.caseInsensitive]
    )

    private static let sensitiveKeys: Set<String> = [
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "token",
        "access_token",
        "accesstoken",
        "refresh_token",
        "refreshtoken",
        "id_token",
        "idtoken",
        "auth_token",
        "authtoken",
        "jwt",
        "bearer",
        "api_key",
        "apikey",
        "x-api-key",
        "x-auth-token",
        "secret",
        "client_secret",
        "password",
        "passwd",
        "invite_code",
        "invitecode",
        "code",
        "otp",
        "otp_code",
        "otpcode",
        "verification_code",
        "verificationcode",
        "phone",
        "phone_number",
        "phonenumber",
        "e164",
        "nonce",
        "signature",
        "sig",
        "session",
        "session_id",
        "sessionid",
        "payload_token",
        "payloadtoken",
        "jws",
        "receipt",
        "credential",
        "credentials",
        "state",
    ]

    private static let urlKeys: Set<String> = [
        "url",
        "uri",
        "href",
        "from",
        "to",
        "location",
        "referer",
        "referrer",
        "endpoint",
        "request_url",
        "requesturl",
    ]

    public static func isSensitiveKey(_ key: String) -> Bool {
        sensitiveKeys.contains(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    public static func scrubText(_ raw: String) -> String {
        var text = raw
        if let regex = bearerRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "Bearer [REDACTED]")
        }
        if let regex = jwtRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "[REDACTED]")
        }
        if let regex = sensitiveQueryParamRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "$1[REDACTED]")
        }
        if let regex = sensitiveFragmentParamRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "$1[REDACTED]")
        }
        if let regex = sensitiveHeaderLineRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "$1: [REDACTED]")
        }
        // Ordering invariant: redact emails BEFORE E.164 phones so subaddressed emails
        // like `alice+12345678@example.com` are scrubbed cleanly as emails first.
        text = redactEmails(text)
        text = redactE164Phones(text)
        return text
    }

    private static func isAsciiAlphanumeric(_ b: UInt8) -> Bool {
        (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
    }

    private static func isAsciiLetter(_ b: UInt8) -> Bool {
        (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
    }

    private static func isAsciiDigit(_ b: UInt8) -> Bool {
        b >= 0x30 && b <= 0x39
    }

    private static func isEmailLocalByte(_ b: UInt8) -> Bool {
        isAsciiAlphanumeric(b) || b == 0x2E || b == 0x5F || b == 0x25 || b == 0x2B || b == 0x2D
    }

    private static func isEmailDomainByte(_ b: UInt8) -> Bool {
        isAsciiAlphanumeric(b) || b == 0x2E || b == 0x2D
    }

    private static func isPhonePrefixDisallowed(_ b: UInt8) -> Bool {
        isAsciiAlphanumeric(b) || b == 0x5F || b == 0x2E || b == 0x2B || b == 0x2D || b == 0x40
    }

    private static func redactEmails(_ input: String) -> String {
        let bytes = Array(input.utf8)
        guard !bytes.isEmpty else { return input }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        let redactedBytes = Array("[REDACTED]".utf8)
        var i = 0
        var lastCopy = 0

        while i < bytes.count {
            if bytes[i] == 0x40 { // '@'
                var localStart = i
                while localStart > lastCopy && isEmailLocalByte(bytes[localStart - 1]) {
                    localStart -= 1
                }
                var domainEnd = i + 1
                while domainEnd < bytes.count && isEmailDomainByte(bytes[domainEnd]) {
                    domainEnd += 1
                }
                while domainEnd > i + 1 && bytes[domainEnd - 1] == 0x2E { // '.'
                    domainEnd -= 1
                }
                let localLen = i - localStart
                let domainSlice = bytes[(i + 1)..<domainEnd]
                var validDomain = false
                if let lastDot = domainSlice.lastIndex(of: 0x2E) {
                    let host = domainSlice[..<lastDot]
                    let tld = domainSlice[domainSlice.index(after: lastDot)...]
                    validDomain = !host.isEmpty
                        && host.first != 0x2E
                        && host.last != 0x2E
                        && tld.count >= 2
                        && tld.allSatisfy(isAsciiLetter)
                }
                if localLen > 0 && validDomain {
                    out.append(contentsOf: bytes[lastCopy..<localStart])
                    out.append(contentsOf: redactedBytes)
                    i = domainEnd
                    lastCopy = domainEnd
                    continue
                }
            }
            i += 1
        }
        if lastCopy == 0 { return input }
        out.append(contentsOf: bytes[lastCopy...])
        return String(decoding: out, as: UTF8.self)
    }

    private static func redactE164Phones(_ input: String) -> String {
        let bytes = Array(input.utf8)
        guard !bytes.isEmpty else { return input }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        let redactedBytes = Array("[REDACTED]".utf8)
        var i = 0
        var lastCopy = 0

        while i < bytes.count {
            if bytes[i] == 0x2B && (i == 0 || !isPhonePrefixDisallowed(bytes[i - 1])) { // '+'
                var p = i + 1
                var digitCount = 0
                var firstDigit: UInt8 = 0
                var secondDigit: UInt8 = 0
                while p < bytes.count {
                    let b = bytes[p]
                    if isAsciiDigit(b) {
                        if digitCount == 0 {
                            firstDigit = b
                        } else if digitCount == 1 {
                            secondDigit = b
                        }
                        digitCount += 1
                        p += 1
                    } else if b == 0x2D && p + 1 < bytes.count && isAsciiDigit(bytes[p + 1]) {
                        p += 1
                    } else {
                        break
                    }
                }
                let validTrailingBoundary = p == bytes.count
                    || !(isAsciiAlphanumeric(bytes[p]) || bytes[p] == 0x5F || bytes[p] == 0x40)
                let validNanpaOrIntl: Bool
                if firstDigit == 0x31 { // '1'
                    validNanpaOrIntl = digitCount == 11 && secondDigit >= 0x32 && secondDigit <= 0x39
                } else {
                    validNanpaOrIntl = (8...15).contains(digitCount) && firstDigit >= 0x32 && firstDigit <= 0x39
                }
                if validTrailingBoundary && validNanpaOrIntl {
                    out.append(contentsOf: bytes[lastCopy..<i])
                    out.append(contentsOf: redactedBytes)
                    i = p
                    lastCopy = p
                    continue
                }
            }
            i += 1
        }
        if lastCopy == 0 { return input }
        out.append(contentsOf: bytes[lastCopy...])
        return String(decoding: out, as: UTF8.self)
    }

    public static func scrubQueryOrFragment(_ raw: String) -> String {
        guard !raw.isEmpty else { return raw }
        let hasLeadingQ = raw.hasPrefix("?")
        let hasLeadingHash = raw.hasPrefix("#")
        let body = (hasLeadingQ || hasLeadingHash) ? String(raw.dropFirst()) : raw
        let parts = body.split(separator: "&", omittingEmptySubsequences: false).map { part -> String in
            let seg = String(part)
            guard let eqIdx = seg.firstIndex(of: "=") else {
                return scrubText(seg)
            }
            let key = String(seg[..<eqIdx])
            let val = String(seg[seg.index(after: eqIdx)...])
            if isSensitiveKey(key) {
                return "\(key)=[REDACTED]"
            }
            return "\(key)=\(scrubText(val))"
        }
        let prefix = hasLeadingQ ? "?" : (hasLeadingHash ? "#" : "")
        return prefix + parts.joined(separator: "&")
    }

    public static func scrubUrl(_ rawUrl: String) -> String {
        guard !rawUrl.isEmpty else { return rawUrl }
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawUrl }

        var working = trimmed
        var fragmentPart = ""
        if let hashIdx = working.firstIndex(of: "#") {
            let rawFrag = String(working[working.index(after: hashIdx)...])
            fragmentPart = "#" + scrubQueryOrFragment(rawFrag)
            working = String(working[..<hashIdx])
        }

        var queryPart = ""
        if let qIdx = working.firstIndex(of: "?") {
            let rawQuery = String(working[working.index(after: qIdx)...])
            queryPart = "?" + scrubQueryOrFragment(rawQuery)
            working = String(working[..<qIdx])
        }

        return scrubText(working) + queryPart + fragmentPart
    }

    public static func scrubDictionary(_ dict: [String: Any]) -> [String: Any] {
        var result: [String: Any] = [:]
        result.reserveCapacity(dict.count)
        for (key, value) in dict {
            result[key] = scrubValue(value, key: key)
        }
        return result
    }

    public static func scrubValue(_ value: Any, key: String? = nil) -> Any {
        if let key, isSensitiveKey(key) {
            return "[REDACTED]"
        }
        if let str = value as? String {
            if let key, urlKeys.contains(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
                return scrubUrl(str)
            }
            return scrubText(str)
        }
        if let dict = value as? [String: Any] {
            return scrubDictionary(dict)
        }
        if let arr = value as? [Any] {
            return arr.map { scrubValue($0, key: key) }
        }
        return value
    }

    public static func scrubBreadcrumb(_ breadcrumb: Breadcrumb) -> Breadcrumb {
        if let msg = breadcrumb.message {
            breadcrumb.message = scrubText(msg)
        }
        if let data = breadcrumb.data {
            breadcrumb.data = scrubDictionary(data)
        }
        return breadcrumb
    }

    public static func scrubEvent(_ event: Event) -> Event {
        if let msg = event.message {
            event.message = SentryMessage(formatted: scrubText(msg.formatted))
        }
        if let req = event.request {
            req.url = req.url.map { scrubUrl($0) }
            req.queryString = req.queryString.map { scrubQueryOrFragment($0) }
            req.fragment = req.fragment.map { scrubQueryOrFragment($0) }
            req.cookies = nil
            if let headers = req.headers {
                var scrubbedHeaders: [String: String] = [:]
                scrubbedHeaders.reserveCapacity(headers.count)
                for (k, v) in headers {
                    scrubbedHeaders[k] = isSensitiveKey(k) ? "[REDACTED]" : scrubText(v)
                }
                req.headers = scrubbedHeaders
            }
        }
        if let exceptions = event.exceptions {
            for ex in exceptions {
                ex.value = scrubText(ex.value)
            }
        }
        if let breadcrumbs = event.breadcrumbs {
            event.breadcrumbs = breadcrumbs.map { scrubBreadcrumb($0) }
        }
        if let tags = event.tags {
            var scrubbedTags: [String: String] = [:]
            scrubbedTags.reserveCapacity(tags.count)
            for (k, v) in tags {
                scrubbedTags[k] = isSensitiveKey(k) ? "[REDACTED]" : scrubText(v)
            }
            event.tags = scrubbedTags
        }
        if let extra = event.extra {
            event.extra = scrubDictionary(extra)
        }
        if let context = event.context {
            var scrubbedCtx: [String: [String: Any]] = [:]
            scrubbedCtx.reserveCapacity(context.count)
            for (k, v) in context {
                scrubbedCtx[k] = scrubDictionary(v)
            }
            event.context = scrubbedCtx
        }
        return event
    }

    /// Returns a privacy-safe Sentry tag map capturing the active Remote Config
    /// feature flags for issue/regression correlation.
    public static func remoteConfigTags(for config: RemoteConfig) -> [String: String] {
        [
            "rc_tournaments": config.tournaments.enabled ? "true" : "false",
            "rc_stats": config.stats.enabled ? "true" : "false",
            "rc_opponent_hud": config.stats.opponentHudEnabled ? "true" : "false",
            "rc_quick_seat": config.quickSeat.enabled ? "true" : "false",
            "rc_maintenance": config.maintenance.enabled ? "true" : "false",
        ]
    }
}

/// Thread-safe in-memory rolling ring buffer of sanitized diagnostic breadcrumbs
/// attached to user-submitted issue reports (`POST /v1/diagnostics/report`).
/// Never stores hole cards, JWTs, or secret tokens.
public final class DiagnosticBreadcrumbBuffer: @unchecked Sendable {
    public static let shared = DiagnosticBreadcrumbBuffer(maxEntries: 100)

    private let lock = NSLock()
    private let maxEntries: Int
    private var entries: [String] = []
    private let formatter: ISO8601DateFormatter

    public init(maxEntries: Int = 100) {
        self.maxEntries = max(1, maxEntries)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = f
    }

    public func record(category: String, message: String) {
        let sanitized = Self.sanitize(message)
        lock.lock()
        defer { lock.unlock() }
        let ts = formatter.string(from: Date())
        let line = String("[\(ts)] \(category): \(sanitized)".prefix(256))
        if entries.count >= maxEntries {
            entries.removeFirst(entries.count - maxEntries + 1)
        }
        entries.append(line)
        let crumb = Breadcrumb(level: .info, category: category)
        crumb.message = String(sanitized.prefix(256))
        SentrySDK.addBreadcrumb(crumb)
    }

    public func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
    }

    static func sanitize(_ raw: String) -> String {
        let text = raw.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return SentryScrubber.scrubText(text)
    }
}

private let httpPrefixRegex = try? NSRegularExpression(pattern: "^HTTP\\s+(\\d+)(?:\\s*\\(([^)]*)\\))?:?\\s*", options: [.caseInsensitive])
private let rustDebugVariantRegex = try? NSRegularExpression(pattern: "^[A-Z][A-Za-z0-9]+(\\s*\\(.*\\)|\\s*\\{.*\\})$", options: [])
private let snakeCaseCodeRegex = try? NSRegularExpression(pattern: "^[a-z][a-z0-9_]{2,}$", options: [])

public func formatUserFriendlyError(
    _ raw: String?,
    fallback: String = "Something went wrong. Please try again.",
    statusCode: Int? = nil,
    errorCode: String? = nil
) -> String {
    let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    var extractedStatus = statusCode
    var extractedCode = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var stripped = trimmed

    if let regex = httpPrefixRegex {
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        if let match = regex.firstMatch(in: trimmed, options: [], range: range) {
            if extractedStatus == nil,
               let statusRange = Range(match.range(at: 1), in: trimmed),
               let parsed = Int(trimmed[statusRange]) {
                extractedStatus = parsed
            }
            if (extractedCode == nil || extractedCode?.isEmpty == true),
               match.range(at: 2).location != NSNotFound,
               let codeRange = Range(match.range(at: 2), in: trimmed) {
                extractedCode = String(trimmed[codeRange]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
            if let fullRange = Range(match.range(at: 0), in: trimmed) {
                stripped = trimmed[fullRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    let lower = stripped.lowercased()
    let rawLower = trimmed.lowercased()

    if let code = extractedCode, !code.isEmpty {
        switch code {
        case "age_verification_required":
            return "Please confirm you are 18+ to continue."
        case "not_a_club_member":
            return "Only approved members of this club can access this."
        case "insufficient_credits":
            return "You don't have enough hosting credits. Top up your wallet to join or launch a table."
        case "manager_cap_exceeded":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Your club hosting spend limit has been reached."
        case "billing_error":
            if lower.contains("insufficientcredits") || lower.contains("insufficient credits") {
                return "You don't have enough hosting credits. Top up your wallet to join or launch a table."
            }
            if !stripped.isEmpty && !looksTechnicalError(stripped) {
                return stripped
            }
            return "You don't have enough hosting credits. Top up your wallet to continue."
        case "promo_not_found":
            return "Promo code not found. Check the spelling and try again."
        case "invalid_promo_code":
            return "Invalid promo code."
        case "promo_already_redeemed":
            return "You have already redeemed this promo code."
        case "promo_exhausted":
            return "This promo code has reached its redemption limit."
        case "rate_limited":
            if !stripped.isEmpty && !looksTechnicalError(stripped) && lower.contains("second") {
                return stripped
            }
            return "Too many attempts. Please wait a moment and try again."
        case "invalid_phone_number":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Please enter a valid phone number in international format."
        case "phone_region_unsupported":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "SMS verification is not currently available for this region."
        case "invalid_otp_code":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Invalid verification code. Please check and try again."
        case "otp_expired":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Your verification code has expired. Please request a new one."
        case "otp_locked_out":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Too many failed verification attempts. Please wait and try again later."
        case "provider_already_bound":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "This phone number or sign-in account is already linked."
        case "sms_delivery_failed":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Unable to send verification SMS right now. Please try again shortly."
        case "phone_auth_not_configured":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Phone number sign-in is not currently available."
        case "account_suspended":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "Your account has been suspended."
        case "not_found":
            return (!stripped.isEmpty && !looksTechnicalError(stripped) && lower != "not found") ? stripped : "This item could not be found."
        case "tournaments_disabled":
            return "Club tournaments are currently disabled."
        case "stats_disabled":
            return "Table Intel & Smart HUD is currently disabled."
        case "pro_required":
            return (!stripped.isEmpty && !looksTechnicalError(stripped)) ? stripped : "This feature requires Table Intel Pro."
        default:
            break
        }
    }

    if lower.contains("seatoccupied") { return "That seat is already taken." }
    if lower.contains("playeralreadyseated") || lower.contains("alreadyseated") { return "You are already seated at this table." }
    if lower.contains("handinprogress") { return "A hand is already in progress." }
    if lower.contains("notenoughplayers") || lower.contains("insufficientplayers") { return "Need at least 2 players to deal." }
    if lower.contains("invalidbuyin") { return "Buy-in is outside the table limits." }
    if lower.contains("notyourturn") { return "It isn't your turn to act." }
    if lower.contains("tablefull") { return "This table is full." }
    if lower.contains("tablepaused") { return "This table is currently paused." }
    if lower.contains("invalidaction") { return "That action isn't available right now." }

    if rawLower.contains("could not connect") || rawLower.contains("cannot connect") ||
        rawLower.contains("internet connection appears to be offline") ||
        rawLower.contains("network connection was lost") ||
        rawLower.contains("hostname could not be found") ||
        rawLower.contains("unable to resolve host") ||
        rawLower.contains("failed to connect") ||
        rawLower.contains("connection refused") ||
        rawLower.contains("enotfound") || rawLower.contains("econnrefused") || rawLower.contains("econnreset") {
        return "Couldn't connect to the server. Please check your internet connection."
    }
    if rawLower.contains("timed out") || rawLower.contains("timeout") {
        return "Request timed out. Please try again."
    }
    if rawLower.contains("secure connection failed") || rawLower.contains("ssl") || rawLower.contains("certificate") {
        return "Secure connection failed. Please try again."
    }

    if let status = extractedStatus {
        if status >= 500 { return "Something went wrong on our end. Please try again." }
        if status == 401 { return "Your session has expired. Please sign in again." }
        if status == 402 {
            if lower.contains("insufficientcredits") || looksTechnicalError(stripped) || stripped.isEmpty {
                return "You don't have enough hosting credits. Top up your wallet to join or launch a table."
            }
        }
        if status == 429 { return "Too many requests. Please wait a moment and try again." }
    }

    if stripped.isEmpty || looksTechnicalError(stripped) {
        return fallback
    }

    guard let first = stripped.first else { return fallback }
    return first.isLowercase ? String(first).uppercased() + stripped.dropFirst() : stripped
}

private func looksTechnicalError(_ text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return true }
    let fullRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
    if let r = rustDebugVariantRegex, r.firstMatch(in: trimmed, options: [], range: fullRange) != nil {
        return true
    }
    if let r = snakeCaseCodeRegex, r.firstMatch(in: trimmed, options: [], range: fullRange) != nil {
        return true
    }
    let lower = trimmed.lowercased()
    let markers = [
        "sqlx", "postgres", "relation \"", "exception", "nsurlerror", "decodingerror",
        "unexpected end of stream", "<!doctype", "<html", "status code",
        "http 5", "http 4", "decode", "parse error", "json", "stacktrace", "panic",
        "internal server error", "bad gateway", "service unavailable", "the data couldn’t be read",
        "the data couldn't be read", "operation couldn’t be completed", "operation couldn't be completed",
    ]
    if markers.contains(where: { lower.contains($0) }) { return true }
    if lower == "null" || lower == "cancelled" || lower == "canceled" { return true }
    return false
}

public extension Error {
    var userFriendlyMessage: String {
        userFriendlyMessage(fallback: "Something went wrong. Please try again.")
    }

    func userFriendlyMessage(fallback: String) -> String {
        if let apiErr = self as? PokerApiError {
            if case let .http(statusCode, message) = apiErr {
                return formatUserFriendlyError(message, fallback: fallback, statusCode: statusCode)
            }
            if case let .httpWithSuggestions(statusCode, message, _) = apiErr {
                return formatUserFriendlyError(message, fallback: fallback, statusCode: statusCode)
            }
            if case let .httpRateLimited(statusCode, message, _) = apiErr {
                return formatUserFriendlyError(message, fallback: fallback, statusCode: statusCode)
            }
            return formatUserFriendlyError(apiErr.localizedDescription, fallback: fallback)
        }
        if let urlErr = self as? URLError {
            switch urlErr.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed:
                return "Couldn't connect to the server. Please check your internet connection."
            case .timedOut:
                return "Request timed out. Please try again."
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid:
                return "Secure connection failed. Please try again."
            default:
                return fallback
            }
        }
        if self is DecodingError {
            return fallback
        }
        return formatUserFriendlyError(localizedDescription, fallback: fallback)
    }
}

public enum PokerApiError: Error, LocalizedError, Equatable, Sendable {
    case invalidUrl(ServerUrlError)
    case http(statusCode: Int, message: String)
    case httpWithSuggestions(statusCode: Int, message: String, suggestions: [String])
    case httpRateLimited(statusCode: Int, message: String, retryAfterSecs: Int?)
    case invalidResponse(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case let .invalidUrl(err): return err.errorDescription
        case let .http(_, message): return message
        case let .httpWithSuggestions(_, message, _): return message
        case let .httpRateLimited(_, message, _): return message
        case let .invalidResponse(msg): return msg
        case let .transport(msg): return msg
        }
    }

    public var suggestions: [String] {
        if case let .httpWithSuggestions(_, _, suggestions) = self { return suggestions }
        return []
    }

    public var retryAfterSecs: Int? {
        if case let .httpRateLimited(_, _, retryAfterSecs) = self { return retryAfterSecs }
        return nil
    }
}

/// Returns `true` for benign Swift concurrency or URLSession task cancellation errors
/// that occur naturally when a view disappears or a refresh is superseded.
public func isBenignCancellationError(_ error: Error) -> Bool {
    if error is CancellationError { return true }
    if let urlErr = error as? URLError, urlErr.code == .cancelled { return true }
    if case let PokerApiError.transport(msg) = error {
        let lower = msg.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower == "cancelled" || lower == "canceled" { return true }
    }
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return true }
    return false
}

public final class PokerApiClient: @unchecked Sendable {
    public let session: URLSession
    private let coordinatorLock = NSLock()
    private var _sessionCoordinator: AuthSessionCoordinator?

    public var sessionCoordinator: AuthSessionCoordinator? {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        return _sessionCoordinator
    }

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15.0
            config.timeoutIntervalForResource = 30.0
            config.waitsForConnectivity = false
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.urlCache = nil
            self.session = URLSession(configuration: config)
        }
    }

    public func attachSessionCoordinator(_ coordinator: AuthSessionCoordinator?) {
        coordinatorLock.lock()
        _sessionCoordinator = coordinator
        coordinatorLock.unlock()
    }

    public func normalizeAndValidateServerUrl(_ raw: String) -> Result<String, ServerUrlError> {
        ServerEnvironment.normalizeAndValidateServerUrl(raw)
    }

    private func resolveBaseUrl(_ raw: String) throws -> String {
        switch normalizeAndValidateServerUrl(raw) {
        case let .success(url): return url
        case let .failure(err): throw PokerApiError.invalidUrl(err)
        }
    }

    private func baseUrlFromRequestUrl(_ urlString: String) -> String {
        guard let comps = URLComponents(string: urlString),
              let scheme = comps.scheme,
              let host = comps.host
        else {
            return urlString
        }
        if let port = comps.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    private func encodeSegment(_ segment: String) -> String {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? trimmed
    }

    private func parseError(statusCode: Int, retryAfterHeader: String? = nil, data: Data) -> PokerApiError {
        let body = String(data: data, encoding: .utf8) ?? ""
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let headerRetryAfter: Int? = retryAfterHeader
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { Int($0) }
            .flatMap { $0 > 0 ? $0 : nil }

        if let obj = try? MiniJson.parseObject(trimmed) {
            let message = obj.optString("message")?.trimmingCharacters(in: .whitespacesAndNewlines)
            let errCode = (obj.optString("code") ?? obj.optString("error"))?.trimmingCharacters(in: .whitespacesAndNewlines)
            let suggestions = obj.optStringList("suggestions")
            let bodyRetryAfter = obj.optInt("retry_after_secs").flatMap { $0 > 0 ? $0 : nil }
            let retryAfterSecs = bodyRetryAfter ?? headerRetryAfter
            if let message, !message.isEmpty {
                let fullMsg: String
                if let errCode, !errCode.isEmpty {
                    fullMsg = "HTTP \(statusCode) (\(errCode)): \(message)"
                } else {
                    fullMsg = "HTTP \(statusCode): \(message)"
                }
                if statusCode == 429 {
                    return .httpRateLimited(statusCode: statusCode, message: fullMsg, retryAfterSecs: retryAfterSecs)
                }
                if !suggestions.isEmpty {
                    return .httpWithSuggestions(statusCode: statusCode, message: fullMsg, suggestions: suggestions)
                }
                return .http(statusCode: statusCode, message: fullMsg)
            }
            if let errCode, !errCode.isEmpty {
                let fullMsg = "HTTP \(statusCode): \(errCode)"
                if statusCode == 429 {
                    return .httpRateLimited(statusCode: statusCode, message: fullMsg, retryAfterSecs: retryAfterSecs)
                }
                return .http(statusCode: statusCode, message: fullMsg)
            }
            if statusCode == 429 {
                return .httpRateLimited(statusCode: statusCode, message: "HTTP 429", retryAfterSecs: retryAfterSecs)
            }
        }
        let fallbackMsg = !trimmed.isEmpty ? "HTTP \(statusCode): \(trimmed)" : "HTTP \(statusCode)"
        if statusCode == 429 {
            return .httpRateLimited(statusCode: statusCode, message: fallbackMsg, retryAfterSecs: headerRetryAfter)
        }
        return .http(statusCode: statusCode, message: fallbackMsg)
    }

    private func executeHttpRequest(
        url: URL,
        method: String,
        token: String?,
        jsonBody: String?
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15.0
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let appBuild = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        request.setValue("ios", forHTTPHeaderField: "X-Platform")
        request.setValue("ios", forHTTPHeaderField: "X-App-Platform")
        request.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        request.setValue(appBuild, forHTTPHeaderField: "X-App-Build")
        request.setValue(InstallDeviceIdentity.installDeviceId(), forHTTPHeaderField: "X-Device-Id")
        request.setValue("AceKicker-iOS/\(appVersion) (\(appBuild))", forHTTPHeaderField: "User-Agent")
        if let token {
            let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanToken.isEmpty {
                request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
            }
        }
        if let jsonBody {
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(jsonBody.utf8)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if isBenignCancellationError(error) {
                throw error
            }
            if method == "GET",
               !Task.isCancelled,
               let urlErr = error as? URLError,
               urlErr.code == .networkConnectionLost
            {
                do {
                    (data, response) = try await session.data(for: request)
                } catch let retryError {
                    if isBenignCancellationError(retryError) {
                        throw retryError
                    }
                    throw PokerApiError.transport(retryError.localizedDescription)
                }
            } else {
                throw PokerApiError.transport(error.localizedDescription)
            }
        }

        guard let httpResp = response as? HTTPURLResponse else {
            throw PokerApiError.invalidResponse("Non-HTTP response")
        }
        return (data, httpResp)
    }

    private func performRequest(
        urlString: String,
        method: String,
        token: String? = nil,
        jsonBody: String? = nil,
        allowAuthRefresh: Bool = true
    ) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw PokerApiError.invalidUrl(.invalidUrl)
        }

        let coordinator = allowAuthRefresh && token != nil ? sessionCoordinator : nil
        let requestBaseUrl = coordinator != nil ? baseUrlFromRequestUrl(urlString) : ""

        var effectiveToken = token
        var canAttemptSessionRefresh = false
        if let coordinator, let passedToken = token {
            if let latest = await coordinator.currentAccessToken(for: requestBaseUrl), !latest.isEmpty {
                effectiveToken = latest
                canAttemptSessionRefresh = true
            } else {
                effectiveToken = passedToken
                canAttemptSessionRefresh = false
            }
        }

        let (data, httpResp) = try await executeHttpRequest(
            url: url,
            method: method,
            token: effectiveToken,
            jsonBody: jsonBody
        )

        if httpResp.statusCode == 401, canAttemptSessionRefresh, let coordinator {
            let refreshed = try await coordinator.refreshAfter401(
                baseUrl: requestBaseUrl,
                failedAccessToken: effectiveToken
            )
            let (retryData, retryResp) = try await executeHttpRequest(
                url: url,
                method: method,
                token: refreshed.accessToken,
                jsonBody: jsonBody
            )
            guard (200...299).contains(retryResp.statusCode) else {
                let reqId = retryResp.value(forHTTPHeaderField: "X-Request-Id") ?? "-"
                DiagnosticBreadcrumbBuffer.shared.record(
                    category: "http",
                    message: "\(method) \(url.path) -> \(retryResp.statusCode) req_id=\(reqId)"
                )
                throw parseError(
                    statusCode: retryResp.statusCode,
                    retryAfterHeader: retryResp.value(forHTTPHeaderField: "Retry-After"),
                    data: retryData
                )
            }
            return retryData
        }

        guard (200...299).contains(httpResp.statusCode) else {
            let reqId = httpResp.value(forHTTPHeaderField: "X-Request-Id") ?? "-"
            DiagnosticBreadcrumbBuffer.shared.record(
                category: "http",
                message: "\(method) \(url.path) -> \(httpResp.statusCode) req_id=\(reqId)"
            )
            throw parseError(
                statusCode: httpResp.statusCode,
                retryAfterHeader: httpResp.value(forHTTPHeaderField: "Retry-After"),
                data: data
            )
        }
        return data
    }

    private func parseObjectResponse(_ data: Data) throws -> [String: MiniJsonValue] {
        guard let text = String(data: data, encoding: .utf8) else {
            throw PokerApiError.invalidResponse("Invalid UTF-8 response body")
        }
        return try MiniJson.parseObject(text)
    }

    // MARK: - Auth & Profile

    public func getAuthProviders(baseUrl: String) async -> Result<AuthProvidersResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/providers",
                method: "GET",
                allowAuthRefresh: false
            )
            let obj = try parseObjectResponse(data)
            let gObj = obj["google"]?.objectValue ?? [:]
            let aObj = obj["apple"]?.objectValue ?? [:]
            let fObj = obj["facebook"]?.objectValue ?? [:]
            let pObj = obj["phone"]?.objectValue ?? [:]

            let googleScopes = gObj.optStringList("scopes")
            let appleScopes = aObj.optStringList("scopes")
            let facebookScopes = fObj.optStringList("scopes")
            let allowedCountries = pObj.optStringList("allowed_country_codes")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let rawDefaultCountry = pObj.optString("default_country_code")?.trimmingCharacters(in: .whitespacesAndNewlines)
            let defaultCountry = (rawDefaultCountry?.isEmpty == false) ? rawDefaultCountry! : "1"

            return AuthProvidersResponse(
                devLoginEnabled: obj.optBool("dev_login_enabled", default: true),
                google: GoogleProviderConfig(
                    enabled: gObj.optBool("enabled", default: false),
                    clientId: gObj.optString("client_id"),
                    iosClientId: gObj.optString("ios_client_id"),
                    androidClientId: gObj.optString("android_client_id"),
                    redirectUri: gObj.optString("redirect_uri"),
                    scopes: googleScopes.isEmpty ? ["openid", "email", "profile"] : googleScopes
                ),
                apple: AppleProviderConfig(
                    enabled: aObj.optBool("enabled", default: false),
                    serviceId: aObj.optString("service_id"),
                    bundleId: aObj.optString("bundle_id"),
                    redirectUri: aObj.optString("redirect_uri"),
                    scopes: appleScopes.isEmpty ? ["name", "email"] : appleScopes
                ),
                facebook: FacebookProviderConfig(
                    enabled: fObj.optBool("enabled", default: false),
                    appId: fObj.optString("app_id"),
                    redirectUri: fObj.optString("redirect_uri"),
                    oauthSupported: fObj.optBool("oauth_supported", default: false),
                    limitedLoginSupported: fObj.optBool("limited_login_supported", default: false),
                    scopes: facebookScopes.isEmpty ? ["public_profile", "email"] : facebookScopes
                ),
                phone: PhoneProviderConfig(
                    enabled: pObj.optBool("enabled", default: false),
                    otpLength: max(4, pObj.optInt("otp_length") ?? 6),
                    resendCooldownSecs: max(1, pObj.optInt("resend_cooldown_secs") ?? 60),
                    allowedCountryCodes: allowedCountries,
                    indiaDltEnabled: pObj.optBool("india_dlt_enabled", default: false),
                    defaultCountryCode: defaultCountry
                )
            )
        }
    }

    public func requestPhoneOtp(baseUrl: String, phone: String) async -> Result<PhoneOtpDispatchResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("phone", .string(phone.trimmingCharacters(in: .whitespacesAndNewlines)))
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/phone/request",
                method: "POST",
                jsonBody: payload,
                allowAuthRefresh: false
            )
            let obj = try parseObjectResponse(data)
            return PhoneOtpDispatchResponse(
                sent: obj.optBool("sent", default: true),
                phoneMasked: try obj.reqString("phone_masked"),
                expiresInSecs: max(1, obj.optInt("expires_in_secs") ?? 300),
                resendCooldownSecs: max(1, obj.optInt("resend_cooldown_secs") ?? 60)
            )
        }
    }

    public func verifyPhoneOtp(
        baseUrl: String,
        phone: String,
        code: String,
        displayName: String? = nil
    ) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("phone", .string(phone.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("code", .string(code.trimmingCharacters(in: .whitespacesAndNewlines))),
            ]
            if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("display_name", .string(displayName.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/phone/verify",
                method: "POST",
                jsonBody: MiniJson.stringifyObject(pairs),
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    public func linkPhoneOtp(
        baseUrl: String,
        authJwt: String,
        phone: String,
        code: String
    ) async -> Result<PhoneLinkResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("phone", .string(phone.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("code", .string(code.trimmingCharacters(in: .whitespacesAndNewlines))),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/phone/link",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return PhoneLinkResponse(
                linked: obj.optBool("linked", default: true),
                userId: try obj.reqInt64("user_id"),
                phoneMasked: try obj.reqString("phone_masked")
            )
        }
    }

    public func googleSignIn(
        baseUrl: String,
        idToken: String? = nil,
        code: String? = nil,
        codeVerifier: String? = nil,
        redirectUri: String? = nil,
        clientId: String? = nil,
        nonce: String? = nil,
        displayName: String? = nil
    ) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = []
            if let idToken, !idToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("id_token", .string(idToken.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("code", .string(code.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let codeVerifier, !codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("code_verifier", .string(codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let redirectUri, !redirectUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("redirect_uri", .string(redirectUri.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let clientId, !clientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("client_id", .string(clientId.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let nonce, !nonce.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("nonce", .string(nonce.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("display_name", .string(displayName.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/google",
                method: "POST",
                jsonBody: MiniJson.stringifyObject(pairs),
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    public func appleSignIn(
        baseUrl: String,
        idToken: String? = nil,
        authorizationCode: String? = nil,
        codeVerifier: String? = nil,
        redirectUri: String? = nil,
        clientId: String? = nil,
        nonce: String? = nil,
        fullName: String? = nil,
        displayName: String? = nil
    ) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = []
            if let idToken, !idToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("id_token", .string(idToken.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let authorizationCode, !authorizationCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("authorization_code", .string(authorizationCode.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let codeVerifier, !codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("code_verifier", .string(codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let redirectUri, !redirectUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("redirect_uri", .string(redirectUri.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let clientId, !clientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("client_id", .string(clientId.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let nonce, !nonce.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("nonce", .string(nonce.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let fullName, !fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("full_name", .string(fullName.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("display_name", .string(displayName.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/apple",
                method: "POST",
                jsonBody: MiniJson.stringifyObject(pairs),
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    public func facebookSignIn(
        baseUrl: String,
        idToken: String? = nil,
        accessToken: String? = nil,
        code: String? = nil,
        codeVerifier: String? = nil,
        redirectUri: String? = nil,
        nonce: String? = nil,
        displayName: String? = nil
    ) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = []
            if let idToken, !idToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("id_token", .string(idToken.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let accessToken, !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("access_token", .string(accessToken.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("code", .string(code.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let codeVerifier, !codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("code_verifier", .string(codeVerifier.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let redirectUri, !redirectUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("redirect_uri", .string(redirectUri.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let nonce, !nonce.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("nonce", .string(nonce.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("display_name", .string(displayName.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/facebook",
                method: "POST",
                jsonBody: MiniJson.stringifyObject(pairs),
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    public func refreshSession(baseUrl: String, refreshToken: String) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("refresh_token", .string(refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)))
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/refresh",
                method: "POST",
                jsonBody: payload,
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    public func logout(
        baseUrl: String,
        authJwt: String? = nil,
        refreshToken: String? = nil,
        allSessions: Bool = false
    ) async -> Result<LogoutResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("all_sessions", .bool(allSessions)),
            ]
            if let refreshToken, !refreshToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("refresh_token", .string(refreshToken.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/logout",
                method: "POST",
                token: authJwt,
                jsonBody: MiniJson.stringifyObject(pairs),
                allowAuthRefresh: false
            )
            let obj = try parseObjectResponse(data)
            return LogoutResponse(
                loggedOut: obj.optBool("logged_out", default: true),
                revokedSessions: obj.optInt64("revoked_sessions") ?? 0
            )
        }
    }

    public func devSignIn(baseUrl: String, displayName: String) async -> Result<AuthResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("display_name", .string(displayName.trimmingCharacters(in: .whitespacesAndNewlines)))
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/auth/dev",
                method: "POST",
                jsonBody: payload,
                allowAuthRefresh: false
            )
            return try parseAuthResponse(try parseObjectResponse(data))
        }
    }

    private func parseAuthResponse(_ obj: [String: MiniJsonValue]) throws -> AuthResponse {
        AuthResponse(
            accessToken: try obj.reqString("access_token"),
            userId: try obj.reqInt64("user_id"),
            displayName: formatPlayerDisplayName(obj.optString("display_name") ?? "Player"),
            ageVerified: obj.optBool("age_verified_18_plus", default: false),
            isNewUser: obj.optBool("is_new_user", default: false),
            avatarId: obj.optString("avatar_id"),
            expiresAtSecs: obj.optInt64("expires_at_secs"),
            refreshToken: obj.optString("refresh_token"),
            refreshExpiresAtSecs: obj.optInt64("refresh_expires_at_secs"),
            sessionId: obj.optString("session_id"),
            provider: obj.optString("provider")
        )
    }

    public func getMyProfile(baseUrl: String, authJwt: String) async -> Result<UserProfileResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(urlString: "\(root)/v1/users/me", method: "GET", token: authJwt)
            let obj = try parseObjectResponse(data)
            return UserProfileResponse(
                userId: try obj.reqInt64("user_id"),
                displayName: formatPlayerDisplayName(obj.optString("display_name") ?? "Player"),
                ageVerified: obj.optBool("age_verified_18_plus", default: false),
                avatarId: obj.optString("avatar_id"),
                phoneMasked: obj.optString("phone_masked")
            )
        }
    }

    public func getMyAvatar(baseUrl: String, authJwt: String) async -> Result<String?, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(urlString: "\(root)/v1/users/me", method: "GET", token: authJwt)
            return try parseObjectResponse(data).optString("avatar_id")
        }
    }

    public func updateMyAvatar(
        baseUrl: String,
        authJwt: String,
        avatarId: String?
    ) async -> Result<String?, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let val: MiniJsonValue = avatarId.map { .string($0) } ?? .null
            let payload = MiniJson.stringifyObject([("avatar_id", val)])
            let data = try await performRequest(
                urlString: "\(root)/v1/users/me/avatar",
                method: "PUT",
                token: authJwt,
                jsonBody: payload
            )
            return try parseObjectResponse(data).optString("avatar_id")
        }
    }

    public func updateMyProfile(
        baseUrl: String,
        authJwt: String,
        displayName: String,
        avatarId: String?
    ) async -> Result<UserProfileUpdateResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let avatarVal: MiniJsonValue = avatarId.map { .string($0) } ?? .null
            let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload = MiniJson.stringifyObject([
                ("display_name", .string(cleanName)),
                ("avatar_id", avatarVal),
                ("update_avatar", .bool(true)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/users/me/profile",
                method: "PUT",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return UserProfileUpdateResult(
                displayName: formatPlayerDisplayName(obj.optString("display_name") ?? cleanName),
                avatarId: obj.optString("avatar_id")
            )
        }
    }

    public func deleteMyAccount(baseUrl: String, authJwt: String) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/users/me",
                method: "DELETE",
                token: authJwt
            )
        }
    }

    public func listBlockedUsers(baseUrl: String, authJwt: String) async -> Result<[Int64], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/moderation/blocks",
                method: "GET",
                token: authJwt
            )
            let obj = try parseObjectResponse(data)
            return obj.optIntList("blocked_user_ids").map { Int64($0) }
        }
    }

    public func blockUser(baseUrl: String, authJwt: String, targetUserId: Int64) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([("target_user_id", .int(targetUserId))])
            _ = try await performRequest(
                urlString: "\(root)/v1/moderation/blocks",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
        }
    }

    public func unblockUser(baseUrl: String, authJwt: String, targetUserId: Int64) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/moderation/blocks/\(targetUserId)",
                method: "DELETE",
                token: authJwt
            )
        }
    }

    public func submitAbuseReport(
        baseUrl: String,
        authJwt: String,
        targetUserId: Int64,
        tableId: Int64?,
        category: String = "abusive_chat",
        details: String
    ) async -> Result<Int64, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("target_user_id", .int(targetUserId)),
                ("category", .string(category)),
                ("details", .string(details)),
            ]
            if let tableId {
                pairs.append(("table_id", .int(tableId)))
            }
            let payload = MiniJson.stringifyObject(pairs)
            let data = try await performRequest(
                urlString: "\(root)/v1/moderation/reports",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return obj.optInt64("report_id") ?? 0
        }
    }

    public func confirmAge18Plus(baseUrl: String, authJwt: String) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([("confirmed_18_plus", .bool(true))])
            _ = try await performRequest(
                urlString: "\(root)/v1/auth/age/confirm",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
        }
    }

    public func submitGrievance(
        serverUrl: String,
        token: String,
        category: String,
        subject: String,
        description: String
    ) async -> Result<GrievanceReceipt, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("category", .string(category.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("subject", .string(subject.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("description", .string(description.trimmingCharacters(in: .whitespacesAndNewlines))),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/compliance/grievances",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return GrievanceReceipt(ticketId: try obj.reqInt64("ticket_id"))
        }
    }

    public func submitDiagnosticReport(
        serverUrl: String,
        token: String,
        summary: String,
        platform: String = "ios",
        appVersion: String,
        tableId: Int64? = nil,
        handId: Int64? = nil,
        recentEvents: [String] = DiagnosticBreadcrumbBuffer.shared.snapshot()
    ) async -> Result<String, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var fields: [(String, MiniJsonValue)] = [
                ("summary", .string(String(summary.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)))),
                ("platform", .string(platform)),
                ("app_version", .string(appVersion)),
                ("recent_events", .array(recentEvents.suffix(100).map { .string($0) })),
            ]
            if let tableId {
                fields.append(("table_id", .int(tableId)))
            }
            if let handId {
                fields.append(("hand_id", .int(handId)))
            }
            let payload = MiniJson.stringifyObject(fields)
            let data = try await performRequest(
                urlString: "\(root)/v1/diagnostics/report",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return obj.optString("report_id") ?? ""
        }
    }

    // MARK: - Hosting Credits & Billing

    public func fetchRemoteConfig(
        serverUrl: String,
        etag: String? = nil
    ) async -> RemoteConfigFetchResult {
        let root: String
        do {
            root = try resolveBaseUrl(serverUrl)
        } catch {
            return .failure(error.localizedDescription)
        }
        guard let url = URL(string: "\(root)/v1/config") else {
            return .failure("Invalid remote config URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10.0
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let appBuild = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        request.setValue("ios", forHTTPHeaderField: "X-Platform")
        request.setValue("ios", forHTTPHeaderField: "X-App-Platform")
        request.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        request.setValue(appBuild, forHTTPHeaderField: "X-App-Build")
        request.setValue(InstallDeviceIdentity.installDeviceId(), forHTTPHeaderField: "X-Device-Id")
        request.setValue("AceKicker-iOS/\(appVersion) (\(appBuild))", forHTTPHeaderField: "User-Agent")
        if let etag = etag?.trimmingCharacters(in: .whitespacesAndNewlines), !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResp = response as? HTTPURLResponse else {
                return .failure("Non-HTTP response")
            }
            if httpResp.statusCode == 304 {
                return .notModified
            }
            guard (200...299).contains(httpResp.statusCode) else {
                return .failure("HTTP \(httpResp.statusCode)")
            }
            guard let parsed = try? JSONDecoder().decode(RemoteConfig.self, from: data),
                  let rawJson = String(data: data, encoding: .utf8)
            else {
                return .failure("Invalid remote config payload")
            }
            return .updated(
                rawJson: rawJson,
                config: parsed,
                etag: httpResp.value(forHTTPHeaderField: "ETag")
            )
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    public func getWalletCentiCredits(baseUrl: String, authJwt: String) async -> Result<Int64, Error> {
        await getWallet(serverUrl: baseUrl, token: authJwt).map { $0.balanceCentiCredits }
    }

    public func getWallet(serverUrl: String, token: String) async -> Result<WalletSnapshot, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(urlString: "\(root)/v1/billing/wallet", method: "GET", token: token)
            let obj = try parseObjectResponse(data)
            return WalletSnapshot(
                ownerId: obj.optInt64("owner_id") ?? 0,
                balanceCentiCredits: obj.optInt64("balance_centi_credits") ?? 0,
                starterGrantClaimed: obj.optBool("starter_grant_claimed", default: false),
                activeTables: obj.optStringList("active_tables")
            )
        }
    }

    public func getRunway(serverUrl: String, token: String) async -> Result<RunwayEstimate, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(urlString: "\(root)/v1/billing/runway", method: "GET", token: token)
            let obj = try parseObjectResponse(data)
            return RunwayEstimate(
                ownerId: obj.optInt64("owner_id") ?? 0,
                balanceCentiCredits: obj.optInt64("balance_centi_credits") ?? 0,
                totalHourlyBurn: obj.optInt64("total_hourly_burn") ?? 0,
                remainingSeconds: obj.optInt64("remaining_seconds"),
                remainingMinutes: obj.optInt64("remaining_minutes"),
                warning: obj.optString("warning") ?? "None"
            )
        }
    }

    public func getBillingCatalog(serverUrl: String, token: String) async -> Result<CreditCatalogResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(urlString: "\(root)/v1/billing/catalog", method: "GET", token: token)
            let obj = try parseObjectResponse(data)
            let packs = try obj.optObjList("packs").map { p in
                let sku = try p.reqString("sku")
                let centiCredits = p.optInt64("centi_credits") ?? 0
                return CreditPackItem(
                    sku: sku,
                    title: p.optString("title") ?? sku,
                    subtitle: p.optString("subtitle") ?? "",
                    centiCredits: centiCredits,
                    credits: p.optInt64("credits") ?? (centiCredits / 100),
                    estimatedHours: p.optInt64("estimated_hours") ?? 0,
                    displayPrice: p.optString("display_price") ?? "",
                    currency: p.optString("currency") ?? "USD",
                    badge: p.optString("badge")
                )
            }
            return CreditCatalogResponse(
                hourlyRateCentiCredits: obj.optInt64("hourly_rate_centi_credits") ?? 100,
                tickCostCentiCredits: obj.optInt64("tick_cost_centi_credits") ?? 25,
                tickDurationSecs: obj.optInt64("tick_duration_secs") ?? 900,
                starterGrantCentiCredits: obj.optInt64("starter_grant_centi_credits") ?? 400,
                preflightMinCentiCredits: obj.optInt64("preflight_min_centi_credits") ?? 100,
                betaPurchaseEnabled: obj.optBool("beta_purchase_enabled", default: false),
                packs: packs
            )
        }
    }

    public func redeemPromoCode(
        serverUrl: String,
        token: String,
        code: String
    ) async -> Result<PromoRedeemResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let normalizedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let payload = MiniJson.stringifyObject([("code", .string(normalizedCode))])
            let data = try await performRequest(
                urlString: "\(root)/v1/billing/redeem",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return PromoRedeemResponse(
                ownerId: obj.optInt64("owner_id") ?? 0,
                code: obj.optString("code") ?? normalizedCode,
                creditedCentiCredits: obj.optInt64("credited_centi_credits") ?? 0,
                newBalanceCentiCredits: obj.optInt64("new_balance_centi_credits") ?? 0
            )
        }
    }

    public func purchaseCreditPack(
        serverUrl: String,
        token: String,
        productSku: String,
        idempotencyKey: String
    ) async -> Result<PurchaseCreditsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("product_sku", .string(productSku.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("idempotency_key", .string(idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("provider", .string("beta_sandbox")),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/billing/purchase",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            return parsePurchaseCreditsResponse(try parseObjectResponse(data))
        }
    }

    public func submitIapReceipt(
        serverUrl: String,
        token: String,
        provider: String,
        externalTxId: String,
        productSku: String,
        payloadToken: String
    ) async -> Result<PurchaseCreditsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let issuedAtSecs = Int64(Date().timeIntervalSince1970)
            let payload = MiniJson.stringifyObject([
                ("provider", .string(provider.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("external_tx_id", .string(externalTxId.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("product_sku", .string(productSku.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("payload_token", .string(payloadToken)),
                ("issued_at_secs", .int(issuedAtSecs)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/billing/receipts",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            return parsePurchaseCreditsResponse(try parseObjectResponse(data))
        }
    }

    public func getBillingHistory(
        serverUrl: String,
        token: String,
        limit: Int = 30,
        beforeEntryId: Int64? = nil,
        kind: String? = nil
    ) async -> Result<CreditHistoryResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            guard var comps = URLComponents(string: "\(root)/v1/billing/history") else {
                throw PokerApiError.invalidUrl(.invalidUrl)
            }
            let clampedLimit = min(100, max(1, limit))
            var queryItems = [URLQueryItem(name: "limit", value: String(clampedLimit))]
            if let beforeEntryId {
                queryItems.append(URLQueryItem(name: "before_entry_id", value: String(beforeEntryId)))
            }
            if let kind, !kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                queryItems.append(URLQueryItem(name: "kind", value: kind.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
            comps.queryItems = queryItems
            guard let urlString = comps.string else { throw PokerApiError.invalidUrl(.invalidUrl) }
            let data = try await performRequest(urlString: urlString, method: "GET", token: token)
            let obj = try parseObjectResponse(data)
            let entries = try obj.optObjList("entries").map { e in
                CreditLedgerEntryItem(
                    entryId: try e.reqInt64("entry_id"),
                    deltaCentiCredits: e.optInt64("delta_centi_credits") ?? 0,
                    balanceAfterCentiCredits: e.optInt64("balance_after_centi_credits") ?? 0,
                    kind: e.optString("kind") ?? "other",
                    reason: e.optString("reason") ?? "",
                    tableId: e.optString("table_id"),
                    tableName: e.optString("table_name"),
                    createdAtSecs: e.optInt64("created_at_secs") ?? 0
                )
            }
            return CreditHistoryResponse(
                ownerId: obj.optInt64("owner_id") ?? 0,
                balanceCentiCredits: obj.optInt64("balance_centi_credits") ?? 0,
                entries: entries,
                nextCursor: obj.optInt64("next_cursor"),
                hasMore: obj.optBool("has_more", default: false)
            )
        }
    }

    private func parsePurchaseCreditsResponse(_ obj: [String: MiniJsonValue]) -> PurchaseCreditsResponse {
        PurchaseCreditsResponse(
            ownerId: obj.optInt64("owner_id") ?? 0,
            provider: obj.optString("provider") ?? "",
            productSku: obj.optString("product_sku") ?? "",
            externalTxId: obj.optString("external_tx_id") ?? "",
            creditedCentiCredits: obj.optInt64("credited_centi_credits") ?? 0,
            newBalanceCentiCredits: obj.optInt64("new_balance_centi_credits") ?? 0,
            alreadyProcessed: obj.optBool("already_processed", default: false)
        )
    }

    // MARK: - Clubs & Governance

    public func createClub(
        serverUrl: String,
        token: String,
        clubId: Int64,
        name: String,
        ownerNickname: String,
        allowMembersToHost: Bool = false,
        showLedgerToAll: Bool = false,
        showMembersToAll: Bool = false,
        autoApproveJoinRequests: Bool = false
    ) async -> Result<CreatedClub, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload = MiniJson.stringifyObject([
                ("club_id", .int(clubId)),
                ("name", .string(trimmedName)),
                ("owner_nickname", .string(ownerNickname.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("allow_members_to_host", .bool(allowMembersToHost)),
                ("show_ledger_to_all", .bool(showLedgerToAll)),
                ("show_members_to_all", .bool(showMembersToAll)),
                ("auto_approve_join_requests", .bool(autoApproveJoinRequests)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return CreatedClub(
                clubId: try obj.reqInt64("club_id"),
                name: obj.optString("name") ?? trimmedName
            )
        }
    }

    public func listClubs(serverUrl: String, token: String) async -> Result<[ClubSummary], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(urlString: "\(root)/v1/clubs", method: "GET", token: token)
            let obj = try parseObjectResponse(data)
            return try obj.optObjList("clubs").map { try parseClubSummary($0) }
        }
    }

    public func joinClub(
        serverUrl: String,
        token: String,
        clubId: Int64,
        nickname: String? = nil
    ) async -> Result<ClubSummary, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = []
            if let nickname, !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("nickname", .string(nickname.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/join",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            return try parseClubSummary(try parseObjectResponse(data))
        }
    }

    public func joinClubByCode(
        serverUrl: String,
        token: String,
        code: String,
        nickname: String? = nil
    ) async -> Result<ClubSummary, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("code", .string(code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()))
            ]
            if let nickname, !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pairs.append(("nickname", .string(nickname.trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/join-by-code",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            return try parseClubSummary(try parseObjectResponse(data))
        }
    }

    public func deleteClub(serverUrl: String, token: String, clubId: Int64) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(urlString: "\(root)/v1/clubs/\(clubId)", method: "DELETE", token: token)
        }
    }

    public func leaveClub(serverUrl: String, token: String, clubId: Int64) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/leave",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
        }
    }

    public func getClubSettings(serverUrl: String, token: String, clubId: Int64) async -> Result<ClubSettings, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/settings",
                method: "GET",
                token: token
            )
            return parseClubSettings(try parseObjectResponse(data), clubId: clubId)
        }
    }

    public func updateClubSettings(
        serverUrl: String,
        token: String,
        clubId: Int64,
        settings: ClubSettings
    ) async -> Result<ClubSettings, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var body: [String: Any] = [
                "allow_members_to_host": settings.allowMembersToHost,
                "show_ledger_to_all": settings.showLedgerToAll,
                "show_members_to_all": settings.showMembersToAll,
                "auto_approve_join_requests": settings.autoApproveJoinRequests,
                "allow_straddles": settings.allowStraddles,
                "allow_run_it_twice": settings.allowRunItTwice,
                "allow_rabbit_hunt": settings.allowRabbitHunt,
                "allow_bomb_pots": settings.allowBombPots,
                "default_club_pool_bps": settings.defaultClubPoolBps,
                "default_club_pool_cap_chips": settings.defaultClubPoolCapChips,
                "default_club_pool_no_flop_no_drop": settings.defaultClubPoolNoFlopNoDrop,
                "allow_opponent_hud": settings.allowOpponentHud,
                "club_bankroll_enabled": settings.clubBankrollEnabled,
            ]
            if let trimmedName = settings.name?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmedName.isEmpty {
                body["name"] = trimmedName
            }
            let payload = String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/settings",
                method: "PUT",
                token: token,
                jsonBody: payload
            )
            return parseClubSettings(try parseObjectResponse(data), clubId: clubId)
        }
    }

    public func createClubInvite(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<ClubInviteResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/invites",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
            let obj = try parseObjectResponse(data)
            return ClubInviteResponse(
                inviteId: obj.optInt64("invite_id") ?? 0,
                clubId: obj.optInt64("club_id") ?? clubId,
                clubCode: obj.optString("club_code") ?? "",
                inviteUrl: obj.optString("invite_url") ?? "",
                deepLink: obj.optString("deep_link") ?? "",
                usesCount: obj.optInt("uses_count") ?? 0
            )
        }
    }

    public func listClubMembers(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<ClubMembersResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/members",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            func parseMember(_ m: [String: MiniJsonValue]) throws -> ClubMemberView {
                ClubMemberView(
                    userId: try m.reqInt64("user_id"),
                    nickname: formatPlayerDisplayName(m.optString("nickname") ?? "Player"),
                    role: m.optString("role") ?? "Member",
                    status: m.optString("status") ?? "Active",
                    joinedAtSecs: m.optInt64("joined_at_secs") ?? 0,
                    avatarId: m.optString("avatar_id"),
                    nicknameLocked: m.optBool("nickname_locked", default: false)
                )
            }
            return ClubMembersResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                members: try obj.optObjList("members").map(parseMember),
                pendingRequests: try obj.optObjList("pending_requests").map(parseMember)
            )
        }
    }

    public func updateClubNickname(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64,
        nickname: String
    ) async -> Result<ClubNicknameUpdateResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let cleanNick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload = MiniJson.stringifyObject([
                ("nickname", .string(cleanNick)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/members/\(targetUserId)/nickname",
                method: "PUT",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return ClubNicknameUpdateResult(
                clubId: obj.optInt64("club_id") ?? clubId,
                userId: obj.optInt64("user_id") ?? targetUserId,
                nickname: formatPlayerDisplayName(obj.optString("nickname") ?? cleanNick),
                nicknameLocked: obj.optBool("nickname_locked", default: false)
            )
        }
    }

    public func approveClubRequest(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/requests/\(targetUserId)/approve",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
        }
    }

    public func rejectClubRequest(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/requests/\(targetUserId)/reject",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
        }
    }

    public func removeClubMember(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/members/\(targetUserId)",
                method: "DELETE",
                token: token
            )
        }
    }

    public func appointClubManager(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/managers/\(targetUserId)",
                method: "PUT",
                token: token,
                jsonBody: "{}"
            )
        }
    }

    public func revokeClubManager(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/managers/\(targetUserId)",
                method: "DELETE",
                token: token
            )
        }
    }

    // MARK: - Notifications & Device Push Tokens

    public func listNotifications(
        serverUrl: String,
        token: String,
        limit: Int = 40
    ) async -> Result<NotificationsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications?limit=\(limit)",
                method: "GET",
                token: token
            )
            return try Self.parseNotificationsResponse(data)
        }
    }

    public func markNotificationsRead(
        serverUrl: String,
        token: String,
        notificationIds: [Int64] = [],
        all: Bool = false,
        fyiOnly: Bool = false
    ) async -> Result<Int, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let idVals: [MiniJsonValue] = notificationIds.map { .int($0) }
            var pairs: [(String, MiniJsonValue)] = [
                ("notification_ids", .array(idVals)),
                ("all", .bool(all)),
            ]
            if fyiOnly {
                pairs.append(("fyi_only", .bool(true)))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications/read",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            let obj = try parseObjectResponse(data)
            return obj.optInt("unread_count") ?? 0
        }
    }

    public func markFyiNotificationsRead(
        serverUrl: String,
        token: String
    ) async -> Result<(unreadCount: Int, actionRequiredCount: Int?), Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("fyi_only", .bool(true)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications/read",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return (
                unreadCount: obj.optInt("unread_count") ?? 0,
                actionRequiredCount: obj.optInt("action_required_count")
            )
        }
    }

    public func markNotificationContextRead(
        serverUrl: String,
        token: String,
        clubId: Int64? = nil,
        tableId: Int64? = nil,
        tournamentId: Int64? = nil
    ) async -> Result<(unreadCount: Int, actionRequiredCount: Int?), Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = []
            if let clubId, clubId > 0 {
                pairs.append(("club_id", .int(clubId)))
            }
            if let tableId, tableId > 0 {
                pairs.append(("table_id", .int(tableId)))
            }
            if let tournamentId, tournamentId > 0 {
                pairs.append(("tournament_id", .int(tournamentId)))
            }
            guard !pairs.isEmpty else {
                return (unreadCount: 0, actionRequiredCount: nil)
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications/read-context",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            let obj = try parseObjectResponse(data)
            return (
                unreadCount: obj.optInt("unread_count") ?? 0,
                actionRequiredCount: obj.optInt("action_required_count")
            )
        }
    }

    public func getNotificationPreferences(
        serverUrl: String,
        token: String
    ) async -> Result<NotificationPreferences, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications/preferences",
                method: "GET",
                token: token
            )
            return Self.parseNotificationPreferences(try parseObjectResponse(data))
        }
    }

    public func updateNotificationPreferences(
        serverUrl: String,
        token: String,
        prefs: NotificationPreferences
    ) async -> Result<NotificationPreferences, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let mutedVals: [MiniJsonValue] = prefs.mutedClubIds.map { .int($0) }
            let payload = MiniJson.stringifyObject([
                ("club_table_started", .bool(prefs.clubTableStarted)),
                ("club_join_requests", .bool(prefs.clubJoinRequests)),
                ("membership_updates", .bool(prefs.membershipUpdates)),
                ("ledger_updates", .bool(prefs.ledgerUpdates)),
                ("table_alerts", .bool(prefs.tableAlerts)),
                ("muted_club_ids", .array(mutedVals)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/notifications/preferences",
                method: "PUT",
                token: token,
                jsonBody: payload
            )
            return Self.parseNotificationPreferences(try parseObjectResponse(data))
        }
    }

    public func registerPushToken(
        serverUrl: String,
        token: String,
        req: PushTokenRequest
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("platform", .string(req.platform)),
                ("token", .string(req.token)),
            ]
            if let env = req.apnsEnvironment, !env.isEmpty {
                pairs.append(("apns_environment", .string(env)))
            }
            _ = try await performRequest(
                urlString: "\(root)/v1/devices/push-token",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
        }
    }

    public func unregisterPushToken(
        serverUrl: String,
        token: String,
        pushToken: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([("token", .string(pushToken))])
            _ = try await performRequest(
                urlString: "\(root)/v1/devices/push-token",
                method: "DELETE",
                token: token,
                jsonBody: payload
            )
        }
    }

    public static func parseNotificationsResponse(_ data: Data) throws -> NotificationsResponse {
        let text = String(data: data, encoding: .utf8) ?? "{}"
        let obj = try MiniJson.parseObject(text)
        let unread = obj.optInt("unread_count") ?? 0
        let actionReqCount = obj.optInt("action_required_count") ?? 0
        let items: [NotificationItem] = try obj.optObjList("notifications").map { n in
            let payloadObj: [String: MiniJsonValue]? = {
                if let o = n["payload_json"]?.objectValue { return o }
                if let s = n["payload_json"]?.stringValue, let parsed = try? MiniJson.parseObject(s) {
                    return parsed
                }
                return nil
            }()
            let applicantUid = payloadObj?.optInt64("applicant_user_id").flatMap { $0 > 0 ? $0 : nil }
                ?? payloadObj?.optInt64("requester_user_id").flatMap { $0 > 0 ? $0 : nil }
                ?? payloadObj?.optInt64("user_id").flatMap { $0 > 0 ? $0 : nil }
            let resLabelRaw = n.optString("resolution_label")?.trimmingCharacters(in: .whitespacesAndNewlines)
            return NotificationItem(
                notificationId: try n.reqInt64("notification_id"),
                kind: n.optString("kind") ?? "GENERAL",
                clubId: n.optInt64("club_id"),
                tableId: n.optInt64("table_id"),
                tournamentId: payloadObj?.optInt64("tournament_id").flatMap { $0 > 0 ? $0 : nil },
                title: n.optString("title") ?? "Notification",
                body: n.optString("body") ?? "",
                isRead: n.optBool("is_read", default: false),
                createdAtSecs: n.optInt64("created_at_secs") ?? 0,
                actionRequired: n.optBool("action_required", default: false),
                resolvedAtSecs: n.optInt64("resolved_at_secs"),
                resolutionLabel: (resLabelRaw?.isEmpty == false) ? resLabelRaw : nil,
                applicantUserId: applicantUid
            )
        }
        return NotificationsResponse(
            unreadCount: unread,
            actionRequiredCount: actionReqCount,
            notifications: items
        )
    }

    public static func parseNotificationPreferences(_ obj: [String: MiniJsonValue]) -> NotificationPreferences {
        let muted = obj.optIntList("muted_club_ids").map { Int64($0) }
        return NotificationPreferences(
            clubTableStarted: obj.optBool("club_table_started", default: true),
            clubJoinRequests: obj.optBool("club_join_requests", default: true),
            membershipUpdates: obj.optBool("membership_updates", default: true),
            ledgerUpdates: obj.optBool("ledger_updates", default: true),
            tableAlerts: obj.optBool("table_alerts", default: true),
            mutedClubIds: muted
        )
    }

    private func parseClubSummary(_ obj: [String: MiniJsonValue]) throws -> ClubSummary {
        ClubSummary(
            clubId: try obj.reqInt64("club_id"),
            name: obj.optString("name") ?? "Club",
            ownerId: obj.optInt64("owner_id") ?? 0,
            role: obj.optString("role") ?? "Member",
            nickname: formatPlayerDisplayName(obj.optString("nickname") ?? ""),
            status: obj.optString("status") ?? "Active",
            allowMembersToHost: obj.optBool("allow_members_to_host", default: false),
            showLedgerToAll: obj.optBool("show_ledger_to_all", default: false)
        )
    }

    private func parseClubSettings(_ obj: [String: MiniJsonValue], clubId: Int64) -> ClubSettings {
        Self.parseClubSettingsObject(obj, clubId: clubId)
    }

    public static func parseClubSettingsObject(_ obj: [String: MiniJsonValue], clubId: Int64) -> ClubSettings {
        let parsedName = obj.optString("name")?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ClubSettings(
            clubId: obj.optInt64("club_id") ?? clubId,
            name: (parsedName?.isEmpty == false) ? parsedName : nil,
            allowMembersToHost: obj.optBool("allow_members_to_host", default: false),
            showLedgerToAll: obj.optBool("show_ledger_to_all", default: false),
            showMembersToAll: obj.optBool("show_members_to_all", default: false),
            autoApproveJoinRequests: obj.optBool("auto_approve_join_requests", default: false),
            allowStraddles: obj.optBool("allow_straddles", default: true),
            allowRunItTwice: obj.optBool("allow_run_it_twice", default: true),
            allowRabbitHunt: obj.optBool("allow_rabbit_hunt", default: true),
            allowBombPots: obj.optBool("allow_bomb_pots", default: true),
            defaultClubPoolBps: obj.optInt("default_club_pool_bps") ?? 0,
            defaultClubPoolCapChips: obj.optInt64("default_club_pool_cap_chips") ?? 0,
            defaultClubPoolNoFlopNoDrop: obj.optBool("default_club_pool_no_flop_no_drop", default: true),
            allowOpponentHud: obj.optBool("allow_opponent_hud", default: true),
            clubBankrollEnabled: obj.optBool("club_bankroll_enabled", default: false)
        )
    }

    // MARK: - Club Tables & Combined Ledger

    public func listClubTables(
        serverUrl: String,
        token: String,
        clubId: Int64,
        limit: Int = 150
    ) async -> Result<[ClubTableSummary], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tables?limit=\(limit)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return obj.optObjList("tables").map { t in
                ClubTableSummary(
                    tableId: t.optInt64("table_id") ?? 0,
                    tableName: t.optString("table_name") ?? "Poker Table",
                    clubId: t.optInt64("club_id") ?? clubId,
                    roomCode: t.optString("room_code"),
                    status: t.optString("status") ?? "Terminated",
                    variant: t.optString("variant") ?? "NLH",
                    smallBlind: t.optInt64("small_blind") ?? 0,
                    bigBlind: t.optInt64("big_blind") ?? 0,
                    minBuyin: t.optInt64("min_buyin") ?? 0,
                    maxBuyin: t.optInt64("max_buyin") ?? 0,
                    maxSeats: Int(t.optInt64("max_seats") ?? 9),
                    seatedPlayers: Int(t.optInt64("seated_players") ?? 0),
                    playerCount: Int(t.optInt64("player_count") ?? 0),
                    totalBuyIn: t.optInt64("total_buy_in") ?? 0,
                    handsPlayed: t.optInt64("hands_played") ?? 0,
                    createdAtMs: t.optInt64("created_at_ms") ?? 0,
                    terminatedAtMs: t.optInt64("terminated_at_ms"),
                    isHeroSeated: t.optBool("is_hero_seated", default: false),
                    isHeroTurn: t.optBool("is_hero_turn", default: false),
                    canTerminate: t.optBool("can_terminate", default: false),
                    terminating: t.optBool("terminating", default: false),
                    launchedByUserId: t.optInt64("launched_by_user_id") ?? 0,
                    launchedByName: t.optString("launched_by_name").flatMap { raw in
                        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? nil : formatPlayerDisplayName(trimmed)
                    }
                )
            }
        }
    }

    public func getCombinedClubLedger(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tableIds: [Int64]
    ) async -> Result<CombinedLedgerResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let idVals: [MiniJsonValue] = tableIds.map { .int($0) }
            let payload = MiniJson.stringifyObject([
                ("table_ids", .array(idVals)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/ledger/combined",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            let tables = obj.optObjList("tables").map { t in
                CombinedLedgerTableItem(
                    tableId: t.optInt64("table_id") ?? 0,
                    tableName: t.optString("table_name") ?? "Poker Table",
                    status: t.optString("status") ?? "Terminated",
                    variant: t.optString("variant") ?? "NLH",
                    smallBlind: t.optInt64("small_blind") ?? 0,
                    bigBlind: t.optInt64("big_blind") ?? 0,
                    createdAtMs: t.optInt64("created_at_ms") ?? 0,
                    terminatedAtMs: t.optInt64("terminated_at_ms"),
                    playerCount: Int(t.optInt64("player_count") ?? 0),
                    totalBuyIn: t.optInt64("total_buy_in") ?? 0,
                    totalChipsOut: t.optInt64("total_chips_out") ?? 0,
                    handsPlayed: t.optInt64("hands_played") ?? 0,
                    clubPoolChips: t.optInt64("club_pool_chips")
                )
            }
            let rows = obj.optObjList("rows").map { r in
                CombinedLedgerPlayerRow(
                    userId: r.optInt64("user_id") ?? 0,
                    displayName: r.optString("display_name") ?? "Player",
                    chipsIn: r.optInt64("chips_in") ?? 0,
                    chipsOut: r.optInt64("chips_out") ?? 0,
                    netDelta: r.optInt64("net_delta") ?? 0,
                    handsPlayed: r.optInt64("hands_played") ?? 0,
                    sessionsCount: Int(tInt64(r.optInt64("sessions_count"))),
                    tablesPlayed: Int(r.optInt64("tables_played") ?? 1),
                    isSeated: r.optBool("is_seated", default: false)
                )
            }
            let balancePlan = obj.optObjList("balance_plan").map { b in
                BalanceTransferItem(
                    fromUserId: b.optInt64("from_user_id") ?? 0,
                    fromDisplayName: b.optString("from_display_name") ?? "Player",
                    toUserId: b.optInt64("to_user_id") ?? 0,
                    toDisplayName: b.optString("to_display_name") ?? "Player",
                    chips: b.optInt64("chips") ?? 0
                )
            }
            return CombinedLedgerResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                clubName: obj.optString("club_name") ?? "Club",
                tableCount: Int(obj.optInt64("table_count") ?? Int64(tables.count)),
                hasLiveTables: obj.optBool("has_live_tables", default: false),
                totalBuyIn: obj.optInt64("total_buy_in") ?? 0,
                totalChipsOut: obj.optInt64("total_chips_out") ?? 0,
                netCheck: obj.optInt64("net_check") ?? 0,
                totalClubPoolChips: obj.optInt64("total_club_pool_chips"),
                showSummaryTotals: obj.optBool("show_summary_totals", default: true),
                tables: tables,
                rows: rows,
                balancePlan: balancePlan
            )
        }
    }

    private func tInt64(_ v: Int64?) -> Int64 { v ?? 0 }

    // MARK: - Club Ledger & Cycles

    public func getClubLedgerCsv(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64? = nil
    ) async -> Result<String, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = periodId.map { "?period_id=\($0)" } ?? ""
            let data = try await performRequest(
                urlString: "\(root)/clubs/\(clubId)/ledger.csv\(suffix)",
                method: "GET",
                token: token
            )
            return String(data: data, encoding: .utf8) ?? ""
        }
    }

    public func getClubLedgerPng(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64? = nil
    ) async -> Result<Data, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = periodId.map { "?period_id=\($0)" } ?? ""
            return try await performRequest(
                urlString: "\(root)/clubs/\(clubId)/ledger.png\(suffix)",
                method: "GET",
                token: token
            )
        }
    }

    public func listClubLedgerCycles(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<ClubLedgerCyclesResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/ledger/cycles",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let cycles = try obj.optObjList("cycles").map { c in
                ClubLedgerCycleItem(
                    periodId: try c.reqInt64("period_id"),
                    status: c.optString("status") ?? "Active",
                    openedAtMs: c.optInt64("opened_at_ms") ?? 0,
                    closedAtMs: c.optInt64("closed_at_ms"),
                    sessionCount: c.optInt("session_count") ?? 0
                )
            }
            return ClubLedgerCyclesResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                canCloseCycle: obj.optBool("can_close_cycle", default: false),
                runningClubTables: obj.optInt("running_club_tables") ?? 0,
                cycles: cycles
            )
        }
    }

    public func closeClubLedgerCycle(
        serverUrl: String,
        token: String,
        clubId: Int64,
        carryForwardUnreconciled: Bool = false
    ) async -> Result<CloseClubCycleResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("carry_forward_unreconciled", .bool(carryForwardUnreconciled)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/ledger/cycles/close",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return CloseClubCycleResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                archivedPeriodId: obj.optInt64("archived_period_id") ?? 0,
                newPeriodId: obj.optInt64("new_period_id") ?? 0,
                carriedForwardCount: obj.optInt("carried_forward_count") ?? 0
            )
        }
    }

    public func getClubBook(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64? = nil
    ) async -> Result<ClubBookResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = periodId.map { "?period_id=\($0)" } ?? ""
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/book\(suffix)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let rows = obj.optObjList("rows").map { r in
                ClubBookMemberRow(
                    userId: r.optInt64("user_id") ?? 0,
                    displayName: r.optString("display_name") ?? "Player",
                    openingChips: r.optInt64("opening_chips") ?? 0,
                    chipsIn: r.optInt64("chips_in") ?? 0,
                    chipsOut: r.optInt64("chips_out") ?? 0,
                    sessionsNet: r.optInt64("sessions_net") ?? 0,
                    adjustmentsNet: r.optInt64("adjustments_net") ?? 0,
                    standingChips: r.optInt64("standing_chips") ?? 0,
                    handsPlayed: r.optInt64("hands_played") ?? 0,
                    tablesPlayed: r.optInt64("tables_played") ?? 0,
                    reconciled: r.optBool("reconciled", default: false),
                    reconciledAtMs: r.optInt64("reconciled_at_ms"),
                    reconciledNote: r.optString("reconciled_note") ?? "",
                    autoApproveLimit: r.optInt64("auto_approve_limit"),
                    limitScope: r.optString("limit_scope") ?? "PerTable",
                    maxPeriodDeficit: r.optInt64("max_period_deficit")
                )
            }
            let plan = obj.optObjList("balance_plan").map { b in
                BalanceTransferItem(
                    fromUserId: b.optInt64("from_user_id") ?? 0,
                    fromDisplayName: b.optString("from_display_name") ?? "Player",
                    toUserId: b.optInt64("to_user_id") ?? 0,
                    toDisplayName: b.optString("to_display_name") ?? "Player",
                    chips: b.optInt64("chips") ?? 0
                )
            }
            return ClubBookResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                periodId: obj.optInt64("period_id") ?? 0,
                status: obj.optString("status") ?? "Active",
                totalChipsIn: obj.optInt64("total_chips_in") ?? 0,
                totalChipsOut: obj.optInt64("total_chips_out") ?? 0,
                netCheck: obj.optInt64("net_check") ?? 0,
                totalClubPoolChips: obj.optInt64("total_club_pool_chips"),
                canManageBook: obj.optBool("can_manage_book", default: false),
                rows: rows,
                balancePlan: plan
            )
        }
    }

    public func createClubBookAdjustment(
        serverUrl: String,
        token: String,
        clubId: Int64,
        targetUserId: Int64,
        deltaChips: Int64,
        reason: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("target_user_id", .int(targetUserId)),
                ("delta_chips", .int(deltaChips)),
                ("reason", .string(reason)),
            ])
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/book/adjustments",
                method: "POST",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func createClubBookMemberTransfer(
        serverUrl: String,
        token: String,
        clubId: Int64,
        fromUserId: Int64,
        toUserId: Int64,
        chips: Int64,
        reason: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("from_user_id", .int(fromUserId)),
                ("to_user_id", .int(toUserId)),
                ("chips", .int(chips)),
                ("reason", .string(reason)),
            ])
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/book/adjustments",
                method: "POST",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func listClubBookAdjustments(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64? = nil
    ) async -> Result<[ClubBookAdjustmentItem], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = periodId.map { "?period_id=\($0)" } ?? ""
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/book/adjustments\(suffix)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return obj.optObjList("adjustments").map { a in
                ClubBookAdjustmentItem(
                    adjustmentId: a.optInt64("adjustment_id") ?? 0,
                    periodId: a.optInt64("period_id") ?? 0,
                    adjustmentKind: a.optString("adjustment_kind") ?? "manual",
                    targetUserId: a.optInt64("target_user_id") ?? 0,
                    targetDisplayName: a.optString("target_display_name") ?? "Player",
                    actorUserId: a.optInt64("actor_user_id") ?? 0,
                    actorDisplayName: a.optString("actor_display_name") ?? "Manager",
                    deltaChips: a.optInt64("delta_chips") ?? 0,
                    reason: a.optString("reason") ?? "",
                    createdAtMs: a.optInt64("created_at_ms") ?? 0
                )
            }
        }
    }

    public func setClubBookReconciled(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64?,
        userId: Int64,
        reconciled: Bool,
        note: String = ""
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var fields: [(String, MiniJsonValue)] = [
                ("user_id", .int(userId)),
                ("reconciled", .bool(reconciled)),
                ("note", .string(note)),
            ]
            if let pid = periodId {
                fields.append(("period_id", .int(pid)))
            }
            let payload = MiniJson.stringifyObject(fields)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/book/reconcile",
                method: "PUT",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func updateMemberChipLimit(
        serverUrl: String,
        token: String,
        clubId: Int64,
        userId: Int64,
        limitScope: String = "PerTable",
        autoApproveLimit: Int64?,
        maxPeriodDeficit: Int64?
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let fields: [(String, MiniJsonValue)] = [
                ("limit_scope", .string(limitScope)),
                ("auto_approve_limit", autoApproveLimit.map { .int($0) } ?? .null),
                ("max_period_deficit", maxPeriodDeficit.map { .int($0) } ?? .null),
            ]
            let payload = MiniJson.stringifyObject(fields)
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/members/\(userId)/chip-limit",
                method: "PUT",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func getClubBankroll(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<ClubBankrollResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/bankroll",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let members = obj.optObjList("members").map { m in
                ClubBankrollMemberRow(
                    userId: m.optInt64("user_id") ?? 0,
                    displayName: m.optString("display_name") ?? "Player",
                    balanceChips: m.optInt64("balance_chips") ?? 0,
                    updatedAtMs: m.optInt64("updated_at_ms") ?? 0
                )
            }
            let txns = obj.optObjList("recent_txns").map { t in
                ClubBankrollTxnItem(
                    txnId: t.optInt64("txn_id") ?? 0,
                    userId: t.optInt64("user_id") ?? 0,
                    displayName: t.optString("display_name") ?? "Player",
                    actorUserId: t.optInt64("actor_user_id") ?? 0,
                    actorDisplayName: t.optString("actor_display_name") ?? "Manager",
                    txnKind: t.optString("txn_kind") ?? "issue",
                    deltaChips: t.optInt64("delta_chips") ?? 0,
                    balanceAfter: t.optInt64("balance_after") ?? 0,
                    tableId: t.optInt64("table_id"),
                    reason: t.optString("reason") ?? "",
                    createdAtMs: t.optInt64("created_at_ms") ?? 0
                )
            }
            return ClubBankrollResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                clubBankrollEnabled: obj.optBool("club_bankroll_enabled", default: false),
                myBalanceChips: obj.optInt64("my_balance_chips") ?? 0,
                totalIssuedChips: obj.optInt64("total_issued_chips"),
                canManageBankroll: obj.optBool("can_manage_bankroll", default: false),
                members: members,
                recentTxns: txns
            )
        }
    }

    public func issueClubBankroll(
        serverUrl: String,
        token: String,
        clubId: Int64,
        userId: Int64,
        deltaChips: Int64,
        reason: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("user_id", .int(userId)),
                ("delta_chips", .int(deltaChips)),
                ("reason", .string(reason)),
            ])
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/bankroll/issue",
                method: "POST",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func transferClubBankroll(
        serverUrl: String,
        token: String,
        clubId: Int64,
        fromUserId: Int64,
        toUserId: Int64,
        chips: Int64,
        reason: String,
        applyToClubBook: Bool = false
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("from_user_id", .int(fromUserId)),
                ("to_user_id", .int(toUserId)),
                ("chips", .int(chips)),
                ("reason", .string(reason)),
                ("apply_to_club_book", .bool(applyToClubBook)),
            ])
            _ = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/bankroll/transfer",
                method: "POST",
                token: token,
                jsonBody: payload
            )
        }
    }

    public func getClubLeaderboard(
        serverUrl: String,
        token: String,
        clubId: Int64,
        window: ClubLeaderboardWindow
    ) async -> Result<ClubLeaderboardResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/leaderboard?window=\(window.rawValue)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            func parseEntry(_ raw: [String: MiniJsonValue]) -> ClubLeaderboardEntry {
                ClubLeaderboardEntry(
                    rank: raw.optInt("rank") ?? 0,
                    userId: raw.optInt64("user_id") ?? 0,
                    displayName: raw.optString("display_name") ?? "Player",
                    avatarId: raw.optString("avatar_id").flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 },
                    role: raw.optString("role") ?? "Member",
                    netDelta: raw.optInt64("net_delta") ?? 0,
                    chipsIn: raw.optInt64("chips_in") ?? 0,
                    chipsOut: raw.optInt64("chips_out") ?? 0,
                    handsPlayed: raw.optInt64("hands_played") ?? 0,
                    sessionsCount: raw.optInt64("sessions_count") ?? 0,
                    bestSessionDelta: raw.optInt64("best_session_delta") ?? 0
                )
            }
            let entries = obj.optObjList("entries").map(parseEntry)
            let heroEntry: ClubLeaderboardEntry? = {
                if case let .object(h)? = obj["hero_entry"] {
                    return parseEntry(h)
                }
                return nil
            }()
            let resolvedWindow = ClubLeaderboardWindow(rawValue: obj.optString("window") ?? "") ?? window
            return ClubLeaderboardResponse(
                clubId: obj.optInt64("club_id") ?? clubId,
                window: resolvedWindow,
                totalPlayers: obj.optInt("total_players") ?? entries.count,
                totalHands: obj.optInt64("total_hands") ?? 0,
                heroEntry: heroEntry,
                entries: entries
            )
        }
    }

    public func listClubCycleTables(
        serverUrl: String,
        token: String,
        clubId: Int64,
        periodId: Int64? = nil
    ) async -> Result<[ClubCycleTableItem], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = periodId.map { "?period_id=\($0)" } ?? ""
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/ledger/tables\(suffix)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return try obj.optObjList("tables").map { t in
                let tableId = try t.reqInt64("table_id")
                return ClubCycleTableItem(
                    tableId: tableId,
                    tableName: t.optString("table_name") ?? "Poker Table",
                    status: t.optString("status") ?? "Terminated",
                    playerCount: t.optInt("player_count") ?? 0,
                    sessionCount: t.optInt("session_count") ?? 0,
                    totalBuyIn: t.optInt64("total_buy_in") ?? 0,
                    totalCashOut: t.optInt64("total_cash_out") ?? 0,
                    lastActivityMs: t.optInt64("last_activity_ms") ?? 0
                )
            }
        }
    }

    // MARK: - Tables & Gameplay REST Actions

    public func createStandaloneTable(
        baseUrl: String,
        authJwt: String,
        params: CreateTableParams
    ) async -> Result<CreatedTable, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let trimmedName = params.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
            let effectiveTimebankMs = params.actionClockMs == nil ? 0 : min(120_000, max(0, params.timebankInitialMs))
            let effectiveMaxChips = effectiveTimebankMs > 0 ? min(10, max(0, params.timebankMaxChips)) : 0
            var pairs: [(String, MiniJsonValue)] = [
                ("table_name", .string(trimmedName.isEmpty ? "Private Table" : trimmedName)),
                ("variant", .string(params.variant.rawValue)),
                ("max_seats", .int(Int64(params.maxSeats))),
                ("small_blind", .int(params.smallBlind)),
                ("big_blind", .int(params.bigBlind)),
                ("min_buyin", .int(params.minBuyin)),
                ("max_buyin", .int(params.maxBuyin)),
                ("timebank_initial_ms", .int(effectiveTimebankMs)),
                ("timebank_max_chips", .int(Int64(effectiveMaxChips))),
                ("timebank_replenish_hands", .int(Int64(max(1, params.timebankReplenishHands)))),
                ("disconnect_grace_ms", .int(params.disconnectGraceMs)),
                ("allow_run_it_twice", .bool(params.allowRunItTwice)),
                ("allow_rabbit_hunt", .bool(params.allowRabbitHunt)),
                ("allow_utg_straddle", .bool(params.allowUtgStraddle)),
                ("allow_mississippi_straddle", .bool(params.allowMississippiStraddle)),
                ("require_buyin_approval", .bool(params.requireBuyinApproval)),
            ]
            if let actionClockMs = params.actionClockMs {
                pairs.append(("action_clock_ms", .int(actionClockMs)))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/standalone",
                method: "POST",
                token: authJwt,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            let obj = try parseObjectResponse(data)
            return CreatedTable(
                tableId: try obj.reqInt64("table_id"),
                roomCode: obj.optString("room_code") ?? ""
            )
        }
    }

    public func createClubTable(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tableName: String,
        variant: GameVariant = .nlh,
        maxSeats: Int = 6,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        minBuyin: Int64 = 400,
        maxBuyin: Int64 = 2000,
        actionClockMs: Int64? = 20_000,
        timebankInitialMs: Int64 = 30_000,
        timebankMaxChips: Int = 3,
        timebankReplenishHands: Int = 10,
        disconnectGraceMs: Int64 = 30_000,
        allowRunItTwice: Bool = true,
        allowRabbitHunt: Bool = true,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        requireBuyinApproval: Bool = false,
        proTier: Bool = false
    ) async -> Result<CreatedClubTable, Error> {
        await createClubTable(
            serverUrl: serverUrl,
            token: token,
            clubId: clubId,
            tableName: tableName,
            variant: variant.label,
            maxSeats: maxSeats,
            smallBlind: smallBlind,
            bigBlind: bigBlind,
            minBuyin: minBuyin,
            maxBuyin: maxBuyin,
            actionClockMs: actionClockMs,
            timebankInitialMs: timebankInitialMs,
            timebankMaxChips: timebankMaxChips,
            timebankReplenishHands: timebankReplenishHands,
            disconnectGraceMs: disconnectGraceMs,
            allowRunItTwice: allowRunItTwice,
            allowRabbitHunt: allowRabbitHunt,
            allowUtgStraddle: allowUtgStraddle,
            allowMississippiStraddle: allowMississippiStraddle,
            requireBuyinApproval: requireBuyinApproval,
            proTier: proTier
        )
    }

    public func createClubTable(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tableName: String,
        variant: String,
        maxSeats: Int = 6,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        minBuyin: Int64 = 400,
        maxBuyin: Int64 = 2000,
        actionClockMs: Int64? = 20_000,
        timebankInitialMs: Int64 = 30_000,
        timebankMaxChips: Int = 3,
        timebankReplenishHands: Int = 10,
        disconnectGraceMs: Int64 = 30_000,
        allowRunItTwice: Bool = true,
        allowRabbitHunt: Bool = true,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        requireBuyinApproval: Bool = false,
        proTier: Bool = false,
        clubPoolBps: Int = 0,
        clubPoolCapChips: Int64 = 0,
        clubPoolNoFlopNoDrop: Bool = true,
        scheduleId: Int64? = nil
    ) async -> Result<CreatedClubTable, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let trimmedName = tableName.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedVariant = TableLaunchVariant.fromWire(variant).rawValue
            let effectiveTimebankMs = actionClockMs == nil ? 0 : min(120_000, max(0, timebankInitialMs))
            let effectiveMaxChips = effectiveTimebankMs > 0 ? min(10, max(0, timebankMaxChips)) : 0
            var pairs: [(String, MiniJsonValue)] = [
                ("club_id", .int(clubId)),
                ("table_name", .string(trimmedName.isEmpty ? "Club Table" : trimmedName)),
                ("variant", .string(normalizedVariant)),
                ("max_seats", .int(Int64(maxSeats))),
                ("small_blind", .int(smallBlind)),
                ("big_blind", .int(bigBlind)),
                ("min_buyin", .int(minBuyin)),
                ("max_buyin", .int(maxBuyin)),
                ("timebank_initial_ms", .int(effectiveTimebankMs)),
                ("timebank_max_chips", .int(Int64(effectiveMaxChips))),
                ("timebank_replenish_hands", .int(Int64(max(1, timebankReplenishHands)))),
                ("disconnect_grace_ms", .int(disconnectGraceMs)),
                ("allow_run_it_twice", .bool(allowRunItTwice)),
                ("allow_rabbit_hunt", .bool(allowRabbitHunt)),
                ("allow_utg_straddle", .bool(allowUtgStraddle)),
                ("allow_mississippi_straddle", .bool(allowMississippiStraddle)),
                ("require_buyin_approval", .bool(requireBuyinApproval)),
                ("pro_tier", .bool(proTier)),
                ("club_pool_bps", .int(Int64(max(0, min(1000, clubPoolBps))))),
                ("club_pool_cap_chips", .int(max(0, clubPoolCapChips))),
                ("club_pool_no_flop_no_drop", .bool(clubPoolNoFlopNoDrop)),
            ]
            if let actionClockMs {
                pairs.append(("action_clock_ms", .int(actionClockMs)))
            }
            if let scheduleId, scheduleId > 0 {
                pairs.append(("schedule_id", .int(scheduleId)))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/club",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            let obj = try parseObjectResponse(data)
            return CreatedClubTable(
                tableId: try obj.reqInt64("table_id"),
                clubId: obj.optInt64("club_id") ?? clubId
            )
        }
    }

    public func listActiveTables(baseUrl: String, authJwt: String) async -> Result<[ActiveTableView], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(urlString: "\(root)/v1/tables/active", method: "GET", token: authJwt)
            let obj = try parseObjectResponse(data)
            return try obj.optObjList("tables").map { t in
                ActiveTableView(
                    tableId: try t.reqInt64("table_id"),
                    roomCode: t.optString("room_code"),
                    tableName: t.optString("table_name") ?? "Table",
                    variant: t.optString("variant") ?? "Nlh",
                    smallBlind: t.optInt64("small_blind") ?? 10,
                    bigBlind: t.optInt64("big_blind") ?? 20,
                    minBuyin: t.optInt64("min_buyin") ?? 400,
                    maxBuyin: t.optInt64("max_buyin") ?? 2000,
                    maxSeats: t.optInt("max_seats") ?? 6,
                    seatedPlayers: t.optInt("seated_players") ?? 0,
                    clubId: t.optInt64("club_id"),
                    clubName: t.optString("club_name"),
                    canTerminate: t.optBool("can_terminate", default: false),
                    terminating: t.optBool("terminating", default: false),
                    isHeroSeated: t.optBool("is_hero_seated", default: false),
                    isHeroTurn: t.optBool("is_hero_turn", default: false),
                    isQuickSeat: t.optBool("is_quick_seat", default: false),
                    tournamentId: t.optInt64("tournament_id"),
                    tournamentName: t.optString("tournament_name"),
                    launchedByUserId: t.optInt64("launched_by_user_id") ?? 0,
                    launchedByName: t.optString("launched_by_name").flatMap { raw in
                        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? nil : formatPlayerDisplayName(trimmed)
                    }
                )
            }
        }
    }

    public func listTerminatedTables(baseUrl: String, authJwt: String) async -> Result<[TerminatedTableView], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(urlString: "\(root)/v1/tables/terminated", method: "GET", token: authJwt)
            let obj = try parseObjectResponse(data)
            return try obj.optObjList("tables").map { t in
                TerminatedTableView(
                    tableId: try t.reqInt64("table_id"),
                    tableName: t.optString("table_name") ?? "Poker Table",
                    clubId: t.optInt64("club_id"),
                    clubName: t.optString("club_name"),
                    roomCode: t.optString("room_code"),
                    variant: t.optString("variant") ?? "Nlh",
                    smallBlind: t.optInt64("small_blind") ?? 10,
                    bigBlind: t.optInt64("big_blind") ?? 20,
                    maxSeats: t.optInt("max_seats") ?? 6,
                    createdAtMs: t.optInt64("created_at_ms") ?? 0,
                    terminatedAtMs: t.optInt64("terminated_at_ms")
                )
            }
        }
    }

    public func getTableView(
        serverUrl: String,
        token: String,
        tableIdOrCode: String
    ) async -> Result<TableDetailView, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return TableDetailView(
                tableId: try obj.reqInt64("table_id"),
                clubId: obj.optInt64("club_id"),
                ownerId: obj.optInt64("owner_id") ?? 0,
                roomCode: obj.optString("room_code"),
                tableName: obj.optString("table_name") ?? "Table",
                variant: obj.optString("variant") ?? "Nlh",
                maxSeats: obj.optInt("max_seats") ?? 6,
                smallBlind: obj.optInt64("small_blind") ?? 10,
                bigBlind: obj.optInt64("big_blind") ?? 20,
                minBuyin: obj.optInt64("min_buyin") ?? 400,
                maxBuyin: obj.optInt64("max_buyin") ?? 2000,
                phase: obj.optString("phase") ?? "Waiting",
                handId: obj.optInt64("hand_id"),
                street: obj.optString("street") ?? "Waiting",
                potTotal: obj.optInt64("pot_total") ?? 0,
                seatedPlayers: obj.optInt("seated_players") ?? 0,
                canTerminate: obj.optBool("can_terminate", default: false),
                canManageFloor: obj["can_manage_floor"]?.boolValue,
                canManageCoHosts: obj.optBool("can_manage_co_hosts", default: false),
                coHostUserIds: obj.optIntList("co_host_user_ids").map { Int64($0) },
                launchedByUserId: obj.optInt64("launched_by_user_id") ?? 0,
                launchedByName: obj.optString("launched_by_name").flatMap { raw in
                    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : formatPlayerDisplayName(trimmed)
                },
                clubManagerUserIds: obj.optIntList("club_manager_user_ids").map { Int64($0) },
                isQuickSeat: obj.optBool("is_quick_seat", default: false),
                tournamentId: obj.optInt64("tournament_id"),
                tournamentName: obj.optString("tournament_name"),
                isTournamentMode: obj.optBool("is_tournament_mode", default: false)
            )
        }
    }

    public func addTableCoHost(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        userId: Int64
    ) async -> Result<[Int64], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([("user_id", .int(userId))])
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/co-hosts",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return obj.optIntList("co_host_user_ids").map { Int64($0) }
        }
    }

    public func removeTableCoHost(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        userId: Int64
    ) async -> Result<[Int64], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/co-hosts/\(userId)",
                method: "DELETE",
                token: authJwt
            )
            let obj = try parseObjectResponse(data)
            return obj.optIntList("co_host_user_ids").map { Int64($0) }
        }
    }

    public func launchQuickSeatTable(
        serverUrl: String,
        token: String,
        variant: String = "NLH",
        maxSeats: Int = 9
    ) async -> Result<LaunchQuickSeatResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let body: [(String, MiniJsonValue)] = [
                ("variant", .string(variant)),
                ("max_seats", .int(Int64(maxSeats))),
            ]
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/quick-seat",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(body)
            )
            let obj = try parseObjectResponse(data)
            return LaunchQuickSeatResult(
                tableId: try obj.reqInt64("table_id"),
                tableName: obj.optString("table_name") ?? "Quick Seat",
                isQuickSeat: obj.optBool("is_quick_seat", default: true)
            )
        }
    }

    public func terminateTable(
        serverUrl: String,
        token: String,
        tableIdOrCode: String
    ) async -> Result<TerminateTableResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))",
                method: "DELETE",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return TerminateTableResponse(
                tableId: obj.optInt64("table_id") ?? 0,
                terminated: obj.optBool("terminated", default: false),
                status: obj.optString("status") ?? "terminated"
            )
        }
    }

    public func updateTableRules(
        serverUrl: String,
        token: String,
        tableIdOrCode: String,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        ante: Int64,
        minBuyin: Int64,
        maxBuyin: Int64,
        allowUtgStraddle: Bool,
        allowMississippiStraddle: Bool,
        requireBuyinApproval: Bool
    ) async -> Result<String, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let body: [String: Any] = [
                "variant": variant,
                "small_blind": smallBlind,
                "big_blind": bigBlind,
                "ante": ante,
                "min_buyin": minBuyin,
                "max_buyin": maxBuyin,
                "allow_utg_straddle": allowUtgStraddle,
                "allow_mississippi_straddle": allowMississippiStraddle,
                "require_buyin_approval": requireBuyinApproval,
            ]
            let payload = String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/rules",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return obj.optString("message") ?? "Game settings updated."
        }
    }

    public func getTableLedger(
        serverUrl: String,
        token: String,
        tableIdOrCode: String
    ) async -> Result<TableLedgerResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/ledger",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let rows = try obj.optObjList("rows").map { r in
                let uid = try r.reqInt64("user_id")
                return TableLedgerPlayerRow(
                    userId: uid,
                    displayName: formatPlayerDisplayName(r.optString("display_name") ?? "Player"),
                    chipsIn: r.optInt64("chips_in") ?? 0,
                    chipsOut: r.optInt64("chips_out") ?? 0,
                    netDelta: r.optInt64("net_delta") ?? 0,
                    handsPlayed: r.optInt("hands_played") ?? 0,
                    sessionsCount: r.optInt("sessions_count") ?? 1,
                    isSeated: r.optBool("is_seated", default: false)
                )
            }
            return TableLedgerResponse(
                tableId: try obj.reqInt64("table_id"),
                tableName: obj.optString("table_name") ?? "Poker Table",
                clubId: obj.optInt64("club_id"),
                clubName: obj.optString("club_name"),
                roomCode: obj.optString("room_code"),
                status: obj.optString("status") ?? "Running",
                variant: obj.optString("variant") ?? "Nlh",
                smallBlind: obj.optInt64("small_blind") ?? 10,
                bigBlind: obj.optInt64("big_blind") ?? 20,
                createdAtMs: obj.optInt64("created_at_ms") ?? 0,
                terminatedAtMs: obj.optInt64("terminated_at_ms"),
                totalBuyIn: obj.optInt64("total_buy_in") ?? 0,
                totalChipsOut: obj.optInt64("total_chips_out") ?? 0,
                netCheck: obj.optInt64("net_check") ?? 0,
                totalClubPoolChips: obj.optInt64("total_club_pool_chips"),
                showSummaryTotals: obj.optBool("show_summary_totals", default: true),
                ownerId: obj.optInt64("owner_id"),
                isTournamentMode: obj.optBool("is_tournament_mode", default: false) || obj.optInt64("tournament_id") != nil,
                isQuickSeat: obj.optBool("is_quick_seat", default: false),
                rows: rows
            )
        }
    }

    public func getTableAwards(
        serverUrl: String,
        token: String,
        tableIdOrCode: String
    ) async -> Result<TableAwardsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/awards",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let awards = obj.optObjList("awards").map { item in
                TableAwardItem(
                    key: item.optString("key") ?? "",
                    title: item.optString("title") ?? "",
                    subtitle: item.optString("subtitle") ?? "",
                    winnerUserId: item.optInt64("winner_user_id") ?? 0,
                    winnerName: formatPlayerDisplayName(item.optString("winner_name") ?? "Player"),
                    statLabel: item.optString("stat_label") ?? ""
                )
            }
            return TableAwardsResponse(
                tableId: obj.optInt64("table_id") ?? 0,
                tableName: obj.optString("table_name") ?? "Poker Table",
                totalHands: obj.optInt64("total_hands") ?? 0,
                awards: awards,
                shareUrl: obj.optString("share_url") ?? "https://acekicker.app"
            )
        }
    }

    public func rematchTable(
        serverUrl: String,
        token: String,
        tableIdOrCode: String
    ) async -> Result<RematchTableResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/rematch",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
            let obj = try parseObjectResponse(data)
            return RematchTableResponse(
                tableId: try obj.reqInt64("table_id"),
                roomCode: obj.optString("room_code"),
                tableName: obj.optString("table_name") ?? "Poker Table",
                invitedCount: obj.optInt("invited_count") ?? 0
            )
        }
    }

    public func seatPlayer(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        seat: Int,
        buyin: Int64,
        displayName: String
    ) async -> Result<SeatResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("seat", .int(Int64(seat))),
                ("buyin", .int(buyin)),
                ("display_name", .string(formatPlayerDisplayName(displayName))),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/seat",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return SeatResult(
                tableId: obj.optInt64("table_id") ?? 0,
                seat: obj.optInt("seat") ?? seat,
                stack: obj.optInt64("stack") ?? 0,
                pendingApproval: obj.optBool("pending_approval", default: false),
                requestId: obj.optInt64("request_id")
            )
        }
    }

    public func standUp(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/stand",
                method: "POST",
                token: authJwt,
                jsonBody: "{}"
            )
        }
    }

    public func topUpAtTable(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        amount: Int64,
        grantId: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) async -> Result<TopUpResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([
                ("amount", .int(amount)),
                ("grant_id", .int(grantId)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/topup",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return TopUpResult(
                tableId: obj.optInt64("table_id") ?? 0,
                amount: obj.optInt64("amount") ?? amount,
                pending: obj.optBool("pending", default: false),
                stack: obj.optInt64("stack") ?? 0,
                pendingTopup: obj.optInt64("pending_topup") ?? 0,
                pendingApproval: obj.optBool("pending_approval", default: false),
                requestId: obj.optInt64("request_id")
            )
        }
    }

    public func listBuyinRequests(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String
    ) async -> Result<[BuyinRequestItem], Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/buyin-requests",
                method: "GET",
                token: authJwt
            )
            let obj = try parseObjectResponse(data)
            return try obj.optObjList("requests").map { r in
                BuyinRequestItem(
                    requestId: try r.reqInt64("request_id"),
                    kind: r.optString("kind") ?? "buy_in",
                    userId: r.optInt64("user_id") ?? 0,
                    displayName: formatPlayerDisplayName(r.optString("display_name") ?? "Player"),
                    seat: r.optInt("seat") ?? 0,
                    amount: r.optInt64("amount") ?? 0,
                    createdAtMs: r.optInt64("created_at_ms") ?? 0
                )
            }
        }
    }

    public func decideBuyinRequest(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        requestId: Int64,
        approve: Bool
    ) async -> Result<BuyinDecisionResult, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([("approve", .bool(approve))])
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/buyin-requests/\(requestId)/decision",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            return BuyinDecisionResult(
                requestId: obj.optInt64("request_id") ?? requestId,
                approved: obj.optBool("approved", default: approve),
                kind: obj.optString("kind") ?? "buy_in",
                userId: obj.optInt64("user_id") ?? 0,
                amount: obj.optInt64("amount") ?? 0
            )
        }
    }

    public func setSitOut(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String,
        sittingOut: Bool
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            let payload = MiniJson.stringifyObject([("sitting_out", .bool(sittingOut))])
            _ = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/sit-out",
                method: "POST",
                token: authJwt,
                jsonBody: payload
            )
        }
    }

    public func startHand(
        baseUrl: String,
        authJwt: String,
        tableIdOrCode: String
    ) async -> Result<Void, Error> {
        await catchResult {
            let root = try resolveBaseUrl(baseUrl)
            _ = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/start-hand",
                method: "POST",
                token: authJwt,
                jsonBody: "{}"
            )
        }
    }

    // MARK: - Hand History & Replay

    public func listTableHands(
        serverUrl: String,
        token: String,
        tableIdOrCode: String,
        cursor: Int64? = nil
    ) async -> Result<[HandHistorySummary], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let suffix = cursor.map { "?cursor=\($0)" } ?? ""
            let data = try await performRequest(
                urlString: "\(root)/v1/tables/\(encodeSegment(tableIdOrCode))/hands\(suffix)",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let tableCreatedAtMs = obj.optInt64("table_created_at_ms")
            let tableTerminatedAtMs = obj.optInt64("table_terminated_at_ms")
            let fallbackTableId = obj.optInt64("table_id") ?? 0
            return try obj.optObjList("hands").map { h in
                try Self.parseHandHistorySummary(
                    h,
                    tableCreatedAtMs: tableCreatedAtMs,
                    tableTerminatedAtMs: tableTerminatedAtMs,
                    fallbackTableId: fallbackTableId
                )
            }
        }
    }

    public func listBookmarkedHands(
        serverUrl: String,
        token: String
    ) async -> Result<BookmarkedHandsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/bookmarks",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let hands = try obj.optObjList("hands").map { h in
                try Self.parseHandHistorySummary(h)
            }
            let limit = max(1, obj.optInt("limit") ?? 50)
            return BookmarkedHandsResponse(hands: hands, limit: limit)
        }
    }

    public func bookmarkHand(
        serverUrl: String,
        token: String,
        handId: Int64
    ) async -> Result<Bool, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/\(handId)/bookmark",
                method: "POST",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return obj.optBool("bookmarked", default: true)
        }
    }

    public func unbookmarkHand(
        serverUrl: String,
        token: String,
        handId: Int64
    ) async -> Result<Bool, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/\(handId)/bookmark",
                method: "DELETE",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return obj.optBool("bookmarked", default: false)
        }
    }

    private static func parseHandHistorySummary(
        _ h: [String: MiniJsonValue],
        tableCreatedAtMs: Int64? = nil,
        tableTerminatedAtMs: Int64? = nil,
        fallbackTableId: Int64 = 0
    ) throws -> HandHistorySummary {
        HandHistorySummary(
            handId: try h.reqInt64("hand_id"),
            handNumber: h.optInt64("hand_number") ?? 0,
            timestampMs: h.optInt64("timestamp_ms") ?? 0,
            totalPot: h.optInt64("total_pot") ?? 0,
            viewerNetDelta: h.optInt64("viewer_net_delta"),
            wentToShowdown: h.optBool("went_to_showdown", default: false),
            hasRabbitHunt: h.optBool("has_rabbit_hunt", default: false),
            bookmarked: h.optBool("bookmarked", default: false),
            variant: h.optString("variant") ?? "",
            smallBlind: h.optInt64("small_blind") ?? 0,
            bigBlind: h.optInt64("big_blind") ?? 0,
            winnerNames: h.optStringList("winner_names").map { formatPlayerDisplayName($0) },
            winningHand: h.optString("winning_hand") ?? "",
            boardA: h.optIntList("board_a"),
            viewerHoleCards: h.optNullableIntList("viewer_hole_cards"),
            tableCreatedAtMs: h.optInt64("table_created_at_ms") ?? tableCreatedAtMs,
            tableTerminatedAtMs: h.optInt64("table_terminated_at_ms") ?? tableTerminatedAtMs,
            tableId: h.optInt64("table_id") ?? fallbackTableId,
            clubId: h.optInt64("club_id"),
            tableName: h.optString("table_name") ?? "",
            clubName: h.optString("club_name") ?? ""
        )
    }

    public func getHandReplay(
        serverUrl: String,
        token: String,
        handId: Int64
    ) async -> Result<HandReplayView, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/\(handId)/replay",
                method: "GET",
                token: token
            )
            return try Self.parseHandReplayView(try parseObjectResponse(data))
        }
    }

    public func getSharedHandReplay(
        serverUrl: String,
        slug: String
    ) async -> Result<HandReplayView, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/shared/\(encodeSegment(slug))/replay",
                method: "GET",
                token: nil
            )
            return try Self.parseHandReplayView(try parseObjectResponse(data))
        }
    }

    private static func parseHandReplayView(_ obj: [String: MiniJsonValue]) throws -> HandReplayView {
        let participants = obj.optObjList("participants").map { p in
            ReplayParticipant(
                seat: p.optInt("seat") ?? 0,
                userId: p.optInt64("user_id"),
                displayName: formatPlayerDisplayName(p.optString("display_name") ?? "Player"),
                avatarId: p.optString("avatar_id"),
                startingStack: p.optInt64("starting_stack") ?? 0,
                endingStack: p.optInt64("ending_stack") ?? 0,
                netDelta: p.optInt64("net_delta") ?? 0,
                holeCards: p.optNullableIntList("hole_cards"),
                revealedMask: p.optInt("revealed_mask") ?? 0
            )
        }
        let timeline = obj.optObjList("timeline").map { ev in
            ReplayTimelineEvent(
                street: ev.optString("street") ?? "Preflop",
                kind: ev.optString("kind") ?? "",
                seat: ev.optInt("seat"),
                amount: ev.optInt64("amount") ?? 0,
                boardIndex: ev.optInt("board_index") ?? 0,
                cards: ev.optIntList("cards"),
                category: ev.optString("category"),
                label: ev.optString("label") ?? ""
            )
        }
        return HandReplayView(
            handId: try obj.reqInt64("hand_id"),
            tableId: obj.optInt64("table_id") ?? 0,
            variant: obj.optString("variant") ?? "Nlh",
            smallBlind: obj.optInt64("small_blind") ?? 0,
            bigBlind: obj.optInt64("big_blind") ?? 0,
            dealerSeat: obj.optInt("dealer_seat") ?? 0,
            totalPot: obj.optInt64("total_pot") ?? 0,
            winnerNames: obj.optStringList("winner_names").map(formatPlayerDisplayName),
            boardAWinnerNames: obj.optStringList("board_a_winner_names").map(formatPlayerDisplayName),
            boardBWinnerNames: obj.optStringList("board_b_winner_names").map(formatPlayerDisplayName),
            winningHand: obj.optString("winning_hand") ?? "",
            winningCards: obj.optIntList("winning_cards"),
            winningHandB: obj.optString("winning_hand_b"),
            winningCardsB: obj.optIntList("winning_cards_b"),
            boardA: obj.optIntList("board_a"),
            boardB: obj.optNullableIntListOrNull("board_b"),
            rabbitHuntCards: obj.optIntList("rabbit_hunt_cards"),
            participants: participants,
            timeline: timeline,
            anonymized: obj.optBool("anonymized", default: false),
            textSummary: obj.optString("text_summary") ?? "",
            fairness: obj["fairness"]?.objectValue.flatMap { fObj in
                guard
                    let hash = fObj.optString("hash")?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !hash.isEmpty,
                    let salt = fObj.optString("salt")?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !salt.isEmpty
                else {
                    return nil
                }
                return HandFairnessProof(
                    hash: hash,
                    runout: fObj.optStringList("runout"),
                    runoutCards: fObj.optIntList("runout_cards"),
                    salt: salt,
                    preimage: fObj.optString("preimage") ?? ""
                )
            },
            seedCeremony: obj["seed_ceremony"]?.objectValue.flatMap { scObj in
                guard
                    let serverSeed = scObj.optString("server_seed")?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !serverSeed.isEmpty,
                    let serverCommit = scObj.optString("server_commit")?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !serverCommit.isEmpty,
                    let finalSeed = scObj.optString("final_seed")?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !finalSeed.isEmpty
                else {
                    return nil
                }
                let contribs = scObj.optObjList("contributions").map { cObj in
                    SeedCeremonyContribution(
                        seat: cObj.optInt("seat") ?? 0,
                        playerId: cObj.optInt64("player_id"),
                        clientCommit: cObj.optString("client_commit") ?? "",
                        clientSecret: cObj.optString("client_secret")?.trimmingCharacters(in: .whitespacesAndNewlines),
                        verified: cObj.optBool("verified", default: false)
                    )
                }
                let serverVerified = scObj["verification"]?.objectValue.map { vObj in
                    vObj.optBool("verified", default: false)
                }
                return SeedCeremonyProof(
                    serverSeed: serverSeed,
                    serverCommit: serverCommit,
                    finalSeed: finalSeed,
                    contributions: contribs,
                    serverVerified: serverVerified
                )
            },
            bookmarked: obj.optBool("bookmarked", default: false)
        )
    }

    public func shareHand(
        serverUrl: String,
        token: String,
        handId: Int64,
        anonymizeNames: Bool = false,
        showSharerHoleCards: Bool = true
    ) async -> Result<ShareLinkResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let payload = MiniJson.stringifyObject([
                ("anonymize_names", .bool(anonymizeNames)),
                ("show_sharer_hole_cards", .bool(showSharerHoleCards)),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/hands/\(handId)/share",
                method: "POST",
                token: token,
                jsonBody: payload
            )
            let obj = try parseObjectResponse(data)
            let slug = try obj.reqString("slug")
            return ShareLinkResponse(
                slug: slug,
                path: obj.optString("path") ?? "/h/\(slug)"
            )
        }
    }

    // MARK: - Club Tournaments

    public func createTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        request: CreateTournamentRequest
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let cfg = request.config
            let cfgPairs: [(String, MiniJsonValue)] = [
                ("variant", .string(cfg.variantWireValue)),
                ("table_size", .int(Int64(cfg.tableSize))),
                ("min_players", .int(Int64(cfg.minPlayers))),
                ("max_players", .int(Int64(cfg.maxPlayers))),
                ("starting_stack", .int(cfg.startingStack)),
                ("buyin_chips", .int(cfg.buyinChips)),
                ("start_mode", .string(cfg.startMode.rawValue)),
                ("scheduled_start_ms", cfg.startMode == .scheduled ? (cfg.scheduledStartMs.map(MiniJsonValue.int) ?? .null) : .null),
                ("timezone", cfg.startMode == .scheduled ? (cfg.timezone.map(MiniJsonValue.string) ?? .null) : .null),
                ("entry_mode", .string(cfg.entryMode.rawValue)),
                ("max_reentries", .int(Int64(cfg.maxReentries))),
                ("late_reg_levels", .int(Int64(cfg.lateRegLevels))),
                ("rebuy_levels", .int(Int64(cfg.rebuyLevels))),
                ("rebuy_chips", .int(cfg.rebuyChips)),
                ("addon_chips", .int(cfg.addonChips)),
                ("addon_cost_chips", .int(cfg.addonCostChips)),
                ("bounty_mode", .string(cfg.bountyMode.rawValue)),
                ("bounty_chips", .int(cfg.bountyChips)),
                ("blind_speed", .string(cfg.blindSpeed.rawValue)),
                ("blind_levels", .array(cfg.blindLevels.map { $0.toJsonValue() })),
                ("payout_scheme", cfg.payoutScheme.toJsonValue()),
                ("action_clock_ms", .int(cfg.actionClockMs)),
                ("timebank_initial_ms", .int(cfg.timebankInitialMs)),
                ("timebank_max_chips", .int(Int64(cfg.timebankMaxChips))),
                ("require_approval", .bool(cfg.requireApproval)),
                ("allow_guest_link", .bool(cfg.allowGuestLink)),
                ("club_pool_entry_bps", .int(Int64(max(0, min(1000, cfg.clubPoolEntryBps ?? 0))))),
            ]
            let body = MiniJson.stringifyObject([
                ("name", .string(request.name.trimmingCharacters(in: .whitespacesAndNewlines))),
                ("config", .object(Dictionary(uniqueKeysWithValues: cfgPairs))),
            ])
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments",
                method: "POST",
                token: token,
                jsonBody: body
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func listClubTournaments(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<TournamentListResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return TournamentListResponse(
                tournaments: obj.optObjList("tournaments").compactMap(Self.parseTournamentSummary),
                upcoming: obj.optObjList("upcoming").compactMap(Self.parseTournamentSummary),
                live: obj.optObjList("live").compactMap(Self.parseTournamentSummary),
                completed: obj.optObjList("completed").compactMap(Self.parseTournamentSummary)
            )
        }
    }

    public func getTournamentLobby(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64,
        inviteCode: String? = nil
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let q: String
            if let code = inviteCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                let enc = code.uppercased().addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code.uppercased()
                q = "?invite_code=\(enc)"
            } else {
                q = ""
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)\(q)",
                method: "GET",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func resolveTournamentInvite(
        serverUrl: String,
        token: String,
        inviteCode: String
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let enc = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? inviteCode.uppercased()
            let data = try await performRequest(
                urlString: "\(root)/v1/tournaments/invite/\(enc)",
                method: "GET",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func getMyTournaments(
        serverUrl: String,
        token: String
    ) async -> Result<[MyTournamentItem], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/tournaments/mine",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            return obj.optObjList("tournaments").map { t in
                MyTournamentItem(
                    tournamentId: t.optInt64("tournament_id") ?? 0,
                    clubId: t.optInt64("club_id") ?? 0,
                    clubName: t.optString("club_name") ?? "Club",
                    clubMembershipStatus: t.optString("club_membership_status") ?? "none",
                    name: t.optString("name") ?? "Tournament",
                    inviteCode: t.optString("invite_code") ?? "",
                    status: TournamentStatus.fromWire(t.optString("status")),
                    myStatus: TournamentEntryStatus.fromWire(t.optString("my_status")),
                    tableId: t.optInt64("table_id"),
                    variant: t.optString("variant") ?? "Nlh",
                    playersRemaining: t.optInt("players_remaining") ?? 0,
                    totalEntries: t.optInt("total_entries") ?? 0,
                    scheduledStartMs: t.optInt64("scheduled_start_ms"),
                    timezone: t.optString("timezone")?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
                    updatedAtMs: t.optInt64("updated_at_ms") ?? 0,
                    endedAtMs: t.optInt64("ended_at_ms")
                )
            }
        }
    }

    public func joinClubFromTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64,
        nickname: String? = nil
    ) async -> Result<ClubSummary, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let body: String
            if let nick = nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty {
                body = MiniJson.stringify(.object(["nickname": .string(nick)]))
            } else {
                body = "{}"
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/join-club",
                method: "POST",
                token: token,
                jsonBody: body
            )
            let obj = try parseObjectResponse(data)
            return ClubSummary(
                clubId: try obj.reqInt64("club_id"),
                name: obj.optString("name") ?? "Club",
                ownerId: obj.optInt64("owner_id") ?? 0,
                role: obj.optString("role") ?? "Member",
                nickname: obj.optString("nickname") ?? "",
                status: obj.optString("status") ?? "Pending",
                allowMembersToHost: obj.optBool("allow_members_to_host", default: false),
                showLedgerToAll: obj.optBool("show_ledger_to_all", default: false)
            )
        }
    }

    public func registerForTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64,
        inviteCode: String? = nil
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let q: String
            if let code = inviteCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                let enc = code.uppercased().addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code.uppercased()
                q = "?invite_code=\(enc)"
            } else {
                q = ""
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/register\(q)",
                method: "POST",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func unregisterFromTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/register",
                method: "DELETE",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func reenterTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/reenter",
                method: "POST",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func rebuyTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/rebuy",
                method: "POST",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func addonTournament(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/addon",
                method: "POST",
                token: token
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func performTournamentDirectorAction(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64,
        action: TournamentDirectorAction,
        targetUserId: Int64? = nil,
        breakDurationSecs: Int64? = nil,
        message: String? = nil
    ) async -> Result<TournamentLobbyResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let pairs: [(String, MiniJsonValue)] = [
                ("action", .string(action.rawValue)),
                ("target_user_id", targetUserId.map(MiniJsonValue.int) ?? .null),
                ("break_duration_secs", breakDurationSecs.map(MiniJsonValue.int) ?? .null),
                ("message", message.map { .string($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? .null),
            ]
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/director",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            return try Self.parseTournamentLobby(try parseObjectResponse(data))
        }
    }

    public func getTournamentResults(
        serverUrl: String,
        token: String,
        clubId: Int64,
        tournamentId: Int64
    ) async -> Result<TournamentResultsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/tournaments/\(tournamentId)/results",
                method: "GET",
                token: token
            )
            let obj = try parseObjectResponse(data)
            let rankings = obj.optObjList("rankings").compactMap { r -> TournamentRankingItem? in
                guard let uid = r.optInt64("user_id") else { return nil }
                return TournamentRankingItem(
                    userId: uid,
                    displayName: formatPlayerDisplayName(r.optString("display_name") ?? "Player"),
                    status: TournamentEntryStatus.fromWire(r.optString("status")),
                    finishRank: r.optInt("finish_rank"),
                    payoutChips: r.optInt64("payout_chips") ?? 0,
                    bountiesWonChips: r.optInt64("bounties_won_chips") ?? 0,
                    currentBountyChips: r.optInt64("current_bounty_chips") ?? 0,
                    knockouts: r.optInt("knockouts") ?? 0,
                    entryCount: r.optInt("entry_count") ?? 1,
                    rebuyCount: r.optInt("rebuy_count") ?? 0,
                    addonTaken: r.optBool("addon_taken", default: false),
                    eliminatedBy: (r["eliminated_by"]?.arrayValue ?? []).compactMap { $0.int64Value },
                    eliminatedAtMs: r.optInt64("eliminated_at_ms")
                )
            }
            return TournamentResultsResponse(
                tournamentId: try obj.reqInt64("tournament_id"),
                clubId: obj.optInt64("club_id") ?? clubId,
                name: obj.optString("name") ?? "Tournament",
                status: TournamentStatus.fromWire(obj.optString("status")),
                prizePoolChips: obj.optInt64("prize_pool_chips") ?? 0,
                bountyPoolChips: obj.optInt64("bounty_pool_chips") ?? 0,
                totalPayoutsChips: obj.optInt64("total_payouts_chips") ?? 0,
                totalBountiesWonChips: obj.optInt64("total_bounties_won_chips") ?? 0,
                totalEntries: obj.optInt("total_entries") ?? 0,
                totalRebuys: obj.optInt("total_rebuys") ?? 0,
                totalAddons: obj.optInt("total_addons") ?? 0,
                payouts: (obj["payouts"]?.arrayValue ?? []).compactMap { $0.int64Value },
                rankings: rankings,
                startedAtMs: obj.optInt64("started_at_ms"),
                endedAtMs: obj.optInt64("ended_at_ms"),
                isDirector: obj.optBool("is_director", default: false),
                clubPoolChips: obj.optInt64("club_pool_chips"),
                clubPoolEntryBps: obj.optInt("club_pool_entry_bps"),
                totalBuyinCollected: obj.optInt64("total_buyin_collected")
            )
        }
    }

    private static func parseBlindLevel(_ obj: [String: MiniJsonValue]) -> BlindLevel {
        BlindLevel(
            level: obj.optInt("level") ?? 1,
            smallBlind: obj.optInt64("small_blind") ?? 0,
            bigBlind: obj.optInt64("big_blind") ?? 0,
            ante: obj.optInt64("ante") ?? 0,
            bigBlindAnte: obj.optBool("big_blind_ante", default: false),
            durationSecs: obj.optInt64("duration_secs") ?? 600,
            isBreak: obj.optBool("is_break", default: false)
        )
    }

    private static func parseTournamentSummary(_ obj: [String: MiniJsonValue]) -> TournamentSummary? {
        guard let id = obj.optInt64("id") else { return nil }
        return TournamentSummary(
            id: id,
            clubId: obj.optInt64("club_id") ?? 0,
            creatorUserId: obj.optInt64("creator_user_id") ?? 0,
            name: obj.optString("name") ?? "Tournament",
            status: TournamentStatus.fromWire(obj.optString("status")),
            variant: obj.optString("variant") ?? "Nlh",
            tableSize: obj.optInt("table_size") ?? 9,
            minPlayers: obj.optInt("min_players") ?? 2,
            maxPlayers: obj.optInt("max_players") ?? 9,
            buyinChips: obj.optInt64("buyin_chips") ?? 0,
            startingStack: obj.optInt64("starting_stack") ?? 10_000,
            startMode: TournamentStartMode.fromWire(obj.optString("start_mode")),
            scheduledStartMs: obj.optInt64("scheduled_start_ms"),
            timezone: obj.optString("timezone")?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            entryMode: TournamentEntryMode.fromWire(obj.optString("entry_mode")),
            bountyMode: TournamentBountyMode.fromWire(obj.optString("bounty_mode")),
            bountyChips: obj.optInt64("bounty_chips") ?? 0,
            blindSpeed: TournamentBlindSpeed.fromWire(obj.optString("blind_speed")),
            currentLevel: obj.optInt("current_level") ?? 1,
            smallBlind: obj.optInt64("small_blind") ?? 0,
            bigBlind: obj.optInt64("big_blind") ?? 0,
            ante: obj.optInt64("ante") ?? 0,
            bigBlindAnte: obj.optBool("big_blind_ante", default: false),
            levelRemainingMs: obj.optInt64("level_remaining_ms") ?? 0,
            lateRegClosed: obj.optBool("late_reg_closed", default: false),
            prizePoolChips: obj.optInt64("prize_pool_chips") ?? 0,
            bountyPoolChips: obj.optInt64("bounty_pool_chips") ?? 0,
            playersRemaining: obj.optInt("players_remaining") ?? 0,
            totalEntries: obj.optInt("total_entries") ?? 0,
            activeTables: obj.optInt("active_tables") ?? 0,
            createdAtMs: obj.optInt64("created_at_ms") ?? 0,
            startedAtMs: obj.optInt64("started_at_ms"),
            endedAtMs: obj.optInt64("ended_at_ms"),
            clubPoolChips: obj.optInt64("club_pool_chips"),
            clubPoolEntryBps: obj.optInt("club_pool_entry_bps")
        )
    }

    private static func parseTournamentLobby(_ obj: [String: MiniJsonValue]) throws -> TournamentLobbyResponse {
        let cfgObj = obj["config"]?.objectValue ?? [:]
        let cfg = TournamentConfig(
            variant: cfgObj.optString("variant") ?? "Nlh",
            tableSize: cfgObj.optInt("table_size") ?? 9,
            minPlayers: cfgObj.optInt("min_players") ?? 2,
            maxPlayers: cfgObj.optInt("max_players") ?? 9,
            startingStack: cfgObj.optInt64("starting_stack") ?? 10_000,
            buyinChips: cfgObj.optInt64("buyin_chips") ?? 0,
            startMode: TournamentStartMode.fromWire(cfgObj.optString("start_mode")),
            scheduledStartMs: cfgObj.optInt64("scheduled_start_ms"),
            timezone: cfgObj.optString("timezone")?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            entryMode: TournamentEntryMode.fromWire(cfgObj.optString("entry_mode")),
            maxReentries: cfgObj.optInt("max_reentries") ?? 0,
            lateRegLevels: cfgObj.optInt("late_reg_levels") ?? 0,
            rebuyLevels: cfgObj.optInt("rebuy_levels") ?? 0,
            rebuyChips: cfgObj.optInt64("rebuy_chips") ?? 0,
            addonChips: cfgObj.optInt64("addon_chips") ?? 0,
            addonCostChips: cfgObj.optInt64("addon_cost_chips") ?? 0,
            bountyMode: TournamentBountyMode.fromWire(cfgObj.optString("bounty_mode")),
            bountyChips: cfgObj.optInt64("bounty_chips") ?? 0,
            blindSpeed: TournamentBlindSpeed.fromWire(cfgObj.optString("blind_speed")),
            blindLevels: cfgObj.optObjList("blind_levels").map(parseBlindLevel),
            payoutScheme: TournamentPayoutScheme.fromJson(cfgObj["payout_scheme"]),
            actionClockMs: cfgObj.optInt64("action_clock_ms") ?? 20_000,
            timebankInitialMs: cfgObj.optInt64("timebank_initial_ms") ?? 15_000,
            timebankMaxChips: cfgObj.optInt("timebank_max_chips") ?? 3,
            requireApproval: cfgObj.optBool("require_approval", default: false),
            clubPoolEntryBps: cfgObj.optInt("club_pool_entry_bps"),
            allowGuestLink: cfgObj.optBool("allow_guest_link", default: true)
        )
        let curObj = obj["current_blinds"]?.objectValue ?? [:]
        let currentBlinds = CurrentBlindsSummary(
            level: curObj.optInt("level") ?? 1,
            smallBlind: curObj.optInt64("small_blind") ?? 0,
            bigBlind: curObj.optInt64("big_blind") ?? 0,
            ante: curObj.optInt64("ante") ?? 0,
            bigBlindAnte: curObj.optBool("big_blind_ante", default: false),
            isBreak: curObj.optBool("is_break", default: false)
        )
        let nextBlinds = obj["next_blinds"]?.objectValue.map { nObj in
            NextBlindsSummary(
                level: nObj.optInt("level") ?? (currentBlinds.level + 1),
                smallBlind: nObj.optInt64("small_blind") ?? 0,
                bigBlind: nObj.optInt64("big_blind") ?? 0,
                ante: nObj.optInt64("ante") ?? 0,
                bigBlindAnte: nObj.optBool("big_blind_ante", default: false)
            )
        }
        let standings = obj.optObjList("standings").compactMap { s -> TournamentEntryStanding? in
            guard let uid = s.optInt64("user_id") else { return nil }
            return TournamentEntryStanding(
                userId: uid,
                displayName: formatPlayerDisplayName(s.optString("display_name") ?? "Player"),
                status: TournamentEntryStatus.fromWire(s.optString("status")),
                entryCount: s.optInt("entry_count") ?? 1,
                rebuyCount: s.optInt("rebuy_count") ?? 0,
                addonTaken: s.optBool("addon_taken", default: false),
                tableId: s.optInt64("table_id"),
                seatIdx: s.optInt("seat_idx"),
                stackChips: s.optInt64("stack_chips") ?? 0,
                currentBountyChips: s.optInt64("current_bounty_chips") ?? 0,
                bountiesWonChips: s.optInt64("bounties_won_chips") ?? 0,
                knockouts: s.optInt("knockouts") ?? 0,
                finishRank: s.optInt("finish_rank"),
                payoutChips: s.optInt64("payout_chips") ?? 0,
                eliminatedBy: (s["eliminated_by"]?.arrayValue ?? []).compactMap { $0.int64Value },
                eliminatedAtMs: s.optInt64("eliminated_at_ms"),
                canReenter: s.optBool("can_reenter", default: false),
                clubMembershipStatus: s.optString("club_membership_status")
            )
        }
        let tables = obj.optObjList("tables").compactMap { t -> TournamentActiveTableSummary? in
            guard let tid = t.optInt64("table_id") else { return nil }
            let bObj = t["blinds"]?.objectValue ?? [:]
            return TournamentActiveTableSummary(
                tableId: tid,
                tableNumber: t.optInt("table_number") ?? 1,
                isFinalTable: t.optBool("is_final_table", default: false),
                status: TournamentTableStatus.fromWire(t.optString("status")),
                seatedCount: t.optInt("seated_count") ?? 0,
                handNumber: t.optInt64("hand_number") ?? 0,
                minStack: t.optInt64("min_stack") ?? 0,
                maxStack: t.optInt64("max_stack") ?? 0,
                avgStack: t.optInt64("avg_stack") ?? 0,
                smallBlind: bObj.optInt64("small_blind") ?? 0,
                bigBlind: bObj.optInt64("big_blind") ?? 0,
                ante: bObj.optInt64("ante") ?? 0,
                bigBlindAnte: bObj.optBool("big_blind_ante", default: false)
            )
        }
        let events = obj.optObjList("events").compactMap { ev -> TournamentEventItem? in
            guard let eid = ev.optInt64("id") else { return nil }
            let payloadStr = ev["payload"].map { MiniJson.stringify($0) } ?? "{}"
            return TournamentEventItem(
                id: eid,
                kind: ev.optString("kind") ?? "event",
                message: ev.optString("message") ?? "",
                payloadJson: payloadStr,
                actorUserId: ev.optInt64("actor_user_id"),
                createdAtMs: ev.optInt64("created_at_ms") ?? 0
            )
        }
        let myEntry = obj["my_entry"]?.objectValue.flatMap { m -> TournamentMyEntry? in
            guard let uid = m.optInt64("user_id") else { return nil }
            return TournamentMyEntry(
                userId: uid,
                displayName: formatPlayerDisplayName(m.optString("display_name") ?? "Player"),
                status: TournamentEntryStatus.fromWire(m.optString("status")),
                entryCount: m.optInt("entry_count") ?? 1,
                rebuyCount: m.optInt("rebuy_count") ?? 0,
                addonTaken: m.optBool("addon_taken", default: false),
                tableId: m.optInt64("table_id"),
                seatIdx: m.optInt("seat_idx"),
                stackChips: m.optInt64("stack_chips") ?? 0,
                currentBountyChips: m.optInt64("current_bounty_chips") ?? 0,
                bountiesWonChips: m.optInt64("bounties_won_chips") ?? 0,
                knockouts: m.optInt("knockouts") ?? 0,
                finishRank: m.optInt("finish_rank"),
                payoutChips: m.optInt64("payout_chips") ?? 0,
                canReenter: m.optBool("can_reenter", default: false)
            )
        }
        return TournamentLobbyResponse(
            id: try obj.reqInt64("id"),
            clubId: obj.optInt64("club_id") ?? 0,
            creatorUserId: obj.optInt64("creator_user_id") ?? 0,
            name: obj.optString("name") ?? "Tournament",
            status: TournamentStatus.fromWire(obj.optString("status")),
            config: cfg,
            blindLevels: obj.optObjList("blind_levels").map(parseBlindLevel),
            currentLevelIdx: obj.optInt("current_level_idx") ?? 0,
            levelRemainingMs: obj.optInt64("level_remaining_ms") ?? 0,
            currentBlinds: currentBlinds,
            nextBlinds: nextBlinds,
            lateRegClosed: obj.optBool("late_reg_closed", default: false),
            prizePoolChips: obj.optInt64("prize_pool_chips") ?? 0,
            bountyPoolChips: obj.optInt64("bounty_pool_chips") ?? 0,
            totalEntries: obj.optInt("total_entries") ?? 0,
            totalRebuys: obj.optInt("total_rebuys") ?? 0,
            totalAddons: obj.optInt("total_addons") ?? 0,
            playersRemaining: obj.optInt("players_remaining") ?? 0,
            avgStack: obj.optInt64("avg_stack") ?? 0,
            payouts: (obj["payouts"]?.arrayValue ?? []).compactMap { $0.int64Value },
            standings: standings,
            tables: tables,
            events: events,
            myEntry: myEntry,
            isDirector: obj.optBool("is_director", default: false),
            createdAtMs: obj.optInt64("created_at_ms") ?? 0,
            startedAtMs: obj.optInt64("started_at_ms"),
            endedAtMs: obj.optInt64("ended_at_ms"),
            updatedAtMs: obj.optInt64("updated_at_ms") ?? 0,
            clubPoolChips: obj.optInt64("club_pool_chips"),
            totalBuyinCollected: obj.optInt64("total_buyin_collected"),
            clubName: obj.optString("club_name"),
            clubMemberCount: obj.optInt("club_member_count"),
            inviteCode: obj.optString("invite_code"),
            inviteUrl: obj.optString("invite_url"),
            deepLink: obj.optString("deep_link"),
            allowGuestLink: obj.optBool("allow_guest_link", default: true),
            clubMembershipStatus: obj.optString("club_membership_status"),
            clubAutoApprove: obj.optBool("club_auto_approve", default: false)
        )
    }

    // MARK: - Player & Opponent Stats ("Table Intel & Smart HUD")

    public func getStatsEntitlement(
        serverUrl: String,
        token: String
    ) async -> Result<StatsEntitlement, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/entitlement",
                method: "GET",
                token: token
            )
            return try Self.parseStatsEntitlement(data)
        }
    }

    public func startStatsTrial(
        serverUrl: String,
        token: String
    ) async -> Result<StatsTrialActivationResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/trial",
                method: "POST",
                token: token,
                jsonBody: "{}"
            )
            return try Self.parseStatsTrialActivation(data)
        }
    }

    public func redeemStatsPass(
        serverUrl: String,
        token: String,
        passKind: String,
        idempotencyKey: String? = UUID().uuidString
    ) async -> Result<StatsRedeemPassResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("pass_kind", .string(passKind)),
            ]
            if let key = idempotencyKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                pairs.append(("idempotency_key", .string(key)))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/redeem-pass",
                method: "POST",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            return try Self.parseStatsRedeemPass(data)
        }
    }

    public func getMyStats(
        serverUrl: String,
        token: String,
        clubId: Int64? = nil,
        variant: String = "all",
        format: String = "all"
    ) async -> Result<MyStatsResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var query: [String] = []
            if let clubId, clubId > 0 {
                query.append("club_id=\(clubId)")
            }
            let normVar = variant.trimmingCharacters(in: .whitespacesAndNewlines)
            if !normVar.isEmpty {
                let enc = normVar.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? normVar
                query.append("variant=\(enc)")
            }
            let normFmt = format.trimmingCharacters(in: .whitespacesAndNewlines)
            if !normFmt.isEmpty {
                let enc = normFmt.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? normFmt
                query.append("format=\(enc)")
            }
            let suffix = query.isEmpty ? "" : "?\(query.joined(separator: "&"))"
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/me\(suffix)",
                method: "GET",
                token: token
            )
            return try Self.parseMyStatsResponse(data)
        }
    }

    public func getTableHud(
        serverUrl: String,
        token: String,
        tableId: Int64
    ) async -> Result<TableHudResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/table/\(tableId)/hud",
                method: "GET",
                token: token
            )
            return try Self.parseTableHudResponse(data)
        }
    }

    public func getPlayerIntel(
        serverUrl: String,
        token: String,
        targetUserId: Int64,
        clubId: Int64? = nil,
        variant: String = "all"
    ) async -> Result<OpponentIntelResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var query: [String] = []
            if let clubId, clubId > 0 {
                query.append("club_id=\(clubId)")
            }
            let normVar = variant.trimmingCharacters(in: .whitespacesAndNewlines)
            if !normVar.isEmpty {
                let enc = normVar.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? normVar
                query.append("variant=\(enc)")
            }
            let suffix = query.isEmpty ? "" : "?\(query.joined(separator: "&"))"
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/players/\(targetUserId)\(suffix)",
                method: "GET",
                token: token
            )
            return try Self.parseOpponentIntelResponse(data)
        }
    }

    public func savePlayerNote(
        serverUrl: String,
        token: String,
        targetUserId: Int64,
        colorTag: String,
        noteText: String? = nil
    ) async -> Result<UpsertPlayerNoteResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var pairs: [(String, MiniJsonValue)] = [
                ("color_tag", .string(colorTag)),
            ]
            if let noteText {
                pairs.append(("note_text", .string(noteText)))
            }
            let data = try await performRequest(
                urlString: "\(root)/v1/stats/notes/\(targetUserId)",
                method: "PUT",
                token: token,
                jsonBody: MiniJson.stringifyObject(pairs)
            )
            return try Self.parseUpsertPlayerNoteResponse(data)
        }
    }

    public static func parseStatsEntitlement(_ data: Data) throws -> StatsEntitlement {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        return parseStatsEntitlementObject(obj)
    }

    public static func parseStatsEntitlementObject(_ obj: [String: MiniJsonValue]) -> StatsEntitlement {
        let passes = obj.optObjList("credit_passes").map { p in
            StatsCreditPassOption(
                passKind: p.optString("pass_kind") ?? "",
                costCenti: p.optInt64("cost_centi") ?? 0,
                durationSecs: p.optInt64("duration_secs") ?? 0
            )
        }.filter { !$0.passKind.isEmpty }
        return StatsEntitlement(
            isPro: obj.optBool("is_pro", default: false),
            tier: obj.optString("tier") ?? "free",
            source: obj.optString("source") ?? "free",
            expiresAtSecs: obj.optInt64("expires_at_secs"),
            trialAvailable: obj.optBool("trial_available", default: false),
            trialUsed: obj.optBool("trial_used", default: false),
            trialActive: obj.optBool("trial_active", default: false),
            trialStartedAtSecs: obj.optInt64("trial_started_at_secs"),
            passExpiresAtSecs: obj.optInt64("pass_expires_at_secs"),
            subProvider: obj.optString("sub_provider"),
            subStatus: obj.optString("sub_status"),
            subExpiresAtSecs: obj.optInt64("sub_expires_at_secs"),
            creditPasses: passes,
            proMonthlySku: obj.optString("pro_monthly_sku") ?? "",
            proAnnualSku: obj.optString("pro_annual_sku") ?? "",
            complianceNotice: obj.optString("compliance_notice") ?? STATS_COMPLIANCE_DEFAULT_NOTICE
        )
    }

    public static func parseStatsTrialActivation(_ data: Data) throws -> StatsTrialActivationResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        return StatsTrialActivationResponse(
            activated: obj.optBool("activated", default: false),
            entitlement: parseStatsEntitlementObject(obj)
        )
    }

    public static func parseStatsRedeemPass(_ data: Data) throws -> StatsRedeemPassResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        let entObj = obj["entitlement"]?.objectValue ?? [:]
        return StatsRedeemPassResponse(
            passKind: obj.optString("pass_kind") ?? "",
            chargedCenti: obj.optInt64("charged_centi") ?? 0,
            balanceAfterCenti: obj.optInt64("balance_after_centi") ?? 0,
            idempotentReplay: obj.optBool("idempotent_replay", default: false),
            entitlement: parseStatsEntitlementObject(entObj)
        )
    }

    public static func parseUpsertPlayerNoteResponse(_ data: Data) throws -> UpsertPlayerNoteResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        return UpsertPlayerNoteResponse(
            ownerUserId: obj.optInt64("owner_user_id") ?? 0,
            targetUserId: obj.optInt64("target_user_id") ?? 0,
            colorTag: obj.optString("color_tag") ?? "none",
            noteText: obj.optString("note_text"),
            updatedAtMs: obj.optInt64("updated_at_ms") ?? 0,
            isPro: obj.optBool("is_pro", default: false)
        )
    }

    public static func parseMyStatsResponse(_ data: Data) throws -> MyStatsResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        let basicsObj = obj["basics"]?.objectValue
        let archObj = obj["archetype"]?.objectValue
        let careerObj = obj["tournament_career"]?.objectValue
        let advObj = obj["advanced"]?.objectValue
        let sizingObj = obj["sizing"]?.objectValue
        let splitObj = obj["profit_split"]?.objectValue

        let hasByPosition = obj["by_position"]?.arrayValue != nil
        let hasByStack = obj["by_stack"]?.arrayValue != nil
        let hasLeaks = obj["leaks"]?.arrayValue != nil
        let hasShowdowns = obj["showdowns"]?.arrayValue != nil

        return MyStatsResponse(
            userId: obj.optInt64("user_id") ?? 0,
            scopeKind: obj.optString("scope_kind") ?? "global_self",
            clubId: obj.optInt64("club_id"),
            variant: obj.optString("variant") ?? "all",
            format: obj.optString("format") ?? "all",
            isPro: obj.optBool("is_pro", default: false),
            proLocked: obj.optBool("pro_locked", default: true),
            handsDealt: obj.optInt64("hands_dealt") ?? 0,
            sampleConfidence: obj.optString("sample_confidence") ?? "low",
            basics: Self.parsePlayerBasics(basicsObj) ?? PlayerBasicStats(),
            archetype: Self.parseStatsArchetype(archObj) ?? StatsArchetype(key: "unknown", label: "Analyzing", summary: ""),
            tournamentCareer: Self.parseTournamentCareerSummary(careerObj),
            advanced: advObj.map(Self.parsePlayerAdvanced),
            byPosition: hasByPosition ? Self.parsePositionBreakdown(obj.optObjList("by_position")) : nil,
            byStack: hasByStack ? Self.parseStackBreakdown(obj.optObjList("by_stack")) : nil,
            sizing: sizingObj.map(Self.parseBetSizing),
            profitSplit: splitObj.map(Self.parseProfitSplit),
            leaks: hasLeaks ? obj.optObjList("leaks").map { l in
                StatsHeroLeak(
                    title: l.optString("title") ?? "",
                    body: l.optString("body") ?? "",
                    estimatedImpact: l.optString("estimated_impact") ?? ""
                )
            } : nil,
            showdowns: hasShowdowns ? Self.parseShowdownSamples(obj.optObjList("showdowns")) : nil,
            complianceNotice: obj.optString("compliance_notice") ?? STATS_COMPLIANCE_DEFAULT_NOTICE
        )
    }

    public static func parseTableHudResponse(_ data: Data) throws -> TableHudResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        let players = obj.optObjList("players").map { p -> TableHudPlayer in
            TableHudPlayer(
                seat: p.optInt("seat") ?? 0,
                userId: p.optInt64("user_id") ?? 0,
                displayName: formatPlayerDisplayName(p.optString("display_name") ?? "Player"),
                isSelf: p.optBool("is_self", default: false),
                statsSuppressed: p.optBool("stats_suppressed", default: false),
                proLocked: p["pro_locked"]?.boolValue,
                note: Self.parsePlayerNote(p["note"]?.objectValue),
                handsDealt: p.optInt64("hands_dealt"),
                sampleConfidence: p.optString("sample_confidence"),
                vpip: p["vpip"]?.doubleValue,
                pfr: p["pfr"]?.doubleValue,
                archetype: Self.parseStatsArchetype(p["archetype"]?.objectValue),
                af: p["af"]?.doubleValue,
                threebetPct: p["threebet_pct"]?.doubleValue,
                cbetFlopPct: p["cbet_flop_pct"]?.doubleValue,
                foldCbetFlopPct: p["fold_cbet_flop_pct"]?.doubleValue,
                foldBbVsStealPct: p["fold_bb_vs_steal_pct"]?.doubleValue,
                riverBluffPct: p["river_bluff_pct"]?.doubleValue,
                wtsd: p["wtsd"]?.doubleValue,
                wsd: p["wsd"]?.doubleValue
            )
        }
        return TableHudResponse(
            tableId: obj.optInt64("table_id") ?? 0,
            clubId: obj.optInt64("club_id"),
            variant: obj.optString("variant") ?? "Nlh",
            format: obj.optString("format") ?? "cash",
            clubHudEnabled: obj.optBool("club_hud_enabled", default: false),
            hudAllowed: obj.optBool("hud_allowed", default: false),
            isPro: obj.optBool("is_pro", default: false),
            players: players,
            complianceNotice: obj.optString("compliance_notice") ?? STATS_COMPLIANCE_DEFAULT_NOTICE
        )
    }

    public static func parseOpponentIntelResponse(_ data: Data) throws -> OpponentIntelResponse {
        let obj = try MiniJson.parseObject(String(data: data, encoding: .utf8) ?? "{}")
        let hasByPosition = obj["by_position"]?.arrayValue != nil
        let hasByStack = obj["by_stack"]?.arrayValue != nil
        let hasTips = obj["exploit_tips"]?.arrayValue != nil
        let hasShowdowns = obj["showdowns"]?.arrayValue != nil

        return OpponentIntelResponse(
            targetUserId: obj.optInt64("target_user_id") ?? 0,
            clubId: obj.optInt64("club_id"),
            variant: obj.optString("variant") ?? "all",
            isSelf: obj.optBool("is_self", default: false),
            hudAllowed: obj.optBool("hud_allowed", default: true),
            statsSuppressed: obj.optBool("stats_suppressed", default: false),
            isPro: obj.optBool("is_pro", default: false),
            proLocked: obj.optBool("pro_locked", default: true),
            note: Self.parsePlayerNote(obj["note"]?.objectValue),
            handsDealt: obj.optInt64("hands_dealt"),
            sampleConfidence: obj.optString("sample_confidence"),
            basics: Self.parsePlayerBasics(obj["basics"]?.objectValue),
            archetype: Self.parseStatsArchetype(obj["archetype"]?.objectValue),
            advanced: obj["advanced"]?.objectValue.map(Self.parsePlayerAdvanced),
            byPosition: hasByPosition ? Self.parsePositionBreakdown(obj.optObjList("by_position")) : nil,
            byStack: hasByStack ? Self.parseStackBreakdown(obj.optObjList("by_stack")) : nil,
            sizing: obj["sizing"]?.objectValue.map(Self.parseBetSizing),
            profitSplit: obj["profit_split"]?.objectValue.map(Self.parseProfitSplit),
            h2h: obj["h2h"]?.objectValue.map(Self.parseH2hStats),
            exploitTips: hasTips ? obj.optObjList("exploit_tips").map { t in
                StatsExploitTip(
                    title: t.optString("title") ?? "",
                    body: t.optString("body") ?? "",
                    severity: t.optString("severity") ?? "info",
                    tone: t.optString("tone") ?? "info"
                )
            } : nil,
            showdowns: hasShowdowns ? Self.parseShowdownSamples(obj.optObjList("showdowns")) : nil,
            complianceNotice: obj.optString("compliance_notice") ?? STATS_COMPLIANCE_DEFAULT_NOTICE
        )
    }

    private static func parseStatsArchetype(_ obj: [String: MiniJsonValue]?) -> StatsArchetype? {
        guard let obj else { return nil }
        guard let key = obj.optString("key"), !key.isEmpty else { return nil }
        return StatsArchetype(
            key: key,
            label: obj.optString("label") ?? key.uppercased(),
            summary: obj.optString("summary") ?? ""
        )
    }

    private static func parsePlayerNote(_ obj: [String: MiniJsonValue]?) -> PlayerNoteView? {
        guard let obj else { return nil }
        return PlayerNoteView(
            colorTag: obj.optString("color_tag") ?? "none",
            noteText: obj.optString("note_text"),
            updatedAtMs: obj.optInt64("updated_at_ms") ?? 0
        )
    }

    private static func parsePlayerBasics(_ obj: [String: MiniJsonValue]?) -> PlayerBasicStats? {
        guard let obj else { return nil }
        return PlayerBasicStats(
            vpip: obj["vpip"]?.doubleValue ?? 0,
            pfr: obj["pfr"]?.doubleValue ?? 0,
            wtsd: obj["wtsd"]?.doubleValue,
            wsd: obj["wsd"]?.doubleValue,
            wwsf: obj["wwsf"]?.doubleValue,
            bbPer100: obj["bb_per_100"]?.doubleValue ?? 0,
            af: obj["af"]?.doubleValue,
            afq: obj["afq"]?.doubleValue
        )
    }

    private static func parsePlayerAdvanced(_ obj: [String: MiniJsonValue]) -> PlayerAdvancedStats {
        PlayerAdvancedStats(
            threebetPct: obj["threebet_pct"]?.doubleValue,
            foldTo3betPct: obj["fold_to_3bet_pct"]?.doubleValue,
            fourbetPct: obj["fourbet_pct"]?.doubleValue,
            limpPct: obj["limp_pct"]?.doubleValue,
            limpFoldPct: obj["limp_fold_pct"]?.doubleValue,
            atsPct: obj["ats_pct"]?.doubleValue,
            foldBbVsStealPct: obj["fold_bb_vs_steal_pct"]?.doubleValue,
            squeezePct: obj["squeeze_pct"]?.doubleValue,
            straddlePct: obj["straddle_pct"]?.doubleValue ?? 0,
            sawFlopPct: obj["saw_flop_pct"]?.doubleValue ?? 0,
            cbetFlopPct: obj["cbet_flop_pct"]?.doubleValue,
            foldCbetFlopPct: obj["fold_cbet_flop_pct"]?.doubleValue,
            xrFlopPct: obj["xr_flop_pct"]?.doubleValue,
            turnBarrelPct: obj["turn_barrel_pct"]?.doubleValue,
            foldTurnBarrelPct: obj["fold_turn_barrel_pct"]?.doubleValue,
            riverBetPct: obj["river_bet_pct"]?.doubleValue,
            foldRiverBetPct: obj["fold_river_bet_pct"]?.doubleValue,
            donkFlopPct: obj["donk_flop_pct"]?.doubleValue,
            riverBluffPct: obj["river_bluff_pct"]?.doubleValue,
            ritAcceptPct: obj["rit_accept_pct"]?.doubleValue
        )
    }

    private static func parsePositionBreakdown(_ rows: [[String: MiniJsonValue]]) -> [PlayerPositionStatRow] {
        rows.map { r in
            PlayerPositionStatRow(
                position: r.optString("position") ?? "",
                handsDealt: r.optInt64("hands_dealt") ?? 0,
                vpip: r["vpip"]?.doubleValue ?? 0,
                pfr: r["pfr"]?.doubleValue ?? 0,
                threebetPct: r["threebet_pct"]?.doubleValue,
                atsPct: r["ats_pct"]?.doubleValue,
                bbPer100: r["bb_per_100"]?.doubleValue ?? 0
            )
        }
    }

    private static func parseStackBreakdown(_ rows: [[String: MiniJsonValue]]) -> [PlayerStackStatRow] {
        rows.map { r in
            PlayerStackStatRow(
                stackBucket: r.optString("stack_bucket") ?? "",
                handsDealt: r.optInt64("hands_dealt") ?? 0,
                vpip: r["vpip"]?.doubleValue ?? 0,
                pfr: r["pfr"]?.doubleValue ?? 0,
                threebetPct: r["threebet_pct"]?.doubleValue,
                bbPer100: r["bb_per_100"]?.doubleValue ?? 0
            )
        }
    }

    private static func parseBetSizing(_ obj: [String: MiniJsonValue]) -> PlayerBetSizingStats {
        PlayerBetSizingStats(
            smallCnt: obj.optInt64("small_cnt") ?? 0,
            medCnt: obj.optInt64("med_cnt") ?? 0,
            largeCnt: obj.optInt64("large_cnt") ?? 0,
            overbetCnt: obj.optInt64("overbet_cnt") ?? 0,
            smallPct: obj["small_pct"]?.doubleValue,
            medPct: obj["med_pct"]?.doubleValue,
            largePct: obj["large_pct"]?.doubleValue,
            overbetPct: obj["overbet_pct"]?.doubleValue
        )
    }

    private static func parseProfitSplit(_ obj: [String: MiniJsonValue]) -> PlayerProfitSplit {
        PlayerProfitSplit(
            totalBbWonX100: obj.optInt64("total_bb_won_x100") ?? 0,
            showdownBbWonX100: obj.optInt64("showdown_bb_won_x100") ?? 0,
            nonShowdownBbWonX100: obj.optInt64("non_showdown_bb_won_x100") ?? 0,
            bbPer100: obj["bb_per_100"]?.doubleValue ?? 0,
            showdownBbPer100: obj["showdown_bb_per_100"]?.doubleValue ?? 0,
            nonShowdownBbPer100: obj["non_showdown_bb_per_100"]?.doubleValue ?? 0
        )
    }

    private static func parseH2hStats(_ obj: [String: MiniJsonValue]) -> PlayerH2hStats {
        PlayerH2hStats(
            handsTogether: obj.optInt64("hands_together") ?? 0,
            heroNetChips: obj.optInt64("hero_net_chips") ?? 0,
            heroNetBbPer100: obj["hero_net_bb_per_100"]?.doubleValue ?? 0,
            biggestPotWon: obj.optInt64("biggest_pot_won") ?? 0,
            biggestPotLost: obj.optInt64("biggest_pot_lost") ?? 0,
            hero3betVsPct: obj["hero_3bet_vs_pct"]?.doubleValue,
            heroCbetWinPct: obj["hero_cbet_win_pct"]?.doubleValue,
            villainRiverBluffPct: obj["villain_river_bluff_pct"]?.doubleValue
        )
    }

    private static func parseTournamentCareerSummary(_ obj: [String: MiniJsonValue]?) -> PlayerTournamentCareerSummary {
        guard let obj else { return PlayerTournamentCareerSummary() }
        return PlayerTournamentCareerSummary(
            tournamentsPlayed: obj.optInt64("tournaments_played") ?? 0,
            itmCount: obj.optInt64("itm_count") ?? 0,
            itmPct: obj["itm_pct"]?.doubleValue,
            wins: obj.optInt64("wins") ?? 0,
            totalPayoutChips: obj.optInt64("total_payout_chips") ?? 0,
            totalKnockouts: obj.optInt64("total_knockouts") ?? 0,
            bountiesWonChips: obj.optInt64("bounties_won_chips") ?? 0,
            avgFinishRank: obj["avg_finish_rank"]?.doubleValue,
            totalEntries: obj.optInt64("total_entries") ?? 0,
            totalRebuys: obj.optInt64("total_rebuys") ?? 0,
            totalAddons: obj.optInt64("total_addons") ?? 0
        )
    }

    private static func parseShowdownSamples(_ rows: [[String: MiniJsonValue]]) -> [ShowdownSampleView] {
        rows.map { s in
            ShowdownSampleView(
                handId: s.optInt64("hand_id") ?? 0,
                tableId: s.optInt64("table_id") ?? 0,
                clubId: s.optInt64("club_id"),
                userId: s.optInt64("user_id") ?? 0,
                variant: s.optString("variant") ?? "Nlh",
                holeCards: s.optStringList("hole_cards"),
                boardCards: s.optStringList("board_cards"),
                handCategory: s.optString("hand_category") ?? "",
                netDelta: s.optInt64("net_delta") ?? 0,
                potSize: s.optInt64("pot_size") ?? 0,
                timestampMs: s.optInt64("timestamp_ms") ?? 0
            )
        }
    }

    // MARK: - Club Upcoming Games & RSVP

    public func getClubSchedules(
        serverUrl: String,
        token: String,
        clubId: Int64
    ) async -> Result<[ClubGameSchedule], Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            do {
                let data = try await performRequest(
                    urlString: "\(root)/v1/clubs/\(clubId)/schedules",
                    method: "GET",
                    token: token
                )
                let decoded = try JSONDecoder().decode(ClubSchedulesResponse.self, from: data)
                return decoded.schedules
            } catch let PokerApiError.http(statusCode, _) where statusCode == 404 {
                return []
            }
        }
    }

    public func createClubSchedule(
        serverUrl: String,
        token: String,
        clubId: Int64,
        request: CreateClubScheduleRequest
    ) async -> Result<ClubGameSchedule, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let bodyData = try JSONEncoder().encode(request)
            let body = String(data: bodyData, encoding: .utf8) ?? "{}"
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/schedules",
                method: "POST",
                token: token,
                jsonBody: body
            )
            let decoded = try JSONDecoder().decode(CreateClubScheduleResponse.self, from: data)
            return decoded.schedule
        }
    }

    public func updateClubSchedule(
        serverUrl: String,
        token: String,
        clubId: Int64,
        scheduleId: Int64,
        request: CreateClubScheduleRequest
    ) async -> Result<ClubGameSchedule, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let bodyData = try JSONEncoder().encode(request)
            let body = String(data: bodyData, encoding: .utf8) ?? "{}"
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/schedules/\(scheduleId)",
                method: "PUT",
                token: token,
                jsonBody: body
            )
            let decoded = try JSONDecoder().decode(CreateClubScheduleResponse.self, from: data)
            return decoded.schedule
        }
    }

    public func rsvpClubSchedule(
        serverUrl: String,
        token: String,
        clubId: Int64,
        scheduleId: Int64,
        status: String
    ) async -> Result<ClubGameSchedule, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let bodyData = try JSONEncoder().encode(ClubScheduleRsvpRequest(status: status))
            let body = String(data: bodyData, encoding: .utf8) ?? "{}"
            let data = try await performRequest(
                urlString: "\(root)/v1/clubs/\(clubId)/schedules/\(scheduleId)/rsvp",
                method: "POST",
                token: token,
                jsonBody: body
            )
            let decoded = try JSONDecoder().decode(CreateClubScheduleResponse.self, from: data)
            return decoded.schedule
        }
    }

    public func deleteClubSchedule(
        serverUrl: String,
        token: String,
        clubId: Int64,
        scheduleId: Int64
    ) async -> Result<Bool, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            do {
                let data = try await performRequest(
                    urlString: "\(root)/v1/clubs/\(clubId)/schedules/\(scheduleId)",
                    method: "DELETE",
                    token: token
                )
                let decoded = try JSONDecoder().decode(CancelClubScheduleResponse.self, from: data)
                return decoded.cancelled
            } catch let PokerApiError.http(statusCode, _) where statusCode == 404 {
                return false
            }
        }
    }

    public func checkDisplayNameAvailability(
        serverUrl: String,
        token: String,
        name: String
    ) async -> Result<DisplayNameCheckResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            var comps = URLComponents(string: "\(root)/v1/users/me/display-name/check")
            comps?.queryItems = [URLQueryItem(name: "name", value: name)]
            let urlString = comps?.url?.absoluteString ?? "\(root)/v1/users/me/display-name/check"
            let data = try await performRequest(
                urlString: urlString,
                method: "GET",
                token: token
            )
            return try JSONDecoder().decode(DisplayNameCheckResponse.self, from: data)
        }
    }

    public func getScheduleByInvite(
        serverUrl: String,
        token: String,
        inviteCode: String
    ) async -> Result<ScheduleInviteDetailResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let code = encodeSegment(inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
            let data = try await performRequest(
                urlString: "\(root)/v1/schedules/invite/\(code)",
                method: "GET",
                token: token
            )
            return try JSONDecoder().decode(ScheduleInviteDetailResponse.self, from: data)
        }
    }

    public func rsvpScheduleByInvite(
        serverUrl: String,
        token: String,
        inviteCode: String,
        status: String
    ) async -> Result<ScheduleInviteRsvpResponse, Error> {
        await catchResult {
            let root = try resolveBaseUrl(serverUrl)
            let code = encodeSegment(inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
            let bodyData = try JSONEncoder().encode(ClubScheduleRsvpRequest(status: status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()))
            let body = String(data: bodyData, encoding: .utf8) ?? "{}"
            let data = try await performRequest(
                urlString: "\(root)/v1/schedules/invite/\(code)/rsvp",
                method: "POST",
                token: token,
                jsonBody: body
            )
            return try JSONDecoder().decode(ScheduleInviteRsvpResponse.self, from: data)
        }
    }

    // MARK: - Helpers

    private func catchResult<T>(_ block: () async throws -> T) async -> Result<T, Error> {
        do {
            return .success(try await block())
        } catch {
            return .failure(error)
        }
    }
}

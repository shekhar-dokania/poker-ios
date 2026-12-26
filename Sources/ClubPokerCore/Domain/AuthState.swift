import Combine
import Foundation

public struct AuthGateState: Sendable, Equatable {
    public var loading: Bool
    public var errorMessage: String?
    public var pendingAgeSession: UserSession?
    public var ageDialogError: String?

    public init(
        loading: Bool = false,
        errorMessage: String? = nil,
        pendingAgeSession: UserSession? = nil,
        ageDialogError: String? = nil
    ) {
        self.loading = loading
        self.errorMessage = errorMessage
        self.pendingAgeSession = pendingAgeSession
        self.ageDialogError = ageDialogError
    }
}

public enum AuthOutcome: Sendable, Equatable {
    case authenticated(UserSession)
    case requireAgeGate(AuthGateState)
}

public enum AuthFlowReducer {
    public static func handleAuthResponse(
        normalizedServerUrl: String,
        auth: AuthResponse
    ) -> AuthOutcome {
        let session = UserSession(
            serverUrl: normalizedServerUrl,
            accessToken: auth.accessToken,
            userId: auth.userId,
            displayName: auth.displayName,
            ageVerified: auth.ageVerified,
            avatarId: auth.avatarId,
            refreshToken: auth.refreshToken,
            expiresAtSecs: auth.expiresAtSecs,
            refreshExpiresAtSecs: auth.refreshExpiresAtSecs,
            sessionId: auth.sessionId,
            provider: auth.provider
        )
        if session.ageVerified {
            return .authenticated(session)
        } else {
            return .requireAgeGate(
                AuthGateState(
                    loading: false,
                    errorMessage: nil,
                    pendingAgeSession: session,
                    ageDialogError: nil
                )
            )
        }
    }

    public static func startAgeConfirm(_ state: AuthGateState) -> AuthGateState {
        var next = state
        next.loading = true
        next.ageDialogError = nil
        return next
    }

    public static func completeAgeConfirm(_ state: AuthGateState) -> (state: AuthGateState, session: UserSession?) {
        guard var target = state.pendingAgeSession else {
            var next = state
            next.loading = false
            return (next, nil)
        }
        target.ageVerified = true
        var next = state
        next.loading = false
        next.pendingAgeSession = nil
        next.ageDialogError = nil
        return (next, target)
    }

    public static func failAgeConfirm(_ state: AuthGateState, message: String?) -> AuthGateState {
        var next = state
        next.loading = false
        let clean = message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        next.ageDialogError = clean.isEmpty ? "Age confirmation failed. Please try again." : message
        return next
    }

    public static func applyRefreshedAuth(_ session: UserSession, auth: AuthResponse) -> UserSession {
        var next = session
        next.accessToken = auth.accessToken
        next.userId = auth.userId
        if !auth.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next.displayName = auth.displayName
        }
        next.ageVerified = auth.ageVerified
        next.avatarId = auth.avatarId ?? session.avatarId
        next.refreshToken = auth.refreshToken ?? session.refreshToken
        next.expiresAtSecs = auth.expiresAtSecs ?? session.expiresAtSecs
        next.refreshExpiresAtSecs = auth.refreshExpiresAtSecs ?? session.refreshExpiresAtSecs
        next.sessionId = auth.sessionId ?? session.sessionId
        next.provider = auth.provider ?? session.provider
        return next
    }

    public static func cancelAgeGate(_ state: AuthGateState) -> AuthGateState {
        var next = state
        next.loading = false
        next.pendingAgeSession = nil
        next.ageDialogError = nil
        return next
    }
}

// MARK: - Phone OTP Auth State & E.164 Helpers

public struct PhoneCountryOption: Sendable, Equatable, Hashable, Identifiable {
    public let callingCode: String
    public let isoCode: String
    public let name: String
    public let flagEmoji: String

    public var id: String { callingCode }
    public var dialPrefix: String { "+\(callingCode)" }

    public init(callingCode: String, isoCode: String, name: String, flagEmoji: String) {
        self.callingCode = callingCode
        self.isoCode = isoCode
        self.name = name
        self.flagEmoji = flagEmoji
    }

    public static let unitedStates = PhoneCountryOption(
        callingCode: "1",
        isoCode: "US",
        name: "United States / Canada",
        flagEmoji: "🇺🇸"
    )

    public static let catalog: [PhoneCountryOption] = [
        .unitedStates,
        PhoneCountryOption(callingCode: "91", isoCode: "IN", name: "India", flagEmoji: "🇮🇳"),
        PhoneCountryOption(callingCode: "44", isoCode: "GB", name: "United Kingdom", flagEmoji: "🇬🇧"),
        PhoneCountryOption(callingCode: "61", isoCode: "AU", name: "Australia", flagEmoji: "🇦🇺"),
        PhoneCountryOption(callingCode: "65", isoCode: "SG", name: "Singapore", flagEmoji: "🇸🇬"),
        PhoneCountryOption(callingCode: "971", isoCode: "AE", name: "United Arab Emirates", flagEmoji: "🇦🇪"),
        PhoneCountryOption(callingCode: "49", isoCode: "DE", name: "Germany", flagEmoji: "🇩🇪"),
        PhoneCountryOption(callingCode: "33", isoCode: "FR", name: "France", flagEmoji: "🇫🇷"),
        PhoneCountryOption(callingCode: "81", isoCode: "JP", name: "Japan", flagEmoji: "🇯🇵"),
        PhoneCountryOption(callingCode: "55", isoCode: "BR", name: "Brazil", flagEmoji: "🇧🇷"),
        PhoneCountryOption(callingCode: "63", isoCode: "PH", name: "Philippines", flagEmoji: "🇵🇭"),
        PhoneCountryOption(callingCode: "353", isoCode: "IE", name: "Ireland", flagEmoji: "🇮🇪"),
        PhoneCountryOption(callingCode: "852", isoCode: "HK", name: "Hong Kong", flagEmoji: "🇭🇰"),
        PhoneCountryOption(callingCode: "886", isoCode: "TW", name: "Taiwan", flagEmoji: "🇹🇼"),
    ]
}

public enum PhoneAuthStep: Sendable, Equatable {
    case enterPhone
    case enterOtp
}

public struct PhoneAuthState: Sendable, Equatable {
    public var step: PhoneAuthStep
    public var countryOptions: [PhoneCountryOption]
    public var selectedCountry: PhoneCountryOption
    public var rawPhoneInput: String
    public var normalizedPhone: String?
    public var phoneMasked: String?
    public var otpCode: String
    public var otpLength: Int
    public var resendCooldownSecs: Int
    public var resendAvailableAt: Date?
    public var allowedCountryCodes: [String]
    public var indiaDltEnabled: Bool
    public var loading: Bool
    public var errorMessage: String?

    public init(
        step: PhoneAuthStep = .enterPhone,
        countryOptions: [PhoneCountryOption] = PhoneCountryOption.catalog.filter { $0.callingCode != "91" },
        selectedCountry: PhoneCountryOption = .unitedStates,
        rawPhoneInput: String = "",
        normalizedPhone: String? = nil,
        phoneMasked: String? = nil,
        otpCode: String = "",
        otpLength: Int = 6,
        resendCooldownSecs: Int = 60,
        resendAvailableAt: Date? = nil,
        allowedCountryCodes: [String] = [],
        indiaDltEnabled: Bool = false,
        loading: Bool = false,
        errorMessage: String? = nil
    ) {
        self.step = step
        self.countryOptions = countryOptions
        self.selectedCountry = selectedCountry
        self.rawPhoneInput = rawPhoneInput
        self.normalizedPhone = normalizedPhone
        self.phoneMasked = phoneMasked
        self.otpCode = otpCode
        self.otpLength = otpLength
        self.resendCooldownSecs = resendCooldownSecs
        self.resendAvailableAt = resendAvailableAt
        self.allowedCountryCodes = allowedCountryCodes
        self.indiaDltEnabled = indiaDltEnabled
        self.loading = loading
        self.errorMessage = errorMessage
    }
}

public struct PhoneValidationError: Error, LocalizedError, Equatable, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

public enum PhoneAuthReducer {
    private static let twoDigitCallingCodes: Set<String> = [
        "20", "27", "30", "31", "32", "33", "34", "36", "39", "40", "41", "43", "44", "45", "46", "47",
        "48", "49", "51", "52", "53", "54", "55", "56", "57", "58", "60", "61", "62", "63", "64", "65",
        "66", "81", "82", "84", "86", "90", "91", "92", "93", "94", "95", "98",
    ]

    public static func cleanCallingCode(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("+") ? String(trimmed.dropFirst()) : trimmed
        return String(stripped.filter { $0.isASCII && $0.isNumber })
    }

    public static func extractCallingCode(fromE164 e164: String) -> String? {
        guard e164.hasPrefix("+") else { return nil }
        let digits = String(e164.dropFirst())
        guard digits.count >= 7, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard let first = digits.first, first != "0" else { return nil }
        if first == "1" || first == "7" {
            return String(first)
        }
        if digits.count >= 2 {
            let prefix2 = String(digits.prefix(2))
            if twoDigitCallingCodes.contains(prefix2) {
                return prefix2
            }
        }
        if digits.count >= 3 {
            return String(digits.prefix(3))
        }
        return nil
    }

    public static func filterCountryOptions(
        allowedCountryCodes: [String],
        indiaDltEnabled: Bool
    ) -> [PhoneCountryOption] {
        let cleanedAllowed = allowedCountryCodes
            .map(cleanCallingCode)
            .filter { !$0.isEmpty }
        let allowedSet = Set(cleanedAllowed)

        var options: [PhoneCountryOption]
        if allowedSet.isEmpty {
            options = PhoneCountryOption.catalog
        } else {
            options = PhoneCountryOption.catalog.filter { allowedSet.contains($0.callingCode) }
            let knownCodes = Set(options.map(\.callingCode))
            for code in cleanedAllowed where !knownCodes.contains(code) {
                options.append(
                    PhoneCountryOption(
                        callingCode: code,
                        isoCode: code,
                        name: "Country +\(code)",
                        flagEmoji: "🌐"
                    )
                )
            }
        }

        if !indiaDltEnabled {
            options.removeAll { $0.callingCode == "91" }
        }
        return options
    }

    public static func defaultCountryOption(
        from options: [PhoneCountryOption],
        preferredCode: String
    ) -> PhoneCountryOption {
        let cleanPreferred = cleanCallingCode(preferredCode)
        if !cleanPreferred.isEmpty,
           let match = options.first(where: { $0.callingCode == cleanPreferred })
        {
            return match
        }
        if let us = options.first(where: { $0.callingCode == "1" }) {
            return us
        }
        return options.first ?? .unitedStates
    }

    public static func normalizeAndValidatePhone(
        selectedCallingCode: String,
        rawInput: String,
        allowedCountryCodes: [String] = [],
        indiaDltEnabled: Bool = true
    ) -> Result<String, PhoneValidationError> {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(PhoneValidationError("Please enter your phone number."))
        }

        let candidate: String
        if trimmed.hasPrefix("+") {
            let afterPlus = String(trimmed.dropFirst()).filter { ch in
                ch != " " && ch != "-" && ch != "(" && ch != ")" && ch != "."
            }
            guard !afterPlus.isEmpty, afterPlus.allSatisfy({ $0.isASCII && $0.isNumber }) else {
                return .failure(PhoneValidationError("Please enter a valid phone number in international format."))
            }
            candidate = "+\(afterPlus)"
        } else {
            let cleanCode = cleanCallingCode(selectedCallingCode)
            guard !cleanCode.isEmpty else {
                return .failure(PhoneValidationError("Please select a country calling code."))
            }
            let localDigits = trimmed.filter { ch in
                ch != " " && ch != "-" && ch != "(" && ch != ")" && ch != "."
            }
            guard !localDigits.isEmpty, localDigits.allSatisfy({ $0.isASCII && $0.isNumber }) else {
                return .failure(PhoneValidationError("Please enter a valid phone number."))
            }
            candidate = "+\(cleanCode)\(localDigits)"
        }

        let digits = String(candidate.dropFirst())
        guard (7...15).contains(digits.count), let first = digits.first, first >= "1", first <= "9" else {
            return .failure(PhoneValidationError("Please enter a valid phone number in international format."))
        }

        if candidate.hasPrefix("+1") {
            let national = String(digits.dropFirst())
            guard national.count == 10, let nFirst = national.first, nFirst >= "2", nFirst <= "9" else {
                return .failure(PhoneValidationError("Please enter a valid 10-digit +1 phone number."))
            }
        } else if candidate.hasPrefix("+91") {
            let national = String(digits.dropFirst(2))
            guard national.count == 10, let nFirst = national.first, nFirst >= "6", nFirst <= "9" else {
                return .failure(PhoneValidationError("Please enter a valid 10-digit +91 mobile number."))
            }
        }

        let cc = extractCallingCode(fromE164: candidate)
        if !indiaDltEnabled && cc == "91" {
            return .failure(PhoneValidationError("SMS verification is not currently available for +91 numbers."))
        }

        let cleanedAllowed = allowedCountryCodes.map(cleanCallingCode).filter { !$0.isEmpty }
        if !cleanedAllowed.isEmpty {
            guard let cc, cleanedAllowed.contains(cc) else {
                return .failure(PhoneValidationError("SMS verification is not currently available for this region."))
            }
        }

        return .success(candidate)
    }

    public static func syncProviders(
        _ state: PhoneAuthState,
        providers: PhoneProviderConfig
    ) -> PhoneAuthState {
        var next = state
        let cleanedAllowed = providers.allowedCountryCodes.map(cleanCallingCode).filter { !$0.isEmpty }
        let options = filterCountryOptions(
            allowedCountryCodes: cleanedAllowed,
            indiaDltEnabled: providers.indiaDltEnabled
        )
        next.allowedCountryCodes = cleanedAllowed
        next.indiaDltEnabled = providers.indiaDltEnabled
        next.otpLength = max(4, providers.otpLength)
        next.resendCooldownSecs = max(1, providers.resendCooldownSecs)
        next.countryOptions = options

        if !options.contains(where: { $0.callingCode == next.selectedCountry.callingCode }) || next.rawPhoneInput.isEmpty {
            next.selectedCountry = defaultCountryOption(
                from: options,
                preferredCode: providers.defaultCountryCode
            )
        }
        return next
    }

    public static func reset(providers: PhoneProviderConfig? = nil) -> PhoneAuthState {
        let base = PhoneAuthState()
        guard let providers else { return base }
        return syncProviders(base, providers: providers)
    }

    public static func selectCountry(_ state: PhoneAuthState, country: PhoneCountryOption) -> PhoneAuthState {
        var next = state
        next.selectedCountry = country
        next.errorMessage = nil
        return next
    }

    public static func updatePhoneInput(_ state: PhoneAuthState, input: String) -> PhoneAuthState {
        var next = state
        next.rawPhoneInput = input
        next.errorMessage = nil
        return next
    }

    public static func updateOtpCode(_ state: PhoneAuthState, input: String) -> PhoneAuthState {
        var next = state
        let digitsOnly = String(input.filter { $0.isASCII && $0.isNumber }.prefix(max(4, state.otpLength)))
        next.otpCode = digitsOnly
        next.errorMessage = nil
        return next
    }

    public static func remainingResendSeconds(_ state: PhoneAuthState, now: Date = Date()) -> Int {
        guard let deadline = state.resendAvailableAt else { return 0 }
        let remaining = deadline.timeIntervalSince(now)
        return remaining > 0 ? Int(ceil(remaining)) : 0
    }

    public static func beginSendOtp(
        _ state: PhoneAuthState,
        now: Date = Date()
    ) -> (state: PhoneAuthState, normalizedPhone: String?) {
        let remaining = remainingResendSeconds(state, now: now)
        if state.step == .enterOtp && remaining > 0 {
            var next = state
            next.errorMessage = "Please wait \(remaining) seconds before requesting another code."
            return (next, nil)
        }

        let sourceInput: String
        if state.step == .enterOtp, let normalized = state.normalizedPhone, !normalized.isEmpty {
            sourceInput = normalized
        } else {
            sourceInput = state.rawPhoneInput
        }

        switch normalizeAndValidatePhone(
            selectedCallingCode: state.selectedCountry.callingCode,
            rawInput: sourceInput,
            allowedCountryCodes: state.allowedCountryCodes,
            indiaDltEnabled: state.indiaDltEnabled
        ) {
        case let .success(e164):
            var next = state
            next.loading = true
            next.errorMessage = nil
            next.normalizedPhone = e164
            return (next, e164)
        case let .failure(err):
            var next = state
            next.loading = false
            next.errorMessage = err.message
            return (next, nil)
        }
    }

    public static func otpSent(
        _ state: PhoneAuthState,
        e164Phone: String,
        response: PhoneOtpDispatchResponse,
        now: Date = Date()
    ) -> PhoneAuthState {
        var next = state
        next.loading = false
        next.errorMessage = nil
        next.step = .enterOtp
        next.normalizedPhone = e164Phone
        next.phoneMasked = response.phoneMasked
        next.resendCooldownSecs = max(1, response.resendCooldownSecs)
        next.resendAvailableAt = now.addingTimeInterval(TimeInterval(next.resendCooldownSecs))
        next.otpCode = ""
        return next
    }

    public static func sendOtpFailed(_ state: PhoneAuthState, message: String) -> PhoneAuthState {
        var next = state
        next.loading = false
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        next.errorMessage = clean.isEmpty ? "Unable to send verification code. Please try again." : clean
        return next
    }

    public static func beginVerifyOtp(_ state: PhoneAuthState) -> (state: PhoneAuthState, normalizedPhone: String?, code: String?) {
        guard let phone = state.normalizedPhone, !phone.isEmpty else {
            var next = state
            next.step = .enterPhone
            next.errorMessage = "Please enter your phone number."
            return (next, nil, nil)
        }
        let cleanCode = state.otpCode.filter { $0.isASCII && $0.isNumber }
        guard cleanCode.count == state.otpLength else {
            var next = state
            next.errorMessage = "Enter the \(state.otpLength)-digit verification code."
            return (next, nil, nil)
        }
        var next = state
        next.loading = true
        next.errorMessage = nil
        return (next, phone, cleanCode)
    }

    public static func verifyOtpFailed(_ state: PhoneAuthState, message: String) -> PhoneAuthState {
        var next = state
        next.loading = false
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        next.errorMessage = clean.isEmpty ? "Verification failed. Please check your code and try again." : clean
        return next
    }

    public static func applyOtpError(
        _ state: PhoneAuthState,
        error: Error,
        fallback: String,
        now: Date = Date()
    ) -> PhoneAuthState {
        var next = state
        next.loading = false
        let msg = error.userFriendlyMessage(fallback: fallback)
        let clean = msg.trimmingCharacters(in: .whitespacesAndNewlines)
        next.errorMessage = clean.isEmpty ? fallback : clean
        if let apiErr = error as? PokerApiError,
           let retryAfter = apiErr.retryAfterSecs,
           retryAfter > 0
        {
            next.resendCooldownSecs = retryAfter
            let candidateDeadline = now.addingTimeInterval(TimeInterval(retryAfter))
            if let existing = next.resendAvailableAt {
                next.resendAvailableAt = max(existing, candidateDeadline)
            } else {
                next.resendAvailableAt = candidateDeadline
            }
        }
        return next
    }

    public static func changeNumber(_ state: PhoneAuthState) -> PhoneAuthState {
        var next = state
        next.step = .enterPhone
        next.otpCode = ""
        next.loading = false
        next.errorMessage = nil
        return next
    }
}

// MARK: - Native Biometric Authentication Gate

public enum BiometricLockStatus: Equatable, Sendable {
    case unlocked
    case locked
    case authenticating
    case failed
    case deviceUnsecured
}

public enum BiometricAvailability: Equatable, Sendable {
    case available
    case noCredentialEnrolled
    case temporarilyUnavailable
}

public enum BiometricAuthResult: Equatable, Sendable {
    case succeeded
    case cancelled
    case failed(String, isLockout: Bool)
    case deviceUnsecured
}

public protocol BiometricAuthenticating: Sendable {
    func checkAvailability() -> BiometricAvailability
    func authenticate(reason: String) async -> BiometricAuthResult
}

public struct BiometricLockState: Equatable, Sendable {
    public var isAuthenticated: Bool
    public var isEnabled: Bool
    public var status: BiometricLockStatus
    public var errorMessage: String?
    public var isConfirmingDisable: Bool
    public var disableErrorMessage: String?

    public init(
        isAuthenticated: Bool = false,
        isEnabled: Bool = true,
        status: BiometricLockStatus = .unlocked,
        errorMessage: String? = nil,
        isConfirmingDisable: Bool = false,
        disableErrorMessage: String? = nil
    ) {
        self.isAuthenticated = isAuthenticated
        self.isEnabled = isEnabled
        self.status = status
        self.errorMessage = errorMessage
        self.isConfirmingDisable = isConfirmingDisable
        self.disableErrorMessage = disableErrorMessage
    }

    public var isBlocking: Bool {
        isAuthenticated && isEnabled && status != .unlocked
    }
}

@MainActor
public final class BiometricLockController: ObservableObject {
    @Published public private(set) var state: BiometricLockState

    private let authenticator: any BiometricAuthenticating
    private let lockTimeoutSeconds: TimeInterval
    private let nowSeconds: @Sendable () -> TimeInterval

    private var isSplashVisible: Bool
    private var isInForeground: Bool = false
    private var backgroundedAtSeconds: TimeInterval?
    private var authAttemptToken: UInt64 = 0
    private var disableAttemptToken: UInt64 = 0

    private static let authReason = "Unlock Ace Kicker to access your account."
    private static let deviceUnsecuredMessage =
        "Set a device passcode or biometric lock in Settings to protect your Ace Kicker session."

    public init(
        authenticator: any BiometricAuthenticating,
        initialAuthenticated: Bool,
        initialEnabled: Bool = true,
        lockTimeoutSeconds: TimeInterval = 60.0,
        nowSeconds: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.authenticator = authenticator
        self.lockTimeoutSeconds = lockTimeoutSeconds
        self.nowSeconds = nowSeconds
        self.isSplashVisible = initialAuthenticated && initialEnabled
        self.state = BiometricLockState(
            isAuthenticated: initialAuthenticated,
            isEnabled: initialEnabled,
            status: (initialAuthenticated && initialEnabled) ? .locked : .unlocked,
            errorMessage: nil
        )
    }

    public func setEnabled(_ enabled: Bool) {
        guard state.isEnabled != enabled else { return }
        if !enabled {
            authAttemptToken &+= 1
            disableAttemptToken &+= 1
            backgroundedAtSeconds = nil
            state = BiometricLockState(
                isAuthenticated: state.isAuthenticated,
                isEnabled: false,
                status: .unlocked,
                errorMessage: nil,
                isConfirmingDisable: false,
                disableErrorMessage: nil
            )
        } else {
            disableAttemptToken &+= 1
            // Keep active session unlocked; lock applies on next cold launch or background timeout.
            state.isEnabled = true
            state.isConfirmingDisable = false
            state.disableErrorMessage = nil
        }
    }

    public func clearDisableError() {
        if state.disableErrorMessage != nil {
            state.disableErrorMessage = nil
        }
    }

    public func requestEnable(onEnabled: @escaping @MainActor () -> Void) {
        guard !state.isEnabled else {
            onEnabled()
            return
        }
        guard !state.isConfirmingDisable, state.status != .authenticating else {
            return
        }
        switch authenticator.checkAvailability() {
        case .noCredentialEnrolled:
            state.disableErrorMessage = "Set a device passcode or biometric lock in Settings first."
        case .temporarilyUnavailable:
            state.disableErrorMessage = "Biometrics temporarily unavailable. Try again."
        case .available:
            setEnabled(true)
            onEnabled()
        }
    }

    public func requestDisable(onDisabled: @escaping @MainActor () -> Void) {
        guard state.isEnabled else {
            onDisabled()
            return
        }
        guard !state.isConfirmingDisable, state.status != .authenticating else {
            return
        }
        switch authenticator.checkAvailability() {
        case .noCredentialEnrolled:
            setEnabled(false)
            onDisabled()
            return
        case .temporarilyUnavailable:
            state.disableErrorMessage = "Biometrics temporarily unavailable. Try again."
            return
        case .available:
            break
        }

        disableAttemptToken &+= 1
        let attemptToken = disableAttemptToken
        state.isConfirmingDisable = true
        state.disableErrorMessage = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.authenticator.authenticate(
                reason: "Verify your identity to turn off Biometric App Lock."
            )
            guard self.disableAttemptToken == attemptToken, self.state.isConfirmingDisable else {
                return
            }
            switch result {
            case .succeeded, .deviceUnsecured:
                self.authAttemptToken &+= 1
                self.backgroundedAtSeconds = nil
                self.state = BiometricLockState(
                    isAuthenticated: self.state.isAuthenticated,
                    isEnabled: false,
                    status: .unlocked,
                    errorMessage: nil,
                    isConfirmingDisable: false,
                    disableErrorMessage: nil
                )
                onDisabled()
            case .cancelled:
                self.state.isConfirmingDisable = false
                self.state.disableErrorMessage = "Authentication required to disable Biometric App Lock."
            case let .failed(message, _):
                self.state.isConfirmingDisable = false
                self.state.disableErrorMessage = message
            }
        }
    }

    public func setSplashVisible(_ visible: Bool) {
        isSplashVisible = visible
        if !visible {
            triggerAuthenticationIfNeeded()
        }
    }

    public func onAppBackgrounded() {
        if state.status == .authenticating || state.isConfirmingDisable {
            return
        }
        isInForeground = false
        guard state.isAuthenticated, state.isEnabled, state.status == .unlocked else {
            return
        }
        if backgroundedAtSeconds == nil {
            backgroundedAtSeconds = nowSeconds()
        }
    }

    public func onAppForegrounded() {
        if state.status == .authenticating || state.isConfirmingDisable {
            return
        }
        isInForeground = true
        guard state.isAuthenticated, state.isEnabled else {
            return
        }
        switch state.status {
        case .unlocked:
            guard let bgAt = backgroundedAtSeconds else {
                return
            }
            backgroundedAtSeconds = nil
            let elapsed = max(0.0, nowSeconds() - bgAt)
            if elapsed >= lockTimeoutSeconds {
                state = BiometricLockState(
                    isAuthenticated: true,
                    isEnabled: state.isEnabled,
                    status: .locked,
                    errorMessage: nil
                )
                triggerAuthenticationIfNeeded()
            }
        case .locked:
            triggerAuthenticationIfNeeded()
        case .deviceUnsecured:
            if authenticator.checkAvailability() == .available {
                state = BiometricLockState(
                    isAuthenticated: true,
                    isEnabled: state.isEnabled,
                    status: .locked,
                    errorMessage: nil
                )
                triggerAuthenticationIfNeeded()
            }
        case .failed, .authenticating:
            break
        }
    }

    public func onInteractiveLoginCompleted() {
        authAttemptToken &+= 1
        isSplashVisible = false
        backgroundedAtSeconds = nil
        state = BiometricLockState(
            isAuthenticated: true,
            isEnabled: state.isEnabled,
            status: .unlocked,
            errorMessage: nil
        )
    }

    public func onLoggedOut() {
        authAttemptToken &+= 1
        disableAttemptToken &+= 1
        backgroundedAtSeconds = nil
        state = BiometricLockState(
            isAuthenticated: false,
            isEnabled: state.isEnabled,
            status: .unlocked,
            errorMessage: nil,
            isConfirmingDisable: false,
            disableErrorMessage: nil
        )
    }

    public func triggerAuthenticationIfNeeded() {
        guard state.isAuthenticated,
              state.isEnabled,
              !isSplashVisible,
              isInForeground,
              state.status == .locked
        else { return }
        startAuthentication()
    }

    public func retryUnlock() {
        guard state.isAuthenticated, state.isEnabled else { return }
        switch state.status {
        case .locked, .failed, .deviceUnsecured:
            startAuthentication()
        case .unlocked, .authenticating:
            return
        }
    }

    private func startAuthentication() {
        guard state.isAuthenticated, state.status != .authenticating, state.status != .unlocked else {
            return
        }
        switch authenticator.checkAvailability() {
        case .noCredentialEnrolled:
            state = BiometricLockState(
                isAuthenticated: true,
                status: .deviceUnsecured,
                errorMessage: Self.deviceUnsecuredMessage
            )
            return
        case .temporarilyUnavailable:
            state = BiometricLockState(
                isAuthenticated: true,
                status: .failed,
                errorMessage: "Authentication is temporarily unavailable. Tap Unlock to try again."
            )
            return
        case .available:
            break
        }

        authAttemptToken &+= 1
        let attemptToken = authAttemptToken
        state = BiometricLockState(
            isAuthenticated: true,
            status: .authenticating,
            errorMessage: nil
        )

        Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await self.authenticator.authenticate(reason: Self.authReason)
            guard self.authAttemptToken == attemptToken,
                  self.state.isAuthenticated,
                  self.state.status == .authenticating
            else {
                return
            }
            switch result {
            case .succeeded:
                self.backgroundedAtSeconds = nil
                self.state = BiometricLockState(
                    isAuthenticated: true,
                    status: .unlocked,
                    errorMessage: nil
                )
            case .cancelled:
                self.state = BiometricLockState(
                    isAuthenticated: true,
                    status: .failed,
                    errorMessage: "Unlock cancelled. Tap Unlock to verify your identity."
                )
            case let .failed(message, _):
                let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
                self.state = BiometricLockState(
                    isAuthenticated: true,
                    status: .failed,
                    errorMessage: clean.isEmpty ? "Authentication failed. Tap Unlock to try again." : clean
                )
            case .deviceUnsecured:
                self.state = BiometricLockState(
                    isAuthenticated: true,
                    status: .deviceUnsecured,
                    errorMessage: Self.deviceUnsecuredMessage
                )
            }
        }
    }
}

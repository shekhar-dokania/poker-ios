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

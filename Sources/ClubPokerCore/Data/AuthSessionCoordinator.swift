import Foundation

public enum JwtExpirationHelper {
    public static func decodeExpSecs(from jwt: String) -> Int64? {
        let parts = jwt.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        guard let data = Data(base64Encoded: base64),
              let text = String(data: data, encoding: .utf8),
              let obj = try? MiniJson.parseObject(text)
        else {
            return nil
        }
        return obj.optInt64("exp")
    }

    public static func isExpiringOrExpired(
        jwt: String,
        expiresAtSecs: Int64? = nil,
        leewaySecs: Int64 = 30,
        nowSecs: Int64? = nil
    ) -> Bool {
        guard let exp = expiresAtSecs ?? decodeExpSecs(from: jwt) else {
            return false
        }
        let now = nowSecs ?? Int64(Date().timeIntervalSince1970)
        return now + leewaySecs >= exp
    }
}

private final class CallbackBox: @unchecked Sendable {
    private let lock = NSLock()
    var onSessionUpdated: (@Sendable (UserSession) async -> Void)?
    var onSessionInvalidated: (@Sendable () async -> Void)?

    init(
        onSessionUpdated: (@Sendable (UserSession) async -> Void)?,
        onSessionInvalidated: (@Sendable () async -> Void)?
    ) {
        self.onSessionUpdated = onSessionUpdated
        self.onSessionInvalidated = onSessionInvalidated
    }

    func set(
        onSessionUpdated: (@Sendable (UserSession) async -> Void)?,
        onSessionInvalidated: (@Sendable () async -> Void)?
    ) {
        lock.lock()
        self.onSessionUpdated = onSessionUpdated
        self.onSessionInvalidated = onSessionInvalidated
        lock.unlock()
    }

    func notifyUpdated(_ session: UserSession) async {
        let cb = getUpdated()
        await cb?(session)
    }

    func notifyInvalidated() async {
        let cb = getInvalidated()
        await cb?()
    }

    private func getUpdated() -> (@Sendable (UserSession) async -> Void)? {
        lock.lock()
        defer { lock.unlock() }
        return onSessionUpdated
    }

    private func getInvalidated() -> (@Sendable () async -> Void)? {
        lock.lock()
        defer { lock.unlock() }
        return onSessionInvalidated
    }
}

private enum RefreshOutcome: Sendable {
    case updated(UserSession)
    case invalidated(Error)
    case aborted(Error)
}

public actor AuthSessionCoordinator {
    public let api: PokerApiClient
    public let sessionStore: SessionStore

    private var inFlightRefresh: Task<RefreshOutcome, Never>?
    private var inFlightServerKey: String?
    private let callbacks: CallbackBox

    public init(
        api: PokerApiClient,
        sessionStore: SessionStore,
        onSessionUpdated: (@Sendable (UserSession) async -> Void)? = nil,
        onSessionInvalidated: (@Sendable () async -> Void)? = nil
    ) {
        self.api = api
        self.sessionStore = sessionStore
        self.callbacks = CallbackBox(
            onSessionUpdated: onSessionUpdated,
            onSessionInvalidated: onSessionInvalidated
        )
    }

    public nonisolated func setCallbacks(
        onSessionUpdated: (@Sendable (UserSession) async -> Void)?,
        onSessionInvalidated: (@Sendable () async -> Void)?
    ) {
        callbacks.set(onSessionUpdated: onSessionUpdated, onSessionInvalidated: onSessionInvalidated)
    }

    public func currentSession() -> UserSession {
        sessionStore.load()
    }

    public func currentAccessToken(for baseUrl: String? = nil) -> String? {
        let current = sessionStore.load()
        let token = current.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return nil }
        if let baseUrl {
            let normRequested = ServerEnvironment.normalizeKey(baseUrl)
            let normStored = ServerEnvironment.normalizeKey(current.serverUrl)
            if !normRequested.isEmpty && !normStored.isEmpty && normRequested != normStored {
                return nil
            }
        }
        return token
    }

    public func refreshAfter401(baseUrl: String, failedAccessToken: String?) async throws -> UserSession {
        let normalizedBase: String
        switch ServerEnvironment.normalizeAndValidateServerUrl(baseUrl) {
        case let .success(url): normalizedBase = url
        case .failure: normalizedBase = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let startGeneration = sessionStore.currentGeneration
        let current = sessionStore.load()
        let normTarget = ServerEnvironment.normalizeKey(normalizedBase)
        let normStored = ServerEnvironment.normalizeKey(current.serverUrl)
        let sameServer = normTarget.isEmpty || normStored.isEmpty || normTarget == normStored
        guard sameServer else {
            throw PokerApiError.http(statusCode: 401, message: "Session belongs to a different server.")
        }

        let cleanCurrentToken = current.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanFailed = failedAccessToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanCurrentToken.isEmpty && !cleanFailed.isEmpty && cleanCurrentToken != cleanFailed {
            return current
        }

        if let existing = inFlightRefresh, inFlightServerKey == normTarget {
            switch await existing.value {
            case let .updated(updated):
                return updated
            case let .invalidated(err), let .aborted(err):
                throw err
            }
        }

        let targetBase = normalizedBase.isEmpty ? current.serverUrl : normalizedBase
        let task = Task<RefreshOutcome, Never> { [api, sessionStore] in
            let latestAtStart = sessionStore.load()
            let normLatestStart = ServerEnvironment.normalizeKey(latestAtStart.serverUrl)
            let normExpected = ServerEnvironment.normalizeKey(targetBase)
            guard sessionStore.currentGeneration == startGeneration,
                  normLatestStart == normExpected
            else {
                return .aborted(CancellationError())
            }

            guard let attemptedRefreshToken = latestAtStart.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !attemptedRefreshToken.isEmpty
            else {
                let cleared = sessionStore.clearAuth(ifGenerationEquals: startGeneration)
                let err = PokerApiError.http(statusCode: 401, message: "Session expired. Please sign in again.")
                return cleared ? .invalidated(err) : .aborted(CancellationError())
            }

            let res = await api.refreshSession(baseUrl: targetBase, refreshToken: attemptedRefreshToken)

            let latestNow = sessionStore.load()
            let normLatestNow = ServerEnvironment.normalizeKey(latestNow.serverUrl)
            let currentRefreshToken = latestNow.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard sessionStore.currentGeneration == startGeneration,
                  normLatestNow == normExpected,
                  currentRefreshToken == attemptedRefreshToken
            else {
                return .aborted(CancellationError())
            }

            switch res {
            case let .success(auth):
                var updated = AuthFlowReducer.applyRefreshedAuth(latestNow, auth: auth)
                updated.serverUrl = targetBase
                guard sessionStore.save(updated, ifGenerationEquals: startGeneration) else {
                    return .aborted(CancellationError())
                }
                return .updated(updated)
            case let .failure(err):
                if Self.isPermanentAuthFailure(err) {
                    let cleared = sessionStore.clearAuth(ifGenerationEquals: startGeneration)
                    return cleared ? .invalidated(err) : .aborted(CancellationError())
                }
                return .aborted(err)
            }
        }

        inFlightRefresh = task
        inFlightServerKey = normTarget
        defer {
            inFlightRefresh = nil
            inFlightServerKey = nil
        }

        switch await task.value {
        case let .updated(updated):
            await callbacks.notifyUpdated(updated)
            return updated
        case let .invalidated(err):
            await callbacks.notifyInvalidated()
            throw err
        case let .aborted(err):
            throw err
        }
    }

    public func refreshIfNeeded(baseUrl: String? = nil, leewaySecs: Int64 = 30) async -> String? {
        let current = sessionStore.load()
        let cleanToken = current.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { return nil }

        let targetBase = baseUrl ?? current.serverUrl
        if let baseUrl {
            let normReq = ServerEnvironment.normalizeKey(baseUrl)
            let normStored = ServerEnvironment.normalizeKey(current.serverUrl)
            if !normReq.isEmpty && !normStored.isEmpty && normReq != normStored {
                return nil
            }
        }

        let needsRefresh = JwtExpirationHelper.isExpiringOrExpired(
            jwt: cleanToken,
            expiresAtSecs: current.expiresAtSecs,
            leewaySecs: leewaySecs
        )
        guard needsRefresh else {
            return cleanToken
        }
        guard let rt = current.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines), !rt.isEmpty else {
            return cleanToken
        }

        do {
            let refreshed = try await refreshAfter401(baseUrl: targetBase, failedAccessToken: cleanToken)
            return refreshed.accessToken
        } catch {
            let after = sessionStore.load()
            if ServerEnvironment.normalizeKey(after.serverUrl) != ServerEnvironment.normalizeKey(targetBase) {
                return nil
            }
            let afterToken = after.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            return afterToken.isEmpty ? nil : afterToken
        }
    }

    public func logout(allSessions: Bool = false) async {
        let current = sessionStore.load()
        let token = current.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let rt = current.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty || (rt?.isEmpty == false) {
            _ = await api.logout(
                baseUrl: current.serverUrl,
                authJwt: token.isEmpty ? nil : token,
                refreshToken: rt,
                allSessions: allSessions
            )
        }
        sessionStore.clearAuth()
        await callbacks.notifyInvalidated()
    }

    private static func isPermanentAuthFailure(_ error: Error) -> Bool {
        if case let PokerApiError.http(statusCode, _) = error {
            return statusCode == 401 || statusCode == 403
        }
        return false
    }
}

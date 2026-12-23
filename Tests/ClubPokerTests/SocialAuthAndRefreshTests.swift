import CryptoKit
import Foundation
import Network
import Security
import XCTest
@testable import ClubPoker
@testable import ClubPokerCore

final class SocialAuthAndRefreshTests: XCTestCase {

    // MARK: - 1. Auth Providers & Social Endpoints Contract

    func testAuthProvidersAndSocialEndpointsContract() async throws {
        let recorded = SocialLockedBox<[SocialMockRequest]>([])

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }

            switch (req.method, req.path) {
            case ("GET", "/v1/auth/providers"):
                let json = """
                {
                  "dev_login_enabled": true,
                  "google": {
                    "enabled": true,
                    "client_id": "web-id.apps.googleusercontent.com",
                    "ios_client_id": "ios-id.apps.googleusercontent.com",
                    "android_client_id": "android-id.apps.googleusercontent.com",
                    "redirect_uri": "https://api.example.com/v1/auth/google/callback",
                    "scopes": ["openid", "email", "profile"]
                  },
                  "apple": {
                    "enabled": true,
                    "service_id": "com.example.clubpoker.signin",
                    "bundle_id": "com.example.clubpoker",
                    "redirect_uri": "https://api.example.com/v1/auth/apple/callback",
                    "scopes": ["name", "email"]
                  },
                  "facebook": {
                    "enabled": true,
                    "app_id": "9988776655",
                    "redirect_uri": "https://api.example.com/v1/auth/facebook/callback",
                    "oauth_supported": true,
                    "limited_login_supported": true,
                    "scopes": ["public_profile", "email"]
                  }
                }
                """
                return SocialMockResponse(status: 200, body: Data(json.utf8))

            case ("POST", "/v1/auth/google"):
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"g-access","expires_at_secs":1765500900,"refresh_token":"rt_g1","refresh_expires_at_secs":1768092900,"session_id":"sess_g1","user_id":101,"display_name":"GoogleUser","age_verified_18_plus":false,"is_new_user":true,"provider":"google"}"#.utf8)
                )

            case ("POST", "/v1/auth/apple"):
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"a-access","expires_at_secs":1765500900,"refresh_token":"rt_a1","refresh_expires_at_secs":1768092900,"session_id":"sess_a1","user_id":102,"display_name":"AppleUser","age_verified_18_plus":true,"is_new_user":false,"provider":"apple"}"#.utf8)
                )

            case ("POST", "/v1/auth/facebook"):
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"fb-access","expires_at_secs":1765500900,"refresh_token":"rt_fb1","refresh_expires_at_secs":1768092900,"session_id":"sess_fb1","user_id":103,"display_name":"FbUser","age_verified_18_plus":false,"is_new_user":true,"provider":"facebook"}"#.utf8)
                )

            case ("POST", "/v1/auth/refresh"):
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"refreshed-access","expires_at_secs":1765501800,"refresh_token":"rt_2","refresh_expires_at_secs":1768093800,"session_id":"sess_a1","user_id":102,"display_name":"AppleUser","age_verified_18_plus":true,"is_new_user":false,"provider":"apple"}"#.utf8)
                )

            case ("POST", "/v1/auth/logout"):
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"logged_out":true,"revoked_sessions":1}"#.utf8)
                )

            default:
                return SocialMockResponse(status: 404, body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"

        let providers = try await api.getAuthProviders(baseUrl: base).get()
        XCTAssertTrue(providers.devLoginEnabled)
        XCTAssertTrue(providers.google.enabled)
        XCTAssertEqual("ios-id.apps.googleusercontent.com", providers.google.iosClientId)
        XCTAssertEqual("web-id.apps.googleusercontent.com", providers.google.clientId)
        XCTAssertTrue(providers.apple.enabled)
        XCTAssertEqual("com.example.clubpoker", providers.apple.bundleId)
        XCTAssertTrue(providers.facebook.enabled)
        XCTAssertEqual("9988776655", providers.facebook.appId)
        XCTAssertTrue(providers.facebook.oauthSupported)

        let gAuth = try await api.googleSignIn(
            baseUrl: base,
            code: "g-code",
            codeVerifier: "g-verifier",
            redirectUri: "com.googleusercontent.apps.ios-id:/oauthredirect",
            clientId: "ios-id.apps.googleusercontent.com",
            nonce: "g-nonce"
        ).get()
        XCTAssertEqual("g-access", gAuth.accessToken)
        XCTAssertEqual("rt_g1", gAuth.refreshToken)
        XCTAssertEqual("sess_g1", gAuth.sessionId)
        XCTAssertEqual("google", gAuth.provider)
        let gBody = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/auth/google" }!.body)
        XCTAssertEqual("g-code", gBody.optString("code"))
        XCTAssertEqual("g-verifier", gBody.optString("code_verifier"))
        XCTAssertEqual("ios-id.apps.googleusercontent.com", gBody.optString("client_id"))

        let aAuth = try await api.appleSignIn(
            baseUrl: base,
            idToken: "apple-id-jwt",
            authorizationCode: "apple-auth-code",
            clientId: "com.example.clubpoker",
            nonce: "apple-raw-nonce",
            fullName: "Ada Lovelace"
        ).get()
        XCTAssertEqual("a-access", aAuth.accessToken)
        XCTAssertEqual("apple", aAuth.provider)
        let aBody = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/auth/apple" }!.body)
        XCTAssertEqual("apple-id-jwt", aBody.optString("id_token"))
        XCTAssertEqual("apple-auth-code", aBody.optString("authorization_code"))
        XCTAssertEqual("apple-raw-nonce", aBody.optString("nonce"))
        XCTAssertEqual("Ada Lovelace", aBody.optString("full_name"))

        let fbAuth = try await api.facebookSignIn(
            baseUrl: base,
            code: "fb-code",
            codeVerifier: "fb-verifier",
            redirectUri: "https://api.example.com/v1/auth/facebook/callback"
        ).get()
        XCTAssertEqual("fb-access", fbAuth.accessToken)
        XCTAssertEqual("facebook", fbAuth.provider)

        let refreshed = try await api.refreshSession(baseUrl: base, refreshToken: "rt_a1").get()
        XCTAssertEqual("refreshed-access", refreshed.accessToken)
        XCTAssertEqual("rt_2", refreshed.refreshToken)
        XCTAssertEqual(1765501800, refreshed.expiresAtSecs)

        let logoutResp = try await api.logout(
            baseUrl: base,
            authJwt: "refreshed-access",
            refreshToken: "rt_2",
            allSessions: false
        ).get()
        XCTAssertTrue(logoutResp.loggedOut)
        XCTAssertEqual(1, logoutResp.revokedSessions)
        let logoutReq = recorded.value.last { $0.path == "/v1/auth/logout" }!
        XCTAssertEqual("Bearer refreshed-access", logoutReq.authorization)
        let logoutJson = try MiniJson.parseObject(logoutReq.body)
        XCTAssertEqual("rt_2", logoutJson.optString("refresh_token"))
        XCTAssertEqual(false, logoutJson.optBool("all_sessions"))
    }

    // MARK: - 2. Keychain Storage & Legacy UserDefaults Migration

    func testKeychainTokenStorageAndLegacyUserDefaultsMigration() throws {
        let suiteName = "clubpoker.keychain.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Probe whether the test host has Keychain entitlements (unsigned CODE_SIGNING_ALLOWED=NO
        // simulator builds return errSecMissingEntitlement / -34018).
        let probeService = "com.example.clubpoker.tests.probe.\(UUID().uuidString)"
        let probeQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: probeService,
            kSecAttrAccount as String: "probe",
            kSecValueData as String: Data("ok".utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let probeStatus = SecItemAdd(probeQuery as CFDictionary, nil)
        if probeStatus == errSecSuccess {
            SecItemDelete([
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: probeService,
                kSecAttrAccount as String: "probe",
            ] as CFDictionary)
        }

        // Legacy UserDefaults migration assertions run even without Keychain entitlements.
        let serverUrl = "http://127.0.0.1:8443"
        let runMigrationAssertions: (any TokenStorage) -> Void = { storage in
            defaults.set(serverUrl, forKey: "club_poker.server_url")
            defaults.set("legacy-jwt-token", forKey: "club_poker.access_token")
            defaults.set(Int64(55), forKey: "club_poker.user_id")
            defaults.set("LegacyUser", forKey: "club_poker.display_name")
            defaults.set(true, forKey: "club_poker.age_verified")

            let store = SessionStore(defaults: defaults, tokenStorage: storage)
            let scope = store.serverScopeKey(serverUrl)

            let migrated = store.load()
            XCTAssertEqual("legacy-jwt-token", migrated.accessToken)
            XCTAssertEqual(55, migrated.userId)
            XCTAssertNil(defaults.string(forKey: "club_poker.access_token"), "Legacy UserDefaults token must be cleared after migration")
            XCTAssertEqual("legacy-jwt-token", storage.loadTokens(scopeKey: scope)?.accessToken)

            // Saving new session persists tokens in tokenStorage, never in UserDefaults
            store.save(
                UserSession(
                    serverUrl: serverUrl,
                    accessToken: "new-jwt",
                    userId: 55,
                    displayName: "LegacyUser",
                    ageVerified: true,
                    refreshToken: "new-rt",
                    expiresAtSecs: 1765500900,
                    refreshExpiresAtSecs: 1768092900,
                    sessionId: "sess-55",
                    provider: "apple"
                )
            )
            XCTAssertNil(defaults.string(forKey: "club_poker.access_token"))
            let reloaded = SessionStore(defaults: defaults, tokenStorage: storage).load()
            XCTAssertEqual("new-jwt", reloaded.accessToken)
            XCTAssertEqual("new-rt", reloaded.refreshToken)
            XCTAssertEqual("sess-55", reloaded.sessionId)
            XCTAssertEqual("apple", reloaded.provider)

            store.clearAuth()
            XCTAssertNil(storage.loadTokens(scopeKey: scope))
            XCTAssertFalse(store.load().isSignedIn)
        }

        if probeStatus == errSecMissingEntitlement {
            runMigrationAssertions(InMemoryTokenStorage())
            throw XCTSkip("Keychain unavailable under unsigned test host (errSecMissingEntitlement / OSStatus \(probeStatus)); legacy UserDefaults migration verified via InMemoryTokenStorage.")
        }

        let serviceName = "com.example.clubpoker.tests.\(UUID().uuidString)"
        let keychain = KeychainTokenStorage(service: serviceName)
        defer {
            keychain.deleteTokens(scopeKey: "scope-a")
            keychain.deleteTokens(scopeKey: "scope-b")
        }

        // Direct KeychainTokenStorage CRUD + scope isolation
        keychain.saveTokens(
            StoredTokenBundle(
                accessToken: "acc-a",
                refreshToken: "rt-a",
                expiresAtSecs: 1000,
                refreshExpiresAtSecs: 2000,
                sessionId: "sess-a"
            ),
            scopeKey: "scope-a"
        )
        keychain.saveTokens(
            StoredTokenBundle(accessToken: "acc-b", refreshToken: "rt-b"),
            scopeKey: "scope-b"
        )
        XCTAssertEqual("acc-a", keychain.loadTokens(scopeKey: "scope-a")?.accessToken)
        XCTAssertEqual("rt-a", keychain.loadTokens(scopeKey: "scope-a")?.refreshToken)
        XCTAssertEqual("sess-a", keychain.loadTokens(scopeKey: "scope-a")?.sessionId)
        XCTAssertEqual("acc-b", keychain.loadTokens(scopeKey: "scope-b")?.accessToken)

        // Update existing Keychain entry
        keychain.saveTokens(StoredTokenBundle(accessToken: "acc-a2", refreshToken: "rt-a2"), scopeKey: "scope-a")
        XCTAssertEqual("acc-a2", keychain.loadTokens(scopeKey: "scope-a")?.accessToken)

        keychain.deleteTokens(scopeKey: "scope-a")
        XCTAssertNil(keychain.loadTokens(scopeKey: "scope-a"))
        XCTAssertEqual("acc-b", keychain.loadTokens(scopeKey: "scope-b")?.accessToken)

        // Legacy UserDefaults migration into Keychain
        let migService = "com.example.clubpoker.tests.mig.\(UUID().uuidString)"
        let migKeychain = KeychainTokenStorage(service: migService)
        let scope = SessionStore(defaults: defaults, tokenStorage: migKeychain).serverScopeKey(serverUrl)
        defer { migKeychain.deleteTokens(scopeKey: scope) }
        runMigrationAssertions(migKeychain)
    }

    // MARK: - 3. Single-Flight Auto 401 Refresh & Single Retry

    func testAuto401RefreshCoalescesConcurrentRequestsAndRetriesOnce() async throws {
        let refreshCount = SocialLockedBox(0)
        let walletCalls = SocialLockedBox(0)

        let api = makeMockApiClient { req in
            switch (req.method, req.path) {
            case ("POST", "/v1/auth/refresh"):
                let count = refreshCount.withLock { val -> Int in
                    val += 1
                    return val
                }
                XCTAssertEqual(1, count, "Single-flight actor must issue at most one /v1/auth/refresh for concurrent 401s")
                Thread.sleep(forTimeInterval: 0.05)
                let body = try? MiniJson.parseObject(req.body)
                XCTAssertEqual("rt-1", body?.optString("refresh_token"))
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"fresh-jwt","expires_at_secs":9999999999,"refresh_token":"rt-2","refresh_expires_at_secs":9999999999,"session_id":"sess-1","user_id":42,"display_name":"Alice","age_verified_18_plus":true,"is_new_user":false,"provider":"google"}"#.utf8)
                )

            case ("GET", "/v1/billing/wallet"):
                walletCalls.withLock { $0 += 1 }
                if req.authorization == "Bearer fresh-jwt" {
                    return SocialMockResponse(
                        status: 200,
                        body: Data(#"{"owner_id":42,"balance_centi_credits":500,"starter_grant_claimed":true,"active_tables":[]}"#.utf8)
                    )
                }
                return SocialMockResponse(status: 401, body: Data(#"{"error":"token_expired","message":"expired"}"#.utf8))

            case ("GET", "/v1/users/me"):
                if req.authorization == "Bearer fresh-jwt" {
                    return SocialMockResponse(
                        status: 200,
                        body: Data(#"{"user_id":42,"display_name":"Alice","age_verified_18_plus":true}"#.utf8)
                    )
                }
                return SocialMockResponse(status: 401, body: Data(#"{"error":"token_expired"}"#.utf8))

            case ("GET", "/v1/clubs"):
                if req.authorization == "Bearer fresh-jwt" {
                    return SocialMockResponse(
                        status: 200,
                        body: Data(#"{"clubs":[]}"#.utf8)
                    )
                }
                return SocialMockResponse(status: 401, body: Data(#"{"error":"token_expired"}"#.utf8))

            default:
                return SocialMockResponse(status: 404, body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let suiteName = "clubpoker.refresh.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let storage = InMemoryTokenStorage()
        let store = SessionStore(defaults: defaults, tokenStorage: storage)
        let base = "http://127.0.0.1:8443"
        store.save(
            UserSession(
                serverUrl: base,
                accessToken: "expired-jwt",
                userId: 42,
                displayName: "Alice",
                ageVerified: true,
                refreshToken: "rt-1",
                sessionId: "sess-1",
                provider: "google"
            )
        )

        let updatedSessions = SocialLockedBox<[UserSession]>([])
        let invalidatedCount = SocialLockedBox(0)
        let coordinator = AuthSessionCoordinator(
            api: api,
            sessionStore: store,
            onSessionUpdated: { session in
                updatedSessions.withLock { $0.append(session) }
            },
            onSessionInvalidated: {
                invalidatedCount.withLock { $0 += 1 }
            }
        )
        api.attachSessionCoordinator(coordinator)

        async let w = api.getWallet(serverUrl: base, token: "expired-jwt")
        async let p = api.getMyProfile(baseUrl: base, authJwt: "expired-jwt")
        async let c = api.listClubs(serverUrl: base, token: "expired-jwt")

        let (walletRes, profileRes, clubsRes) = await (w, p, c)
        XCTAssertEqual(500, try walletRes.get().balanceCentiCredits)
        XCTAssertEqual("Alice", try profileRes.get().displayName)
        XCTAssertEqual(0, try clubsRes.get().count)

        XCTAssertEqual(1, refreshCount.value)
        XCTAssertEqual(0, invalidatedCount.value)
        XCTAssertEqual(1, updatedSessions.value.count)
        XCTAssertEqual("fresh-jwt", store.load().accessToken)
        XCTAssertEqual("rt-2", store.load().refreshToken)

        // Subsequent call passing stale token uses latest rotated token directly without refreshing again
        let walletAgain = try await api.getWallet(serverUrl: base, token: "expired-jwt").get()
        XCTAssertEqual(500, walletAgain.balanceCentiCredits)
        XCTAssertEqual(1, refreshCount.value)
    }

    func testRefreshTransientErrorPreservesTokensAndPermanentErrorClearsSession() async {
        let refreshStatus = SocialLockedBox(503)

        let api = makeMockApiClient { req in
            switch (req.method, req.path) {
            case ("GET", "/v1/billing/wallet"):
                return SocialMockResponse(status: 401, body: Data(#"{"error":"token_expired"}"#.utf8))
            case ("POST", "/v1/auth/refresh"):
                let code = refreshStatus.value
                return SocialMockResponse(status: code, body: Data(#"{"error":"refresh_failed"}"#.utf8))
            default:
                return SocialMockResponse(status: 404, body: Data())
            }
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let suiteName = "clubpoker.refresh.err.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        let base = "http://127.0.0.1:8443"
        store.save(
            UserSession(
                serverUrl: base,
                accessToken: "jwt-1",
                userId: 7,
                displayName: "Bob",
                ageVerified: true,
                refreshToken: "rt-bob"
            )
        )

        let invalidatedCount = SocialLockedBox(0)
        let coordinator = AuthSessionCoordinator(
            api: api,
            sessionStore: store,
            onSessionInvalidated: {
                invalidatedCount.withLock { $0 += 1 }
            }
        )
        api.attachSessionCoordinator(coordinator)

        // 1. Transient 503 must NOT clear tokens or invalidate session
        let transientRes = await api.getWallet(serverUrl: base, token: "jwt-1")
        if case .success = transientRes {
            XCTFail("Expected failure on 503 refresh")
        }
        XCTAssertTrue(store.load().isSignedIn)
        XCTAssertEqual("rt-bob", store.load().refreshToken)
        XCTAssertEqual(0, invalidatedCount.value)

        // 2. Permanent 401 on refresh MUST clear tokens and notify invalidation
        refreshStatus.withLock { $0 = 401 }
        let permRes = await api.getWallet(serverUrl: base, token: "jwt-1")
        if case .success = permRes {
            XCTFail("Expected failure on 401 refresh")
        }
        XCTAssertFalse(store.load().isSignedIn)
        XCTAssertNil(store.load().refreshToken)
        XCTAssertEqual(1, invalidatedCount.value)
    }

    func testInFlightRefreshAbortsWhenSignedOutOrServerSwitchedMidFlight() async throws {
        let suiteName = "clubpoker.inflight.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        let serverA = "https://server-a.example"
        let serverB = "https://server-b.example"
        store.save(
            UserSession(
                serverUrl: serverA,
                accessToken: "jwt-a-1",
                userId: 11,
                displayName: "UserA",
                ageVerified: true,
                refreshToken: "rt-a-1"
            )
        )

        let refreshStarted = DispatchSemaphore(value: 0)
        let releaseRefresh = DispatchSemaphore(value: 0)
        let refreshResponseStatus = SocialLockedBox(200)

        let api = makeMockApiClient { req in
            switch (req.method, req.path) {
            case ("GET", "/v1/billing/wallet"):
                return SocialMockResponse(status: 401, body: Data(#"{"error":"token_expired"}"#.utf8))
            case ("POST", "/v1/auth/refresh"):
                refreshStarted.signal()
                _ = releaseRefresh.wait(timeout: .now() + 5.0)
                let status = refreshResponseStatus.value
                if status == 200 {
                    return SocialMockResponse(
                        status: 200,
                        body: Data(#"{"access_token":"resurrected-jwt-a","expires_at_secs":9999999999,"refresh_token":"rt-a-2","user_id":11,"display_name":"UserA","age_verified_18_plus":true,"is_new_user":false}"#.utf8)
                    )
                }
                return SocialMockResponse(status: status, body: Data(#"{"error":"invalid_refresh_token"}"#.utf8))
            default:
                return SocialMockResponse(status: 404, body: Data())
            }
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let updatedSessions = SocialLockedBox<[UserSession]>([])
        let invalidatedCount = SocialLockedBox(0)
        let coordinator = AuthSessionCoordinator(
            api: api,
            sessionStore: store,
            onSessionUpdated: { updated in
                updatedSessions.withLock { $0.append(updated) }
            },
            onSessionInvalidated: {
                invalidatedCount.withLock { $0 += 1 }
            }
        )
        api.attachSessionCoordinator(coordinator)

        // Case 1: Sign-out + switch to serverB while /v1/auth/refresh is in flight and returns 200
        let task1 = Task {
            await api.getWallet(serverUrl: serverA, token: "jwt-a-1")
        }
        XCTAssertEqual(.success, refreshStarted.wait(timeout: .now() + 3.0))

        store.clearAuth()
        store.saveServerUrl(serverB)
        releaseRefresh.signal()

        let res1 = await task1.value
        if case .success = res1 {
            XCTFail("Expected aborted request after sign-out + server switch")
        }
        XCTAssertFalse(store.load().isSignedIn)
        XCTAssertEqual(serverB, store.load().serverUrl)
        XCTAssertEqual("", store.load().accessToken)
        XCTAssertNil(store.load().refreshToken)
        XCTAssertTrue(updatedSessions.value.isEmpty)
        XCTAssertEqual(0, invalidatedCount.value)

        // Case 2: Re-login into serverB while a stale serverA refresh returns 401 -> must NOT wipe serverB!
        store.save(
            UserSession(
                serverUrl: serverA,
                accessToken: "jwt-a-2",
                userId: 12,
                displayName: "UserA2",
                ageVerified: true,
                refreshToken: "rt-a-2"
            )
        )
        refreshResponseStatus.withLock { $0 = 401 }

        let task2 = Task {
            await api.getWallet(serverUrl: serverA, token: "jwt-a-2")
        }
        XCTAssertEqual(.success, refreshStarted.wait(timeout: .now() + 3.0))

        store.clearAuth()
        store.save(
            UserSession(
                serverUrl: serverB,
                accessToken: "jwt-b-new",
                userId: 99,
                displayName: "UserB",
                ageVerified: true,
                refreshToken: "rt-b-new"
            )
        )
        releaseRefresh.signal()

        let res2 = await task2.value
        if case .success = res2 {
            XCTFail("Expected aborted request after re-login on serverB")
        }
        XCTAssertTrue(store.load().isSignedIn)
        XCTAssertEqual(serverB, store.load().serverUrl)
        XCTAssertEqual("jwt-b-new", store.load().accessToken)
        XCTAssertEqual("rt-b-new", store.load().refreshToken)
        XCTAssertEqual(0, invalidatedCount.value)
    }

    func testCrossServer401DoesNotLeakRefreshTokenOrWipeActiveSession() async {
        let recorded = SocialLockedBox<[SocialMockRequest]>([])
        let serverA = "https://server-a.example"
        let serverB = "https://server-b.example"

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }
            switch (req.host, req.method, req.path) {
            case ("server-a.example", "GET", "/v1/billing/wallet"):
                return SocialMockResponse(status: 401, body: Data(#"{"error":"unauthorized"}"#.utf8))
            case ("server-a.example", "POST", "/v1/auth/refresh"):
                return SocialMockResponse(status: 401, body: Data(#"{"error":"invalid_refresh_token"}"#.utf8))
            default:
                return SocialMockResponse(status: 404, body: Data())
            }
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let suiteName = "clubpoker.crossserver.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        store.save(
            UserSession(
                serverUrl: serverB,
                accessToken: "jwt-b",
                userId: 200,
                displayName: "ServerBUser",
                ageVerified: true,
                refreshToken: "rt-b"
            )
        )

        let invalidatedCount = SocialLockedBox(0)
        let coordinator = AuthSessionCoordinator(
            api: api,
            sessionStore: store,
            onSessionInvalidated: {
                invalidatedCount.withLock { $0 += 1 }
            }
        )
        api.attachSessionCoordinator(coordinator)

        // Stale request targeting serverA with jwt-a while active session belongs to serverB
        let res = await api.getWallet(serverUrl: serverA, token: "jwt-a")
        if case .success = res {
            XCTFail("Expected 401 failure from serverA")
        }

        // Also exercise coordinator directly as defense-in-depth
        do {
            _ = try await coordinator.refreshAfter401(baseUrl: serverA, failedAccessToken: "jwt-a")
            XCTFail("Expected cross-server refreshAfter401 to fail")
        } catch {
            // Expected
        }

        let serverARefreshCalls = recorded.value.filter {
            $0.host == "server-a.example" && $0.path == "/v1/auth/refresh"
        }
        XCTAssertEqual(0, serverARefreshCalls.count, "Must never send Server B's refresh token to Server A")
        XCTAssertEqual("Bearer jwt-a", recorded.value.first { $0.path == "/v1/billing/wallet" }?.authorization)

        let active = store.load()
        XCTAssertTrue(active.isSignedIn)
        XCTAssertEqual(serverB, active.serverUrl)
        XCTAssertEqual("jwt-b", active.accessToken)
        XCTAssertEqual("rt-b", active.refreshToken)
        XCTAssertEqual(0, invalidatedCount.value)
    }

    // MARK: - 4. WebSocket Dynamic Token Provider on Expired JWT & Resync

    @MainActor
    func testWebSocketResolvesFreshJwtWhenExpiredAndOnResync() async throws {
        let server = try SocialLoopbackWebSocketServer()
        defer { server.close() }
        let baseUrl = try await server.start()

        let api = makeMockApiClient { req in
            if req.method == "POST", req.path == "/v1/auth/refresh" {
                return SocialMockResponse(
                    status: 200,
                    body: Data(#"{"access_token":"fresh-ws-jwt","expires_at_secs":9999999999,"refresh_token":"rt-ws-2","user_id":9,"display_name":"WsUser","age_verified_18_plus":true,"is_new_user":false}"#.utf8)
                )
            }
            return SocialMockResponse(status: 404, body: Data())
        }
        defer { SocialMockURLProtocol.clearHandler() }

        let suiteName = "clubpoker.ws.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let expiredJwt = makeJwtWithExp(expSecs: 1000) // clearly in the past
        let store = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        store.save(
            UserSession(
                serverUrl: baseUrl,
                accessToken: expiredJwt,
                userId: 9,
                displayName: "WsUser",
                ageVerified: true,
                refreshToken: "rt-ws-1",
                expiresAtSecs: 1000
            )
        )
        let coordinator = AuthSessionCoordinator(api: api, sessionStore: store)

        let ws = PokerWebSocketClient()
        defer { ws.disconnect() }

        ws.connect(
            baseUrl: baseUrl,
            tableIdOrCode: "55",
            authJwt: expiredJwt,
            tokenProvider: { failedJwt in
                if let failedJwt, !failedJwt.isEmpty {
                    return try? await coordinator.refreshAfter401(baseUrl: baseUrl, failedAccessToken: failedJwt).accessToken
                }
                return await coordinator.refreshIfNeeded(baseUrl: baseUrl)
            }
        )

        try await waitUntil(timeoutSeconds: 3.0) {
            ws.connectionState == .connected && server.receivedFrames.contains(where: Self.isJoinFrame)
        }

        let initialJoins = server.receivedFrames.filter(Self.isJoinFrame)
        let firstJoin = try ProtoCodec.decodeClientEnvelope(initialJoins[0])
        guard case let .join(joinPayload) = firstJoin.payload else {
            return XCTFail("Expected JoinOrResume frame")
        }
        XCTAssertEqual("fresh-ws-jwt", joinPayload.authJwt)

        // Update session to a newly rotated JWT and trigger NeedsSnapshotResync
        store.save(
            UserSession(
                serverUrl: baseUrl,
                accessToken: "rotated-ws-jwt",
                userId: 9,
                displayName: "WsUser",
                ageVerified: true,
                refreshToken: "rt-ws-3",
                expiresAtSecs: 9_999_999_999
            )
        )

        let resyncInner = Data([0x08, 0x01])
        var noticeResync = Data([0x1A, UInt8(resyncInner.count)])
        noticeResync.append(resyncInner)
        var envResync = Data([0x08, 0x02, 0x42, UInt8(noticeResync.count)])
        envResync.append(noticeResync)
        server.sendBinaryFrame(envResync)

        try await waitUntil(timeoutSeconds: 3.0) {
            server.receivedFrames.filter(Self.isJoinFrame).count >= 2
        }

        let allJoins = server.receivedFrames.filter(Self.isJoinFrame)
        let secondJoin = try ProtoCodec.decodeClientEnvelope(allJoins[1])
        guard case let .join(resyncJoin) = secondJoin.payload else {
            return XCTFail("Expected JoinOrResume frame on resync")
        }
        XCTAssertEqual("rotated-ws-jwt", resyncJoin.authJwt)
    }

    private static func isJoinFrame(_ data: Data) -> Bool {
        guard let decoded = try? ProtoCodec.decodeClientEnvelope(data) else { return false }
        if case .join = decoded.payload { return true }
        return false
    }

    // MARK: - 5. PKCE, OAuth URL Construction, CSRF State & AuthFlowReducer

    func testPkceAndOAuthUrlBuildersAndCsrfStateValidation() throws {
        // sha256Hex matches standard SHA-256 hex digest
        XCTAssertEqual(
            "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824",
            OAuthPkceHelper.sha256Hex("hello")
        )

        XCTAssertEqual(
            "com.googleusercontent.apps.12345-ios",
            OAuthPkceHelper.reversedGoogleClientId("12345-ios.apps.googleusercontent.com")
        )

        // Google iOS native client ID path
        let gNative = try OAuthPkceHelper.buildGoogleAuthRequest(
            config: GoogleProviderConfig(
                enabled: true,
                clientId: "web.apps.googleusercontent.com",
                iosClientId: "12345-ios.apps.googleusercontent.com"
            ),
            codeVerifier: "verifier-123",
            state: "csrf-g1",
            rawNonce: "nonce-g1"
        )
        XCTAssertEqual("com.googleusercontent.apps.12345-ios", gNative.callbackScheme)
        XCTAssertEqual("com.googleusercontent.apps.12345-ios:/oauthredirect", gNative.redirectUri)
        XCTAssertEqual("12345-ios.apps.googleusercontent.com", gNative.clientId)
        let gComps = URLComponents(url: gNative.authorizeUrl, resolvingAgainstBaseURL: false)!
        XCTAssertEqual("S256", gComps.queryItems?.first { $0.name == "code_challenge_method" }?.value)
        XCTAssertEqual("csrf-g1", gComps.queryItems?.first { $0.name == "state" }?.value)

        // Google web relay fallback path
        let gRelay = try OAuthPkceHelper.buildGoogleAuthRequest(
            config: GoogleProviderConfig(
                enabled: true,
                clientId: "web.apps.googleusercontent.com",
                iosClientId: nil,
                redirectUri: "https://api.example.com/v1/auth/google/callback"
            ),
            codeVerifier: "v2",
            state: "s2",
            rawNonce: "n2"
        )
        XCTAssertEqual("clubpoker", gRelay.callbackScheme)
        XCTAssertEqual("https://api.example.com/v1/auth/google/callback", gRelay.redirectUri)

        // Facebook PKCE request
        let fbReq = try OAuthPkceHelper.buildFacebookAuthRequest(
            config: FacebookProviderConfig(
                enabled: true,
                appId: "fb-app-1",
                redirectUri: "https://api.example.com/v1/auth/facebook/callback",
                oauthSupported: true
            ),
            serverUrl: "https://api.example.com",
            codeVerifier: "fb-v",
            state: "fb-state",
            rawNonce: "fb-nonce"
        )
        XCTAssertEqual("clubpoker", fbReq.callbackScheme)
        XCTAssertEqual("https://api.example.com/v1/auth/facebook/callback", fbReq.redirectUri)

        // Valid callback
        let okCb = try OAuthPkceHelper.parseOAuthCallback(
            url: URL(string: "clubpoker://auth/facebook?code=auth-code-99&state=fb-state")!,
            expectedState: "fb-state"
        )
        XCTAssertEqual("auth-code-99", okCb.code)

        // CSRF state mismatch rejected
        XCTAssertThrowsError(
            try OAuthPkceHelper.parseOAuthCallback(
                url: URL(string: "clubpoker://auth/facebook?code=auth-code-99&state=wrong-state")!,
                expectedState: "fb-state"
            )
        ) { err in
            XCTAssertEqual(SocialAuthError.invalidState, err as? SocialAuthError)
        }

        // User denied consent -> cancelled
        XCTAssertThrowsError(
            try OAuthPkceHelper.parseOAuthCallback(
                url: URL(string: "clubpoker://auth/google?error=access_denied&state=fb-state")!,
                expectedState: "fb-state"
            )
        ) { err in
            XCTAssertEqual(SocialAuthError.cancelled, err as? SocialAuthError)
        }
    }

    func testAuthFlowReducerPreservesRefreshTokensAndUpgradesAfterAgeConfirm() {
        let auth = AuthResponse(
            accessToken: "jwt-initial",
            userId: 77,
            displayName: "Sam",
            ageVerified: false,
            isNewUser: true,
            expiresAtSecs: 1000,
            refreshToken: "rt-initial",
            refreshExpiresAtSecs: 5000,
            sessionId: "sess-77",
            provider: "apple"
        )
        let outcome = AuthFlowReducer.handleAuthResponse(
            normalizedServerUrl: "http://127.0.0.1:8443",
            auth: auth
        )
        guard case let .requireAgeGate(gate) = outcome, let pending = gate.pendingAgeSession else {
            return XCTFail("Expected age gate")
        }
        XCTAssertEqual("rt-initial", pending.refreshToken)
        XCTAssertEqual("sess-77", pending.sessionId)
        XCTAssertEqual("apple", pending.provider)

        let upgradedAuth = AuthResponse(
            accessToken: "jwt-age18",
            userId: 77,
            displayName: "Sam",
            ageVerified: true,
            isNewUser: false,
            expiresAtSecs: 1900,
            refreshToken: "rt-upgraded",
            refreshExpiresAtSecs: 5900,
            sessionId: "sess-77",
            provider: "apple"
        )
        let upgraded = AuthFlowReducer.applyRefreshedAuth(pending, auth: upgradedAuth)
        XCTAssertTrue(upgraded.ageVerified)
        XCTAssertEqual("jwt-age18", upgraded.accessToken)
        XCTAssertEqual("rt-upgraded", upgraded.refreshToken)
        XCTAssertEqual(1900, upgraded.expiresAtSecs)
    }

    // MARK: - Helpers

    private func makeMockApiClient(
        handler: @escaping @Sendable (SocialMockRequest) -> SocialMockResponse
    ) -> PokerApiClient {
        SocialMockURLProtocol.setHandler(handler)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SocialMockURLProtocol.self]
        return PokerApiClient(session: URLSession(configuration: config))
    }

    private func makeJwtWithExp(expSecs: Int64) -> String {
        let header = OAuthPkceHelper.base64UrlEncode(Data(#"{"alg":"HS256","typ":"JWT"}"#.utf8))
        let payload = OAuthPkceHelper.base64UrlEncode(Data(#"{"sub":9,"exp":\#(expSecs)}"#.utf8))
        return "\(header).\(payload).sig"
    }

    @MainActor
    private func waitUntil(timeoutSeconds: TimeInterval, condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while !condition() {
            if Date() >= deadline {
                XCTFail("Timed out waiting for condition")
                throw CancellationError()
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

private final class SocialLockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ initial: T) {
        self.storage = initial
    }

    var value: T {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    @discardableResult
    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }
}

private struct SocialMockRequest: Sendable {
    let host: String?
    let method: String
    let path: String
    let authorization: String?
    let body: String
}

private struct SocialMockResponse: Sendable {
    let status: Int
    let body: Data
}

private final class SocialMockURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var handler: (@Sendable (SocialMockRequest) -> SocialMockResponse)?

    static func setHandler(_ block: @escaping @Sendable (SocialMockRequest) -> SocialMockResponse) {
        lock.lock()
        handler = block
        lock.unlock()
    }

    static func clearHandler() {
        lock.lock()
        handler = nil
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let active = Self.handler
        Self.lock.unlock()

        guard let active, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let bodyData = readBody(from: request)
        let req = SocialMockRequest(
            host: url.host,
            method: request.httpMethod ?? "GET",
            path: url.path,
            authorization: request.value(forHTTPHeaderField: "Authorization"),
            body: String(data: bodyData, encoding: .utf8) ?? ""
        )
        let resp = active(req)
        let httpResp = HTTPURLResponse(
            url: url,
            statusCode: resp.status,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "application/json",
                "Content-Length": String(resp.body.count),
            ]
        )!
        client?.urlProtocol(self, didReceive: httpResp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: resp.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func readBody(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var out = Data()
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buf.deallocate() }
        while stream.hasBytesAvailable {
            let n = stream.read(buf, maxLength: 4096)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        return out
    }
}

private final class SocialLoopbackWebSocketServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "clubpoker.social.test.ws")
    private let lock = NSLock()
    private var activeConnection: NWConnection?
    private var _receivedFrames: [Data] = []

    var receivedFrames: [Data] {
        lock.lock()
        defer { lock.unlock() }
        return _receivedFrames
    }

    init() throws {
        let params = NWParameters.tcp
        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        params.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)
        self.listener = try NWListener(using: params, on: .any)
    }

    func start() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let resumed = SocialLockedBox(false)
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if let port = self.listener.port?.rawValue {
                        let shouldResume = resumed.withLock { v -> Bool in
                            guard !v else { return false }
                            v = true
                            return true
                        }
                        if shouldResume {
                            continuation.resume(returning: "http://127.0.0.1:\(port)")
                        }
                    }
                case let .failed(error):
                    let shouldResume = resumed.withLock { v -> Bool in
                        guard !v else { return false }
                        v = true
                        return true
                    }
                    if shouldResume {
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.accept(conn)
            }
            listener.start(queue: queue)
        }
    }

    private func accept(_ conn: NWConnection) {
        lock.lock()
        activeConnection = conn
        lock.unlock()
        conn.start(queue: queue)
        receiveNext(on: conn)
    }

    private func receiveNext(on conn: NWConnection) {
        conn.receiveMessage { [weak self] content, context, _, error in
            guard let self else { return }
            if let content, !content.isEmpty {
                let isBinary = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                    .flatMap { $0 as? NWProtocolWebSocket.Metadata }?.opcode == .binary
                if isBinary {
                    self.lock.lock()
                    self._receivedFrames.append(content)
                    self.lock.unlock()
                }
            }
            if error == nil {
                self.receiveNext(on: conn)
            }
        }
    }

    func sendBinaryFrame(_ data: Data) {
        lock.lock()
        let conn = activeConnection
        lock.unlock()
        guard let conn else { return }
        let meta = NWProtocolWebSocket.Metadata(opcode: .binary)
        let ctx = NWConnection.ContentContext(identifier: "ws-binary", metadata: [meta])
        conn.send(content: data, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
    }

    func close() {
        lock.lock()
        let conn = activeConnection
        activeConnection = nil
        lock.unlock()
        conn?.cancel()
        listener.cancel()
    }
}

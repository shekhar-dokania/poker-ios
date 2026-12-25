import AuthenticationServices
import ClubPokerCore
import CryptoKit
import Foundation
import LocalAuthentication
import Security
import UIKit

public enum SocialAuthError: Error, LocalizedError, Equatable, Sendable {
    case cancelled
    case notConfigured(String)
    case invalidState
    case missingCredential(String)
    case providerFailed(String)

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return nil
        case let .notConfigured(msg),
             let .missingCredential(msg),
             let .providerFailed(msg):
            return msg
        case .invalidState:
            return "OAuth state verification failed. Please try signing in again."
        }
    }
}

public struct AppleCredentialPayload: Sendable, Equatable {
    public var identityToken: String?
    public var authorizationCode: String?
    public var rawNonce: String
    public var fullName: String?

    public init(
        identityToken: String?,
        authorizationCode: String?,
        rawNonce: String,
        fullName: String?
    ) {
        self.identityToken = identityToken
        self.authorizationCode = authorizationCode
        self.rawNonce = rawNonce
        self.fullName = fullName
    }
}

public struct OAuthAuthorizationRequest: Sendable, Equatable {
    public var authorizeUrl: URL
    public var callbackScheme: String
    public var redirectUri: String
    public var clientId: String
    public var codeVerifier: String
    public var state: String
    public var rawNonce: String
}

public struct OAuthCallbackResult: Sendable, Equatable {
    public var code: String
    public var state: String
}

public enum OAuthPkceHelper {
    public static func randomUrlSafeString(byteCount: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: max(16, byteCount))
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status == errSecSuccess {
            return base64UrlEncode(Data(bytes))
        }
        return base64UrlEncode(Data((UUID().uuidString + UUID().uuidString).utf8))
    }

    public static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func pkceCodeChallenge(verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64UrlEncode(Data(digest))
    }

    public static func base64UrlEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func reversedGoogleClientId(_ clientId: String) -> String {
        let trimmed = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        return parts.reversed().joined(separator: ".")
    }

    public static func buildGoogleAuthRequest(
        config: GoogleProviderConfig,
        codeVerifier: String = randomUrlSafeString(byteCount: 32),
        state: String = randomUrlSafeString(byteCount: 24),
        rawNonce: String = randomUrlSafeString(byteCount: 24)
    ) throws -> OAuthAuthorizationRequest {
        guard config.enabled else {
            throw SocialAuthError.notConfigured("Google Sign-In is not enabled on this server.")
        }

        let resolvedClientId: String
        let redirectUri: String
        let callbackScheme: String

        if let iosClientId = config.iosClientId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !iosClientId.isEmpty
        {
            let reversed = reversedGoogleClientId(iosClientId)
            resolvedClientId = iosClientId
            callbackScheme = reversed
            redirectUri = "\(reversed):/oauthredirect"
        } else if let webClientId = config.clientId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !webClientId.isEmpty,
                  let relayUri = config.redirectUri?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !relayUri.isEmpty
        {
            resolvedClientId = webClientId
            redirectUri = relayUri
            callbackScheme = "clubpoker"
        } else {
            throw SocialAuthError.notConfigured("Google Sign-In client ID or redirect URI is not configured.")
        }

        let scopeString = config.scopes.isEmpty ? "openid email profile" : config.scopes.joined(separator: " ")
        var comps = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: resolvedClientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopeString),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: rawNonce),
            URLQueryItem(name: "code_challenge", value: pkceCodeChallenge(verifier: codeVerifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        guard let url = comps.url else {
            throw SocialAuthError.notConfigured("Failed to construct Google OAuth URL.")
        }

        return OAuthAuthorizationRequest(
            authorizeUrl: url,
            callbackScheme: callbackScheme,
            redirectUri: redirectUri,
            clientId: resolvedClientId,
            codeVerifier: codeVerifier,
            state: state,
            rawNonce: rawNonce
        )
    }

    public static func buildFacebookAuthRequest(
        config: FacebookProviderConfig,
        serverUrl: String,
        codeVerifier: String = randomUrlSafeString(byteCount: 32),
        state: String = randomUrlSafeString(byteCount: 24),
        rawNonce: String = randomUrlSafeString(byteCount: 24)
    ) throws -> OAuthAuthorizationRequest {
        guard config.enabled,
              let appId = config.appId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !appId.isEmpty
        else {
            throw SocialAuthError.notConfigured("Facebook Sign-In is not enabled on this server.")
        }
        guard config.oauthSupported else {
            throw SocialAuthError.notConfigured("Facebook OAuth is not configured on this server.")
        }

        let cleanServer = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let redirectUri: String
        if let configured = config.redirectUri?.trimmingCharacters(in: .whitespacesAndNewlines), !configured.isEmpty {
            redirectUri = configured
        } else if !cleanServer.isEmpty {
            redirectUri = "\(cleanServer)/v1/auth/facebook/callback"
        } else {
            redirectUri = "clubpoker://auth/facebook"
        }

        let scopeString = config.scopes.isEmpty ? "public_profile,email" : config.scopes.joined(separator: ",")
        var comps = URLComponents(string: "https://www.facebook.com/v21.0/dialog/oauth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: appId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopeString),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkceCodeChallenge(verifier: codeVerifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        guard let url = comps.url else {
            throw SocialAuthError.notConfigured("Failed to construct Facebook OAuth URL.")
        }

        return OAuthAuthorizationRequest(
            authorizeUrl: url,
            callbackScheme: "clubpoker",
            redirectUri: redirectUri,
            clientId: appId,
            codeVerifier: codeVerifier,
            state: state,
            rawNonce: rawNonce
        )
    }

    public static func parseOAuthCallback(url: URL, expectedState: String) throws -> OAuthCallbackResult {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw SocialAuthError.providerFailed("Malformed OAuth callback URL.")
        }
        let items = comps.queryItems ?? []
        var params: [String: String] = [:]
        for item in items {
            if let value = item.value {
                params[item.name] = value
            }
        }

        if let errorCode = params["error"], !errorCode.isEmpty {
            if errorCode == "access_denied" {
                throw SocialAuthError.cancelled
            }
            let desc = params["error_description"] ?? params["error_reason"] ?? errorCode
            throw SocialAuthError.providerFailed(desc)
        }

        guard let returnedState = params["state"], !returnedState.isEmpty, returnedState == expectedState else {
            throw SocialAuthError.invalidState
        }

        guard let code = params["code"]?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else {
            throw SocialAuthError.missingCredential("OAuth callback did not contain an authorization code.")
        }

        return OAuthCallbackResult(code: code, state: returnedState)
    }
}

@MainActor
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<AppleCredentialPayload, Error>?
    private var rawNonce: String = ""
    private var activeController: ASAuthorizationController?

    func signIn() async throws -> AppleCredentialPayload {
        if continuation != nil {
            throw SocialAuthError.providerFailed("Apple Sign-In is already in progress.")
        }
        let nonce = OAuthPkceHelper.randomUrlSafeString(byteCount: 32)
        self.rawNonce = nonce

        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = OAuthPkceHelper.sha256Hex(nonce)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.activeController = controller

        return try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        SocialAuthPresentationAnchor.keyWindow()
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            Task { @MainActor in
                self.finish(with: .failure(SocialAuthError.missingCredential("Invalid Apple credential type.")))
            }
            return
        }

        let identityToken = credential.identityToken.flatMap { String(data: $0, encoding: .utf8) }
        let authCode = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        var fullName: String?
        if let components = credential.fullName {
            let formatted = PersonNameComponentsFormatter.localizedString(from: components, style: .default)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !formatted.isEmpty {
                fullName = formatted
            }
        }

        Task { @MainActor in
            let payload = AppleCredentialPayload(
                identityToken: identityToken,
                authorizationCode: authCode,
                rawNonce: self.rawNonce,
                fullName: fullName
            )
            self.finish(with: .success(payload))
        }
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        Task { @MainActor in
            if let authErr = error as? ASAuthorizationError, authErr.code == .canceled {
                self.finish(with: .failure(SocialAuthError.cancelled))
            } else {
                self.finish(with: .failure(SocialAuthError.providerFailed(error.localizedDescription)))
            }
        }
    }

    private func finish(with result: Result<AppleCredentialPayload, Error>) {
        activeController = nil
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(with: result)
    }
}

@MainActor
final class WebOAuthSessionPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var activeSession: ASWebAuthenticationSession?

    func authenticate(url: URL, callbackURLScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackURLScheme
            ) { [weak self] callbackURL, error in
                Task { @MainActor in
                    self?.activeSession = nil
                    if let callbackURL {
                        continuation.resume(returning: callbackURL)
                        return
                    }
                    if let webErr = error as? ASWebAuthenticationSessionError,
                       webErr.code == .canceledLogin
                    {
                        continuation.resume(throwing: SocialAuthError.cancelled)
                        return
                    }
                    continuation.resume(
                        throwing: SocialAuthError.providerFailed(
                            error?.localizedDescription ?? "Authentication session failed."
                        )
                    )
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.activeSession = session
            if !session.start() {
                self.activeSession = nil
                continuation.resume(throwing: SocialAuthError.providerFailed("Unable to start browser authentication session."))
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        SocialAuthPresentationAnchor.keyWindow()
    }
}

@MainActor
enum SocialAuthPresentationAnchor {
    static func keyWindow() -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }),
           let key = active.windows.first(where: { $0.isKeyWindow }) ?? active.windows.first
        {
            return key
        }
        if let anyWin = scenes.flatMap(\.windows).first {
            return anyWin
        }
        return ASPresentationAnchor()
    }
}

@MainActor
final class SocialAuthService {
    private let api: PokerApiClient
    private let appleCoordinator = AppleSignInCoordinator()
    private let webOAuthPresenter = WebOAuthSessionPresenter()

    init(api: PokerApiClient) {
        self.api = api
    }

    func signInWithApple(baseUrl: String, config: AppleProviderConfig) async throws -> AuthResponse {
        guard config.enabled else {
            throw SocialAuthError.notConfigured("Sign in with Apple is not enabled on this server.")
        }
        let cred = try await appleCoordinator.signIn()
        guard (cred.identityToken?.isEmpty == false) || (cred.authorizationCode?.isEmpty == false) else {
            throw SocialAuthError.missingCredential("Apple did not return an identity token or authorization code.")
        }
        let clientId = config.bundleId ?? Bundle.main.bundleIdentifier
        let res = await api.appleSignIn(
            baseUrl: baseUrl,
            idToken: cred.identityToken,
            authorizationCode: cred.authorizationCode,
            clientId: clientId,
            nonce: cred.rawNonce,
            fullName: cred.fullName,
            displayName: cred.fullName
        )
        return try res.get()
    }

    func signInWithGoogle(baseUrl: String, config: GoogleProviderConfig) async throws -> AuthResponse {
        let req = try OAuthPkceHelper.buildGoogleAuthRequest(config: config)
        let callbackUrl = try await webOAuthPresenter.authenticate(
            url: req.authorizeUrl,
            callbackURLScheme: req.callbackScheme
        )
        let callback = try OAuthPkceHelper.parseOAuthCallback(url: callbackUrl, expectedState: req.state)
        let res = await api.googleSignIn(
            baseUrl: baseUrl,
            code: callback.code,
            codeVerifier: req.codeVerifier,
            redirectUri: req.redirectUri,
            clientId: req.clientId,
            nonce: req.rawNonce
        )
        return try res.get()
    }

    func signInWithFacebook(baseUrl: String, config: FacebookProviderConfig) async throws -> AuthResponse {
        let req = try OAuthPkceHelper.buildFacebookAuthRequest(config: config, serverUrl: baseUrl)
        let callbackUrl = try await webOAuthPresenter.authenticate(
            url: req.authorizeUrl,
            callbackURLScheme: req.callbackScheme
        )
        let callback = try OAuthPkceHelper.parseOAuthCallback(url: callbackUrl, expectedState: req.state)
        let res = await api.facebookSignIn(
            baseUrl: baseUrl,
            code: callback.code,
            codeVerifier: req.codeVerifier,
            redirectUri: req.redirectUri
        )
        return try res.get()
    }
}

final class LAContextBiometricAuthenticator: BiometricAuthenticating, @unchecked Sendable {
    init() {}

    func checkAvailability() -> BiometricAvailability {
        let context = LAContext()
        var err: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) {
            return .available
        }
        guard let laError = err as? LAError else {
            return .temporarilyUnavailable
        }
        switch laError.code {
        case .passcodeNotSet, .biometryNotEnrolled, .biometryNotAvailable:
            return .noCredentialEnrolled
        case .biometryLockout:
            return .temporarilyUnavailable
        default:
            return .temporarilyUnavailable
        }
    }

    func authenticate(reason: String) async -> BiometricAuthResult {
        let context = LAContext()
        var err: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            return Self.mapError(err)
        }
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            return ok ? .succeeded : .failed("Authentication failed. Tap Unlock to try again.", isLockout: false)
        } catch {
            return Self.mapError(error as NSError)
        }
    }

    private static func mapError(_ error: NSError?) -> BiometricAuthResult {
        guard let error else {
            return .failed("Authentication unavailable. Tap Unlock to try again.", isLockout: false)
        }
        if let laError = error as? LAError {
            switch laError.code {
            case .userCancel, .appCancel, .systemCancel:
                return .cancelled
            case .passcodeNotSet, .biometryNotEnrolled, .biometryNotAvailable:
                return .deviceUnsecured
            case .biometryLockout:
                return .failed("Biometrics locked. Tap Unlock to enter your device passcode.", isLockout: true)
            case .authenticationFailed:
                return .failed("Authentication failed. Tap Unlock to try again.", isLockout: false)
            default:
                return .failed("Authentication unavailable. Tap Unlock to try again.", isLockout: false)
            }
        }
        return .failed("Authentication unavailable. Tap Unlock to try again.", isLockout: false)
    }
}

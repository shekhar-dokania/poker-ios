# iOS Security Controls (`poker-ios`)

This document tracks client-side security controls for the Ace Kicker iOS app (`com.shekhardokania.clubpoker`).

## Wave 1 Controls (Implemented)

### 1. Header-Based Tournament WebSocket Auth (`SEC-23`)
- `TournamentLobbyWebSocketClient` sends the bearer JWT solely in the HTTP `Authorization: Bearer <jwt>` upgrade header (`Sources/ClubPokerCore/Data/PokerWebSocketClient.swift`).
- `PokerWebSocketClient.toTournamentWebSocketUrl(baseUrl:tournamentId:inviteCode:)` never places `?token=` in the WebSocket URL query string.
- Note: `TournamentLobbyWebSocketClient` omits the `Authorization` header when the trimmed JWT is empty.

### 2. Sentry Telemetry & Breadcrumb Scrubbing (`SEC-23`)
- `SentrySDK.start` in `Sources/ClubPokerApp/ClubPokerApp.swift` registers both `options.beforeSend` (`SentryScrubber.scrubEvent`) and `options.beforeBreadcrumb` (`SentryScrubber.scrubBreadcrumb`), with `options.sendDefaultPii = false`.
- Pure scrubbing logic lives in `SentryScrubber` (`Sources/ClubPokerCore/Data/PokerApiClient.swift`) and is unit-tested in `ClubPokerTests`.
- Scrubs:
  - `Bearer <token>` and `Bearer%20<token>` values
  - Compact JWT strings (`eyJ...`)
  - Sensitive URL query and fragment parameters (`token`, `access_token`, `refresh_token`, `id_token`, `auth_token`, `jwt`, `invite_code`, `authorization`, `api_key`, `client_secret`, `secret`, `password`, `code`, `sig`, `signature`, `nonce`, `otp`, `otp_code`, `verification_code`, `phone`, `phone_number`, `e164`, `state`)
  - Sensitive dictionary/tag keys (`phone`, `phone_number`, `e164`, `otp`, `otp_code`, `verification_code`, plus token/secret/auth keys)
  - Email addresses and E.164 phone numbers in free text (`scrubText`), always redacting emails before E.164 phones with non-alphanumeric boundaries so subaddressed emails (`alice+12345678@example.com`) and Play Chip deltas (`+1000000`) are handled safely
  - Sensitive request headers (`Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`), cookies (`nil`), event messages, exception values, tags, extras, contexts, and breadcrumb `message`/`data`.
- `DiagnosticBreadcrumbBuffer.sanitize(_:)` delegates to `SentryScrubber.scrubText(_:)` so local issue-report buffers apply the same redactions.

### 2b. Phone OTP Sign-In Hardening
- Phone sign-in (`POST /v1/auth/phone/request` and `POST /v1/auth/phone/verify`) uses server-issued 6-digit OTPs without adding third-party phone SDKs.
- Country selector options are filtered by server-advertised `allowed_country_codes` and hide `+91` when `india_dlt_enabled` is `false`; Debug/Sandbox server URL changes immediately clear `PhoneAuthState` (`step`, `rawPhoneInput`, `otpCode`, `normalizedPhone`, `resendAvailableAt`).
- New phone accounts (`age_verified_18_plus = false`) are routed through `AuthFlowReducer` into the mandatory 18+ Age & Terms Confirmation modal before entering the Lobby.

### 3. StoreKit 2 Account Binding (`SEC-22`)
- `StoreKitBillingService.purchase(sku:session:)` passes `.appAccountToken(StoreKitBillingService.appAccountToken(for: session.userId))` when `session.userId > 0` (`Sources/ClubPokerCore/Data/StoreKitBillingService.swift`).
- Deterministic UUID derivation (for backend cross-verification):
  - Input string: UTF-8 bytes of `"acekicker:user:<userId>"`
  - Hash: `SHA-256`
  - Bytes `0..<16` formatted as RFC 4122 UUID with version nibble `(digest[6] & 0x0F) | 0x50` and variant bits `(digest[8] & 0x3F) | 0x80`.

### 4. Strict App Transport Security & Debug-Only LAN Host (`SEC-27`)
- `NSAllowsLocalNetworking = true` (and the `NSAppTransportSecurity` exception dictionary) has been removed from `Sources/ClubPokerApp/Info.plist`, enforcing default iOS ATS (HTTPS / TLS 1.2+) in production.
- `ServerEnvironment.macLanUrl` (`http://192.168.1.158:8443`), its `ServerPreset.lan.url` return value, and its `presetFor(_:)` case are wrapped in `#if DEBUG` (`Sources/ClubPokerCore/Data/ServerEnvironment.swift`) so the private LAN endpoint is excluded from staging and App Store release binaries.

### 5. Universal Link Host Allowlist (`SEC-27`)
- All link extractors in `Sources/ClubPokerCore/Domain/ClubGovernance.swift` (`extractClubInviteCode`, `extractTournamentInviteCode`, `extractTableRoomCode`, `extractSharedHandSlug`) share strict `URLComponents` validation:
  - HTTPS Universal Links in Release builds allow only `acekicker.app` and `api.acekicker.app` on default port (`nil` or `443`).
  - `CLUBPOKER_SANDBOX_BUILD` additionally allows `staging.acekicker.app` and `staging-api.acekicker.app`.
  - `DEBUG` additionally allows `staging.acekicker.app`, `staging-api.acekicker.app`, and `http://` only for `127.0.0.1` / `localhost`.
  - Custom app schemes `clubpoker://` and `acekicker://` remain supported for exact single-segment routes.
  - Rejects URL userinfo (`user:pass@`), backslashes, `%2f`/`%5c` encoded separators, `..` traversal, extra path prefixes/segments, non-allowlisted hosts (e.g., `evil.com`, `acekicker.app.evil.com`), and non-HTTPS web schemes outside `DEBUG` loopback.
  - Raw bare club invite codes (8 ASCII alphanumeric characters with no `/`, `:`, `?`, or `#`) and relative `/join/CODE` or `/c/CODE` paths remain supported for manual entry in the Clubs screen.

### 6. OWASP CSV Formula Neutralization (`SEC-31`)
- `escapeCsvCell(_:)` in `Sources/ClubPokerCore/Data/ApiModels.swift` checks `unicodeScalars.first` (so leading `\r\n` grapheme clusters cannot bypass detection), prefixes values starting with `=`, `+`, `-`, `@`, `\t`, or `\r` with `'`, and RFC 4180-quotes values containing `,`, `"`, `\n`, or `\r` (scanning `unicodeScalars`).
- Applied to text cells in `formatCombinedLedgerCsv(_:)` and `formatTournamentResultsCsv(_:includeClubPool:)`. Numeric Play Chips columns (including negative net deltas) remain unquoted numbers.

## Existing Baseline Controls
- Session credentials are stored in Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) via `SessionStore`.
- `PokerApiClient` uses `requestCachePolicy = .reloadIgnoringLocalCacheData` and `urlCache = nil`.
- Local commit-reveal entropy uses `SecRandomCopyBytes` (`ProtoModels.swift`).
- Compliance copy is verified by `python3 scripts/lint_compliance_copy.py --repo ios` (Play Chips, No Cash Value, Club Pool, BB/100).
- **Privacy Manifest (`Sources/ClubPokerApp/PrivacyInfo.xcprivacy`):** Declares `NSPrivacyCollectedDataTypeCrashData` with `NSPrivacyCollectedDataTypeLinked = true` to accurately match `NSPrivacyCollectedDataTypeUserID` and backend `submit_diagnostic_report_handler` `user_id` tagging.
- **CI Hardening (`.github/workflows/ci.yml`):** Enforces least-privilege top-level `permissions: contents: read` and runs a `secret-scan` job using `gitleaks/gitleaks-action@v2` (`fetch-depth: 0`) on every push and pull request.

## Release Archive & Symbolication Controls (`scripts/archive_testflight.sh`)
- **`aps-environment = production` Enforcement:** `Sources/ClubPokerApp/ClubPoker.entitlements` keeps `aps-environment = development` for local Debug builds, while `scripts/archive_testflight.sh` generates a validated `build/TestFlight/Release.entitlements` (`aps-environment = production`), passes it via `CODE_SIGN_ENTITLEMENTS` to `xcodebuild archive`, and verifies the archived `ClubPoker.app` embedded entitlements with `codesign -d --entitlements :-` before `-exportArchive` (aborting if `production` is missing or `development` remains).
- **Sentry dSYM Symbol Upload:** Immediately after `xcodebuild archive` and entitlement verification succeed, `scripts/archive_testflight.sh` uploads `${ARCHIVE_PATH}/dSYMs` to Sentry (`SENTRY_ORG=ace-kicker`, `SENTRY_PROJECT=ace-kicker-ios`) via `sentry-cli debug-files upload` when `SENTRY_AUTH_TOKEN` and `sentry-cli` are present (or fails fast when `REQUIRE_SENTRY_DSYM_UPLOAD=1` is set). Stale archive artifacts are cleaned up after completion unless `KEEP_ARCHIVE=1` is set (retaining `${EXPORT_DIR}` for `EXPORT_ONLY=1`).

## Wave 2 Controls (Implemented — Phase 1)

### 7. Screen-Capture Privacy Guard (`SEC-27`)
- `UserPreferencesStore` persists `tableScreenPrivacy` (`club_poker.prefs.table_screen_privacy`, default `false`) via `setTableScreenPrivacy(_:)`.
- Pure helper `shouldMaskHoleCardsForScreenCapture(isCaptured:privacyEnabled:)` (`Sources/ClubPokerCore/Data/UserPreferencesStore.swift`) returns `isCaptured && privacyEnabled`.
- `TableScreen` initializes `isScreenCaptured` from `UIScreen.main.isCaptured` and observes `UIScreen.capturedDidChangeNotification`.
- When screen capture/recording is active, `TableScreen` displays a compact `"Screen Recording Active"` pill (`table_screen_recording_pill`) in `noticeBannersSlot`.
- When the player enables **"Screen Privacy (Recording Guard)"** in Table Settings and capture is active, hero hole cards are masked with an opaque privacy overlay (blocking peek gestures and clearing `forcedRevealedIndices`) and the hero hand-strength pill is suppressed on the Real-World Felt layout.

### 8. Keychain Install Device Identifier (`X-Device-Id`, `SEC-27`)
- `InstallDeviceIdentity` (`Sources/ClubPokerCore/Data/SessionStore.swift`) generates and persists a random lowercased UUID string in the iOS Keychain (`com.example.clubpoker.device` / `install_device_id`) with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- Retained across normal sign-out (`SessionStore.clearAuth()`) and rotated on account deletion (`DELETE /v1/users/me` success path in `MainNavigationView.deleteMyAccount()`).
- Sent as the `X-Device-Id` HTTP header on `PokerApiClient` requests (`/v1/*` and `/v1/config`) and on `PokerWebSocketClient` / `TournamentLobbyWebSocketClient` upgrade handshakes.

### 9. Native Biometric Authentication Gate
- `BiometricLockController` (`Sources/ClubPokerCore/Domain/AuthState.swift`) gates authenticated sessions (`isSignedIn && ageVerified`) on cold launch and on returning from true `.background` after `>= 60.0s` measured via monotonic `ProcessInfo.processInfo.systemUptime`, bypassing re-prompts when backgrounded `< 60.0s` and never blocking logged-out users or the 18+ age gate.
- `LAContextBiometricAuthenticator` (`Sources/ClubPokerApp/Auth/SocialAuthService.swift`) creates a fresh `LAContext()` per call and evaluates `LAPolicy.deviceOwnerAuthentication` (Face ID / Touch ID / Optic ID with native device passcode fallback), declaring `NSFaceIDUsageDescription` in `Sources/ClubPokerApp/Info.plist`.
- Fails closed in `deviceUnsecured` when neither biometrics nor a device passcode is enrolled (offering Open Settings, Try Again, and Sign Out), guards against `.authenticating` self-trigger loops and stale async completions via `authAttemptToken`, defers cold-launch notification permissions/deep-links/resume actions until unlock, and renders `BiometricLockOverlayView` in a dedicated dark `UIWindow` (`windowLevel = .normal + 50`) without displacing the main key window.

## Deferred Wave 2 Hardening (Planned)
- Apple App Attest device integrity attestation for sensitive endpoints.
- TLS SPKI public-key pinning for `api.acekicker.app` (with safe backup pins and rotation runbook).
- Backend `appAccountToken` verification against StoreKit 2 JWS payloads and App Store Server Notifications V2 subscription revocation handling (`SEC-22`).
- Privacy-preserving `seed_ceremony` verifier update once backend finalizes `SEC-29` proof format.

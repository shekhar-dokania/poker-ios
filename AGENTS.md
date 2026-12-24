# Ace Kicker iOS — Engineering Rules (`AGENTS.md`)

Applies to all work under `poker-ios` (Swift / SwiftUI).

## 1. Hard Repository Constraints
- **Keep target membership strict:** New app/core files live inside existing `.swift` files unless explicitly adding a separate Apple extension target (e.g., `ClubPokerLiveActivityExtension`). Always validate `.pbxproj` edits with `plutil -lint` and `xcodebuild -list` (never use Ruby).
- **macOS disk hygiene:** Always pass `-derivedDataPath /tmp/dd-ios` and `COMPILER_INDEX_STORE_ENABLE=NO` to `xcodebuild`, and immediately run `rm -rf /tmp/dd-ios` when done.

## 2. Product Quality, Visual Craft & Cross-Platform Parity
- Maintain visual, behavioral, and copy parity with `poker-android` using canonical design tokens/components (zero one-off floating cards, drift, or compact-screen clipping across iPhone SE–Pro Max).
- **Complete 6-state UI coverage:** Handle Empty (CTA or auto-hide), Loading, Ideal, Partial/Extreme (long names, 0-hand newcomers, 9-max, `1.2M` stacks), Error/Offline (+ Retry), and Role/Entitlement-Gated states on every screen.
- **Frictionless journeys & outcomes:** Walk all 6 personas, use progressive disclosure (hide contradicting form options), route push taps directly to target tabs with live in-place refresh and clear `N pending` badges, keep copy jargon-free, support value-first discovery before paywalls, and target `>= 99.5%` crash-free sessions.

## 3. Security & Privacy Invariants
- **No tokens in URLs:** Send `Authorization: Bearer <jwt>` headers on HTTP and `URLRequest` WebSocket upgrades (never `?token=` query params).
- **Telemetry scrubbing:** Keep Sentry `beforeSend` and `beforeBreadcrumb` token/URL query scrubbers active.
- **Billing account binding:** Pass deterministic `.appAccountToken(...)` UUID on StoreKit 2 purchases.
- **Transport & links:** Keep ATS strict in production `Info.plist` (no `NSAllowsLocalNetworking`), wrap LAN dev URLs in `#if DEBUG`, and allowlist `acekicker.app` / `api.acekicker.app` on HTTPS Universal Link extractors.
- **Storage & CSV safety:** Keep Keychain storage `ThisDeviceOnly` and apply OWASP CSV formula neutralization (`= + - @ \t \r` prefix `'`, proper quoting) in CSV encoders.
- **Secrets:** Never print, log, or commit secrets or tokens.

## 4. Compliance & Club Pool Privacy
- User-facing copy must strictly use `Play Chips`, `Virtual Chip Win Rate`, `BB/100`, `Prizes`, `Chips In`/`Chips Out`/`Net Delta`, `No Cash Value`, `Club Pool`. Never emit forbidden terms (`rake`, `real money`, `cashout`, `payout`, `settlement`, `withdraw`, `deposit`, `agent`, `union`).
- Show Club Pool totals and Director feeds strictly to Owners/Managers only.

## 5. Quality & Verification Gates
- Run `swift test` (or targeted `xcodebuild` test cleaning `/tmp/dd-ios`) and the compliance copy linter (`0` violations) after edits.
- Confirm `git diff --name-only` shows **0 changes to `project.pbxproj`** and **0 untracked `.swift` files**.
- Keep `contracts/v1/` wire contract goldens at `0` drift with backend/Android.

## 6. Documentation-as-Code (Same-Turn Mandatory)
Update impacted Markdown docs alongside code changes (Markdown files never require `.pbxproj` changes):
- Security controls, release checks (`aps-environment=production`) & deferred items -> `docs/SECURITY.md`
- Quickstart / top-level links -> `README.md`

## 7. Technical & Product Observability, Backward Compatibility, a11y & Supply Chain
- **Technical Observability:** Keep Sentry enabled with `beforeSend`/`beforeBreadcrumb` scrubbing (zero JWTs, auth headers, or `?token=`), release tags, and active Remote Config flag-variant correlation.
- **Product Observability:** Track privacy-safe user funnels and feature adoption (TTFV, invite->join, trial->Pro, push-tap->action, drop-offs) alongside `X-App-Version` / `X-App-Platform` headers.
- **Backward Compatibility & Incremental Evolution:** Evolve notifications, ledger, and table UX incrementally without disrupting existing flows; decode unknown JSON/Protobuf/Remote-Config fields safely with defaults, keep `N`/`N-1` cross-platform parity with Android & backend, handle 5xx/offline states cleanly with retry/idempotency, bound local caches, honor soft/hard Remote Config update gates, and test both `true`/`false` flag paths (with owner & expiry).
- **Accessibility (WCAG 2.2 AA):** Provide VoiceOver `accessibilityLabel`, `>= 44×44 pt` touch targets, `>= 4.5:1` contrast, Dynamic Type support, and non-color secondary cues (suit icons/labels, never color alone).
- **Supply chain & privacy:** Audit SPM dependencies for CVEs, keep Distribution certs/profiles strictly in secret vaults, request minimal permissions, and update Apple Privacy Nutrition Labels when adding SDKs or data fields.

## 8. Release & Communication Discipline
- Never commit, push, or cut store releases without explicit user request.
- After completing verified mobile changes, always build, install, and launch the latest debug build on the user's connected phone(s) automatically (if locked, note that launch was skipped).
- TestFlight uploads (`scripts/archive_testflight.sh`) always attach the processed `VALID` build to `Dealers Beta External` (`ffa16ea2-748b-4bb8-a93d-99f396a22174`) and submit for Beta App Review automatically via `scripts/publish_testflight_external.py` (opt out only with `SKIP_EXTERNAL_BETA=1`).
- Before asking the user for input, briefly state current context/status and what the decision is about.

# Maestro E2E Automation Scaffolds (iOS)

Hands-off Maestro end-to-end flows for **Ace Kicker** iOS (`com.shekhardokania.clubpoker`).

Cross-platform selector parity with Android is tracked in [`../poker-android/docs/UI_TEST_IDS.md`](../../poker-android/docs/UI_TEST_IDS.md).

## 1. Install Maestro CLI

```bash
curl -Ls "https://get.maestro.mobile.dev" | bash
export PATH="$PATH:$HOME/.maestro/bin"
maestro --version
```

Confirm an iOS Simulator is available and booted:

```bash
xcrun simctl list devices available | grep -E "iPhone|Booted"
xcrun simctl boot "iPhone 16" # or your simulator UDID
open -a Simulator
```

## 2. Build & Install the Debug Simulator App

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild build \
  -project ClubPoker.xcodeproj \
  -scheme ClubPoker \
  -sdk iphonesimulator \
  -derivedDataPath /tmp/dd-ios \
  COMPILER_INDEX_STORE_ENABLE=NO \
  CODE_SIGNING_ALLOWED=NO

xcrun simctl install booted /tmp/dd-ios/Build/Products/Debug-iphonesimulator/ClubPoker.app
```

> Release and TestFlight builds strip `--e2e-server-url` completely via `#if DEBUG`. Always run E2E server-URL overrides against a **Debug** simulator build.

## 3. Launch Directly Against a Target Backend

In `#if DEBUG`, `AppCoordinator` parses `CommandLine.arguments` for `--e2e-server-url <http|https URL>` on startup (validating scheme prefix and normalizing via `ServerEnvironment.normalizeAndValidateServerUrl`). If the target URL differs from the previously persisted server, it initializes a clean signed-out `UserSession` for the new server so tokens never leak across environments; relaunching with the **same** URL preserves the existing session.

```bash
# Local backend (iOS Simulator shares macOS loopback directly)
xcrun simctl terminate booted com.shekhardokania.clubpoker || true
xcrun simctl launch booted com.shekhardokania.clubpoker \
  --e2e-server-url "http://127.0.0.1:8443"

# Staging backend
xcrun simctl terminate booted com.shekhardokania.clubpoker || true
xcrun simctl launch booted com.shekhardokania.clubpoker \
  --e2e-server-url "https://staging-api.acekicker.app"
```

> Note: Maestro's `launchApp.arguments` map serializes entries as UserDefaults-style launch arguments rather than raw POSIX flags. Pre-launching with `xcrun simctl launch ... --e2e-server-url <URL>` and running Maestro with `stopApp: false` guarantees `CommandLine.arguments` receives the exact `--e2e-server-url <URL>` pair.

## 4. Run Maestro Flows

### Against local backend (`http://127.0.0.1:8443`)

```bash
xcrun simctl terminate booted com.shekhardokania.clubpoker || true
xcrun simctl launch booted com.shekhardokania.clubpoker \
  --e2e-server-url "http://127.0.0.1:8443"

maestro test maestro/01_auth_and_remote_config.yaml \
  -e E2E_SERVER_URL="http://127.0.0.1:8443" \
  -e E2E_PLAYER_NAME="QaHero"

# Run the entire suite sequentially
for f in maestro/0*.yaml; do
  maestro test "$f" \
    -e E2E_SERVER_URL="http://127.0.0.1:8443" \
    -e E2E_PLAYER_NAME="QaHero"
done
```

### Against staging (`https://staging-api.acekicker.app`)

```bash
xcrun simctl terminate booted com.shekhardokania.clubpoker || true
xcrun simctl launch booted com.shekhardokania.clubpoker \
  --e2e-server-url "https://staging-api.acekicker.app"

maestro test maestro/01_auth_and_remote_config.yaml \
  -e E2E_SERVER_URL="https://staging-api.acekicker.app" \
  -e E2E_PLAYER_NAME="QaHero"
```

### Optional flow environment variables

| Variable | Default | Used By |
| --- | --- | --- |
| `E2E_SERVER_URL` | `http://127.0.0.1:8443` | All flows (reference / pre-launch) |
| `E2E_PLAYER_NAME` | `QaHero` | Auth & dependent flows |
| `E2E_TABLE_CODE` | `""` | `03_live_cash_hand_with_bot.yaml` (optional join code; falls back to Quick Seat) |
| `E2E_TOURNEY_INVITE_CODE` | `""` | `06_tournament_lobby_and_club_pool.yaml` (optional deep link `https://staging-api.acekicker.app/tourney/<code>`) |

## 5. Flow Inventory

1. `01_auth_and_remote_config.yaml` — Wait past `AnimatedSplashOverlay` for `AuthScreen`, verify Dev Sign-In controls and brand header, sign in with `E2E_PLAYER_NAME`, confirm optional 18+ age gate, assert Lobby loads.
2. `02_lobby_stats_and_notifications.yaml` — Open Stats from Lobby card / Open button, navigate back, exercise optional Tournaments toggle, open Notifications bell, tap `All` / `Action Needed` / `Unread` filter chips and optional `Mark all read`, dismiss sheet via `"Done"`.
3. `03_live_cash_hand_with_bot.yaml` — Launch Quick Seat (or join via `E2E_TABLE_CODE`), sit at `table_seat_0` if unseated and confirm buy-in, verify `hole_cards_tray` / `table_pot_label`, accept optional `rit_accept_btn`, exercise Classic mode action buttons (`action_allin_preset`, `action_check_call`, `action_bet_raise`, `action_fold`).
4. `04_background_reconnect_chaos.yaml` — Enter a live table, press Home to background the app, wait briefly, relaunch with `stopApp: false`, confirm the table resumes and `table_conn_banner` clears.
5. `05_stats_free_vs_pro_paywall.yaml` — Navigate to `PlayerStatsScreen`, open `StatsProPaywallSheetView` via `stats_unlock_pass_btn` (or `"Upgrade"` header button), verify Free vs Pro comparison table and optional `stats_trial_btn`.
6. `06_tournament_lobby_and_club_pool.yaml` — Open tournament lobby (via Lobby card or optional invite deep link), verify `tourney_players_tab`, `tourney_register_btn` / `tourney_enter_table_btn` / `tourney_pending_badge` / `tourney_results_card` states cleanly.

## 6. iOS Selector Parity Notes

The following canonical IDs have no matching standalone control in the 6 instrumented iOS files (`AuthScreen.swift`, `LobbyScreen.swift`, `NotificationsSheetView.swift`, `ClubDetailScreen.swift`, `TableScreen.swift`, `RealWorldActionTrayView.swift`):

- `auth_dev_phone_input` — iOS Dev Sign-In uses nickname only (no phone input).
- `nav_tab_lobby`, `nav_tab_clubs`, `nav_tab_history` — iOS uses `NavigationStack` hub-and-spoke layout from `LobbyScreen` (no bottom tab bar).
- `tourney_director_tab` — `TournamentLobbyScreen` renders `directorControlsBar` inline above tabs for Owners/Managers rather than as a separate tab.
- `stats_play_hand_btn` — Not present in `PlayerStatsScreen`.
- `billing_pack_starter` — Lives in `BillingRunwayScreen.swift` (not modified in this Phase 1 scaffold).
- `grievance_submit_btn` — Lives in `GrievanceScreen.swift` (not modified in this Phase 1 scaffold).

## 7. Syntax Validation (No Simulator Required)

```bash
ruby -ryaml -e 'Dir["maestro/*.yaml"].sort.each { |f| YAML.load_stream(File.read(f)); puts "OK: #{f}" }'
```

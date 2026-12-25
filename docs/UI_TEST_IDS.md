# Ace Kicker iOS UI Test ID Catalog

Canonical UI test identifiers in **iOS** (SwiftUI `.accessibilityIdentifier(...)`), aligned with Android's `docs/UI_TEST_IDS.md` (`Modifier.testTag(...)`).

## Wiring Notes

- All identifiers are attached directly to SwiftUI / UIKit controls via `.accessibilityIdentifier(...)`.
- Core table action buttons (`action_fold`, `action_check_call`, `action_bet_raise`) also provide concise `.accessibilityHint(...)` descriptions for VoiceOver users.

## Summary Counts

| Category | Identifiers |
| --- | ---: |
| Auth | 18 |
| Lobby | 10 |
| Table | 12 |
| Tournament | 5 |
| Stats & Billing | 4 |
| Notifications | 4 |
| State Primitives | 8 |

## Auth

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `auth_pending_link_banner` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Shown when account linking requires confirmation. |
| `auth_phone_country_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Phone sign-in country calling-code picker button (`>= 44pt` touch target). |
| `auth_phone_input` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Phone number text field (`.phonePad`, `.telephoneNumber`). |
| `auth_phone_send_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Send SMS verification code button. |
| `auth_phone_otp_input` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | 6-digit OTP verification code input (`.numberPad`, `.oneTimeCode`). |
| `auth_phone_verify_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Verify OTP & sign in button. |
| `auth_phone_resend_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Resend OTP button with wall-clock deadline countdown. |
| `auth_apple_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Sign in with Apple button. |
| `auth_google_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Google Sign-In button. |
| `auth_facebook_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Facebook Login button. |
| `auth_dev_name_input` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Sandbox quick login nickname field (`DEBUG` / dev login enabled). |
| `auth_dev_signin_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Sandbox quick login submit button. |
| `auth_age_confirm_btn` | `Sources/ClubPokerApp/Screens/AuthScreen.swift` | Mandatory 18+ age gate confirm button. |
| `biometric_lock_overlay` | `Sources/ClubPokerApp/ClubPokerApp.swift` | Root biometric lock gate overlay container. |
| `biometric_unlock_btn` | `Sources/ClubPokerApp/ClubPokerApp.swift` | Unlock / Try Again action button (`>= 44pt` touch target). |
| `biometric_settings_btn` | `Sources/ClubPokerApp/ClubPokerApp.swift` | Open Settings button shown when device has no passcode/biometrics enrolled. |
| `biometric_signout_btn` | `Sources/ClubPokerApp/ClubPokerApp.swift` | Sign Out escape-hatch button on biometric lock overlay. |
| `biometric_lock_error` | `Sources/ClubPokerApp/ClubPokerApp.swift` | Error banner shown on biometric cancellation/failure/lockout. |

## Lobby

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `lobby_quick_seat_btn` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Quick Seat action bar button. |
| `lobby_join_code_input` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Join table room code text input. |
| `lobby_join_btn` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Join table confirm button. |
| `lobby_stats_card` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Table Intel stats summary card. |
| `lobby_stats_open_btn` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Opens full stats view. |
| `lobby_tournaments_toggle` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Show all / show less tournaments toggle. |

## Table

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `table_seat_0` .. `table_seat_8` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Seat container for each seat index. |
| `table_sit_confirm_btn` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Sit down / buy-in confirmation button. |
| `table_pot_label` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Current pot pill label. |
| `table_conn_banner` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Reconnecting / disconnected banner. |
| `table_screen_recording_pill` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | `"Screen Recording Active"` pill shown when `UIScreen.main.isCaptured` is `true`. |
| `table_hud_seat_0` .. `table_hud_seat_8` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Opponent stats HUD badge per seat. |
| `table_hand_strength_pill` | `Sources/ClubPokerApp/Components/PeekableHoleCardTrayView.swift` | Hero hand strength label pill. |
| `HoleCardTouchSurface` | `Sources/ClubPokerApp/Components/PeekableHoleCardTrayView.swift` | UIKit peek/drag touch surface for hole cards. |
| `hole_cards_tray` | `Sources/ClubPokerApp/Components/RealWorldActionTrayView.swift` | Real-World Felt hole cards tray. |
| `action_bet_raise` | `Sources/ClubPokerApp/Components/RealWorldActionTrayView.swift` | Radial betting wheel (Real-World Felt); has `.accessibilityHint`. |
| `action_allin_preset` | `Sources/ClubPokerApp/Components/RealWorldActionTrayView.swift` | All-In bet sizing preset button. |
| `rit_accept_btn` | `Sources/ClubPokerApp/Components/RealWorldActionTrayView.swift` | Run It Twice accept button. |
| `intel_tab_<tab>` | `Sources/ClubPokerApp/Screens/TableScreen.swift` | Dynamic tab IDs in opponent intel sheet. |

## Tournament

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `tourney_register_btn` | `Sources/ClubPokerApp/Screens/ClubDetailScreen.swift` | Register / Late Register button. |
| `tourney_enter_table_btn` | `Sources/ClubPokerApp/Screens/ClubDetailScreen.swift` | Enter / Take Seat button. |
| `tourney_players_tab` | `Sources/ClubPokerApp/Screens/ClubDetailScreen.swift` | Players tab button. |
| `tourney_pending_badge` | `Sources/ClubPokerApp/Screens/ClubDetailScreen.swift` | Pending entries count badge. |
| `tourney_results_card` | `Sources/ClubPokerApp/Screens/ClubDetailScreen.swift` | Tournament results summary card. |

## Stats & Billing

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `stats_trial_btn` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Start Pro free trial button. |
| `stats_unlock_pass_btn` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Upgrade / unlock pass button. |
| `stats_pro_subscriptions_section` | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Pro subscriptions container section. |
| Dynamic SKU IDs | `Sources/ClubPokerApp/Screens/LobbyScreen.swift` | Subscription row identifiers passed dynamically. |

## Notifications

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `lobby_notif_bell` | `Sources/ClubPokerApp/Screens/NotificationsSheetView.swift` | Notification bell button. |
| `lobby_notif_badge` | `Sources/ClubPokerApp/Screens/NotificationsSheetView.swift` | Unread count badge. |
| `notif_mark_all_read_btn` | `Sources/ClubPokerApp/Screens/NotificationsSheetView.swift` | Mark all read button. |
| Filter chip IDs | `Sources/ClubPokerApp/Screens/NotificationsSheetView.swift` | Dynamic notification filter chip identifiers. |

## State Primitives

| Test ID | File & Control | Notes |
| --- | --- | --- |
| `state_loading` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.loading` state. |
| `state_empty` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.empty` state. |
| `state_error` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.error` state. |
| `state_offline` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.offline` state. |
| `state_disabled` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.disabled` state. |
| `state_content` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` container in `.content` state. |
| `state_retry_btn` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` Retry action button (`>= 44pt` touch target). |
| `state_cta_btn` | `Sources/ClubPokerCore/Theme/PokerTheme.swift` | `PokerStateCardView` primary CTA button (`>= 44pt` touch target). |

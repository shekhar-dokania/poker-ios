# Ace Kicker — iOS (`poker-ios`)

Native SwiftUI client for **Ace Kicker: Poker with Friends** (`com.shekhardokania.clubpoker`, Team `RNUYCRA6B6`, Apple ID `6846965652`).

> **Full Onboarding, Links & Runbooks:** See [`poker-backend/docs/`](https://github.com/shekhar-dokania/pocker-backend/tree/main/docs) (`ONBOARDING.md`, `LINKS.md`, `RUNBOOKS.md`, `RELEASE_CHECKLIST.md`).

## Build & Install (Simulator)

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project ClubPoker.xcodeproj -scheme ClubPoker -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -derivedDataPath /tmp/ClubPokerSimBuild build
rm -rf /tmp/ClubPokerSimBuild
```

## Build & Install (Physical Device)

Requires `~/.appstoreconnect/clubpoker_asc.env` (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH`):

```bash
source ~/.appstoreconnect/clubpoker_asc.env
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project ClubPoker.xcodeproj -scheme ClubPoker -configuration Debug \
  -destination 'id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/ClubPokerDeviceBuild \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" build
# Install via:
# DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun devicectl device install app --device <DEVICE_UDID> <APP_PATH>
rm -rf /tmp/ClubPokerDeviceBuild
```

## Release to TestFlight

```bash
APP_STORE_RELEASE=1 BUILD_NUMBER=<NEXT_BUILD_NUMBER> ./scripts/archive_testflight.sh
rm -rf ./build/TestFlight
```

**Important:** After upload reaches `VALID`, attach it to **`Dealers Beta External`** and submit for Beta App Review — see `poker-backend/docs/RELEASE_CHECKLIST.md`.

## Notes

- Client-side security controls, Universal Link allowlist, telemetry scrubbing, and release checklist notes live in [`docs/SECURITY.md`](docs/SECURITY.md).
- Universal Links entitlements live in `Sources/ClubPokerApp/ClubPoker.entitlements` (`applinks:acekicker.app`, `applinks:staging.acekicker.app`).
- Always clean `/tmp/ClubPokerSimBuild`, `/tmp/ClubPokerDeviceBuild`, and `./build/TestFlight`.
- Do not commit unrelated dirty `ClubPoker.xcodeproj/xcshareddata/xcschemes/*.xcscheme` changes.

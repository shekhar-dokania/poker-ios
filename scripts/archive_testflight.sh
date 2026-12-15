#!/usr/bin/env bash
set -euo pipefail

# Archive & upload Club Poker (com.shekhardokania.clubpoker) to TestFlight / App Store Connect.
# Usage:
#   ./scripts/archive_testflight.sh                      # TestFlight archive -> locked to Fly Sandbox (club-poker-sandbox.fly.dev)
#   APP_STORE_RELEASE=1 ./scripts/archive_testflight.sh  # App Store Release archive -> locked to Fly Prod (club-poker-backend.fly.dev)
#   BUILD_NUMBER=2 ./scripts/archive_testflight.sh       # Override CFBundleVersion / build number
#   EXPORT_ONLY=1 ./scripts/archive_testflight.sh        # Export .ipa locally instead of uploading

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

ARCHIVE_DIR="${ROOT_DIR}/build/TestFlight"
ARCHIVE_PATH="${ARCHIVE_DIR}/ClubPoker.xcarchive"
EXPORT_DIR="${ARCHIVE_DIR}/Export"
EXPORT_OPTIONS="${ROOT_DIR}/scripts/ExportOptionsTestFlight.plist"

mkdir -p "${ARCHIVE_DIR}"
rm -rf "${ARCHIVE_PATH}" "${EXPORT_DIR}"

EXTRA_BUILD_SETTINGS=()
if [[ "${APP_STORE_RELEASE:-0}" != "1" ]]; then
  echo "==> Target environment: Fly Sandbox (CLUBPOKER_SANDBOX_BUILD)"
  EXTRA_BUILD_SETTINGS+=('OTHER_SWIFT_FLAGS=$(inherited) -DCLUBPOKER_SANDBOX_BUILD')
else
  echo "==> Target environment: Fly Production (club-poker-backend.fly.dev)"
fi
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  EXTRA_BUILD_SETTINGS+=("CURRENT_PROJECT_VERSION=${BUILD_NUMBER}")
fi
if [[ -n "${MARKETING_VERSION:-}" ]]; then
  EXTRA_BUILD_SETTINGS+=("MARKETING_VERSION=${MARKETING_VERSION}")
fi

ASC_ENV_FILE="${HOME}/.appstoreconnect/clubpoker_asc.env"
if [[ -f "${ASC_ENV_FILE}" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "${ASC_ENV_FILE}"
  set +a
fi

AUTH_FLAGS=()
if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
  AUTH_FLAGS+=(
    "-authenticationKeyPath" "${ASC_KEY_PATH}"
    "-authenticationKeyID" "${ASC_KEY_ID}"
    "-authenticationKeyIssuerID" "${ASC_ISSUER_ID}"
  )
fi

echo "==> Archiving ClubPoker (Release, iphoneos, Team RNUYCRA6B6)..."
xcodebuild \
  -project "${ROOT_DIR}/ClubPoker.xcodeproj" \
  -scheme ClubPoker \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "${ARCHIVE_PATH}" \
  -allowProvisioningUpdates \
  ${AUTH_FLAGS[@]+"${AUTH_FLAGS[@]}"} \
  ${EXTRA_BUILD_SETTINGS[@]+"${EXTRA_BUILD_SETTINGS[@]}"} \
  archive

if [[ "${EXPORT_ONLY:-0}" == "1" ]]; then
  LOCAL_PLIST="${ARCHIVE_DIR}/ExportOptionsLocal.plist"
  sed 's|<string>upload</string>|<string>export</string>|' "${EXPORT_OPTIONS}" > "${LOCAL_PLIST}"
  echo "==> Exporting local App Store IPA to ${EXPORT_DIR}..."
  xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist "${LOCAL_PLIST}" \
    -allowProvisioningUpdates \
    ${AUTH_FLAGS[@]+"${AUTH_FLAGS[@]}"}
  echo "==> Export complete: ${EXPORT_DIR}"
else
  echo "==> Uploading archive to App Store Connect / TestFlight..."
  xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist "${EXPORT_OPTIONS}" \
    -allowProvisioningUpdates \
    ${AUTH_FLAGS[@]+"${AUTH_FLAGS[@]}"}
  echo "==> Upload complete! Check App Store Connect -> TestFlight for Ace Kicker: Poker with Friends (Apple ID 6846965652)."
fi

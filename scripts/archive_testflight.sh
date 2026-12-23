#!/usr/bin/env bash
set -euo pipefail

# Archive & upload Club Poker (com.shekhardokania.clubpoker) to TestFlight / App Store Connect.
# Usage:
#   ./scripts/archive_testflight.sh                      # TestFlight archive -> locked to Staging (staging-api.acekicker.app)
#   APP_STORE_RELEASE=1 ./scripts/archive_testflight.sh  # App Store Release archive -> locked to Prod (api.acekicker.app)
#   BUILD_NUMBER=2 ./scripts/archive_testflight.sh       # Override CFBundleVersion / build number
#   EXPORT_ONLY=1 ./scripts/archive_testflight.sh        # Export .ipa locally instead of uploading
#   KEEP_ARCHIVE=1 ./scripts/archive_testflight.sh       # Retain ClubPoker.xcarchive after completion
#   REQUIRE_SENTRY_DSYM_UPLOAD=1 ./scripts/archive_testflight.sh # Fail if sentry-cli or SENTRY_AUTH_TOKEN is missing

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

ARCHIVE_DIR="${ROOT_DIR}/build/TestFlight"
ARCHIVE_PATH="${ARCHIVE_DIR}/ClubPoker.xcarchive"
EXPORT_DIR="${ARCHIVE_DIR}/Export"
EXPORT_OPTIONS="${ROOT_DIR}/scripts/ExportOptionsTestFlight.plist"
SOURCE_ENTITLEMENTS="${ROOT_DIR}/Sources/ClubPokerApp/ClubPoker.entitlements"
RELEASE_ENTITLEMENTS="${ARCHIVE_DIR}/Release.entitlements"
SENTRY_ORG="${SENTRY_ORG:-ace-kicker}"
SENTRY_PROJECT="${SENTRY_PROJECT:-ace-kicker-ios}"

mkdir -p "${ARCHIVE_DIR}"
rm -rf "${ARCHIVE_PATH}" "${EXPORT_DIR}" "${RELEASE_ENTITLEMENTS}"

echo "==> Generating release entitlements with aps-environment=production..."
sed 's|<string>development</string>|<string>production</string>|g' "${SOURCE_ENTITLEMENTS}" > "${RELEASE_ENTITLEMENTS}"
plutil -lint "${RELEASE_ENTITLEMENTS}" >/dev/null
if ! grep -q "<string>production</string>" "${RELEASE_ENTITLEMENTS}" || grep -q "<string>development</string>" "${RELEASE_ENTITLEMENTS}"; then
  echo "ERROR: Failed to enforce aps-environment=production in ${RELEASE_ENTITLEMENTS}" >&2
  exit 1
fi

EXTRA_BUILD_SETTINGS=("CODE_SIGN_ENTITLEMENTS=${RELEASE_ENTITLEMENTS}")
if [[ "${APP_STORE_RELEASE:-0}" != "1" ]]; then
  echo "==> Target environment: Fly Sandbox (CLUBPOKER_SANDBOX_BUILD)"
  EXTRA_BUILD_SETTINGS+=('OTHER_SWIFT_FLAGS=$(inherited) -DCLUBPOKER_SANDBOX_BUILD')
else
  echo "==> Target environment: Production (api.acekicker.app)"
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

ARCHIVED_APP="${ARCHIVE_PATH}/Products/Applications/ClubPoker.app"
echo "==> Verifying archived app embedded entitlements (aps-environment=production)..."
EMBEDDED_ENTITLEMENTS="$(codesign -d --entitlements :- "${ARCHIVED_APP}" 2>/dev/null)"
if ! printf '%s\n' "${EMBEDDED_ENTITLEMENTS}" | grep -A1 "<key>aps-environment</key>" | grep -q "<string>production</string>"; then
  echo "ERROR: Archived app is missing aps-environment=production! Aborting before export." >&2
  printf '%s\n' "${EMBEDDED_ENTITLEMENTS}" | grep -A1 "<key>aps-environment</key>" >&2 || true
  exit 1
fi
if printf '%s\n' "${EMBEDDED_ENTITLEMENTS}" | grep -A1 "<key>aps-environment</key>" | grep -q "<string>development</string>"; then
  echo "ERROR: Archived app still embeds aps-environment=development! Aborting before export." >&2
  exit 1
fi
echo "==> Verified aps-environment=production in ${ARCHIVED_APP}"

if [[ -n "${SENTRY_AUTH_TOKEN:-}" ]] && command -v sentry-cli >/dev/null 2>&1; then
  echo "==> Uploading dSYMs to Sentry (${SENTRY_ORG}/${SENTRY_PROJECT})..."
  sentry-cli debug-files upload \
    --org "${SENTRY_ORG}" \
    --project "${SENTRY_PROJECT}" \
    "${ARCHIVE_PATH}/dSYMs"
else
  MISSING_REASONS=()
  if [[ -z "${SENTRY_AUTH_TOKEN:-}" ]]; then
    MISSING_REASONS+=("SENTRY_AUTH_TOKEN is unset")
  fi
  if ! command -v sentry-cli >/dev/null 2>&1; then
    MISSING_REASONS+=("sentry-cli is not installed")
  fi
  REASON_MSG="$(IFS=', '; echo "${MISSING_REASONS[*]}")"
  if [[ "${REQUIRE_SENTRY_DSYM_UPLOAD:-0}" == "1" ]]; then
    echo "ERROR: Sentry dSYM upload required (REQUIRE_SENTRY_DSYM_UPLOAD=1) but ${REASON_MSG}." >&2
    exit 1
  else
    echo "WARNING: Skipping Sentry dSYM upload (${REASON_MSG}). Set SENTRY_AUTH_TOKEN and install sentry-cli to upload crash symbols." >&2
  fi
fi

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
  if [[ "${KEEP_ARCHIVE:-0}" != "1" ]]; then
    rm -rf "${ARCHIVE_PATH}" "${RELEASE_ENTITLEMENTS}" "${LOCAL_PLIST}"
  fi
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
  if [[ "${KEEP_ARCHIVE:-0}" != "1" ]]; then
    rm -rf "${ARCHIVE_PATH}" "${EXPORT_DIR}" "${RELEASE_ENTITLEMENTS}"
  fi
fi

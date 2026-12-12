#!/usr/bin/env bash
set -euo pipefail

# Archive & upload Club Poker (com.example.clubpoker) to TestFlight / App Store Connect.
# Usage:
#   ./scripts/archive_testflight.sh                  # Archive + upload to TestFlight (uses CURRENT_PROJECT_VERSION from project)
#   BUILD_NUMBER=2 ./scripts/archive_testflight.sh   # Override CFBundleVersion / build number
#   EXPORT_ONLY=1 ./scripts/archive_testflight.sh    # Export .ipa locally instead of uploading

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

ARCHIVE_DIR="${ROOT_DIR}/build/TestFlight"
ARCHIVE_PATH="${ARCHIVE_DIR}/ClubPoker.xcarchive"
EXPORT_DIR="${ARCHIVE_DIR}/Export"
EXPORT_OPTIONS="${ROOT_DIR}/scripts/ExportOptionsTestFlight.plist"

mkdir -p "${ARCHIVE_DIR}"
rm -rf "${ARCHIVE_PATH}" "${EXPORT_DIR}"

EXTRA_BUILD_SETTINGS=()
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  EXTRA_BUILD_SETTINGS+=("CURRENT_PROJECT_VERSION=${BUILD_NUMBER}")
fi
if [[ -n "${MARKETING_VERSION:-}" ]]; then
  EXTRA_BUILD_SETTINGS+=("MARKETING_VERSION=${MARKETING_VERSION}")
fi

echo "==> Archiving ClubPoker (Release, iphoneos, Team RNUYCRA6B6)..."
xcodebuild \
  -project "${ROOT_DIR}/ClubPoker.xcodeproj" \
  -scheme ClubPoker \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "${ARCHIVE_PATH}" \
  -allowProvisioningUpdates \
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
    -allowProvisioningUpdates
  echo "==> Export complete: ${EXPORT_DIR}"
else
  echo "==> Uploading archive to App Store Connect / TestFlight..."
  xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist "${EXPORT_OPTIONS}" \
    -allowProvisioningUpdates
  echo "==> Upload complete! Check App Store Connect -> TestFlight for Club Poker Private (Apple ID 6846320565)."
fi

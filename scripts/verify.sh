#!/usr/bin/env bash
# ReadDeep verification entry point.
#
#   scripts/verify.sh core    # swift test (fast, macOS)
#   scripts/verify.sh build   # xcodegen + iOS simulator build
#   scripts/verify.sh ui      # build + install + launch + screenshot
#   scripts/verify.sh all     # core + build + ui
#
# The agent sandbox blocks nested sandbox-exec (Swift macros, SwiftPM) and
# pty allocation (XCTest). Flags below are required, not optional.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE="${READDEEP_SIM_UDID:-278C8585-8633-4061-B856-9F7CC235C5C0}"
DERIVED="$ROOT/build/DerivedData"
SCREENS="$ROOT/build/screens"

core() {
  cd "$ROOT"
  swift build --package-path Packages/ReadDeepCore --disable-sandbox
  swift test --package-path Packages/ReadDeepCore --disable-sandbox
}

check_privacy_manifest() {
  local app="$DERIVED/Build/Products/Debug-iphonesimulator/ReadDeep.app"
  local manifest="$app/PrivacyInfo.xcprivacy"
  if [[ ! -f "$manifest" ]]; then
    echo "privacy manifest missing from the app bundle" >&2
    exit 1
  fi
  plutil -lint "$manifest" >/dev/null
  grep -q "NSPrivacyAccessedAPICategoryUserDefaults" "$manifest" || {
    echo "privacy manifest lost the UserDefaults declaration" >&2
    exit 1
  }
  echo "privacy manifest: OK"
}

build() {
  cd "$ROOT/ios"
  xcodegen generate >/dev/null
  xcodebuild -project ReadDeep.xcodeproj -scheme ReadDeep \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$DERIVED" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build
  check_privacy_manifest
}

ui() {
  build
  mkdir -p "$SCREENS"
  xcrun simctl boot "$DEVICE" 2>/dev/null || true
  xcrun simctl install "$DEVICE" "$DERIVED/Build/Products/Debug-iphonesimulator/ReadDeep.app"
  xcrun simctl terminate "$DEVICE" com.readdeep.app 2>/dev/null || true
  xcrun simctl launch "$DEVICE" com.readdeep.app >/dev/null
  # Give the first frame time to settle; 3 s could catch the launch screen.
  sleep 6
  xcrun simctl io "$DEVICE" screenshot "$SCREENS/launch.png" >/dev/null
  echo "screenshot: $SCREENS/launch.png"
  # Note: a manual `-screen voiceReview` launch needs ~12 s to reach the
  # confirmation sheet; a shorter wait screenshots "正在听" instead.
}

case "${1:-all}" in
  core) core ;;
  build) build ;;
  ui) ui ;;
  all) core; build; ui ;;
  *) echo "usage: $0 {core|build|ui|all}" >&2; exit 2 ;;
esac

#!/usr/bin/env bash
# Reports whether the current build can actually run CloudKit.
#
#   bash scripts/cloudkit_ready.sh
#
# Read-only: inspects the built app, entitlements and Info.plist. It never
# touches the network or your CloudKit container.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/DerivedData/Build/Products/Debug-iphonesimulator/ReadDeep.app"
CONTAINER="${READDEEP_CLOUDKIT_CONTAINER:-iCloud.com.readdeep.app}"

echo "ReadDeep CloudKit readiness"
echo "container: $CONTAINER"
echo

if [[ ! -d "$APP" ]]; then
  echo "app: MISSING — run scripts/verify.sh build first"
  exit 1
fi

echo "app: $APP"
plutil -p "$APP/Info.plist" | grep -E 'ReadDeepCloudKit|CFBundleShortVersionString' || true
echo

ENABLED="$(plutil -extract ReadDeepCloudKitEnabled raw "$APP/Info.plist" 2>/dev/null || echo 0)"
if [[ "$ENABLED" != "1" && "$ENABLED" != "true" ]]; then
  echo "status: LOCAL ONLY — ReadDeepCloudKitEnabled is not set in Info.plist"
  echo "next: add the flag + entitlements, then rebuild (docs/cloudkit-dual-device.md)"
  exit 0
fi

echo "codesign entitlements:"
codesign -d --entitlements :- "$APP" 2>/dev/null || echo "(no signature / no entitlements)"
echo

if codesign -d --entitlements :- "$APP" 2>/dev/null | grep -q "$CONTAINER"; then
  echo "status: READY — entitlement present; deploy the schema to Production, then run the two-device manual."
else
  echo "status: BLOCKED — flag is on but the entitlement for $CONTAINER is missing."
  echo "next: set CODE_SIGN_ENTITLEMENTS + a development team, then rebuild."
  exit 2
fi

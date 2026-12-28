#!/bin/bash
# Builds a signed app (team from Local.xcconfig) and installs it on a connected iPad/iPhone.
# Usage: scripts/install-ipad.sh [device name or UDID]   (default: first connected device)
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:-}"
if [ -z "$DEVICE" ]; then
  DEVICE="$(xcrun devicectl list devices 2>/dev/null | awk '/connected|available \(paired\)/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) {print $i; exit}}')"
fi
[ -n "$DEVICE" ] || { echo "No connected device. Plug it in, unlock it and tap Trust."; exit 1; }
BUILD="$(date +%Y%m%d%H%M)"
xcodebuild -quiet -project omega-emu.xcodeproj -scheme omega-emu -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build/dd-device -allowProvisioningUpdates \
  CURRENT_PROJECT_VERSION="$BUILD" build
APP=build/dd-device/Build/Products/Release-iphoneos/omega-emu.app
xcrun devicectl device install app --device "$DEVICE" "$APP"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE_ID"

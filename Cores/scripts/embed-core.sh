#!/bin/bash
# Xcode build phase: build the core and embed it as a signed framework.
set -euo pipefail
FW="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/genesis_plus_gx.framework"
mkdir -p "$FW"
"$SRCROOT/Cores/scripts/build-core.sh" "$PLATFORM_NAME" "$FW/genesis_plus_gx"
install_name_tool -id @rpath/genesis_plus_gx.framework/genesis_plus_gx "$FW/genesis_plus_gx"
cat > "$FW/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>genesis_plus_gx</string>
<key>CFBundleIdentifier</key><string>$PRODUCT_BUNDLE_IDENTIFIER.genesisplusgx</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>$IPHONEOS_DEPLOYMENT_TARGET</string>
</dict></plist>
PLIST
# License texts shown in Settings.
RES="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
cp "$SRCROOT/LICENSE" "$RES/Omega-LICENSE.txt"
cp "$SRCROOT/Cores/Genesis-Plus-GX/LICENSE.txt" "$RES/GenesisPlusGX-LICENSE.txt"
cp "$SRCROOT/Packages/OmegaKit/Sources/CLzma/sdk/LICENSE-lzma-sdk.txt" "$RES/LZMA-SDK-LICENSE.txt"
if [ "${CODE_SIGNING_ALLOWED:-YES}" = YES ]; then
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$FW"
fi

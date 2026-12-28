#!/bin/bash
# Builds an unsigned IPA, to be signed on the device or with another tool.
# Output: build/omega-emu-v<version>-<dd.mm.yyyy>-<hh.mm>.ipa and a .zip of it beside it.
# The build number (CFBundleVersion) is the timestamp, shown in the app's Settings.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(sed -n 's/.*MARKETING_VERSION = \([0-9.]*\);.*/\1/p' omega-emu.xcodeproj/project.pbxproj | head -1)"
BUILD="$(date +%Y%m%d%H%M)"
# Czech order (day.month.year); time uses a dot instead of a colon, which Finder shows as a slash.
NAME="omega-emu-v$VERSION-${BUILD:6:2}.${BUILD:4:2}.${BUILD:0:4}-${BUILD:8:2}.${BUILD:10:2}"
xcodebuild -quiet -project omega-emu.xcodeproj -scheme omega-emu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$BUILD" build
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/Payload"
cp -R build/dd/Build/Products/Release-iphoneos/omega-emu.app "$STAGE/Payload/"
rm -f "build/$NAME.ipa" "build/$NAME.zip"
(cd "$STAGE" && zip -qry "$OLDPWD/build/$NAME.ipa" Payload)
(cd build && zip -q "$NAME.zip" "$NAME.ipa")
echo "$PWD/build/$NAME.ipa"
echo "$PWD/build/$NAME.zip"

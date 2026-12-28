#!/bin/bash
# Builds an unsigned IPA, to be signed on the device or with another tool.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -quiet -project omega-emu.xcodeproj -scheme omega-emu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/Payload"
cp -R build/dd/Build/Products/Release-iphoneos/omega-emu.app "$STAGE/Payload/"
rm -f build/omega-emu.ipa
(cd "$STAGE" && zip -qry "$OLDPWD/build/omega-emu.ipa" Payload)
echo "$PWD/build/omega-emu.ipa"

#!/bin/bash
# Builds Genesis Plus GX. Usage: build-core.sh iphoneos|iphonesimulator|macosx [output]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SDK="${1:-iphoneos}"
OUT="${2:-$ROOT/build/cores/$SDK/genesis_plus_gx_libretro.dylib}"
case "$SDK" in
  iphoneos)        TARGET="arm64-apple-ios17.0" ;;
  iphonesimulator) TARGET="arm64-apple-ios17.0-simulator" ;;
  macosx)          TARGET="arm64-apple-macos14.0" ;;
  *) echo "unknown SDK $SDK" >&2; exit 1 ;;
esac
SYSROOT="$(xcrun --sdk "$SDK" --show-sdk-path)"
CC="$(xcrun --sdk "$SDK" -f clang) -target $TARGET -isysroot $SYSROOT"
# The core's Makefile writes objects beside the sources, so build in a per-SDK copy.
WORK="$ROOT/build/work/$SDK"
mkdir -p "$WORK" "$(dirname "$OUT")"
rsync -a --exclude .git "$ROOT/Cores/Genesis-Plus-GX/" "$WORK/"
env -u SDKROOT make -C "$WORK" -f Makefile.libretro -j8 platform=osx \
  CC="$CC" CXX="$CC" LD="$CC" MINVERSION= ARCHFLAGS= >"$WORK/build.log" 2>&1 \
  || { tail -30 "$WORK/build.log" >&2; exit 1; }
cp "$WORK/genesis_plus_gx_libretro.dylib" "$OUT"

#!/bin/bash
# Builds the desktop app for a Mac: desktop/release/Carrier Desktop.app, signed by macos/sign-app.sh, and its disk image.
# Usage: scripts/build-desktop-mac.sh --engine <dir> --arch arm64|x86_64 --out <file.dmg>
# --engine is the folder build-engine-aot.sh made for that architecture, or Contents/Resources/engine of a Carrier.app.
# It is signed ad hoc unless CARRIER_SIGN_IDENTITY says who signs.
set -euo pipefail
cd "$(dirname "$0")/.."
ENGINE="" ARCH="" OUT=""
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || { echo "error: $1 needs a value" >&2; exit 1; }
  case "$1" in
    --engine) ENGINE="$2" ;;
    --arch) ARCH="$2" ;;
    --out) OUT="$2" ;;
    *) echo "usage: $0 --engine <dir> --arch arm64|x86_64 --out <file.dmg>" >&2; exit 1 ;;
  esac
  shift 2
done
case "$ARCH" in arm64) MADE=mac-arm64 ELECTRON=arm64 ;; x86_64) MADE=mac ELECTRON=x64 ;; *) echo "error: --arch '$ARCH' is not arm64 or x86_64" >&2; exit 1 ;; esac
[ -n "$OUT" ] || { echo "error: --out is missing" >&2; exit 1; }
[ -x "$ENGINE/carrier" ] || { echo "error: '$ENGINE' has no carrier: is it the output of build-engine-aot.sh?" >&2; exit 1; }
[ "$(lipo -archs "$ENGINE/carrier")" = "$ARCH" ] || { echo "error: $ENGINE/carrier is not for $ARCH" >&2; exit 1; }
CARRIER_ENGINE_DIR="$(cd "$ENGINE" && pwd -P)"
export CARRIER_ENGINE_DIR
rm -rf desktop/release
pnpm --filter ./desktop build
pnpm --filter ./desktop exec electron-builder --config electron-builder.ts --mac dir "--$ELECTRON" --publish never

# Only the file has another name, so that it can live beside the Mac app in Applications: open, it is Carrier.
APP="desktop/release/Carrier Desktop.app"
mv "desktop/release/$MADE/Carrier.app" "$APP"
macos/sign-app.sh "$APP"
[ "$(lipo -archs "$APP/Contents/MacOS/Carrier")" = "$ARCH" ] || { echo "error: the app is not for $ARCH" >&2; exit 1; }
macos/make-dmg.sh "$APP" "$OUT"

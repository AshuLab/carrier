#!/bin/bash
# Builds the Linux installers of the desktop app, an AppImage and a .deb, into desktop/release.
# Usage: scripts/build-desktop.sh --engine <dir> --arch arm64|x64
# --engine is the folder build-engine-aot.sh made on a Linux machine of that architecture; the packing itself also runs on a Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
ENGINE=""
ARCH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --engine|--arch)
      [ $# -ge 2 ] || { echo "error: $1 needs a value" >&2; exit 1; }
      case "$1" in --engine) ENGINE="$2" ;; --arch) ARCH="$2" ;; esac
      shift 2 ;;
    *) echo "usage: $0 --engine <dir> --arch arm64|x64" >&2; exit 1 ;;
  esac
done
case "$ARCH" in arm64) KIND="ARM aarch64" ;; x64) KIND="x86-64" ;; *) echo "error: --arch '$ARCH' is not arm64 or x64" >&2; exit 1 ;; esac
[ -x "$ENGINE/carrier" ] || { echo "error: '$ENGINE' has no carrier: is it the output of build-engine-aot.sh?" >&2; exit 1; }
case "$(file -b "$ENGINE/carrier")" in ELF*"$KIND"*) ;; *) echo "error: $ENGINE/carrier is not for Linux $ARCH" >&2; exit 1 ;; esac
CARRIER_ENGINE_DIR="$(cd "$ENGINE" && pwd -P)"
export CARRIER_ENGINE_DIR
rm -rf desktop/release
pnpm --filter ./desktop build
pnpm --filter ./desktop exec electron-builder --config electron-builder.ts --linux "--$ARCH" --publish never

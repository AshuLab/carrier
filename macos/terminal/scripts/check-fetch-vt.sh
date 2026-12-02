#!/bin/sh
# Proves fetch-vt.sh over a throwaway copy: an xcframework without its headers is downloaded again, a complete one prints "already there".
# It downloads libghostty-vt once (public, sha256 checked by fetch-vt.sh itself).
set -eu
SRC="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$SRC/fetch-vt.sh" "$TMP/"
cd "$TMP"

# An incomplete framework, as an interrupted or older fetch leaves it: the folder is there, the headers are not.
mkdir -p Vendor/ghostty-vt.xcframework/macos-arm64_x86_64
OUT=$(./fetch-vt.sh)
case "$OUT" in *"already there"*) echo "FAIL: an xcframework without headers was taken as complete"; exit 1 ;; esac
[ -f Vendor/ghostty-vt.xcframework/macos-arm64_x86_64/Headers/module.modulemap ] || { echo "FAIL: the headers are still missing after the fetch"; exit 1; }
echo "ok   an xcframework without headers is fetched again"

OUT=$(./fetch-vt.sh)
[ "$OUT" = "already there" ] || { echo "FAIL: a complete xcframework printed: $OUT"; exit 1; }
echo "ok   a complete xcframework prints \"already there\""

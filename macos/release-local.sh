#!/usr/bin/env bash
# The whole release chain for one architecture on this Mac, in one command (ADR 0087): build, sign, disk image, notarize, staple, check with Gatekeeper.
#   macos/release-local.sh <X.Y.Z>
# It leaves macos/release/Carrier-X.Y.Z[-intel].dmg and its .sha256, and prints both. Nothing is published: that is the workflow's job (docs/releasing.md).
#
# Needed, and checked BEFORE the long build:
#   CARRIER_SIGN_IDENTITY   the "Developer ID Application: ... (TEAMID)" certificate in your keychain, by name or by SHA-1 (`security find-identity -v -p codesigning`).
#   the notary credentials, one of:   CARRIER_NOTARY_PROFILE (made once with `xcrun notarytool store-credentials`)
#                                     or CARRIER_NOTARY_KEY_PATH + CARRIER_NOTARY_KEY_ID + CARRIER_NOTARY_ISSUER.
# CARRIER_ARCH=x86_64 builds the Intel app, as build-app.sh does.
# CARRIER_SKIP_NOTARIZE=1 stops after the signed disk image (no Apple service is called): the identity may then be any certificate, and the Gatekeeper checks are skipped, since they would fail.
# The version is a release's: it gives the app the id of the installed Carrier, so run this on a Mac where that is fine, and never to try something (AGENTS.md).
set -euo pipefail

fail() {
  echo "release-local: $*" >&2
  exit 1
}

[ "$#" -eq 1 ] || { echo "usage: macos/release-local.sh <X.Y.Z>" >&2; exit 2; }
VERSION="$1"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "the version '$VERSION' is not X.Y.Z"
cd "$(dirname "$0")"

case "${CARRIER_ARCH:-}" in "") SUFFIX="" ;; x86_64) SUFFIX="-intel" ;; *) fail "CARRIER_ARCH '${CARRIER_ARCH}' is not x86_64 (or empty)" ;; esac
NOTARIZE=true
[ "${CARRIER_SKIP_NOTARIZE:-}" != 1 ] || NOTARIZE=false

# --- refuse early: nothing here may fail after twenty minutes of compiling for a reason known now ---
IDENTITY="${CARRIER_SIGN_IDENTITY:--}"
if [ "$IDENTITY" = "-" ]; then
  if [ "$NOTARIZE" = true ]; then
    fail "CARRIER_SIGN_IDENTITY is not set (or is '-', ad hoc), and Apple does not notarize an ad hoc signature. Set it to your Developer ID Application certificate (docs/releasing.md, 'Setting up signing'), or set CARRIER_SKIP_NOTARIZE=1 for a signed image with no notarization."
  fi
  echo "release-local: signing ad hoc and not notarizing: this disk image is for trying the chain, not for people" >&2
else
  LISTING="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  MATCHES="$(printf '%s\n' "$LISTING" | grep -F -- "$IDENTITY" || true)"
  [ -n "$MATCHES" ] || fail "no valid code signing identity matches CARRIER_SIGN_IDENTITY in your keychains (security find-identity -v -p codesigning)"
  [ "$(printf '%s\n' "$MATCHES" | wc -l | tr -d ' ')" = 1 ] || fail "CARRIER_SIGN_IDENTITY matches more than one certificate: use the 40-digit SHA-1 of the one you mean"
  if [ "$NOTARIZE" = true ]; then
    case "$MATCHES" in *"Developer ID Application"*) ;; *) fail "CARRIER_SIGN_IDENTITY is not a 'Developer ID Application' certificate: Apple notarizes nothing else (an 'Apple Development' one is for running on your own devices)" ;; esac
  fi
fi
if [ "$NOTARIZE" = true ]; then
  if [ -n "${CARRIER_NOTARY_PROFILE:-}" ]; then
    :
  elif [ -n "${CARRIER_NOTARY_KEY_PATH:-}" ] && [ -n "${CARRIER_NOTARY_KEY_ID:-}" ] && [ -n "${CARRIER_NOTARY_ISSUER:-}" ]; then
    :
  else
    fail "no notary credentials: set CARRIER_NOTARY_PROFILE (xcrun notarytool store-credentials) or CARRIER_NOTARY_KEY_PATH, CARRIER_NOTARY_KEY_ID and CARRIER_NOTARY_ISSUER"
  fi
fi
for tool in codesign hdiutil ditto shasum spctl; do command -v "$tool" >/dev/null || fail "$tool is not here: this script runs on macOS"; done

export CARRIER_SIGN_IDENTITY="$IDENTITY"
OUT="$PWD/release"
DMG="$OUT/Carrier-$VERSION$SUFFIX.dmg"
mkdir -p "$OUT"
rm -f "$DMG" "$DMG.sha256"

echo "release-local: 1/5 build (signs the app inside out with $([ "$IDENTITY" = "-" ] && echo "no identity" || echo "your identity"))"
./build-app.sh "$VERSION"

echo "release-local: 2/5 check the signature"
codesign --verify --deep --strict --verbose=2 Carrier.app

echo "release-local: 3/5 disk image (signed with the same identity)"
./make-dmg.sh "$PWD/Carrier.app" "$DMG"

if [ "$NOTARIZE" = true ]; then
  echo "release-local: 4/5 notarize and staple"
  ./notarize.sh "$DMG"

  echo "release-local: 5/5 what Gatekeeper says"
  spctl -a -t open --context context:primary-signature -vv "$DMG"
  spctl -a -vv Carrier.app
else
  echo "release-local: 4/5 and 5/5 skipped (CARRIER_SKIP_NOTARIZE=1)"
fi

# the checksum the cask and the release carry, over the file as it is now, stapled
(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo
echo "release-local: done"
echo "  $DMG"
echo "  sha256 $(cut -d' ' -f1 "$DMG.sha256")"
echo "The Sparkle signature of this file is the workflow's step (the update key is not on this Mac); it is computed over this stapled file."

#!/usr/bin/env bash
# Signs Carrier.app inside out (ADR 0087): every nested Mach-O first, then Sparkle's code in the order its documentation gives, then the widget extension, then the app.
#   macos/sign-app.sh <path/to/Carrier.app>
# An Electron app (the desktop app) is signed the same way: its helpers are programs that compile JavaScript, so they and the app take desktop/mac.entitlements.
# The widget extension (Contents/PlugIns/FleetActivity.appex) takes FleetActivity.entitlements, with any identity and ad hoc too: macOS draws nothing from an extension without the sandbox.
# CARRIER_SIGN_IDENTITY  the identity: a name or a SHA-1 hash of a certificate in a keychain; "-" (the default) signs ad hoc.
#   A real identity (the Developer ID Application certificate) signs with the hardened runtime, a secure timestamp and Carrier.entitlements, which notarization requires.
#   Ad hoc signs as it always did, with none of the three: that is what a dev build, a fork and a dry run use, and a runtime-hardened ad hoc app could not even load its own Sparkle (library validation).
# CARRIER_SIGN_TIMESTAMP "none" skips the secure timestamp (offline tests only: notarization refuses a signature with no timestamp). Anything else asks Apple's timestamp service.
# CARRIER_SIGN_KEYCHAIN  a keychain file to look the identity up in, when it is not in the search list.
# Never `--deep` to sign: it signs nested code in an order of its own, with the app's options, and Apple deprecates it. `--deep` is only used to verify, at the end.
set -euo pipefail

fail() {
  echo "sign-app: $*" >&2
  exit 1
}

[ "$#" -eq 1 ] || { echo "usage: macos/sign-app.sh <path/to/Carrier.app>" >&2; exit 2; }
APP="${1%/}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ENTITLEMENTS="$HERE/Carrier.entitlements"
WIDGET_ENTITLEMENTS="$HERE/FleetActivity.entitlements"
HELPERS=()
if [ -d "$APP/Contents/Frameworks/Electron Framework.framework" ]; then
  ENTITLEMENTS="$HERE/../desktop/mac.entitlements"
  HELPERS=("$APP"/Contents/Frameworks/Carrier\ Helper*.app)
fi

# Allowlists: the identity and the keychain reach codesign.
IDENTITY="${CARRIER_SIGN_IDENTITY:--}"
if [ "$IDENTITY" != "-" ]; then
  [[ "$IDENTITY" =~ ^[0-9A-Fa-f]{40}$ ]] || [[ "$IDENTITY" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._,:\(\)@\'+-]*$ ]] \
    || fail "CARRIER_SIGN_IDENTITY must be '-', a 40-digit SHA-1 or a certificate name (letters, digits, space and . _ , : ( ) @ ' + -)"
fi
case "${CARRIER_SIGN_TIMESTAMP:-secure}" in
  secure) TIMESTAMP=--timestamp ;;
  none) TIMESTAMP=--timestamp=none ;;
  *) fail "CARRIER_SIGN_TIMESTAMP must be 'secure' or 'none', not '${CARRIER_SIGN_TIMESTAMP}'" ;;
esac
KEYCHAIN_FLAGS=()
if [ -n "${CARRIER_SIGN_KEYCHAIN:-}" ]; then
  [[ "$CARRIER_SIGN_KEYCHAIN" =~ ^[A-Za-z0-9\ ._/+@~-]+$ ]] && [ -f "$CARRIER_SIGN_KEYCHAIN" ] || fail "CARRIER_SIGN_KEYCHAIN is not a keychain file with a plain path"
  KEYCHAIN_FLAGS=(--keychain "$CARRIER_SIGN_KEYCHAIN")
fi

[ -d "$APP" ] && [ -f "$APP/Contents/Info.plist" ] && [ -x "$APP/Contents/MacOS/Carrier" ] || fail "$APP is not a Carrier app bundle"
command -v codesign >/dev/null || fail "codesign is not here: this script runs on macOS"
[ -f "$ENTITLEMENTS" ] || fail "$ENTITLEMENTS is missing"

if [ "$IDENTITY" = "-" ]; then
  REAL=false
  SIGN=(codesign --force --sign -)
  echo "sign-app: signing AD HOC (no identity): fine for a dev build or a fork, not for what is shipped to people" >&2
else
  REAL=true
  SIGN=(codesign --force --sign "$IDENTITY" ${KEYCHAIN_FLAGS[@]+"${KEYCHAIN_FLAGS[@]}"} --options runtime "$TIMESTAMP")
  echo "sign-app: signing with the identity ${IDENTITY} (hardened runtime, timestamp ${CARRIER_SIGN_TIMESTAMP:-secure})"
fi

SIGNED=()
EXTRA=()
# the path is always the last argument
sign() {
  "${SIGN[@]}" ${EXTRA[@]+"${EXTRA[@]}"} "$@"
  SIGNED+=("${!#}")
}

# The Mach-O files of a folder, one per line: `file` tells them from scripts, and prints a second line per slice of a universal one, which is dropped.
macho_files() {
  find "$@" -type f \( -name '*.node' -o -name '*.dylib' -o -name '*.so' -o -perm -u+x \) -print0 \
    | xargs -0 -n 50 file --mime-type | awk -F': ' '/x-mach-binary/ && !/for architecture/ {print $1}'
}

CONTENTS="$APP/Contents"
SPARKLE="$CONTENTS/Frameworks/Sparkle.framework"
WIDGET="$CONTENTS/PlugIns/FleetActivity.appex"

# 1. Every nested Mach-O that is not Sparkle's, the widget extension's or the app's: the engine's native addon, and any dylib or helper another folder brings.
#    They take no entitlements: the app's own file is for the app alone.
while IFS= read -r binary; do
  [ -n "$binary" ] || continue
  case "$binary" in "$SPARKLE"/*|"$CONTENTS/MacOS/Carrier"|"$WIDGET/Contents/MacOS/FleetActivity") continue ;; esac
  case "$binary" in
    "$CONTENTS"/Frameworks/Carrier\ Helper*.app/*) [ "${#HELPERS[@]}" = 0 ] || continue ;; # an Electron helper is signed whole, in step 3
    *.framework/*) continue ;; # a framework is signed whole, in step 3, once its files are
  esac
  sign "$binary"
done < <(macho_files "$CONTENTS" -not -path "$SPARKLE/*")

# 2. Sparkle 2, in the order its documentation gives for a non-sandboxed app: the XPC services, Autoupdate, Updater.app, then the framework.
#    The downloader keeps the entitlements it ships with.
if [ -d "$SPARKLE" ]; then
  B="$SPARKLE/Versions/B"
  [ -d "$B" ] || fail "Sparkle.framework has no Versions/B: this script knows the layout of Sparkle 2"
  [ ! -d "$B/XPCServices/Installer.xpc" ] || sign "$B/XPCServices/Installer.xpc"
  [ ! -d "$B/XPCServices/Downloader.xpc" ] || { EXTRA=(--preserve-metadata=entitlements); sign "$B/XPCServices/Downloader.xpc"; EXTRA=(); }
  [ ! -f "$B/Autoupdate" ] || sign "$B/Autoupdate"
  [ ! -d "$B/Updater.app" ] || sign "$B/Updater.app"
  sign "$SPARKLE"
fi

# 3. Any other framework, whole, after the Mach-O files of its own that step 1 skipped.
if [ -d "$CONTENTS/Frameworks" ]; then
  for framework in "$CONTENTS"/Frameworks/*.framework; do
    [ -d "$framework" ] || continue
    [ "$framework" != "$SPARKLE" ] || continue
    while IFS= read -r binary; do
      [ -n "$binary" ] || continue
      [ "$(basename "$binary")" != "$(basename "$framework" .framework)" ] || continue # signing its main binary signs the framework, which wants its other files signed first
      sign "$binary"
    done < <(macho_files "$framework")
    sign "$framework"
  done
fi

# Electron's helpers, after the frameworks they load.
for helper in ${HELPERS[@]+"${HELPERS[@]}"}; do
  [ "$REAL" = false ] || EXTRA=(--entitlements "$ENTITLEMENTS")
  sign "$helper"
  EXTRA=()
done

# The widget extension, whole, with entitlements of its own.
if [ -d "$WIDGET" ]; then
  [ -f "$WIDGET_ENTITLEMENTS" ] || fail "$WIDGET_ENTITLEMENTS is missing"
  sign --entitlements "$WIDGET_ENTITLEMENTS" "$WIDGET"
fi

# A bundle this script does not know the order of is a failure, not a guess.
while IFS= read -r bundle; do
  [ -n "$bundle" ] || continue
  for helper in ${HELPERS[@]+"${HELPERS[@]}"}; do [ "$bundle" != "$helper" ] || continue 2; done
  fail "nested bundle $bundle is not one sign-app.sh knows how to order: teach it first"
done < <(find "$CONTENTS" -type d \( -name '*.app' -o -name '*.xpc' -o -name '*.appex' -o -name '*.bundle' -o -name '*.plugin' -o -name '*.framework' \) \
  -not -path "$SPARKLE" -not -path "$SPARKLE/*" -not -path "$CONTENTS/Frameworks/*.framework" -not -path "$CONTENTS/Frameworks/*.framework/*" \
  -not -path "$CONTENTS/Resources/*" -not -path "$WIDGET" -not -path "$WIDGET/Contents/Resources/*")

# 4. The app, last: it seals everything above as it is.
if [ "$REAL" = true ]; then
  sign --entitlements "$ENTITLEMENTS" "$APP"
else
  sign "$APP"
fi

# The result: the whole bundle verifies, and with a real identity every piece we signed has the hardened runtime and the one Team ID.
codesign --verify --deep --strict "$APP" || fail "codesign --verify --deep --strict failed for $APP"
if [ "$REAL" = true ]; then
  TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
  for path in "${SIGNED[@]}"; do
    DETAILS="$(codesign -dv --verbose=2 "$path" 2>&1)"
    case "$DETAILS" in *"flags="*"runtime"*) ;; *) fail "$path was signed without the hardened runtime" ;; esac
    [ "$(printf '%s\n' "$DETAILS" | sed -n 's/^TeamIdentifier=//p')" = "$TEAM" ] || fail "$path has another Team ID than the app ($TEAM)"
  done
  [ -n "$TEAM" ] && [ "$TEAM" != "not set" ] || echo "sign-app: warning: the identity carries no Team ID (not a Developer ID certificate): Apple will not notarize this" >&2
fi
echo "sign-app: signed $APP (${#SIGNED[@]} pieces, inside out)"

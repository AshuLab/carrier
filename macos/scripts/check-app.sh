#!/bin/bash
# Builds Carrier.app with build-app.sh and asserts what the updater needs from the bundle (CI runs it on a PR that touches the packaging, and the release workflow before it publishes).
set -euo pipefail
cd "$(dirname "$0")/.."
PLIST=Carrier.app/Contents/Info.plist
fail() { echo "check-app: $*" >&2; exit 1; }
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST"; }
expect() { [ "$2" = "$3" ] || fail "$1 is '$2', expected '$3'"; }
# the copy catalog is compiled into one folder per language (the bundle nests Contents/Resources with Swift 6.4 and not with 6.3, hence find)
expect_lprojs() {
  for lproj in en.lproj es.lproj; do
    [ -n "$(find Carrier.app/Contents/Resources/Apple_CarrierCore.bundle -type d -name "$lproj" | head -n 1)" ] || fail "$1: Apple_CarrierCore.bundle has no $lproj"
  done
}
# The widget extension of the app: its identity and version are the app's, it draws in English and Spanish, and it has the sandbox (without it macOS draws the Fleet activity empty and nothing says so).
WIDGET=Carrier.app/Contents/PlugIns/FleetActivity.appex
widget_has_sandbox() {
  codesign -d --entitlements - --xml "$1" 2>/dev/null | plutil -extract 'com\.apple\.security\.app-sandbox' raw -o - - 2>/dev/null | grep -qx true
}
check_widget() {
  local plist="$WIDGET/Contents/Info.plist" key
  [ -x "$WIDGET/Contents/MacOS/FleetActivity" ] || fail "$1 has no widget extension ($WIDGET)"
  expect "identifier of the extension of $1" "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$plist")" "$(plist CFBundleIdentifier).fleet-activity"
  for key in CFBundleShortVersionString CFBundleVersion; do
    expect "$key of the extension of $1" "$(/usr/libexec/PlistBuddy -c "Print :$key" "$plist")" "$(plist "$key")"
  done
  expect "extension point of the extension of $1" "$(/usr/libexec/PlistBuddy -c "Print :NSExtension:NSExtensionPointIdentifier" "$plist")" com.apple.widgetkit-extension
  expect "minimum macOS of the extension of $1" "$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$plist")" 27.3
  expect "architecture of the extension of $1" "$(lipo -archs "$WIDGET/Contents/MacOS/FleetActivity")" "$(lipo -archs Carrier.app/Contents/MacOS/Carrier)"
  expect "CFBundleLocalizations of the extension of $1" "$(plutil -extract CFBundleLocalizations json -o - "$plist")" '["en","es"]'
  for lproj in en.lproj es.lproj; do
    [ -n "$(find "$WIDGET/Contents/Resources/Apple_CarrierCore.bundle" -path "*/$lproj/Localizable.strings" | head -n 1)" ] || fail "the extension of $1 has no words in $lproj"
  done
  [ -n "$(find "$WIDGET/Contents/Resources/Apple_CarrierCore.bundle" -name carrier-mark.svg | head -n 1)" ] || fail "the extension of $1 has no mark of Carrier to draw"
  expect "NSSupportsLiveActivities of $1" "$(plist NSSupportsLiveActivities)" true
  widget_has_sandbox "$WIDGET" || fail "the extension of $1 has no sandbox (com.apple.security.app-sandbox): macOS would draw the Fleet activity empty"
}

# CARRIER_ARCH=x86_64 checks the Intel app: its binary and its own feed; no CARRIER_ARCH is the Apple Silicon app, whose binary is arm64 only
case "${CARRIER_ARCH:-}" in
  x86_64) FEED=appcast-intel.xml ;;
  *) FEED=appcast.xml ;;
esac

./build-app.sh 1.2.3
# the one compile: the builds below only change the plist, so they bundle this binary
export CARRIER_REUSE_BUILD=1
expect SUFeedURL "$(plist SUFeedURL)" "https://github.com/AshuLab/carrier/releases/latest/download/$FEED"
expect "architecture of the binary" "$(lipo -archs Carrier.app/Contents/MacOS/Carrier)" "${CARRIER_ARCH:-arm64}"
# the oldest macOS the app opens on, in the plist and in the binary: the SDK that builds it is newer
expect LSMinimumSystemVersion "$(plist LSMinimumSystemVersion)" 26.0
expect "minimum macOS of the binary" "$(xcrun vtool -show-build Carrier.app/Contents/MacOS/Carrier | awk '$1 == "minos" {print $2}')" 26.0
# macOS 26 has no Live Activities for a Mac app: linked weakly, ActivityKit does not stop the app from opening there
! otool -L Carrier.app/Contents/MacOS/Carrier | grep ActivityKit.framework | grep -qv ', weak)' || fail "the app needs ActivityKit to open, and macOS 26 has none of it for a Mac app"
check_widget "a release"
! grep -qa CarrierComponentsWindow Carrier.app/Contents/MacOS/Carrier || fail "the release binary holds the Components window, which is only for development"
expect SUPublicEDKey "$(plist SUPublicEDKey)" "$(cat update-key.pub)"
expect SUEnableAutomaticChecks "$(plist SUEnableAutomaticChecks)" true
expect SUScheduledCheckInterval "$(plist SUScheduledCheckInterval)" 3600
expect CFBundleShortVersionString "$(plist CFBundleShortVersionString)" 1.2.3
expect "bundle id of a release" "$(plist CFBundleIdentifier)" dev.ashulab.carrier
expect "schemes of a release" "$(plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes json -o - "$PLIST")" '["dev.ashulab.carrier"]'
expect "channel of a release" "$(plist CarrierChannel)" release
# the compiled icons are committed, so each must come from the .icon as it is now (scripts/make-icon.sh writes them)
for name in AppIcon AppIconDev; do
  expect "compiled $name is of its .icon (run scripts/make-icon.sh)" "$(cat "Resources/Compiled/$name/source.sha256")" "$(scripts/make-icon.sh --hash "$name")"
done
expect "icon of a release" "$(plist CFBundleIconName)" AppIcon
[ -f Carrier.app/Contents/Resources/Assets.car ] && [ -f Carrier.app/Contents/Resources/AppIcon.icns ] || fail "a release lacks its compiled icon"
expect "CFBundleLocalizations of a release" "$(plutil -extract CFBundleLocalizations json -o - "$PLIST")" '["en","es"]'
expect_lprojs "a release"
expect "CFBundleVersion for 1.2.3" "$(plist CFBundleVersion)" 10203
[ -n "$(plutil -extract NSMicrophoneUsageDescription raw "$PLIST")" ] || fail "NSMicrophoneUsageDescription is missing or empty"
otool -l Carrier.app/Contents/MacOS/Carrier | grep -A2 LC_RPATH | grep -q "path @executable_path/../Frameworks " || fail "no rpath @executable_path/../Frameworks"
F=Carrier.app/Contents/Frameworks/Sparkle.framework
[ -f "$F/Versions/B/Sparkle" ] || fail "Sparkle.framework is not in the app"
[ -L "$F/Sparkle" ] && [ -L "$F/Versions/Current" ] || fail "Sparkle.framework lost its symlinks"
# the licences of FluidAudio (and of what it vendors), WhisperKit (with swift-transformers), libghostty-vt and the repository's notices travel with the binary
L=Carrier.app/Contents/Resources/Licenses
for f in FluidAudio/LICENSE FluidAudio/ThirdPartyLicenses/NemoTextProcessing-LICENSE.md FluidAudio/ThirdPartyLicenses/fastcluster-LICENSE.md argmax-oss-swift/LICENSE argmax-oss-swift/NOTICES libghostty-vt/LICENSE THIRD-PARTY-NOTICES.md; do
  [ -s "$L/$f" ] || fail "$L/$f is not in the app"
done
# the terminal is CarrierTerminal over libghostty-vt, linked statically with TERM=xterm-256color: no Ghostty resource bundle (terminfo, shell integration) travels with the app
! compgen -G "Carrier.app/Contents/Resources/Ghostty*.bundle" >/dev/null || fail "a Ghostty resource bundle is in the app, and the terminal no longer uses one"
grep -q "Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors" "$L/libghostty-vt/LICENSE" || fail "Ghostty copyright notice missing from $L/libghostty-vt/LICENSE"
grep -q "Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors" "$L/THIRD-PARTY-NOTICES.md" || fail "Ghostty copyright notice missing from $L/THIRD-PARTY-NOTICES.md"
grep -q "OUT OF OR IN CONNECTION WITH THE SOFTWARE" "$L/THIRD-PARTY-NOTICES.md" || fail "Ghostty MIT text missing from $L/THIRD-PARTY-NOTICES.md"
# the engine is inside every release (the app finds it first, `carrierPath`): one executable of the app's architecture and its native addons beside it (ADR 0108),
# with no Node.js, no script and no platform package of the claude-agent-sdk (the engine drives the person's own agents)
E=Carrier.app/Contents/Resources/engine
NATIVE=(sqlite.node sherpa-onnx.node libsherpa-onnx-c-api.dylib libonnxruntime.dylib)
for f in carrier "${NATIVE[@]}" LICENSE VERSION; do
  [ -s "$E/$f" ] || fail "a release lacks the engine's $f ($E)"
done
[ -x "$E/carrier" ] || fail "the engine's carrier is not executable"
[[ "$(cat "$E/VERSION")" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "the engine's VERSION is '$(cat "$E/VERSION")', not X.Y.Z"
for f in carrier "${NATIVE[@]}"; do expect "architecture of the engine's $f" "$(lipo -archs "$E/$f")" "${CARRIER_ARCH:-arm64}"; done
expect "the engine's carrier --version" "$("$E/carrier" --version)" "$(cat "$E/VERSION")"
[ ! -e "$E/dist" ] && [ ! -e "$E/node_modules" ] || fail "the Node engine is inside the app beside the executable"
[ -z "$(find "$E" -name 'claude-agent-sdk-*' -print -quit)" ] || fail "a claude-agent-sdk platform package is inside the engine (393 MB of a claude binary the engine never runs)"
[ -z "$(find "$E" -type f -name node -print -quit)" ] || fail "a node binary is inside the engine"
[ -z "$(find "$E" -type l -print -quit)" ] || fail "the engine holds a symlink"
codesign --verify --deep --strict Carrier.app || fail "codesign --verify --deep --strict failed"
[ -z "$(codesign -d --entitlements - --xml Carrier.app 2>/dev/null)" ] || fail "the app signed ad hoc has entitlements, and only its extension has any"
# the entitlements the Developer ID signature gives the app (sign-app.sh, ADR 0087) must be ones codesign accepts, and only the microphone: no certificate is needed to prove it, an ad hoc one on a copy does
# (an XML comment holding two hyphens in the file made AMFI refuse it once, and only a signed copy shows that)
ENT_DIR=""
ENGINE_CACHE=""
trap 'rm -rf "$ENT_DIR" "$ENGINE_CACHE"' EXIT
ENT_DIR="$(mktemp -d)"
cp Carrier.app/Contents/MacOS/Carrier "$ENT_DIR/Carrier"
codesign --force --sign - --options runtime --entitlements Carrier.entitlements "$ENT_DIR/Carrier" 2>/dev/null || fail "codesign does not accept Carrier.entitlements"
expect "entitlements of the app" "$(codesign -d --entitlements - "$ENT_DIR/Carrier" 2>/dev/null | grep -c 'com.apple.security')" 1
codesign -d --entitlements - "$ENT_DIR/Carrier" 2>/dev/null | grep -q 'com.apple.security.device.audio-input' || fail "Carrier.entitlements does not hold the microphone entitlement"
# the check of the sandbox sees an extension without it, and the signature gives the sandbox back; the signature still refuses a bundle it does not know
ditto Carrier.app "$ENT_DIR/Carrier.app"
COPY="$ENT_DIR/Carrier.app/Contents/PlugIns"
codesign --force --sign - "$COPY/FleetActivity.appex" 2>/dev/null
! widget_has_sandbox "$COPY/FleetActivity.appex" || fail "an extension signed without the sandbox passes the check of the sandbox"
./sign-app.sh "$ENT_DIR/Carrier.app" >/dev/null 2>&1 || fail "sign-app.sh does not sign the app again"
widget_has_sandbox "$COPY/FleetActivity.appex" || fail "sign-app.sh does not give the extension the sandbox"
ditto "$COPY/FleetActivity.appex" "$COPY/Other.appex"
if OUT="$(./sign-app.sh "$ENT_DIR/Carrier.app" 2>&1)"; then fail "sign-app.sh signed an app with an extension it does not know"; fi
[[ "$OUT" == *"Other.appex is not one sign-app.sh knows"* ]] || fail "sign-app.sh refused an unknown extension for another reason: $OUT"
rm -rf "$ENT_DIR"
# a release ships without its debug map (STABs, type "-" in nm -a) and keeps the symbols in Carrier.dSYM, which must be the one of the signed binary (crash reports are symbolicated with it)
BIN=Carrier.app/Contents/MacOS/Carrier
# (the linker's own OPT marker, `radr://5614542`, survives `strip -S`: it is no debug map)
expect "STABs left in the release binary (not stripped)" "$(nm -a "$BIN" | awk '$2 == "-" && $5 != "OPT"' | wc -l | tr -d ' ')" 0
[ -d Carrier.dSYM ] || fail "the release build left no Carrier.dSYM"
for f in "$BIN" "$WIDGET/Contents/MacOS/FleetActivity"; do
  expect "dSYM UUID of $(basename "$f")" "$(xcrun dwarfdump --uuid "Carrier.dSYM/Contents/Resources/DWARF/$(basename "$f")" | awk '{print $2}')" "$(xcrun dwarfdump --uuid "$f" | awk '{print $2}')"
done

# the engine the first build made is bundled by the ones below instead of being built again
ENGINE_CACHE="$(mktemp -d)"
ditto Carrier.app/Contents/Resources/engine "$ENGINE_CACHE/engine"
export CARRIER_ENGINE_DIR="$ENGINE_CACHE/engine"

./build-app.sh 0.1.4 >/dev/null
expect "CFBundleVersion for 0.1.4" "$(plist CFBundleVersion)" 104
[ -x Carrier.app/Contents/Resources/engine/carrier ] || fail "a second release lacks the engine"

# a dev build leaves the engine out unless asked (day-to-day builds stay fast), and a release refuses an engine folder that is not one, or one of another architecture
./build-app.sh >/dev/null
[ ! -e Carrier.app/Contents/Resources/engine ] || fail "a dev build has the engine inside without CARRIER_EMBED_ENGINE=1"
CARRIER_EMBED_ENGINE=1 ./build-app.sh >/dev/null
[ -x Carrier.app/Contents/Resources/engine/carrier ] && [ -f Carrier.app/Contents/Resources/engine/sqlite.node ] || fail "CARRIER_EMBED_ENGINE=1 did not put the engine in a dev build"
expect "channel of a dev build with the engine" "$(plist CarrierChannel)" dev
codesign --verify --deep --strict Carrier.app || fail "codesign --verify --deep --strict failed for a dev build with the engine"
if OUT="$(CARRIER_ENGINE_DIR="$ENGINE_CACHE/missing" ./build-app.sh 0.1.5 2>&1)"; then fail "build-app.sh accepted an engine folder with no executable"; fi
[[ "$OUT" == *"no executable carrier"* ]] || fail "build-app.sh refused a bad engine folder for another reason: $OUT"
case "${CARRIER_ARCH:-arm64}" in x86_64) OTHER=arm64 ;; *) OTHER=x86_64 ;; esac
ditto "$ENGINE_CACHE/engine" "$ENGINE_CACHE/other"
printf 'int main(void){return 0;}\n' | clang -x c -arch "$OTHER" - -o "$ENGINE_CACHE/other/carrier"
if OUT="$(CARRIER_ENGINE_DIR="$ENGINE_CACHE/other" ./build-app.sh 0.1.6 2>&1)"; then fail "build-app.sh accepted an executable of another architecture"; fi
[[ "$OUT" == *"the app is"* ]] || fail "build-app.sh refused an executable of another architecture for another reason: $OUT"

./build-app.sh >/dev/null
expect "CFBundleVersion for no version" "$(plist CFBundleVersion)" 1
expect "CFBundleShortVersionString for no version" "$(plist CFBundleShortVersionString)" 0.1.0
expect "bundle id of a dev build" "$(plist CFBundleIdentifier)" dev.ashulab.carrier.dev
expect "schemes of a dev build" "$(plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes json -o - "$PLIST")" '["dev.ashulab.carrier.dev"]'
expect "channel of a dev build" "$(plist CarrierChannel)" dev
expect "CFBundleLocalizations of a dev build" "$(plutil -extract CFBundleLocalizations json -o - "$PLIST")" '["en","es"]'
expect_lprojs "a dev build"
check_widget "a dev build"
expect "icon of a dev build" "$(plist CFBundleIconName)" AppIconDev
[ -f Carrier.app/Contents/Resources/Assets.car ] && [ -f Carrier.app/Contents/Resources/AppIconDev.icns ] || fail "a dev build lacks its compiled icon"
plist SUFeedURL >/dev/null 2>&1 && fail "a dev build has SUFeedURL, so its updater would start"
[ ! -d Carrier.dSYM ] || fail "a dev build left a Carrier.dSYM"

for v in 1.100.0 1.0.100; do
  if OUT="$(./build-app.sh "$v" 2>&1)"; then fail "build-app.sh accepted $v"; fi
  [[ "$OUT" == *"100 or more"* ]] || fail "build-app.sh refused $v for another reason: $OUT"
done
if OUT="$(CARRIER_MIC_USAGE= ./build-app.sh 2>&1)"; then fail "build-app.sh accepted an empty NSMicrophoneUsageDescription"; fi
[[ "$OUT" == *NSMicrophoneUsageDescription* ]] || fail "build-app.sh refused an empty microphone description for another reason: $OUT"
# nothing in the bundle is read-only for its owner: `xattr -dr com.apple.quarantine` fails on such a file, and so would any tool that edits the bundle
[ -z "$(find Carrier.app -not -perm -u+w -type f | head -1)" ] || fail "the bundle has a file its owner cannot write: $(find Carrier.app -not -perm -u+w -type f | head -1)"
# what comes after takes the engine from the app this leaves (the desktop app of macos-bundle.yml)
CARRIER_EMBED_ENGINE=1 ./build-app.sh >/dev/null
echo "check-app: ok"

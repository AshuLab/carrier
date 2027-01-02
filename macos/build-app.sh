#!/bin/bash
# Builds Carrier.app with SwiftPM (needs Xcode selected, see README.md) and signs it with sign-app.sh: ad hoc, or with CARRIER_SIGN_IDENTITY when it is set.
# Usage: ./build-app.sh [version] [--open]   (version is written into the plist, 0.1.0 when none is given)
# CARRIER_REUSE_BUILD=1 skips `swift build` and bundles the release binary that is already there (check-app.sh and the release build many bundles from one compile).
# No version means a dev build: its own name, bundle id and settings, and no updater, so it never gets mixed up with the installed Carrier.
# CARRIER_ARCH=x86_64 builds the Intel app: an x86_64-only binary (never a universal one, so the compile also works on an Apple Silicon runner) with its own update feed, appcast-intel.xml.
# No CARRIER_ARCH is Apple Silicon: an arm64-only binary too, and the feed is appcast.xml. Both pass --arch because a release build of Swift 6.3's swiftbuild is universal without it, and the arm64 zip must hold one architecture.
# The build number (CFBundleVersion) is what Sparkle compares: X.Y.Z -> X*10000 + Y*100 + Z, and 1 when no version is given.
# The engine goes inside the app, in Contents/Resources/engine: one executable, `carrier`, that needs no Node.js, and beside it its SQLite addon `sqlite.node` and speech's `sherpa-onnx.node` with its two libraries,
# built by ../scripts/build-engine-aot.sh with Bun AOT for the app's architecture (ADR 0108). It needs the Bun of ../.bun-version; CARRIER_BUN covers the Intel app built under Rosetta.
# A release build always has it; a dev build only with CARRIER_EMBED_ENGINE=1, so the build of every day stays fast (and finds `carrier` as before: Homebrew's, or the one chosen in Settings).
# The widget extension that draws the Fleet activity goes inside too, in Contents/PlugIns/FleetActivity.appex: the package's executable FleetActivity with the plist written here (there is no Xcode project),
# with the app's architecture and version, and an identifier that starts with the app's.
# CARRIER_ENGINE_DIR=<folder> bundles a folder build-engine-aot.sh already made instead of building one (check-app.sh and the release build many bundles from one engine).
set -euo pipefail
cd "$(dirname "$0")"
VERSION=0.1.0
BUILD=1
# an allowlist: the value reaches `swift build` and the feed's URL
case "${CARRIER_ARCH:-}" in
  "") ARCH_FLAGS=(--arch arm64); FEED=appcast.xml ;;
  x86_64) ARCH_FLAGS=(--arch x86_64); FEED=appcast-intel.xml ;;
  *) echo "error: CARRIER_ARCH '${CARRIER_ARCH}' is not x86_64 (or empty, for this Mac's own architecture)" >&2; exit 1 ;;
esac
OPEN=false
GIVEN=false
for arg in "$@"; do
  if [ "$arg" = "--open" ]; then OPEN=true; else VERSION="$arg"; GIVEN=true; fi
done
if [ "$GIVEN" = true ]; then
  # what is only for developing Carrier (`#if !CARRIER_RELEASE`) stays out of the binary; a plain `swift build` has it, so CI compiles it
  CHANNEL_FLAGS=(-Xswiftc -DCARRIER_RELEASE)
  CHANNEL=release; NAME=Carrier; BUNDLE_ID=dev.ashulab.carrier; ICON=AppIcon
  # the updater starts only from a bundle with a feed (AppUpdater.start), so a dev build has none
  UPDATER="<key>SUFeedURL</key><string>https://github.com/AshuLab/carrier/releases/latest/download/$FEED</string>
<key>SUPublicEDKey</key><string>$(tr -d '[:space:]' < update-key.pub)</string>
<key>SUEnableAutomaticChecks</key><true/>
<key>SUScheduledCheckInterval</key><integer>3600</integer>"
else
  CHANNEL_FLAGS=()
  CHANNEL=dev; NAME="Carrier Dev"; BUNDLE_ID=dev.ashulab.carrier.dev; ICON=AppIconDev; UPDATER=""
fi
# the version lands in the plist as XML, so only X.Y.Z gets in
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version '$VERSION' is not X.Y.Z" >&2; exit 1; }
if [ "$GIVEN" = true ]; then
  IFS=. read -r MAJOR MINOR PATCH <<< "$VERSION"
  # a part of 100 or more would make the number stop growing with the version
  [ "$((10#$MINOR))" -lt 100 ] && [ "$((10#$PATCH))" -lt 100 ] || { echo "error: version '$VERSION' has a minor or patch of 100 or more, so its build number would not grow with it" >&2; exit 1; }
  BUILD=$((10#$MAJOR * 10000 + 10#$MINOR * 100 + 10#$PATCH))
fi
# what macOS shows when the app asks for the microphone; CARRIER_MIC_USAGE exists so check-app.sh can prove an empty one fails the build
MIC_USAGE="${CARRIER_MIC_USAGE-Carrier listens through the microphone only while you dictate or are in a call, and the audio never leaves your Mac.}"
# checked before the compile, which takes minutes: the plist check at the end only confirms what is already known here
[ -n "$MIC_USAGE" ] || { echo "error: NSMicrophoneUsageDescription is empty" >&2; exit 1; }
# SwiftUI's @State is a macro whose plugin ships only with Xcode, so the Command Line Tools cannot compile the views.
case "$(xcode-select -p 2>/dev/null)" in
  */CommandLineTools*|"")
    cat >&2 <<'MSG'
error: Carrier.app needs Xcode, but the developer directory is not Xcode (the Command Line Tools or nothing).
The Command Line Tools cannot compile the SwiftUI views (the @State macro plugin ships only with Xcode).
Install Xcode, then select it:  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
Or for this shell only:         export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
MSG
    exit 1 ;;
esac
# the engine comes before the compile: a missing Bun or a broken install shows in seconds, not after minutes of Swift
EMBED=false
if [ "$GIVEN" = true ] || [ "${CARRIER_EMBED_ENGINE:-}" = 1 ]; then
  EMBED=true
  if [ -n "${CARRIER_ENGINE_DIR:-}" ]; then
    ENGINE_SRC="$CARRIER_ENGINE_DIR"
  else
    ENGINE_TMP="$(mktemp -d)"
    trap 'rm -rf "$ENGINE_TMP"' EXIT
    ENGINE_SRC="$ENGINE_TMP/engine"
    ../scripts/build-engine-aot.sh --out "$ENGINE_SRC"
  fi
  [ -x "$ENGINE_SRC/carrier" ] || { echo "error: the engine folder $ENGINE_SRC has no executable carrier" >&2; exit 1; }
  NATIVE=(sqlite.node sherpa-onnx.node libsherpa-onnx-c-api.dylib libonnxruntime.dylib)
  for f in "${NATIVE[@]}"; do [ -f "$ENGINE_SRC/$f" ] || { echo "error: the engine folder $ENGINE_SRC has no $f" >&2; exit 1; }; done
  # none is universal: one of the other architecture would not start, or not load, at all
  WANT_LIPO="${CARRIER_ARCH:-arm64}"
  for f in carrier "${NATIVE[@]}"; do
    [ "$(lipo -archs "$ENGINE_SRC/$f")" = "$WANT_LIPO" ] || { echo "error: $ENGINE_SRC/$f is $(lipo -archs "$ENGINE_SRC/$f"), the app is $WANT_LIPO" >&2; exit 1; }
  done
fi
# libghostty-vt (the terminal package's engine) is not in git: this downloads it with its sha256 checked, and does nothing when it is already there
terminal/fetch-vt.sh
# where SwiftPM leaves the release products: ask it, since `.build/release` is a symlink that not every toolchain's build system makes (Swift 6.3's swiftbuild does not)
# (${ARCH_FLAGS[@]+...}: bash 3.2 of macOS, under set -u, takes an empty array as unset)
BIN="$(swift build --build-system swiftbuild -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} ${CHANNEL_FLAGS[@]+"${CHANNEL_FLAGS[@]}"} --show-bin-path)"
if [ "${CARRIER_REUSE_BUILD:-}" = 1 ]; then
  for f in Carrier FleetActivity; do [ -x "$BIN/$f" ] || { echo "error: CARRIER_REUSE_BUILD=1 but $BIN/$f does not exist" >&2; exit 1; }; done
else
  # --build-system swiftbuild: Swift 6.3's default (native) build system copies Localizable.xcstrings instead of compiling it into en.lproj and es.lproj; 6.4 defaults to swiftbuild
  swift build --build-system swiftbuild -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} ${CHANNEL_FLAGS[@]+"${CHANNEL_FLAGS[@]}"}
fi
# each app must hold the binary of its own architecture and nothing else, whatever the build directory was left holding
WANT_ARCH="${CARRIER_ARCH:-arm64}"
for f in Carrier FleetActivity; do
  [ "$(lipo -archs "$BIN/$f")" = "$WANT_ARCH" ] || { echo "error: $BIN/$f is '$(lipo -archs "$BIN/$f")', not $WANT_ARCH only" >&2; exit 1; }
done
APP=Carrier.app
rm -rf "$APP" Carrier.dSYM
WIDGET="$APP/Contents/PlugIns/FleetActivity.appex"
mkdir -p "$APP/Contents/MacOS" "$WIDGET/Contents/MacOS" "$WIDGET/Contents/Resources"
cp "$BIN/Carrier" "$APP/Contents/MacOS/"
cp "$BIN/FleetActivity" "$WIDGET/Contents/MacOS/"
# Sparkle: SwiftPM does not give the executable an rpath into the bundle, and without it the app dies at launch. ditto keeps the framework's symlinks.
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Carrier"
if [ "$GIVEN" = true ]; then
  # a release ships without its debug map (STABs, 30 MB of the binary): it points at .build's .o files, so dsymutil reads it now, before the strip drops it,
  # and crash reports are symbolicated with Carrier.dSYM. Neither install_name_tool nor strip change the LC_UUID, so the dSYM matches the signed binary (check-app.sh).
  # The extension's symbols go in the same dSYM, in a file of their own.
  dsymutil "$BIN/Carrier" "$BIN/FleetActivity" -o Carrier.dSYM
  strip -S -x "$APP/Contents/MacOS/Carrier" "$WIDGET/Contents/MacOS/FleetActivity"
fi
mkdir -p "$APP/Contents/Frameworks"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
# the golden files `--fixture` serves
mkdir -p "$APP/Contents/Resources"
cp -R ../apple/Tests/Fixtures "$APP/Contents/Resources/Fixtures"
# what `--fixture` shows is AppFixture's (no sessions, no epics, yet), not the tests' set (those stay in apple/Tests/Fixtures)
rm "$APP"/Contents/Resources/Fixtures/chat-events-*.json
cp AppFixture/*.json "$APP/Contents/Resources/Fixtures/"
# the app's icon of its channel, compiled from Resources/AppIcon.icon or AppIconDev.icon (the one with the pink mark) by scripts/make-icon.sh:
# Assets.car is the layered icon of macOS 26 and the .icns is for what reads the file. It is not compiled here: see make-icon.sh
cp "Resources/Compiled/$ICON/Assets.car" "Resources/Compiled/$ICON/$ICON.icns" "$APP/Contents/Resources/"
# SwiftPM's resource bundle of CarrierCore (the package in ../apple, so `Apple_CarrierCore`): the file icons and the licence text that goes with them, and the factory backgrounds
cp -R "$BIN/Apple_CarrierCore.bundle" "$APP/Contents/Resources/"
# the extension has a copy of its own, because it runs in the sandbox: of the whole bundle (18 MB) only the words, en.lproj and es.lproj, and the mark of Carrier, Brand
(cd "$BIN" && find Apple_CarrierCore.bundle -type f \( -name Info.plist -o -path '*/en.lproj/*' -o -path '*/es.lproj/*' -o -path '*/Brand/*' \) -print0 | xargs -0 tar -cf -) | tar -xf - -C "$WIDGET/Contents/Resources"
# the licences of what is linked in: FluidAudio (Apache-2.0) with the notices of what it vendors (NemoTextProcessing, fastcluster, ...),
# argmax-oss-swift (MIT) with its NOTICES (swift-transformers, Apache-2.0), MermaidKit (MIT), libghostty-vt (Ghostty, MIT; the download carries no licence file, so the package keeps its copy), and the repository's own notices file
LICENSES="$APP/Contents/Resources/Licenses"
mkdir -p "$LICENSES/FluidAudio" "$LICENSES/argmax-oss-swift" "$LICENSES/libghostty-vt" "$LICENSES/MermaidKit"
cp .build/checkouts/MermaidKit/LICENSE "$LICENSES/MermaidKit/LICENSE"
cp .build/checkouts/FluidAudio/LICENSE "$LICENSES/FluidAudio/LICENSE"
cp -R .build/checkouts/FluidAudio/ThirdPartyLicenses "$LICENSES/FluidAudio/ThirdPartyLicenses"
cp .build/checkouts/argmax-oss-swift/LICENSE .build/checkouts/argmax-oss-swift/NOTICES "$LICENSES/argmax-oss-swift/"
cp terminal/LICENSE-libghostty-vt "$LICENSES/libghostty-vt/LICENSE"
cp ../THIRD-PARTY-NOTICES.md "$LICENSES/THIRD-PARTY-NOTICES.md"
# ditto copies the folder as it is, so the signature below seals it whole (sign-app.sh signs the executable and the addon inside it)
if [ "$EMBED" = true ]; then ditto "$ENGINE_SRC" "$APP/Contents/Resources/engine"; fi
# CFBundleURLTypes: the app answers to the addresses whose scheme is its own identifier (FleetAddress), so Carrier and Carrier Dev never open each other's
# CFBundleLocalizations declares en and es: the app follows the language macOS gives it (no language setting of its own), and macOS's own texts turn Spanish with it
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
<key>CFBundleExecutable</key><string>Carrier</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CarrierChannel</key><string>$CHANNEL</string>
<key>CFBundleIconFile</key><string>$ICON</string>
<key>CFBundleIconName</key><string>$ICON</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSSupportsLiveActivities</key><true/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>$BUNDLE_ID</string><key>CFBundleTypeRole</key><string>Viewer</string><key>CFBundleURLSchemes</key><array><string>$BUNDLE_ID</string></array></dict></array>
<key>NSMicrophoneUsageDescription</key><string>$MIC_USAGE</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 AshuLab</string>
$UPDATER
</dict></plist>
PLIST
# the extension's own minimum is the first macOS that lets a Mac app have a Live Activity, so an older one never loads it; the app's stays 26
cat > "$WIDGET/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$BUNDLE_ID.fleet-activity</string>
<key>CFBundleExecutable</key><string>FleetActivity</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>LSMinimumSystemVersion</key><string>27.3</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
<key>NSExtension</key><dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict></plist>
PLIST
# dictation asks macOS for the microphone, and without a usage description the app is killed on the first click
[ -n "$(plutil -extract NSMicrophoneUsageDescription raw "$APP/Contents/Info.plist" 2>/dev/null)" ] || { echo "error: $APP has no NSMicrophoneUsageDescription, or it is empty" >&2; exit 1; }
# the icons and their licence must be in the app: every icon of the source folder, and the upstream MIT text
# (the bundle's layout depends on the toolchain: Swift 6.4 nests Contents/Resources, 6.3 does not)
for set in FileIcons CatppuccinIcons SymbolsIcons CharmedIcons; do
  ICONS="$(find "$APP/Contents/Resources/Apple_CarrierCore.bundle" -type d -name "$set" | head -n 1)"
  [ -n "$ICONS" ] || { echo "error: $APP has no $set folder; its bundle holds:" >&2; find "$APP/Contents/Resources/Apple_CarrierCore.bundle" -maxdepth 3 >&2; exit 1; }
  for svg in "../apple/Sources/CarrierCore/Resources/$set"/*.svg; do
    [ -f "$ICONS/$(basename "$svg")" ] || { echo "error: $APP lacks the icon $set/$(basename "$svg")" >&2; exit 1; }
  done
  [ -f "$ICONS/icons.json" ] || { echo "error: $APP lacks the table of $set, icons.json" >&2; exit 1; }
  grep -q "Permission is hereby granted" "$ICONS/LICENSE" || { echo "error: $APP lacks the licence text of $set" >&2; exit 1; }
done
# the same for the interface's own icon sets: Tabler (an outline and a filled folder, MIT) and Lucide (ISC), each with its upstream licence text
TABLER="$(find "$APP/Contents/Resources/Apple_CarrierCore.bundle" -type d -name TablerIcons | head -n 1)"
[ -n "$TABLER" ] || { echo "error: $APP has no TablerIcons folder" >&2; exit 1; }
for svg in ../apple/Sources/CarrierCore/Resources/TablerIcons/*/*.svg; do
  [ -f "$TABLER/$(basename "$(dirname "$svg")")/$(basename "$svg")" ] || { echo "error: $APP lacks the icon $(basename "$svg")" >&2; exit 1; }
done
grep -q "Permission is hereby granted" "$TABLER/LICENSE" || { echo "error: $APP lacks the Tabler Icons licence text" >&2; exit 1; }
LUCIDE="$(find "$APP/Contents/Resources/Apple_CarrierCore.bundle" -type d -name LucideIcons | head -n 1)"
[ -n "$LUCIDE" ] || { echo "error: $APP has no LucideIcons folder" >&2; exit 1; }
for svg in ../apple/Sources/CarrierCore/Resources/LucideIcons/*.svg; do
  [ -f "$LUCIDE/$(basename "$svg")" ] || { echo "error: $APP lacks the icon $(basename "$svg")" >&2; exit 1; }
done
grep -q "Permission to use, copy, modify" "$LUCIDE/LICENSE" || { echo "error: $APP lacks the Lucide licence text" >&2; exit 1; }
# the twelve factory backgrounds: every JPEG of the source folder
PRESETS="$(find "$APP/Contents/Resources/Apple_CarrierCore.bundle" -type d -name BackgroundPresets | head -n 1)"
[ -n "$PRESETS" ] || { echo "error: $APP has no BackgroundPresets folder" >&2; exit 1; }
for jpg in ../apple/Sources/CarrierCore/Resources/BackgroundPresets/*.jpg; do
  [ -f "$PRESETS/$(basename "$jpg")" ] || { echo "error: $APP lacks the background $(basename "$jpg")" >&2; exit 1; }
done
# the licence texts must be in the app: the ones the libraries ask to be kept with a binary distribution
grep -q "Permission is hereby granted" "$LICENSES/MermaidKit/LICENSE" || { echo "error: $APP lacks the MermaidKit licence text" >&2; exit 1; }
grep -q "Apache License" "$LICENSES/FluidAudio/LICENSE" || { echo "error: $APP lacks the FluidAudio licence text" >&2; exit 1; }
grep -q "Redistributions in binary form must reproduce" "$LICENSES/FluidAudio/ThirdPartyLicenses/fastcluster-LICENSE.md" || { echo "error: $APP lacks the fastcluster licence text" >&2; exit 1; }
grep -q "text-processing-rs" "$LICENSES/FluidAudio/ThirdPartyLicenses/NemoTextProcessing-LICENSE.md" || { echo "error: $APP lacks the notice of NemoTextProcessing" >&2; exit 1; }
grep -q "Permission is hereby granted" "$LICENSES/argmax-oss-swift/LICENSE" || { echo "error: $APP lacks the WhisperKit licence text" >&2; exit 1; }
grep -q "swift-transformers" "$LICENSES/argmax-oss-swift/NOTICES" || { echo "error: $APP lacks the notice of swift-transformers" >&2; exit 1; }
grep -q "Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors" "$LICENSES/libghostty-vt/LICENSE" || { echo "error: $APP lacks the libghostty-vt copyright notice" >&2; exit 1; }
grep -q "Permission is hereby granted" "$LICENSES/libghostty-vt/LICENSE" || { echo "error: $APP lacks the libghostty-vt licence text" >&2; exit 1; }
grep -q "FluidAudio" "$LICENSES/THIRD-PARTY-NOTICES.md" || { echo "error: $APP lacks the third-party notices" >&2; exit 1; }
grep -q "Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors" "$LICENSES/THIRD-PARTY-NOTICES.md" || { echo "error: $APP lacks the Ghostty MIT copyright notice" >&2; exit 1; }
grep -q "OUT OF OR IN CONNECTION WITH THE SOFTWARE" "$LICENSES/THIRD-PARTY-NOTICES.md" || { echo "error: $APP lacks the Ghostty MIT licence text" >&2; exit 1; }
# the copied licence files keep the read-only mode of the checkouts they came from, and `xattr -dr` (the quarantine step of a test install) cannot touch a file its owner cannot write
chmod -R u+w "$APP"
# inside out, in sign-app.sh (ad hoc unless CARRIER_SIGN_IDENTITY names a certificate; ADR 0087)
./sign-app.sh "$APP"
echo "built $APP"
if [ "$OPEN" = true ]; then open "$APP"; fi

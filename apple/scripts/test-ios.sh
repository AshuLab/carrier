#!/bin/bash
# Builds and tests the Apple package for the iOS simulator, and builds the iPhone app (ios/) when it exists. Run it before a change touching apple/ or ios/ lands.
# It is the only iOS check: GitHub's macos runners have no Xcode 27 yet, and the package declares iOS 27, so a workflow could only test an older iOS than the one that ships.
# Picks the newest installed iOS simulator runtime that has an iPhone and uses the device by its UDID, never by a name. Fails if that runtime is older than iOS 27.
# Runs from anywhere in the clone. Needs Xcode 27 and its iOS 27 simulator runtime. Exits non-zero on the first failure; the derived data it creates is deleted on exit.
# Known limit: the app's scheme is the first one `xcodebuild -list` shows for the first project in ios/; upgrade to a named scheme when ios/ has more than one.
set -euo pipefail
MIN_IOS=27

ROOT="$(git rev-parse --show-toplevel)"
DERIVED="$(mktemp -d)"
UDID=""
WAS_SHUTDOWN=0
cleanup() {
  [ "$WAS_SHUTDOWN" = 1 ] && xcrun simctl shutdown "$UDID" > /dev/null 2>&1 || true
  rm -rf "$DERIVED"
}
trap cleanup EXIT

# "<major.minor> <udid>" of the first iPhone of the newest iOS runtime (a runtime key looks like com.apple.CoreSimulator.SimRuntime.iOS-27-3).
PICK="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".SimRuntime.iOS-" not in runtime:
        continue
    version = tuple(int(p) for p in runtime.split("iOS-")[1].split("-"))
    iphones = sorted((d for d in devices if d["name"].startswith("iPhone")), key=lambda d: d["name"])
    if iphones and (best is None or version > best[0]):
        best = (version, iphones[0]["udid"])
if best:
    print(".".join(map(str, best[0])), best[1])
')"
[ -n "$PICK" ] || { echo "test-ios: no iOS simulator runtime with an iPhone is installed (Xcode > Settings > Components)"; exit 1; }
VERSION="${PICK%% *}"
UDID="${PICK##* }"
[ "${VERSION%%.*}" -ge "$MIN_IOS" ] || { echo "test-ios: the newest iOS simulator runtime with an iPhone is iOS $VERSION, and the package declares iOS $MIN_IOS (install the iOS $MIN_IOS runtime with Xcode 27)"; exit 1; }
echo "test-ios: simulator $UDID (iOS $VERSION)"

[ "$(xcrun simctl list devices -j | python3 -c 'import json,sys;print(next(d["state"] for v in json.load(sys.stdin)["devices"].values() for d in v if d["udid"]==sys.argv[1]))' "$UDID")" = Shutdown ] && WAS_SHUTDOWN=1
DESTINATION="platform=iOS Simulator,id=$UDID"

cd "$ROOT/apple"
for SCHEME in CarrierCore CarrierUI; do
  echo "test-ios: testing $SCHEME"
  xcodebuild test -scheme "$SCHEME" -destination "$DESTINATION" -derivedDataPath "$DERIVED" -quiet
done

APP="not built (no ios/ folder yet)"
if [ -d "$ROOT/ios" ]; then
  cd "$ROOT/ios"
  PROJECT="$(find . -maxdepth 2 -name '*.xcodeproj' -not -path '*/.build/*' | head -1)"
  [ -n "$PROJECT" ] || { echo "test-ios: ios/ has no Xcode project"; exit 1; }
  APP_SCHEME="$(xcodebuild -list -json -project "$PROJECT" | python3 -c 'import json,sys;print(json.load(sys.stdin)["project"]["schemes"][0])')"
  echo "test-ios: building $APP_SCHEME ($PROJECT)"
  xcodebuild build -project "$PROJECT" -scheme "$APP_SCHEME" -destination "$DESTINATION" -derivedDataPath "$DERIVED" -quiet
  APP="$APP_SCHEME built"
fi
echo "test-ios: OK. CarrierCore and CarrierUI built and tested on iOS $VERSION; app: $APP"

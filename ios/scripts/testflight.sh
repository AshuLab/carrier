#!/bin/bash
# Archives the iPhone app (Release, generic iOS device) and uploads it to TestFlight, or exports the .ipa when there is no API key.
# The upload needs CARRIER_IOS_ASC_KEY_ID, CARRIER_IOS_ASC_ISSUER_ID and the key at ~/.appstoreconnect/private_keys/AuthKey_<id>.p8.
# The build is for internal testers only: it cannot go to external testers or the App Store.
# CARRIER_IOS_VERSION sets the version (default: the one in package.json).
# Needs Xcode 27 signed in to the Apple Developer account of the team, and CARRIER_IOS_TEAM_ID (the 10-character Team ID): it is never committed, and no certificate or profile is either.
# Signing is automatic (-allowProvisioningUpdates): Xcode creates the distribution certificate and the App Store profile on the first run.
# CARRIER_IOS_BUILD sets the build number (default: the time, yymmddHHMM, so each TestFlight build is higher than the last of the same version).
# Without the key, the .ipa lands in ios/.build/testflight/ (gitignored, replaced on each run); the archive and its derived data go to a temp folder that is deleted on exit.
set -euo pipefail

TEAM="${CARRIER_IOS_TEAM_ID:-}"
[ -n "$TEAM" ] || { echo "testflight: set CARRIER_IOS_TEAM_ID to your Apple Developer Team ID (developer.apple.com > Membership details), for example: CARRIER_IOS_TEAM_ID=ABCDE12345 ios/scripts/testflight.sh" >&2; exit 1; }
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "testflight: CARRIER_IOS_TEAM_ID must be the 10-character Team ID (letters and digits), not the team's name" >&2; exit 1; }
BUILD="${CARRIER_IOS_BUILD:-$(date +%y%m%d%H%M)}"
[[ "$BUILD" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "testflight: CARRIER_IOS_BUILD must be a number like 12 or 1.2.3" >&2; exit 1; }

ROOT="$(git rev-parse --show-toplevel)"
VERSION="${CARRIER_IOS_VERSION:-$(node -p 'require(process.argv[1]).version' "$ROOT/package.json")}"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "testflight: CARRIER_IOS_VERSION must be a number like 1.2.3" >&2; exit 1; }

DESTINATION=export
AUTH=()
KEY_ID="${CARRIER_IOS_ASC_KEY_ID:-}"
if [ -n "$KEY_ID" ]; then
  ISSUER="${CARRIER_IOS_ASC_ISSUER_ID:-}"
  KEY="$HOME/.appstoreconnect/private_keys/AuthKey_$KEY_ID.p8"
  [ -n "$ISSUER" ] || { echo "testflight: set CARRIER_IOS_ASC_ISSUER_ID (App Store Connect > Users and Access > Integrations)" >&2; exit 1; }
  [ -f "$KEY" ] || { echo "testflight: no API key at $KEY" >&2; exit 1; }
  DESTINATION=upload
  AUTH=(-authenticationKeyPath "$KEY" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER")
fi
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
OUT="$ROOT/ios/.build/testflight"

cat > "$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
	<key>destination</key><string>$DESTINATION</string>
	<key>testFlightInternalTestingOnly</key><true/>
</dict>
</plist>
PLIST

echo "testflight: archiving Carrier $VERSION ($BUILD) for team $TEAM"
xcodebuild archive -project "$ROOT/ios/Carrier.xcodeproj" -scheme Carrier -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$WORK/Carrier.xcarchive" -derivedDataPath "$WORK/derived" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$BUILD" MARKETING_VERSION="$VERSION" \
  ${AUTH[@]+"${AUTH[@]}"} -quiet

echo "testflight: $DESTINATION"
rm -rf "$OUT"
xcodebuild -exportArchive -archivePath "$WORK/Carrier.xcarchive" -exportOptionsPlist "$WORK/ExportOptions.plist" \
  -exportPath "$OUT" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} -quiet

if [ "$DESTINATION" = upload ]; then
  echo "testflight: uploaded $VERSION ($BUILD); it shows in TestFlight once Apple finishes processing it"
else
  echo "testflight: done: $OUT/Carrier.ipa ($VERSION, build $BUILD)"
  echo "Upload it yourself: drag the .ipa into the Transporter app (Mac App Store)."
fi

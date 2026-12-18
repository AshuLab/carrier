#!/bin/bash
# Archives the iPhone app (Release, generic iOS device) and exports an App Store Connect .ipa the person uploads to TestFlight.
# Needs Xcode 27 signed in to the Apple Developer account of the team, and CARRIER_IOS_TEAM_ID (the 10-character Team ID): it is never committed, and no certificate or profile is either.
# Signing is automatic (-allowProvisioningUpdates): Xcode creates the distribution certificate and the App Store profile on the first run.
# CARRIER_IOS_BUILD sets the build number (default: the time, yymmddHHMM, so each TestFlight build is higher than the last of the same version).
# The .ipa lands in ios/.build/testflight/ (gitignored, replaced on each run); the archive and its derived data go to a temp folder that is deleted on exit.
# Uploading is the person's: this script never talks to App Store Connect.
set -euo pipefail

TEAM="${CARRIER_IOS_TEAM_ID:-}"
[ -n "$TEAM" ] || { echo "archive: set CARRIER_IOS_TEAM_ID to your Apple Developer Team ID (developer.apple.com > Membership details), for example: CARRIER_IOS_TEAM_ID=ABCDE12345 ios/scripts/archive.sh" >&2; exit 1; }
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "archive: CARRIER_IOS_TEAM_ID must be the 10-character Team ID (letters and digits), not the team's name" >&2; exit 1; }
BUILD="${CARRIER_IOS_BUILD:-$(date +%y%m%d%H%M)}"
[[ "$BUILD" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "archive: CARRIER_IOS_BUILD must be a number like 12 or 1.2.3" >&2; exit 1; }

ROOT="$(git rev-parse --show-toplevel)"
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
	<key>destination</key><string>export</string>
</dict>
</plist>
PLIST

echo "archive: archiving Carrier build $BUILD for team $TEAM"
xcodebuild archive -project "$ROOT/ios/Carrier.xcodeproj" -scheme Carrier -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$WORK/Carrier.xcarchive" -derivedDataPath "$WORK/derived" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$BUILD" -quiet

echo "archive: exporting the .ipa"
rm -rf "$OUT"
xcodebuild -exportArchive -archivePath "$WORK/Carrier.xcarchive" -exportOptionsPlist "$WORK/ExportOptions.plist" \
  -exportPath "$OUT" -allowProvisioningUpdates -quiet

echo "archive: done: $OUT/Carrier.ipa (build $BUILD)"
echo "Upload it yourself: drag the .ipa into the Transporter app (Mac App Store),"
echo "or: xcrun altool --upload-app -f \"$OUT/Carrier.ipa\" -t ios -u <apple id email> -p @keychain:<app-specific password item>"

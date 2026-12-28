# A TestFlight build of the iPhone app

What the app declares: `Info.plist` (beside the project, merged with the generated one: `ITSAppUsesNonExemptEncryption = NO` and the App Transport Security exceptions), `Carrier/PrivacyInfo.xcprivacy` (no tracking, no data collected, and the required-reason APIs: `UserDefaults` CA92.1 and file timestamps C617.1 for the session cache in the app's own container), and `Carrier/AppIcon.icon` (the Mac's icon, copied: an Icon Composer file with its dark and tinted looks).
A new use of a required-reason API (boot time, disk space, file dates outside the app's container) adds its reason to the manifest.
`testflight.sh` takes the version from `package.json` (`CARRIER_IOS_VERSION` overrides it) and sets the build number per archive.

The app holds a second bundle, the [share sheet](share.md) (`dev.ashulab.carrier.ios.share`, with its own `Share-Info.plist` and privacy manifest), and both are in one Keychain group, which needs nothing registered; automatic signing registers the identifier the first time.

The WebSocket is `ws://` and Tailscale already encrypts the path, so ATS allows plain loads to `ts.net` and its subdomains (a MagicDNS full name) and, with `NSAllowsLocalNetworking`, to unqualified and `.local` names (a MagicDNS short name).
Open question, to try on a real iPhone: ATS may not apply to a raw `100.x` address at all (then nothing is needed), and if it does the exception must widen (`NSAllowsArbitraryLoads` is the last resort, not chosen blind).
Also to see there: whether the local network prompt (`NSLocalNetworkUsageDescription`) ever appears; it is not declared.

To make a build, from the repository root, signed in to the team's Apple Developer account in Xcode (Settings > Accounts):
`CARRIER_IOS_TEAM_ID=<10-character Team ID> ios/scripts/testflight.sh`.
It archives Release for a generic iPhone, signs automatically (Xcode makes the distribution certificate and the App Store profile on the first run), and uploads it to TestFlight or, without an API key, exports `ios/.build/testflight/Carrier.ipa`; `CARRIER_IOS_BUILD=<n>` sets the build number (default the time, `yymmddHHMM`, so each is above the last).
Nothing of the team, certificate or profile is committed, and without the Team ID the script stops at once.
To upload, create a team API key with the Admin role (App Store Connect > Users and Access > Integrations; Admin is what cloud signing for distribution needs), save it as `~/.appstoreconnect/private_keys/AuthKey_<key id>.p8` and set `CARRIER_IOS_ASC_KEY_ID` and `CARRIER_IOS_ASC_ISSUER_ID`.
Without the key the upload is by hand (Transporter).
Either way the build is for internal testers only (`testFlightInternalTestingOnly`): for external testers or the App Store, remove that line from the script.
The person's are the App Store Connect record for `dev.ashulab.carrier.ios`, the TestFlight testers and the first run on an iPhone.
Without signing, `xcodebuild archive -project ios/Carrier.xcodeproj -scheme Carrier -configuration Release -destination 'generic/platform=iOS' -archivePath <dir>/C.xcarchive CODE_SIGNING_ALLOWED=NO` checks that the archive builds.
The release workflow does not build the iPhone app.

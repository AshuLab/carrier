# ios

The iPhone and iPad app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It opens on the onboarding with no server and on the shell with one (`Shell/RootShell`: Sessions, Fleet and Projects in the system's tab bar and [a side menu](../docs/ios/servers.md#the-side-menu) with the hosts and Settings, or a sidebar of sessions [on a wide screen](../docs/ios/servers.md#on-a-wide-screen)), and has one test target, its UI tests (`CarrierUITests`, see UI tests below); for the rest its build and the Simulator are the check, and what is not a view is tested in `CarrierCoreTests`.
The only permission it asks for at use is the camera, when Scan code or the chat's Take photo is tapped (`INFOPLIST_KEY_NSCameraUsageDescription` in the project's build settings), never at launch; the photo library, screenshots and the Files app go through the system's pickers, which ask for nothing.
Face ID has its text (`INFOPLIST_KEY_NSFaceIDUsageDescription`), asked the first time the lock asks (see [the lock](../docs/ios/servers.md#lock)).

Reduce Motion: the app's own movement goes through `Motion.swift` (`smoothly(_:value:)`, `moving(_:)`, `withSmooth`), a fade or nothing while it is on; the shared pieces read `accessibilityReduceMotion` themselves.

## Where the detail is

Read the doc of the area before you change it, and update it in the same change.

- [The chat](../docs/ios/chat.md): the screen, the footer, the approvals, the feed (its layout, its measuring, its fixtures), a step's whole output and the background work (the bar's capsule, its pages, a subagent's view).
- [Remote Hosts, onboarding and the lock](../docs/ios/servers.md): the tab bar, the side menu, adding a host, a host's pages, Face ID.
- [Sessions](../docs/ios/sessions.md): the Sessions tab, its groups, rows, search, filter and menu, Snoozed and Archive.
- [Fleet](../docs/ios/fleet.md): the Fleet tab, the list of every host's epics and what it says when a host is not well.
- [New session](../docs/ios/new-session.md): the project picker's sheet, the empty chat, the branch sheet and the ways in.
- [The share sheet](../docs/ios/share.md): the extension that sends a picture or a file to a session from any app, and the Keychain item it shares with the app.
- [Fixture mode](../docs/ios/fixture-mode.md): `--fixture` and the arguments that open a screen or a state with no tapping; the chat's own are in the chat's doc.
- [TestFlight](../docs/ios/testflight.md): what a build needs and how it is made.

## UI tests

`CarrierUITests/OnboardingTests.swift` walks the first run: every screen and state, the main button 50 pt high and at the same height, and the splash only at a cold launch ([Onboarding](../docs/ios/servers.md#onboarding)).
`CarrierUITests/BackgroundTests.swift` taps the background work (the capsule, its pages, Stop all and Clear, a subagent and Back to chat, a process's Stop, a run that needs you).
`CarrierUITests/NewSessionMenuTests.swift` taps a new session: the sheet, its server selector and `+`, the empty chat, its card and the branch sheet, sending, the title's repick, the draft and the ways in.
`CarrierUITests/ProjectsTests.swift` taps the Projects tab: its groups, a project's page and back, New session, the project's sessions, the filter.
`CarrierUITests/SettingsTests.swift` taps Settings: each page's rows and none of the Mac's alone, a choice that opens its own screen, the screen of the themes, Reset asking first, and a search that opens its row.
`CarrierUITests/ConnectionTests.swift` taps the status capsule: its sheet, an approval off while offline, the toast of a swipe that cannot be done.
`CarrierUITests/CallTests.swift` opens fixture mode's call, turns the device or unfolds the Duo with it open, and keeps a picture of each state: run it on an iPhone, an iPad and an iPhone Duo.
`CarrierUITests/RemoteHostsTests.swift` opens and closes the side menu with its button and by dragging, and what it opens, and taps a host's page, a host that does not answer, Edit host and Network.
`CarrierUITests/SuggestionTests.swift` types `/` and `@` in the box and taps a row, in a session and in a new one, sends a mention, and checks the box in landscape and with large text.
`CarrierUITests/HostTests.swift` names a host in a message: the list, the tag, the question and its outcomes.
`CarrierUITests/PasteTests.swift` pastes a picture in the box, which attaches it, and words, which are written.
`CarrierUITests/FleetTests.swift` reads and taps the Fleet tab, an epic's page and an agent's session with the fixture hosts well, down, stopped, paused, old and with no Fleet ([Fleet](../docs/ios/fleet.md)).
`CarrierUITests/ShareTests.swift` sends a picture to a session through the system's share sheet; it is the one that needs a signed build ([The share sheet](../docs/ios/share.md#checks)).
`CarrierUITests/WideTests.swift` taps the wide layout ([On a wide screen](../docs/ios/servers.md#on-a-wide-screen)) and folds or turns the device: run it on an iPad and on an iPhone Duo simulator, and on a Pro Max for the one test that a phone on its side keeps its tabs.
`CarrierUITests/FeedTests.swift` launches the app in fixture mode (about 2 minutes for all) and taps the feed: the arrow to the end, with and without new answers, the status bar to the top, a scrolled-up feed that stays while an answer streams, Copy by long press and under an answer, a link, a text selection, Continue, Try again, an approval arriving in a long conversation a waiting run's card, a card's sheet, a step's whole output in it with its search, and the way back, the box sending while a turn is open, the `+` menu (with Files) and a picture taken out with its cross, a session whose server does not answer, an approval's choices at the largest text size, the lock cover in landscape, the feed turning with the phone, and the finger-sized targets.
It finds what it taps by its label as VoiceOver does; the one identifier is the feed's own (`feed`).
It has its own shared scheme, `CarrierUITests`, so `xcodebuild -scheme Carrier` and `apple/scripts/test-ios.sh` (which builds the first scheme of the project) neither build nor run it.
Run it on your own simulator, by UDID (never one other people look at), from the repository root:
`xcodebuild test -project ios/Carrier.xcodeproj -scheme CarrierUITests -configuration Release -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <folder> CODE_SIGNING_ALLOWED=NO`, and `-only-testing:CarrierUITests/FeedTests/testTryAgainOnAFailedTurn` for one.
Tests that open a link leave the app for Safari and come back; the Simulator needs no network for that.

## Build and run

From the repository root, for the simulator and with no signing:
`xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -destination 'generic/platform=iOS Simulator' -derivedDataPath ios/.build CODE_SIGNING_ALLOWED=NO build`.
To see it: boot a device (`xcrun simctl boot <udid>`), then `xcrun simctl install <udid> ios/.build/Build/Products/Debug-iphonesimulator/Carrier.app` and `xcrun simctl launch <udid> dev.ashulab.carrier.ios`.
Shut down the device you booted when you finish, and delete `ios/.build` (gitignored).

## Install on an iPhone over the network

For a phone on the same network as the Mac; away from it, use [TestFlight](../docs/ios/testflight.md).
Once: pair the phone with the Mac by cable, trust it and turn on Developer Mode (Settings > Privacy & Security).
`xcrun xctrace list devices` prints the phone's UDID.
Then, from the repository root, with `CARRIER_IOS_TEAM_ID` set and only when the person asks:

```bash
xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -configuration Release -destination "platform=iOS,id=<udid>" \
  -derivedDataPath ios/.build -allowProvisioningUpdates DEPLOYMENT_POSTPROCESSING=YES DEVELOPMENT_TEAM="$CARRIER_IOS_TEAM_ID" \
  MARKETING_VERSION="$(node -p 'require("./package.json").version')" CURRENT_PROJECT_VERSION="$(date +%y%m%d%H%M)" build
xcrun devicectl device install app --device <udid> ios/.build/Build/Products/Release-iphoneos/Carrier.app
```

It installs over the app already there, TestFlight's included.
Never uninstall first: that loses the paired hosts.
A first install can drop with "Connection interrupted", and a retry works.
`xcrun devicectl device process launch` fails while the phone is locked.

## Tree

- `Carrier/`: the app's sources (`Onboarding/`, `Shell/` (the tabs' shell: `RootShell`, `SideMenu`, `HostsMenu`, `SettingsScreen`, `ShellActions`, and the Projects tab's `Projects*` and `ProjectPageScreen`, `SessionsByStatePage` and `ChatDestinations`: [the shell](../docs/ios/servers.md#the-shell)), `Settings/` (the pages of Settings and the screen of each choice), `Servers/`, `Lock/`, `Sessions/`, `Fleet/`, `Chat/` (`Chat/Background/`: the capsule, its pages and a subagent's view), `NewSession/`, `MessageBox/`, `Showcase.swift` and `CodeShowcase.swift` for fixture mode's showcases of the `CarrierUI` pieces, reached from the Remote Hosts tab's last rows; `--fixture-open code` opens the second, `--fixture-code-at <block|long|file|diff>` scrolls it; `FeedShowcase.swift` shows the feed's views of the agent's work, `--fixture-open feed`, `--fixture-feed-at <steps|live|failed|handover|handback|prep>`), a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`, `Fixtures/fleet.json`).
- `Share/`, `Share-Info.plist` and `Share.entitlements`: the share sheet's extension; `Carrier.entitlements` is the app's.
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- `CarrierUITests/` (a synchronized folder too) and `Carrier.xcodeproj/xcshareddata/xcschemes/CarrierUITests.xcscheme`: the UI tests and their scheme.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).
Inside the chat's feed every surface is solid: the feed sets `.environment(\.solidSurfaces, true)`, and `glassSurface` is then flat in every piece of `CarrierUI` in it.

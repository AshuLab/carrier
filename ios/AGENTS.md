# ios

The iPhone app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It opens on the onboarding with no server and on the sessions screen with one, and has no signing for a device, no TestFlight and no tests of its own (its build and the Simulator are the check; what is not a view is tested in `CarrierCoreTests`).
The only permission it asks for is the camera, when Scan code is tapped (`INFOPLIST_KEY_NSCameraUsageDescription` in the project's build settings).

## Onboarding

`Carrier/Onboarding/`: welcome, what is needed, the server, all set, with no Skip (`OnboardingView`).
Tailscale is a reminder with Open Tailscale and no state: iOS cannot see another app's VPN, and the server step is where a server that does not answer says "Is Tailscale on?".
The server step is `ServerStep` over `ServerEntryModel`, which calls `CarrierCore`'s `ServerEntry` (typed address or a server code's link plus an optional token: add, update the same server id, ask for a token, no answer, different version); reuse it as the Servers view's + step.
Scan code (`ScannerScreen`, VisionKit's `DataScannerViewController`) asks for the camera then and never at launch; a refusal, or no scanner (the Simulator), leaves typing the address with a line that says so.
A pasted `carrier://` link works in the address field.

## Sessions

`Carrier/Sessions/`: `SessionsPlaceholder` is the shell (the stack, the server button and the sheet it opens, which another slice replaces) around `SessionsScreen`, a native `List` of `CarrierCore`'s `SessionsList`.
`SessionsList` holds what the Mac sidebar's rules give (By host with two or more servers, Pinned on top, the filter and the sort, the search with the archived, Snoozed and Archive) and the actions on the session's own server (pin, snooze, mark as unread, archive, restore, rename, delete), each optimistic and put back with a message when the server refuses.
Its changes come from the servers' change notices (`AllSessions.updates()`), never a poll; the one timer is the minute that redraws the ages (`TickingTimeline`) and a one-shot wake for the next snooze.
Swipes: leading pins, trailing archives (full swipe) and snoozes (a dialog of `snoozeOffers`); the long press is `SessionMenuView`, the Mac's `sessionMenu` without the terminal items.
A row opens nothing yet (the chat comes later); the rows are solid and Liquid Glass stays on the bars, the search and the sheet's controls.
New logic goes in `SessionsList` (tested in `SessionsListTests`), not in these views.

## Servers

The phone has no This Mac: `PhoneServers` points `ServerRegistry.shared` at `servers.json` in the app's own Application Support (`Carrier/app/state/servers.json`) with each token in the Keychain (`KeychainTokenStore`, the Mac's too), and says `thisMac: false`, so the connections (`HostConnections.shared`) are the servers added and nothing else.
A server is looked at with `checkServer` (`CarrierCore`'s `GET /info`: answered, needs a token, no answer, a protocol the app does not speak); the lowest protocol the phone speaks is `lowestSupportedProtocol`.
The WebSocket does not survive the background: the app calls `HostConnections.foreground(_:)` with the scene phase, so every host is let go on leaving and read again, at once, on coming back.
Screens read each connection's own state and `updates()` and never the transport, so what brings a change (the WebSocket now, a push later) can change without them.

## Fixture mode

`--fixture` starts the app on fake servers and keeps nothing: no Keychain, no file, no network.
`Carrier/Fixtures/hosts.json` (bundled with the app) lists them, each a WebSocket on loopback played by `CarrierCore`'s `FixtureHosts`, with the sessions the file gives it:

- `Mac Studio` and `Work Mac` answer (`"access": "open"`: `GET /info` and the sessions, no token, like an own device on Tailscale).
- `Home server` asks for a token (`"access": "token"`: 401 until `Authorization: Bearer fixture-token`, `FixtureHosts.token`).
- `build-box` does not answer (`"access": "down"`: nobody listens, the connection is refused).

The fixture servers also answer archive, rename and delete (a working session refuses the first and the last: "Stop the session first"), keep pins, snoozes and seen marks, and push the change notice.

Launch it on a booted simulator you picked by UDID: `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture`.
The Simulator has no camera, so fixture mode helps walk the onboarding (`PhoneServers.swift`, `FixtureScript`):

- `--fixture-empty`: the fake servers run but none is added, so the app opens on the onboarding.
  The server step lists each as a chip whose tap plays scanning its code (`Home server + token` is the code with the token, `lab (older)` a server on protocol 1 for the "different version" state, `build-box` the one that does not answer).
- `--fixture-many <n>` gives each answering server n more generated sessions (12 projects, every state, agents, worktrees, pins, snoozes, archived), to scroll a long list; `--fixture-host-down` stops the first server 8 seconds in, so its rows stay, dimmed.
- `--fixture-step <welcome|needs|server|done>` opens the onboarding on that step.
- `--fixture-enter "<chip name>"` fills the server step as that scan would and tries it; `--fixture-token <token>` adds a token (`fixture-token` is the right one).
- For example, `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture --fixture-empty --fixture-step server --fixture-enter "Home server"` shows the token asked.
A host that plays the gateway is `FixtureGate` in front of the host's WebSocket; a new state of a fixture server goes in `FixtureHosts` and `hosts.json`, never in the app.

## Build and run

From the repository root, for the simulator and with no signing:
`xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -destination 'generic/platform=iOS Simulator' -derivedDataPath ios/.build CODE_SIGNING_ALLOWED=NO build`.
To see it: boot a device (`xcrun simctl boot <udid>`), then `xcrun simctl install <udid> ios/.build/Build/Products/Debug-iphonesimulator/Carrier.app` and `xcrun simctl launch <udid> dev.ashulab.carrier.ios`.
Shut down the device you booted when you finish, and delete `ios/.build` (gitignored).

## Tree

- `Carrier/`: the app's sources (`Onboarding/`, `Sessions/`, `Showcase.swift` for fixture mode's showcase of the `CarrierUI` pieces), a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`).
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).

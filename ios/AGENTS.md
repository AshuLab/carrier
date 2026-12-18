# ios

The iPhone app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It is a shell for now: one scrolling screen with a debug list of the servers (what each says of itself) over the `CarrierUI` pieces the phone draws (the theme, icons, marks, a fold card and the running animations), with no signing for a device, no TestFlight, no permissions and no tests (its build is the check; what is not a view is tested in `CarrierCoreTests`).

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

Launch it on a booted simulator you picked by UDID: `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture`.
A host that plays the gateway is `FixtureGate` in front of the host's WebSocket; a new state of a fixture server goes in `FixtureHosts` and `hosts.json`, never in the app.

## Build and run

From the repository root, for the simulator and with no signing:
`xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -destination 'generic/platform=iOS Simulator' -derivedDataPath ios/.build CODE_SIGNING_ALLOWED=NO build`.
To see it: boot a device (`xcrun simctl boot <udid>`), then `xcrun simctl install <udid> ios/.build/Build/Products/Debug-iphonesimulator/Carrier.app` and `xcrun simctl launch <udid> dev.ashulab.carrier.ios`.
Shut down the device you booted when you finish, and delete `ios/.build` (gitignored).

## Tree

- `Carrier/`: the app's sources, a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`).
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).

# Servers, onboarding and the lock on the iPhone

## Onboarding

`Carrier/Onboarding/`: welcome, what is needed, the server, all set, with no Skip (`OnboardingView`).
Tailscale is a reminder with Open Tailscale and no state: iOS cannot see another app's VPN, and the server step is where a server that does not answer says "Is Tailscale on?".
The server step is `ServerStep` over `ServerEntryModel`, which calls `CarrierCore`'s `ServerEntry` (typed address or a server code's link plus an optional token: add, update the same server id, ask for a token, no answer, different version); reuse it as the Servers view's + step.
Scan code (`ScannerScreen`, VisionKit's `DataScannerViewController`) asks for the camera then and never at launch; a refusal, or no scanner (the Simulator), leaves typing the address with a line that says so.
A pasted `carrier://` link works in the address field.

## Servers

The phone has no This Mac: `PhoneServers` points `ServerRegistry.shared` at `servers.json` in the app's own Application Support (`Carrier/app/state/servers.json`) with each token in the Keychain (`KeychainTokenStore`, the Mac's too), and says `thisMac: false`, so the connections (`HostConnections.shared`) are the servers added and nothing else.
A server is looked at with `checkServer` (`CarrierCore`'s `GET /info`: answered, needs a token, no answer, a protocol the app does not speak); the lowest protocol the phone speaks is `lowestSupportedProtocol`.
The WebSocket does not survive the background: the app calls `HostConnections.foreground(_:)` with the scene phase, so every host is let go on leaving and read again, at once, on coming back.
Screens read each connection's own state and `updates()` and never the transport, so what brings a change (the WebSocket now, a push later) can change without them.

The Servers view (`Servers/`, `ServersView`) lists every connection with its tile (`ServerTile`: the icon in the color the person gave it, a dot for the state), name, address, version or what is wrong, a swipe that removes after a confirmation, the + (`AddServerView`: `ServerStep` with `heading: false` as a full view) and the app's version at the end.
The state is `CarrierCore`'s `ServerStanding` (the connection's reach, which says "needs an update" for a hello on another protocol, `HostConnection.answeredAt` for "Not answering · 2 min ago").
A server opens `ServerPage`: name, icon and color (`ServerIconColorPicker`, kept as they are tapped), address, how it gets in (a token kept in the Keychain, or "Your device"), Carrier's version and protocol read from `/info` when the page opens, Reconnect, Hide from Sessions and Remove server (its token goes with it).
Hide from Sessions is `ServerRecord.hidden`, kept in `servers.json` on the device: the server stays connected and listed here, and the sessions list leaves out the connections with `isHidden` (`sidebarSessions(hidden:)`).
The Sessions list has no header for a server any more: a server that does not answer or wants a token or an update is a row at the top of the list that opens its page here, and the filter button's Server submenu narrows the list to one.
A server that wants a token (401, for example a rotated one) shows `TokenCard` first on its page: the field and Connect, through `ServerEntry.give(token:to:)`, which keeps the token in the Keychain only when the server accepts it and reads the connection again.
A server on a protocol the app does not speak shows `VersionNeededCard` (which side to update, and the command for the server) and is not talked to beyond its hello.
`ServiceConnection.open` refuses a hello whose protocol `protocolMatch` rejects before anything is asked, so the connection's reach is `HostReach.differentVersion` (`HostConnection.versionCheck`) with no `/info` look and no extra round trip when the app comes back.
The reader asks again at its back-off, so an updated server is found by itself, and Reconnect asks at once; the `/info` read stays where a person acts (onboarding, the Servers view, a server's page) and fills in the versions.
The Security group (`SecurityGroup`: Require Face ID and After, with a line under) goes between the servers and the version; turning Require Face ID off asks for Face ID first.

## Lock

`Lock/`: the app locks when it comes back after the time chosen in the Security group (on by default, after 1 minute; `lock.require` and `lock.delay` in `design/preferences.json`, read as `AppPreferences.lockRequired` and `lockDelay`).
`CarrierCore`'s `LockRule` (the setting, whether the app keeps a server (with none, the onboarding is up and nothing locks), when the app left, now: a cold launch locks, a clock that went back locks) and `LockGate` (what the scene's changes leave: only a return from the *background* can lock, and the automatic ask is spent once, so the scene turning active after the Face ID sheet closed cannot loop) are the tested part; `AppLock` only feeds them the scene's notifications and `LAContext`.
`AppLock` listens to `UIScene`'s own notifications, not `scenePhase`: they arrive synchronously on leaving, so the cover is up before the app switcher's picture.
The cover is a window of its own (`LockWindow`, above alerts, opaque, modal for VoiceOver), because a sheet such as the Servers view is not under a SwiftUI overlay; it shows only the mark while the app is away and the title, a line and Unlock while locked, and the root draws nothing while locked.
The prompt is `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`: Face ID with the passcode as fallback, asked once on return and by the button, never while one is open.
An iPhone with no passcode cannot ask, so it never locks and the group says so: nobody is shut out.
In fixture mode the app never locks unless `--fixture-lock` is given (so the other screens' screenshots stay open); `--fixture-lock-hold` also keeps the prompt from opening on its own, to photograph the Locked screen.
In the Simulator, `xcrun simctl spawn <udid> notifyutil -s com.apple.BiometricKit.enrollmentChanged 1` then `-p` on the same name enrolls Face ID, and `notifyutil -p com.apple.BiometricKit_Sim.pearl.match` (or `.nomatch`) answers the prompt.

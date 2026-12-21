# Servers, onboarding and the lock on the iPhone

## Onboarding

`Carrier/Onboarding/`: welcome, connect, connected, with no Skip (`OnboardingView`; the approved design is `docs/research/ios-app-design/onboarding-review.html`).
The machine the agents run on is the "host" here: it may be a Linux box.
Every screen uses one scale: 28 bold titles, 17 text and buttons, 15 semibold row names, 13 details; 24 at the sides, 8 from title to text, 24 to the content, 12 between cards.
The foot (`OnboardingFoot`) is on every screen: the 50 pt glass button at the same height, the second action under it as a link, and three dots.

- Splash: at a cold launch only, never on coming back, the mark flies in from the right, its four pieces lock together and the word comes up (1.5 s), then the welcome, or the app once it has a server (`SplashCover`, from `CarrierApp`).
  The system's own launch screen stays still.
- One mark is drawn over the screens (`travellingMark(to:assemble:)`, each screen says where with `MarkSlot`), so it travels from the splash to the welcome and to the small one of the connect step.
- Connect: the phone, Tailscale and the host, a pill that says whether Tailscale is on, and two tabs, Desktop app and Terminal (`brew install ashulab/tap/carrier`, `carrier server --listen tailscale`, `carrier server status`, each with Copy).
  `Tailscale.isOn` looks for a `utun` interface with an address of Tailscale's ranges (`isTailscaleAddress`), every 2 seconds while the screen shows: it is a guess, since iOS tells an app nothing of another's VPN, so it never blocks Scan code, and off the pill opens Tailscale.
  It has not been proven on a physical iPhone.
- Scan code (`ScannerScreen`, VisionKit's `DataScannerViewController` under a frame and a beam) asks for the camera then and never at launch; a refusal, or no scanner (the Simulator), leaves the address form with a line that says so.
- Type the address instead is `ServerStep` over `ServerEntryModel`, which calls `CarrierCore`'s `ServerEntry` (typed address or a server code's link plus an optional token: add, update the same server id, ask for a token, no answer, different version); Add server of the Servers tab is the same form with its own Scan code button.
  A pasted `carrier://` link works in the address field.
- A host that asks for a token and one that does not answer are screens of their own (`TokenScreen`, `NothingAnsweredScreen`); the other problems are cards of the address form.
- Connected: the mark arrives from the right, and only then the rings spread, the words come and the numbers count up (`ConnectedStep`): the active sessions, the projects, the agents found and the latest session that needs the person, each left out while the host has not said it (`CarrierCore`'s `ConnectedSummary`).
- Face ID is not a step: it is on by default and its toggle is in Settings.
- Reduce Motion stills the mark, the wakes, the traffic, the beam and the rings.

## The shell

`Shell/RootShell` is what the app shows once a server is added: a `TabView` of four tabs, Sessions, Projects, Servers and Settings, each with its own navigation stack, in the system's Liquid Glass tab bar with icons only (VoiceOver has their words).
The bar, its size, its place and the glass lens that follows a finger dragged over it are the system's: the app draws none of it.
The round button apart from the group is a fifth tab with `role: .prominent` that is never selected (the selection's setter runs its action instead): New session on Sessions, Projects and Settings (the project picker), and Add server (the server icon with a +) on Servers, where it opens `AddServerView` as a full cover.
The system's bar takes no menu on a long press of a tab, so there is none.
Sessions carries the count of the sessions that need the person (`SessionsList.waiting`), and Servers a "!" while any server does not answer, needs a token or needs an update (`serversNeedAttention`, over each connection's `ServerStanding`), so a server that fails shows on every tab; both badges are orange (`UITabBarAppearance`).
The system colors the round button, which takes no tint.
A page pushed over a tab's root (a chat, Snoozed, Archive, a project, a server's page) hides the bar with `toolbarVisibility(.hidden, for: .tabBar)`, so a new destination needs that line.
The shell owns the one `SessionsList` and starts it, the New session sheet and the Servers tab's path; a screen inside a tab asks the shell through `ShellActions` (`openServers(id)` goes to the Servers tab and, with an id, to that server's page; `newSession()`).
The app's lock covers it all (`list.covered` follows `lock.locked`).

Projects (`Shell/ProjectsScreen`) is the Sessions tab's look: the title "Projects" large and heavy on the same row as the search and filter glass pill (`ProjectsTitle`: an inline bar with the title as its leading item), and no line under it except while a filter or a search is on (what the filter keeps, "With sessions · Mac Studio only", or how many projects the search found).
It lists the projects of every server that answers, from `NewSessionPicker`, as one rounded group for each server with a hairline between its projects and a header in the Sessions groups' style: the server's icon and name at the left and how many projects it shows at the right (a server that does not answer is dimmed and says "Not answering" there).
A row is the 38 pt tile, the name (15 pt medium), the repository or folder (12 pt, grey) and, at the end, "n sessions" (nothing for none; `projectCounts`, from the shared `SessionsList` rows by server and base folder, `sessionsOfProject`) and a chevron.
The filter is one native menu (`ProjectsFilterMenu`), the Sessions button's pattern: Sort by (Recent activity, Name, Most sessions), Show (All, With sessions, Without sessions), Server (ticks, only with two or more servers) and Clear filters, with a count on the button (`PhoneProjectFilter`, `phoneProjectSections`; kept while the tab lives, not on the device).
Recent activity is the order the new session's picker already gives (`projectList` by the latest session in the project's folder, over the server's active and archived sessions, the pinned first), so it is not computed again; Name and Most sessions re-sort inside each server.
The search is the native toolbar one and matches name, repository, path and tag (`NewSessionPicker.query`).
A tap opens the project's page (`ProjectPageScreen`), pushed over the tab, so the tab bar hides.
The page is the Mac's own, read only: the top bar has the back button and, at the top right, a compact accent "+ New session" capsule that opens `NewSessionFlow` as a sheet already on the write screen of this project and its server (`starting:`, the picker skipped); a long name is cut in the header and never moves the buttons.
Then the header (a 64 pt tile, the name, a dot for how the server stands, the server and the repository) and grouped lists: Location (the folder as monospaced text, and GitHub, which opens the repository), Sessions (one row, "Sessions of this project" with the count, pushing `ProjectSessionsPage`: the project's sessions grouped by state as the Mac does, the snoozed ones last, `projectSessionGroups`, each opening its chat on the Projects stack), New sessions (Offer this project, Start with, and for a git project Work in and Base branch, each a value with no chevron and no switch, `ProjectNewSessionValues`) and, for a git project, Worktrees and disk (the total with when the server measured it, the colored bar, the main clone and Sessions, Epics and Other with what each holds and its size, `ProjectRefsModel.diskParts`).
Its only request that changes anything is Check again, which asks the server to measure (`ProjectRefsModel.checkAgain`, as the Mac's); opening the page only reads the figures the server has.
The data is `ProjectsModel` of the project's server, the same one the picker holds and follows (`NewSessionPicker.projectsModel(for:)`), so the phone has one for each server and no second model; the list stops following the servers' notices when the tab goes.
Left for the Mac for now: Reveal in Finder, Actions, Clean up, Fleet watching, Remove from Carrier, the tag editor and every edit of a New sessions setting.
Settings (`SettingsScreen`, "This iPhone") holds the Security group and nothing else; both tabs have an empty top bar.

## Servers

The phone has no This Mac: `PhoneServers` points `ServerRegistry.shared` at `servers.json` in the app's own Application Support (`Carrier/app/state/servers.json`) with each token in the Keychain (`KeychainTokenStore`, the Mac's too), and says `thisMac: false`, so the connections (`HostConnections.shared`) are the servers added and nothing else.
A server is looked at with `checkServer` (`CarrierCore`'s `GET /info`: answered, needs a token, no answer, a protocol the app does not speak); the lowest protocol the phone speaks is `lowestSupportedProtocol`.
The WebSocket does not survive the background: the app calls `HostConnections.foreground(_:)` with the scene phase, so every host is let go on leaving and read again, at once, on coming back.
Screens read each connection's own state and `updates()` and never the transport, so what brings a change (the WebSocket now, a push later) can change without them.

The Servers tab (`Servers/`, `ServersView`) has the large title "Servers" with a line that counts them ("4 servers · 1 not answering · 1 needs a token", `serversSummary`) and lists every connection with its tile (`ServerTile`: the icon in the color the person gave it, a dot for the state), name, address, version or what is wrong, a swipe that removes after a confirmation and the app's version at the end; its top bar is empty, and a server is added with the tab bar's round button (`AddServerView`: `ServerStep` with `heading: false` and its Scan code button, as a full view).
The state is `CarrierCore`'s `ServerStanding` (the connection's reach, which says "needs an update" for a hello on another protocol, `HostConnection.answeredAt` for "Not answering · 2 min ago").
A server opens `ServerPage`: name, icon and color (`ServerIconColorPicker`, kept as they are tapped), address, how it gets in (a token kept in the Keychain, or "Your device"), Carrier's version and protocol read from `/info` when the page opens, Reconnect, Hide from Sessions and Remove server (its token goes with it).
Hide from Sessions is `ServerRecord.hidden`, kept in `servers.json` on the device: the server stays connected and listed here, and the sessions list leaves out the connections with `isHidden` (`sidebarSessions(hidden:)`).
The Sessions list has no header for a server any more: a server that does not answer or wants a token or an update is a row at the top of the list that opens its page here, and the filter button's Server submenu narrows the list to one.
A server that wants a token (401, for example a rotated one) shows `TokenCard` first on its page: the field and Connect, through `ServerEntry.give(token:to:)`, which keeps the token in the Keychain only when the server accepts it and reads the connection again.
A server on a protocol the app does not speak shows `VersionNeededCard` (which side to update, and the command for the server) and is not talked to beyond its hello.
`ServiceConnection.open` refuses a hello whose protocol `protocolMatch` rejects before anything is asked, so the connection's reach is `HostReach.differentVersion` (`HostConnection.versionCheck`) with no `/info` look and no extra round trip when the app comes back.
The reader asks again at its back-off, so an updated server is found by itself, and Reconnect asks at once; the `/info` read stays where a person acts (onboarding, the Servers tab, a server's page) and fills in the versions.
The Security group (`SecurityGroup`: Require Face ID and After, with a line under) is the Settings tab's; turning Require Face ID off asks for Face ID first.

## Lock

`Lock/`: the app locks when it comes back after the time chosen in the Security group (on by default, after 1 minute; `lock.require` and `lock.delay` in `design/preferences.json`, read as `AppPreferences.lockRequired` and `lockDelay`).
`CarrierCore`'s `LockRule` (the setting, whether the app keeps a server (with none, the onboarding is up and nothing locks), when the app left, now: a cold launch locks, a clock that went back locks) and `LockGate` (what the scene's changes leave: only a return from the *background* can lock, and the automatic ask is spent once, so the scene turning active after the Face ID sheet closed cannot loop) are the tested part; `AppLock` only feeds them the scene's notifications and `LAContext`.
`AppLock` listens to `UIScene`'s own notifications, not `scenePhase`: they arrive synchronously on leaving, so the cover is up before the app switcher's picture.
The cover is a window of its own (`LockWindow`, above alerts, opaque, modal for VoiceOver), because a sheet such as New session is not under a SwiftUI overlay; it shows only the mark while the app is away and the title, a line and Unlock while locked, and the root draws nothing while locked.
The prompt is `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`: Face ID with the passcode as fallback, asked once on return and by the button, never while one is open.
An iPhone with no passcode cannot ask, so it never locks and the group says so: nobody is shut out.
In fixture mode the app never locks unless `--fixture-lock` is given (so the other screens' screenshots stay open); `--fixture-lock-hold` also keeps the prompt from opening on its own, to photograph the Locked screen.
In the Simulator, `xcrun simctl spawn <udid> notifyutil -s com.apple.BiometricKit.enrollmentChanged 1` then `-p` on the same name enrolls Face ID, and `notifyutil -p com.apple.BiometricKit_Sim.pearl.match` (or `.nomatch`) answers the prompt.

# Remote Hosts, onboarding and the lock on the iPhone

## Onboarding

`Carrier/Onboarding/`: welcome, connect, connected, with no Skip (`OnboardingView`; the approved design is `docs/research/ios-app-design/onboarding-review.html`).
The machine the agents run on is the "host" here: it may be a Linux box.
The phone says "Remote Hosts" and "host" where a person reads, as the Mac does; types, files and this doc's name keep "server".
Every screen uses one scale: 28 bold titles, 17 text and buttons, 15 semibold row names, 13 details; 24 at the sides, 8 from title to text, 24 to the content, 12 between cards.
The foot (`OnboardingFoot`) is on every screen: the 50 pt glass button at the same height, the second action under it as a link, and three dots.

- Splash: at a cold launch only, never on coming back, the mark flies in from the right, its four pieces lock together and the word comes up (1.5 s), then the welcome, or the app once it has a server (`SplashCover`, from `CarrierApp`).
  The system's own launch screen stays still.
- One mark is drawn over the screens (`travellingMark(to:assemble:)`, each screen says where with `MarkSlot`), so it travels from the splash to the welcome and to the small one of the connect step.
- Connect: the phone, Tailscale and the host, a pill that says whether Tailscale is on, and two tabs, Desktop app and Terminal (`brew install ashulab/tap/carrier`, `carrier server --listen tailscale`, `carrier server status`, each with Copy).
  `Tailscale.isOn` looks for a `utun` interface with an address of Tailscale's ranges (`isTailscaleAddress`), every 2 seconds while the screen shows: it is a guess, since iOS tells an app nothing of another's VPN, so it never blocks Scan code, and off the pill opens Tailscale.
  It has not been proven on a physical iPhone.
- Scan code (`ScannerScreen`, VisionKit's `DataScannerViewController` under a frame and a beam) asks for the camera then and never at launch; a refusal, or no scanner (the Simulator), leaves the address form with a line that says so.
- Type the address instead is `ServerStep` over `ServerEntryModel`, which calls `CarrierCore`'s `ServerEntry` (typed address or a server code's link plus an optional token: add, update the same server id, ask for a token, no answer, different version); the Remote Hosts tab's add step is the same form with its own Scan code button.
  A pasted `carrier://` link works in the address field.
- A host that asks for a token and one that does not answer are screens of their own (`TokenScreen`, `NothingAnsweredScreen`); the other problems are cards of the address form.
- Connected: the mark arrives from the right, and only then the rings spread, the words come and the numbers count up (`ConnectedStep`): the active sessions, the projects, the agents found and the latest session that needs the person, each left out while the host has not said it (`CarrierCore`'s `ConnectedSummary`).
- Face ID is not a step: it is on by default and its toggle is in Settings.
- Reduce Motion stills the mark, the wakes, the traffic, the beam and the rings.

## The shell

`Shell/RootShell` is what the app shows once a server is added: a `TabView` of four tabs, Sessions, Projects, Remote Hosts and Settings, each with its own navigation stack, in the system's Liquid Glass tab bar with icons only (VoiceOver has their words).
The bar, its size, its place and the glass lens that follows a finger dragged over it are the system's: the app draws none of it.
The round button apart from the group is a fifth tab with `role: .prominent` that is never selected (the selection's setter runs its action instead): New session on Sessions, Projects and Settings (the project picker, a sheet at part of the screen; then the new session's chat on that tab's stack: [New session](new-session.md)), and Add Remote Host (the server icon with a +) on Remote Hosts, where it opens Add Remote Host (`OnboardingView(adding:)`) as a full cover.
The button never becomes the selected tab: SwiftUI has no tab that only acts, so `ActionTabGate` answers UIKit's `shouldSelectTab` with no and runs the action, else the button's empty page shows, black.
The system's bar takes no menu on a long press of a tab, so there is none.
Sessions carries the count of the sessions that need the person (`SessionsList.waiting`), and Remote Hosts a "!" while any host needs the person: a token, a block to lift or an update (`serversNeedAttention`, over each connection's `ServerStanding`), not one that does not answer, which may come back by itself; both badges are orange (`UITabBarAppearance`).
The system colors the round button, which takes no tint.
A page pushed over a tab's root (a chat, Snoozed, Archive, a project, a host's page and what it pushes) hides the bar with `toolbarVisibility(.hidden, for: .tabBar)`, so a new destination needs that line.
The shell owns the one `SessionsList` and starts it, the New session sheet and each tab's path; a screen inside a tab asks the shell through `ShellActions` (`openServers(id)` goes to the Remote Hosts tab and, with an id, to that host's page; `newSession(only)` and `startSession(start)` are [New session](new-session.md)'s).
The app's lock covers it all (`list.covered` follows `lock.locked`).

### On a wide screen

An iPad and an open iPhone Duo run the same app, with the sessions in a sidebar and everything else beside them (`RootShell.split`, a `NavigationSplitView`).
It is used when both size classes are regular: a folded Duo, a narrow iPad window and a large iPhone on its side keep the tabs.
Both layouts share the tab, the stacks and the models, so folding, turning or resizing keeps the place.
`ChatHandover` (`Chat/HeldConversation.swift`) hands a chat rebuilt by that change the conversation it had, with its message box, its uploads and the row being read (`FeedPlace`), for 2 seconds after its screen left.
On a wide screen it keeps the conversation left last until another takes its place, so a visit to Projects, Remote Hosts or Settings gives it back as it was.
A sheet that is open while the layout changes closes or starts over.

- The sidebar is `SessionsScreen` with `openBeside`: rows with no card, the open session or draft marked (`openKey`, `openDraft`), Snoozed and Archive pushed inside it, and the search always shown under the title.
- Its foot (`SidebarFoot`) opens Projects, Remote Hosts and Settings beside the list, and a second tap goes back to the conversation.
  The round button is New session, or Add Remote Host while Remote Hosts is open, as in the tabs.
- Under 750 pt of width the sidebar comes over the conversation and leaves when something is chosen.
- While the sidebar is out of sight, a chat's bar says how many other sessions need the person (`WaitingBeside`), and a tap on it opens the sidebar.
  Its value is set on the split view: set inside the detail column, it does not reach a pushed chat.
- A draft discarded in the sidebar while its chat is open goes for good: the chat forgets it before it leaves (`NewSessionPicker.forget`, `ChatHandover.discardDraft`).
- The sidebar says the connection notices while it shows beside the rest (`sidebarSaysNotices`), so they are not said twice.
- The feed and the message box keep to a centered column (`FeedLayout.column(of:)`).
- A call covers everything and is held by the shell (`ShellActions.call`), not by the host's page: folding, turning or resizing makes the pages again, and the call goes on.
  `CallShape` (`Call/CallScreen.swift`) gives it its room: the eclipse over the controls, or each in a half when the room is wide and there are words, a question or a box in a low room.
  A half folded iPhone Duo has the eclipse in one half and the controls in the other, with nothing on the fold (`reservedRegions(kind: .division)`).

The app has one window on an iPad (`UIApplicationSupportsMultipleScenes` is false in `Info.plist`): the lock's cover and the scene's phase are kept for one.

Projects (`Shell/ProjectsScreen`) is the Sessions tab's look: the title "Projects" large and heavy on the same row as the search and filter glass pill (`ProjectsTitle`: an inline bar with the title as its leading item), and no line under it except while a filter or a search is on (what the filter keeps, "With sessions · Mac Studio only", or how many projects the search found).
It lists the projects of every server that answers, from `NewSessionPicker`, as one rounded group for each server with a hairline between its projects and a header in the Sessions groups' style: the server's icon and name at the left and how many projects it shows at the right (a server that does not answer is dimmed and says "Not answering" there).
A row is the 38 pt tile, the name (15 pt medium), the repository or folder (12 pt, grey) and, at the end, "n sessions" (nothing for none; `projectCounts`, from the shared `SessionsList` rows by server and base folder, `sessionsOfProject`) and a chevron.
The filter is one native menu (`ProjectsFilterMenu`), the Sessions button's pattern: Sort by (Recent activity, Name, Most sessions), Show (All, With sessions, Without sessions), Server (ticks, only with two or more servers) and Clear filters, with a count on the button (`PhoneProjectFilter`, `phoneProjectSections`; kept while the tab lives, not on the device).
Recent activity is the order the new session's picker already gives (`projectList` by the latest session in the project's folder, over the server's active and archived sessions, the pinned first), so it is not computed again; Name and Most sessions re-sort inside each server.
The search is the native toolbar one and matches name, repository, path and tag (`NewSessionPicker.query`).
A tap opens the project's page (`ProjectPageScreen`), pushed over the tab, so the tab bar hides.
The page is the Mac's own, read only: the top bar has the back button and, at the top right, a round New session button (the compose icon, as on a host's page) that pushes the new session's chat on this project and its server (the picker skipped); a long name is cut in the header and never moves the buttons.
Once the header has scrolled under the bar, the bar says the name (`titleOnScroll`); a host's page does the same.
Then the header (a 64 pt tile, the name, a dot for how the server stands, the server and the repository) and grouped lists: Location (the folder as monospaced text, and GitHub, which opens the repository), Sessions (one row, "Sessions of this project" with the count, pushing `SessionsByStatePage`: the project's sessions grouped by state as the Mac does, the snoozed ones last, `projectSessionGroups`, each opening its chat on the Projects stack), New sessions (Offer this project, Start with, and for a git project Work in and Base branch, each a value with no chevron and no switch, `ProjectNewSessionValues`) and, for a git project, Worktrees and disk (the total with when the server measured it, the colored bar, the main clone and Sessions, Epics and Other with what each holds and its size, `ProjectRefsModel.diskParts`).
Its only request that changes anything is Check again, which asks the server to measure (`ProjectRefsModel.checkAgain`, as the Mac's); opening the page only reads the figures the server has.
The data is `ProjectsModel` of the project's server, the same one the picker holds and follows (`NewSessionPicker.projectsModel(for:)`), so the phone has one for each server and no second model; the list stops following the servers' notices when the tab goes.
Left for the Mac for now: Reveal in Finder, Actions, Clean up, Fleet watching, Remove from Carrier, the tag editor and every edit of a New sessions setting.
Settings (`SettingsScreen`) holds the Security group and nothing else; its title and search button are those of the other tabs, and a search that matches no word of the group says so.
The Remote Hosts tab has an empty top bar.

## Remote Hosts

The phone has no This Mac: `PhoneServers` points `ServerRegistry.shared` at `servers.json` in the app's own Application Support (`Carrier/app/state/servers.json`) with each token in the Keychain (`KeychainTokenStore`, the Mac's too), and says `thisMac: false`, so the connections (`HostConnections.shared`) are the servers added and nothing else.
A server is looked at with `checkServer` (`CarrierCore`'s `GET /info`: answered, needs a token, no answer, a protocol the app does not speak); the lowest protocol the phone speaks is `lowestSupportedProtocol`.
The WebSocket does not survive the background: the app calls `HostConnections.foreground(_:)` with the scene phase, so every host is let go on leaving and read again, at once, on coming back.
Coming back, each host's old connection is replaced and not reused; how a socket that died unseen is found otherwise is in [the Mac's sessions](../macos/sessions.md#how-the-app-reads-the-sessions-service).
Screens read each connection's own state and `updates()` and never the transport, so what brings a change (the WebSocket now, a push later) can change without them.

The Remote Hosts tab (`Servers/`, `ServersView`) has the title on the tab's title row (`screenTitle`, as Sessions) and no line under it.
It lists every host with its tile (`ServerTile`: the icon in the color the person gave it, a dot for the state), name and then address and version, or what is wrong (in orange only when the person has to act, else grey).
While a host does not answer, needs a token or needs an update, those are a "Needs attention" group on top and the rest "Connected"; with none there are no headers.
A pull looks at every host again, a swipe from the left reconnects one, a swipe from the right removes it after a confirmation, and the app's version is at the end; a host is added with the tab bar's round button: the onboarding's connect step (`OnboardingView(adding:)`) as a full view, with its address, token and no-answer screens, a close button and no dots, closing once the host is added.
The state is `CarrierCore`'s `ServerStanding` (the connection's reach, which says "needs an update" for a hello on another protocol, `HostConnection.answeredAt` for "Not answering · 2 min ago").

A host opens `ServerPage`, which keeps color for what needs the person.
The bar has back, Edit host and New session (off while the host does not answer; its picker shows only this host's projects).
Under the header (tile, name, a dot and the state) come:
- Now: this host's sessions that need the person or are working, three at most (`hostNowSessions`), with the Sessions list's badge (`SessionPillView`); a tap opens the chat on this stack (`Shell/ChatDestinations.swift`).
- Limits: each agent account's windows from the host's `usage` quotas (`hostLimits`; local servers are no account), with the Mac's `QuotaBar` and `QuotaPercent`.
- All sessions, Projects, Usage of the last 7 days and Network, each pushed.
- The computer's name and its Carrier version.

A hidden host's page shows its sessions and projects all the same (`SessionsList.allRows`).
The Usage page (`HostUsagePage`, with `HostUsageCharts` and `HostUsageTables`) is the Mac's consumption, from its own `UsageStore` (so the page's Limits keep their query), every number and word `CarrierCore`'s (`usageFigures`, `usageTokenMix`, `usageBars`, `usageTooltip`, `usageRecords`, `usageModelRows`, `usageWorkspaceRows`):
- Controls: the range as chips (24h, 7d, 14d, 30d, 90d; it starts on 7d), the Cost / Tokens switch (Tokens first, as the Mac's store) and the Provider and Source menu chips, tinted while one narrows the history; a change asks the host again.
- The eight cards (`StatisticsCards`, two by two), Where the tokens go (one stacked bar of the four kinds with a two by two legend and Reasoning told apart), the daily chart stacked by provider with the day's breakdown under it (a tap on a bar picks the day; the last day with use is shown until then), the four Records, By model (`in · cache · out`, Local, and an orange Unpriced that only says so: the price form is the Mac's) and By workspace & source, each ending in its total.
- No usage says so (with Clear filters while a filter is on), a cost chart of only unpriced models offers Show tokens, a failure says why with Try again, and a pull reads again with the old numbers dimmed.
There is no search on the phone.
The Network page (`HostNetworkPage`) says only what the phone knows: address, port, what it goes over (`HostNetwork`), how long `/info` took, how it signs in and the protocol; a long press copies a value.

Edit host (`EditHostSheet`) is a sheet kept until Save (`RemoteHostDraft`, written with `ServerRegistry.update` as the Mac's sheet does): name, address, token (empty keeps the saved one, which is never shown), Icon and color (the row shows the chosen tile), Calls, Show in Sessions and Remove Remote Host (its token goes with it).
Calls (`HostCallsPage` over `CarrierCore`'s `HostCallSettings`) chooses who answers, the model, the language, the voice and whether the message box shows as a call opens.
It is not part of what Save keeps: the host keeps each choice at once in `call/settings.json` of its Carrier folder, so every phone that calls it has the same; it is apart from the Mac app's and the web page's own call settings.
Each choice is a row with the one in force and a screen of its own.
The voices have the names and the character Supertone gives them (`src/audio/models/catalog.ts`), and one can be heard before it is chosen, once the host has its voice model: listening downloads nothing.
Save is off until something changed and while the address does not read, and Cancel asks before it drops a change.
Show in Sessions off is `ServerRecord.hidden`, kept in `servers.json` on the device: the host stays connected and listed, and the sessions list leaves out the connections with `isHidden` (`sidebarSessions(hidden:)`).

## Connection notices

One notice a screen, drawn by `CarrierUI`'s `StatusCapsule` at its top (`connectionCapsule`, `Shell/ConnectionNotices.swift`).
What it says is `connectionNotice` (`CarrierCore`, `Server/ConnectionNotice.swift`): nothing for the first 4 seconds of a server not answering, then "Reconnecting…", after 15 seconds "Offline".
A token, a block or an update is said at once, in orange; several problems are one "N hosts need attention"; "Tailscale is off" only when no server answers and `Tailscale.isOn()` says so.
It goes away with no message when the server answers.
One that has just dropped does not turn "Offline" back into "Reconnecting…" while another has been down past 15 seconds, and coming back to the app starts the time over.
Sessions, Snoozed, Archive and Projects say it for any server shown in Sessions; a chat (a new session's empty one too, for the server it would run on), a subagent's view, a project's page and Usage only for their own server; the sheet of New session for any server it lists.
Projects, the project picker and a chat, a new session's empty one too, give it room of its own (`connectionCapsuleAbove`; "Catching up" floats and moves nothing), since their first line would be under it.
A tap opens a sheet with the way out: Try again and Open Tailscale, the token field (`TokenCard`), the update card (`VersionNeededCard`), and with several servers their list first.

While a server does not answer, send, Allow and Deny, Stop, the queued message, the agent change and New session's start are off; nothing is queued, and what was written stays in the box.
A swipe or a menu action that cannot be done says so in a toast (`offlineToast`, `SessionsList.missed`), never in an alert.
A chat with nothing kept of its session says "Not on this iPhone yet".

The filter button's Server submenu narrows the list to one host.
A host that does not answer shows "Check the host" with Try again and Open Tailscale.
A host that wants a token (401, for example a rotated one) shows `TokenCard` on its page: the field, the system's Paste and Connect, through `ServerEntry.give(token:to:)`, which keeps the token in the Keychain only when the server accepts it and reads the connection again.
A host that blocked this device (403) says so on its page, in the sessions list and in onboarding, with what to press on the host, and never asks for a token.
A server on a protocol the app does not speak shows `VersionNeededCard` (which side to update, and the command for the server) and is not talked to beyond its hello.
`ServiceConnection.open` refuses a hello whose protocol `protocolMatch` rejects before anything is asked, so the connection's reach is `HostReach.differentVersion` (`HostConnection.versionCheck`) with no `/info` look and no extra round trip when the app comes back.
The reader asks again at its back-off, so an updated server is found by itself, and Reconnect asks at once; the `/info` read stays where a person acts (onboarding, the Remote Hosts tab, a host's page) and fills in the versions.
The Security group (`SecurityGroup`: Require Face ID and After, with a line under) is the Settings tab's; turning Require Face ID off asks for Face ID first.

## Settings

The tab holds what belongs to this iPhone and not to a server: Appearance, Chat, Sessions list (what each row shows: the Mac's Sidebar page, without its order and groups, which are the list's filter), General, the Security group and About (`Shell/SettingsScreen`, the pages in `Settings/`).
The pages are the Mac's, cut to what the phone has: they are built from the shared pieces (`SettingsGroup`, `SettingsTabRow`, `ValueSlider`, `CodeBlockView`) with `\.settingsForm` on, which draws them as the system's grouped list, and they write the same preferences.
The text size is the iPhone's own, so there is no control for it, for the interface or for messages.

A row is a title and its value, with no line under it; what a choice means is one line under its options.
A choice (`SettingsChoice`) is a `ChoiceRow` that opens `SettingsChoiceScreen`, as the iPhone's own Settings do: the options as the system's inline picker with a tick, a sample above them where the choice shows (the icons in one line, a block of code, a small conversation drawn with the feed's own rows) and one line under.
The pages themselves carry no sample, except Sessions list, whose switches have no screen of their own and keep one row of the list above them.
Theme is a screen with every theme as a tile, two to a row.
Accent color stays on its page: the theme's own color, a line, then the seven and a color of the person's own.
Face ID's "After" opens the same kind of screen.

A theme colors the whole app (`phoneThemeSurfaces` in `CarrierCore`): the page is the theme's window and what sits on it (a row, a pill, a bubble, the message box) is the window lifted toward white, 8 % on dark and 75 % on light.
A light theme whose window is white takes its sidebar color for the page, so its rows stand out.
Carrier is the system's own colors, so it looks as before.
A list is `ThemedList` and not `List` (the page and the row color are the theme's, the system's with Carrier), a screen that is not a list takes `themedWindowBackground()`, and a fill is `Color.themeRaised` or `Color.themeCard`, never `Color(.secondarySystemBackground)`.

General ends with Storage, as the Mac's does: how much the offline cache takes (`SessionCacheKeeper.size`, chats and lists), its limit (`CacheLimit`) and Clear cache, which asks first and deletes nothing on a server ([ADR 0094](../adr/sessions/0094-the-app-keeps-each-sessions-events-on-disk-as-the-service-sent-them-and-the-service-stays-the-authority.md)).
Search uses the Mac's index, kept to the rows the phone draws (`phoneSettingsRows` in `CarrierCore`; a row added to a page is named there too, or the search does not find it).
A result opens its page with the row in view and lit for a moment.
Appearance, Chat and Sessions list have Reset, which asks first and puts the page's preferences back, the ones only the Mac draws too.

About is the app's icon, version and what it is, then what's new, the documentation, where to report a problem, the star and the source (`phoneAboutLinks`), and the introduction again (`OnboardingView(replay:)`: the welcome step alone).
It has none of the Mac's update switches, because the app updates through TestFlight or the App Store, and none of the engine's line, because what each host runs is on the host's page.

## Lock

`Lock/`: the app locks when it comes back after the time chosen in the Security group (on by default, after 1 minute; `lock.require` and `lock.delay` in `design/preferences.json`, read as `AppPreferences.lockRequired` and `lockDelay`).
`CarrierCore`'s `LockRule` (the setting, whether the app keeps a server (with none, the onboarding is up and nothing locks), when the app left, now: a cold launch locks, a clock that went back locks) and `LockGate` (what the scene's changes leave: only a return from the *background* can lock, and the automatic ask is spent once, so the scene turning active after the Face ID sheet closed cannot loop) are the tested part; `AppLock` only feeds them the scene's notifications and `LAContext`.
`AppLock` listens to `UIScene`'s own notifications, not `scenePhase`: they arrive synchronously on leaving, so the cover is up before the app switcher's picture.
The cover is a window of its own (`LockWindow`, above alerts, opaque, modal for VoiceOver), because a sheet such as New session is not under a SwiftUI overlay; it shows only the mark while the app is away and the title, a line and Unlock while locked, and the root draws nothing while locked.
The prompt is `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`: Face ID with the passcode as fallback, asked once on return and by the button, never while one is open.
A device with no passcode cannot ask, so it never locks and the group says so: nobody is shut out.
In fixture mode the app never locks unless `--fixture-lock` is given (so the other screens' screenshots stay open); `--fixture-lock-hold` also keeps the prompt from opening on its own, to photograph the Locked screen.
In the Simulator, `xcrun simctl spawn <udid> notifyutil -s com.apple.BiometricKit.enrollmentChanged 1` then `-p` on the same name enrolls Face ID, and `notifyutil -p com.apple.BiometricKit_Sim.pearl.match` (or `.nomatch`) answers the prompt.

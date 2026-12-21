# ios

The iPhone app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It opens on the onboarding with no server and on the shell with one (`Shell/RootShell`: four tabs, Sessions, Projects, Remote Hosts and Settings, in the system's tab bar), and has one test target, its UI tests (`CarrierUITests`, see UI tests below); for the rest its build and the Simulator are the check, and what is not a view is tested in `CarrierCoreTests`.
The only permission it asks for at use is the camera, when Scan code or the chat's Take photo is tapped (`INFOPLIST_KEY_NSCameraUsageDescription` in the project's build settings), never at launch; the photo library, screenshots and the Files app go through the system's pickers, which ask for nothing.
Face ID has its text (`INFOPLIST_KEY_NSFaceIDUsageDescription`), asked the first time the lock asks (see [the lock](../docs/ios/servers.md#lock)).

Reduce Motion: the app's own movement goes through `Motion.swift` (`smoothly(_:value:)`, `moving(_:)`, `withSmooth`), a fade or nothing while it is on; the shared pieces read `accessibilityReduceMotion` themselves.

## Where the detail is

Read the doc of the area before you change it, and update it in the same change.

- [The chat](../docs/ios/chat.md): the screen, the footer, the approvals, the feed (its layout, its measuring, its fixtures), a step's whole output and the background work (the bar's capsule, its pages, a subagent's view).
- [Remote Hosts, onboarding and the lock](../docs/ios/servers.md): the tab bar and its four tabs, adding a host, the Remote Hosts tab and a host's pages, Face ID.
- [Fixture mode](../docs/ios/fixture-mode.md): `--fixture` and the arguments that open a screen or a state with no tapping; the chat's own are in the chat's doc.
- [TestFlight](../docs/ios/testflight.md): what a build needs and how it is made.

## Sessions

`Carrier/Sessions/`: `SessionsScreen` is the content of the Sessions tab: the navigation stack and a native `List` of `CarrierCore`'s `SessionsList`, which the shell creates and hands in (`SessionsScreen(servers:list:)`), since the Projects tab and the tab's badge (`needsYouCount`) read it too.
What lives outside the tab goes through `@Environment(\.shell)` (`ShellActions`): `openServers(id)` and `newSession()`.
A host with Show in Sessions off in Edit host (`ServerRecord.hidden`) is left out of that list.
The list is the Mac's (`sessionGroups` over the rows the filter keeps, `SessionsList.groups`): Pinned first (a pinned session is only there, with its own state pill), then the groups of the sort, empty ones left out, each newest first, each header the title and the count.
By state, which is where the phone starts, they are the Mac's `SessionStatus.allCases` order: Needs you, Unread, Idle, Asleep and Working last; the others are By workspace (Scratch first), By age (Today, Yesterday, Last 7 days, Older) and, with two or more servers, By server (`SessionsList.sort`, `sorts`, `setSort`; the choice is kept on the device).
The title is "Sessions" in large heavy type at the left of an inline bar, on the one row of the search and the filter (`Shell/ScreenTitle.swift`, `.screenTitle(_:)`: it never collapses, and the system title is kept for the back button of the pages pushed over it).
There is no line under it, except while a filter or a search is on: what the filter keeps ("Mac Studio only", `SessionFilter.summary`), or the count of results (`SessionsList.subtitle`, shown by the view only then).
A row (`SessionRowView`) is a solid tile of 38 pt with nothing on it (no ring, no badge, no unread dot), the title, then the agents, the project, the branch only for a branch or a scratch folder (never "Base folder") and the server pill only with two or more servers; the state is the pill at the right, decided by `sessionPill`: Needs you filled, Working (a spinner and how long) and Done (while unread) tinted, a snoozed one the time it comes back, anything else a plain age.
The search is the native toolbar one (`.searchable(placement: .toolbar)`, `.searchToolbarBehavior(.minimize)` and `DefaultToolbarItem(kind: .search, placement: .topBarTrailing)`), the glass pill at the top right beside the filter button; the system draws the morph to the field and its glass X, and on iPhone it puts the open field above the keyboard.
It matches what the Mac's search does (title, project, agent, and the server's name with two or more servers), with the archived sessions after the active ones, and with the field empty it offers the last five searches (`RecentSearches`, kept in `UserDefaults`, added when the search is sent or a result is opened).
The one button for sort and filter (`SessionsFilterMenu`) is a native menu, as the Mac's filter button is: Sort by (an inline picker) and the submenus Show (the five statuses), Agent and Server (only with two or more), each saying how many ticks it holds ("All" with none) and keeping the menu open while several are ticked (`menuActionDismissBehavior(.disabled)`), then Clear filters while any is on; the button carries how many filters are on.
The ticks are the Mac's `SessionFilter` sets, never a parallel model.
Snoozed and Archive are the last two rows of the list itself (`SessionsFooter`: plain 40 pt rows with no card, a grey label, a quiet icon, the count and a small chevron at the right, and no tap at 0): after the last group, scrolling with it, in a short list as in a long one, and hidden while searching.
Each opens a pushed page (`SnoozedView` by the day it comes back with the time at the right of each row, `ArchiveView` by when it was archived, from its last activity) with its own native search, always there, and with the rules of `snoozedDayGroups` and `phoneArchivePage`.
`SessionsList` holds the rules (the groups, the filter, the search with the archived, Snoozed and Archive; the Mac sidebar's own orders stay in `CarrierCore` for the Mac) and the actions on the session's own server (pin, snooze, mark as unread, archive, restore, rename, delete), each optimistic and put back with a message when the server refuses.
Its changes come from the servers' change notices (`AllSessions.updates()`), never a poll; the one timer is the minute that redraws the ages (`TickingTimeline`) and a one-shot wake for the next snooze.
Swipes: leading pins, trailing archives (full swipe) and snoozes (a dialog of `snoozeOffers`); the long press is `SessionMenuView`, the Mac's `sessionMenu` without the terminal items.
The chat's `…` (`Chat/ChatMenu.swift`) is the same view with `inChat`: the Mac's order and groups (Pin, Snooze, Send to sleep, Rename, Regenerate title, New session on its branch, Copy, Archive, Delete) without Mark as unread and Stop (the box has it), and `sleep` and `regenerateTitle` of `SessionsList` are the two actions it added to the list's.
Every session row (the main list, Snoozed, Archive and the search results) opens the session the same way (`ChatScreen`, below); the rows are solid and Liquid Glass stays on the bars and the controls.
New logic goes in `SessionsList` (tested in `SessionsListTests`), not in these views.
The empty and error states are `SessionsList.place` (`SessionsPlace`, decided by `sessionsPlace(hosts:reading:shown:)`) drawn with the house `EmptyStateView`:
no sessions (a server answers and none has any), no server answers (every shown server fails plain: "Is Tailscale on?", Try again which looks at all of them again, and Open Tailscale, with what each last said below, dimmed), and every server hidden (Open Remote Hosts, the way back, through the shell).
No server at all is the onboarding's, not a state of this list.
A server that wants a token or speaks another protocol is never "not answering": `HostProblemRow`, at the top of the list, says "Needs a token" or "Host needs an update" and opens its page through the shell.

## UI tests

`CarrierUITests/OnboardingTests.swift` walks the first run: every screen and state, the main button 50 pt high and at the same height, and the splash only at a cold launch ([Onboarding](../docs/ios/servers.md#onboarding)).
`CarrierUITests/BackgroundTests.swift` taps the background work (the capsule, its pages, Stop all and Clear, a subagent and Back to chat, a process's Stop, a run that needs you).
`CarrierUITests/ProjectsTests.swift` taps the Projects tab: its groups, a project's page and back, New session, the project's sessions, the filter.
`CarrierUITests/SettingsTests.swift` taps the Settings tab: each page's rows and none of the Mac's alone, a choice that opens its own screen, the screen of the themes, Reset asking first, and a search that opens its row.
`CarrierUITests/RemoteHostsTests.swift` taps the Remote Hosts tab: the groups of the list, a host's page, a host that does not answer, Edit host and Network.
`CarrierUITests/FeedTests.swift` launches the app in fixture mode (about 2 minutes for all) and taps the feed: the pill to the end, the status bar to the top, a scrolled-up feed that stays while an answer streams, Copy by long press and under an answer, a link, a text selection, Continue, Try again, an approval arriving in a long conversation a waiting run's card, a card's sheet, a step's whole output in it with its search, and the way back, the box sending while a turn is open, the `+` menu (with Files) and a picture taken out with its cross, a session whose server does not answer, an approval's choices at the largest text size, the lock cover in landscape, the feed turning with the phone, and the finger-sized targets.
It finds what it taps by its label as VoiceOver does; the one identifier is the feed's own (`feed`).
It has its own shared scheme, `CarrierUITests`, so `xcodebuild -scheme Carrier` and `apple/scripts/test-ios.sh` (which builds the first scheme of the project) neither build nor run it.
Run it on your own simulator, by UDID (never one other people look at), from the repository root:
`xcodebuild test -project ios/Carrier.xcodeproj -scheme CarrierUITests -configuration Release -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <folder> CODE_SIGNING_ALLOWED=NO`, and `-only-testing:CarrierUITests/FeedTests/testTryAgainOnAFailedTurn` for one.
Tests that open a link leave the app for Safari and come back; the Simulator needs no network for that.

## New session

The round button of the tab bar (`+` on Sessions, Projects and Settings; Add Remote Host on Remote Hosts: [the shell](../docs/ios/servers.md#the-shell)) opens `NewSession/NewSessionFlow` as a sheet on the project picker, from the shell (`ShellActions.newSession` for a screen inside a tab), then the write screen, then the branch, one `NavigationStack`.
The picker's first row is a Scratch session ("No project"; `NewSessionPicker.scratchDraft`, on the server of the latest project when it has scratch sessions, else the first that does, named on the row with two or more servers).
The picker (`ProjectPickerView`, `CarrierCore`'s `NewSessionPicker`) opens at two thirds of the screen with the three recent projects and "All projects"; at full height (that row, a drag or the search) it adds the rest grouped by server, none twice. It reads the shell's project models (`sharing:`), read from launch, so it does not fill in while it rises. A server that does not answer says so and cannot be tapped.
Choosing a project makes a `NewSessionModel` (the Mac's own rules: the branch, the worktree, the name check, the warnings, `send()`), and nothing exists on the server until the first message is sent.
`WriteView` is the project, a line, the notices (uncommitted files, a refusal) and the message box.
A failure keeps the draft and says why; a send creates the session and closes the sheet, and the list shows it by the change notice.
`BranchView` is the Mac's branch sheet as a screen: new worktree or current folder, the name, the branch to start from, fetch.
`MessageBox/PhoneMessageBox` is the new session's message box (a glass field that grows, a slot for chips, the send button) and `BoxChip` is the chip inside it; `MessageBox/ChatMessageBox` is the chat's (one row, or two once the text wraps, with the agent button, the `+` (`MessageBox/AttachMenu`: photos, videos, screenshots, any file from the Files app and the camera, and the row of thumbnails and file tiles above the field, see [the chat](../docs/ios/chat.md)) and a send button that turns into an outlined stop), and both draw `BoxSendButton`.
`MessageBox/AgentSheet` is the agent chip's sheet, titled "Next message" with a Done button: the server's agents as tabs that scroll sideways, the models as cards that scroll sideways, and "Options", one grouped list of what the agent lists for the chosen model (a row with a native menu, or a switch for an on/off option; the access ones keep a dot from green to red). It takes what it shows from `CarrierCore`'s `AgentTab` and `ComposerMenu` (`others` and `OptionRow.isSwitch` are what the Mac does not draw).
Fixture mode walks it with no tapping: `--fixture-new <picker|write|branch|agent>`, `--fixture-project <name>` (carrier by default), `--fixture-text <words>`, `--fixture-worktree` and `--fixture-send`.
The fixture servers answer the projects, the workspace (branches, ahead and behind, fetch), the agents and their options, the worktree names and `open`; a project with `refuseOpen` in `hosts.json` refuses the session with that text (billing on Work Mac).

## Build and run

From the repository root, for the simulator and with no signing:
`xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -destination 'generic/platform=iOS Simulator' -derivedDataPath ios/.build CODE_SIGNING_ALLOWED=NO build`.
To see it: boot a device (`xcrun simctl boot <udid>`), then `xcrun simctl install <udid> ios/.build/Build/Products/Debug-iphonesimulator/Carrier.app` and `xcrun simctl launch <udid> dev.ashulab.carrier.ios`.
Shut down the device you booted when you finish, and delete `ios/.build` (gitignored).

## Tree

- `Carrier/`: the app's sources (`Onboarding/`, `Shell/` (the tabs' shell: `RootShell`, `SettingsScreen`, `ShellActions`, and the Projects tab's `Projects*` and `ProjectPageScreen`, `SessionsByStatePage` and `ChatDestinations`: [the shell](../docs/ios/servers.md#the-shell)), `Settings/` (the pages of the Settings tab and the screen of each choice), `Servers/`, `Lock/`, `Sessions/`, `Chat/` (`Chat/Background/`: the capsule, its pages and a subagent's view), `NewSession/`, `MessageBox/`, `Showcase.swift` and `CodeShowcase.swift` for fixture mode's showcases of the `CarrierUI` pieces, reached from the Remote Hosts tab's last rows; `--fixture-open code` opens the second, `--fixture-code-at <block|long|file|diff>` scrolls it; `FeedShowcase.swift` shows the feed's views of the agent's work, `--fixture-open feed`, `--fixture-feed-at <steps|live|failed|handover|handback|prep>`), a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`).
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- `CarrierUITests/` (a synchronized folder too) and `Carrier.xcodeproj/xcshareddata/xcschemes/CarrierUITests.xcscheme`: the UI tests and their scheme.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).
Inside the chat's feed every surface is solid: the feed sets `.environment(\.solidSurfaces, true)`, and `glassSurface` is then flat in every piece of `CarrierUI` in it.

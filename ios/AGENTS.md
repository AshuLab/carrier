# ios

The iPhone app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It opens on the onboarding with no server and on the shell with one (`Shell/RootShell`: four tabs, Sessions, Projects, Servers and Settings, under a floating glass tab bar), and has one test target, the chat feed's UI tests (`CarrierUITests`, see UI tests below); for the rest its build and the Simulator are the check, and what is not a view is tested in `CarrierCoreTests`.
The only permission it asks for at use is the camera, when Scan code or the chat's Take photo is tapped (`INFOPLIST_KEY_NSCameraUsageDescription` in the project's build settings), never at launch; the photo library, screenshots and the Files app go through the system's pickers, which ask for nothing.
Face ID has its text (`INFOPLIST_KEY_NSFaceIDUsageDescription`), asked the first time the lock asks (see [the lock](../docs/ios/servers.md#lock)).

Reduce Motion: the app's own movement goes through `Motion.swift` (`smoothly(_:value:)`, `moving(_:)`, `withSmooth`), a fade or nothing while it is on; the shared pieces read `accessibilityReduceMotion` themselves.

## Where the detail is

Read the doc of the area before you change it, and update it in the same change.

- [The chat](../docs/ios/chat.md): the screen, the footer, the approvals, the feed (its layout, its measuring, its fixtures) and a step's whole output.
- [Servers, onboarding and the lock](../docs/ios/servers.md): the tab bar and its four tabs, adding a server, the Servers tab, Face ID.
- [Fixture mode](../docs/ios/fixture-mode.md): `--fixture` and the arguments that open a screen or a state with no tapping; the chat's own are in the chat's doc.
- [TestFlight](../docs/ios/testflight.md): what a build needs and how it is made.

## Sessions

`Carrier/Sessions/`: `SessionsScreen` is the Sessions tab: the navigation stack and a native `List` of `CarrierCore`'s `SessionsList`, which the shell owns and hands it (the tab bar counts what needs the person from it, and Projects counts a project's sessions).
A server hidden in the Servers tab (`ServerRecord.hidden`) is left out of that list, and a host's "Hide from Sessions" sets the same flag, so both places agree.
`SessionsList` holds what the Mac sidebar's rules give (By host with two or more servers, Pinned on top, the filter and the sort, the search with the archived, Snoozed and Archive) and the actions on the session's own server (pin, snooze, mark as unread, archive, restore, rename, delete), each optimistic and put back with a message when the server refuses.
Its changes come from the servers' change notices (`AllSessions.updates()`), never a poll; the one timer is the minute that redraws the ages (`TickingTimeline`) and a one-shot wake for the next snooze.
Swipes: leading pins, trailing archives (full swipe) and snoozes (a dialog of `snoozeOffers`); the long press is `SessionMenuView`, the Mac's `sessionMenu` without the terminal items.
The chat's `…` (`Chat/ChatMenu.swift`) is the same view with `inChat`: the Mac's order and groups (Pin, Snooze, Send to sleep, Rename, Regenerate title, New session on its branch, Copy, Archive, Delete) without Mark as unread and Stop (the box has it), and `sleep` and `regenerateTitle` of `SessionsList` are the two actions it added to the list's.
Every session row (the main list, Snoozed, Archive and the search results) opens the session the same way (`ChatScreen`, below); the rows are solid and Liquid Glass stays on the bars, the search and the sheet's controls.
New logic goes in `SessionsList` (tested in `SessionsListTests`), not in these views.
The empty and error states are `SessionsList.place` (`SessionsPlace`, decided by `sessionsPlace(hosts:reading:shown:)`) drawn with the house `EmptyStateView`:
no sessions (a server answers and none has any), no server answers (every shown server fails plain: "Is Tailscale on?", Try again which looks at all of them again, and Open Tailscale, with what each last said below, dimmed), and every server hidden (Open Servers, the way back).
No server at all is the onboarding's, not a state of this list.
A server that wants a token or speaks another protocol is never "not answering": its header (`HostHeaderView`, with an action in its menu) or, where the list has no header, `HostProblemRow` says "Needs a token" or "Server needs an update" and opens its page.

## UI tests

`CarrierUITests/FeedTests.swift` launches the app in fixture mode (about 2 minutes for all) and taps the feed: the pill to the end, the status bar to the top, a scrolled-up feed that stays while an answer streams, Copy by long press and under an answer, a link, a text selection, Continue, Try again, an approval arriving in a long conversation a waiting run's card, a run and a step opening in place, See all with its search and the way back, the box sending while a turn is open, the `+` menu (with Files) and a picture taken out with its cross, a session whose server does not answer, an approval's choices at the largest text size, the lock cover in landscape, the feed turning with the phone, and the finger-sized targets.
It finds what it taps by its label as VoiceOver does; the one identifier is the feed's own (`feed`).
It has its own shared scheme, `CarrierUITests`, so `xcodebuild -scheme Carrier` and `apple/scripts/test-ios.sh` (which builds the first scheme of the project) neither build nor run it.
Run it on your own simulator, by UDID (never one other people look at), from the repository root:
`xcodebuild test -project ios/Carrier.xcodeproj -scheme CarrierUITests -configuration Release -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <folder> CODE_SIGNING_ALLOWED=NO`, and `-only-testing:CarrierUITests/FeedTests/testTryAgainOnAFailedTurn` for one.
Tests that open a link leave the app for Safari and come back; the Simulator needs no network for that.

## New session

The round button of the tab bar (`+` on Sessions, Projects and Settings) opens `NewSession/NewSessionFlow` as a sheet, from the shell (`ShellActions.newSession` for a screen inside a tab): the project picker, then the write screen, then the branch, one `NavigationStack`.
The picker (`ProjectPickerView`, `CarrierCore`'s `NewSessionPicker`) lists the projects of every server that answers, grouped by server, most recent first, with a Recent section on top; a server that does not answer is dimmed, says so and cannot be tapped.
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

- `Carrier/`: the app's sources (`Onboarding/`, `Shell/` (the tabs' shell: `RootShell`, `FloatingTabBar`, `ProjectsScreen`, `SettingsScreen`, `ShellActions`), `Servers/`, `Lock/`, `Sessions/`, `Chat/`, `NewSession/`, `MessageBox/`, `Showcase.swift` and `CodeShowcase.swift` for fixture mode's showcases of the `CarrierUI` pieces, reached from the Servers tab's last rows; `--fixture-open code` opens the second, `--fixture-code-at <block|long|file|diff>` scrolls it; `FeedShowcase.swift` shows the feed's views of the agent's work, `--fixture-open feed`, `--fixture-feed-at <steps|live|failed|handover|handback|prep>`), a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`).
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- `CarrierUITests/` (a synchronized folder too) and `Carrier.xcodeproj/xcshareddata/xcschemes/CarrierUITests.xcscheme`: the UI tests and their scheme.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).
Inside the chat's feed every surface is solid: the feed sets `.environment(\.solidSurfaces, true)`, and `glassSurface` is then flat in every piece of `CarrierUI` in it.

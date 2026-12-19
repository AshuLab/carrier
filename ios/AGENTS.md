# ios

The iPhone app: an Xcode project (`Carrier.xcodeproj`, iOS 27, bundle id `dev.ashulab.carrier.ios`) that depends on the local package [`apple/`](../apple/AGENTS.md) for `CarrierCore` and `CarrierUI`.
It opens on the onboarding with no server and on the sessions screen with one, whose server icon opens the Servers view, and has one test target, the chat feed's UI tests (`CarrierUITests`, see UI tests below); for the rest its build and the Simulator are the check, and what is not a view is tested in `CarrierCoreTests`.
The only permission it asks for at use is the camera, when Scan code is tapped (`INFOPLIST_KEY_NSCameraUsageDescription` in the project's build settings), never at launch.
Face ID has its text (`INFOPLIST_KEY_NSFaceIDUsageDescription`), asked the first time the lock asks (see Lock).

Reduce Motion: the app's own movement goes through `Motion.swift` (`smoothly(_:value:)`, `moving(_:)`, `withSmooth`), a fade or nothing while it is on; the shared pieces read `accessibilityReduceMotion` themselves.

## Onboarding

`Carrier/Onboarding/`: welcome, what is needed, the server, all set, with no Skip (`OnboardingView`).
Tailscale is a reminder with Open Tailscale and no state: iOS cannot see another app's VPN, and the server step is where a server that does not answer says "Is Tailscale on?".
The server step is `ServerStep` over `ServerEntryModel`, which calls `CarrierCore`'s `ServerEntry` (typed address or a server code's link plus an optional token: add, update the same server id, ask for a token, no answer, different version); reuse it as the Servers view's + step.
Scan code (`ScannerScreen`, VisionKit's `DataScannerViewController`) asks for the camera then and never at launch; a refusal, or no scanner (the Simulator), leaves typing the address with a line that says so.
A pasted `carrier://` link works in the address field.

## Sessions

`Carrier/Sessions/`: `SessionsScreen` is the app's main screen: the navigation stack, the server icon that opens the Servers view, and a native `List` of `CarrierCore`'s `SessionsList`.
A server hidden in the Servers view (`ServerRecord.hidden`) is left out of that list, and a host's "Hide from Sessions" sets the same flag, so both places agree.
`SessionsList` holds what the Mac sidebar's rules give (By host with two or more servers, Pinned on top, the filter and the sort, the search with the archived, Snoozed and Archive) and the actions on the session's own server (pin, snooze, mark as unread, archive, restore, rename, delete), each optimistic and put back with a message when the server refuses.
Its changes come from the servers' change notices (`AllSessions.updates()`), never a poll; the one timer is the minute that redraws the ages (`TickingTimeline`) and a one-shot wake for the next snooze.
Swipes: leading pins, trailing archives (full swipe) and snoozes (a dialog of `snoozeOffers`); the long press is `SessionMenuView`, the Mac's `sessionMenu` without the terminal items.
Every session row (the main list, Snoozed, Archive and the search results) opens the session the same way (`ChatScreen`, below); the rows are solid and Liquid Glass stays on the bars, the search and the sheet's controls.
New logic goes in `SessionsList` (tested in `SessionsListTests`), not in these views.
The empty and error states are `SessionsList.place` (`SessionsPlace`, decided by `sessionsPlace(hosts:reading:shown:)`) drawn with the house `EmptyStateView`:
no sessions (a server answers and none has any), no server answers (every shown server fails plain: "Is Tailscale on?", Try again which looks at all of them again, and Open Tailscale, with what each last said below, dimmed), and every server hidden (Open Servers, the way back).
No server at all is the onboarding's, not a state of this list.
A server that wants a token or speaks another protocol is never "not answering": its header (`HostHeaderView`, with an action in its menu) or, where the list has no header, `HostProblemRow` says "Needs a token" or "Server needs an update" and opens its page.

## Chat

`Carrier/Chat/`: a row tap pushes `ChatScreen(key:servers:list:)` on the Sessions stack (`NavigationStack(path:)`), the title and, under it, the server (with two or more), the project and the branch.
Its model is `CarrierCore`'s `ConversationModel`, made once (`MadeOnce`) and cache-first: what the last visit left shows at once, "Catching up" says the server has not answered yet, and the host's change notices (`liveEvents`) drive it, never a poll.
`CarrierApp` feeds `Viewing.shared` on every scene change, since the model's pace depends on it.
The feed is `ChatFeed` (`Chat/ChatFeed.swift`), which turns the model's rows into `FeedItem`s (`CarrierCore`'s `feedItems`) and hands them to `FeedController` (`Chat/Feed/`).
It is a `UICollectionView` with its own `FeedLayout`, each row a SwiftUI view hosted in a cell (`FeedRows.swift`: `FeedItemView` picks the kind), and not a SwiftUI `ScrollView`, because only the layout can say, row by row, what a row measured above the screen does to the offset.
The layout keeps the height of each row once it is measured and an estimate until then, moves the offset by the difference when a row above the screen is measured, and the controller keeps the first row on screen where it is when older rows go in on top.
Opening places the first rows and goes to the end before the first frame (three passes of layout and "stick", since the rows at the end are measured as they are drawn).
The feed follows the end only while the person is at it (`following`; a drag, a tap on the status bar and VoiceOver's three-finger scroll are the person's and let go of it, and an animated scroll the person asked for, the pill's or those two, is not cut to a jump by the layout while it runs): a row growing, the keyboard, the box growing and an approval arriving all go through the collection's layout and keep the end in view then; a message the person sends brings them to the end wherever they were.
Scrolled up, the "N new" pill (`newRowCount`: answers and outcomes after the last row seen at the end) takes them back.
The message being written is its own view (`StreamingAnswer`), which reads `StreamedMessage`, so an update of it evaluates that view and no other row.
The agent's work is the Mac's pieces: a run of steps is `ChatToolGroupView` (the thought-only and the working card too), a hand over `DelegationCard`, a hand back `HandBackRow` (its answer in `PhoneMarkdownView`) and the preparation `PreparationGroupView`.
Which run is live, what it does and whether it waits is `CarrierCore`'s (`FeedWorking`, `FeedItem.work`), once for both apps; the agent at work with no step yet is a card too (`FeedItem.thinkingId`), and the "Working" line only shows after an answer.
A live run's item carries no steps: `RunRow` reads them from the model, so a step arriving redraws the card and does not measure the cell again (which only a change of height does).
What is open lives in `FeedOpened`, outside the cells, and the cell's content is `.fixedSize(horizontal: false, vertical: true)`, because the lines of a card take any height they are offered and the cell would measure shorter than it draws.
A step opens in place (`PhoneCallDetail`): how it ended in red when it failed, the command whole with Copy, and the first six lines of its output or diff with how many more there are and, when there is more, "See all · N more lines" (a finger-tall button that opens the step's own view, below; `PhoneCallDetail` reads `FeedActions.seesAll` and the row's id from `feedRowId`, and builds the block from the first six lines only, so a 20,000-line step is not joined and split on every redraw).
A card's text is `foldFont`/`foldCode` (3 and 2 points over the Mac's on the phone), and at the accessibility sizes a card's line and a call's row stack their parts (`tallLine`, `tallCall`) so nothing is cut away.
A session a card names (a hand over, what came back, a call on a session) opens through the `openSession` environment value, which `SessionsScreen` fills with the same `path.append` as a row of the list.
Opening or closing a row keeps the line the person touched where it is: `FeedTouchWatcher` tells which row a finger came down on, and a height change of that row within 1.5 seconds is the person's (`FeedLayout.touched`): the offset is not adjusted for it and the feed stops following the end.
The markdown of an answer is `CarrierUI`'s `PhoneMarkdownView` (`Feed/`, iOS only): text in TextKit 2 text views, so a drag selects across paragraphs, and tables, details, quotes, alerts, formulas and code as pieces of their own.
Each message is one VoiceOver element: who wrote it, then its plain text, with Copy as an action and each link of an answer as one too (`messageLinks`).
What a row costs to show is kept low in four ways: the estimates are kept by row, width and content (`FeedController.estimates`); a row the layout measured is not measured again when its cell is made (`FeedCell.known`); the text views of the answers wait in a pool and a few more are made between frames (`ChipTextViewPool`, warmed by the collection's prefetch, which also reads the answers about to come in, off the main thread); and rows that go in above the person are placed in the layout's own pass (`FeedLayout.keeping`), before any cell is made for them.
`FeedMeter` records, in fixture mode only, the time to show the end of a session and the frames of a scripted scroll (a display link), to the log (`FEED ...`) and to `feed-meter.txt` in the app's temporary folder.
`ChatFooter` is everything under the feed: the notices (archived with Resume, folder gone, asleep, a failure, a refusal with Try again), the held message (`QueuedMessageView`: a message written while a turn is open waits above the box with "Sends when the turn ends", editable and removable, and `ConversationModel` sends it when the turn ends), and `ChatComposer`.
Only `ChatComposer` reads the draft (the `AgentChip` is its own view), so typing redraws nothing else.
The agent chip opens `AgentSheet` with `ConversationModel.agentTabs` and `agentChip` (`NewSessionChips.swift`); the choice applies to the next message.
The preparation of a worktree session (`PreparationGroupView`) shows the steps with their progress, and on failure the failed step open with its reason in red, a title that says so, Try again and Cancel; Cancel deletes the session and the new-session flow opens over the chat (`NewSessionFlow(restoring:)`) with the message back in the draft.
A session deleted on another device (the host answers `session.unknown`, or the list no longer has it) says so in a card with "Back to Sessions"; `ConversationModel.gone` and `SessionsList.isGone` hold the rule.
`ChatApproval` is the first approval the session waits for, over the message box as on the Mac, with `CarrierUI`'s own cards: the permission with the provider's choices and a plan (the same `ApprovalCardView`, the plan's text as its argument in `ApprovalArgumentView`, which wraps, selects and copies), and an `AskUserQuestion` (`QuestionCardView`: one pick or several, Other with a field of their own, one question at a time).
The card sizes by `conversationHeight` (set by `ChatScreen`): its long part takes a third of the pane at most and scrolls.
An answer goes out once (the card is disabled until the host answers), then the line it leaves (`ApprovalDecidedView`) shows in the feed.
A provider run (a session another one started: `ConversationModel.parentId` is set, `takesMessages` is false) shows the same answerable card, as on the Mac; where the message box would be it has what the host refused of the answer, if anything, and `RunReadOnlyNote` with Back to chat.
A run is not in the server's sessions list, so `SessionsList.isGone` must not judge it: `ConversationModel.deleted(in:)` does, and trusts the list only for a session the host has answered for that is not a run (so a run never flashes "deleted" before `parentId` is known).
Nothing in the phone opens a run but `WaitingRuns`: above the message box of the session that started it, one `AlertView` for each run that waits for the person (`HandedOverLists.runs.waiting`, read from `SessionRecord.children` of the host's list, which the change notices read again), each a `NavigationLink(value: SessionKey)` like a row of the list; a run goes from it once it is answered.
The Sessions row of a parent whose run waits says nothing of it, as the Mac's row does (`SessionRow.childrenWaiting` only feeds the notifications).
Opening a session calls `SessionsList.open` and leaving it `SessionsList.leave`, which is `seenToSend`'s `viewing` and `leaving`: the open session is never unread and leaving it sends `seen`.
Fixture mode: `--fixture-session <title>` opens that session (`--fixture-run <title>` goes on into its provider run of that title, as the tap on its card does; `--fixture-folder <snoozed|archive>` pushes that folder first, so the chat opens over it), `--fixture-say <words>` sends a message after `--fixture-say-delay <ms>` (500), `--fixture-agent-sheet` opens the agent sheet, `--fixture-answer <choice label>` answers the approval the session waits for after `--fixture-answer-delay <ms>` (1500; a question gets its first option for each question), `--fixture-chat-down` stops the servers as the chat opens, to see a session with nothing kept whose server does not answer.
Feed fixtures: `--fixture-feed-scroll <points a second>` takes the open session's feed from its end to its start (reading older rows on the way) and back by itself and logs the frames, `--fixture-feed-up <points>` leaves it that far above the end, `--fixture-focus` gives the message box the keyboard and `--fixture-draft <words>` (`\n` for a line break) writes into it, so the keyboard and the growing box can be watched with no tapping.
Sessions for the UI tests: "Feed tour" (`fixtureTour: rich`: attached files, a pasted text, a quote, code, a link at the start of an answer, a fork and a stopped turn), "Stopped turn" and "Failed turn" (`fixtureTour`: they end on the cut that offers Continue and Try again) and "Approval in a long conversation" (`fixtureLong` with `fixtureApproval` and `fixtureApprovalAfter`: the approval arrives that many seconds after the session is read).
Feed fixtures: `--fixture-feed-open <runs|steps|n>` opens the runs of the agent's work (`runs`: every run; `steps`: and each of its steps; a number: only that run) and `--fixture-feed-open-after <ms>` does it as a tap would, logging where the row and the one under it are frame by frame (`FEED toggle`), `--fixture-feed-and-back` folds them two seconds after; the sessions "Agent work" (a run of every kind, a failed step, a subagent with steps, a hand over and what came back), "Agent work: 200 steps" and "Agent work live" (a turn that goes on for 20 seconds) are in `hosts.json` (`fixtureWork`: `runs`, `many`, `live`); `--fixture-feed-scroll <points a second>` takes the open session's feed from its end to its start (reading older rows on the way) and back by itself and logs the frames, `--fixture-feed-up <points>` leaves it that far above the end, `--fixture-focus` gives the message box the keyboard and `--fixture-draft <words>` (`\n` for a line break) writes into it, so the keyboard and the growing box can be watched with no tapping.
The sessions "Long conversation" (`fixtureLong`: how many events, 2,000), "Streamed answer" (`fixtureStream`: the milliseconds between the steps of a long answer written live) and "Streamed in a long conversation" (both) are in `hosts.json` for them.
For example, `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture --fixture-session "Long conversation" --fixture-feed-scroll 3000`, then read `FEED` in the log.
In `hosts.json` a session's `fixtureTurn` (seconds a `working` session stays working after its first read, 3 by default), `preparation` (`running` or `failed`) and `fixtureDeleteAfter` (seconds until the host deletes it) and `fixtureApproval` (`permission`, `question`, `plan` or `subagent`, a provider run, which also needs a `parentSessionId`: it is left out of the list and its parent's `children` say it needs the person until it is answered; the session waits for the answer, `FixtureApprovals`, and goes on when `answer` gets it) play these states; the host side is `FixtureHosts+Chat.swift` (`FixtureChats`), which answers `events`, `send`, `interrupt`, `answer`, `setOption`, `switchAgent`, `retryPreparation` and `cancelPreparation` and pushes the change notice to a `subscribe` that lists the session.
`CARRIER_SESSION_CACHE=<folder>` turns the session cache on in fixture mode (off by default there).

## Step detail

`Carrier/Chat/Step/`: "See all" on a step pushes `StepDetailScreen` on the Sessions stack, above the chat (`StepRoute`, `navigationDestination(for:)` in `SessionsScreen`, reached through the `openStep` environment value like `openSession`), so going back leaves the feed where it was with the same rows open (`FeedOpened` and the offset belong to the chat, which stays in the stack).
The title is the command or the file and the subtitle how it ended, how many lines and how long (`StepHeader`, `CarrierCore`).
The text is `StepDocument` (`CarrierCore`): the output or the diff as numbered lines (a diff takes its numbers from the hunk headers, old and new, context rows keep their place, `\ No newline` is a line of its own), built off the main thread from what the model holds; there is no host request for "the whole output".
The host keeps at most 4,096 characters of an output (the first and last halves around a line of `…`), and only at the end of the step: `StepDocument.hostCut` recognises that and the view draws a "Cut here by the server" row and says it in a banner. A running step grows when the step ends, never while it runs, and the screen polls `ConversationModel.poll()` every two seconds only while the step runs.
The text is a UIKit `UICollectionView` (`StepTextView`, with `StepLayout` of fixed row heights, `StepLineCell` drawing only the columns near the screen), not SwiftUI: measured with 20,000 lines the SwiftUI `CodeView` opened in about twice the time and fell to 10 frames a second at 15,000 points a second, and its numbers do not stay in view when the lines scroll sideways.
Long lines scroll sideways all together, with the numbers pinned; a line of 100,000 columns draws only a window of it.
The search is `StepFinder` (`CarrierCore`, `StepSearch.swift`): case and accent blind, off the main thread, and a new key cancels the one before; it gives "3 of 12", next and previous, and the view marks every match (the current one stronger) and scrolls both ways to it.
Copy all takes the whole text from the document, never from what is drawn; VoiceOver reads each line with its number (an added or removed line says so) and announces the match count; at the accessibility sizes a diff keeps one column of numbers.
`StepMeter` (fixture mode only) logs `STEP ...` and writes `step-meter.txt` in the app's temporary folder: the time to open, the time of each search and whether the main thread kept ticking, and the frames of a scripted scroll.
Fixtures: `--fixture-session "Step detail"` (calls `d-big` 20,000 lines, `d-long` very long lines, `d-failed`, `d-cut` an output the host cut and `d-diff` an edit with three hunks) and "Step detail running" (`d-live`, which ends after six seconds) are in `hosts.json` (`fixtureWork`: `detail`, `detaillive`); `--fixture-detail <big|long|failed|cut|diff|live>` opens that step's view, `--fixture-detail-find <words>` searches it (`--fixture-detail-next <n>` goes on to the next match n times), `--fixture-detail-line <n>` scrolls to a line, `--fixture-detail-scroll <points a second>` scrolls it end to end and back and logs the frames, and `--fixture-detail-grow` appends lines as a running step would, to check that the place being read does not move.

## UI tests

`CarrierUITests/FeedTests.swift` launches the app in fixture mode (about 2 minutes for all) and taps the feed: the pill to the end, the status bar to the top, a scrolled-up feed that stays while an answer streams, Copy by long press and under an answer, a link, a text selection, Continue, Try again, an approval arriving in a long conversation a waiting run's card, a run and a step opening in place, See all with its search and the way back, the box sending while a turn is open, a session whose server does not answer, an approval's choices at the largest text size, the lock cover in landscape, the feed turning with the phone, and the finger-sized targets.
It finds what it taps by its label as VoiceOver does; the one identifier is the feed's own (`feed`).
It has its own shared scheme, `CarrierUITests`, so `xcodebuild -scheme Carrier` and `apple/scripts/test-ios.sh` (which builds the first scheme of the project) neither build nor run it.
Run it on your own simulator, by UDID (never one other people look at), from the repository root:
`xcodebuild test -project ios/Carrier.xcodeproj -scheme CarrierUITests -configuration Release -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <folder> CODE_SIGNING_ALLOWED=NO`, and `-only-testing:CarrierUITests/FeedTests/testTryAgainOnAFailedTurn` for one.
Tests that open a link leave the app for Safari and come back; the Simulator needs no network for that.

## New session

The `+` of the Sessions toolbar opens `NewSession/NewSessionFlow` as a sheet: the project picker, then the write screen, then the branch, one `NavigationStack`.
The picker (`ProjectPickerView`, `CarrierCore`'s `NewSessionPicker`) lists the projects of every server that answers, grouped by server, most recent first, with a Recent section on top; a server that does not answer is dimmed, says so and cannot be tapped.
Choosing a project makes a `NewSessionModel` (the Mac's own rules: the branch, the worktree, the name check, the warnings, `send()`), and nothing exists on the server until the first message is sent.
`WriteView` is the project, a line, the notices (uncommitted files, a refusal) and the message box.
A failure keeps the draft and says why; a send creates the session and closes the sheet, and the list shows it by the change notice.
`BranchView` is the Mac's branch sheet as a screen: new worktree or current folder, the name, the branch to start from, fetch.
`MessageBox/PhoneMessageBox` is the iPhone's message box (a glass field that grows, a send button that turns into stop, a slot for chips) and the chat reuses it; `BoxChip` is the chip inside it.
`MessageBox/AgentSheet` is the agent chip's sheet (the server's agents as tabs, the models, reasoning and access from green to red), and takes what it shows from `CarrierCore`'s `AgentTab` and `ComposerMenu`.
Fixture mode walks it with no tapping: `--fixture-new <picker|write|branch|agent>`, `--fixture-project <name>` (carrier by default), `--fixture-text <words>`, `--fixture-worktree` and `--fixture-send`.
The fixture servers answer the projects, the workspace (branches, ahead and behind, fetch), the agents and their options, the worktree names and `open`; a project with `refuseOpen` in `hosts.json` refuses the session with that text (billing on Work Mac).

## Servers

The phone has no This Mac: `PhoneServers` points `ServerRegistry.shared` at `servers.json` in the app's own Application Support (`Carrier/app/state/servers.json`) with each token in the Keychain (`KeychainTokenStore`, the Mac's too), and says `thisMac: false`, so the connections (`HostConnections.shared`) are the servers added and nothing else.
A server is looked at with `checkServer` (`CarrierCore`'s `GET /info`: answered, needs a token, no answer, a protocol the app does not speak); the lowest protocol the phone speaks is `lowestSupportedProtocol`.
The WebSocket does not survive the background: the app calls `HostConnections.foreground(_:)` with the scene phase, so every host is let go on leaving and read again, at once, on coming back.
Screens read each connection's own state and `updates()` and never the transport, so what brings a change (the WebSocket now, a push later) can change without them.

The Servers view (`Servers/`, `ServersView`) lists every connection with its tile (`ServerTile`: the icon in the color the person gave it, a dot for the state), name, address, version or what is wrong, a swipe that removes after a confirmation, the + (`AddServerView`: `ServerStep` with `heading: false` as a full view) and the app's version at the end.
The state is `CarrierCore`'s `ServerStanding` (the connection's reach, which says "needs an update" for a hello on another protocol, `HostConnection.answeredAt` for "Not answering · 2 min ago").
A server opens `ServerPage`: name, icon and color (`ServerIconColorPicker`, kept as they are tapped), address, how it gets in (a token kept in the Keychain, or "Your device"), Carrier's version and protocol read from `/info` when the page opens, Reconnect, Hide from Sessions and Remove server (its token goes with it).
Hide from Sessions is `ServerRecord.hidden`, kept in `servers.json` on the device: the server stays connected and listed here, and the sessions list leaves out the connections with `isHidden` (`sidebarSessions(hidden:)`).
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
- `--fixture-many <n>` gives each answering server n more generated sessions (12 projects, every state, agents, worktrees, pins, snoozes, archived), to scroll a long list; `--fixture-host-down` stops the first server 8 seconds in, so its rows stay, dimmed; `--fixture-hidden <name>` hides that server from Sessions, as its page's "Hide from Sessions" does.
- `--fixture-no-sessions` gives every server no sessions (the empty list), `--fixture-all-down` stops every server 8 seconds in (Home server is given its token first), so no server answers and the last rows stay, and `--fixture-hidden all` (or a comma-separated list of names) hides them.
- `--fixture-step <welcome|needs|server|done>` opens the onboarding on that step.
- `--fixture-older` adds `lab`, a server on protocol 1, so the Servers view shows "needs an update"; `--fixture-open <servers|server|icon|add|remove>` (with `--fixture-server <name>` for which server) opens the Servers view on that screen, with no tapping.
- `--fixture-enter "<chip name>"` fills the server step as that scan would and tries it; `--fixture-token <token>` adds a token (`fixture-token` is the right one).
- For example, `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture --fixture-empty --fixture-step server --fixture-enter "Home server"` shows the token asked.
A host that plays the gateway is `FixtureGate` in front of the host's WebSocket; a new state of a fixture server goes in `FixtureHosts` and `hosts.json`, never in the app.

## Build and run

From the repository root, for the simulator and with no signing:
`xcodebuild -project ios/Carrier.xcodeproj -scheme Carrier -destination 'generic/platform=iOS Simulator' -derivedDataPath ios/.build CODE_SIGNING_ALLOWED=NO build`.
To see it: boot a device (`xcrun simctl boot <udid>`), then `xcrun simctl install <udid> ios/.build/Build/Products/Debug-iphonesimulator/Carrier.app` and `xcrun simctl launch <udid> dev.ashulab.carrier.ios`.
Shut down the device you booted when you finish, and delete `ios/.build` (gitignored).

## TestFlight

What the app declares: `Info.plist` (beside the project, merged with the generated one: `ITSAppUsesNonExemptEncryption = NO` and the App Transport Security exceptions), `Carrier/PrivacyInfo.xcprivacy` (no tracking, no data collected, and the required-reason APIs: `UserDefaults` CA92.1 and file timestamps C617.1 for the session cache in the app's own container), and `Carrier/AppIcon.icon` (the Mac's icon, copied: an Icon Composer file with its dark and tinted looks).
A new use of a required-reason API (boot time, disk space, file dates outside the app's container) adds its reason to the manifest.
The version is `MARKETING_VERSION` in the project (1.0); the build number is set per archive.

The WebSocket is `ws://` and Tailscale already encrypts the path, so ATS allows plain loads to `ts.net` and its subdomains (a MagicDNS full name) and, with `NSAllowsLocalNetworking`, to unqualified and `.local` names (a MagicDNS short name).
Open question, to try on a real iPhone: ATS may not apply to a raw `100.x` address at all (then nothing is needed), and if it does the exception must widen (`NSAllowsArbitraryLoads` is the last resort, not chosen blind).
Also to see there: whether the local network prompt (`NSLocalNetworkUsageDescription`) ever appears; it is not declared.

To make a build, from the repository root, signed in to the team's Apple Developer account in Xcode (Settings > Accounts):
`CARRIER_IOS_TEAM_ID=<10-character Team ID> ios/scripts/archive.sh`.
It archives Release for a generic iPhone, signs automatically (Xcode makes the distribution certificate and the App Store profile on the first run), and exports `ios/.build/testflight/Carrier.ipa`; `CARRIER_IOS_BUILD=<n>` sets the build number (default the time, `yymmddHHMM`, so each is above the last).
Nothing of the team, certificate or profile is committed, and without the Team ID the script stops at once.
The upload is the person's (Transporter, or `xcrun altool --upload-app`), and so are the App Store Connect record for `dev.ashulab.carrier.ios`, the TestFlight testers and the first run on an iPhone.
Without signing, `xcodebuild archive -project ios/Carrier.xcodeproj -scheme Carrier -configuration Release -destination 'generic/platform=iOS' -archivePath <dir>/C.xcarchive CODE_SIGNING_ALLOWED=NO` checks that the archive builds.
The release workflow does not build the iPhone app.

## Tree

- `Carrier/`: the app's sources (`Onboarding/`, `Servers/`, `Lock/`, `Sessions/`, `Chat/`, `NewSession/`, `MessageBox/`, `Showcase.swift` and `CodeShowcase.swift` for fixture mode's showcases of the `CarrierUI` pieces, reached from the Servers view's last rows; `--fixture-open code` opens the second, `--fixture-code-at <block|long|file|diff>` scrolls it; `FeedShowcase.swift` shows the feed's views of the agent's work, `--fixture-open feed`, `--fixture-feed-at <steps|live|failed|handover|handback|prep>`), a synchronized folder: a Swift file added here is in the target with no change to `project.pbxproj`, and so is a resource (`Fixtures/hosts.json`).
- `Carrier.xcodeproj/xcshareddata/xcschemes/Carrier.xcscheme`: the shared scheme, so `xcodebuild -scheme Carrier` works from a clean clone.
- `CarrierUITests/` (a synchronized folder too) and `Carrier.xcodeproj/xcshareddata/xcschemes/CarrierUITests.xcscheme`: the UI tests and their scheme.
- A piece or a rule that both apps need goes to `apple/`, never here; the `CarrierUI` pieces build on both, including the ones that draw a `Glyph` ([apple/AGENTS.md](../apple/AGENTS.md) says which side each file is).
Inside the chat's feed every surface is solid: the feed sets `.environment(\.solidSurfaces, true)`, and `glassSurface` is then flat in every piece of `CarrierUI` in it.

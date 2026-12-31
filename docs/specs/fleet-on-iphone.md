# Fleet on the iPhone, the iPad and the iPhone Duo

Status: spec
Source: AshuLab/carrier#2317

## Problem

Fleet is what sets Carrier apart, and it stops for a person: an agent asks, two agents disagree, an account runs out of quota, a push is refused.
Today only the Mac shows it, and only the Fleet of that Mac.
Whoever is away from the desk does not know an epic waits, and an epic that waits all evening is an evening lost.

It is about to get worse with several hosts.
Since [one claim per issue](one-claim-per-issue.md) several hosts can work on the same repositories, each issue taken by the first with a free slot, and no screen shows them together.
A person with two hosts has to know which one took an issue before they can answer it.

It is fixed when, from the phone alone, a person sees every epic of every host they added, knows which one has each, and gets a stopped one moving again.

## Solution

The approved design is the prototype, [`fleet.html`](../research/ios-app-design/fleet.html): 35 screens, tried as iPhone, Duo and iPad.
Its words are the approved Spanish; every text goes through `design/copy` in English and Spanish.

### Where it is

On the iPhone the bar is Sessions, Fleet, Projects and the round button.
The system shows five places and folds the rest into More, tried on the Simulator on 2026-12-31 (iPhone 18 Pro and 17e, iOS 27.3), so Remote Hosts and Settings leave the bar for a side menu, which also has room for what comes later.
Fleet's tab carries the count of the epics that wait for the person and that can be answered now.
The round button starts a session on Fleet, as on Projects.

On the iPad and the open Duo there is no side menu: the sidebar is already there.
Fleet is a place of the sidebar's foot, beside Projects, Remote Hosts and Settings.
Choosing it turns the sidebar into Fleet's list, with the epic beside it, and choosing it again goes back to the sessions.
The iPad shows GitHub's side in a third column when it fits; the Duo and the iPhone open it with a button.

A host's page has a Fleet row that says how it goes there and opens the list filtered by that host.

### The side menu

A button beside the title of Sessions, Fleet and Projects opens it, and so does a drag from the left edge of those three pages.
A pushed page has neither: its left edge goes back, as always.

The menu lies under the page.
The page, with its bar, slides to the right as a card and stays in sight at the edge, dimmed; the status bar does not move.
It follows the finger, and on letting go it opens or closes by how far and how fast it went; a touch halfway takes it from where it is.
A tap or a drag on the page in sight closes it, and so does VoiceOver's escape.
Crossing the point where it will open gives a light tap of haptics.
With Reduce Motion it changes with no slide.
Whichever of the two is out of use, the page or the menu, takes no touch and VoiceOver does not read it.

From the top it has:

- **Carrier**, and how many hosts are connected.
- **Each host**, with its icon, its color and one line: the sessions and epics it is working on, or what is wrong.
  A host that needs the person has the button that fixes it under its line: put the token, or try again when it does not answer. For the rest, its page says what to do.
  A long press offers to reconnect it or to remove it, which asks first: what the swipes of the Remote Hosts page do.
- **Add a host**, the same steps as today.
- **Settings**, at the foot. The app's version, at the end of Remote Hosts today, goes to the end of Settings.

A host or Settings opens its page over the tab the person is in while the menu closes, and going back returns to that tab, not to the menu.
The menu's button has a yellow dot while a host needs the person, with the rule the "!" of Remote Hosts has today; a host that does not answer may come back by itself and puts none.
Everything that opened the Remote Hosts tab opens that host's page, or the menu when it named no host.
Remote Hosts stays a page on the iPad and the open Duo; folding the Duo with a host or Settings open leaves that page open over Sessions, and with the list of hosts open leaves Sessions.

### One list

The app reads the Fleet of each host the person added and joins them ([ADR 0128](../adr/app/0128-the-app-joins-the-fleet-of-every-host-and-no-host-knows-another.md)).
The sections are Your turn, Ready to test, Left halfway (its host has Fleet stopped), Running, Queued and Finished, empty ones left out, each in the order the Mac gives it.
Finished is folded, at the end, with what was merged and cancelled inside the engine's finished window.
An epic another host took, cancelled here for that reason, is in no section.

A row says the title, the repository and number, the host that took it and where it stands; in Your turn, a button says what to do.
The host shows only with two or more hosts.
A queued epic shows no host and is one row however many hosts queue it.
When two hosts have the same issue, the one past the queue is the one shown; when both are, the one that is not cancelled, then the newest.
A filter keeps one host's epics; the queue stays, since nobody has taken it.

### One epic

The page is the Mac's timeline ([epics](../macos/epics.md)): the steps to come on top, the current one large with its agent and its latest action, the done ones below.
An agent opens its session, read only.
A done review opens what it asked for and how it was settled.
GitHub's side has the pull request, its checks, conflicts, unresolved comments and slices; code opens on GitHub.

### What the person can do

Every action goes to the host that has the epic, and is offered only when that host answers, runs Fleet and lists the request:

- **Answer** an agent with an option, words, or a photo or file, or resume without answering.
- **Decide a disagreement** with one side, or grant more reviews.
- **Quota**: wait for it, or go on now with another account of that host.
- **After a failure**: resume on the same account or another, after a sheet that says what will happen.
- **Hosts with Fleet**: pause and resume each one, and ask them all to look at GitHub now.

What the person writes is kept on the device for that epic and that stop until it is sent, so a lost connection or a closed app loses nothing.
An answer that did not arrive says so beside the box, and is sent again only by the person: the first one may have arrived.

### What is wrong is said

- **A host does not answer**: its epics stay, dimmed, with the age of what is known; the page says it may go on working and that it continues when it is back.
- **Fleet is stopped on a host**: its epics are Left halfway, from what the phone last read, and the page says to start it on that host.
- **A host is paused**: it finishes what it started and takes nothing new, with Resume beside it.
- **A host cannot read a repository**, or GitHub is not answering it: the notice names the host, the repository and the reason the engine gives.
- **A host is too old to honour claims**: the notice asks to update it, because it may take an epic another host has.
- **Hosts still connecting**: the others show at once, and a quiet line names the ones missing.
- **Nothing to do**, and **no host has Fleet set up**: each has its own page.

## Scope

1. The engine says why an epic was cancelled and that it honours claims - done when each cancelled epic of `finished` carries its `cancelKind`, the engine's hello lists the capability `claims`, and an engine without either still decodes - seam: the control socket (`src/control/server.test.ts`, `src/status/snapshot.test.ts`) and its golden fixtures, decoded by `ContractTests`.
2. The engine says when something changed - done when a connection that subscribes gets a notice after an epic, an agent's latest action, a pause, a check of a repository or a problem changes, a burst gives at most one notice a second and always one after the last change, nothing is sent while nothing changes, and the hello lists the capability - seam: the control socket (`src/control/server.test.ts`).
3. The app follows the engine of a remote host - done when a notice makes it read again, the state, the epic's requests and the actions of an engine work over a host's remote connection as over This Mac's socket, a host with no engine running reads as stopped and not as unreachable, and leaving the app closes the connections - seam: `EngineLink` against `FixtureServer` over WebSocket (`CarrierCoreTests`).
4. One list of every host's Fleet - done when the sections, their order, the row for an issue two hosts know, the queue with no host, the filter, the count and the notices come out of the hosts' states as the Solution says, with one, two and three hosts, one not answering, one stopped, one paused, one refused a repository and one without `claims` - seam: a new pure value in `CarrierCore` (`CarrierCoreTests/Fleet`).
5. The phone keeps what each host last said - done when, after a cold launch, the epics of a host that does not answer or has Fleet stopped show with their age, nothing is offered on them, and removing the host deletes what was kept - seam: the kept snapshot, one for each host (`KeptSnapshotTests`).
6. The side menu of the iPhone - done when the bar is Sessions, Projects and the round button (Fleet joins it with story 7), the button and the edge drag open the menu on each root page and on no pushed one, a row's swipe and the back swipe still work, the menu lists the hosts with their line, their button and their long press, adds a host and opens Settings, the dot follows the hosts, every link to a host lands on its page, Reduce Motion and VoiceOver work as the Solution says, and the iPad and the open Duo keep their sidebar - seam: a pure value in `CarrierCore` for where a drag settles and for each host's line (`CarrierCoreTests/Shell`); `RemoteHostsTests` and `WideTests` (UI tests) for the rest.
7. The Fleet tab and its list - done when the tab, its count, the sections, Finished, the filter, the notices and the empty pages show as in the prototype, in light and dark and with the largest text - seam: a new `FleetTests` (UI tests) in fixture mode, whose fake hosts answer as engines.
8. Fleet on the iPad and the open Duo - done when the sidebar turns into Fleet's list and back, the epic opens beside it, GitHub's side is a column on the iPad and a sheet on the Duo, and folding the Duo keeps the epic open - seam: `WideTests`.
9. An epic's page - done when the timeline, the agent's latest action, a done review and GitHub's side show for a queued, running, stopped, ready, merged and cancelled epic - seam: `EpicTimeline` and `EpicPanel` (already tested for the Mac); one UI test opens an epic and GitHub's side.
10. An agent's session - done when it opens read only from the timeline, follows a running one at its end and pages back through a finished one - seam: `AgentSession` in `CarrierCore` (already tested); the screen no tests, since the feed's own cover it.
11. Answering an agent and deciding a disagreement - done when an option, words and a file reach the engine of the host that has the epic, Resume without answering works, the draft survives closing the app, and an answer that fails keeps the draft and says why - seam: `EpicAnswer` with drafts named by host (`EpicAnswerTests`), and a UI test that answers in fixture mode.
12. Quota and failure - done when waiting for the quota, going on with another account and resuming after a failure reach the right host, the sheet says what will happen, and a refusal is shown in words - seam: `ResumeTests` for the requests; a UI test resumes in fixture mode.
13. The hosts with Fleet - done when the sheet pauses, resumes and checks now, says what each host is doing, and a host's page has its Fleet row - seam: the value of story 4 for the words; a UI test pauses a host.
14. The docs say it - done when `docs/ios` has a Fleet page and its text on the shell and Remote Hosts is right, the public site has Fleet under `iphone/`, and the changelog has its line - no tests: the site's build checks its links.

## Decisions

- The app joins the hosts and no server knows another: [ADR 0128](../adr/app/0128-the-app-joins-the-fleet-of-every-host-and-no-host-knows-another.md).
- An epic's reference carries its host everywhere in the app: selection, drafts, what is being resumed. The Mac uses This Mac.
- `EngineLink` learns to use a server's address and stays the one reader of an engine; there is one for each host. No second client is written for the phone.
- The engine tells and the app asks, as the sessions service does ([ADR 0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)): a notice carries no data, only that something changed, and the app reads the state it shows.
  A notice can be lost, so the app also reads when it connects, when it comes back to the front, and every 20 seconds.
  An engine without the capability is read every 2 seconds while Fleet is on screen and every 20 on another tab.
  In the background nothing is read, as today.
- The Mac reads its own engine the same way, since `EngineLink` is one for both.
- `cancelKind` goes on the wire as the database has it (`ready_removed`, `issue_closed`, `pr_closed`, `issue_gone`, `taken`), optional, null on a merged epic and on one cancelled before kinds existed.
- An old host is told by the missing `claims` capability, never by comparing versions.
- A notice about an old host shows only with two or more hosts running Fleet: alone, it takes from nobody.
- The rules stay in `CarrierCore` as the Mac has them (`EpicTimeline`, `EpicPanel`, `EpicAnswer`, `Resume`, `AgentSession`); the views are the phone's, over the pieces of `CarrierUI`.
- A file for an answer goes to the `pending` folder of the epic's host, through that host's sessions service, as the chat uploads.
- The menu moves the system's own `TabView` as one piece, with its glass bar: tried on the Simulator on 2026-12-31 (iPhone 18 Pro, iOS 27.3), it slides whole and is clipped as a card. The drag was compiled there and not tried with a finger.
- The page is not scaled as it slides: moving it is enough, and scaling blurs the glass and the text.
- The menu holds no more for now. Usage of every host was considered and put off by the person; the menu is to be improved after this epic.
- What is kept on the phone leaves out the agents' text, as the Mac's kept snapshot does: a question shows again when its host answers.
- "Hosts with Fleet" pauses a host with no confirmation: it stops nothing and one tap undoes it.

**Lost:**

- **One Fleet for each host, chosen first**: the person would have to know who took an issue before finding it.
- **Reading the claims from GitHub on the phone**: it needs a GitHub login there, and a claim holds only a server id, which means nothing for a host the person has not added.
- **Showing epics of hosts the person has not added**: it confused the person in the first prototype. Such an epic just leaves the queue.
- **Moving an epic to another host when its own is gone**: hosts decide alone, and whoever takes an issue finishes it.
- **Only a badge or a card inside Sessions**: it hides what is being pushed first, and an epic has more to show than a row.
- **Six places in the bar**: the system folds Settings and the round button into More.
- **Taking Projects out of the bar**: a person goes there to work.
- **Remote Hosts as the first row of Settings**: it is what the person looks at when something fails, two taps away, and the next thing to place would have the same problem.
- **A menu over the page**: it hides where the person is, and cannot be let go by touching what they left.
- **The epics that wait, search or a new session in the menu**: they are in the bar or on their page.
- **Asking every host on a timer**: a change shows late, and each host is asked again and again with nothing new to say.
- **Sending an answer again by itself when the reply is lost**: the first may have arrived, and an agent would get it twice.

## Out of scope

- Giving an issue to Fleet from the phone, and notifications.
- Stopping Fleet from the phone: the remote connection never starts an engine, so it would stay off until someone reaches that machine. Pausing covers it.
- Setting Fleet up or changing its repositories, roles or accounts: that stays on the host.
- Reading code changes in the app: they open on GitHub.
- The Mac showing every host's Fleet. It comes after, over the same shared base; the prototype's Mac screens are for that.
- Usage and calls of every host in the menu.
- The web page and the desktop app.

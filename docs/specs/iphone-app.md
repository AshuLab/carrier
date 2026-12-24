# iPhone app

Status: spec
Source: AshuLab/carrier#2036

## Problem

Carrier's sessions run on a server, and the only way to reach them is the macOS app on a Mac in front of the person.
When the person is away from that Mac, a session that needs them (a permission, a question, a plan to approve) stays stopped until they come back, and no new work can be started.
The server can already be reached from another machine over Tailscale, with no token from the owner's own devices ([0072](../adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)), but there is no front-end for a phone.
We will know it is fixed when, from an iPhone and with no Mac at hand, the person can see the sessions of every server, answer a session that needs them, and start a new session on any project of any server.
Knowing that something needs them without opening the app (notifications) is the other half of the value, and it is left for a later step on purpose: the app comes first.
It is for the person who builds Carrier, on their own iPhone, through TestFlight: it is being tried, not shipped to others.

## Solution

A native iPhone app (iOS 27, iPhone only), a front-end of the server like the macOS app ([0102](../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)), built in `ios/` on the shared package `apple/` that [the Apple package](apple-package.md) left: `CarrierCore` and `CarrierUI` build for iOS, the theme, the icons, the cards and the animations draw on the phone, and `apple/scripts/test-ios.sh` is the iOS check.
Its shape is the prototype and its notes, [iPhone app design](../research/ios-app-design/README.md) and `iphone-app-shape.html` beside it: each story below names its section there, and the prototype is what the screen is checked against.
Everything comes from the server: the app has no Settings beyond its Servers view, no terminal, no engine, no epics, and a server is never assumed to be a Mac (it is named by the name and icon the person gives it).

**The server first.**
What the person marks on a session (pinned, snoozed until a time, seen) moves from the Mac's preferences to the sessions service ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)), so the Mac and the phone show the same list: the service keeps them in its database, answers them with the sessions, sets and clears them by request and sends the change notice it sends for any change of a session ([0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)).
The Mac app reads and writes them there; its old preferences (`sidebar.pinned`, `sidebar.snoozed`, `sessions.seen`) are deleted, not migrated, and the server starts with none.
The server also shows a **server code**, a QR of a link that carries its address (and its token, for a device that is not the owner's), in `carrier server status` and in the Mac's Settings › Server.

**Then the app, area by area**, each as the prototype draws it:
onboarding and adding a server (the QR, or the address typed; the token asked when a server answers 401 and kept in the Keychain; a server that does not answer asks "Is Tailscale on?");
the Servers view;
the sessions of every server, by the Mac sidebar's rules (`sidebarSessions`, `SessionFilter` in `CarrierCore`), with swipes and the long-press menu;
a new session (the project first, from every server that answers, then the new session's empty chat, with the branch as a chip and the agent in the message box);
the chat's frame (the message box, a message held while a turn is open, the agent sheet, a failed preparation, catching up on return) with the approvals answered in it;
Face ID;
the empty and error states;
and last, the permissions, the privacy manifest and an archive ready for TestFlight.

**The chat's feed comes last**, drawn with the pieces the component unification moved into `CarrierUI` (FoldCard and its family), together with the detail of a step (its output, its diff).
That unification is on main and merged into the epic branch; the views that assemble the feed (a run of work, its steps, a hand over, a preparation, a cut) move from the Mac into `CarrierUI`, so both apps draw the same ones.
The text of a message is the one part with a side for each platform: `CarrierCore` already parses the markdown, the Mac lays it out with AppKit and the iPhone with UIKit.

What makes the phone a client is already in `CarrierCore` (the WebSocket transport, the sessions and engine requests, the session state); what the phone adds that is not a view (the list of servers, the server code's link, the protocol check, the lock) goes into `CarrierCore` too, where it is tested on both platforms; the views are SwiftUI in `ios/` and in `CarrierUI` when the Mac could use them too.
The app has a fixture mode like the Mac's `--fixture`, on `CarrierCore`'s `FixtureServer`, so every area is opened in the simulator with no server.
The app keeps "something changed" apart from what brings it (today the WebSocket in the foreground), so notifications can come later without touching the screens.
The app states the lowest protocol it speaks, and a server below it shows the "different version" state instead of being talked to.
Builds go to TestFlight by hand, apart from the release workflow, which keeps building only the Mac app and the server.

## Scope

1. The server keeps each session's marks - done when a session can be pinned, snoozed until a time and marked seen by request, the marks come with the sessions, a change to them sends the change notice, and a restart of the service keeps them - seam: the sessions service's requests over its socket (`src/sessions/server.test.ts`), with a contract fixture that `CarrierCoreTests` decodes.
2. The Mac app reads and writes the marks on the server - done when pinning, snoozing and opening a session on the Mac change them on the server, a second client sees the change, and the old preferences are gone from the app and from the generated preferences - seam: `CarrierCore`'s sessions client and `sidebarSessions` tests, against the contract fixture.
3. The server shows its code - done when `carrier server status` prints the QR of the server code's link in the terminal and Settings › Server shows it, without the token unless the person asks for it (`--with-token` in the terminal, an Include token switch in Settings) - seam: `server-status.test.ts` for the link and the QR text; the link's format is a contract fixture that `CarrierCoreTests` parses.
4. The app adds a server - done when, from the onboarding's four steps, scanning the server code or typing the address adds the server, a 401 asks for the token and keeps it in the Keychain, a server that does not answer says "Is Tailscale on?", and a server below the app's lowest protocol shows the "different version" state, and a server already added (the same `id`) is updated, not added twice - seam: `CarrierCore`'s server entry (the link parsed, `/info` read, the protocol checked) against a fake server in `CarrierCoreTests`; the screens no tests, checked in the simulator.
5. The Servers view - done when it lists every server with its name, icon, address, how it gets in, version and protocol, and a server can be reconnected, hidden and removed, and its + is the onboarding's server step - seam: `CarrierCore`'s list of servers (kept on the device, the token in the Keychain); the view no tests.
6. The sessions of every server - done when the list follows the Mac sidebar's rules (By host with two or more hosts, Pinned on top, the filter by state, agent and host, search, Snoozed and Archive, a host that does not answer dimmed, the host's ⋯ with Reconnect, View server and Hide), a swipe pins, snoozes and archives on the server, and a long press opens the session's menu - seam: `sidebarSessions` and `SessionFilter` (already tested) fed by several servers; the view no tests, checked in fixture mode.
7. A new session - done when the person picks a project from one list of every server that answers, lands on the new session's empty chat, writes the first message with the branch and the agent as chips they can change, and the session exists only once that message is sent, as on the Mac - seam: `CarrierCore`'s new-session requests (already tested for the Mac); the screens no tests.
8. The chat's frame - done when a session opens with its message box, a message written while a turn is open is held and sent when it ends, the agent chip opens the agent, model, reasoning and access sheet, a failed preparation says where it failed with Try again and Cancel, coming back to the app shows the last state at once and catches up, and a session deleted elsewhere shows its state - seam: `CarrierCore`'s session state and message queue (already tested for the Mac); the screens no tests.
9. The approvals - done when a permission (with the provider's choices), an `AskUserQuestion` and a plan are answered from the phone and the session goes on, and the approval of a provider run (a child session) is answered the same way, in the run's own chat, reached from a card above the message box of the session that started it, as on the Mac - seam: `CarrierCore`'s approval answers (already tested for the Mac); the cards move to `CarrierUI` if the Mac's live in its app target, so both draw the same ones.
10. Face ID - done when the app locks when it comes back after the time chosen in the Servers view (Require Face ID, after 1 minute by default), its content is covered in the app switcher, Face ID (or the passcode) opens it, it is on by default and the permission is asked the first time it locks - seam: `CarrierCore`'s lock rule (when to lock) in `CarrierCoreTests`; the prompt no tests.
11. The empty and error states - done when no server, no sessions, no server answers, a different protocol version, and a token asked each show their state from the prototype - no tests: each is a view over a state the earlier stories already test; checked in fixture mode.
12. Ready for TestFlight - done when the app asks for the camera when Scan code is tapped and nothing at launch, declares Face ID, has the App Transport Security exception it needs, a privacy manifest, `ITSAppUsesNonExemptEncryption = NO`, an icon, and a script archives and exports a signed build that the person uploads to TestFlight - no tests: checked by the archive and by the person's first build on an iPhone.
13. The chat's feed - done when a session shows its whole conversation: messages with their markdown and code, the answer as it is written, the cuts of the context, older messages read on the way up, and the end in view on opening - seam: `CarrierCore`'s feed rows and windows (already tested for the Mac) and the iPhone's text of a message; the screens no tests.
14. The agent's work in the feed - done when a run of steps, a hand over, what came back and a preparation draw as on the Mac with the same pieces, the run in progress is live, and a step opens in place with the first lines of its output or its diff - seam: the moved views' logic in `CarrierCore`; the screens no tests.
15. A step's whole detail - done when See all opens the whole output (numbered, long lines not cut, search inside, copy all) or the whole diff (the file, what it added and removed, sideways scroll) - seam: the search in an output, in `CarrierCore`; the screens no tests.

## Decisions

- The app lives in `ios/` on `apple/`, iOS 27, iPhone only; SwiftUI by default, UIKit only for the feed and the always-running animations, each in a file of its own (`CarrierUI/COMPONENTS.md`).
- Liquid Glass on the layer of controls only (bar buttons, the message box, sheets, segmented controls, search, the main buttons); rows, cards and the feed stay solid.
- Session marks live on the server ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)); the Mac's old preferences are deleted with no migration, so pins, snoozes and what was seen start empty.
- The server code is a link, shown as a QR and readable as text; its exact form is the contract fixture of story 3, parsed in `CarrierCore`:

  ```
  carrier://server?url=ws://<host>:<port>&id=<serverId>[&token=<token>]
  ```

  The server cannot know who will scan the code, so the token is in it only when the person asks for it, for a device that is not one of the owner's on Tailscale; a device asked for a token (401) without it is asked in the app; the app keeps it in the Keychain, never in its preferences.
  The `id` is the server's own id: the app keeps it with the server, so the same server reached at another address is recognized, not added twice.
- The onboarding follows the Mac's first-run flow (welcome, what is needed, the server, all set), with no Skip; Tailscale is a reminder with no state, since iOS does not let an app see another app's VPN.
- What the phone needs that is not a view goes into `CarrierCore`, where `test-ios.sh` and the Mac's tests run it on both platforms; the views are not unit-tested and are checked in the simulator in fixture mode against the prototype.
- The app states the lowest protocol it speaks and refuses a server below it with the "different version" state.
- Each permission is asked when it is needed, never at launch; the local network permission is added only if a real iPhone asks for it.
- TestFlight by hand: a script makes the signed archive; the upload, App Store Connect and the internal testers are the person's.
- On the iPhone a file named in a message is text and not a link, because the app does not read files; a Mermaid diagram shows its code; a quoted reply is shown but not written from the phone.
- What the Mac shows on hover (copy, the time, the turn's summary) is always there under an answer on the iPhone, and in a long press menu on what the person wrote.

**Lost:**

- *A web front-end or a wrapper (a PWA, React Native) instead of a native app* - the server's WebSocket refuses a browser (`Origin`), and the person wants first-rate performance and the platform's own look (Liquid Glass, Face ID, the camera); a native app also reuses `CarrierCore` whole.
- *An iPhone UI of its own, sharing only `CarrierCore`* - every piece would be drawn twice and drift; sharing `CarrierUI` costs the `#if` files, which the Apple package already paid.
- *Everything native (AppKit and UIKit) for speed* - each piece written twice for little gain where nothing runs all the time.
- *Four epics (the move, the server, the app, the feed)* - the work after the move is a chain, and separate epics would each be cut from main without seeing the others' unmerged code; the move was its own epic because it had to land first.
- *Session marks kept on each device* - the phone and the Mac would disagree on what is pinned, snoozed or seen.
- *Moving the Mac's existing marks to the server once* - a migration step for marks the person can set again; the person chose no backward compatibility.
- *A provisional feed in the app before the unification* - it would be built to be thrown away.
- *Notifications in this epic* - the app first; "something changed" is kept apart from what brings it, so APNs and a Live Activity come later without touching the screens.
- *Typing the address as the main way to add a server* - a QR from the server is quicker and carries the token when one is needed; typing stays the fallback.

## Out of scope

Notifications and Live Activities, iPad, the App Store and anyone but the person (TestFlight only, internal), a terminal, the engine and epics, Settings of a server (each server is configured on itself), adding a GitHub repository or browsing a folder in a new session, attachments, the list of all the provider runs of a session (only the ones that wait for the person show above its message box), and Handoff or widgets.
New pieces for the chat's feed: it draws the ones the component unification left in `CarrierUI`.
The locale mix-up of formatted strings under parallel iOS tests (#2029) is its own issue.

## Open questions

- Whether an App Transport Security exception for `ts.net` is enough or a `100.x` address needs another, and whether iOS asks for local network access to reach a Tailscale address: both are tried on an iPhone with the first build (story 12).

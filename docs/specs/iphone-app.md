# iPhone app

Status: sharpening

## Problem

Carrier's sessions run on a server, and the only way to reach them is the macOS app on a Mac in front of the person.
When the person is away from that Mac, a session that needs them (a permission, a question, a plan to approve) stays stopped until they come back, and no new work can be started.
The server can already be reached from another machine over Tailscale, with no token from the owner's own devices ([0072](../adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)), but there is no front-end for a phone.
We will know it is fixed when, from an iPhone and with no Mac at hand, the person can see the sessions of every server, answer a session that needs them, and start a new session on any project of any server.
Knowing that something needs them without opening the app (notifications) is the other half of the value, and it is left for a later step on purpose: the app comes first.
It is for the person who builds Carrier, on their own iPhone, through TestFlight: it is being tried, not shipped to others.

## Direction

A native iPhone app (iOS 27, iPhone only), a front-end of the server like the macOS app ([0102](../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)).
Its shape is settled in the prototype and its notes, [iPhone app design](../research/ios-app-design/README.md), which this brief does not repeat: onboarding, Servers, Sessions, a new session, what surrounds the chat, approvals, the detail of a step, Face ID, the empty and error states, and the long-press menu.
Everything comes from the server: the app has no Settings beyond its Servers view, no terminal, no engine, no epics, and a server is never assumed to be a Mac.

It shares the Mac app's core and pieces instead of having its own: [the Apple package](apple-package.md), an epic of its own that lands first, moves `CarrierCore` and `CarrierUI` to `apple/`, makes them build for iOS and leaves an empty `ios/` app building against them; this epic starts from there.
A piece is SwiftUI unless measured too slow; the chat's feed and the animations that run all the time may draw natively, AppKit on the Mac and UIKit on the phone, each in its own file (the rule is in `CarrierUI/COMPONENTS.md`).

The chat's feed is built from the pieces that the component unification (FoldCard and its family) is moving into `CarrierUI`; the iPhone draws them once they are there, rather than a feed of its own that would be thrown away.

What the person marks on a session (pinned, snoozed until a time, seen) moves from the Mac's preferences to the server ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)), so the Mac and the phone show the same list.
The server also shows a code (a QR) with its address, so a phone adds it by scanning instead of typing.

It is one epic, started once the Apple package is on main, ordered by `blocked-by` edges between its tickets:

- the server: session marks kept by the server and read by the Mac app; the server code in `carrier server status` and Settings › Server;
- the app, area by area as in the prototype, each ticket one area, ending with the permissions, the privacy manifest and the first TestFlight build;
- the chat's feed on the phone, whose tickets are cut when the chat has moved onto the unification's pieces in `CarrierUI`, and added to this epic then.

The iPhone app's builds go to TestFlight by hand, apart from the release workflow, which keeps building only the Mac app and the server; the app says the lowest protocol it speaks, and a server below it shows the "different version" state instead of being talked to.

What the unification lands on main while this epic runs (the chat moving onto FoldCard and its family) is merged into the epic branch before the feed's tickets start, and main is merged in again whenever a long gap opens.
A run of the epic that reaches only the feed's tickets before they are cut stops for the person, as expected.

**Lost along the way:**

- *A web front-end or a wrapper (a PWA, React Native) instead of a native app* - the server is reached over a WebSocket a browser is refused from (`Origin` is rejected), and the person wants first-rate performance and the platform's own look (Liquid Glass, Face ID, the share and camera sheets); a native app also reuses `CarrierCore` whole.
- *An iPhone UI of its own, sharing only `CarrierCore`* - every piece would be drawn twice and drift; sharing `CarrierUI` costs the `#if` files and the AppKit-free rule, which the unification already moves toward.
- *Everything native (AppKit and UIKit) for speed* - each piece written twice for little gain where nothing runs all the time; native is kept for the feed and the always-running animations, the rest is SwiftUI until a measurement says otherwise.
- *Four epics (the move, the server, the app, the feed)* - the work after the move is a chain, and separate epics would each be cut from main without seeing the others' unmerged code; the move is its own epic because it must land before anything else and unblocks other work, and the rest stays one epic ordered with `blocked-by`.
- *The move inside this epic* - it would sit on the epic branch while main moves; the Apple package lands it first instead.
- *Session marks kept on each device* - the phone and the Mac would disagree on what is pinned, snoozed or seen; moving them to the server is a change to the Mac too, which is wanted.
- *A provisional feed in the app before the unification* - it would be built to be thrown away.
- *Notifications in this epic* - the app first; the app keeps "something changed" apart from what brings it (today the WebSocket in the foreground), so APNs and a Live Activity can come later without touching the screens.

## Out of scope

Notifications and Live Activities, iPad, the App Store and anyone but the person (TestFlight only, internal), a terminal, the engine and epics, Settings of a server (each server is configured on itself), adding a GitHub repository or browsing a folder in a new session, attachments, a subagent's approvals (the Mac does not answer them either), and Handoff or widgets.
The content inside the chat's feed is designed with the component unification, not here.

## Open questions

- Whether an App Transport Security exception for `ts.net` is enough or a `100.x` address needs another, and whether iOS asks for local network access to reach a Tailscale address: both are to be tried on an iPhone in the first build.

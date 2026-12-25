# iPhone app design (HTML prototype)

The shape of a first iPhone client for Carrier, as one self-contained HTML page with fake data: `iphone-app-shape.html` (it needs `../macos-app-design/explorations/shared.css`).
Nothing is built. This page and the prototype are the raw material for `solve:sharpen`; the decisions below are the ones taken while shaping it (2026-12-18).

## What the app is

A client of a Carrier server reached over Tailscale: onboarding, connecting to servers, the sessions of every server, a new session, and the chat.
No Settings beyond a Servers view, no terminal, no engine, no epics: everything comes from the server.
A server is not always a Mac: it can be a headless Linux box, so the app names each server by the name and icon the person gives it, never "Mac".
iOS 27, iPhone only; the iPad came later ([On a wide screen](../../ios/servers.md#on-a-wide-screen)).

## Decisions

- **Folders: a shared Swift package `apple/`** holds `CarrierCore` and `CarrierUI` for macOS and iOS; `macos/` (the Mac app, the terminal) and `ios/` (an Xcode project with synchronized folders) depend on it.
- **SwiftUI by default, native where speed needs it.** Tokens are plain-Swift values and what a view shows is decided in `CarrierCore`; the chat's feed and the animations that run all the time may draw with AppKit on macOS and UIKit on iOS, each in its own file (`Name+AppKit.swift`, `Name+UIKit.swift`) behind `#if os(...)`; everything else is SwiftUI until the xctrace bench shows it is too slow. The rule is in `macos/Sources/CarrierUI/COMPONENTS.md`.
- **Liquid Glass on the layer of controls only**: bar buttons, the message box, sheets, segmented controls, search in a bar, the main buttons. Rows, cards and the feed stay solid.
- **Onboarding follows the Mac's first-run flow**: a centered column, the icon, a title and a line, one accent button per step, rows with a tile and a state word. Four steps: welcome, what is needed, the server, all set. No Skip: without a server there is nothing to show.
- **Tailscale in the onboarding is a reminder with no state.** iOS does not let an app see another app's VPN, so the app cannot know Tailscale is on; it offers Open Tailscale and checks for real when it tries the server, where a server that does not answer says "Is Tailscale on?".
- **A QR adds a server**; typing the address is the fallback. A device of the owner's own Tailscale account needs no token; another one is asked for it (401).
- **Sessions follow the Mac sidebar's rules** (`sidebarSessions`, `SessionFilter`): every server's sessions, By host first with two or more hosts, Pinned on top, filter by state, agent and host, search, swipe for Pin, Snooze and Archive, Snoozed and Archive, a host that does not answer shown dimmed.
- **A new session starts by choosing the project** from the projects of every server that answers, grouped by server: the project says where it runs. Then a write screen with the branch and the agent as chips inside the message box, defaults that can be changed. No GitHub repository and no folder browsing for now. Nothing exists until the first message is sent, as on the Mac.
- **Around the chat behaves as on the Mac**: a message written while a turn is open is held and sent when it ends; the agent chip opens the agent, model, reasoning and access sheet; a failed preparation says where it failed, with Try again and Cancel; coming back to the app shows the last state at once and catches up.
- **Inside the feed waits for the component unification** (FoldCard and the rest moving to `CarrierUI`): the iPhone feed is built from those pieces once they are there.
- **Every approval kind is answered from the phone**: the generic permission with the provider's choices, `AskUserQuestion`, and a plan. A provider run's approval is answered too, in the run's own chat, as on the Mac.
A subagent that is not a provider run has no approval of its own: what it asks, its session asks.
- **Also in this version**: the detail of a step (output, diff), a Servers view (name, icon, address, how it gets in, version and protocol; reconnect, hide, remove; its + is the onboarding's server step as a full view), a host's ⋯ in Sessions (Reconnect, View server, Hide; no Mute while there are no notifications), Face ID on by default, the empty and error states (no sessions, no server answers, a different protocol version, a token asked, a session deleted elsewhere), and the long-press menu.

## What the server needs

- **Pins, snoozes and "seen" move to the server.** Today they are preferences of the Mac app (`sidebar.pinned`, `sidebar.snoozed`, `sessions.seen`), so a second device would not agree with the Mac.
- **A QR** of the address (and the token, for a device that is not the owner's) from `carrier server status` and Settings › Server.
- **Push notifications and Live Activities are out of this version**, but the app keeps "something changed" apart from what brings it (today the WebSocket in the foreground), so APNs can come later without touching the screens.

## Permissions and declarations

Each permission is asked when it is needed, never at launch.

- Camera (`NSCameraUsageDescription`): scanning the server's QR, asked when Scan code is tapped.
- Face ID (`NSFaceIDUsageDescription`): locking the app, asked the first time it locks.
- App Transport Security: the WebSocket is `ws://` and Tailscale already encrypts the path; an exception for `ts.net`. Whether a `100.x` address needs another one is to be tried on an iPhone.
- Local network (`NSLocalNetworkUsageDescription`): probably not needed, since the server listens on Tailscale; added only if a real iPhone shows the prompt.
- Privacy manifest (`PrivacyInfo.xcprivacy`) for the required-reason APIs; the app collects no data.
- `ITSAppUsesNonExemptEncryption = NO`: only the system's encryption.
- The token of a server that asks for one is kept in the Keychain.
- Later: notifications (`aps-environment`), Live Activities, photos through the system picker.

## Open

- Light mode and Dynamic Type are not checked in the prototype yet.

## Next

Two epics, each through `to-spec` and `to-tickets`: [the Apple package](../../specs/apple-package.md) first, then [the iPhone app](../../specs/iphone-app.md).
The decisions behind them are [0102](../../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md) and [0103](../../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md).

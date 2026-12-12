# 0075 - The app keeps a connection to every host at once

- Status: accepted
- Date: 2026-12-06

## Context

[0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) gave the app a connection that does not know which transport is under it, and with it "the server in use": one server the app reads from and sends every change to, chosen in Remote Hosts or with the chip of the project sheet.
That was enough to reach another Mac, and it ties the whole app to one host.
About thirty places build a `SessionsClient()` with the implicit address of the server in use and about twenty read `ServerRegistry.shared.active`, `.address` or `.activeIsLocal`, so the sidebar, the chat, New session and Settings can show one host at a time and choosing another one swaps what the others were showing.
[0071](0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) already had to read the other hosts' projects through connections of its own (`ProjectsHostsModel`, the sheet's `loadOtherHosts`), and the Remote Hosts page probed each host separately: three places that each decide how to reach a host, none of them the one that keeps it.
The person who owns this work decided that the app is a client of many hosts at the same time: This Mac's own server and every remote host that was added, with sessions that carry their host.
That is several steps, and the first is to be able to hold the connections.

## Decision

The app holds one **host connection** for each registered host at the same time: This Mac over the local connection and each remote host over the remote connection.
A host connection has its own client, bound to the address of its host and to no other, its own state (what the host answered) and its own reads of the sessions, so a host that does not answer, refuses the token or runs another Carrier version is reported for that host and does not slow, block or change another.
Its reads use the one reader per address that already exists (`SessionsLink`), at the pace the app already has (`PollPace`: fast while someone looks, slow otherwise), and a host that does not answer backs off on its own.
The app starts nothing on a remote host and does not manage how it is reached: a host behind an SSH tunnel is `ws://127.0.0.1:<port>` and the tunnel is the person's.
This Mac is the one host the app starts and keeps, as before, and its connection stays on the Unix socket.
The set of host connections follows the registry: a host that is added, edited (address, token, name, icon) or removed is added, changed or dropped at once.

"The server in use" stops being how the app reaches a host.
It becomes only the default host, for what has no host of its own yet (New session's first choice, Settings), until later steps give each of those a host and remove it.
It keeps working as it does today in the meantime: choosing another host still changes it.
Superseded by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md): step 1 took Settings off it and step 2 deleted it (`ServerRegistry.active`, `HostConnections.inUse`, the default address of `SessionsClient`), so every caller names its host.

## Alternatives considered

Keep one active server and swap it.
It is what we had: it is simple, and a swap hides the sessions of the host that was left, so the app can never show two hosts together.

One client with a router that picks the address of each call.
It keeps a single type, and it hides which host a call is for: a call that forgets its host goes to a default that nobody chose, and the thirty implicit binds stay as they are.
A call that names its host through a client that is that host's is checked by the types.

A connection per window.
A window is where the person looks, not what is reached: two windows on the same host would hold two connections, a host would be read as many times as there are windows, and the notifications and the menu, which have no window, would need one more.

## Consequences

More connections are open at once.
Each remote reads on a pace that slows when nobody looks (`PollPace`), and a host that is down backs off on its own up to 30 seconds, so a host that is asleep costs one failed attempt in a while and nothing else.
This Mac's sessions service is now read for as long as the app runs, also when the server in use is a remote one, so it no longer ends itself after the last client leaves while the app is open.
The state of a remote host is shown from what it answered, never guessed: until it has answered it is being read, and a refusal, a service that is down and another Carrier version are what the host said.
The Remote Hosts page and the Projects page read their host state from these connections instead of probing on their own.

Built since, in order: a session is named by its host and its id ([0077](0077-a-session-is-named-by-its-host-and-its-id.md)), every session action is routed to the host of its session, the sidebar shows the sessions of every host ([0078](0078-the-sidebar-shows-the-sessions-of-every-host.md)) and each host says its own offers ([0079](0079-a-host-says-its-own-models-and-accounts.md)); the change notices of [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) came in between.
Done: notifications, the Dock badge and the reminders for every host, each host with its own memory and banners grouped when a host says more than three at once; the banner of a single session (Needs attention, Done and the reminder) names its host in its body when there is more than one host; a click on a banner whose host is gone, or whose session is no longer listed, opens the window and selects nothing (`sessionToSelect`); a mute for each host, a switch apart from hiding it (in the host header's menu and in Remote Hosts; This Mac cannot be muted: a muted host posts no banner or reminder, adds nothing to the Dock badge or the menu-bar icon and still updates its memory, so unmuting never banners its backlog); a dot on the menu-bar icon (the existing orange one) when an unmuted host that answers has a session that needs you; the dev build's "DEV" Dock label kept at a count of zero; keep-awake fed only by This Mac's work; and the guards against writing the wrong host. Next, in order: settings for each host, the health of each host, attachments uploaded to the host, and a `+` in each host's header with the New session rework, which the person deferred on purpose, after which the server in use goes. Detail and what is not checked: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).
Until then (until step 2 of 0080, which did it) the consumers that still build a `SessionsClient()` (New session, Settings, the health, the usage, the project sheet's acting host) read the server in use, and nothing a person sees changes with this decision alone.
It extends [0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md), which is not edited.

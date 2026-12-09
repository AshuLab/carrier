# 0077 - A session is named by its host and its id

- Status: accepted
- Date: 2026-12-07

## Context

[0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) made the app hold a connection to every registered host at once, and listed as its next step that a session carries its host.
Until now a session was its id alone.
A session id is unique for the sessions service that gave it and says nothing of any other: two hosts can hold a session with the same id, and with more than one host connected the id alone can name two sessions.
Everything the app keeps by session id (what was seen, what is pinned or snoozed, the memory of a conversation, the terminals of a session, the selection of the window, the rows of the command palette) was keyed by that id.

## Decision

A session is named by a **session key**: the host that owns it (`ServerChoice.id`: `this-mac` or the UUID of a remote host) and the id that host gave it.
Its stored form, in user defaults and in text, is `host/id`.
A host id and a session id never hold a `/`.
A stored id without a host, as everything was written before this decision, is a session of This Mac; the app rewrites those in the new form when it starts, before anything reads them.

The app holds one list of the sessions of every host (`AllSessions`), built on the host connections of 0075.
Each row carries its host.
A host that does not answer keeps its last good rows, marked stale, and never blanks another host's rows; a host that is removed takes its rows with it.
Only a list that a host gave in full, in one cycle, and that is not stale says a session is gone: what is forgotten because a session is missing (the terminals of a session, the mark of what was seen) is forgotten only then.
A host that never answered, or does not answer now, makes nothing disappear.

The client that owns a session is found by its key (`HostConnections.client(for:)`), bound to that host and never to the server in use, and nil when the host is gone.
The server in use stays only as the view that today's windows read, until a step shows every host.
Superseded by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) step 2: the server in use no longer exists.

## Alternatives considered

An id that is unique across hosts, given by the server.
A server cannot know which other hosts the person connects to, and an id that carries the host would be a client concern placed in the server's data.

The composite string as the id everywhere.
It needs no new type, and every place that splits or compares it would do so by hand; a key with two fields is checked by the types.

The id plus a separate host argument.
A call that forgets the host goes to a default that nobody chose, which is what 0075 set out to remove.

## Consequences

Every place that held a session id holds a key, and what is stored in user defaults is rewritten once.
The command palette's rows are `session.<host>/<id>`, so the "recent" entries written with a bare id stop matching and drop out of the list once.
Nothing a person sees changes with this decision alone: the windows still showed the server in use until [0078](0078-the-sidebar-shows-the-sessions-of-every-host.md), which shows every host.

Built since: every session action and conversation goes to the host of its key, the sidebar shows every host ([0078](0078-the-sidebar-shows-the-sessions-of-every-host.md)) and each host says its own offers ([0079](0079-a-host-says-its-own-models-and-accounts.md)).
Done: notifications, the Dock badge and the reminders for every host, each host with its own memory and banners grouped when a host says more than three at once; the banner of a single session (Needs attention, Done and the reminder) names its host in its body when there is more than one host; a click on a banner whose host is gone, or whose session is no longer listed, opens the window and selects nothing (`sessionToSelect`); a mute for each host, a switch apart from hiding it (in the host header's menu and in Remote Hosts; This Mac cannot be muted: a muted host posts no banner or reminder, adds nothing to the Dock badge or the menu-bar icon and still updates its memory, so unmuting never banners its backlog); a dot on the menu-bar icon (the existing orange one) when an unmuted host that answers has a session that needs you; the dev build's "DEV" Dock label kept at a count of zero; keep-awake fed only by This Mac's work; and the guards against writing the wrong host. Next, in order: settings for each host, the health of each host, attachments uploaded to the host, and a `+` in each host's header with the New session rework, which the person deferred on purpose, after which the server in use goes. Detail and what is not checked: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md), which is not edited.

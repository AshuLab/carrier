# 0078 - The sidebar shows the sessions of every host

- Status: proposed
- Date: 2026-12-07

## Context

[0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) made the app hold a connection to every host at once, and [0077](0077-a-session-is-named-by-its-host-and-its-id.md) gave a session a key with its host and the app one list of every host's sessions.
The windows still showed only the server in use: to see the sessions of another host the person had to switch the server, and the sessions of the others were out of sight, with what waited for them.

## Decision

With more than one host, the sidebar, the Sessions home, Snoozed, Archive, the status menu and the command palette show the sessions of every host; with one host nothing about hosts shows anywhere.

The sort menu gets **By host**, first, only with two or more hosts.
It is the order while the person has chosen none; a choice that was stored wins, and is shared with the Sessions home, and a stored By host with one host reads as By workspace.
By host is a section per host (This Mac first, then the registry's order) with the workspace groups inside.
A host's header reads like a group's title and not like a boxed section: its icon as a bare glyph, its name, a status while it is not connected ("Reading...", "Not answering - 2 min ago") and a dot at the glyph's corner.
It carries no number.
It is two points taller than its own hover actions, whose room is kept from the start so the pointer moves nothing; under the pointer it has a More menu (Reconnect, Change Icon & Color, Host settings, Hide from the sidebar) and a chevron to fold it, and pressing the row folds it.
A folded host that answers and has a session that needs the person shows a small orange dot, with no number.
Fold and hidden hosts are kept per host id.

A host's color is a preference of this client, kept by host id (This Mac's too): it is not part of the server and not in `servers.json`.
It is one of 15 named colors (`HostColor`), offered as a fixed set with a first cell for none, so the picker's color grid is two full rows of eight. Thirteen are the names an account has (`AccountColor`, which hosts do not extend: it is the vocabulary of `providers.json` and of the engine's schema) with the same raw values, and `lime` and `fuchsia` are the host's own; the first eight names are a project's, so a value stored with the eight or the 13 reads the same.
With a color the header is tinted and its glyph takes the color, and a setting in Settings > Sidebar (its own, not the Terminal's) can make it the whole host: one box around the header and everything under it.
The host's icon stays `ServerRecord.icon`, the one Settings > Remote Hosts edits, so both places follow each other; This Mac keeps the Carrier mark and has a color alone.
The icon picker is a fixed set too: the Auto cell (the Carrier mark) and 23 icons the app already has, three full rows of eight, the same list in both places (`HostIcon`, whose stored names never change and whose unknown ones read as the Carrier mark).

The pinned sessions of every host are one group on top, in every order.
The other orders mix hosts, and a remote host's rows carry a pill with its icon and name (This Mac's carry none).
A host that does not answer keeps its last rows, dimmed and with no animation, and what it last said is no news: its "Needs you" counts nowhere.
A strip says it when the sections by host are not there to.

One filter is shared by the sidebar and the Sessions home while the app runs: status, agent and, with two or more hosts, host.
The sidebar's Sessions row gets the button and the chips; a host with nothing that matches has no section while one is on, and fold is ignored while filtering or searching.
Search also matches the host's name.

Keep-awake is fed by This Mac's sessions alone, whichever server is in use: it is the app's, per Mac, and a session working on another host never holds this Mac awake.
New session and its "+" stay with the server in use: starting a session on a host is a later step (superseded by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) step 2: New session starts on the host of what is selected or the last one used). Notifications, the Dock badge and the reminders now take every host, each on its own memory (a stale host counts toward nothing, its first list seeds and more than three notices of one host in one update are one banner that names it); a single banner names its host in its body when there is more than one host, and a click on a banner whose host is gone opens the window and selects nothing; a mute for each host (a switch apart from hiding it: nothing posts, counts or reminds for a muted host, and This Mac cannot be muted) and a dot on the menu-bar icon for a session that needs you on an unmuted host that answers are done.

## Alternatives considered

A: only a pill on each row, in the same list.
It is the least to draw and loses the point of the list: what a host holds, whether it answers, and folding the one that is not wanted now.

C: an icon badge on each row and filter chips for the hosts.
The row keeps its look, but the person has to learn what each icon is, and a host that does not answer has no place to say so.

A tile or container for the host's icon in its header.
It is the shape of a session's project tile, so a host could be taken for a session; the icon is a bare glyph.

A counter badge in the header (how many sessions a host holds, how many need the person).
It made the header a dashboard, and a number that moves is worse than the dot that says only that something waits.

## Consequences

A host that does not answer shows its last state dimmed instead of disappearing, so a session can look alive that is not; the header and the strip say it.
The Sessions badge still counts a stale session as open; only the waiting counts leave it out.
The group "+" is shown only on the rows of the server in use, since it would start a session on that server in a folder of another host.
Superseded by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) step 2: the "+" shows for any host that answers and starts the draft on that host.
The shortcuts to the next and the previous session walk every host's rows, hidden hosts included.
A host's color is not in `servers.json`, so it is not shared between the machines that connect to the same host, and a host removed leaves its color in the preference until it is overwritten (an unknown host id is ignored).
Whole host is drawn by each line of the flat sessions list behind itself and not by a container, so the rows keep their identity as they slide between groups; the lines carry the gap under them, which is why that list has no space between its lines.
Done: notifications, the Dock badge and the reminders for every host, each host with its own memory and banners grouped when a host says more than three at once; the banner of a single session (Needs attention, Done and the reminder) names its host in its body when there is more than one host; a click on a banner whose host is gone, or whose session is no longer listed, opens the window and selects nothing (`sessionToSelect`); a mute for each host, a switch apart from hiding it (in the host header's menu and in Remote Hosts; This Mac cannot be muted: a muted host posts no banner or reminder, adds nothing to the Dock badge or the menu-bar icon and still updates its memory, so unmuting never banners its backlog); a dot on the menu-bar icon (the existing orange one) when an unmuted host that answers has a session that needs you; the dev build's "DEV" Dock label kept at a count of zero; keep-awake fed only by This Mac's work; and the guards against writing the wrong host. Next, in order: settings for each host, the health of each host, attachments uploaded to the host, and a `+` in each host's header with the New session rework, which the person deferred on purpose, after which the server in use goes. Detail and what is not checked: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) and [0077](0077-a-session-is-named-by-its-host-and-its-id.md), which are not edited but for their sentences about the next steps.

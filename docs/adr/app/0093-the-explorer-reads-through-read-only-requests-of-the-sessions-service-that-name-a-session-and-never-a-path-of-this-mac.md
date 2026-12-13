# 0093 - The explorer reads through read-only requests of the sessions service that name a session, and never a path of this Mac

- Status: proposed
- Date: 2026-12-12

## Context

[0071 of the server](../server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) made the sessions service the only source of what a folder holds, because the app is a visual layer and a session of another host has a folder that is a path on that host, not on this Mac.
It built three read-only requests for the folder chooser, `hostInfo`, `listProjects` and `listDirectory`, and turned down a general file service for the files panel because nothing needed it yet.
The explorer is that panel.

The app resolves a file link and opens it on this Mac's disk today (`resolvedFile`, `fileClick`), and the commit that made the terminal and the file links of another host's sessions unavailable left those sessions with no file links at all.
`listDirectory` takes any absolute path, lists folders only, and is reachable by whoever holds the token.
The explorer needs the entries of a folder with the files in it, the content of a file, what changed and a diff, and to know when they change.

## Decision

The sessions service answers a small set of read-only requests for the explorer, each of which names a session and a path relative to the session's root, never an absolute path: the entries of a folder (with the files, and the generated folders left out), the content of a file with its size and kind, the files changed since the session began and the diff of one, and whether a name is inside the root.
The service resolves the path against the root and refuses what leaves it, a path that climbs out and a symlink that points out of it, so the rule of [0091](0091-the-explorer-shows-only-the-sessions-folder-and-only-reads-it.md) is kept in the one place that touches the disk.
The one exception is the request that says whether a name in the conversation is a link: the agent may write an absolute path or one under `~`, and for one outside the root the service says only that it exists, what it is and where, which is what This Mac needs to show it in Finder.
The app never opens a path itself to draw the explorer: the explorer is drawn from those replies, the same for This Mac and for a remote host, as [0075](../server/0075-the-app-keeps-a-connection-to-every-host-at-once.md) lets the app hold both at once.
The app tells when to read again from a change notice of the kind [0076](../server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) sets, a topic for a session's files with no content in it, and pulls the entries and the open file it shows.
What is of this Mac by nature, Reveal in Finder, Open with the system's app and a folder dragged from Finder, stays offered only for a session of This Mac, as 0071 says.
The names and fields of the requests, the limits on size and entries and the refusal codes are for the spec and the code, and go through the golden files and the text codes the other requests do.

## Alternatives considered

A general file service that takes any path, with reads, writes and a watch, as 0071 foresaw for the files panel.
It is the more reusable one, and it is the surface 0071 would not secure before anything needed it: any path of the host for whoever holds a token that is full control.
Naming a session narrows what a token can read to the roots of the sessions it can see, and the first version has no writes.

The app reads the disk when the server is This Mac's, and asks the server only for a remote one.
It is what the app does with a file link today and the least work, but it is two behaviors that drift apart and it is the one 0071 ruled out; the remote one would be the case nobody looked at.

Reusing the engine's `fileDiff`.
It answers for a file in an epic's lane card and the engine can be off while sessions run, so a session's explorer would depend on a service that has nothing to do with it.

Pushing the content or the diff when a file changes.
0076 turned it down for the sessions' state, and a file can be large.

## Consequences

The tree, the preview and the diff each wait for a round trip, and a host that is down, older or refuses the token is a state the panel has to draw as the project sheet does.
A file travels as a message of a connection that bounds the length of a line, so what the preview can show of a large file is a limit of the protocol and not only of the screen, to be measured and set in the spec.
The explorer's requests are the exception to a request renewing a session's idle time: they read a folder, so they neither wake an agent nor keep one alive.
Deciding whether a name in the conversation is a link moves from a check of this Mac's disk to a question to the host, which the app has to batch for a message and remember, since a link is drawn only when there is a file behind it.
A remote host's sessions gain the file links they lack today.
The panel reads only the roots of sessions, so it is narrower than `listDirectory`, and `listDirectory` stays what it is.

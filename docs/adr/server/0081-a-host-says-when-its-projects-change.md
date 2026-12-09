# 0081 - A host says when its projects change

- Status: proposed
- Date: 2026-12-08

## Context

After step 2 of [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) the app reads the projects of every host: the sidebar's tiles, the palette, a session's menu and the Projects page draw from the list of the host a session or project is on.
It read them by polling: This Mac's list every 3 seconds, and the lists of the remote hosts every 15 seconds for the whole app.
Each read of `listProjects` makes the host read `projects.json` and run git in each project's folder, so with several hosts the app costs each of them a steady stream of requests whether anything changed or not.
[0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) and [0079](0079-a-host-says-its-own-models-and-accounts.md) already give the connection a way for the host to say that something changed, and the sessions and the offers use it.

## Decision

The host says when its projects change, and the app reads the list when it does: the topic `projects`, built as `offers` is.

`listProjects` answers `rev` beside `projects`: 16 hex characters of a sha256 of the entries of `projects.json` as the file has them and whether each folder is there and is a git repository (`isGit`).
It is a digest of content and not a counter, so it is the same after the host restarts when nothing changed, and a hand edit of the file moves it.
The `origin` of a folder, which git reads at each `listProjects`, is not in it.
A file that does not match its schema has a revision of its own (its errors), so mending it moves it.

The request `subscribe` takes `projects: true` (capability `projectsNotices`): like the other fields it is off when left out, and the notice `{ "event": "changed", "topic": "projects", "rev": "..." }` carries the revision and no data.
The reply of a `subscribe` that names the projects carries `projectsRev`, the revision now, so the client closes the gap a reconnect leaves without reading when nothing changed.
The change hub keeps, for each connection, the revision it last told that connection (the reply or a notice) and sends a notice only when the revision is another one, so a write that changes nothing the app reads says nothing.
Notices coalesce like the others: the first goes out at once, then at most one per 100 ms with a trailing one.

Every writer of `projects.json` in the sessions service tells the hub after it writes: `addProject`, `removeProject`, `updateProject`, `moveProject`, `updateProjectIcon`, `setProjectIconImage`, `updateProjectDefaults`, `updateProjectTags` and `updateProjectActions`, the project the service adds by itself when a session starts in an unlisted folder or a clone or a new project ends, and the delete of a project's folder.
A file edited by hand says nothing: the app finds it on its slow safety read.

**The capability is new.**
`liveUpdates` does not fit: `subscribe` is a strict request, so a host that lists `liveUpdates` and not this topic refuses a `subscribe` that names `projects`, and the client would refuse its sessions with it.
`offers` could not be reused either, which is the capability of another request.
So the app names `projects` in `subscribe` only for a host that lists `projectsNotices` (and `liveUpdates`), and the capabilities golden lists it.

In the app, each host's `ProjectsModel` (This Mac's `ProjectsModel.thisMac` and one for each remote host in `ProjectsHostsModel`) reads its host's list when its notice names a revision other than the one the last read had, when the connection is subscribed again (a reconnect) and on a safety read every 60 seconds, and never otherwise.
A burst of notices is one read under way and one more after it, as the sessions are.
A host without the capability keeps a periodic read as before (This Mac's every 3 seconds, a remote host's every 15, a remote host never faster than that), and a host that could not be asked is read at that pace until it can.
The Projects page and the New session sheet still read when they open.

## Alternatives considered

Keep polling.
It needs nothing new and it costs every host a read of its file and git in each project's folder every few seconds, forever, for a list that changes a few times a day.

Push the list in the notice.
A list has a row for each project with what git says of its folder, so a notice would carry kilobytes the app may not show, and a client that holds the revision needs nothing.
A notice that carries no data keeps the one data path that is already checked, and it coalesces: a hundred writes are two notices and one read.

A counter that the host increases at each write.
It restarts at zero with the host, so a client could not tell after a restart whether anything changed, and a hand edit would not move it.

Watching `projects.json` on the host.
Writing through the host is covered by its own notice, and a watcher is a second thing that can fail for the one case it adds, a hand edit, which the safety read finds.

Reusing `liveUpdates` for the topic.
See above: a strict request makes the topic something a client has to know a host has.

## Consequences

An idle host costs the app no `listProjects` but one every 60 seconds, and a change in a project shows at once, for This Mac and for every remote host.
A hand edit of `projects.json` shows after at most one safety interval (60 seconds); so does a change of a folder's `origin` remote alone, or a folder that appears or goes while nothing is written (the revision looks at them only when the host is asked or a write happens).
A notice is at most once: one lost to a connection that drops is covered by the subscribe's `projectsRev` and the safety read.
The host keeps one revision for each connection subscribed to the projects and computes the revision (one read of the file and a stat of each folder, no git) when it writes, and for each of those connections when a notice goes out.
The clones that run and the figures of the disk are not a topic: the app still asks for them at its own pace while one runs or measures.
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md), [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) and [0079](0079-a-host-says-its-own-models-and-accounts.md), which are not edited; the polling that [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) describes is replaced by this.

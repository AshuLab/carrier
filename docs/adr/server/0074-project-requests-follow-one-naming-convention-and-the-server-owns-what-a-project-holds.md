# 0074 - Project requests follow one naming convention, break the old names at once, and the server owns what a project holds

- Status: proposed
- Date: 2026-12-06

## Context

[0071](0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) moved what a project is, what is in its folder and what GitHub says to the server, so that the app is the same against this Mac and against another one.
It left three things on the Mac: the image of a project's icon (a file in the app's own folder), the Carrier switch of a project (read from this Mac's `engine.json`) and deleting a project's folder (the Trash).
With a remote host in use, the page of a project on that host could not show its image, say what its engine watches or delete what Carrier made there.

The project requests had also grown by accretion.
Reads were named by their noun (`projectWorktrees`, `projectDisk`, `projectClones`) beside `listProjects`; writes mixed `edit…` and `set…` (`editProject` took a key and a value for three different fields); `cleanProjectWorktrees` previewed or ran by a boolean; `createProject` and `cloneRepo` were kept for apps older than a plan; and the list's "unsaved work" mark asked `projectWorktrees` project by project, one connection each, which over a remote connection is one handshake each.

[0070](0070-the-chat-host-is-the-sessions-service-and-everything-is-renamed-at-once-with-no-compatibility.md) already decided that a rename is made everywhere at once with no compatibility, and the person who asked for this work repeated it for the projects: breaking changes now, the best shape once, so that what comes after has a good base.

## Decision

Reads are `get<Thing>` for one and `list<Things>` for many, and a write is one verb and the thing: `updateProject` (typed fields, not a key and a value), `updateProjectIcon`, `updateProjectDefaults`, `updateProjectTags`, `updateProjectActions`, `watchProject` and `unwatchProject`, `deleteProjectFolder`.
One request does one thing: the cleanup of finished worktrees is `previewProjectCleanup`, which reads, and `cleanProjectWorktrees`, which acts.
`createProject` and `cloneRepo` are deleted.

A read that the list needs for many projects takes many folders: `listProjectWorktrees { folders }` answers each folder with its worktrees or with its own error, so one refused folder does not fail the others.
We do not make a request that answers the whole page of a project, because its parts differ in speed: `listProjects` is instant, `listProjectDisk` answers from its cache and measures in the background, `listProjectWorktrees` runs git.
A page asks them side by side and draws each as it arrives.

The renamed requests are listed under one new capability, `projectsV2`, so a server older than the app is told it needs a newer one in the app's own words instead of refusing a request it has never heard of as "invalid request".
The requests that are new in this change keep a capability of their own where they have one: `projectIcons`, `deleteProjectFolder` and, for the engine's list of watched repos, `engineConfig`.

What a project holds stays on the server:

- **The icon image.** `setProjectIconImage` and `getProjectIconImage` carry it as base64; the service stores it in its own folder under a name it makes, checks it by its first bytes (PNG or JPEG) and keeps at most 32 KiB, which is what fits the 64 KiB frame of the remote connection. The app makes the picture small before it sends it. `updateProjectIcon` can only take an image out.
- **The Carrier switch.** `listWatchedRepos` says what the host's engine watches and whether it runs, with `repos: null` for a host that has no `engine.json`, which is not an error: Carrier is not set up there, and the app never makes that file. `watchProject` and `unwatchProject` read and write the file in one step on the server, so two apps do not overwrite one another's whole list.
- **Deleting the folder.** `deleteProjectFolder` deletes, permanently, the folder of a project that Carrier made (`cloned` or `created`), only inside the projects folder (symlinks resolved, never the folder itself, the home or the root, never one that holds another project), and only when nothing in it would be lost: an uncommitted or unpushed worktree or an open session answers `deleted: false` with the reasons and nothing is touched. There is no force.

What is of this Mac by nature stays on this Mac, and only for the server of This Mac: Reveal in Finder, a folder dragged from Finder and the Trash, which the app keeps for a project on This Mac.

## Alternatives considered

Keep the old names beside the new: the app and the server ship together and 0070 had already settled the rule; a second set of names is what made the first one hard to read.
A request for the whole page of a project: one round trip, but it waits for the slowest part, which is git, and shows nothing until it ends; the page would feel slower than three requests side by side.
Keep icon images in the app's folder: it is the one thing a remote host's project page could not show; an image the server does not hold is an image the web front end of [0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) could not show either.
Delete a remote folder through a trash: there is none on a server that is not a Mac, and a trash the service invents is a place to forget files in.
Send the whole watched list from the app, as the Watching page does: it is read, changed and written by two clients, and the last one wins.
Put the connections of one page on a single multiplexed connection: the requests carry an id and the protocol allows it, but each call still opens its own connection today; the batch of worktrees takes the case that hurt, and the rest waits until it shows.

## Consequences

An older server and a newer app (or the reverse) do not mix for projects: the app says so and the person updates the server.
`carrier config` takes the new names, so a script that wrote `editProject` stops working; `cleanProjectWorktrees` and `deleteProjectFolder` need a running service and refuse without one.
Deleting a project's folder on a remote host cannot be undone, and the app says that in its question.
The image of an icon is small by force, 32 KiB, which a 128-pixel icon fits.
There is still no command-line way to read the projects (list, worktrees, disk) or to reach a remote server; the requests are the same ones, so it is a client to write, not a change to the server.

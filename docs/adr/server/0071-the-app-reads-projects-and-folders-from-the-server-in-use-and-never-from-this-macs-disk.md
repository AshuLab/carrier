# 0071 - The app reads projects and folders from the server in use, and never from this Mac's disk

- Status: proposed
- Date: 2026-12-05

## Context

[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) makes the macOS app a front end that reaches a server locally or remotely, and [0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) gave it a connection that does not know which.
Sessions already came from the server in use.
Projects did not: the app read `projects.json`, each project's `.git/config`, the disk figures and the folder listings of the sheet straight from this Mac, and chose folders with the system's open panel, so with another Mac's server in use the Projects page and the "Choose where to work" sheet showed this Mac's folders next to that server's sessions.

The person who asked for this put the rule as a principle: the app is only a visual layer, so what is a project, what is in a folder and what GitHub says all belong to the server, and when the app happens to run on the same Mac as the server it must behave exactly as it does against a remote one, with no shortcut.

## Decision

We make the server in use the only source of projects, folders and GitHub state for the app.
Superseded in part by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) step 2: there is no server in use any more, and each project, row or draft reads and acts on its own host; the rule that the app never reads this Mac's disk stands.
The sessions service answers three read-only requests, listed in `capabilities`: `hostInfo` (the home of the user it runs as, its projects folder, its Carrier folder and its name), `listProjects` (every entry of `projects.json` with `status`, `isGit` and `repo`, the repository its `origin` names, ssh aliases resolved by the server) and `listDirectory` (the folders of a path, for a folder browser).
`ProjectsModel`, the project sheet and a folder browser the app draws itself (`FolderBrowserView`, in place of `NSOpenPanel` for Open a folder… and every Choose…) are built on those and on the requests that already existed (`projectDisk`, `projectClones`, the change requests), and a change is a request to the server, never a write of the file.
The same sheet serves New session and Settings › Projects, shows the server it works on with a chip that lists the servers and Add Remote Host…, and lists the projects of every host (an All hosts choice and each host as a filter) while it acts on the server in use: choosing a host or a project of another host makes it the one in use, as in Remote Hosts.
Superseded in part by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) step 2: in New session mode the host select changes only the draft's host, and in Add-project mode (Settings) the sheet has no host select and acts on This Mac alone.
What is of this Mac by nature stays on this Mac and is offered only when the server in use is This Mac: a folder dragged from Finder, a project's icon image, the move to the Trash, Reveal in Finder and Locate….

## Alternatives considered

Keep reading the local disk when the server is on the same Mac, and ask the server only when it is remote.
It is less work and keeps the system's panel and Finder drag, but it makes two behaviors that drift apart, and the local one is the one tested on a developer's Mac: a remote server would be the case nobody looked at.
It also leaves the app unable to be a front end of a server that is not on its machine, which is the point of the work.

Browse with a general file service (read, write, watch) instead of three read-only requests.
It would serve the files panel and terminals later, but it is a much bigger surface to secure before anything needs it, and we only know the three reads the sheet requires.

Act on every host at once from the sheet now (repositories, clone and the plan per host).
The sheet lists every host's projects, but the plan and the sessions still follow one host; acting on several would need a merged list of sessions and session ids that carry the host, so only the reading is per host.
The rest is the next stage, recorded in [the hand-off](../../specs/server-front-door.md).

## Consequences

The server of this Mac and a remote one are drawn and tested alike, and the fixture server answers the same requests, so the app is looked at on fixtures without a disk behind it.
Every read is a round trip: the project list, the folder browser and the name check wait for the server, and a server that is down, old (it lacks the capability) or refusing the token is a state the sheet has to draw; `hostProblem` and the host-down state of New project are that.
`listDirectory` lets anyone with the token list the folders the server's user can read; it is read-only and behind the token of the remote connection, and it is the reason a per-client, revocable token and a scope for it are on the list of what is left.
Project icon images, the Trash and Reveal work only for a server on this Mac until the server can serve them.
The app no longer asks `ssh`: the old `SSHHostAliases` is gone, and the server resolves the alias.
Projects made before are untouched: the file and its schema are the same.

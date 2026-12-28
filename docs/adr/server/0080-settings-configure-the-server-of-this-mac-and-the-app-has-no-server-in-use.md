# 0080 - Settings configure the server of This Mac, and the app has no server in use

- Status: accepted; the health a draft asked of its host is removed by [0085](../app/0085-carrier-no-longer-checks-the-health-of-the-machine-after-the-first-run.md); amended in part by [0120](0120-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md): a client gives any host the permission to use another
- Date: 2026-12-08

## Context

[0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) made the app hold a connection to every host, and kept one of them as the **server in use**: the default host for whatever has no host of its own yet (New session, the model pickers, Usage, the project sheet, the health and every Settings page).
Each step since has given one more thing a host of its own: the sessions, their actions and conversations ([0077](0077-a-session-is-named-by-its-host-and-its-id.md)), the sidebar ([0078](0078-the-sidebar-shows-the-sessions-of-every-host.md)), the accounts and models ([0079](0079-a-host-says-its-own-models-and-accounts.md)).
What is left of the server in use is the opposite of the goal of 0075: a global choice that decides, for a page that does not say, which machine it talks to.

Settings are where it hurt most.
The Settings pages of a host (Providers, Roles, Watching, Behavior, the Engine page's GitHub identity, the Sessions ages, Health) **read** the files of This Mac from its disk and **wrote** through the client of the server in use.
With a remote host in use the page showed This Mac's values and a change went to the other machine's configuration, or was refused for lack of a capability.
The Projects page and the project sheet could write the `projects.json` of any host.

And the premise is wrong: the person may have no server on This Mac at all and only remote hosts, or a local one and several remote ones, all in use at once.
A standalone `carrier server` on a machine with no app has no client to configure it, so each host has to own its configuration anyway.

## Decision

**Settings configure the server of This Mac and no other.**
The pages of a host (Providers, Sessions, Projects, Watching, Roles, Identities, Behavior and Engine) are pages of This Mac's server: they read and write through This Mac's host connection (`HostConnections.shared.thisMac`), whichever host the app is looking at.
When This Mac's server does not answer, a write is refused in words (or, as before, handed to `carrier config` on This Mac when the app has a `carrier` to run); it is never sent to a remote host and no client writes the configuration of another host.
Each host owns its own: its accounts, roles, behavior, projects and the settings of its sessions; the person edits a remote host's on that host (with `carrier config` or the app that runs there).

**The app has no server in use.**
Whatever acts on a row, a session or a project takes the host of that row, session or project (`SessionKey.host`, the project's host).
Whatever starts something (a New session, Add project, the `+` of a group, Usage) is given a host explicitly, by the person or by the thing it acts on.
Nothing reads a default host, and the `active` of `servers.json` and the registry's `select` go.

**What the app chooses about how it starts This Mac's server are app preferences, not host settings:** Start Carrier when the app opens, Ask before stopping, the `carrier` program and Look for the tools again.
The app starts, replaces and stops the sessions service of This Mac for This Mac, whether or not a remote host is the one being looked at; it never starts or replaces anything on a remote host.

It is done in steps, in this order:

1. Pin Settings and everything that configures or starts to This Mac, and take the in-use markers out of Remote Hosts. Editing or removing a host touches only its own connection. Done.
2. Take the server in use out of New session, Add project, the `+` of the sidebar, `ProjectsModel.shared`, Usage, the model pickers and attachments, and delete `ServerRegistry.active`, `HostConnections.inUse` and the default address of `SessionsClient`. Done (below).
3. Reorganize the Settings screens by owner (the app's, and This Mac's server's). Done (below).
4. Move "Starts with" and "Work in" (`chat.newSession.*`) into the server's own `sessions.json`, so a host that starts a session without an app has its defaults, and add the app preference `server.startOnOpen`, which makes the app start This Mac's service only when it is on (on by default). Done (below).

### What step 2 did

**New session starts on the host of what is selected.**
A session selected in the sidebar gives its host; the `+` of a sidebar group and a project's "New session here" give that project's host.
With nothing selected the draft takes the last host a session was started on (the app preference `newSession.lastHost`, by host id).
If that host does not answer, the draft takes This Mac when it answers and else the first host that is connected (This Mac first, then the order the hosts were added).
If no host answers, the New session view says so in words and cannot send.
The rule is one pure function, `newSessionHost(selected:lastUsed:hosts:)` (`CarrierCore/Sessions/NewSessionHost.swift`), applied when the draft opens and when the hosts change.
The host select of the "Choose where to work" sheet, in New session mode, changes the host of that draft only; the draft resets its workspace, agents and options for the new host.
The host is remembered only when a session is actually started there.
Each draft owns its host (client, projects, health, ensure), and the command palette's draft is separate.

**Add project works only on This Mac.**
Settings › Projects (the header button and Watching) opens the shared sheet in Add-project mode with no host select, and it never talks to another host.
The same sheet in New session mode keeps its host select and acts on the chosen host through that host's client.
`ServerRegistry.select` is gone.

**The Projects page still lists the projects of other hosts.**
Gone are the "in use" words, the ordering of sections by in-use and "Switch to {host} first".
"New session here" goes to the project's own host, and is off only when that host does not answer or the folder is gone.
A remote project's detail page read and wrote through that host's own model and client: pin, tags, the new-session defaults, the icon image, Locate, Remove (and delete the folder), watch and unwatch, and the worktree remove and Clean up.
That was the remaining write to another host's `projects.json` that this decision rules out, and it was left open until the person decided: the page of a remote project is read-only (see [What changed after step 4](#what-changed-after-step-4)).

**Everything that was read from `ProjectsModel.shared` and `ModelCatalog.shared` is per host now.**
The sidebar group titles, the project tiles, the session menu and the palette use the projects of the session's or the project's host; the epics use This Mac's.
Step 2 read them by polling: This Mac's every 3 seconds, and the remote hosts' every 15 seconds for the whole app (rows only, not while a Projects page is open). [0081](0081-a-host-says-when-its-projects-change.md) replaced that: a host that says when its projects change is read on its notices and a 60 second safety read, and only a host that does not keeps the periodic read.
The model pickers use the catalog of their own host: the draft's, the project's, and This Mac's for the Sessions page.

**A session key is built from the host the start used,** and the command palette's start carries its host; palette project rows are per host.

**Attachments.**
A draft or a conversation whose host is not This Mac refused a file of this Mac with a sentence that names the host, and changing the draft's host dropped the files already attached.
The sessions of This Mac attached as before.
That was a stop-gap: a file is uploaded to its session's host now, see [Attachments](#attachments-after-step-4).

**Usage** read This Mac's host in this step, and so did the context-usage button of a remote session, which showed This Mac's account data (a known gap).
The button is per host now (see [What changed after step 4](#what-changed-after-step-4)); the Usage page is still This Mac's.

**What was deleted:** `ServerRegistry.active`, `activeIsLocal`, `address(for:)` and `select`; the `active` field of `servers.json` (an old file that still has the key loads and the key is dropped at the next write); `HostConnections.inUse` and `inUseId`; `AllSessions.inUse`; the default address of `SessionsClient`.

### What step 3 did

**The sidebar is by owner.**
A divider splits the sidebar: the server's side is above it and this app's is below.
Above the divider, top to bottom: the Server tile, first and alone; Remote Hosts, alone with no heading, right under it; Work (Providers, Sessions, Projects); Automation (Watching, Roles, Identities, Behavior, Engine).
Work and Automation are the pages whose settings the server of This Mac reads.
The Health page was removed (2026-12); a future Onboarding view checks the CLIs and permissions.
Remote Hosts is the app's own list of hosts, not the server's; it is under the Server tile because it is where the server's other hosts are.
Below the divider, with no heading: General, Appearance, Notifications, Keybindings, Dictation and Keep awake; then Workspace (Chat, Sidebar, Terminal); then System (Permissions, About, last).
A search finds a page's rows by the name of its heading too.

**The app's choices about starting This Mac's server are on the Server page,** in two groups after Version: Starting and stopping ("Start Carrier when the app opens", "Ask before stopping Carrier") and Programs (`carrier`, `node`, the `PATH` and "Look for the tools again").
They left the Engine page, which keeps the GitHub identity and the files of the engine.
The readiness banner and the badge that say what Carrier is missing moved with them (to the Server page), and the stopped-Carrier view's Open Settings asks for Server.
`stop.confirm` is read only by the menu's Stop Carrier; the Server page's Stop Server… always asks.

**"Ask before deleting a session" (`chat.confirmDelete`) is on the Chat page,** in a Sessions group, since the question is the app's; the Reset of Chat puts it back and the Reset of Sessions no longer does.

**A host's mute, hiding, color and icon stay where they are** (Remote Hosts and the host header of the sidebar): they are the app's choices about a host and are never sent to it.

### What step 4 did

**"Starts with" and "Work in" are the `newSession` object of the host's `sessions.json`:** `agent`, `model`, `effort`, `access` (option ids and values) and `workIn` (`baseFolder` or `newWorktree`).
"Start from" is `worktreeStart`, which was already there.
The five `chat.newSession.*` app preferences are deleted, with their readers and the app's copy of the file's text (`sessionAges(sessionsJSON:)`, `worktreeStart(sessionsJSON:)`, `idleClose(sessionsJSON:)`); nothing was migrated, so a person who had chosen a provider chooses it again.

**The read is a small request of its own, `getSessionsSettings`,** named as ADR 0074 names reads.
It answers the settings of `sessions.json` as the host reads them, a wrong value as its built-in default, and refuses with `config.problem` when the file is not valid at all.
It is not in `offers` because the defaults are not what a host offers: they are a choice of the person, read when a draft opens or the Sessions page shows, and no notice or revision was added since nothing keeps a copy that must be told to change.
The write is the existing `editSessionsSettings`, which now takes `newSession` (replaced whole, every field checked, a refusal that names `newSession.<field>`).

**The host applies them.**
A session started with no agent (`open`, a plan, or `carrier chat --workspace` without `--agent`) opens with the agent the file names, when it lists it and finds its program, else the first one found, and with its model, reasoning and access only when that agent offers them; a stale value is dropped, never refused, and what the client asked for wins.
The host does not apply `workIn` itself: a plan that names no worktree already says "the base folder", so the draft reads `workIn` and puts the worktree in the plan.

**A draft on another host reads that host's settings** (`SessionsDefaultsStore`, one entry per host), instead of This Mac's app preferences or a documented fallback, and so does the command palette's plan.
The Sessions page of Settings edits This Mac's through `editSessionsSettings` and reads it back through `getSessionsSettings`; its rows are off while that read fails.

**`server.startOnOpen` is a different thing from `engine.startOnOpen`:** the first starts the sessions service of This Mac when the app opens (on by default), the second starts the engine (off by default).
Both stay, in Starting and stopping on the Server page.
With the first off, the app only looks at the socket when it opens, and the service starts when a session is started on This Mac or Start is pressed.

### What changed after step 4

**The context-usage button of a session reads the usage of its own host.**
Each host connection keeps a `UsageStore` (`HostConnection.usage`), asked of that host's own `usage` command: the same request as before, with the `account` and `provider` it already answers, so the server did not change.
The session finds it from the host in its `host/id` key (`HostConnections.connection(for: key.host)?.usage`), and looks up the account that its host runs the session's agent on (`HostOffers.account(of:)`), so two hosts that both have an account called `claude` show their own numbers.
A usage limit that stops a turn asks the session's host again.
A host with a new address forgets what the old one said.
When the host does not answer, the popover says "The limits of {host} could not be read."; when it answers and has nothing for that account, "{host} has no limits to show for this account."; it never shows This Mac's numbers for another host's session.
For a session of This Mac the words are the ones it always had.
A session of another host has no Open Usage button, because the Usage page is This Mac's.
`AppUsage.store` is gone: the Usage page, the Providers page and the toolbar's Check again read `HostConnections.shared.thisMac.usage`, and `AppUsage` keeps only the refresher of that store.
The Usage page itself is not made host-aware: it keeps showing This Mac's quotas and consumption, whichever host the app is looking at, and its Sign in, Check again and price overrides are This Mac's.

**The page of a project of another host is read-only.**
Each host owns its `projects.json` (the same rule as for its settings), so the app no longer writes it from another machine: the person changes a remote project on that host, with `carrier config` or the app that runs there.
The page still lists and browses the project, shows its worktrees, disk and what the host watches, copies its path, and starts a New session here on that host; it opens with a notice that says where to change it, and every control that would write (Pin, name, icon, tags, Offer this project, Start with, Work in, Base branch, Actions, the Carrier switch, Remove, a worktree's Remove and Clean up) is off with the same words as its tooltip.
It is a pure state (`ProjectPageWrites`), so it is tested without the view.
Deleted because nothing reaches it any more: the folder browser of Locate on a remote host, deleting the folder of a project on a remote host (`deleteFolderOnHost`, `ProjectFolderDeleteResult`, the client's `deleteProjectFolder`, and the words for it) and the remote branches of the Remove dialog and of Stop watching.
The sessions service keeps its `deleteProjectFolder` and the other writes: `carrier config` and any other client of a host still use them.

**The host answers the reads that the Settings pages did on disk, and the app asks them.**
The sessions service has three reads where the Behavior, Watching, Roles, Identities and Providers pages read This Mac's files: `getEngineConfig` (`engine.json` as the engine loads it, with its defaults and a revision), `providers` with the editor's fields and who uses each account, and `listForgeAgents` (the Agent Forge bots by name, label and app id).
They are named as ADR 0074 names reads and no capability announces them.
The shapes are in [the spec](../../specs/server-front-door.md#what-is-done) (24), and the app's use of them is item 25 there.
The pages ask: one store for each read (`EngineConfigStore`, `ForgeAgentsStore`, and the providers store that already was), kept for each host, and the Settings pages draw from This Mac's.
A store asks when a page opens, when the app comes forward and after every save the app sends, and nothing polls the disk; a change made by hand on the host shows at the next of those.
A page built on a read never shows a value of an earlier one: a host that does not answer is "The sessions service is not answering" (with Start Server when it is This Mac's), and a file the engine would not load is its own `config.problem` words.
Whether Carrier is set up is `exists` of `getEngineConfig`, so `StartController` has no `engine.json` path.
The app deleted its readers of the files: `currentConfig()`, `currentSessionsConfig()`, `ProvidersFile`, `forgeRegistryPath`, `EngineConfig(json:)` and the `carrier doctor` process with its 90 second wait.
`getEngineConfig` is refused for a file the engine would not load, as a write is, and does not give a wrong value its default as `getSessionsSettings` does: the engine's schema has no fallback, and showing a default the engine does not run on would be wrong.
Nothing with a credential is returned: `engine.json` and `providers.json` hold none, the forge registry is read through an allowlist, and the server's token file is not read over the wire, since it is the way into the server and of This Mac by nature, so the Server page keeps reading it from disk.
The Server page's `carrier server status --json` and `launchctl`, and the sign-in that opens Terminal, stay local for the same reason: they are about This Mac's process and not about a configuration file.

### Attachments after step 4

A file dropped on a message box is sent to the host of that session, This Mac's own included, and the message names the path the host says.
The app no longer copies it into This Mac's Carrier folder, and nothing in the model code asks whether the host is this Mac.
That cost the 25 MiB limit nothing: through the Unix socket a file of that size takes about half a second, in 800 chunks.

Four requests, named as 0074 asks (a verb and the thing): `beginAttachment { name, size }` answers `{ attachment }`, `putAttachmentChunk { attachment, offset, data }` answers `{ received }`, `finishAttachment { attachment }` answers `{ path }` and `discardAttachment { attachment }` answers `{}`.
A chunk is at most 32 KiB of bytes, so its base64 request is about 43 KiB: a remote frame holds 64 KiB, and the Unix socket's 1 MiB line is never close.
The id is made by the host, the layout is the host's (`sessions/pending/<id>/<name>`, which `claimAttachments` already claims) and the app never builds a host path.
The host answers them from the connection itself, not from the controls, because an upload belongs to the connection that began it: when the connection closes, what is not whole is dropped (the remote client cannot leave a file half written), and a whole one waits in pending for its message, a `discardAttachment` or the day sweep.
A client that does not ask first is right: there is no capability to check (0069), and the app and the host are the same version.

The host refuses by allowlist and says why in words with a code: a name that is not a plain name (no separators, `..`, NUL or control characters, at most 255 bytes), an offset that is not what it has written, a chunk past the size said, a file over 25 MiB, more than four uploads open on a connection, and more than 1 GiB in pending (an open upload counted at its whole size).
The 25 MiB is the app's own limit, repeated in the host so a client that skips the app's check cannot fill the disk with one file.

Folders are not uploaded: a folder is still only its path, so it goes only to This Mac's host, and another host refuses it in words.
Uploading one would be the same requests with relative paths under one id and caps on count and size; it is left for when someone asks.

## Alternatives considered

A host picker in Settings, to choose which host a page edits.
It keeps a global "current host" under another name, makes every page answer for a machine that may be asleep, and has the app write configuration it does not own.
It also does not help the standalone server, which has no app to pick from.

Settings for any host (every page reads and writes whichever host is chosen).
The requests to read `engine.json`, the `sessions.json` settings and the forge bots do not exist, and a configuration written from a laptop to a server that other clients and the server's own engine read is a second writer for a file that has one.
It would need the whole configuration over the protocol first, and then the person still would not need it: the host has its own CLI and, when it has one, its own app.
What a person can still see of another host is its state, in that host's View sheet in Remote Hosts (read only, nothing written), which is not a Settings page.

Keeping the server in use only for New session.
That is the default nobody chose that 0075 set out to remove, and with several hosts at once it is the wrong default for most people.

## Consequences

With a remote host chosen anywhere, the Settings pages show and change This Mac's server, and the page says "This Mac" truthfully.
Someone who only uses remote hosts and has no server on This Mac sees the Settings of a server that is not running; each write says so, or runs `carrier config` on This Mac when the app has a `carrier`.
The Remote Hosts page lists the hosts and has no marker of which is "in use": there is none.
Since step 2, New session, the `+` of a group, the pickers and attachments name their own host, and Add project is This Mac's only; attachments are uploaded to that host.
The context-usage button of a session shows the usage of that session's account on that session's host, and the Usage page is still This Mac's.
The Projects page lists the projects of each host and writes only those of This Mac: the page of a remote project is read-only, so no client writes another host's `projects.json`.
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) and replaces the server in use of [0071](0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) and [0079](0079-a-host-says-its-own-models-and-accounts.md); step 2 edited them minimally, with a note where they name the server in use, and left their decisions as they were.
Detail, what is built and what is left: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).

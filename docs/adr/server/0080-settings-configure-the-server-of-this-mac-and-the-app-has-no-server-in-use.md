# 0080 - Settings configure the server of This Mac, and the app has no server in use

- Status: proposed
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
The pages of a host (Providers, Sessions, Projects, Watching, Roles, Identities, Behavior, Engine and Health) are pages of This Mac's server: they read and write through This Mac's host connection (`HostConnections.shared.thisMac`), whichever host the app is looking at.
When This Mac's server does not answer, a write is refused in words (or, as before, handed to `carrier config` on This Mac when the app has a `carrier` to run); it is never sent to a remote host and no client writes the configuration of another host.
Each host owns its own: its accounts, roles, behavior, projects and the settings of its sessions; the person edits a remote host's on that host (with `carrier config` or the app that runs there).

**The app has no server in use.**
Whatever acts on a row, a session or a project takes the host of that row, session or project (`SessionKey.host`, the project's host).
Whatever starts something (a New session, Add project, the `+` of a group, Usage) is given a host explicitly, by the person or by the thing it acts on.
Nothing reads a default host, and the `active` of `servers.json` and the registry's `select` go.

**What the app chooses about how it starts This Mac's server are app preferences, not host settings:** Start Carrier when the app opens, Ask before stopping, the `carrier` program and Look for the tools again.
The app starts, replaces and stops the sessions service of This Mac for This Mac, whether or not a remote host is the one being looked at; it never starts or replaces anything on a remote host.

It is done in steps, in this order:

1. Pin Settings and everything that configures or starts to This Mac, and take the in-use markers out of Remote Hosts. Editing or removing a host touches only its own connection.
2. Take the server in use out of New session, Add project, the `+` of the sidebar, `ProjectsModel.shared`, Usage, the model pickers and attachments, and delete `ServerRegistry.active`, `HostConnections.inUse` and the default address of `SessionsClient`.
3. Reorganize the Settings screens by owner (the app's, and This Mac's server's).
4. Move "Starts with" and "Work in" (`chat.newSession.*`) into the server's own `sessions.json`, so a host that starts a session without an app has its defaults.

## Alternatives considered

A host picker in Settings, to choose which host a page edits.
It keeps a global "current host" under another name, makes every page answer for a machine that may be asleep, and has the app write configuration it does not own.
It also does not help the standalone server, which has no app to pick from.

Settings for any host (every page reads and writes whichever host is chosen).
The requests to read `engine.json`, the `sessions.json` settings and the forge bots do not exist, and a configuration written from a laptop to a server that other clients and the server's own engine read is a second writer for a file that has one.
It would need the whole configuration over the protocol first, and then the person still would not need it: the host has its own CLI and, when it has one, its own app.

Keeping the server in use only for New session.
That is the default nobody chose that 0075 set out to remove, and with several hosts at once it is the wrong default for most people.

## Consequences

With a remote host chosen anywhere, the Settings pages show and change This Mac's server, and the page says "This Mac" truthfully.
Someone who only uses remote hosts and has no server on This Mac sees the Settings of a server that is not running; each write says so, or runs `carrier config` on This Mac when the app has a `carrier`.
The Remote Hosts page lists the hosts and has no marker of which is "in use": there is none.
Until step 2 lands, New session, Add project, the `+` of a group, Usage and the pickers of those places still follow the server in use, and the Projects page still reads and writes the projects of each host it lists (a write to another host's `projects.json`, which this decision rules out and step 2 or 3 removes).
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) and replaces the server in use of [0071](0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) and [0079](0079-a-host-says-its-own-models-and-accounts.md); none is edited.
Detail, what is built and what is left: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).

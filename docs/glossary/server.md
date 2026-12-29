# Server

**Server** - What runs on one machine and keeps the work and its state for the front-ends: its services (the engine, the sessions service and, later, a terminal host) and the way in for a front-end on another machine. It has an id that stays the same across restarts, which `GET /info` of the remote connection gives.
It is what `carrier server` opens a door to, not one process: the services stay processes of their own ([0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
_Avoid_: backend, daemon (each service is its own process). The app's screens say host (Remote Hosts, the host select) for a server the person can choose, see Remote host.

**Service** - A process of the server that owns one kind of work and its state and has its own Unix socket: the engine ([control socket](orchestration.md)), the sessions service ([Sessions service](sessions.md), formerly the chat host, [0070](../adr/server/0070-the-chat-host-is-the-sessions-service-and-everything-is-renamed-at-once-with-no-compatibility.md)) and, later, a terminal host.
A service takes lines and answers lines; it never knows how they arrived.
_Avoid_: component, module (it is a process), microservice.

**Connection type** - The way a front-end reaches a server, with how it reaches (a path, a URL, a tunnel) and how it proves who is asking (the file's mode, a token, a key). There are two, local and remote; SSH would be a third.
_Avoid_: protocol (that is what is said over it).

**Local connection** - How a front-end on the server's own machine reaches a service: its Unix socket, protected by the file's permissions, with no token. It is what the app and the CLI use.
_Avoid_: IPC, local transport.

**Remote connection** - How a front-end on another machine reaches a server: a WebSocket that `carrier server` opens on a loopback or Tailscale address, with a token in `Authorization: Bearer` or, from an own device, with none ([0072](../adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)), joined to a service's socket with the protocol untouched, one JSON message per frame. A browser is refused.
_Avoid_: front door, gateway, proxy, API.

**Transport** - In the app, what carries the JSON messages of one connection type, in order and both ways, and knows nothing of what they say: `UnixTransport` for the local connection, `WebSocketTransport` for the remote one. It is one part of a connection type: how it reaches the server.
_Avoid_: channel, socket (a WebSocket is not one of the file kind).

**Service connection** - In the app, one open connection to a service of a server, over any transport: it reads the hello, refuses a protocol the app does not speak and gives each reply to the request that waits for it. It does not know which transport is under it or which service is on the other side.
_Avoid_: client (the typed clients above it are those), session (that is a chat session).

**Host connection** - In the app, what keeps one registered host: a client bound to that host's address and no other, what the host last answered (connected, cannot reach it, token refused, sessions service down, older) and its sessions as of the last read. There is one for This Mac, over the local connection, and one for each remote host, over the remote connection, all at the same time ([0075](../adr/server/0075-the-app-keeps-a-connection-to-every-host-at-once.md)). A host that fails does not slow another, and the app starts nothing on a remote one.
_Avoid_: session (that is a chat session), link, socket, server in use (retired: there is no default host).

**This Mac's server** - The server on the Mac the app runs on, the only one the app's Settings configure: Providers, Sessions, Projects, Watching, Roles, Identities, Behavior and Engine read and write through This Mac's host connection, whichever host the app is looking at, and a write that This Mac's server cannot take is refused in words, never sent to a remote host. Each host owns its own configuration (accounts, roles, behavior, projects, the settings of its sessions) and the app has no client that writes another host's. What the app chooses about how it starts it (Start Carrier when the app opens, Ask before stopping, the `carrier` program, Look for the tools again) is an app preference. It replaces the retired **server in use**, the default host that whatever had no host of its own read from; nothing is a default host now, and what has a row, a session or a project takes that one's host ([0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md), [the hand-off](../specs/server-front-door.md)).
_Avoid_: server in use, active host, current server, backend.

**New session host** - The host a draft of New session starts on, chosen when the draft opens by one rule: the host of what is selected in the sidebar (a session, a group's + or a project's New session here), else the last host a session was started on, else This Mac, else the first connected host; the person can change it in the sheet that chooses where to work, for that draft only ([0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).
_Avoid_: server in use, default host, current host.

**Session key** - What names a session in the app: the host that owns it (`this-mac` or the id of a remote host) and the id that host gave it, stored as `host/id`. A session id is unique only for the service that gave it, so two hosts can hold the same one; everything the app keeps by session (what was seen, pinned or snoozed, terminals, the selection) is kept by key, and the client that owns a session is found from it, never from the server in use ([0077](../adr/server/0077-a-session-is-named-by-its-host-and-its-id.md)). An id stored without a host is a session of This Mac.
_Avoid_: session id (that is the host's half of it), composite id.

**Offers** - What a host says it can run, which is the host's own and not the app's: its chat agents and its accounts with their name, display name, label, icon, color and whether its program was found, and the models of a harness as a role names them (`harnessModels`, today Antigravity's), with a revision, a digest of what decides the answer, so the app drops one host's offers only when that host's revision changes ([0079](../adr/server/0079-a-host-says-its-own-models-and-accounts.md), and [0084](../adr/server/0084-the-models-of-antigravity-that-a-role-names-come-from-the-host-even-now-that-the-chat-serves-antigravity.md) for the models of Antigravity). Asking launches nothing. A session is drawn with the offers of its own host.
_Avoid_: capabilities (a host lists none: it answers all of its requests), catalog.

**Host color** - One of the 15 fixed named colors (`HostColor`) the person gives a host in the sidebar, kept by this app by host id and not in `servers.json`; with it the host's header is tinted and its glyph takes the color, and Settings › Sidebar › Host color can tint the whole host. The host's icon is the one Remote Hosts edits ([0078](../adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md)).
_Avoid_: account color (that is `AccountColor`, the vocabulary of `providers.json`, which hosts do not extend), theme.

**Host problem card** - What the sheet that chooses where to work shows under the heading of a host whose projects could not be read, instead of its list: the one state of a host that runs a different Carrier version than the app, "Can't reach host" for one that does not answer and "Couldn't read projects" with the host's own words for any other refusal, each with one sentence and one button (`HostReadProblem`, `HostProblemCard`).
_Avoid_: error banner, warning line.

**This Mac** - The server on the Mac the app runs on, always in the list of servers and reached by the local connection, with no token. Only for a server on this Mac, and never for a remote host, does the app offer what is of the Mac by nature: a folder dragged from Finder, a project's icon image, the Trash and Reveal in Finder.
_Avoid_: localhost, local host, local server (Settings' Server page says "Local server" for its state line only).

**Remote host** - A server on another Mac that the person added to the app (a name, an address, an optional token and an icon; the token, when there is one, is kept in the Keychain), listed in Settings › Remote Hosts and in the project sheet's host select, reached by the remote connection. In code the same word also names the sessions service's side of the requests (`SessionsHost`).
_Avoid_: remote server, peer, node.

**Allowed host** - A host that a server may use for its agents, because the person said yes when a message first named it with `@`: the server keeps its address, its id and its token, and only in that direction ([0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).
A linked host (Remote host) is the app's; an allowed one is a server's.
_Avoid_: trusted host, paired host, peer.

**Folder browser** - The app's own page for choosing a folder on a host, drawn from `listDirectory` instead of the system's open panel, so it works the same for This Mac and a remote host. Open a folder… and every Choose… of the project sheet use it.
_Avoid_: file picker, open panel (that is the system's, and is only for what is of this Mac).

**Own device** - A device on the tailnet that has no tags and belongs to the same Tailscale user as the machine the server runs on, which Tailscale itself says (`tailscale whois`). The remote connection lets it in with no token; any other device, and any client that arrives by loopback or through an SSH tunnel, needs the token ([0072](../adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)).
_Avoid_: trusted device, paired device (nothing is paired), peer.

**Device** - What is at the other end of a remote connection, known by its id and name in Tailscale; the clients of every SSH tunnel are one device with no name, since nothing tells them apart. A server lists the ones connected and the ones seen in the last seven days ([0109](../adr/server/0109-a-device-is-blocked-by-a-list-on-the-servers-machine-and-the-token-can-be-renewed.md)).
_Avoid_: client (that is the program), node, peer.

**Blocked device** - A device the person keeps out of one server: it is refused even with the token and even when it is an own device, until it is allowed again. It is not a defence against a stolen device, which has to be removed from Tailscale.
_Avoid_: banned, revoked (there is no credential of its own to revoke), disconnected (it would come back).

**Login job** - The launchd job of the user that `carrier server install` makes: it starts the server at login and again after a crash, and a clean stop stays stopped until the next login or `carrier server start`. A server it keeps is supervised; one started by hand is not ([0073](../adr/server/0073-the-server-starts-at-login-through-a-launchd-job-that-restarts-it-only-after-a-crash.md)).
_Avoid_: daemon, service (a service is a process of the server), startup item, login item (that is an app's).

**Server code** - A QR code that a server shows (`carrier server status`, Settings › Server) with the address of its remote connection, and the token when the device is not an own device, so a phone adds the server by scanning it instead of typing.
_Avoid_: pairing code (nothing is paired), invite.

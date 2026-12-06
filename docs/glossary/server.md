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
_Avoid_: session (that is a chat session), link, socket, server in use (that is only the default host).

**Server in use** - The default host: the one server the app shows sessions, projects, folders and GitHub state from, and sends every change to, for whatever has no host of its own yet (New session's first choice, Settings). It is This Mac's until the person chooses another in Remote Hosts or with the chip of the project sheet. It is no longer how the app reaches a host, since each host has its own host connection, and it goes when each of those places has a host of its own ([0071](../adr/server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md), [0075](../adr/server/0075-the-app-keeps-a-connection-to-every-host-at-once.md), [the hand-off](../specs/server-front-door.md)).
_Avoid_: active host, current server, backend.

**This Mac** - The server on the Mac the app runs on, always in the list of servers and reached by the local connection, with no token. Only when it is the server in use does the app offer what is of the Mac by nature: a folder dragged from Finder, a project's icon image, the Trash and Reveal in Finder.
_Avoid_: localhost, local host, local server (Settings' Server page says "Local server" for its state line only).

**Remote host** - A server on another Mac that the person added to the app (a name, an address, an optional token and an icon; the token, when there is one, is kept in the Keychain), listed in Settings › Remote Hosts and in the project sheet's host select, reached by the remote connection. In code the same word also names the sessions service's side of the requests (`SessionsHost`).
_Avoid_: remote server, peer, node.

**Folder browser** - The app's own page for choosing a folder on the server in use, drawn from `listDirectory` instead of the system's open panel, so it works the same for This Mac and a remote host. Open a folder… and every Choose… of the project sheet use it.
_Avoid_: file picker, open panel (that is the system's, and is only for what is of this Mac).

**Own device** - A device on the tailnet that has no tags and belongs to the same Tailscale user as the machine the server runs on, which Tailscale itself says (`tailscale whois`). The remote connection lets it in with no token; any other device, and any client that arrives by loopback or through an SSH tunnel, needs the token ([0072](../adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)).
_Avoid_: trusted device, paired device (nothing is paired), peer.

**Login job** - The launchd job of the user that `carrier server install` makes: it starts the server at login and again after a crash, and a clean stop stays stopped until the next login or `carrier server start`. A server it keeps is supervised; one started by hand is not ([0073](../adr/server/0073-the-server-starts-at-login-through-a-launchd-job-that-restarts-it-only-after-a-crash.md)).
_Avoid_: daemon, service (a service is a process of the server), startup item, login item (that is an app's).

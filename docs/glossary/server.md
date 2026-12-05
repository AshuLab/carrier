# Server

**Server** - What runs on one machine and keeps the work and its state for the front-ends: its services (the engine, the sessions service and, later, a terminal host) and the way in for a front-end on another machine. It has an id that stays the same across restarts, which `GET /info` of the remote connection gives.
It is what `carrier server` opens a door to, not one process: the services stay processes of their own ([0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
_Avoid_: backend, daemon (each service is its own process). The app's screens say host (Remote Hosts, the host chip) for a server the person can choose, see Remote host.

**Service** - A process of the server that owns one kind of work and its state and has its own Unix socket: the engine ([control socket](orchestration.md)), the sessions service ([Sessions service](sessions.md), formerly the chat host, [0070](../adr/server/0070-the-chat-host-is-the-sessions-service-and-everything-is-renamed-at-once-with-no-compatibility.md)) and, later, a terminal host.
A service takes lines and answers lines; it never knows how they arrived.
_Avoid_: component, module (it is a process), microservice.

**Connection type** - The way a front-end reaches a server, with how it reaches (a path, a URL, a tunnel) and how it proves who is asking (the file's mode, a token, a key). There are two, local and remote; SSH would be a third.
_Avoid_: protocol (that is what is said over it).

**Local connection** - How a front-end on the server's own machine reaches a service: its Unix socket, protected by the file's permissions, with no token. It is what the app and the CLI use.
_Avoid_: IPC, local transport.

**Remote connection** - How a front-end on another machine reaches a server: a WebSocket that `carrier server` opens on a loopback or Tailscale address, with a token in `Authorization: Bearer`, joined to a service's socket with the protocol untouched, one JSON message per frame. A browser is refused.
_Avoid_: front door, gateway, proxy, API.

**Transport** - In the app, what carries the JSON messages of one connection type, in order and both ways, and knows nothing of what they say: `UnixTransport` for the local connection, `WebSocketTransport` for the remote one. It is one part of a connection type: how it reaches the server.
_Avoid_: channel, socket (a WebSocket is not one of the file kind).

**Service connection** - In the app, one open connection to a service of a server, over any transport: it reads the hello, refuses a protocol the app does not speak and gives each reply to the request that waits for it. It does not know which transport is under it or which service is on the other side.
_Avoid_: client (the typed clients above it are those), session (that is a chat session).

**Server in use** - The one server the app shows sessions, projects, folders and GitHub state from, and sends every change to. It is This Mac's until the person chooses another in Remote Hosts or with the chip of the project sheet; there is one at a time for now, several at once is the next stage ([0071](../adr/server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md), [the hand-off](../specs/server-front-door.md)).
_Avoid_: active host, current server, backend.

**This Mac** - The server on the Mac the app runs on, always in the list of servers and reached by the local connection, with no token. Only when it is the server in use does the app offer what is of the Mac by nature: a folder dragged from Finder, a project's icon image, the Trash and Reveal in Finder.
_Avoid_: localhost, local host, local server (Settings' Server page says "Local server" for its state line only).

**Remote host** - A server on another Mac that the person added to the app (a name, an address, a token and an icon; the token is kept in the Keychain), listed in Settings › Remote Hosts and in the host chip's menu, reached by the remote connection. In code the same word also names the sessions service's side of the requests (`SessionsHost`).
_Avoid_: remote server, peer, node.

**Folder browser** - The app's own page for choosing a folder on the server in use, drawn from `listDirectory` instead of the system's open panel, so it works the same for This Mac and a remote host. Open a folder… and every Choose… of the project sheet use it.
_Avoid_: file picker, open panel (that is the system's, and is only for what is of this Mac).

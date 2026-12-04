# 0068 - The server is layered into protocol, connection and services, and a front-end reaches it locally or remotely

- Status: proposed
- Date: 2026-12-04

## Context

[0005](../app/0005-engine-independent-of-the-macos-app.md) made the engine a process of its own that a front-end reaches through a Unix socket, and [0013](../sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) gave the chat host its own process, state and socket.
Both speak the same newline-delimited JSON, and both are reached only from the machine they run on.

The owner wants the same front-end to work from another machine, over Tailscale, against a server that keeps the work and the state (the sessions, the engine and, later, the terminals), and wants to add other ways to reach that server later without rebuilding what is behind it.

The code does not separate that yet.
`control/server.ts` and `chat/server.ts` each open their own Unix socket, split lines, bound their length and set the umask, in the same code written twice, and each defines its protocol (request schemas, capabilities, refusals) in the same file.
`socketPathFits`, `Hello` and `refused` live in the engine's file, and the chat host, the doctor and the CLI import them from there.
On the app's side `ControlClient.swift` opens `AF_UNIX` and builds the requests in one type.

A spike ([#1827](https://github.com/AshuLab/carrier/pull/1827)) added a way in for a front-end on another machine, `carrier server`, kept apart and knowing nothing of the services' requests.
It showed that the boundary can be clean, and made visible that the rest is not.

## Decision

The **server** is what runs on one machine: its **services** (the engine, the chat host and, later, a terminal host), each its own process with its own state and its own Unix socket, and the way in for a front-end on another machine.
A server has an id that stays the same across restarts.
We keep the services separate processes: the engine can be off while sessions run, and the chat host keeps its own database.

A front-end reaches a server through a **connection type**, chosen by where the front-end is:

- the **local connection**, for a front-end on the server's machine: the service's own Unix socket, protected by the file's permissions, with no token. It is what the app and the CLI use today and it does not change;
- the **remote connection**, for a front-end on another machine: a WebSocket that `carrier server` opens, which joins the client to a service's socket. One JSON message is one text frame on that side and one line on the other, and the protocol passes through untouched. It needs a token, listens only on loopback or Tailscale addresses, and refuses a browser.

A connection type has two parts: how it reaches the server (a path, a URL, a tunnel) and how it proves who is asking (the file's mode, a token, a key).
Both live in the connection, never in a service.
Another way to reach the server, SSH for example, is a new connection type: a new folder under `connection/` and an entry a front-end can choose, with no change to a service or to the protocol.

The code is split into four layers, and a layer knows only the ones below it:

```text
src/protocol/       what is said: the hello, refusals and their codes, capabilities, versions, limits
src/connection/     how it travels, on the server's side
  local/              the Unix listener and the line framing every service shares
  remote/             `carrier server`: the WebSocket joined to a service's socket
  access/             the token, the server id, the allowed addresses
src/control, src/chat, ...   services: the schemas of their requests and what answers them
src/terminal/cli    a front-end, with the app (macos/) and the web front-end to come
```

The rules:

- A service never imports `net`, `http` or `ws`: it is handed a connection that speaks lines.
- A connection never reads a request: it carries bytes or messages, and what they mean is the service's.
- The protocol knows no service and no connection.
- Nothing outside `src/protocol` defines the shape of a hello, a refusal or a capability.
- A front-end reads the connection type from its configuration and does not branch on it elsewhere.

On the app's side the same cut: the protocol (requests and replies), the transports (a local one on `AF_UNIX`, a remote one on a WebSocket) behind one channel of ordered JSON messages, and, later, the registry of servers a person knows.
No shared interface is written before a second implementation needs it: the app gets its channel when the remote connection arrives, and a service takes a duplex of lines.

Who is asking is settled by the connection, what they may do is not: a token is full control of the machine, and a permission per request is a decision for later.

The move happens in steps, each a commit of its own that changes no behavior and is checked by the suite that exists:

1. this record and the terms in the glossary;
2. the hello, the reply, `refused` and the version go to `src/protocol/`;
3. the Unix listener both servers repeated, with `socketPathFits`, goes to `connection/local/` and both servers use it, each keeping how it schedules requests (the engine starts each when it arrives and orders only the replies, the chat host runs them one after another);
4. the spike's `src/gateway` goes to `connection/remote/` and `connection/access/`;
5. in the app, `ControlClient` is replaced by transports and a connection over them, call site by call site ([0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md));
6. then the terminal host as a third service, supervision of the services (`carrier server start|stop|status`) and the registry of servers, each with its own record.

## Alternatives considered

One server process that holds the engine, the sessions and the terminals as modules.
It is simpler to supervise and gives one door.
It ties their lifetimes together, against [0005](../app/0005-engine-independent-of-the-macos-app.md) and [0013](../sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) (the engine stopped on purpose while sessions run, the chat host's own database), and one fault takes all of it down.

A network listener inside each service.
It was the first spike: two ports, two authentications, and every service learning about the network.
The way in for a remote front-end is one place instead.

A raw TCP port with lines, without WebSocket.
It is less code and has no new dependency, and it works for the macOS app.
A browser or a phone cannot open it, the token cannot ride in a standard header, and Tailscale Serve cannot front it.
We take WebSocket, which Swift has natively, and the `ws` package on the Node side, since Node has a WebSocket client but no server.

An SSH tunnel as the only remote way.
It needs an SSH server on the machine that holds the work, and as far as we know Tailscale's own SSH server is not offered on macOS.
It stays possible as another connection type.

Layers named by their technology (a Unix transport, a WebSocket transport).
They stop being true the day the local one is something else or the remote one rides a tunnel.
Local and remote say what a person sees and stay true.

A shared event store with one sequence across the server, as a way to reconnect.
The chat host already numbers its events per session and the engine per execution, and a front-end already resumes from them.
Reconnecting is a later record, on those.

## Consequences

A new way to reach the server touches one folder, and the services and the protocol are the same for every front-end.
The network's security sits in one place, and a service can be tested with no socket at all.
The local connection stays the simplest and quickest: no port, no token.

The two servers that are most critical to Carrier are refactored (steps 2 and 3), with the suite as the safety net, and each step is a commit of its own so the diff can be read one at a time.

A token is full control and there is one per server, so before a second person or device it has to become a token per client that can be revoked.
Nothing here decides how a front-end reconnects without losing events, or how a terminal lives on the server: those are the records that follow.

The words are fixed in [the server glossary](../../glossary/server.md), and the glossary stops using "front door" and "gateway".

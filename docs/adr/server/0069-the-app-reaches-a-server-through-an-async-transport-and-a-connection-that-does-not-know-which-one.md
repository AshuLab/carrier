# 0069 - The app reaches a server through an async transport and a connection that does not know which one

- Status: accepted; amended in part by [0125](0125-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md): a server the person allows keeps the token of another
- Date: 2026-12-04

## Context

[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) fixed the server's side: a local connection (Unix socket) and a remote connection (WebSocket), both carrying the same newline-delimited JSON.
Its fifth step is the app's side, and the owner asked for the best path, not the one most compatible with what exists.

Today the app has one `ControlClient`: a blocking POSIX `AF_UNIX` client that connects, reads the hello, builds each request as a string and waits for the reply on the calling thread.
Fourteen call sites open it from a global path (`controlSocketPath()`, `chatSocketPath()`), and the lifecycle code (starting and replacing the engine, the chat host) assumes the processes are on this machine.
A WebSocket cannot be wrapped in that shape without hiding a blocking wait on a thread, a second timeout model and a second way to fail.

## Decision

The app's connection code is three layers, and a layer knows only the ones below it.

- **Transport** (`CarrierCore/Connection/Transport`): carries whole JSON messages, in order, both ways, and knows nothing of what they mean.
  It is async: `send(_:)`, `messages` as an `AsyncThrowingStream` of one message per element, and `close()`; a task that is cancelled stops waiting.
  `UnixTransport` keeps the POSIX socket (a missing socket fails at once, a path that does not fit is refused), reading on its own thread and handing messages to the stream.
  `WebSocketTransport` is `URLSessionWebSocketTask` with `Authorization: Bearer`, one message per text frame.
- **Connection**: an actor over one transport.
  It reads the hello, refuses a protocol the app does not speak (`protocolMatch` stays the one place that says so), keeps the version, numbers the requests and gives each reply to the call that waits for it by `id`, with a timeout per request and a failure for every pending call when the transport ends.
  There is no list of requests a host announces and no check before one: every host runs the same version as the app, and a host that answers with another protocol or Carrier version is one state, "this host runs a different Carrier version", decided once from the hello.
  The engine answers in order and the chat host serially, and the connection does not depend on either: it correlates by `id`.
- **Typed clients** (`ChatClient`, `EngineClient`): one method per request, encoding and decoding with `Codable`, over a connection.
  Nothing outside them builds a request.

A **server** the app knows is a record: a name, a connection type (local or remote) and, for a remote one, a URL and a token kept in the Keychain.
The type is what the person configured, never detected from the machine: the app has a built-in server, "This Mac", that is local, and a person adds remote ones.
A call site asks the active server for a client and never learns which transport is under it.
(Step 2 of [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) removed this: the caller names its host.)
The code that starts, replaces or stops processes is only for a local server; for a remote one the app shows what the server says and does not touch its processes.

The move is by slice, each its own commit: the transports and the connection with tests, then the chat path (`ChatLink`, `SocketChatHost`, `ChatHostRequests`), then the registry and the screen to add a server, then the engine side and the remaining call sites.
`ControlClient` is deleted when the last call site is moved, and no adapter that keeps it alive is written.

## Alternatives considered

An adapter that makes the WebSocket look like the blocking `ControlClient`.
It touches nothing else, and it keeps a blocked thread per request, a second timeout model and every call site tied to a path.
It is the compatible path, not the right one.

Network.framework for both transports.
It is one API, but a missing or stale Unix socket waits and retries instead of failing at once, which the app relies on to tell that the host is not running (the reason `ControlClient` is POSIX).
The Unix transport stays POSIX.

A third-party WebSocket or JSON-RPC library.
`URLSessionWebSocketTask` is native and enough for text frames and headers; the protocol is ours and small.

Detecting that a server is local by trying the Unix socket first.
It makes the same configuration behave in two ways depending on the machine and hides which door the app is using.
The type is configuration.

## Consequences

A new way to reach a server (SSH, a tunnel) is a new transport and a case of the connection type, with no change to the connection or to the clients.
Requests become typed and testable against a transport that is a plain in-memory pair, with no socket.
Every call site changes, which is the cost, and why it goes by slice with the suite at each step.

Polling stays as it is in the first slices (`ChatLink`, `EngineLink`); a pushed event stream over the remote connection and reconnecting without losing events are records of their own.
A token in the Keychain is full control of the server, as in 0068, until there is one per client.

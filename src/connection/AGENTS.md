# src/connection

How a front-end reaches a server, on the server's side ([0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
A connection carries lines or messages and never reads a request: what one asks, and in what order the replies leave, is the service's.
It imports the protocol and no service.

## Files

- `local/listener.ts`: the local connection, the Unix socket of a service. It opens the socket (mode 0600), sends the hello, cuts the stream into lines, enforces the longest line and tells the service when a client leaves. A service hands it `connect(connection)`, which returns what it does for that client, and sees a `LineConnection`, never the socket.
- `local/socket-path.ts`: the 103-byte limit of a Unix socket's path, measured in bytes.

Rules:

- A service never imports `net`, `http` or `ws`: it is handed a connection.
- How requests are scheduled stays in the service, because it differs by design: the engine starts every request when it arrives and orders only the replies (a slow one waits on GitHub), and the chat host runs them one after another (a slow `open` must finish before the next).
- A path that does not fit is the caller's policy: the engine warns and goes on without its socket, the chat host refuses to start.

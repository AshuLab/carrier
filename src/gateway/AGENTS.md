# src/gateway

The server's remote connection, `carrier server`: one WebSocket port that checks a token and joins a client to the engine's or the chat host's Unix socket.
A client on the same machine never comes through here, it opens the Unix socket itself; the two are the local and the remote connection ([glossary](../../docs/glossary/server.md)).
This folder is on its way to `src/connection/remote/` and `src/connection/access/`, the layout of [0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md); until that step it stays here.
It is a router and nothing else: it starts neither service, keeps no state but its token and its id, and the sockets' protocols pass through untouched (one JSON message per text frame on this side, one line on the other).
The requests, the status codes and the frame rules are at the top of `gateway.ts` and for people in [the CLI page](../../docs/cli.md#server-remote-connection).

## Files

- `gateway.ts`: the HTTP server (`GET /info`), the upgrade to a WebSocket, and the join of a WebSocket to a socket with its heartbeat and backpressure. `serviceNames` is what a client can ask for (an allowlist: the name picks a socket path, never builds one).
- `address.ts`: `--listen`: loopback or Tailscale (100.64.0.0/10) only.
- `identity.ts`: the token and the server id, created once, mode 0600; a file that holds something else is an error, never overwritten.

Rules:

- Authentication comes before everything else, so a wrong token is a 401 whatever the path says, and an unknown path tells nothing to a client without the token.
- A request with an `Origin` is a browser and is refused: a page must never be able to drive this machine.
- A new service is a name in `serviceNames` and a socket path in `ServiceSockets`; nothing else in the gateway knows what a service says.
- The gateway does not read a connection's requests, so authorization per request is not its job: a token is full control of the machine.
- Another way to reach the server (SSH, say) is a new way of getting a connection to this one or to the Unix socket, not a change to what flows after it.

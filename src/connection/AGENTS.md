# src/connection

How a front-end reaches a server, on the server's side, and how a server reaches another one ([0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)); the words are in [the glossary](../../docs/glossary/server.md).
A connection carries lines or messages and never reads a request: what one asks, and in what order the replies leave, is the service's.
It imports the protocol and no service.

- `local/`: the local connection, for a front-end on the server's machine.
- `remote/`: the remote connection, for a front-end on another machine, `carrier server`.
- `access/`: who may use the remote connection and which addresses it listens on.
- `outbound/`: the other end of the remote connection, for a server that uses another host ([0120](../../docs/adr/server/0120-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).

## local

- `listener.ts`: the Unix socket of a service. It opens the socket (mode 0600), sends the hello, cuts the stream into lines, enforces the longest line and tells the service when a client leaves. A service hands it `connect(connection)`, which returns what it does for that client, and sees a `LineConnection`, never the socket.
- `socket-path.ts`: the 103-byte limit of a Unix socket's path, measured in bytes.

How requests are scheduled stays in the service, because it differs by design: the engine starts every request when it arrives and orders only the replies (a slow one waits on GitHub), and the sessions service runs them one after another (a slow `open` must finish before the next).
A path that does not fit is the caller's policy: the engine warns and goes on without its socket, the sessions service refuses to start.

## remote

One WebSocket port that checks a token and joins a client to the engine's or the sessions service's Unix socket.
A client on the same machine never comes through here, it opens the Unix socket itself.
It is a router: it starts nothing of its own accord, and when a client asks for the sessions service and it is not running it asks `carrier sessions-host` to start (the `start` option of `startGateway`, one start at a time), never the engine; keeps no state but its token and its id, and the sockets' protocols pass through untouched (one JSON message per text frame on this side, one line on the other).
The requests, the status codes and the frame rules are at the top of `gateway.ts` and for people in [the CLI page](../../docs/cli.md#server-remote-connection).

- `gateway.ts`: the HTTP server (`GET /info`), the upgrade to a WebSocket, and the join of a WebSocket to a socket with its heartbeat and backpressure. `serviceNames` is what a client can ask for (an allowlist: the name picks a socket path, never builds one).

- Authentication comes before everything else, so a wrong token is a 401 whatever the path says, and an unknown path tells nothing to a client without the token. The token is not the only way in: the `device` option says which device a connection is, and the owner's own Tailscale device gets in without it (`deviceLookup` in `access/tailscale.ts`: a tailnet address, untagged, same user as this machine's Tailscale, asked of `tailscale whois`, kept 30 s). A loopback or tunnelled client, or one from this machine's own address, never passes it: it takes the token.
  The command line hangs now and then, so a check gets a short try and a longer one; still unanswered, it is never kept, it lets nobody in without the token, and the caller gets a 503 and not a 401.
  It runs with `TAILSCALE_BE_CLI=1`, or the binary inside the Mac app tries to open the app and exits 0 with no answer.
- A request with an `Origin` is a browser and is refused: a page must never be able to drive this machine.
- A new service is a name in `serviceNames` and a socket path in `ServiceSockets`; nothing else in the gateway knows what a service says.
- The gateway does not read a connection's requests, so authorization per request is not its job: a token is full control of the machine.
- Another way to reach the server (SSH, say) is a new way of getting a connection to this one or to the Unix socket, not a change to what flows after it: a new folder beside `remote/`.

## outbound

- `remote-socket.ts`: `GET /info`, then the WebSocket to the other host's sessions service, with its heartbeat (ADR 0111) and why it cannot be had (`HostUnreachable`).
  Plain `ws://` goes only where `CarrierCore`'s `serverURL` lets it, and no error carries the token.
  It runs under Node and under Bun, whose `ws` does not tell the status of a refused upgrade, so `/info` is asked again.

## access

- `address.ts`: `--listen`: loopback or Tailscale (100.64.0.0/10) only.
- `listen.ts` (`--listen tailscale` waits for Tailscale and resolves to its address) and `launchd.ts` (the login job of `carrier server install`: `RunAtLoad`, `KeepAlive` only after a crash, so `server stop` stays stopped; it can say where the job listens and which process launchd runs for it).
- `identity.ts`: the token and the server id, created once, mode 0600; a file that holds something else is an error, never overwritten, except by `renewServerToken`, on the person's word.
- `access-files.ts`: the blocked devices and the token as the running server holds them, read again each second; a read that fails keeps the last ones.
- `devices.ts`: who connected and when, and the blocked devices ([0109](../../docs/adr/server/0109-a-device-is-blocked-by-a-list-on-the-servers-machine-and-the-token-can-be-renewed.md)). Each file has one writer (the running server, or a command of this machine), and no request of the remote connection may read or change either.

Rules for all of it:

- A service never imports `net`, `http` or `ws`: it is handed a connection.
- Nothing here imports a service or a front-end.

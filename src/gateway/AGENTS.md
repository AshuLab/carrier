# src/gateway

The server's front door, `carrier server`: one TCP port that checks a token and joins a client to the engine's or the chat host's Unix socket.
It is a router and nothing else: it starts neither service, keeps no state but its token and its id, and the sockets' protocols pass through untouched.
The wire steps (auth, the `gateway` line, `connect`) are described at the top of `gateway.ts` and for people in [the CLI page](../../docs/cli.md#server-front-door).

## Files

- `gateway.ts`: the listener and the three steps; `serviceNames` is the list of what a client can ask for (an allowlist: the name picks a socket path, never builds one).
- `lines.ts`: reads one bounded line from a socket with a timeout and hands back what followed it in the same chunk, so a client that sends its steps without waiting loses nothing.
- `address.ts`: `--listen`: loopback or Tailscale (100.64.0.0/10) only.
- `identity.ts`: the token and the server id, created once, mode 0600; a file that holds something else is an error, never overwritten.

Rules:

- A client that fails any step is closed with no reply, so a wrong token and a malformed line look alike.
- A new service is a name in `serviceNames` and a socket path in `ServiceSockets`; nothing else in the gateway knows what a service says.
- The gateway does not know a connection's requests, so authorization per request is not its job: a token is full control of the machine.

# src/protocol

What a service says to a front-end, whatever connection carries it ([0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)): the hello, the reply, the refusal with its code and the version.
It knows no service's requests and no way a message travels.
The requests of the engine are in `src/control`, the sessions service's in `src/sessions`.

## Files

- `messages.ts`: `Hello`, `Reply`, `refused` and `ConnectedDevice`, the gateway's first line. A hello's `capabilities` are plain strings here; each service types its own list.
- `client.ts`: the other side of a `Reply`: `requestTable` gives each one to the request that waits for it, and `RequestRefused`. The control client and the client of another host use it.
- `version.ts`: the installed package's version, which both hellos carry.

Rules:

- Nothing here imports a service, a connection or the front-ends.
- A new shape every service shares (a kind of message, a limit) goes here; a request goes to its service ([how](../control/AGENTS.md#adding-a-request-to-a-socket)).
- Nothing outside this folder defines the shape of a hello or a refusal.

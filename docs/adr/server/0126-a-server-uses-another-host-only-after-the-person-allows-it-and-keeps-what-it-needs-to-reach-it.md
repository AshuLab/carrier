# 0126 - A server uses another host only after the person allows it, and keeps what it needs to reach it

- Status: accepted
- Date: 2026-12-28
- Amends: [0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) and [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md), in part, and [0100](../sessions/0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md) for a session on another host

## Context

The person wants an agent of one host to create a session on another ([sessions-across-hosts](../../specs/sessions-across-hosts.md)).
Only the app knows the linked hosts: their addresses are in its own file and their tokens in the Keychain of that device ([0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md)).
An agent runs in the sessions service, and what it starts must not depend on a window being open.
A token is full control of the machine it opens.

## Decision

A server may use another host only after the person allows it, which the app asks the first time a message of a session of that server names the host with `@`.
The permission is for that pair of servers and in that direction, and lasts until it is removed.
The app then gives that server the other host's address, its server id and its token when it has one, and the server keeps them in a file of its Carrier folder that only its user can read, as `server.token`.
It checks first that it reaches that address and that the id is the expected one.
The token never goes to an agent, a tool's answer, a transcript or a log, and no request reads it back.

The permissions are removed in Settings › Remote Hosts, under each host.
Removing a host from the app removes the permissions to use it on every server the app reaches, and the app names the ones that did not answer, which keep theirs.

A session created on another host starts with the permissions the person set there for new sessions of that account, and the creator's level is not sent.
On one host it stays the higher of the two (0100).

The app stays the registry of the linked hosts, and a server knows only the ones it was allowed.
So a token is no longer only in the Keychain (0069), and a client may write this one thing on a host that is not This Mac (0080); the rest of both stands.

## Alternatives considered

The app carries the request from one server to the other: no token moves, and it works only while the app is open.
Every server gets every linked host: nothing to ask, and each machine controls all the others before anybody needed it.
Only hosts that need no token (the person's own Tailscale devices): no secret to keep, and a linked host reached by SSH or from another account could not be named, for no reason the person can see.
A switch for each host in Settings: the same permission, asked away from the moment it means something.

The higher of the two levels on another host too: a session that asks for nothing would start one that asks for nothing on a machine the person set up to ask.

## Consequences

A session that acts with no check can create one that waits for the person's approval on the other host; its creator shows "Needs you".
And one that only reads can create one that writes, where the other host's default does, as 0100 already accepts.
On a host where the person set no access it starts free, as every new session there does ([0122](../sessions/0122-every-chat-has-one-access-scale-and-a-new-session-starts-free.md)): what bounds an allowed host is the access set on it.

Whoever controls a server also reaches the hosts it was allowed, and an agent with a shell can read the file, as it can read `server.token` today; the question says so in plain words.
Renewing a host's token ends the permission in practice, until the person names the host again and the app sends the new one.
A server that was off when its permission was removed keeps it: the person removes it when it answers, or renews the token of the host, which does not stop an own device of the person's Tailscale.

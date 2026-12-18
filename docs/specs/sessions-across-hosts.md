# Sessions across hosts

Status: sharpening

## Problem

The person works with several hosts connected to the app at once, and an agent in one of them cannot start work in another: `session_create` has no host, and no process of the sessions service knows that other hosts exist.
The list of hosts lives in the app (`ServerRegistry`, [0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) and [0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)), which holds a connection to each ([0075](../adr/server/0075-the-app-keeps-a-connection-to-every-host-at-once.md)), so it is the app that would have to carry a request from one host to another.
The app is only a presentation layer, and a session started by an agent should not depend on a window being open.
We know it is solved when an agent can list the hosts that are connected (`host_list`) with the accounts each one has (`account_list` with `host`), and create a session on one of them that shows in the person's list under that host.

## Direction

The server owns the hosts.
A server keeps the registry of the hosts it is connected to, with their agents and providers, and the sessions MCP gets `host_list` to list them, a `host` on `account_list` and `session_list`, and a `host` on `session_create`.
The server of the creator asks the other server to create the session, and the session lives there; the app already reads every host at once, so it appears under that host with no new work of its own.
A created session is the only kind that crosses a host: a provider run works in its parent's folder and ends with it, so it stays where its parent is.
The app stops being the source of the hosts and shows what the server says; the decisions that put the registry in the app are superseded by an ADR written with this direction.

What lost:
- The app carrying the request between servers: it works only while the window is open and makes the presentation layer a router.
- Each agent holding the other hosts' addresses and tokens: it spreads secrets over every session.

## Out of scope

Provider runs on another host, and anything of [sessions-between-sessions](sessions-between-sessions.md) that is not about where the session lives.
Moving a session from one host to another.
Adding a host: Settings keeps the connection flow.

## Open questions

How the end of a created session, which wakes its creator ([0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md)), gets back to the creator when the two live in different servers, by the creator's server watching the other or by the other calling back.
How the servers authenticate to each other and where a server keeps the token of another, which needs research against how the app stores them today.
What happens with a host that runs another Carrier version, which the app already tells apart and a server asking another must too.
Which of ADRs 0069, 0075 and 0080 (above) the move supersedes in whole and which only in part.

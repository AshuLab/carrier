# 0076 - The sessions service pushes change notices and the client pulls the state

- Status: proposed
- Date: 2026-12-06

## Context

The app reads the sessions service by polling: a `list` every 2 seconds for each host it holds a connection to, and an `events` poll for each conversation that is open, which also keeps that session awake because a request that names a session renews its idle time.
[0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) made the connection independent of the transport and [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) made the app hold one to every registered host at once, so the cost of polling is now paid once per host, for as long as the app runs, whether anything happens or not.
The connection is already open and the service can already write on it: the hello is a line it sends with no request, and the remote gateway forwards every line the service writes as one frame.
What is missing is a way for the service to say that something changed.
The state is large and changes often while a session streams, and what the client needs first is to know when to read it.

## Decision

The service pushes **change notices** over the connection the client already keeps, and the client pulls the fresh state with the requests that already exist (`list`, `events` after a cursor): notification, then pull.
A notice is one short JSON line with no `id`, like the hello, and carries no data: `{ "event": "changed", "topic": "sessions", "rev": N }` says that what `list` shows changed and `rev` is the list's revision (a counter of the service that increases at every such change), and `{ "event": "changed", "topic": "session", "sessionId": "...", "cursor": N }` says that a session the connection subscribed to has news and `cursor` is its latest event cursor.
A notice says no more than `list` or `events` would say to that client: no title and no content.

The request `subscribe { sessions?, sessionIds? }` replaces the connection's whole set of subscriptions: the list, and up to 50 sessions.
It is idempotent, so the client sends the set again whenever what it shows changes, and an empty set unsubscribes everything.
Its reply is the list's revision now and the event cursor now of each subscribed session that exists, which is the client's first state.
A connection that closes drops its subscriptions.

Notices are coalesced for each connection and topic (for each session id in the `session` topic): the first goes out at once, then at most one per 100 ms with a trailing one, so the last change is always followed by a notice and a flood of changes is a few lines.
The queue never grows with the number of changes: a window is a flag and a timer.
One place in the service says that the sessions changed, a small change hub that the writers call after a write (`sessionsChanged` for what `list` shows, `sessionChanged` for what `events` shows) and that increases `rev`.

A session that a connection is subscribed to counts as named by a request for as long as the connection stays subscribed, so the service does not close it for being idle: the app no longer polls `events` to keep it awake.

## Alternatives considered

Keep polling.
It needs nothing new and it scales badly with hosts: N hosts at one `list` every 2 seconds is N × 0.5 requests a second forever, a change shows up to 2 seconds late, the Mac is woken every 2 seconds, and each host rebuilds the whole list each time, which reads a grouped query over every turn, whether it changed or not.

Push the full state or deltas.
Lists are big and change often while a session streams, so a push of the data moves a lot of bytes the client may not show.
Deltas need a cursor for each client, an order, a way to repair a gap and a resync when the client falls behind, and a slow client makes the service hold a queue for it.
A notice coalesces (a hundred changes are one notice and the client pulls the newest consistent state), is cheap for the gateway's back-pressure on a slow client, and keeps one checked data path, the one that already exists.

Long-poll.
It would give a change at once, and it holds one request open per topic and host, needs a new request that the sessions service does not have (it runs the requests of a connection one after another, so a waiting request blocks the ones behind it), and has to be restarted after every answer.

A separate SSE or WebSocket channel for each topic.
It would add a second connection to authenticate, keep alive and route through the gateway and the tunnels people use, when the one the app holds is open already and carries lines both ways.

## Consequences

An idle host costs nothing: no timer runs and no line is sent until something changes, and a change shows at once.

A notice is delivered at most once: one lost to a connection that drops, or to a client that was not reading, is not repeated.
So the client reads in full when it connects and each time it reconnects, and keeps a slow safety read (not a fast poll) in case a notice was missed.
A `session` notice can repeat a cursor, because the state, an approval or the streaming text changed and `events` answers those too, so the client reads on each notice and does not compare cursors.

The service keeps a subscription for each connection and, for each subscribed session, a flag and a timer for that connection only while it is inside a window.
The number of connections and subscribed sessions (at most 50 for each connection) is what the service holds, and it never holds a notice.
A session in the `sessionIds` of any connection is kept live, so a client that subscribes and forgets keeps an agent running until its connection closes.

A notice is one line of under 200 bytes, so the gateway's rules hold: one line is one frame, far under 64 KiB, and the service's back-pressure for a slow client is the one it has.
Sending a notice is a write like a reply, and a closed connection is skipped.

A change that happens without a write is not noticed: the times that `list` derives (`deleteAt` and `kept` move with the clock and the settings) are read when the list is read.

If streaming feels late, an inline payload for the conversation in focus can be added later, the stored events after the cursor in the notice itself, without changing the shape.
There is no path for a host that does not push: every host runs the same version as the app, so every client subscribes and none polls the list or a conversation's events on a timer; the slow safety read above is the only timed read.
It extends [0069](0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) and [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md), which are not edited.

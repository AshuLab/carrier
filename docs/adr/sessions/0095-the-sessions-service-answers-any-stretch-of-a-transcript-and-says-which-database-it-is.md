# 0095 - The sessions service answers any stretch of a transcript and says which database it is

- Status: proposed
- Date: 2026-12-14

## Context

The `events` request of the sessions service reads forward from a cursor and nothing else: a client that wants the end of a transcript has to read all of it, 200 events at a time.
The agents that read another session through the sessions MCP have their own read, by position, that can only start from the beginning either.
A client that keeps events ([0094](0094-the-app-keeps-each-sessions-events-on-disk-as-the-service-sent-them-and-the-service-stays-the-authority.md)) needs to ask for the newest events and for the ones before what it has, and an agent needs to find a place in a long session by the time something happened.

A cache also has to know it is talking to the same database it was filled from: the ids only grow inside one `sessions.db`, and a Carrier folder that is erased starts them again.

Carrier keeps no compatibility between versions: every host runs the same version as the app and a host of another protocol is refused with the sentence that says which side to update ([the sessions service](../../specs/sessions-service.md)), so a change of the requests needs no way back to the old ones.

## Decision

We extend the request that reads events, and the host's own reader that the sessions MCP shares, with the same filters: the events before an id (and `end`, for the newest), the events at or after a time and up to a time (by the time they were stored), the kinds wanted, and a limit counted in events and also in bytes, so that a page of long messages is cut instead of growing.
The events always come in order, oldest first, whichever way they were asked for.
The reply says whether there are older events than the ones it holds, and it carries the identity of the database: a random id written once, when `sessions.db` is created.
The reply also stops repeating what the client already has: the text of the message being written is sent from where the client says it holds it, and the session's summary and the lists are sent when they changed.
The forward-only read and the reply as they were are replaced, not kept beside the new ones, and the `protocol` number of the hello rises, so an app and a host of different versions say so instead of failing on a request.
One number serves the sessions service, the engine's control socket and the gateway's info, because the app and the CLI compare a single number, so the engine announces 2 although its own requests did not change, and it rises when any of them changes its wire.
A number that differs never blocks stopping: `carrier stop`, `carrier restart`, `carrier recover`, `carrier chat --stop` and the app's replacement of an older engine or sessions service read the hello and go on whatever it says, so a process left running from before an upgrade can always be stopped by the new one.
Every other command refuses it, says that the running process is of another version and that `carrier stop` (or `carrier chat --stop`) stops it.
The MCP read offers the same ways of finding a place to the agent, in its own words.

## Alternatives considered

A request that returns only the last N.
It would answer the app and leave the agents and the next client with nothing, and the same filters are what a reader of any size needs.

Reading by time only.
Ids are the cursor everything already speaks, and a time is not unique.

Keeping the old forward-only read and reply beside the new ones, for an older app or host.
Nothing in Carrier is kept for an older version, and a second shape of the same read is code that only ever runs on a mismatch the protocol already refuses.

## Consequences

One reader serves the app, the CLI and the agents, and what a page can cost is bounded in bytes, which it was not.

An app or a host of the version before this one stops working with the other, and is told to update; that is accepted.

An agent that asked for a place by time reads events whose time is the one the service stored, not the provider's.

The identity of the database is a new fact the service keeps, and a client that does not compare it is no worse off than today.

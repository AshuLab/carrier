# 0100 - A created session starts at the higher of its creator's level and the person's default

- Status: accepted; amended by [0125](../server/0125-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md) for a session on another host, which starts with that host's own default
- Date: 2026-12-17

## Context

[0090](0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md) gives a session created through the sessions MCP the permission level of the session that created it, so that a session that only reads cannot have another write for it.
A created session is not a child: it has no parent, is in the list, and the person goes on with it as with any session they opened.
A session the person opens starts at their default permissions; one an agent opens for them started lower when the creator was in a narrower mode, and the person had to raise it by hand.

## Decision

A session created through the sessions MCP starts at the higher of two levels: its creator's, and the default the person configured for new sessions of that agent.
A default off the scale, such as Claude `bypassPermissions`, has no level to compare, so the creator's level is used, as for a provider run ([0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).
A provider run still runs at its parent's level ([0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)), and a message one session sends another still runs at the lower of the two ([0090](0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md)).

## Alternatives considered

The creator's level, as 0090 has it.
It keeps a narrow mode narrow, and it makes every created session start below what the person chose for new sessions.

A setting with two values, the creator's level or the person's default.
It moves the call to the person each time they configure Carrier, for a difference most will not think about.

The person's default capped at the creator's level.
It can only lower, so it does not give the person the session they would have opened themselves.

## Consequences

A session in plan mode, or in any mode below the person's default, can create a session that writes: the narrow mode limits what its own turns do and not what it can start.
The person who wants a session that cannot start writing work gives it a default that does not write, or does not let its agent create sessions.

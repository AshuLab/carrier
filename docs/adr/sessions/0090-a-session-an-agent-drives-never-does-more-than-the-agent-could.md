# 0090 - A session an agent drives never does more than the agent could

- Status: proposed; amended by [0099](0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md), which wakes the creator once with a turn that may act, and by [0100](0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md), which raises the level a created session starts at
- Date: 2026-12-11

## Context

The sessions MCP is about to create user sessions and send messages to existing ones.
[0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md) keeps a child at or under its parent's permission level, and a child never delegates.
A user session is not a child, so without a rule a session that only reads could ask one in `auto` to write for it, and two sessions could keep writing to each other with nobody there.

## Decision

A session created through the sessions MCP has the permission level of the session that created it.
A message sent through the sessions MCP runs the turn it starts at the lower of the sender's level and the receiver's, and the receiver has its own back when the person next writes to it.
A message from a voice call goes into the turn that already runs there, without stopping it, when that turn has no more permission than the call; the turn stays whose it was.
What a voice call writes is given to the receiver as the person's request in the words of the call's agent, because a call can only write in a turn the person started by speaking; any other session's message says that the person did not type it.
Only a turn that a message of the person started may create a session, send a message or stop one.
A session that ends its task leaves a notice in its creator's transcript and starts no turn there.

## Alternatives considered

The receiver runs at its own level.
It is the simplest, and it turns any session in a broader mode into a way around the sender's.

Refusing a message to a session with a broader level.
It needs no change of mode, and it makes a session in `default` unable to write to most of the others.

A limit on the length of a chain of messages, or on the number of sessions.
A limit still lets agents work with nobody having asked, and the number is a guess.

## Consequences

A session cannot report back by writing to its creator: the notice and the person are the way.
The host changes the permission of a session for one turn and has to restore it, also when the turn fails or the host restarts.
What the person allowed for the session in the receiver would outlive the lower level on Codex, so the host reopens the conversation to lower it and not just changes its options ([research](../../research/allowances-after-lowering-a-session.md)).
A rule the person saved in the harness's own settings still applies.
Reopening a conversation ends what it waits for in the background, so a message that would have to reopen a session under such work is refused as busy.
Antigravity has no permission levels, so its sessions cannot be created or driven this way.
This binds the MCP only: an agent with a shell can open `sessions.sock` (same user) or read the SQLite file, and a `send` over the socket counts as the person's (`byPerson: true`), so the levels are advisory against a hostile agent and a guard against a mistaken one.

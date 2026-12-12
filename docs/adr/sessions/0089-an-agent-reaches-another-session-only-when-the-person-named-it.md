# 0089 - An agent reaches another session only when the person named it

- Status: proposed
- Date: 2026-12-11

## Context

The person wants an agent to read how something was solved in another session, to write to one and to stop one.
[0033](0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md) lets a session read itself, its parent and its children, and nothing else.
Opening that to every session means that any conversation, on any repository and account, can be carried into the one that asks, and from there to its provider.
"Only when the person asks" in a tool's description is advice that the host cannot check ([0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).

## Decision

A session reads, writes to or stops another only when the person named it with a session reference in a message of that conversation, or when this session created it.
The access lasts for the rest of the conversation.
The reference is kept by the session's id, never by its title.
The list of sessions, with titles and states, is open to every session without a parent.
The host checks it on every call, and answers a session that was not named with the words of one that does not exist.

## Alternatives considered

Every session open to every agent.
It is what the person first asked for in words, and it makes one hostile text enough to read them all.

An approval card on the first access to each session.
The person would answer a question about a session they had just named.

## Consequences

"How did we fix the diagrams?" with no reference does not work by itself: the agent can find the session by its title in the list and has to ask the person to name it.
The title of every session is visible to every agent, and a title is often the first line of its first message.
The host has to record which sessions each conversation was given, and keep it across a restart.
This binds the MCP only: an agent with a shell can open `sessions.sock` (same user) or read the SQLite file, and a `send` over the socket counts as the person's (`byPerson: true`), so the boundary is advisory against a hostile agent and a guard against a mistaken one.

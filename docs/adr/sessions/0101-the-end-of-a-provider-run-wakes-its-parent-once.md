# 0101 - The end of a provider run wakes its parent once

- Status: accepted; amended by [0129](0129-carrier-says-what-it-adds-to-a-message-in-one-tag.md): the message that wakes it says so in a block
- Date: 2026-12-17

## Context

[0033](0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md) turned down a parent woken by its children, because the host would start turns while the person may be typing.
A parent that ends its turn without waiting for a provider run then never learns how it ended, until the person writes: the same gap [0099](0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md) closed for created sessions.
T3 Code wakes the parent when a delegated task ends.

## Decision

When a provider run ends, well or not, its parent gets one turn with the answer as its input, under the same rules as a created session's creator in 0099: once, marked on the run's row; a parent closed for being idle is reopened; one that is working or switching gets it when idle, with every run and created session that ended meanwhile in one turn; one waiting for that run with `provider_run_wait` when it ended gets the answer there and no turn; framed as another agent's words, cut at 4000 characters; a turn like any other.

## Alternatives considered

No wake, as 0033 had it, with the agent told to wait.
An agent that ends its turn anyway leaves the answer unread, and the person has to say so.

## Consequences

A run ends when its task does, so there is no "first task" to tell apart: a run takes one task.
A turn the person is about to start may find a woken turn running and be refused as busy, which 0033 wanted to avoid; the same holds for 0099: archiving a parent right after its run ended can be refused as busy, because the wake turn is running.
The wake turn is `byPerson: true`, as in 0099, so a run's answer (another account's agent, which may have read untrusted content) starts an unattended turn in the parent with the parent's full reach.
That turn can start more runs and sessions, which wake it again: a chain nobody typed, bounded only by the four runs and the created-session limit working at once, not by how many follow one another.
A wait (`provider_run_wait`, `session_wait`) that reports an end takes off the wake that end owed, so the parent is not told twice.

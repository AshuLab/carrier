# 0115 - Each call is a session of its own, with its own folder and age

- Status: accepted; amends [0114](0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md)
- Date: 2026-12-26

## Context

The person wants to read their past calls, go from one to the next, and choose how long they are kept.
A call was a scratch session: its folder and its age were those of the scratch sessions, 7 days, which are set for another purpose.
A call made less than 30 minutes after another went on in the same session, so one conversation could hold several calls, with no single date or length.

## Decision

Each call opens a session, and the operator is given the previous one as a reference.

Its folder is `<folder>/sessions/calls/<id>`, and it is not a scratch session.
One key of `sessions.json`, `callDeleteAfterDays` (30 by default, or `"never"`), says when it is deleted, counted from its last activity.
There is no age to archive it: the app archives a call when the next one starts, and a call that reaches its age is deleted in one pass, archived or not.

The app tells the host how long the call lasted when the person hangs up (`endCall`), since only the app knows when it was answered.
A call whose app was closed halfway has no length, and none is shown.
The app also names the session by what the person said first, which is what the log lists and searches.

The log is the list of sessions the app already has, with the ones marked as a call: no table and no request of its own.

## Alternatives considered

Keep going in the last session for a while.
The operator remembers more, but the log would have to split a conversation into calls; the reference to the previous one is enough to ask about it.

A log apart from the sessions, as dictation has.
It would keep the words twice, and deleting one would leave the other.

## Consequences

A call made right after another starts a new agent, and the operator reads the last one only when it needs it.
The calls made before this keep their scratch folder and take the new age, even where the scratch sessions are set to never be deleted; the folder goes with the call.

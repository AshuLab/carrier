# 0099 - The end of a created session's first task wakes its creator once

- Status: accepted; amended by [0114](0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md): a voice call is not woken this way; amended by [0129](0129-carrier-says-what-it-adds-to-a-message-in-one-tag.md): the message that wakes it says so in a block
- Date: 2026-12-17

## Context

[0090](0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md) says a session that ends its task leaves a notice in its creator's transcript and starts no turn there, and that only a turn a message of the person started may create, write to or stop a session.
The creator's agent then does not know a session it created ended: its own turn is over, and it has no tool to wait for that session (only the wait for provider runs).
In practice it guesses with `sleep` in a shell and reads the session before it has anything, and the person has to write "it finished" for it to read the answer.
A subagent or a background process of the same agent has no such problem: the harness wakes the agent when it ends.
T3 Code wakes the parent when a delegated task ends, with a message marked as a delegated completion, and does not limit what that turn does; it relies on the instructions it gives the agent.

## Decision

When the first task of a created session ends, well or not, the sessions service opens one turn in its creator with the answer as its input.
The first task ends when the session is idle for the first time with no agent work of its own still running, so an answer that waits for its own subagents is not taken early.
It happens once, and a mark kept on the created session's row says so: nothing that session does afterwards, the person's own turns included, wakes anyone, and the mark survives a restart, so a wake that was pending when the host stopped is delivered when it comes back.
A creator whose agent was closed for being idle is reopened for it, as a message of the person reopens it; one that is archived or deleted is not woken.
A creator that is working, or switching its agent, gets the turn when it is idle; several sessions that ended meanwhile go into that one turn, in the order they ended.
A creator that was waiting for that session with `session_wait` when it ended gets the answer there and no turn.
The input says it was written by the agent of another session and not by the person, with the session's title and id, and the answer is cut at 4000 characters, as a provider run's is.
The answer stands between `<answer>` and `</answer>` with a closing tag inside it escaped, so it cannot end early.
The turn is a turn like any other: it may create sessions, write to them, stop them and start provider runs, within its level.

## Alternatives considered

Keep the notice only, as 0090 had it.
It is the safest, and it leaves the agent unable to know a session it created ended, so it polls.

A woken turn that may read and act but not create, write to or stop sessions, nor start provider runs.
It cuts a loop of sessions talking with nobody there at its start, and it was the first choice.
The owner chose the same trust as T3 Code: the creator decides what to do with the answer, and the limits that already exist (four created sessions and four provider runs working at a time, one wake per created session) bound what runs at once.

Reopen no creator that was closed for being idle.
The agent of an idle session closes after 10 minutes by default, so almost no long task would ever wake its creator.

## Consequences

A chain is possible: a woken turn may create a session whose end wakes it again; each link needs a new created session, and at most four work at a time.
The answer is text another agent wrote, possibly after reading untrusted text, and it starts a turn nobody typed; the framing and the bound are the only guard, the same as for a message one session sends another.
No chat runner gains a method for it: the service sends the wake through the same `send` as a message of the person, as a framed text, the provider records it as a message of the user, and Carrier stores it as a wake and not as the person's message.
The service keeps, per created session, whether its creator was told, and per creator, the wakes still to deliver.

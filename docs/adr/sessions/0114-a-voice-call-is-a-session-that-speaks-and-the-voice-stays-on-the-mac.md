# 0114 - A voice call is a session that speaks, and the voice stays on the Mac

- Status: accepted; amends [0090](0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md) and [0099](0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md); amended by [0115](0115-each-call-is-a-session-of-its-own-with-its-own-folder-and-age.md) and, for a call from a phone, by [0121](../audio/0121-a-call-from-a-phone-runs-on-the-host-and-the-phone-is-its-microphone-and-speaker.md)
- Date: 2026-12-25

## Context

The person wants to ask aloud what a session is doing, hear that another one finished and answer it, without looking at the screen.
Two rules stand in the way: a session refuses another's message while it works, and only the first task of a created session wakes its creator.
What another agent wrote may also hold instructions, and in a call nobody reads it first.

## Decision

A call is held with a session of the sessions service, on an account the person already has, told how to speak; it reaches the others with the sessions MCP.
Listening and speaking run on the Mac, and only text goes to the provider.

When any session it reaches ends its turn, fails or waits for the person, the app has the host give the call's agent the last message of that turn, once nobody is talking.
That turn is not the person's, so in it the agent can read sessions but not act on them.
A session that a call creates does not wake it as in [0099](0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md), since the call is told of every turn.

A message from a call goes into the running turn of a session that is working, without stopping it, if that turn has no more permission than the call.
Its receiver is told that the person asked for it aloud, in the words of the call's agent.

The call's session is in no list: its conversation opens in a window of its own, and what it asks for shows in the call's control.
A request still open when the call ends stops that turn, since nobody would see it.

## Alternatives considered

A provider's own voice service.
It hears and speaks in one step, but it sends the audio out and is paid apart from the accounts Carrier uses.

A fixed phrase for the news, "the session X finished".
It was the first version, and it does not say what was found or what has to be decided.

Telling the receiver that the person did not type the message, as for any other session.
In a try with two real agents, the receiver set the message aside for that reason.

## Consequences

A call costs quota of the account that answers.
If the agent of the call misunderstands the person, the receiver obeys all the same: the guards are that it writes only in a turn the person started, and never above its own permission.
A message that is refused is not queued.
The voice models take disk and memory on the Mac.

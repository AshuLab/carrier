# 0129 - Carrier says what it adds to a message in one tag

- Status: accepted; amends how a message of another agent is framed in [0099](0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md) and [0101](0101-the-end-of-a-provider-run-wakes-its-parent-once.md)
- Date: 2027-01-01

## Context

A person writes from a MacBook or an iPhone to an agent that runs on another machine, and the agent does not know: asked to open something "here", it opens it where nobody sees it.
Carrier already added facts of this kind to messages, each in its own words: a sentence for another session, one for another host, one for a wake, a parenthesis for the news of a call, and two parentheses the clients of a call wrote into the person's own text, where the chat showed them.

## Decision

Everything Carrier adds before a message is a `<carrier-context kind="…">` block, written by one function of the sessions service and explained once in the agent's instructions.
Clients send facts as fields (`unheard`, the `call` of a plan) and never write a block.
The tag is escaped everywhere else, so text cannot pass for it.
The device comes from the gateway, as the first line of its connection to the sessions service, because the gateway is the one that knows it and the client could say anything.
The cases and how to add one are in [message-context](../../message-context.md).

## Alternatives considered

A sentence in plain words, as before: it reads like something the person wrote.
A secret token per session in the tag: escaping already keeps text from passing for a block, with nothing to keep or renew.
The device as a field each app sends: every app would change, and say what the gateway already knows.
The device only when it changes: a long conversation is summarized and the agent loses it.
Nothing for a message from the host itself: the agent goes on thinking that the person is at the last device. The first one back says so, and the next ones do not, since being at the host is what an agent takes for granted.
The device in the instructions of the session: the person moves from one device to another in the same session.

## Consequences

The gateway now writes one line of its own, so it is no longer true that nothing but the client's lines reaches the sessions service.
A message that holds the tag, in this repository for example, reaches the agent with a backslash in it.
Each remote message carries about 50 words more.
The fields of a call changed with no compatibility: the app and the service are of the same version.

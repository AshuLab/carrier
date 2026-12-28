# 0116 - A person answers a stopped epic from the app, and the answer goes into the agent's session

- Status: accepted; amends [0113](0113-an-issue-labelled-for-triage-is-prepared-by-fleet-and-its-route-is-read-from-its-labels.md) (an answer to a stop is no longer only a comment on the issue)
- Date: 2026-12-26

## Context

An agent that needs a decision ends its run with `needs_human` and a reason, and the epic stops.
The person then answers outside Carrier, usually with a comment on the issue, and resumes the epic; Resume itself carries no words.
The agents are one-shot processes with their input closed, so there is nobody to write to while they run, but their session ids are saved and a fix turn already continues the author's session.
A comment is public to whoever sees the repository, and it is trusted only by who wrote it, which is an instruction to an agent and not a barrier.

## Decision

**A resume can carry an answer: text, a chosen option and files.**
It is internal.
Carrier stores it with the epic and hands it to the agent; it never posts it on GitHub, and the prompt tells the agent not to quote it there either.

**The answer goes into the session of the agent that asked.**
The epic resumes at the stage that stopped, keeps its reviews, and continues that agent's session, in every stage, triage and refine included.
When that session cannot be continued (it is lost, or the person chose another account), a new one starts with the answer and the instruction to verify the state first.

**A decision on a disagreement reaches both sides**: the author's session and the prompt of the reviews that follow, so a reviewer does not ask again for what the person already settled.

**The answer is stored before the epic goes back to the queue**, so an engine that stops in between does not lose it, and it stays as the record the timeline shows.

An answer is accepted only while the epic is in needs-human, through the control socket, and it chooses among what Resume already allows: no request sets a state ([0044](0044-recover-continues-an-epic-from-its-real-state-and-no-command-sets-one.md)).

## Alternatives considered

Posting the answer as a comment on the issue lost, because it publishes what a person wrote to their own agent, and a comment signed by Carrier's identity would not be trusted as theirs.
Turning the epic's session into a chat lost, because sessions and epics stay two separate worlds ([0012](../sessions/0012-sessions-and-epics-are-two-separate-worlds.md)): the box answers one stop and goes away.
Writing to an agent while it works lost, because it would replace one-shot runs with live ones, for something nobody needs unless the agent is blocked.

## Consequences

- The issue does not say why something was decided; only this Carrier knows, unless an agent writes it in the pull request.
- Comments on the issue still work, with the trust rule of 0113.
- An answer can hold anything a person types, so its text never goes to the log.
- A session of triage, refine or review can now be continued, where before each run started a new one.

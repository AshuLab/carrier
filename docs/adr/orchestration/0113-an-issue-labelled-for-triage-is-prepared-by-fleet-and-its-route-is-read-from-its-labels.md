# 0113 - An issue labelled for triage is prepared by Fleet, and its route is read from its labels

- Status: accepted; amends [0043](0043-labels-are-named-by-who-writes-them-and-every-one-is-configurable.md) (the default of `ready` is `solve:ready`) and [0045](0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md) (the default triage and refine skills are checked before a run); amended by [0116](0116-a-person-answers-a-stopped-epic-from-the-app-and-the-answer-goes-into-the-agents-session.md) (a person can also answer a stop from the app)
- Date: 2026-12-23

## Context

Fleet only ran epics a person had already prepared, so small issues with no decision to make waited for one.
A trial ran the preparation skills unattended on such issues: they stopped on every product call, and not always the same way, and a second agent that answered the stops removed the ones that were right.
A triage skill with a written envelope (what an agent may decide) routed ten issues of five kinds as expected, twice, and its short route reached a pull request at half the cost of the full chain.
In those runs the agent's own result varied between `completed` and `needs_human` on the same route, while the label it left was reliable.
Solve 0.35.0 ships that skill, an unattended path in `sharpen`, `to-spec` and `to-tickets`, and renames `solve:epic:ready` to `solve:ready`.

## Decision

A trigger label a person writes, `carrier:triage`, queues an open issue, and two stages run before ship on the same row: `triage`, and `refine` when the route asks for it.
The issue becomes the epic.

**The route is read from the labels on GitHub, never from the agent's result.**
The result is still required and validated, as in every stage, but it decides nothing beyond the reason of a stop with no route.
When triage leaves several labels the safest wins: a person, then ready, then refine.

**While these stages run, Carrier does not write the labels it is about to read.**
It clears `ready` and the routes before triage starts, and leaves them alone until it has read the answer.
Everywhere else `ready` is still removed from a running epic, because there it is a person's request already taken.

**A comment is trusted by who wrote it.**
The envelope and the answers to a stop are comments on an issue anyone may comment on, in a public repo.
The prompts say the triage comment counts only from the account that ran triage, and an answer only from an owner, a member or a collaborator.
It is an instruction to an agent, not a barrier.

**A reviewer checks the pull request against the triage comment**, so the envelope is more than the author's promise.

The default of `labels.ready` moves to `solve:ready` with no migration, as 0043 did with its own defaults.

## Alternatives considered

Routing by the agent's result lost, because the trial showed it varies where the label does not.
A second agent that answers the stops lost, for the same trial.
Refining in three runs lost, because the brief and the spec are uncommitted files until the last skill pushes them.
Reading both names of `ready` for a while lost, because it keeps code for a relabel done once.
Carrier checking the author of the comments itself and passing their text in the prompt lost for now: the skills read the issue by themselves anyway, so it would add a second source and close nothing.

## Consequences

- Whoever can add the trigger label starts an unattended agent with full permissions on the text of the issue, as with `ready`, and that text may be a stranger's: the label is for trusted people only.
- Solve 0.35.0 and this version of Carrier have to be installed together; with only one, epics stop being queued with no error.
- An issue in triage takes one of the slots of `maxConcurrentEpics`.
- Each check lists one more label per repo.
- A skill that opens a new issue instead of updating the one it was given leaves the first one stopped with no route.

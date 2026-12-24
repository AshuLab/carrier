# Unattended triage in Fleet

Status: spec
Source: AshuLab/carrier#2193

## Problem

Fleet only runs issues a person already took through `sharpen`, `to-spec` and `to-tickets`.
Small issues (a wording, a layout with the same data, a contained bug) carry no decision a person has to make, and still wait for one to prepare them.
Solve 0.35.0 has what was missing on its side: a `triage` skill, and an unattended path in the three preparation skills.
Fleet has no way to start them, and still looks for `solve:epic:ready`, which Solve no longer writes.

## Solution

A person puts `carrier:triage` on an open issue and Fleet does the rest on one row of its database: triage, then refine only if the issue needs it, then the ship, review and fix it has today.
The issue itself becomes the epic.
The decision and its reasons are [ADR 0113](../adr/orchestration/0113-an-issue-labelled-for-triage-is-prepared-by-fleet-and-its-route-is-read-from-its-labels.md).

### What Solve 0.35.0 leaves

- `triage` comments the route and the decisions, and sets one of `solve:triage:contained`, `solve:triage:needs-shaping` or `solve:triage:needs-human`, removing the other two.
- On the contained route it sets `solve:triage:contained` first, publishes the one-slice epic, and sets `solve:ready` last: `contained` without `ready` is an unfinished preparation.
- `sharpen`, `to-spec` and `to-tickets` decide alone on an issue whose triage comment has the route `needs-shaping` and an Envelope; a call outside it becomes a "Stopped in ..." comment and they stop.
- `to-tickets` sets `solve:ready` after verifying the push.
- The labels are created by `/solve:setup`; no skill creates a missing one.
  Solve knows nothing of `carrier:triage`, so Carrier creates it with its own labels, the first time it writes one in a repo.

### Queueing

The poll lists the open issues with `labels.triage` beside the epics, in each watched repo.
An issue with it and without `ready` is queued to start at triage; with both, it goes to ship.
Carrier removes the trigger label when the issue starts, as it removes `ready`.
An issue reserved for triage that lost the trigger label before it started is cancelled as one that lost `ready` is, and comes back the same way.

### Triage and refine

Both run as the author, in a worktree beside the epic's own, made again from the default branch for each new run; a technical retry reuses it.
It is removed when ship prepares its own, unless it holds work that is on no remote, which the epic's clean-up handles.
Refine invokes its three skills in one run, because the brief and the spec are uncommitted files until `to-tickets` pushes them.
Neither writes code or opens a pull request, so their completed result carries no `pr` and no `verification`.
Before triage starts, Carrier removes the route labels and `ready`; from there until it has read the route it does not touch them.

### Routing

After each of the two stages the engine reads the issue from GitHub and goes by its labels, not by the outcome the agent reports.

| After | Label found, first that matches | What follows |
|---|---|---|
| triage | `labels.triageHuman` | stops, kind `triage_human` |
| triage | `labels.ready` | ship |
| triage | `labels.triageFull` | refine |
| refine | `labels.ready` | ship |
| either | none of its own | stops, kind `agent_needs_human`, with the agent's reason when it gave one |

On the way to ship Carrier adds `labels.epic` when it is missing.

### Resuming

A stop in triage or refine is resumed by putting the trigger label back or by a resume from the app or the command line.
It starts at the stage it stopped in, in a new worktree and session, and the run is told to verify first what an earlier one left.
`ready` alone does not requeue a `triage_human` stop.
A resume from ship, review or fix is refused while the issue has not reached ship.
The wake-up on quota follows the same way.

### Whose comments count

A watched repo can be public, where anyone can comment.
The prompts of triage, refine and ship say that a triage comment counts only when the running account wrote it (`viewerDidAuthor`), and that a reply settles a question only from an owner, a member or a collaborator (`authorAssociation`).
The refine prompt adds that such a reply to a "Stopped in ..." comment settles that call.
The reviewers run as another account, so theirs says the triage comment is the one by the account that opened the pull request.

### The review

On an epic that had a triage run, the review prompt says to read the triage comment: a change that makes a call it left to a person, or that contradicts what it decided, is a blocker.

### The app

The apps are not changed: they show an issue in triage or refine as an epic being built, because the snapshot reports the stage as `ship`.
The snapshot also says `preparing: 'triage' | 'refine'`, which today's apps ignore, for the Fleet experience that comes later.
Two things a person sees do change, and both are words: the name of the ready label, and the reason of a `triage_human` stop, which says to answer the comment on the issue and put the label back.

### Checks

The doctor checks the triage labels in each repo as it checks `solve:epic` and `ready`.
The engine checks that the skills of triage and refine are installed before each stage and stops with `skill_missing` when one is absent, although they are defaults: an older Solve does not have them.

### Rollout

Solve 0.35.0 and this change have to reach a machine together: with only one of them, epics stop being queued with no error.
Until this ships, `"labels": { "ready": "solve:ready" }` in `engine.json` makes the current Carrier read the new label.
Each watched repo needs `/solve:setup` run again, and its open issues with `solve:epic:ready` relabelled by hand.
This repo's own setup is a separate pull request, which owns `docs/agents/` and the Solve block of `AGENTS.md`; this change does not touch them.

## Scope

1. As a person who uses Solve 0.35.0, my ready epics are queued with no setting of mine - done when an issue with `solve:epic` and `solve:ready` is queued on the default configuration and the app, the command line and the guides name `solve:ready` - seam: `createEngine` with the fake GitHub, and `loadConfig`
2. As a person, I label a small issue for triage and Fleet takes it to a pull request - done when an issue with only the trigger label runs triage and, with `ready` left on it, goes on to ship on the same row; a `needs-human` route stops as `triage_human`; no route stops as `agent_needs_human`; and `ready` survives a label write and a restart of the engine while triage runs - seam: `createEngine` with the fake GitHub, runner and workspaces
3. As a person, an issue that needs shaping is refined with no help from me - done when a `needs-shaping` route runs refine and `ready` after it goes to ship, and without `ready` it stops - seam: `createEngine` with the fakes
4. As a person, I answer a stop and Fleet goes on from there - done when the trigger label or a resume starts a stop in triage at triage and one in refine at refine, `ready` alone leaves a `triage_human` stopped, and a resume from another stage is refused with its own code - seam: `createEngine` and the control socket's `resume`
5. As the owner of a public repo, a stranger's comment does not decide what the agents may do - done when the prompts of triage, refine, ship and review say whose comments count, and a review of a triaged epic says to check the pull request against the triage comment - seam: `buildPrompt` snapshots
6. As a person setting Fleet up, I find out that a repo lacks the triage labels or that Solve is too old before spending a run - done when the doctor names the missing labels and an absent triage or refine skill stops with `skill_missing` and no execution - seam: `runDoctor` with its fakes, and `createEngine` with a fake skill list

## Decisions

- [ADR 0113](../adr/orchestration/0113-an-issue-labelled-for-triage-is-prepared-by-fleet-and-its-route-is-read-from-its-labels.md) holds the routing, the trust in comments and what they cost.
- The new keys of `labels` are `triage` (`carrier:triage`), `triageHuman` (`solve:triage:needs-human`) and `triageFull` (`solve:triage:needs-shaping`); `labels.stages` accepts `triage` and `refine`, and `labels.reasons` accepts `triage_human`.
- The new keys of `skills` are `triage` and `refine: { sharpen, spec, tickets }`, with Solve's names as defaults, at the global level and in a repo's `skills`.
- `resumeStage` holds the stage a queued issue starts at, so a start cut before its run never falls to ship.
- Whether an epic was triaged is read from its executions; no column says it.
- The only way in is the label on GitHub: the app gets no button and no list of open issues, because Fleet's whole experience is to be thought again.
- Answering a stop is two steps, the reply and then the trigger label or a resume: a reply alone may be a question or half an answer.
- Triage and refine share the queue and the slots with the epics, and nothing caps how many pull requests end up waiting for a person: they use the same machine and quota, and the person controls how many labels they put.
- An issue stopped by triage has neither the epic label nor the trigger label, so no listing returns it: each check reads it on its own to see whether it closed.

**Lost**

- Keeping `solve:epic:ready`: Solve already switched.
- Reading the old and the new label at once: compatibility code for a one-time relabel.
- Routing by the agent's result: in the trial it varied on the same route while the label did not.
- A second agent that answers the stops: in the trial it removed the ones that were right.
- A yes-or-no `refining` flag on the wire: it cannot tell triage from refine.

## Out of scope

- Choosing the triage and refine skills from Settings: `engine.json` names them.
- A model of their own for triage and refine: both run on the author's; a setting for it can come later, once there is a cost to compare.
- Any change to the views of the Mac or the iPhone: Triaging and Refining as stages, the empty list of slices meanwhile, and what a resume offers. They belong to the new Fleet experience, an epic of its own.
- Triaging issues nobody labelled.
- Editing the envelope from Carrier: it is Solve's.
- Changes to Solve, keeping the reporter's original text when the spec replaces the body of the issue among them.

## Open questions

- How many contained issues reach a merge without a person touching the pull request: the trial measured the routing, not the result. Start with one repo and count.

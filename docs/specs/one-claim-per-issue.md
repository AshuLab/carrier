# One claim per issue, so two hosts never take the same one

Status: spec
Source: AshuLab/carrier#2303

## Problem

Several hosts are meant to run Fleet on the same repositories, and nothing stops two of them from taking the same issue.
Each engine keeps its state in its own SQLite and reads only the `ready` and triage labels, and a label cannot tell two writers which one came first: GitHub accepts both.
Two unmodified engines were run against real GitHub with fake agents on 2026-12-30, with their polls made to coincide.
Both took 5 of the 5 epics queued at the same time, and 4 of the 4 that a person resumed on one host while the other polled, because a resume puts `ready` back on the issue.
In normal use the polls rarely coincide, but when they do two agents build the same thing on the same branches and nobody is told.

## Solution

Before it starts an issue, the engine claims it on GitHub by creating a git ref in the issue's own repository.
GitHub refuses a second ref with the same name, so one host gets it and the others learn it is taken.
The first host to claim an issue does it to the end: nobody assigns it, and it does not pass to another host.

### The claim

```
refs/carrier/claims/<issue number>  ->  a commit whose message is the claim
{"v":1,"host":"<server id>"}
```

- A claim is only ever created or deleted, never changed.
- It is one per **issue Fleet takes**, whatever it is: an epic, or a single issue labelled for triage.
  An issue that goes from triage to ship keeps its number, its claim and its host.
  The slices inside an epic have none: the host that has the epic builds all of them.
- The host is the id in `server.id`, which the engine creates when the server never ran there.
  The host's name is not written: a watched repository can be public, and the apps already have the person's own name for each host by its id.
- The commit reuses the tree of the default branch, changes no file and is on no branch.
  A ref outside `refs/heads` and `refs/tags` is not listed as a branch or a tag, and a clone does not bring it.

### Taking an issue

Creating a ref is not idempotent, so the engine makes the step so by reading who has it:

| GitHub answers | The claim says | What the engine does |
|---|---|---|
| created | this host | starts |
| already exists | this host | goes on: a restart, a resume, or a cut between the claim and SQLite |
| already exists | another host | leaves it and takes the next one |
| any failure | unknown | does not start; the next check tries again |

The claim comes after the issue is read and before any label is written or any agent is launched.
Each check reads the claims of a repository once, and an issue another host has is neither queued nor shown in this host's queue.

### Keeping it

The claim stays while the issue is queued again, running, stopped for a person or ready for test, and while the host is off.
Nothing expires: the issues of a host that is off wait for it.
A repository taken out of the configuration keeps its claims too, as its epics keep their place.
A live epic with no claim, from before this version or because someone deleted the ref, is claimed at the next check.

### Letting it go

The engine deletes the claim when the epic is merged or cancelled, or when it stops being ready before it started.
It reads the claim first and never deletes one of another host.
A deletion that fails is tried again at the next check.

### Finding it is another host's

A live epic can turn out to have the claim of another host: two hosts had it before this version, or a person deleted the ref while its host was off.
The host that finds it at a check stops its agents on it, launches nothing more, writes nothing on GitHub for it and records it as cancelled with the kind `taken`.
Work that is on no remote stays on its disk, as the clean-up already does.

### Rollout

An engine from before this version does not look at the claims.
Every host that shares a repository has to be updated, and the release notes and the guide say it.

## Scope

1. As a person with two hosts on one repository, each epic is built by one of them - done when two engines on one GitHub that poll at the same time launch each epic once, and the one that lost has it neither in its queue nor in its snapshot - seam: two `createEngine` on one shared fake GitHub
2. As a person, a single issue labelled for triage is also taken by one host - done when the same holds for issues with only the triage label, and the claim is still the same host's when the issue reaches ship - seam: two `createEngine` on one shared fake GitHub
3. As a person, answering or resuming a stopped issue never hands it to another host - done when the other engine polls while `ready` or the triage label is back and launches nothing - seam: two `createEngine` on one shared fake GitHub
4. As a person, a host that restarts goes on with its own issues - done when an engine cut after the claim and before SQLite, and one with live epics and no claims, both end with their claims and one launch each - seam: `createEngine` started again on the same database
5. As a person, a finished issue leaves nothing behind - done when merging, cancelling and losing `ready` before the start delete the claim, a failed deletion is tried again, and another host's claim is never deleted - seam: `createEngine` with the fake GitHub
6. As a person who updates two hosts that were already on the same epic, only one goes on - done when the first to claim it keeps it and the other stops its agents, writes no label, keeps unpushed work and records the epic as cancelled with the kind `taken` - seam: two `createEngine` on one shared fake GitHub
7. As a person setting Fleet up, I find out that its GitHub identity cannot write claims before an epic waits for it - done when the doctor names the repository and the missing access without leaving a ref behind - seam: `runDoctor` with its fakes
8. The GitHub adapter does what the engine relies on - done when, on a real repository, a second creation of the same claim is refused, and the claims are listed and deleted - seam: the gated integration test of `GhGitHub`

## Decisions

- The claim decides who has an issue across hosts, and SQLite stays the authority for its state inside one: [ADR 0002](../adr/orchestration/0002-sqlite-authority-labels-mirror.md) holds, and [ADR 0127](../adr/orchestration/0127-a-host-claims-an-issue-with-a-git-ref-and-keeps-it-to-the-end.md) records this addition.
- The `GitHub` port gets three operations (list, create, delete) and the fake keeps the claims, so two engines can share it in a test.
- The refs are read by REST (`git/matching-refs`). GraphQL's `refs` returned none of the 14 that existed.
- Creating one that exists answers 422 "Reference already exists". Any other 422 is a failure, never "taken".
- With six hosts asking at once for the same claim exactly one got it, ten times out of ten.
- A GitHub App installation with `contents: write` can create, list and delete these refs: both of this repository's Forge agents did, on 2026-12-30. Creating them started no workflow.
- A claim that cannot be read as the shape above belongs to another host: it is never deleted.
- Two folders with the same `server.id`, from copying `~/.carrier` to another machine, are one host for the claims. The guide says to delete the copy's `server.id`.
- The Solve skills do not change and know nothing of the claim.
- **Lost**
  - Passing an issue already started to another host: two hosts would work on the same branches until the first one notices, and the new one would have to go on from the middle. Fleet is autonomous: whoever takes an issue finishes it.
  - Changing a claim in place: outside `refs/heads` GitHub accepted an update without force to a commit that does not descend from the current one, so it protects nothing.
  - A label or the assignee: GitHub accepts two writers, and hosts can share one account.
  - A branch or a tag: it is as exclusive, but shows among the person's own and can start workflows.
  - A comment as the claim: both can comment, and anyone can delete it.
  - The host in the ref's name (`claims/<host>/<issue>`): two names, so both are accepted.
  - A second ref per host, only to be seen: it can stop matching the one that decides.
  - A claim that expires by itself: a host that is slow or offline would lose work with nobody deciding it.
  - One repository per host: the hosts are meant to share them.

## Out of scope

- The apps: Fleet on the iPhone, the iPad and the Duo, and the list with every host's epics. They come next and use this.
- Passing an issue from one host to another, by a person or by itself.
- A machine that never comes back, or whose `server.id` was deleted: its issues stay taken and no other host shows them. The guide gives the way out, which is deleting the ref by hand, `git push origin --delete refs/carrier/claims/<issue>`, and putting `solve:ready` (or the triage label) back on the issue.
- Sharing the slices of one epic between hosts.
- A comment on the issue that says which host took it.
- Balancing the work between hosts: the first with a free slot takes it.
- A person who runs `ship` by hand on an issue Fleet has.

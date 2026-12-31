# 0128 - The app joins the Fleet of every host, and no host knows another

- Status: proposed; follows [0078](../server/0078-the-sidebar-shows-the-sessions-of-every-host.md) and [0127](../orchestration/0127-a-host-claims-an-issue-with-a-git-ref-and-keeps-it-to-the-end.md)
- Date: 2026-12-31

## Context

Several hosts can run Fleet on the same repositories, and each issue belongs to the first that claims it.
A person wants one list of their epics with the host that has each.
Each engine knows only its own epics: of the others it knows that an issue is taken, by a server id.

## Decision

The app asks each host the person added for its own Fleet, over the connection it already has, and joins the answers.

- An epic is named by its host, its repository and its issue.
- The host that has an epic beyond the queue is the one that took it. An issue queued on several hosts is one row with no host.
- An epic a host cancelled because another host has it is not shown.
- Every request about an epic goes to its host. Nothing is sent to another one, and nothing is retried on another one.
- A host that does not answer keeps what it last said, with its age.

## Alternatives considered

A host that gathers the others' Fleet and serves it joined.
It would need to reach every host and be on for the list to work.

Reading GitHub from the app.
It needs a GitHub login on each device, and GitHub has the labels and the claims but not the question an agent asked.

## Consequences

The list shows only hosts the person added; an epic another host took leaves the queue with no explanation.
For a moment after an issue is claimed, two hosts can disagree about it, and the one that is past the queue is believed.
The Mac can use the same join for its own Fleet home.

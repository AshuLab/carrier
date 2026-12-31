# 0127 - A host claims an issue with a git ref and keeps it to the end

- Status: accepted
- Date: 2026-12-30

## Context

Several hosts run Fleet on the same repositories, each with its own SQLite, which is the authority for what it runs ([ADR 0002](0002-sqlite-authority-labels-mirror.md)).
Nothing decides between hosts: two engines whose polls coincide both read `solve:ready` and both start the epic, which two unmodified engines did 5 times out of 5 on 2026-12-30.
Labels and assignees cannot decide it, because GitHub accepts the second writer as it did the first.

## Decision

Before it starts an issue, a host creates `refs/carrier/claims/<issue>` in the issue's repository, pointing to a commit whose message holds its server id.
GitHub refuses a second ref with that name, so exactly one host has the issue.
The host keeps the claim until the epic is merged or cancelled, whatever happens to it meanwhile, and an issue never passes to another host.
The claim holds no name of the machine, because a watched repository can be public.

## Alternatives considered

A branch or a tag is as exclusive, but shows among the person's own and can start workflows.
A comment is seen by people, but two hosts can both write one and anyone can delete it.
A claim that expires would free the issues of a dead host, and also those of one that is only slow or offline, with two hosts on the same branches.
Letting a person pass a started issue to another host was designed and dropped: the first host works on until it notices, and the second has to go on from the middle.

## Consequences

The issues of a machine that never comes back stay taken until a person deletes the ref by hand.
An engine from before the claims does not see them, so every host that shares a repository has to be updated.
Every check asks GitHub for one more list per repository.
GitHub does not list these refs as branches or tags and its GraphQL does not return them, so they are read by REST.

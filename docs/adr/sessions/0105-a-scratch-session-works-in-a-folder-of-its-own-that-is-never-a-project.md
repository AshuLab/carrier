# 0105 - A scratch session works in a folder of its own that is never a project

- Status: proposed
- Date: 2026-12-18

## Context

[0063](../projects/0063-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md) says every folder a person works in with Carrier is a project and there is no plain workspace.
A person who wants to ask a question, review something without cloning it, research or try a thing has no project to put it in, and picks a folder only to leave an entry in `projects.json` and a group in every list.
They open a terminal instead.
Such a session is disposable, and what it leaves is disposable too.

## Decision

A scratch session is a user session with a `scratch` flag on its row, a new additive column; its workspace stays a plain folder, so everything that reads a folder reads it unchanged.
The host makes its folder empty when the first message is sent, in the preparation like for any session ([0018](0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md)), `<Carrier folder>/sessions/scratch/<uuid v4>`, with no git, and never gives it to a second session.
So a scratch session is never forked (a fork would work in its folder and lose it with the source), and a plan that names a folder under `sessions/scratch` is refused.
A pass of the clock removes a folder there that no session points at, which a failed delete or a crash leaves.
The way in opens the New session page with its workspace set to Scratch and makes nothing on the machine, so a page left unsent leaves no folder.
The preparation does not register that folder as a project, and `checkProjectFolder` refuses `sessions/scratch` as well, so the rule holds in two places.
The folder goes with the session when it is deleted, by the person or by the clock, as a worktree's does ([0014](../projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)), and it is deleted with whatever it holds: neither the person's delete nor the clock spares unsaved work, which [0019](0019-sessions-age-by-the-clock-and-an-automatic-delete-never-removes-unsaved-work.md) does for a worktree.
The clock reads two keys of its own in `sessions.json`, `scratchArchiveAfterDays` (3 by default) and `scratchDeleteAfterDays` (7), with the rule of the pair that already exists, and they are the server's settings, not a client's.
A session an agent creates from a scratch session is another scratch session with a folder of its own, and it never shares its creator's folder as a child does ([0033](0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)).
It runs, shows and counts like any session: states, subagents, the sessions MCP and the permission levels are the same.

This narrows 0063: a scratch folder is the one folder a person uses in Carrier that is not a project.

## Alternatives considered

A hidden project per scratch: rejected.
It fills `projects.json` with uuids, the engine and the projects page would have to skip them, and a project's removal rules ([0040](../projects/0040-deleting-a-project-from-disk-is-only-for-what-carrier-made-and-goes-to-the-trash.md)) are about the person's folders, not these.

A single project called Scratch with a worktree for each session: rejected.
It is not a repository, so there is nothing to cut a worktree from.

A new value `scratch` of `workspaceKind`: rejected.
That enum is read by every client and host in the summary of a session, and an older one would fail on a value it does not know, while an extra key is ignored.

The same clock keys as the other sessions: rejected.
A scratch session is meant to go in days, and 15 and 30 are for work somebody may return to.

Making the folder when the person opens the page: rejected.
It contradicts 0018, which prepares at the first message, and leaves an empty folder for every page abandoned.

A way to keep a scratch session as a project: cut.
The person did not want it, and what is worth keeping belongs in a project from the start.

## Consequences

Deleting or aging out a scratch session deletes its files with no question, so the files of one are never the only copy of something that matters.
A scratch folder is a folder and not a sandbox: an agent in it can leave it, as in any session.
A host older than this one has no scratch sessions, so a client shows the way in only for a host that says it has them (its `offers`, [0079](../server/0079-a-host-says-its-own-models-and-accounts.md)).
The disk a scratch folder holds is bounded by the delete age.
The Mac and the iPhone show it the same, from the server's row and the rules of the shared package; the iPhone offers it as the first project of each server that says it has scratch sessions.

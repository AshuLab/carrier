# 0104 - An agent names the project of a session it creates, from the registered projects only

- Status: proposed
- Date: 2026-12-18

## Context

`session_create` opens the new session in the folder of its creator (`caller.worktreeBase ?? caller.folder`), and the agent has no tool that lists the projects.
A person who tells an agent "start a session in project X to do Y" gets nothing: the session is opened by hand, or the agent improvises with a shell.
A session that belongs to no project, a scratch session (a session with no project, planned), has no folder worth sharing with the sessions it creates, so for it the gap is a blocker and not a nuisance.
Naming where another agent runs is also the strongest thing an agent can ask of the host: it decides which files that agent can touch and which project actions run when the session is prepared.

## Decision

We add `project_list`, a read-only tool of the sessions MCP that lists the entries of `projects.json` with their name, folder, tags, whether the folder is a repository and whether the folder is still there.
It is offered only where `session_create` is: a provider run, or a mode that does not delegate, is served neither.
We give `session_create` an optional `project`: the name or the folder of one of those entries.
The host reads `projects.json` at each call and resolves `project` against it, and refuses anything that is not an entry with `project.unknown`.
A folder that exists but is not an entry is never accepted.
A name that two entries share is refused with `project.ambiguous` and the folders in question, and the agent repeats the call with a folder.
A project whose folder is gone is listed as such and refused on a create.
A hidden project (hidden from the pickers) is not listed and still resolves by its exact folder, since it is a registered project and hiding it was a tidy-up, not a secret.
With no `project` the call does what it does today.

Everything else about a created session stays as [0089](0089-an-agent-reaches-another-session-only-when-the-person-named-it.md), [0090](0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md) and [0100](0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md) have it: only a turn the person started may create, the level is the higher of the creator's and the person's default for that agent, at most four created sessions work at once, and there is no approval card ([0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).
In a repository the session gets its own worktree cut from the default branch, as today; elsewhere it shares the folder.
The project's actions run at the preparation as when a person opens a session there, and they are the person's commands, never the repository's or the agent's ([0039](../projects/0039-a-projects-actions-are-kept-in-carrier-and-never-read-from-the-repository.md)).
It works for the host's own projects only, like the other tools that take a `host`.

## Alternatives considered

A folder path of any kind: rejected.
An agent that can name any folder of the disk can start another agent anywhere, which a registered project is the person's way of saying yes to.
An allowlist is the same size and keeps the model of what Carrier works in.

An approval card each time: rejected.
[0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md) removed it for delegations because it blocked unattended work, and here the person's own message, which the call requires, has already named the project.

Identifying a project by a generated id: rejected.
A project is its folder ([0041](../projects/0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md)), the name is what the person says, and an ambiguous name has a clear refusal.

## Consequences

An agent can start work in any registered project of the host, hidden ones included when it knows the folder, at a level it already has or the person's default.
The reach of an agent grows from its own folder to the list of projects, which is the point and the cost.
A project's own `defaults` (access, where to work, base branch, agent) do not apply to a created session: it starts as 0100 says, at the higher of its creator's level and the person's global default for that agent, and in a worktree cut from the default branch.
No client protocol changes: the tools reach the agent through the MCP, and `instructions.ts` has to name `project_list` or its test fails.
`project.unknown`, `project.ambiguous` and `project.folderGone` are refusals with codes and their English words ([0055](../design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)).

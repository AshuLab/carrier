# An agent names the project of a session it creates

Status: spec
Source: AshuLab/carrier#2054

## Problem

A person who tells an agent "start a session in project X and do Y" does not get it.
`session_create` opens the new session in the folder of the session that asks (`createSession` takes `caller.worktreeBase ?? caller.folder`), and the agent has no tool that says which projects exist: the sessions MCP lists sessions, accounts, capabilities and provider runs, and no project.
So the person opens the session by hand, or the agent improvises with a shell, which is exactly what the sessions between sessions work was meant to end.
It hurts in ordinary use today, and it is a blocker for scratch sessions (planned, in their own epic), which have no project folder of their own to share.
Diego asked for it on 2026-12-18 as a must for normal use, beyond the scratch case.

## Solution

The agent lists the registered projects and names one when it creates a session, and nothing else about creation changes.
The decision and its rejected alternatives are in [0104](../adr/sessions/0104-an-agent-names-the-project-of-a-session-it-creates-from-the-registered-projects-only.md).

A new read-only tool `project_list` returns the entries of `projects.json`: name, folder, tags, whether it is a repository and whether its folder is still there.
A hidden project is not listed.
The tool is offered only where `session_create` is: a provider run, or a mode that does not delegate, is served neither.

`session_create` takes an optional `project`, a name or a folder.
The host resolves it against `projects.json` at each call, so a project added a minute ago works and one removed does not.
A name is matched against the listed projects; a folder is matched exactly against every entry, hidden ones included, since hiding is a tidy-up and not a secret.
The host refuses with `project.unknown` what is not an entry, with `project.ambiguous` (and the folders) a name two entries share, and with `project.folderGone` an entry whose folder no longer exists.
A folder that exists but is not a project is never accepted: an allowlist, not a path the agent may pick.

Without `project` the call is as today.
In a repository the created session gets its own worktree from the default branch, as it does now; a project that is not a repository shares its folder.
The project's own actions run at the preparation, as when a person opens a session there; they are the person's commands ([0039](../adr/projects/0039-a-projects-actions-are-kept-in-carrier-and-never-read-from-the-repository.md)).

Permission is untouched: only a turn the person started may create, the level is the higher of the creator's and the person's default for that agent ([0100](../adr/sessions/0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md)), four created sessions at most work at once, and there is no approval card ([0036](../adr/sessions/0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).
The person's message is what names the project, so it is the authorization.

`instructions.ts` names `project_list` and says when to pass `project`, and `session_create`'s description stops saying "in this repository".
The card the Mac chat draws for a created session says where it works ("In this repository, in a worktree of its own", `chatHandOverWhereSession`), which is false once `project` is passed: when the call names a project the card says "In project <name>", the name as the agent passed it, and says nothing about a worktree, which depends on whether the project is a repository.

## Scope

1. An agent can list the projects - done when `project_list` returns name, folder, tags, repository and folder-present for each entry of `projects.json`, and leaves out a hidden one - seam: the sessions MCP tool called through `src/sessions/mcp.test.ts`.
2. An agent can create a session in a named project - done when `session_create` with `project` set to a listed name, or to its folder, creates the session in that project: a worktree from the default branch in a repository, the shared folder otherwise - seam: `sessions.test.ts` (`createSession` over the fakes) and the tool in `mcp.test.ts`.
3. A folder that is not a listed project is refused - done when `project.unknown` comes back for a path that exists but is no entry and for a name that matches nothing, no session is created, and an entry whose folder is gone returns `project.folderGone` - seam: `mcp.test.ts`.
4. A shared name asks for the folder - done when two entries with one name return `project.ambiguous` with both folders, and the folder resolves it - seam: `mcp.test.ts`.
5. A hidden project resolves by its exact folder and never by name - done when the folder of a hidden entry creates the session and its name returns `project.unknown` - seam: `mcp.test.ts`.
6. Without `project` nothing changes - done when the existing `session_create` tests pass untouched - seam: the existing `mcp.test.ts` and `sessions.test.ts` cases.
7. Permission is the one of any created session - done when a session created in a project starts at the level 0100 gives, counts toward the four at once, needs no approval and is refused for a turn the person did not start - seam: `sessions.test.ts`.
8. The project's actions run at the preparation - done when a project with an action runs it for a session created in it - seam: `sessions.test.ts` over the fake shell (`shell-effects.test.ts` pattern).
9. The agent is told - done when the instructions name `project_list` and `project` and `session_create`'s description no longer says "in this repository" - seam: `instructions.test.ts`.
10. The docs follow - done when the sessions-between-sessions spec, the glossary, the CHANGELOG and `docs/macos/chat.md` say it - no tests: prose.
11. The card says where it works - done when the hand-over card of a `session_create` that names a project says "In project <name>" in English and Spanish, and one that names none still says "In this repository, in a worktree of its own" - seam: the delegation words in `apple/Tests/CarrierCoreTests/Chat` (`DelegationTests`), and `pnpm design:check` for the copy.

## Decisions

- The shape is in [0104](../adr/sessions/0104-an-agent-names-the-project-of-a-session-it-creates-from-the-registered-projects-only.md); the tool is `project_list`, the parameter is the string `project`, resolved by the host at each call.
- Hidden projects are unlisted and resolve by exact folder only; Diego chose it on 2026-12-18 over refusing them and over listing them with a mark.
- The tool only reads the host's own `projects.json`; `session_create` stays on its own host, like every tool that takes `host`.
- Lost:
  - An arbitrary folder path: an agent could start another agent anywhere on the disk.
  - An approval card per call: 0036 removed it for delegations because it blocks unattended work, and the person's message already names the project.
  - An id for a project: a project is its folder and the name is what the person says.
  - One brief with scratch sessions: this one is useful alone and ships first, scratch sessions reuse it.
  - Refusing hidden projects: hiding is a tidy-up, so an agent given the exact folder by the person should reach it.
  - Listing hidden projects with a mark: it fills the list the model reads with entries the person tucked away.

## Out of scope

- Projects of another host: `session_create` stays on the host's own, like every tool that takes `host`.
- Choosing a branch or turning the worktree off: the default branch with a worktree, as now.
- Creating, editing or removing projects from the MCP.
- Provider runs (`provider_run_start`) and children, which run in their parent's folder ([0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)).
- Any change to levels, the four-session limit or what wakes the creator.

## Open questions

- Whether the words in `instructions.ts` are enough for a model to call `project_list` and pass `project` when the person says "in project X", and not before; only a real session with each harness answers it.

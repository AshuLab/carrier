# src/sessions

The sessions service ([ADR 0013](../../docs/adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md)), a process of its own that holds user sessions and shares no state with the engine.
It starts from the Carrier folder alone (ADR 0016), reads `providers.json` at each request through `account.ts` (ADR 0020), and writes `engine.json` and skills (`engine-requests.ts`, `skill-requests.ts`).
It keeps its state in `<folder>/sessions/`, settings in `<folder>/sessions.json` (paths: `config/places.ts`).

Adding a request to `sessions.sock`: follow the checklist in [`src/control/AGENTS.md`](../control/AGENTS.md#adding-a-request-to-a-socket).
Adding a `sessions.json` field: [`src/config/AGENTS.md`](../config/AGENTS.md#adding-a-config-field).

## Files

- `config.ts`: that file's schema, its defaults and the paths of the folder.
- `host.ts`: its lifecycle (lock, `sessions.db`, socket).
- `attachments.ts`: the files of a message (`claimAttachments`, `releaseAttachments`, `sweepPending`); `attachment-uploads.ts`: how a client that cannot write to `pending` puts a file there, one handle per connection ([spec](../../docs/specs/sessions-service.md#attachments)).
  A chunk must stay under the 1 MiB frame of `src/connection/remote/gateway.ts`.
  A new refusal needs its code in `design/copy` (`text.attachment.*`, en and es) and `UPDATE_FIXTURES=1 pnpm vitest run src/sessions/text-codes.test.ts`.
- `server.ts`: the socket (`sessions.sock`, a strict request union and a hello like the engine's).
- `offers.ts`: what the host offers and its revision ([ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md), [spec](../../docs/specs/sessions-service.md#offers)); `changes.ts` says it changed (`subscribe { offers }`).
- `projects-rev.ts`: the revision of the projects list ([ADR 0081](../../docs/adr/server/0081-a-host-says-when-its-projects-change.md), [spec](../../docs/specs/sessions-service.md#projects-notices)); `changes.ts` says it changed (`subscribe { projects }`).
  A new writer of `projects.json` in the service calls `changes.projectsChanged()` after it writes, or no client hears it.
- `harness-models.ts`: the full model ids of a harness as a role names them (`harnessModels`; Antigravity's come from `agy models` on the host; [spec](../../docs/specs/sessions-service.md#models-of-a-harness-for-a-role), [ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md), ADR 0084).
- `changes.ts`: the change hub, the one place that says the sessions changed ([ADR 0076](../../docs/adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md), [spec](../../docs/specs/sessions-service.md#change-notices)).
  A write that `list` or `events` shows calls `rowChanged(id)` (a row written through `updateRow`, or the live, background and preparation marks) or `store` (an event), or `changes.sessionsChanged()` and `changes.sessionChanged(id)` for what has no row to write; `session-data.ts` says `changed` when a row's lines or pull request differ.
  A new write to a session that a list or `events` shows goes through them, or no client hears it.
  `filesChanged(id)` is the explorer's `files` notice (`subscribe { fileSessionIds }`): `file-watch.ts` and a turn that ends call it; it keeps nothing awake.
- `idle.ts`: the rule that ends the host.
- `sessions.ts`: what the requests do (open, send, events, close, the idle close, `openPlan`, `fork`, children, `switchAgent`; [spec](../../docs/specs/sessions-service.md#the-code-behind-the-requests)).
  An archive of a live idle session does not wait for its agent to end; a delete does: its worktree cannot go under a running agent.
  `openPlan` turns a plan into a `preparing` session whose steps run in the background and are stored as `step` events (ADR 0018, [spec](../../docs/specs/session-prepared-on-first-message.md)); a project's actions (ADR 0039, `runActions`) are read from `projects.json` at each preparation ([projects spec](../../docs/specs/projects.md)).
  A child session (`parentSessionId`, ADR 0033) inserts its row first, with no `await` before, so it holds one of the parent's four slots while it opens; `refuseChild` keeps its level and identity from changing.
  Sessions an agent reaches ([spec](../../docs/specs/sessions-an-agent-can-reach.md)): `references` name them, `reaches` keeps them (ADR 0089); create, send, stop need `Turn.byPerson` (ADR 0090).
  A created session's first task end owes its creator a wake (ADR 0099), and a provider run's end owes its parent one (ADR 0101, the same `creatorTold`, `creatorWake` and `wakeCreator`, `provider_run_wait` in the place of `session_wait`): `tellCreator` keeps it in `creatorWake` and `wakeCreator` delivers every one owed in one turn, reopening a closed creator, waiting for a busy one (`touch` to idle, `attach` and the end of a switch run it again), leaving a notice for an archived one, and for one that waits with `session_wait` (`waitingOn`) the wake stays owed in `creatorWake` (a host that stops with the wait open still delivers it) until the wait that reports the end takes it off and leaves the notice, `answered`; a wait cut off by the end of its creator's turn delivers it, `abandonWaits`, and `wakePending`, which the host calls once its MCP is up, for what was pending.
  `switchAgent` (ADR 0032) opens the new conversation before it closes the old one, so a refusal leaves the session as it was; every request checks `switching`.
  `regenerateTitle` (ADR 0038), `regenerateTitles` and `autoTitle` write titles with the text generator.
  What comes back to a creator or parent is also a `handback` event, stored in the creator and never changed: `tellCreator` stores it in the same transaction as its mark, at the moment a created session's first task ends or a provider run ends and before the wake (so an archived creator and one that waits with `session_wait` have it too, and a deleted one does not), and `handBack` stores one each time the child starts waiting for an approval (once for parallel approvals); the notice of an end (`noticeOfEnd`) says `waited` when a `session_wait` or `provider_run_wait` gave the creator the answer, and not when it was archived or the wake failed, which is what the app's answer row reads to say whether the chat has it; the app draws it as the answer row ([spec](../../docs/specs/sessions-between-sessions.md)).
- `text-generator.ts`, `title-prompt.ts`: the text-generator port (`realTextGenerator`, `FakeTextGenerator` in `fake.ts`) and the title prompt.
- `session-data.ts`, `pull-requests.ts`: the `diff` and `pr` of a `list` row, read in a background sweep ([spec](../../docs/specs/sessions-service.md#decisions)).
- `plan.ts`: the plan's request schema and step types.
- `references.ts`: the `@` tags.
- `shell.ts`: the port a project's actions run through (`realShell`, its own process group); `FakeShell` in `fake.ts`, and no test runs a real command.
- `runner.ts`: the chat runner port, with `fake.ts` its test double; `claude.ts`, `codex.ts`, `agy.ts`: the Claude, Codex, Antigravity adapters.
- `folder.ts`: the check of a session's folder (never inside `<folder>/engine/`), `checkProjectsFolder` and `checkProjectFolder` (shared table: `macos/Tests/Fixtures/project-folder.json`), and `sameRepository` (`macos/Tests/Fixtures/same-repository.json`).
- `projects.ts`: what the service brings onto the Mac with the person's `gh` login (ADR 0015, 0063): `cloneRepo`, `githubRepos`, `repoBranches`, the projects requests ([spec](../../docs/specs/sessions-service.md#the-code-behind-the-requests), [worktrees](../../docs/specs/worktree-state-in-projects.md)).
  A preparation that succeeded registers its folder in `projects.json` if a project can be there.
- `disk.ts`: what a project takes on disk, behind `projects` ([how](../../docs/specs/sessions-service.md#refusals-and-config-requests-in-the-code)).
- `browse.ts`: `hostInfo`, `listProjects` and `listDirectory`, what a front-end asks of the host's disk (same section).
- `ChatRefused`, `project-edits.ts`, `providers-requests.ts`, `engine-reload.ts`: [refusals and config requests](../../docs/specs/sessions-service.md#refusals-and-config-requests-in-the-code).
- `providers.ts`: the `providers` request (accounts with their state, the editor's fields; from `doctor/detect.ts`).
- `engine-requests.ts` also answers `getEngineConfig`, `listForgeAgents` and `getEngineSetup` (the `gh` login and the bots), the reads that go with its writes, and `createEngineConfig`, which makes `engine.json` once and never over a file ([ADR 0088](../../docs/adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)); the reads name no capability.
- `mcp.ts`: the sessions MCP (ADR 0024), a loopback HTTP server the host starts before `sessions.sock`; toolkits under `mcp/` ([spec](../../docs/specs/sessions-mcp-engine.md)).
  `defineTool`: every tool declares its access level and is listed and callable only for a token with the capability it needs (`provider_run_start` needs `act`); a `delegation` tool also needs `sessions.delegationRefusal` (`levels.ts`) to find none, checked again on the call.
- `instructions.ts`: what every agent is told (`chatInstructions`: Carrier, Mermaid, MCP tools), sent on every non-probe open; a new MCP tool must be named here or its test fails.
  Claude always runs on the `claude_code` preset with this appended after any `--append-system-prompt[-file]` launch args; Codex appends it after `developer_instructions`.
- `handoff.ts`: `buildHandoff`, a switched session's handoff (16,000 bytes at most), appended at the end of those instructions.
- `levels.ts`: the four permission levels as pure data (`levelOf`, `childOptions`, `createdOptions`; ADR 0036, and ADR 0100 for a created session: the higher of its creator's level and the person's default).
- `git.ts`: the port to git (`realGit`, `FakeGit` in `fake.ts`); `retryingOnLock` redoes a fetch or prune once on a `.lock` (`execution/git-lock.ts`, shared with the engine).
- `workspace.ts`: what a folder is as a repository, and its fetch, and `projectOfRepository`, the project whose `origin` is a repository (a fork is another).
- `names.ts` and `words.ts`: the worktree name, where a worktree lives and `checkWorktreeClash` (shared table: `macos/Tests/Fixtures/worktree-clash.json`).
- `worktree.ts`: the creation, the delete preview and the removal of a session's worktree under `<folder>/sessions/worktrees` ([ADR 0014](../../docs/adr/projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)).
- `project-refs.ts`: what a project's repository holds, whether each is safe to remove and its removal; a client names things only by the ids of a fresh listing, and each removal is checked again just before git is asked. `engine-epics.ts` asks the engine which epics run, whose things are never removed.
- `transcript.ts`: the redact-then-cut limits.
- `schema.ts`, `db.ts`, `migrations/`: its own database (`pnpm db:generate` generates both).

## Its client and usage

`terminal/cli/commands/chat.ts` is its client and starts it detached (`detached.ts`, shared with `start`).
`providers.json` may carry `label`, `icon`, `color` on an account (the icons and colors are in `src/config/providers.ts`; [how](../../docs/macos/settings-app.md)) and `textGenerators` and `textGenerator`.
It also answers `usage` and `usageOverride` through [`src/usage`](../usage/AGENTS.md).
`terminal/cli/commands/usage.ts` is `carrier usage`, which checks the hello lists `usage` and waits 45 s for it.

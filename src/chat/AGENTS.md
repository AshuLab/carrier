# src/chat

The chat host ([ADR 0013](../../docs/adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md)), a process of its own that holds user sessions and shares no state with the engine.
It starts from the Carrier folder alone (ADR 0016), reads `providers.json` at each request through `account.ts` (ADR 0020), and writes `engine.json` and skills (`engine-requests.ts`, `skill-requests.ts`).
It keeps its state in `<folder>/chat/`, settings in `<folder>/chat.json` (paths: `config/places.ts`).

Adding a request to `chat.sock`: follow the checklist in [`src/control/AGENTS.md`](../control/AGENTS.md#adding-a-request-to-a-socket).
Adding a `chat.json` field: [`src/config/AGENTS.md`](../config/AGENTS.md#adding-a-config-field).

## Files

- `config.ts`: that file's schema, its defaults and the paths of the folder.
- `host.ts`: its lifecycle (lock, `chat.db`, socket).
- `server.ts`: the socket (`chat.sock`, a strict request union and a hello like the engine's).
- `idle.ts`: the rule that ends the host.
- `sessions.ts`: what the requests do (open, send, events, close, the idle close of a session no request names, `openPlan`, `fork`).
  An archive of a live idle session does not wait for its agent to end; a delete does: its worktree cannot go under a running agent.
  Both stop its processes, then recheck.
  `openPlan`: a plan becomes a `preparing` session; its steps (`clone`, `fetch`, `worktree`, `checkout`, `action`) run in the background as `step` events (ADR 0018; `startFrom`, `worktreeStart`, fetch before cut: [spec](../../docs/specs/session-worktrees.md)).
  Project actions (ADR 0039, `runActions`; [projects spec](../../docs/specs/projects.md)) are read from `projects.json` on each preparation: `afterClone` after `clone`, `newWorktree` after `worktree`/`checkout` and before the agent; `restore` (`folderOf`) runs `newWorktree` when a cleaned folder returns (`restoring`: cleanup, delete, archive refuse, `summary` says `running`).
  Stop or `cancelPreparation` aborts the running action; restore keeps its folder and the next open resumes from that action, `retryPreparation` repeats a failed preparation from where it stopped, `cancelPreparation` deletes the session and answers the plan.
  A child session (`parentSessionId`, `startChild` of `delegate_start`, ADR 0033) runs its own agent in its parent's folder with options lowered to the parent's level.
  Its row is inserted first (no `await` before) to claim one of the parent's four slots and its `delegationRequestId` (never in a summary) while opening, and is removed on failure.
  The list omits children; a parent's summary carries `children`.
  `refuseChild` refuses `send`, `resume`, `archive`, `delete`, `rename`, `regenerateTitle`, `setOption`, `fork` and switch on a child; `interrupt`, `close`, `answer`, `events` still work.
  It opens with `child: true` (Allow and Deny only); its MCP token never gets `act`.
  `cancelChild` (`delegate_cancel`) closes the child's conversation, which frees its slot.
  Other sessions ([spec](../../docs/specs/sessions-an-agent-can-reach.md)): `send` and a plan take `references` (`references.ts`), what the text names beside its words; the stored message keeps the text and them, the agent gets words.
  A session named with `@` joins the sender's `reaches` column, which is what `related` (so `session_read`), `sendToSession` and `stopSession` check (ADR 0070); one not in it answers as unknown.
  `createSession`, `sendToSession` and `stopSession` need a turn the person's message opened (`Turn.byPerson`), so a session driven by another drives none (ADR 0071).
  A created session is a user session through `openPlan`, with `createdBySessionId`; `tellCreator` leaves a notice in the creator when its first turn ends or its preparation fails.
  A message from a session with less permission reopens the receiver lowered and keeps its options in `ownOptions` (`reopenWith`: a live change would leave Codex's session allowances above the lower sandbox, [research](../../docs/research/allowances-after-lowering-a-session.md)); the person's next `send` reopens it with its own.
  `switchAgent` (ADR 0032) moves an idle session to another agent: the new conversation opens with the handoff as its `instructions`, then the old one closes, so a refusal leaves the session intact.
  The session enters `switching` (checked by every request and a second switch), detaches the old conversation, emits `switched: { from, to }`, and later opens/resumes pass the handoff again.
  `regenerateTitle` ([ADR 0038](../../docs/adr/agents/0038-a-text-generator-is-declared-in-providers-json-and-the-chat-host-writes-session-titles-with-it.md)) rewrites one title with the text generator, `regenerateTitles` queues first-line ones, `autoTitle` titles after the first ok reply.
- `text-generator.ts`, `title-prompt.ts`: the text-generator port (`realTextGenerator`, `FakeTextGenerator` in `fake.ts`) and the title prompt.
- `session-data.ts`, `pull-requests.ts`: the `diff` and `pr` of a `list` row, read in a background sweep ([spec](../../docs/specs/chat-host.md)).
- `plan.ts`: the plan's request schema and step types.
- `references.ts`: the `@` references of a message (a session or an agent) and the words the agent gets for them.
- `shell.ts`: the port a project's actions run through (`realShell`: its own process group, SIGKILL after 3 s); `FakeShell` in `fake.ts`, and no test runs a real command.
- `runner.ts`: the chat runner port, with `fake.ts` its test double; `claude.ts`, `codex.ts`, `agy.ts`: the Claude, Codex, Antigravity adapters.
  Codex's `usageLimitExceeded` (not retried) is an `error` with `reason: 'usage_limit'` before `turn_end`; `resetsAt` is from `account/rateLimits/read`, else `resetText`.
- `folder.ts`: the check of a session's folder (never inside `<folder>/engine/`), `checkProjectsFolder` and `checkProjectFolder` (shared table: `macos/Tests/Fixtures/project-folder.json`), and `sameRepository`, whether two addresses are one repository (`macos/Tests/Fixtures/same-repository.json`).
- `projects.ts`: what the chat brings onto the Mac via `gh` under the projects folder (ADR 0015): `cloneRepo` (shared by waiters, stops when none wait, throttled progress), `createProject`, `githubRepos`, `repoBranches`.
  A succeeded preparation registers its folder in `projects.json` when allowed (`register`, `checkProjectFolder`, else a notice; `bring` fetches an existing project; origin `created`/`cloned`/`added`; ADR 0063).
  The `projects` capability: `cloneProject` clones in the background into `<parent or projects>/<owner>/<name>` (or returns `alreadyProject` via `projectOfRepository`); `newProject` runs `git init -b main` under `<parent or projects>/local/<name>` (`created`); both refuse taken names, Carrier folders or mismatched `projects.json`.
  `projectClones` lists running and failed clones (kept till `dismissClone`); a running clone holds idle exit, stop aborts it.
  `projectWorktrees` (`sessions.ts`, joins `chat.db`) returns the main clone and worktrees with branch, session, age, `activity`, `integration` and `pullRequest` (`worktreeIntegration`, [spec](../../docs/specs/worktree-state-in-projects.md)); it and `cleanProjectWorktrees` refresh open PRs first (`data.refresh`).
  `removeProjectWorktree` clears one worktree (`clearWorktree`, branch stays), refused if open or dirty; `cleanProjectWorktrees` (`run`) cleans Merged/In main ones with a session and nothing open.
- `disk.ts`: what a project takes on disk, behind `projects` ([how](../../docs/specs/chat-host.md#refusals-and-config-requests-in-the-code)).
- `ChatRefused`, `project-edits.ts`, `providers-requests.ts`, `engine-reload.ts`: [refusals and config requests](../../docs/specs/chat-host.md#refusals-and-config-requests-in-the-code).
- `providers.ts`: the `providers` request (accounts with their state, `unadded`, local servers, `textGenerator` or `problem`; from `doctor/detect.ts`).
- `mcp.ts`: the chat MCP (ADR 0024), a loopback HTTP server the host starts before `chat.sock`; toolkits under `mcp/`.
  `McpSessionRegistry`: a hashed bearer token per live conversation, revoked by `invocationId` at its end.
  `defineTool`: every tool declares its access level and is listed and callable only for a token with the capability it needs (`delegate_start` needs `act`); a `delegation` tool also needs `sessions.delegationRefusal` (`levels.ts`) to find none, checked again on the call.
  Every tool is handed to the adapters by name (`tools` of `ChatRunner.open`) and runs unasked (Claude: `allowedTools`, `canUseTool` in `plan`). `delegate_wait` uses `waitChildren`; `session_read` also reads `related` sessions; `mcp/sessions.ts` has `sessions`, `session_create`, `session_send` and `session_stop`.
- `instructions.ts`: what every agent is told (`chatInstructions`: Carrier, Mermaid, MCP tools), sent on every non-probe open; a new MCP tool must be named here or its test fails.
  Claude always runs on the `claude_code` preset with this appended after any `--append-system-prompt[-file]` launch args; Codex appends it after `developer_instructions`.
- `handoff.ts`: `buildHandoff`, a switched session's handoff (≤16,000 bytes), appended at the end of those instructions.
- `levels.ts`: the four permission levels as pure data (`levelOf`, `childOptions`; ADR 0036).
- `health.ts`: the `health` request (`git`, `gh` and each agent's CLI, verdicts only; [spec](../../docs/specs/chat-host.md)).
- `git.ts`: the port to git (`realGit`, `FakeGit` in `fake.ts`); `retryingOnLock` redoes a fetch or prune once on a `.lock` (`execution/git-lock.ts`, shared with the engine).
- `workspace.ts`: what a folder is as a repository, and its fetch, and `projectOfRepository`, the project whose `origin` is a repository (a fork is another).
- `names.ts` and `words.ts`: the worktree name, where a worktree lives (`worktreeDirectory`, `worktreePath`) and `checkWorktreeClash` (shared table: `macos/Tests/Fixtures/worktree-clash.json`).
- `worktree.ts`: the creation, the delete preview and the removal of a session's worktree under `<folder>/chat/worktrees` ([ADR 0014](../../docs/adr/projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)).
- `transcript.ts`: the redact-then-cut limits.
- `schema.ts`, `db.ts`, `migrations/`: its own database (`pnpm db:generate` generates both).

## Its client and usage

`terminal/cli/commands/chat.ts` is its client and starts it detached (`detached.ts`, shared with `start`).
Its hello lists `accountIdentity` (`providers.json` may carry `label`, `icon`, `color` on an account) and `accountPalette` (the later icons and colors in `src/config/providers.ts`); the app writes those keys only while the hello lists them (an older host's strict schema refuses them; [how](../../docs/macos/settings-app.md)).
Its hello lists `textGenerators` when `providers.json` may carry `textGenerators` and `textGenerator`; the app writes those keys only while it is there.
It also answers `usage` and `usageOverride` through [`src/usage`](../usage/AGENTS.md).
`terminal/cli/commands/usage.ts` is `carrier usage`, which checks the hello lists `usage` and waits 45 s for it.

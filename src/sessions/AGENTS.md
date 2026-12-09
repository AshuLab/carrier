# src/sessions

The sessions service ([ADR 0013](../../docs/adr/sessions/0013-the-sessions-host-is-its-own-process-with-an-adapter-per-provider.md)), a process of its own that holds user sessions and shares no state with the engine.
It starts from the Carrier folder alone (ADR 0016), reads `providers.json` at each request through `account.ts` (ADR 0020), and writes `engine.json` and skills (`engine-requests.ts`, `skill-requests.ts`).
It keeps its state in `<folder>/sessions/`, settings in `<folder>/sessions.json` (paths: `config/places.ts`).

Adding a request to `sessions.sock`: follow the checklist in [`src/control/AGENTS.md`](../control/AGENTS.md#adding-a-request-to-a-socket).
Adding a `sessions.json` field: [`src/config/AGENTS.md`](../config/AGENTS.md#adding-a-config-field).

## Files

- `config.ts`: that file's schema, its defaults and the paths of the folder.
- `host.ts`: its lifecycle (lock, `sessions.db`, socket).
- `attachments.ts`: the files of a message: `claimAttachments` moves each copy still in `sessions/pending` into its session when the message is sent, `releaseAttachments` puts them back for a cancelled first message, and `sweepPending` removes what stays a day.
- `attachment-uploads.ts`: how a client that cannot write to `pending` puts a file there (`beginAttachment`, `putAttachmentChunk`, `finishAttachment`, `discardAttachment`; [spec](../../docs/specs/sessions-service.md#attachments)). `server.ts` answers them from the connection itself (`uploads.connect()`, one handle per connection, closed with it), so an upload belongs to its connection. The partial is `pending/<id>.part/<name>` and the whole is `pending/<id>/<name>`. The limits (25 MiB a file, 32 KiB a chunk, 4 open a connection, 1 GiB in pending) are constants there; a chunk must stay under the 64 KiB frame of `src/connection/remote/gateway.ts`. A new refusal needs its code in `design/copy` (`text.attachment.*`, en and es) and `UPDATE_FIXTURES=1 pnpm vitest run src/sessions/text-codes.test.ts`.
- `server.ts`: the socket (`sessions.sock`, a strict request union and a hello like the engine's).
- `offers.ts`: what the host says it offers (`offers`, the accounts as the client draws them, whether each one's program is found, and the revision, a digest of content), [ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md); `changes.ts` says it changed (`subscribe { offers }`).
- `projects-rev.ts`: the revision of the projects list (`listProjects` answers `rev`, a digest of the entries of `projects.json` and whether each folder is there and is a git repository), [ADR 0081](../../docs/adr/server/0081-a-host-says-when-its-projects-change.md); `changes.ts` says it changed (`subscribe { projects }`). A new writer of `projects.json` in the service calls `changes.projectsChanged()` after it writes, or no client hears it.
- `harness-models.ts`: the models of a harness no chat serves (`harnessModels`, Antigravity's: the host runs `agy models` with the account's `command` and the host's environment, 20 s, its own process group, a typed refusal on failure; `parseAgyModels`), kept in `sessions.ts` for the revision of the offers and ten minutes ([ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md#models-of-a-harness-with-no-chat-adapter)).
- `changes.ts`: the change hub, the one place that says the sessions changed ([ADR 0076](../../docs/adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md), [spec](../../docs/specs/sessions-service.md#change-notices)).
  `createSessions` makes it (`changes`) and `host.ts` hands it to the socket: `subscribe` is answered in `server.ts` for its own connection (`changes.connect`), and a closed connection drops its subscriptions.
  A write that `list` or `events` shows calls `rowChanged(id)` (a row written through `updateRow`, or the live, background and preparation marks) or `store` (an event), or `changes.sessionsChanged()` and `changes.sessionChanged(id)` for what has no row to write (a delete, a streaming word, clone progress); `session-data.ts` says `changed` when a row's lines or pull request differ.
  A new write to a session that a list or `events` shows goes through them, or no client hears it.
  A watched session is never armed for the idle close (`armIdle`); `watchedChanged` re-arms it when its last watcher goes.
  Notices coalesce to one per `COALESCE_MS` for each connection and topic, tested with a `FakeClock`.
- `idle.ts`: the rule that ends the host.
- `sessions.ts`: what the requests do (open, send, events, close, the idle close of a session no request names, `openPlan`, `fork`).
  An archive of a live idle session does not wait for its agent to end; a delete does: its worktree cannot go under a running agent.
  Both stop its processes, then recheck.
  `openPlan`: a plan (a folder, a repository to clone or a new project, with a branch or a worktree) becomes a `preparing` session; its steps (`clone`, `fetch`, `worktree`, `checkout`, `action`) run in the background and are stored as `step` events (ADR 0018; `startFrom`, `worktreeStart` and the fetch before the cut: [spec](../../docs/specs/session-worktrees.md)).
  A start with no agent (`open` or a plan) takes the `newSession` defaults of `sessions.json` through `startingWith` (ADR 0080, step 4); `getSessionsSettings` reads them back and `editSessionsSettings` writes them.
  A project's actions (ADR 0039, `runActions`; rules and environment: [projects spec](../../docs/specs/projects.md)) are read from `projects.json` at each preparation: `afterClone` after the `clone` step, `newWorktree` after `worktree` or `checkout` and before the agent; `restore` (`folderOf`) runs the `newWorktree` ones when a cleaned folder comes back, one per session (`restoring`: cleanup, delete, archive refuse, `summary` says `running`).
  A stop or `cancelPreparation` aborts the running action; a restore keeps its folder and the next open goes on from that action, `retryPreparation` repeats a failed preparation from where it stopped, `cancelPreparation` deletes the session and answers the plan.
  A child session (`parentSessionId`, `startChild` of `delegate_start`, ADR 0033) is a session of its own agent in its parent's folder, with its options lowered to the parent's level.
  Its row is inserted first (no `await` before), so it holds one of the parent's four slots and its `delegationRequestId` (never in a summary) while it opens, and goes if the open fails. The list leaves children out; a parent's summary has `children`.
  `refuseChild` refuses `send`, `resume`, `archive`, `delete`, `rename`, `regenerateTitle`, `setOption`, `fork` and a switch on a child; `interrupt`, `close`, `answer`, `events` work as usual. It opens with `child: true` (Allow and Deny only); its MCP token never gets `act`.
  `switchAgent` (ADR 0032) moves an idle session to another agent: the new conversation opens with the handoff as its `instructions`, the old one closes after that, so a refusal leaves the session as it was.
  The session is in `switching`, which every request and a second switch check; the old conversation is detached. The notice has `switched: { from, to }`; later opens and resumes pass the handoff again.
  `regenerateTitle` ([ADR 0038](../../docs/adr/agents/0038-a-text-generator-is-declared-in-providers-json-and-the-sessions-host-writes-session-titles-with-it.md)) rewrites one title with the text generator, `regenerateTitles` queues the first-line ones, `autoTitle` titles a session after its first ok reply.
- `text-generator.ts`, `title-prompt.ts`: the text-generator port (`realTextGenerator`, `FakeTextGenerator` in `fake.ts`) and the title prompt.
- `session-data.ts`, `pull-requests.ts`: the `diff` and `pr` of a `list` row, read in a background sweep ([spec](../../docs/specs/sessions-host.md)).
- `plan.ts`: the plan's request schema and step types.
- `shell.ts`: the port a project's actions run through (`realShell`: its own process group, SIGKILL after 3 s); `FakeShell` in `fake.ts`, and no test runs a real command.
- `runner.ts`: the chat runner port, with `fake.ts` its test double; `claude.ts` and `codex.ts` are the Claude and Codex adapters.
  Codex's `usageLimitExceeded` (not retried) is an `error` with `reason: 'usage_limit'` before `turn_end`; `resetsAt` is from `account/rateLimits/read`, else `resetText`.
- `folder.ts`: the check of a session's folder (never inside `<folder>/engine/`), `checkProjectsFolder` and `checkProjectFolder` (shared table: `macos/Tests/Fixtures/project-folder.json`), and `sameRepository`, whether two addresses are one repository (`macos/Tests/Fixtures/same-repository.json`).
- `projects.ts`: what the sessions service brings onto the Mac with the person's `gh` login, under the projects folder (ADR 0015).
  `cloneRepo` (waiters share one clone, which stops when nobody waits; progress lines pass on, one a second; the clone step of a plan runs it, it is no request of its own), `githubRepos`, `repoBranches`.
  A preparation that succeeded registers its folder in `projects.json`, if a project can be there (`register`, `checkProjectFolder`, else a notice; `bring` fetches a repository that is a project already; origin `created`, `cloned` or `added`; ADR 0063).
  The projects requests: `cloneProject` clones in the background into `<parent or projects folder>/<owner>/<name>`, answers at once and registers; for a repository already a project (`projectOfRepository`) it answers `alreadyProject` with its folder; `newProject` makes `<parent or projects folder>/local/<name>` with `git init -b main`, origin `created`; both refuse a taken name, a parent inside Carrier's folders or a mismatched `projects.json`.
  `listProjectClones` lists clones running and failed (kept till `dismissClone`); a running clone holds the idle exit, a stop aborts it.
  `listProjectWorktrees { folders }` (`sessions.ts`, up to 100 folders at once, one `{ folder, worktrees }` or `{ folder, error }` each; joins `sessions.db`) answers a project's main clone and worktrees with branch, session, age, `activity`, `integration` and `pullRequest`, behind `worktreeIntegration` ([spec](../../docs/specs/worktree-state-in-projects.md)); it, `previewProjectCleanup` and `cleanProjectWorktrees` first refresh the open pull requests (`data.refresh`); the main clone keeps a `state` for the Trash.
  `removeProjectWorktree` takes one folder (`clearWorktree`, the branch stays), refused while its session is open or it has uncommitted changes; `previewProjectCleanup { folder }` lists the Merged or In main ones with a session and nothing open that `cleanProjectWorktrees { folder }` then removes; `deleteProjectFolder { path }` is in `project-delete.ts` and `sessions.ts` ([how](../../docs/specs/sessions-service.md)).
- `disk.ts`: what a project takes on disk, behind `projects` ([how](../../docs/specs/sessions-host.md#refusals-and-config-requests-in-the-code)).
- `browse.ts`: `hostInfo`, `listProjects` and `listDirectory`, what a front-end asks of the host's disk ([how](../../docs/specs/sessions-service.md)).
- `ChatRefused`, `project-edits.ts`, `providers-requests.ts`, `engine-reload.ts`: [refusals and config requests](../../docs/specs/sessions-host.md#refusals-and-config-requests-in-the-code).
- `providers.ts`: the `providers` request (accounts with their state, the editor's fields and `uses`, `fileExists`, `unadded`, local servers, `textGenerator` or `problem`; from `doctor/detect.ts`).
- `doctor-requests.ts`: `listDoctorChecks`, the checks of `carrier doctor` run on the host with `runDoctor` (120 s, one run shared).
- `engine-requests.ts` also answers `getEngineConfig` (`config/engine-read.ts`) and `listForgeAgents` (`terminal/wizard/forge-registry.ts`), the reads that go with its writes; both name no capability.
- `mcp.ts`: the sessions MCP (ADR 0024), a loopback HTTP server the host starts before `sessions.sock`; toolkits under `mcp/`.
  `McpSessionRegistry`: a hashed bearer token per live conversation, revoked by `invocationId` at its end.
  `defineTool`: every tool declares its access level and is listed and callable only for a token with the capability it needs (`delegate_start` needs `act`); a `delegation` tool also needs `sessions.delegationRefusal` (`levels.ts`) to find none, checked again on the call.
  Every tool is handed to the adapters by name (`tools` of `ChatRunner.open`) and runs unasked (Claude: `allowedTools`, `canUseTool` in `plan`). `delegate_wait` uses `waitChildren`; `history` also reads `related` sessions.
- `handoff.ts`: `buildHandoff`, a switched session's handoff, 16,000 bytes at most, the `instructions` of `ChatRunner.open`.
- `levels.ts`: the four permission levels as pure data (`levelOf`, `childOptions`; ADR 0036).
- `health.ts`: the `health` request (`git`, `gh` and each agent's CLI, verdicts only; [spec](../../docs/specs/sessions-host.md)).
- `git.ts`: the port to git (`realGit`, `FakeGit` in `fake.ts`); `retryingOnLock` redoes a fetch or prune once on a `.lock` (`execution/git-lock.ts`, shared with the engine).
- `workspace.ts`: what a folder is as a repository, and its fetch, and `projectOfRepository`, the project whose `origin` is a repository (a fork is another).
- `names.ts` and `words.ts`: the worktree name, where a worktree lives (`worktreeDirectory`, `worktreePath`) and `checkWorktreeClash` (shared table: `macos/Tests/Fixtures/worktree-clash.json`).
- `worktree.ts`: the creation, the delete preview and the removal of a session's worktree under `<folder>/sessions/worktrees` ([ADR 0014](../../docs/adr/projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)).
- `transcript.ts`: the redact-then-cut limits.
- `schema.ts`, `db.ts`, `migrations/`: its own database (`pnpm db:generate` generates both).

## Its client and usage

`terminal/cli/commands/chat.ts` is its client and starts it detached (`detached.ts`, shared with `start`).
`providers.json` may carry `label`, `icon`, `color` on an account (the icons and colors are in `src/config/providers.ts`; [how](../../docs/macos/settings-app.md)) and `textGenerators` and `textGenerator`.
It also answers `usage` and `usageOverride` through [`src/usage`](../usage/AGENTS.md).
`terminal/cli/commands/usage.ts` is `carrier usage`, which checks the hello lists `usage` and waits 45 s for it.

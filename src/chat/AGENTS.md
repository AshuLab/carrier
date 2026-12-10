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
  `openPlan`: a plan (a folder, a repository to clone or a new project, with a branch or a worktree) becomes a `preparing` session; its steps (`clone`, `fetch`, `worktree`, `checkout`, `action`) run in the background and are stored as `step` events (ADR 0018; `startFrom`, `worktreeStart` and the fetch before the cut: [spec](../../docs/specs/session-worktrees.md)).
  A project's actions (ADR 0039, `runActions`; rules and environment: [projects spec](../../docs/specs/projects.md)) are read from `projects.json` at each preparation: `afterClone` after the `clone` step, `newWorktree` after `worktree` or `checkout` and before the agent; `restore` (`folderOf`) runs the `newWorktree` ones when a cleaned folder comes back, one per session (`restoring`: cleanup, delete, archive refuse, `summary` says `running`).
  A stop or `cancelPreparation` aborts the running action; a restore keeps its folder and the next open goes on from that action, `retryPreparation` repeats a failed preparation from where it stopped, `cancelPreparation` deletes the session and answers the plan.
  A child session (`parentSessionId`, `startChild` of `delegate_start`, ADR 0033) is a session of its own agent in its parent's folder, with its options lowered to the parent's level.
  Its row is inserted first (no `await` before), so it holds one of the parent's four slots and its `delegationRequestId` (never in a summary) while it opens, and goes if the open fails. The list leaves children out; a parent's summary has `children`.
  `refuseChild` refuses `send`, `resume`, `archive`, `delete`, `rename`, `regenerateTitle`, `setOption`, `fork` and a switch on a child; `interrupt`, `close`, `answer`, `events` work as usual. It opens with `child: true` (Allow and Deny only); its MCP token never gets `act`.
  `switchAgent` (ADR 0032) moves an idle session to another agent: the new conversation opens with the handoff as its `instructions`, the old one closes after that, so a refusal leaves the session as it was.
  The session is in `switching`, which every request and a second switch check; the old conversation is detached. The notice has `switched: { from, to }`; later opens and resumes pass the handoff again.
  `regenerateTitle` ([ADR 0038](../../docs/adr/agents/0038-a-text-generator-is-declared-in-providers-json-and-the-chat-host-writes-session-titles-with-it.md)) rewrites one title with the text generator, `regenerateTitles` queues the first-line ones, `autoTitle` titles a session after its first ok reply.
- `text-generator.ts`, `title-prompt.ts`: the text-generator port (`realTextGenerator`, `FakeTextGenerator` in `fake.ts`) and the title prompt.
- `session-data.ts`, `pull-requests.ts`: the `diff` and `pr` of a `list` row, read in a background sweep ([spec](../../docs/specs/chat-host.md)).
- `plan.ts`: the plan's request schema and step types.
- `shell.ts`: the port a project's actions run through (`realShell`: its own process group, SIGKILL after 3 s); `FakeShell` in `fake.ts`, and no test runs a real command.
- `runner.ts`: the chat runner port, with `fake.ts` its test double; `claude.ts`, `codex.ts`, `agy.ts`: the Claude, Codex, Antigravity adapters.
  Codex's `usageLimitExceeded` (not retried) is an `error` with `reason: 'usage_limit'` before `turn_end`; `resetsAt` is from `account/rateLimits/read`, else `resetText`.
- `folder.ts`: the check of a session's folder (never inside `<folder>/engine/`), `checkProjectsFolder` and `checkProjectFolder` (shared table: `macos/Tests/Fixtures/project-folder.json`), and `sameRepository`, whether two addresses are one repository (`macos/Tests/Fixtures/same-repository.json`).
- `projects.ts`: what the chat brings onto the Mac with the person's `gh` login, under the projects folder (ADR 0015).
  `cloneRepo` (waiters share one clone, which stops when nobody waits; progress lines pass on, one a second), `createProject`, `githubRepos`, `repoBranches`.
  A preparation that succeeded registers its folder in `projects.json`, if a project can be there (`register`, `checkProjectFolder`, else a notice; `bring` fetches a repository that is a project already; origin `created`, `cloned` or `added`; ADR 0063).
  The `projects` capability: `cloneProject` clones in the background into `<parent or projects folder>/<owner>/<name>`, answers at once and registers; for a repository already a project (`projectOfRepository`) it answers `alreadyProject` with its folder; `newProject` makes `<parent or projects folder>/local/<name>` with `git init -b main`, origin `created`; both refuse a taken name, a parent inside Carrier's folders or a mismatched `projects.json`.
  `projectClones` lists clones running and failed (kept till `dismissClone`); a running clone holds the idle exit, a stop aborts it.
  `projectWorktrees` (`sessions.ts`, joins `chat.db`) answers a project's main clone and worktrees with branch, session, age, `activity`, `integration` and `pullRequest`, behind `worktreeIntegration` ([spec](../../docs/specs/worktree-state-in-projects.md)); it and `cleanProjectWorktrees` first refresh the open pull requests (`data.refresh`); the main clone keeps a `state` for the Trash.
  `removeProjectWorktree` takes one folder (`clearWorktree`, the branch stays), refused while its session is open or it has uncommitted changes; `cleanProjectWorktrees` (with `run`) takes the Merged or In main ones with a session and nothing open.
- `disk.ts`: what a project takes on disk, behind `projects` ([how](../../docs/specs/chat-host.md#refusals-and-config-requests-in-the-code)).
- `ChatRefused`, `project-edits.ts`, `providers-requests.ts`, `engine-reload.ts`: [refusals and config requests](../../docs/specs/chat-host.md#refusals-and-config-requests-in-the-code).
- `providers.ts`: the `providers` request (accounts with their state, `unadded`, local servers, `textGenerator` or `problem`; from `doctor/detect.ts`).
- `mcp.ts`: the chat MCP (ADR 0024), a loopback HTTP server the host starts before `chat.sock`; toolkits under `mcp/`.
  `McpSessionRegistry`: a hashed bearer token per live conversation, revoked by `invocationId` at its end.
  `defineTool`: every tool declares its access level and is listed and callable only for a token with the capability it needs (`delegate_start` needs `act`); a `delegation` tool also needs `sessions.delegationRefusal` (`levels.ts`) to find none, checked again on the call.
  Every tool is handed to the adapters by name (`tools` of `ChatRunner.open`) and runs unasked (Claude: `allowedTools`, `canUseTool` in `plan`). `delegate_wait` uses `waitChildren`; `history` also reads `related` sessions.
- `instructions.ts`: what every agent is told, the `instructions` of `ChatRunner.open` (`chatInstructions`: that this is Carrier, that the chat draws Mermaid, what the MCP's tools are for).
  Something new to tell the agents is a section there; a new MCP tool has to be named in it, or its test fails.
  `openConversation` adds it to every open but a probe, so a Claude conversation is always on the `claude_code` preset with it appended.
  The person's own appended prompt (Claude's `--append-system-prompt[-file]` launch args, Codex's `developer_instructions`) would be replaced by it, so each adapter sends both.
- `handoff.ts`: `buildHandoff`, a switched session's handoff, 16,000 bytes at most, which goes at the end of those instructions.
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

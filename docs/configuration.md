# Configuration

`carrier init` writes this file for you, by default to `~/.carrier/engine.json` (global, one per user; `carrier` and `carrier doctor` read it when you do not pass `--config`; `CARRIER_HOME` changes the folder); this page is the reference for editing it by hand. `carrier doctor --config <file>` checks it and `carrier schema` prints its JSON Schema (add it to your editor for completion).

The file is a JSON object merged over the defaults: objects merge field by field, simple values replace the default, lists replace it whole. A value of the wrong type is an error, never converted. An invalid config prints every error with its field and exits without starting anything.

## Changing the config while Carrier runs

A running Carrier applies a changed `engine.json` or `providers.json` when it is asked to reload, with no restart. The Mac app asks after each save, and `carrier reload` asks by hand, for an edit in the file (it prints `Reloaded`; it exits 1 with the problem when a file does not match, and also when Carrier is not running or is too old to reload). Nothing watches the files: an edit by hand that is never followed by `carrier reload` waits for the next start.

The engine reads both files again, from the same config path and Carrier folder it started with, and checks them as a start does. A file that does not match is refused with the key named, the same lines a start would print, and Carrier goes on with the settings it had; fix the file and reload again.

What follows a reload: everything the engine reads from those files, that is `pollIntervalMinutes`, `labels`, `finishedWindowDays`, `logLevel`, the five `limits`, the repos with their roles, effort, persona and failover, the `profiles` and `orchestratorProfile`, and the accounts of `providers.json`.
A reload also re-arms the next check from now with the interval then in force and asks for one, so a shorter interval does not wait out the old one and a repo just added is seen at once.

Work already running keeps what it started with, and a change reaches what starts after it:

- An agent run keeps the agent, account and time limit it was launched with.
- An epic keeps the configuration it stored when it started (see [Things that are checked](#things-that-are-checked)); epics that start later use the new roles, effort, persona, failover and accounts, and a restarted epic takes the settings of that moment.
- A limit is read when the decision is made: a changed `maxReviews` or `maxExecutionRetries` applies at the epic's next review or failure (an epic that a resume granted more review rounds keeps the cap of that grant), and a `maxConcurrentEpics` lowered below the epics running only stops new ones from starting.
- A repo taken out of `repos` has its epics parked as `repo_removed` where they were, its active agent runs stopped (they end interrupted) and no more calls to GitHub; adding it back restores them.
- A profile removed while a running epic names it stops that epic's next run in `needs-human`, naming the profile; put the profile back and restart the epic.

Still read only at start: the Carrier folder, the `--config` path and the one-instance lock, and updates of Carrier or of the agent CLIs. The sessions service is separate and reads its own settings as [Sessions configuration](#sessions-configuration) says.

## Who writes each file

One process writes each of the four config files, and a front-end (the Mac app) changes one through that process, a request at a time ([ADR 0053](adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)).

| File | Written by | Requests (of its socket, the `config` requests, `engineConfig`, `skills` and `extraReviewers` for the first rows) |
|---|---|---|
| `engine.json` | the sessions service (`engineConfig` and `skills`, with the engine stopped or running) | `setWatchedRepos`, `editBehavior`, `editRole`, `editRepoRole`, `editPersona`, `editFailover`, `setLeadReviewer`, `setOrchestratorProfile`, `editSkills` |
| `engine.json`, made once | the sessions service (Fleet's first setup in the app) | `createEngineConfig` |
| `engine.json` | the sessions service (`extraReviewers`, with the engine stopped or running) | `addExtraReviewer`, `removeExtraReviewer`, `setRepoExtraReviewers` |
| `providers.json` | the sessions service | `setAccounts`, `addAccount`, `editAccount`, `removeAccount`, `setTextGenerator` |
| `projects.json` | the sessions service | `addProject`, `removeProject`, `updateProject`, `moveProject`, `updateProjectIcon`, `setProjectIconImage`, `updateProjectDefaults`, `updateProjectTags`, `updateProjectActions` |
| `sessions.json` | the sessions service | `editSessionsSettings`, `setProjectsFolder` |

The sessions service also adds a project to `projects.json` by itself when a session or a clone starts in a folder it does not list.
`carrier init` writes `engine.json` and `providers.json` through the same code.
The app's Fleet setup makes `engine.json` when there is none, by asking the host (`createEngineConfig`, [ADR 0088](adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)).
When the owner is not running, [`carrier config`](cli.md#carrier-config) runs that code itself, so a change never waits for a process to start.
After the host writes `engine.json` it asks the engine to reload, and answers `applied`, `refused` with the engine's reason (the file is saved) or `notRunning`; `carrier config` does the same when it writes in-process.

Whoever writes, the code does the same:

- It edits the file's raw JSON, so every key you wrote stays, and it reads the file again just before it writes, so an edit by hand while Carrier runs is not lost.
- It validates the whole result with the file's strict schema: an unknown key, a wrong type or a result the file would not load is refused with the key path and the kind of problem, and the file is left as it was.
- It writes a temporary file and renames it over the file, so the file is never half written.
- `engine.json` must already exist: a request on a missing file is refused, and `carrier init` or the app's Fleet setup makes it.
- `createEngineConfig` is the only request that makes it, and it never replaces a file that is there: it is refused with `(file)` and `alreadySetUp`, and the file stays as it was.
  It takes the roles' GitHub profile and account and the repos, and gives each role the model and effort its harness starts on, as `carrier init` does (Claude `sonnet` at `high`); the Orchestrator signs as the Author, and there are no extra reviewers, failover, skills or personas.

For `engine.json` and `providers.json` the reply also says what the engine did with the saved file: it applied it, it kept its settings and says why (the file is saved all the same), or it was not running.

A file broken by hand is fixed by hand: the engine and the sessions service refuse to start on it, and a request on it is refused with the file named, so no writer repairs it.

## The Carrier folder

Carrier keeps everything it owns in one folder: `~/.carrier/`, or the one in `CARRIER_HOME`. The folder is only that: no key of the config and no `--config` changes it. `--config <file>` only chooses which config file to read (by default `<folder>/engine.json`); to run a second Carrier, give it a second `CARRIER_HOME`.

The top of the folder holds only the files you edit; each process has its own folder next to them, and only that process writes in it ([ADR 0034](adr/config/0034-the-carrier-folder-keeps-edited-files-at-the-top-and-splits-each-process-folder-by-lifecycle.md)).

```
<folder>/
  engine.json      the engine's config, this page
  sessions.json    the sessions service's settings (see Sessions configuration), optional
  providers.json   the accounts both read (see AI providers)
  projects.json    the projects you work on, written by the sessions service (see Projects)
  engine/          the engine's own folder
  sessions/        the sessions service's own folder: state/, logs/, worktrees/, projects/, pending/, data/
  server/          `carrier server`'s: whether it runs, its devices and its logs
  audio/           the audio core's: state/, logs/, models/
  call/            the call service's: state/, logs/ and settings.json, what was chosen for the calls of phones
  web/             `carrier web`'s and the desktop app's: the hosts they know
  desktop/         the desktop app's
  app/             the macOS app's own folder: state/, logs/, cache/
```

`sessions/state/allowed-hosts.json` holds the other hosts this server may use for its agents, each with its name, address, server id and, when it takes one, its token.
It is made when the person first allows a host, only your user can read it (mode 0600) and only the sessions service writes it, on the requests `allowHost` and `removeAllowedHost` ([sessions service](specs/sessions-service.md#allowed-hosts)).
A token there is full control of that host, so treat the file like `server.token`.
If it cannot be read, the service says so and leaves it as it is; fix it, or delete it and allow the hosts again.

A file dropped in a message is copied to the sessions service's `pending/<id>/`; when the message is sent the service moves it to `data/<session>/attachments/<id>/`, and deleting the session deletes it.
A copy never sent is swept from `pending/` after a day.

The app's `state/` has its terminals, dictation history and `drafts/` (the files of the messages saved as drafts), `logs/` its `dictation.log`, and `cache/` the speech models it downloads and the shell setup of its terminals.
`cache/` is kept out of Time Machine and can be deleted: the shell setup is rewritten at the next start, and the speech models are downloaded again from Settings.
The models of calls are apart, in macOS's own caches ([calls](macos/calls.md#the-models)).

`orchestrator.log` and `sessions-host.log` rotate at 10 MB: the full one becomes `.1`, the one before `.2`, and so on, keeping 10 files in all.

What each part of `engine/` holds:

| Folder | Holds |
|--------|-------|
| `state/` | `carrier.db` (SQLite, the authority, in WAL mode: `carrier.db-wal` and `carrier.db-shm` appear beside it while it is open and are part of it, so do not delete them or copy `carrier.db` alone while Carrier runs; `.backup` of `sqlite3` takes a consistent copy), `control.sock` (the control socket the CLI and the app use), `carrier.lock` (one engine per folder), the results of each execution (deleted with its logs), and `forge-cwd/<owner>/<name>` (the stub folder Forge runs in for a repo that has no project folder yet). |
| `logs/` | `orchestrator.log`, `executions/<id>/` (each agent run's full output), and `start.log` (what a detached Carrier prints; the macOS app's start writes `app-start.log`). |
| `reviews/` | The reviewers' separate checkouts: `<repo>/<epic>/` for the mandatory reviewer, and `<repo>/<epic>--<slot>/` beside it for each other slot (an extra reviewer's key, such as `seguridad-api`, or `lead`). |
| `worktrees/` | `epic-<n>/<repo>/`, the worktree Carrier cuts for each epic from the project's folder ([ADR 0062](adr/projects/0062-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md)). The engine has no clone of its own: it fetches in the project's folder and never works in it. The lanes of a parallel batch go where the repo's `docs/agents/solve.md` says, and Carrier finds them with `git worktree list`. |

When an epic is merged or cancelled the engine removes, always, the checkouts of its reviewers, the author's worktree and Solve's `<worktree>--lane-N` worktrees beside it, wherever they are, and the epic's local branches whose tip is already on the remote.
An author or lane worktree with uncommitted files or commits on no branch is kept, and so is a branch that is not on the remote; the log says so.
It does this at the next poll, also for epics that ended earlier; a failure is logged and tried again at the following one.

The socket path has a length limit (about 100 bytes), so keep a `CARRIER_HOME` short; `carrier doctor` warns when `engine/state/control.sock` does not fit.

## Minimal file

```json
{
  "repos": [{ "name": "AshuLab/my-repo" }],
  "profiles": {
    "author-bot": { "kind": "forge", "agent": "<forge-agent-1>" },
    "reviewer-bot": { "kind": "forge", "agent": "<forge-agent-2>" }
  },
  "orchestratorProfile": "author-bot",
  "agents": {
    "author": { "profile": "author-bot", "provider": "claude", "model": "<model>" },
    "reviewer": { "profile": "reviewer-bot", "provider": "codex", "model": "<model>" }
  }
}
```

The accounts the roles name (`claude` and `codex` here) are declared in `providers.json`, next to this file in the Carrier folder; see [AI providers](#ai-providers).

## Fields

| Field | Required | Default | Meaning |
|-------|----------|---------|---------|
| `repos` | yes, may be `[]` | | Repos to watch. Each is `{ "name": "owner/name", "agents"?: ... }`. With none, Carrier runs and watches nothing until one is added (in the file, or in the app's Settings, Repos). Each must be a project of `projects.json` (one whose `origin` is that repository): a repo with no project is refused when the config loads, and the doctor reports it, saying to add it as a project; the engine only reads `projects.json`, and no `projects.json` is no projects. |
| `profiles` | yes | | The GitHub identities you can use, by name (below). |
| `orchestratorProfile` | no | the author's profile | Profile used to read issues and PRs and to change labels. Left out, it is `agents.author.profile`; set it only when the author's profile cannot read a repo, for instance a repo of another owner where the author's bot is not installed. `carrier init` asks for it, before the author and the reviewer. You can also choose it in the Mac app, under GitHub identity in Settings > Engine (the default takes the key out of the file). When a repo's read check fails with a 404, the doctor's fix names this key as the second way out, besides installing the App. |
| `agents.author` / `agents.reviewer` | yes | | `{ profile, provider, model, persona? }` for each role: the GitHub identity it acts as, the AI provider it connects through, and the model it uses. |
| `agents.leadReviewer` | no | none | Optional lead reviewer `{ profile, provider, model, effort?, persona?, skills? }`; its `skills` takes only `lead`. The engine runs it once after the reviewers agree and before the epic is ready for test, and `carrier doctor` checks it. See [Extra reviewers and the lead reviewer](#extra-reviewers-and-the-lead-reviewer). |
| `agents.extraReviewers` | no | none | A map of up to three more reviewers beside `agents.reviewer`, from a key to `{ type, name, profile, provider, model, effort?, persona?, skills?, failover? }`. The engine runs them with the mandatory reviewer in every review round, in parallel; they are checked by `carrier doctor` and saved with the epic. See [Extra reviewers and the lead reviewer](#extra-reviewers-and-the-lead-reviewer). |
| `agents.<role>.effort` | no | none | How hard the model thinks: one of `low`, `medium`, `high`, `xhigh` or `max`, in the global role and in a repo's override of it. Passed as `--effort` to Claude and Antigravity and as `-c model_reasoning_effort=<level>` to Codex, in every run and resume. Without it nothing is passed and the CLI uses its own. Anything else is refused naming the key. |
| `agents.<role>.persona` | no | none | `{ name?, prompt? }`: who the agent of that role is. `name` is one line of at most 40 characters; `prompt` is text of at most 4000 characters, given to the agent as you wrote it. See [Personas](#personas). |
| `skills` | no | Solve's: `triage`, `sharpen` with `to-spec` and `to-tickets`, `ship`, `code-review` with `code-post`, `code-resolve` | The skill each stage runs: `{ triage, refine: { sharpen, spec, tickets }, ship, review: { review, publish }, fix, lead: { review, publish } }`, also in a repo and in a role. `lead` is the lead reviewer's and has no default of its own: left out, it takes `review`. See [Skills](#skills). |
| `failover` | no | none | `{ triggers?, roles? }`: for each role, a list of steps it moves through when its credits run out or service fails. See [Failover](#failover). |
| `pollIntervalMinutes` | no | `5` | How often it looks for ready epics. |
| `labels` | no | the `solve:epic…` names below | The label of each role, the same in every repo: `{ epic, ready, triage, triageHuman, triageFull, running, readyForTest, needsHuman }`, each optional. A name is one line without commas, at most 50 characters, and no two roles, stages or kinds of stop may share one (GitHub ignores case, so `Solve:Epic` is `solve:epic`): a config that repeats one is refused naming the second. See [Labels](#labels). |
| `finishedWindowDays` | no | `15` | Days a merged or cancelled epic stays in the snapshot after it ends, a whole number from 1 to 30 (30 is the retention purge). |
| `logLevel` | no | `info` | `debug`, `info`, `warn` or `error`. |
| `limits.maxConcurrentEpics` | no | `3` | Epics running at the same time. |
| `limits.maxReviews` | no | `5` | Review rounds before the epic goes to `needs-human`. |
| `limits.maxLeadRounds` | no | `3` | A positive whole number: the reviews of the lead reviewer's exchange with the author before the epic goes to `needs-human` with the kind `lead_limit`. Zero, negatives, fractions and strings are refused. It is read when the lead's answer is decided, so a change applies at the lead's next answer, and the lead's rounds do not count toward `maxReviews`. The app's Behavior page sets it, beside `limits.maxReviews`. |
| `limits.maxExecutionRetries` | no | `3` | Retries after a technical failure of an agent execution. |
| `limits.maxExecutionHours` | no | `4` | Time limit of one agent execution, or `"unlimited"`. `0` does not mean infinite. |
| `limits.githubCallTimeoutSeconds` | no | `30` | Limit for each short call to GitHub or Forge. |
| `limits.idleMinutes` | no | none | A whole number of minutes. An agent process that writes nothing to stdout or stderr for that long is killed, and the execution is retried with its session as a technical failure (kind `killed`, detail `no output for N seconds`). Without it a silent process is never touched. A reload applies it to the next execution; one already running keeps what it started with. Zero, negatives and fractions are refused. |
| `limits.autoResume` | no | `false` | `true` or `false`. Every `usage_limit` stop, except one filed for a server error, asks the provider's quota check when the exhausted window comes back, and the snapshot carries it as `quotaBackAt`. With this on and that time known, the epic also keeps it as `resumeAt`, shown in the panel, `carrier status` and the control snapshot, and records an `auto_resume_scheduled` event. It is off because resuming later spends credits with nobody watching. At the first check after `resumeAt` the engine reads the quota again and, when the window is below 100%, resumes the epic from the stage where it stopped (an `auto_resumed` event), at most three times in a row; with the engine paused nothing resumes. When the window is still full at that check, the new time the provider gives replaces the old one; a full window with no time ends the wait, and so does a quota check that cannot answer for an hour. A reload applies it to the next stop, and turning it off (by a reload, or while the engine is stopped) drops the wake-ups already scheduled by it, so those epics need a person again; a wait a person asked for stays. With it off, or past what it schedules, a person can still ask one epic to wait (the `waitForQuota` request): it wakes once, not bound by `limits.autoResumeMaxHours` nor by the three in a row, and its next stop schedules itself only with this on. |
| `limits.autoResumeMaxHours` | no | `12` | A positive number of hours. A window that comes back later than this is not scheduled: the epic stays stopped and its reason says when the window comes back (12 covers a 5-hour window and not a weekly one). Zero and negatives are refused. A reload applies it to the next stop. |

A front-end can ask Carrier to stop when its agents finish (the `stopWhenFinished` request): nothing new is launched, what is running ends and is imported, and Carrier stops ten seconds after the last run, so that every front-end reads how it ended.
An epic waiting for a retry does not hold it, `keepRunning` goes back to normal and launches what was held, and `stop` stops at once.
It is kept in memory only, so a Carrier started again runs as usual, and each epic goes on at its next stage.

## Labels

Carrier reads and writes eight labels on an issue, each named by a role in `labels`:

| Role | Default | Who writes it | What it means |
| --- | --- | --- | --- |
| `epic` | `solve:epic` | Solve, a person | Marks an epic. Carrier reads the open ones for the slice progress and the title. |
| `ready` | `solve:ready` | Solve, a person | Queues the epic. Carrier takes it off in every status except queued (running, needs human, ready for test, merged, cancelled) and never leaves it on a stopped one, so a person puts it back to restart: pick a label that is not part of your own workflow. A removal that failed is retried at the next check, and until it succeeds the `ready` on a stopped epic is not read as a restart. |
| `triage` | `carrier:triage` | A person | Asks Carrier to triage the issue. Carrier takes it off when the triage starts. |
| `triageHuman` | `solve:triage:needs-human` | Solve's `triage` | A route: a decision is left for a person, and the issue stops. |
| `triageFull` | `solve:triage:needs-shaping` | Solve's `triage` | A route: the issue has to be refined before anyone builds it, which Carrier starts by itself. |
| `running` | `carrier:status:running` | Carrier | An orchestrator is building the epic. |
| `readyForTest` | `carrier:status:ready-for-test` | Carrier | Reviewed on the current head; a person tests and merges. |
| `needsHuman` | `carrier:status:needs-human` | Carrier | Stopped for a person, with the reason in the app. |

Solve writes `epic`, `ready` and the routes, so they keep the `solve:` names; Carrier writes the last three, so they are named `carrier:status:*`.
An issue that already carries an old name (`solve:epic:running`, `solve:epic:ready-for-test` or `solve:epic:needs-human`) keeps it: Carrier only removes the labels it names now, and nothing cleans the old ones.
Up to 0.41.0 the default of `ready` was `solve:epic:ready`; Solve 0.35.0 renamed it.
An open issue with only the old label is not queued: run Solve's setup again in each repo, which creates the new label, and put `solve:ready` on those issues.
A board or an automation keyed on an old name changes it, or you set the old names in `labels`.

Two more groups are off until you name them, so a Carrier that does not name them writes nothing more than the ones above:

- `labels.stages`: `{ triage, refine, ship, review, fix, lead }`, each optional. While an epic runs, the issue carries the label of its stage beside `running`, and the next stage replaces it.
- `labels.reasons`: one optional label per kind of stop, `review_limit`, `agent_needs_human`, `retries_exhausted`, `timeout`, `auth`, `workspace`, `pr_invalid`, `usage_limit`, `engine_error`, `skill_missing`, `reviewers_failed`, `lead_limit` and `triage_human`.
  While an epic waits for a person, the issue carries the label of its kind beside `needsHuman`.
  `reviewers_failed` and `lead_limit` are the two kinds of several reviewers and a lead, explained under [Extra reviewers and the lead reviewer](#extra-reviewers-and-the-lead-reviewer).

The names below are proposals you may copy into `labels`; none is on until you name it:

| Where | Label |
| --- | --- |
| `labels.stages.triage` | `carrier:stage:triaging` |
| `labels.stages.refine` | `carrier:stage:refining` |
| `labels.stages.ship` | `carrier:stage:building` |
| `labels.stages.review` | `carrier:stage:reviewing` |
| `labels.stages.fix` | `carrier:stage:fixing-review` |
| `labels.stages.lead` | `carrier:stage:lead-reviewing` |
| `labels.reasons.<kind>` | `carrier:reason:<kind>`, for example `carrier:reason:review_limit` |

A stage label costs one more write to GitHub at each stage change, which is why it is opt-in.
A status change removes only the owned labels the issue has, taken from the labels the poll read in the same check (or read once from GitHub when a request causes the change), so the writes do not grow with the labels named.
Carrier creates these labels in a repo like the three it owns (a stage in light blue, a stop in yellow), and removes them from the issue when the epic moves on or ends.

The first time Carrier writes a label on a repo it creates the three it owns and `triage` that the repo lacks, with their colour and description; it never creates `epic`, `ready` or the routes (Solve creates the defaults), and `carrier doctor` reports one of them missing in a repo, saying you create it when its name is not the default.
Carrier writes no label to a repo that is not in the configuration, whatever the status of the epic; the write waits until the repo is back.
A change applies to the next check after a reload: an epic already queued stays queued (and is cancelled at its start if its issue has neither the `ready` nor the `triage` label then in force), and an issue that carries the old name of a status label keeps it, because Carrier only removes the names it has now.

### Triage

Put `carrier:triage` on an open issue and Carrier runs Solve's `triage` skill on it, as the author, in a worktree of its own.
It takes a slot and a place in the queue like an epic.
What happens next is read from the labels the skill leaves on the issue, never from what the agent says it did:

- `ready`: the issue itself becomes the epic and goes on to ship.
- `triageHuman`: it stops with the kind `triage_human`, and the triage's comment on the issue says what a person has to decide.
- `triageFull`: it is refined: one more run of the author invokes Solve's `sharpen`, `to-spec` and `to-tickets` on it, and the `ready` they leave takes it to ship. Without `ready` it stops with the agent's reason.
- none of them: it stops with the agent's reason.

To answer a stop, answer it in the app: the answer is never posted on GitHub and goes into the session of the agent that asked ([ADR 0116](adr/orchestration/0116-a-person-answers-a-stopped-epic-from-the-app-and-the-answer-goes-into-the-agents-session.md)).
Or reply on the issue, then put `carrier:triage` back (or Resume it in the app, or `carrier restart <owner/name>#<issue>`): it goes on from the stage it stopped in, triage or refine, in a new worktree and session.
A reply alone starts nothing.
`ready` alone does not restart a `triage_human` stop; on any other stop before ship it says you prepared the issue yourself, and it goes to ship (with `solve:epic` beside it, as any epic: Carrier looks for `ready` only on epics).

An issue with several of them takes the safest: `triageHuman`, then `ready`, then `triageFull`.
An issue that has `ready` when its turn comes is not triaged: it ships.
This needs Solve 0.35.0 or later, with its setup run again in the repo; the skills of each of the two stages are checked before its run, and an account that lacks one stops the issue with `skill_missing`.

The label starts an agent with full permissions on the text of an issue, with nobody watching, and that text may be a stranger's.
GitHub lets anyone with the triage role or more on the repo put a label, so give that role only to people you would let start an agent, and read the issue before you label it.

The agents are told whose comments count: a triage comment only from the account that wrote it, and a reply only from an owner, a member or a collaborator of the repo.
That is an instruction to an agent and not a barrier.

Carrier creates `carrier:triage` with its own labels, the first time it writes one in a repo; in a repo where it never ran an epic, create it by hand.

## AI providers

An AI provider represents an account/login setup for an AI harness (e.g. Claude Code with a specific `configDir`, Antigravity, or Codex). A provider defines the account and installation independently of the model.

The accounts live in `providers.json` in the Carrier folder (`~/.carrier`, or `CARRIER_HOME`), next to `engine.json` and wherever `--config` points: [ADR 0020](adr/agents/0020-accounts-live-in-a-file-both-processes-read.md). It is optional (without it there is one account per harness, see below), it is read when the engine starts and again on a [reload](#changing-the-config-while-carrier-runs), and a file that does not match stops the start, or is refused by the reload, with the key named. An `engine.json` that still has `providers` is refused and told to move it here.

```json
{
  "providers": {
    "claude-work": { "harness": "claude", "configDir": "~/.claude-work", "displayName": "Work" },
    "claude-personal": { "harness": "claude", "configDir": "~/.claude" },
    "codex": { "harness": "codex" },
    "agy": { "harness": "agy" }
  }
}
```

The file has three keys, `providers` and the two of [Text generators](#text-generators), and no other.

| Field of a provider | Required | Meaning |
|----------------------|----------|---------|
| (the key) | | The provider's name: a lowercase word, with letters, digits and hyphens, starting with a letter, up to 40 characters. |
| `harness` | yes | The agent CLI that runs it: `claude` (Claude Code), `codex` or `agy` (Antigravity), or one that only chats: `opencode` (OpenCode), `copilot` (GitHub Copilot), `kilo` (Kilo Code), `goose` (Goose), `qwen` (Qwen Code), one of the [other agents over ACP](#other-agents-over-acp), or `acp` with a `command`. A role of Fleet cannot name an account that only chats. |
| `displayName` | no | What an app shows instead of the key: one line, trimmed, 1 to 60 characters. |
| `label` | no | A short tag an app shows beside the account: one line, trimmed, 1 to 12 characters. |
| `icon` | no | The icon an app draws for the account: `bolt`, `star`, `briefcase`, `person`, `people`, `code`, `flask`, `leaf`, `moon`, `heart`, `cube`, `letter`, `flame`, `sparkles`, `paperplane`, `globe`, `shield`, `key`, `house`, `book`, `hammer`, `cloud` or `bell`. Without it, the tool's own mark. |
| `color` | no | The color an app gives the account: `red`, `orange`, `yellow`, `green`, `teal`, `blue`, `purple`, `pink`, `mint`, `cyan`, `indigo`, `brown` or `gray`. Without it, none. |
| `model` | no | Default model of the account: used when a failover step names it without a model or when inherited by a role, and by a chat agent on it that names no model of its own. |
| `effort` | no | Default reasoning effort of the account's chat agents, by the harness's own id (`low`, `high`), where the agent names none in its `options`. A value the model does not list stops the session from opening. The engine does not read it. |
| `provider` | no | Who serves the model: `lmstudio` or `ollama` for a local server; without it, the harness's own cloud. See [Local models](#local-models). Not for `agy` or one that only chats. |
| `configDir` | no | The harness's config folder, which holds its login: `CLAUDE_CONFIG_DIR` for Claude, `CODEX_HOME` for Codex. It must be an absolute path once a leading `~` is expanded. Without it the agent inherits the environment of the process that started Carrier. Not for `agy` or one that only chats. |
| `command` | no | The binary to run, instead of looking the harness's name up on the `PATH`. An absolute path, or one that starts with `~/`. `carrier doctor` fails the account when it does not exist or does not run (`--version`). |
| `autoCompact` | no | When the CLI compacts the conversation. Claude: `"auto"` or a token count from 100000 to 1000000, passed as `--autocompact`. Codex: a positive token count, passed as `-c model_auto_compact_token_limit=N`. Not for `agy` or one that only chats. |
| `idleCompaction` | no | Claude only: a boolean passed on every run as `--settings '{"idleCompaction":…}'`, so the `settings.json` of the person changes in nothing. Absent passes nothing. Not for Codex or `agy`. |
| `launchArgs` | no | A list of strings appended to the arguments Carrier passes, for example `["--chrome"]`. An empty entry is refused, and so are the flags Carrier sets itself, below. Not for `agy`. |

A flag in `launchArgs` is judged by its name, so `--model=x` and `--model x` are the same. These are refused when the file is read, naming the key, because repeating them would change the permission mode or break the parsing of events:

- Claude: `-p`, `--model`, `--permission-mode`, `--output-format`, `--resume`, `--name`, `--add-dir`, `--settings`, `--autocompact`.
- Copilot: `--acp`, `-p`, `--prompt`, `--resume`, `--continue`, `--allow-all`, `--yolo`, `--allow-all-tools`, `--allow-all-paths`, `--allow-all-urls`, `--assisted-approval`.
- Kilo: `--auto`.
- Qwen: `--acp`, `-p`, `--prompt`, `--resume`, `--continue`, `--approval-mode`, `--yolo`, `-y`, `--system-prompt`, `--append-system-prompt`, `--openai-api-key`.
- Codex: `--model`, `--json`, `--dangerously-bypass-approvals-and-sandbox`, `--sandbox`, and the key of a `-c` or `--config` pair, in each form the CLI takes (`-c k=v`, `-ck=v`, `--config k=v`, `--config=k=v`), when it is `model_provider`, `carrier_marker` or `model_auto_compact_token_limit`.

The file holds no secret; a log names an account and a flag, never the value of an argument.

Without `providers.json` there is one account per harness, named after it: `claude`, `codex` and `agy`, each with this Mac's own login (no `configDir`). A role may name them. A file that has a `providers` key replaces them: only the accounts it lists exist.
The ones that only chat are never there by default: Settings › Providers offers to add them when it finds them.

### Text generators

A text generator is a model that turns text into text with no tools: a local server, LM Studio or Ollama, and one of its models.
It is declared in `providers.json` next to the accounts, and one of them is named as the one in use:

```json
{
  "textGenerators": {
    "local": { "kind": "ollama", "model": "qwen3:8b" },
    "studio": { "kind": "lmstudio", "model": "google/gemma-4-12b" }
  },
  "textGenerator": "local"
}
```

| Key | Required | Meaning |
|-----|----------|---------|
| `textGenerators` | no | The generators by name, each `{ "kind", "model" }`. The name follows the same rule as an account's. Without it, `{}`. |
| `textGenerators.<name>.kind` | yes | The server: `lmstudio` or `ollama`, the local ones on this Mac. |
| `textGenerators.<name>.model` | yes | The model the server runs: one trimmed, non-empty string. |
| `textGenerator` | no | The name of the generator in use. It must be a key of `textGenerators`, so a name with none declared, or `""`, is refused. Without it there is no generator. |

An unknown key inside a generator is refused.
The engine reads these keys with the same schema as the sessions service and ignores them; the sessions service reports the one in use in its `providers` reply.
A file that does not match stops the engine's start, is refused by `carrier reload` and is answered by the host as a problem, each naming the key.

The strict schema refuses a file with a key it does not know, so a `carrier` of another version refuses these keys.

A session's title is, from first to last, the person's (Rename), the one its provider gives (Claude and Antigravity do, in their first turn; Codex does not), the generator's and the first line of the first message ([0069](adr/agents/0069-a-session-takes-the-title-its-provider-gives-before-the-one-the-text-generator-writes.md)).
The sessions service calls the generator in use to write the titles the provider does not give, in three cases:

- Automatically, in the background, when the first turn of a session ends well: the title comes from the first message and the first reply, and the person never waits for it.
  A session started by a delegation (a child) keeps its own title.
  An automatic title only replaces a first-line title, so a title the person set with Rename or the provider gave is never replaced and a generated title is not rewritten by the next turn.
  When the call fails, the title stays as it was, the cause goes to the log without any notice in the session, and the session tries again at the end of its next turn while its title is still the first line.
- When the person asks for one session (Regenerate title in a session's menu, the `regenerateTitle` request): the new title replaces whatever the title is, a renamed one included, and the request answers it.
- For the earlier sessions (the `regenerateTitles` request, "Titles of earlier sessions" in Providers): in the background and one session at a time, for every session of the list and of the archive whose title is still the first line, children left out.
  It answers at once how many sessions it will do; the titles show in the lists as they land.

Each call sends the server a fixed system message and the session's first message and first reply, each cut to 2,000 characters, with no tools, to `/v1/chat/completions` on the server's default port (LM Studio 1234, Ollama 11434).
It reads `providers.json` at each use, so a change needs no restart, and it makes one call at a time, each with a limit of 30 seconds.
A call can fail: the server is not running, the model is missing, there is no answer in 30 seconds, or the answer is empty.
Then the title stays as it was and the cause is in `<folder>/sessions/logs/sessions-host.log`.
`regenerateTitle` is refused, with words that say to choose a generator in Providers or what failed.
`regenerateTitles` is refused only when no generator is chosen (or `providers.json` is invalid); once it has started, a session whose call fails is skipped, logged, and the rest go on.

`carrier init` does not ask which providers to use: it looks for the agent CLIs on the Mac (their real binary, never a wrapper under `~/.paradev` or `~/.superset`), shows where each is with its version and whether it is signed in, and adds one account per CLI it found, named after it.
The accounts `providers.json` already holds are the base on every path (`--yes`, "Start over", editing and a new file): what was found is added to them, and nothing is replaced or removed.
It says how many accounts it added, and then asks only for extra accounts (another login of the same CLI, or one on a local server), with Enter meaning no.
The accounts go to `providers.json` in the Carrier folder, even when `--out` puts the config elsewhere, and the recap says so.
The `--<role>` flags (`--author claude:sonnet`, with `--<role>-provider` for a local server) declare an account when none matches, and `--yes` writes it without asking.
When assigning roles, each role points at a declared account (a `provider` in the file) and specifies its model.

The questions about the roles follow the schema.
The first asks who Carrier reads GitHub as, the orchestrator's identity (a bot of Agent Forge or your `gh` login), and writes it as `orchestratorProfile`; with `--yes`, or with both `--author-profile` and `--reviewer-profile`, nothing asks and it is the author's identity.
For each role: its identity (a bot of Agent Forge or your `gh` login; the same one for the author and the reviewer is accepted, and the recap says the signature will show it, as no question or flag about sharing exists), its provider, its model and its `effort`.
With two or more accounts it then asks, for each role, whether to turn failover on (Enter says no) and for up to two steps, each a provider and a model; a step that repeats another or is the role's own provider and model is refused.
The flags `--author-effort`, `--reviewer-effort` and `--lead-reviewer-effort` take one of the five levels, and `--yes` with them writes the same file without asking.
Editing an existing config starts each role from its effort and asks whether to keep the failover steps it has; saying no asks for them again.
Before saving, the recap lets you change an answer, which asks only that block's questions again from the answers it has.

## Agents and roles

Each role in `agents` (`author`, `reviewer`, and optional `leadReviewer`) specifies its GitHub identity (`profile`), its AI connection (`provider`), the `model` it runs on, an optional `effort`, and an optional `persona`.

```json
"agents": {
  "author": { "profile": "author-bot", "provider": "claude-work", "model": "sonnet", "effort": "high" },
  "reviewer": { "profile": "reviewer-bot", "provider": "codex", "model": "gpt-5.3-codex" },
  "leadReviewer": { "profile": "reviewer-bot", "provider": "claude-personal", "model": "opus" }
}
```

- For Claude models, prefer an alias (`sonnet`, `opus`, ...): the CLI resolves it to the latest model, so it does not go stale.
- Codex has no aliases: use an id from `codex`'s own list.
- For Antigravity, use an id from `agy models` (`carrier init` offers all of them).

### Extra reviewers and the lead reviewer

`agents.extraReviewers` adds up to three reviewers beside `agents.reviewer`, and `agents.leadReviewer` is a final reviewer that runs after them.
The keys are read, checked and saved with each epic, and `carrier doctor` checks them.
The engine runs the extra reviewers: when the author's `ship` is validated it launches every reviewer at once on the same commit, each in its own checkout, and the round is settled when every reviewer has a verdict or has settled with none.
The key of an extra reviewer is its identity wherever the engine names it: the slot its executions are stored with, the retries and the failover of its own, the prefix of its blockers' ids, the name of its checkout folder and the role the app and the logs name it by.
The reviewers of a round are ordered as the epic's saved configuration has them, which is the order of the map, whatever their keys sort to.
An epic saved before the reviewers had keys cannot be restarted, and the engine says why: it has to be started again.
The author's `fix` gets the open blockers of every reviewer, shown as `seguridad-api:B1` (the reviewer's key and its own id) when the epic has several reviewers; a round counts once toward `limits.maxReviews` however many reviewers it has.
A reviewer that gives no verdict does not stop the round: it answers `needs_human`, fails technically with its retries and failover steps out, runs out of usage with no failover step left, or, for an extra reviewer, lacks a skill you named for it.
One verdict is enough for the round to count, and the mandatory reviewer's own missing skill still stops the epic with `skill_missing` before any reviewer is launched.
A slow reviewer holds the round for as long as an execution may last, and the epic has no limit of its own for a round.
Set `limits.idleMinutes` to bound it: a reviewer whose process writes nothing for that long is killed and retried, and when its retries are out the round goes on without it.

Once the reviewers agree (right after the round, or after the observations pass with the head unchanged) and a lead reviewer is configured, the epic goes to the stage `lead` instead of ready for test, and the engine launches one execution of the lead, in its own checkout, on the head the reviewers agreed on.
The lead is the final reviewer: it runs the skill resolved for it (`skills.lead`, with the values of the review skill when none names it), invoked `/name` or `$name` by harness, it is given the summaries of the reviewers' results, and its prompt tells it to give the pull request its formal approval with its own identity when it finds no blocker.
It is told that GitHub does not let an account approve its own pull request when its profile is the author's.
When it completes the epic is ready for test with the head it approved recorded beside the head the reviewers agreed on, which the epic keeps and shows when they differ.
Its result may say whether it submitted the approval (`approval` with `submitted` and a `url`): Carrier records that and shows it, and does not require it, so a lead that cannot approve does not block the epic.
A head that moves while the lead reviews sets its verdict aside and repeats the lead's review on the new head, without counting a round, with the same two repeats in a row as a round and the same stop in `pr_invalid`.
`labels.stages.lead` (proposed: `carrier:stage:lead-reviewing`) is applied while the epic is in that stage.
A lead that cannot conclude, fails technically past its retries or lacks a skill you named stops the epic like any other role; one that asks for changes starts an exchange between the author and the lead alone: the epic goes to the author's fix with the lead's blockers only, and when the fix completes the lead reviews again, on the head after the fix, up to `limits.maxLeadRounds` reviews in all.
The other reviewers do not run again, the lead's rounds do not count toward `limits.maxReviews` and the epic's review round does not move.
The lead's observations are kept with its result and with the event of its completion, are not sent to the author and are not counted as left unanswered.
At the limit, if the lead still asks for changes, the epic stops in needs-human with the kind `lead_limit`.
A resume at `review` or `fix` (`carrier restart --from`) of an epic that stopped there starts the lead's exchange over: the fix goes back to the reviewers' round, and the lead gets its `limits.maxLeadRounds` again once the reviewers agree; a resume at `fix` gives the author the lead's latest blockers.

```json
{
  "skills": { "lead": { "review": "my-lead-review", "publish": null } },
  "agents": {
    "reviewer": { "profile": "reviewer-bot", "provider": "codex", "model": "<model>" },
    "extraReviewers": {
      "seguridad-api": { "type": "security", "name": "Seguridad API", "profile": "second-reviewer-bot", "provider": "claude", "model": "<model>", "skills": { "review": { "review": "my-review" } }, "failover": [{ "provider": "claude", "model": "<model>" }] },
      "usabilidad": { "type": "ux", "name": "Usabilidad", "profile": "third-reviewer-bot", "provider": "claude", "model": "<model>" }
    },
    "leadReviewer": { "profile": "lead-reviewer-bot", "provider": "claude", "model": "<model>", "skills": { "lead": { "review": "my-lead-review" } } }
  },
  "limits": { "maxLeadRounds": 3 }
}
```

- `agents.extraReviewers` is a map from a key to a reviewer ([ADR 0057](adr/review/0057-an-extra-reviewer-is-an-entry-of-a-map-with-a-key-a-name-and-a-type.md)), and it keeps the order of the file: the epic runs the reviewers in that order.
  An entry has the fields of any role (`profile`, `provider`, `model`, `effort`, `persona`), `skills` with only `review` (`review` and `publish`, as in [Skills](#skills)), its own `failover`, a list of steps shaped like those of `failover.roles`, and two fields every entry needs: `name` and `type`.
  Left out, its failover is that of `failover.roles.reviewer`.
- The key identifies the reviewer in the file and in the engine's requests.
  It is a slug of 1 to 40 characters that starts with a lowercase letter and then holds lowercase letters, digits and hyphens, so no key reads as a number, and it is not `author`, `reviewer`, `lead` or `lead-reviewer`.
  Keys are never typed by `carrier init`: it derives them from the name (lowercase, accents removed, every run of characters that are not a letter or a digit one hyphen, an `r-` in front when the result does not start with a letter, `extra` when nothing is left, `-2`, `-3` and so on while the key is taken or reserved), so `Seguridad API` is `seguridad-api`, `Ñandú` is `nandu`, `123` is `r-123`, `!!!` is `extra` and `Lead` is `lead-2`.
- `name` is the text the app shows: one line of 1 to 40 characters.
  `type` is a label for what the reviewer looks at, a slug like the key (`general`, `security`, `ux`, anything else you write); several reviewers can share one, and the engine runs nothing different for it.
  Two reviewers of a map cannot share a key or a name (the name compared without regard to case).
- A fourth entry is refused naming it.
  A key or a type that is not a slug, a key that is one of the words above, a name that repeats another's, is blank, is longer than 40 characters or holds a line break, and a missing `name` or `type` are each refused naming the entry and the reason.
- An older file with `extraReviewers` as a list, globally or in a repo, is refused when it loads, with a message that says the map it needs, and nothing rewrites it: write each entry under a key with its `name` and `type`.
  `carrier init` does not edit such a file either: it prints that first error and asks whether to start over, save a new one in another file or leave it.
- A repo's `agents.extraReviewers` is a map of the same shape that replaces the whole global map: with no key the repo runs the global reviewers, `{}` turns the extras off for it, and entries are its own list.
  Each of its entries carries `type`, `name`, `profile`, `provider` and `model`, because nothing is merged.
- `addExtraReviewer` adds a reviewer from a complete draft (`name`, `type`, identity, `provider`, `model` and an optional `effort`) at the end of the global map, in one write.
  The engine derives the key from the name with the rule above, the same one `carrier init` uses, and refuses the draft naming the field when one is missing, the name is blank, over 40 characters, holds a line break or is another reviewer's (compared without case), the type is not a slug, the identity, the provider or the effort is not one the file knows, or the map already has three.
  The sessions service answers it, with `removeExtraReviewer` and `setRepoExtraReviewers`, with the engine stopped or running.
- `removeExtraReviewer` takes the entry of that key out of the global map, with its own `failover` steps, and changes nothing else: the reviewers after it keep their keys and their order, and the profile it used stays in `profiles`, because removing a reviewer removes a persona and not an identity.
  When it was the last one, `extraReviewers` goes out of `agents` and the file reads as one with no extra reviewer.
  A key the file does not hold is refused, naming it, and the file stays as it was.
  An epic that is already running keeps the reviewers it started with.
- `setRepoExtraReviewers` sets the own list of a repo the file watches, sent whole: a map from a key to `type`, `name`, `profile`, `provider`, `model` and an optional `effort` replaces the repo's `agents.extraReviewers` and keeps nothing of the earlier one (its persona, failover steps and skills are the Reviewer's), `{}` writes the empty map so an epic of that repo runs no extra reviewer, and `null` takes the key out so it runs the global ones.
  The other keys of the repo's `agents` stay, and `agents` goes when it is left empty.
  The engine refuses the request, naming the field, for a repo the file does not watch, for more than three entries, for a key, name or type that breaks the rules above, for an entry that lacks a `profile`, a `provider` or a `model`, and for a profile, an account or an effort the file does not know, and the file stays as it was.
- `editRole`, `editPersona`, `editFailover` and `editSkills` take `{ "extraReviewer": "<key>" }` in place of a role name, and change only what they name, with the rules and the refusals they have for the Reviewer.
  `editRole` also takes `name` and `type` for an extra reviewer, with the rules of a name and a type above (the key never changes), and refuses them for the author, the reviewer and the lead.
  `editFailover` writes the `failover` of the reviewer's own entry, not `failover.roles`, and takes it out when both steps are `null`, so the reviewer goes back to the Reviewer's steps; a change of the reviewer's provider and model drops an own step that now means nothing.
  A key the file does not hold is refused, naming it, and the file stays as it was.
- The lead takes `skills` with only `lead`; a key for a stage the role does not run is refused naming it.
- The profile and the provider of each extra reviewer must be declared, and the steps of its `failover` are checked like those of `failover.roles` (a provider that is not declared, a step repeated, a step equal to the reviewer's own provider and model), each refused naming its path, which holds the reviewer's key.
- Give each reviewer a profile of its own, a bot for each.
  Every reviewer publishes its comments on the pull request with its own account, so with one bot per reviewer the pull request shows who said what, and a reviewer re-reviewing never takes another's open threads for its own.
  Reviewers may share a profile, with each other or with the author: what tells their blockers apart is the reviewer's prefix on the blocker's id (its key, as in `seguridad-api:B1`), never the account that wrote the comment, and a blocker with no `id` is told apart by its title and the same prefix.
  The comments of reviewers that share a profile come from one login, so each is told to judge only the blockers it is given and to leave the review threads it did not open; a profile for each reviewer is still the advice, because then the pull request itself shows who said what.
- When the blockers of two reviewers contradict each other the author decides and says in its summary which one it did not follow and why; the reviewers read the summaries of the earlier rounds in their next round, and the epic has no stop for a contradiction.

Two kinds of stop belong to this, each with its optional label under `labels.reasons` (see [Labels](#labels)) and a line in `carrier status` and in the app:

- `reviewers_failed`: a review round with several reviewers ended with no verdict at all.
  The reason names each reviewer and why it failed.
  A round whose every failure was a usage limit stops in `usage_limit` instead, so it wakes by itself when `limits.autoResume` is on; `reviewers_failed` never wakes by itself.
  It also stops an epic whose round has only completed verdicts but a reviewer that asked for changes in an earlier round gave none in this one: its blockers are still open, so the round is not agreement, and the reason names that reviewer.
  If another reviewer does ask for changes the fix goes ahead instead, with the blockers still open of the reviewer that gave none among its own.
  An epic with one reviewer never stops in it.
- `lead_limit`: the lead reviewer asked for changes in each of the `limits.maxLeadRounds` reviews of its exchange with the author.
  The reason names the lead, the limit and the blockers of its last review.

Resume the epic after reading the reason, as for the other kinds.
For `lead_limit`, read the lead's blockers in the reason, fix them yourself or raise `limits.maxLeadRounds`, and resume the epic.

`review_limit` and `lead_limit` are disagreements, and a resume with an answer can decide one (the answer's `side`).
With `reviewer` or `more` (no side, more reviews) the epic goes on at the author's fix, and with `author` it goes on at the review, on the reviewers first also after `lead_limit`.
Each grants `limits.maxReviews` more rounds, and the lead's rounds start over.
The author's fixes and every review of the reviewers and the lead are told the decision until the epic starts again from `ship`.

The other stops that name the lead are the ordinary kinds of any role: `agent_needs_human` when it cannot conclude (the reason begins "the lead reviewer cannot conclude"), `retries_exhausted` when its retries are out (counted for the lead alone) and `usage_limit` when its failover is.
The lead moves through `failover.roles.leadReviewer` when its quota runs out, or through `failover.roles.reviewer` when it declares none, and a `usage_limit` stop of the lead wakes up by itself (see `limits.autoResume`) at the lead's stage, with its lead round kept and no review round repeated.
`skill_missing` names the skill and the role `lead`.

### Starting an epic and restarting it

An epic starts at once on its roles: nothing waits for a provider to be chosen, however many accounts are declared. The account each role ran on is recorded, because resuming its session and moving the role on failover need it.

`carrier restart <owner/name>#<issue>` of a stopped epic is the one place a provider is chosen: it offers every declared account to each role, with no timer, and `--author`, `--reviewer` and `--lead` name one without asking (each for a role the epic has).
Each extra reviewer is asked by its key like the other roles, and `--extra-reviewer-option "<key>=<option>"` names its option without asking (repeat it for several reviewers; a key the epic does not have is refused, naming the key).

A config with `limits.optionChoiceSeconds`, or a `providers.json` account with `enabled`, is refused naming the key: an epic starts at once on its roles, so there is no choice to wait for or to hold back accounts from. Delete the key.

### Failover

The lead reviewer takes the steps of `failover.roles.reviewer` when `failover.roles.leadReviewer` is not declared (an empty list there is its own: no failover).
A role has failover when its list of steps in `failover.roles` is not empty. There is no global switch and no default list: a missing or empty list (`[]`) means that role stops when its login runs out.

A step is a provider, an account of `providers.json`, and optionally the model to run there and its `effort` (one of the five levels). Without a model the step uses the account's `model`, then the harness's default; without an `effort` it keeps the one the role was running with (the role's own for the first step).

```jsonc
"failover": {
  // Events that trigger failover (defaults to all three):
  "triggers": ["usage_limit", "rate_limit", "service_down"],

  "roles": {
    "author": [{ "provider": "claude-personal", "model": "sonnet", "effort": "medium" }, { "provider": "codex" }],
    "reviewer": [{ "provider": "claude-personal", "model": "haiku" }],
    "leadReviewer": []
  }
}
```

The old shape is refused naming this one: `failover.enabled` and `failover.default` are gone, and a step written as a name (`["codex"]`) must be `{ "provider": "codex" }`. Nothing is migrated.

#### Triggers
- `usage_limit`: The agent CLI or API ran out of credits/billing quota.
- `rate_limit`: Persistent HTTP 429 rate limit that exceeds normal backoff retry.
- `service_down`: Provider or local server unavailable (`ECONNREFUSED`, 5xx, or CLI connection failure).

#### Fallback resolution
When a role experiences a failure matching `triggers`, and its list has steps:
1. The role moves to the next step not already tried in this epic (a step is tried by its provider and model, the role's own included). The stage restarts as a fresh session in the epic's worktree with its context rebuilt from SQLite and GitHub, on that step's model, spending no retry.
2. The epic's events record an `option_switched` with the provider and model it moved from and to (`from`, `fromModel`, `to`, `toModel`).
3. If no step is left, the epic stops in `needs-human` naming each provider and model that ran out.

Every step's `provider` must be declared in `providers.json`; the error names the key. A step with an empty provider, a step repeated in its list, and a step equal to the role's own provider and model are refused naming their position.

## Personas

A role, author or reviewer, can have a persona: a name and a prompt that say who the agent is and how it behaves. Carrier adds them to that agent's prompt, right after the line that says which role it is and before what the stage asks. The persona belongs to the role, not to a stage: the author's is used in `ship` and `fix`, the reviewer's in `review`. Either field can be left out, and without a persona the prompt is the one it always was.

```json
"agents": {
  "reviewer": {
    "profile": "reviewer-bot",
    "provider": "codex",
    "model": "gpt-5.3-codex",
    "persona": { "name": "Rex", "prompt": "Be strict about migrations." }
  }
}
```

A repo's `agents.<role>.persona` replaces the global persona of that role whole, not field by field. When `carrier init` edits a config, an empty answer keeps a persona field and `-` clears it. The name is trimmed and cannot contain a line break; the prompt is trimmed and cannot be empty.

## Skills

The prompt of each stage invokes a skill by name, and `skills` says which.
By default they are Solve's: `triage` for an issue [labelled for triage](#triage), `sharpen`, `to-spec` and `to-tickets` (`refine`) for one that has to be refined, `ship` for the ship stage, `code-review` (and `code-post`, which publishes its report) for the review stage, and `code-resolve` for the fix stage.
What each stage does and what a skill of yours has to leave for the engine is in [writing a skill](writing-a-skill.md).

```json
{
  "skills": {
    "triage": "triage",
    "refine": { "sharpen": "sharpen", "spec": "to-spec", "tickets": "to-tickets" },
    "ship": "ship",
    "review": { "review": "code-review", "publish": "code-post" },
    "fix": "code-resolve"
  },
  "repos": [{ "name": "owner/repo", "skills": { "review": { "review": "my-review", "publish": null }, "lead": { "review": "my-lead-review" } } }],
  "agents": { "reviewer": { "profile": "reviewer-bot", "provider": "claude", "model": "<model>", "skills": { "review": { "review": "my-review" } } } }
}
```

A skill is only a name: a letter or digit first, then letters, digits, `_`, `.`, `:` or `-`, at most 64 characters (`ship` and `solve:ship` are fine).
Anything else (empty, blanks, a leading `/` or `$`, a path, a line break, a semicolon, a non-ASCII letter) is refused when the config loads, naming it.
Every block is strict, so an unknown key is refused naming it.
`publish` is a name, or `null` for a review skill that publishes by itself; left out, it is inherited.

The order is the role's own `skills`, then the repo's, then the global, then Solve's, merged by key and one level inside `review`.
`triage` and `refine` are named globally or in a repo, not in a role, and each skill of `refine` on its own.
They are the only default skills that stop an issue when the account lacks one.
A role names only the stages it runs: the author `ship` and `fix`, the reviewer and each extra reviewer `review`, the lead reviewer `lead`; another key is refused naming it.
`skills.lead` has the shape of `skills.review` (a name, and `publish` a name or `null`) and takes the same skill-name rule, at the global level, in a repo and in the lead's role.
The lead's skills are the lead's own, then the repo's `skills.lead`, then the global `skills.lead`; what none of them names is taken from the repo's or the global `skills.review` (never from another role's own `skills`) and then from Solve's defaults.
An extra reviewer's `review` skills are its own entry's, then the repo's `skills.review`, the global one and Solve's defaults.
A value taken from a `skills.review` you named counts as named, so it stops an epic when it is absent.
Each extra reviewer invokes its own `review` skills, and the lead reviewer invokes its `lead` skills.
Of the lead's skills only one you named stops an epic when it is absent (`skills.lead`, or a `skills.review` you named that the lead takes), checked before the lead's first launch, a resume, a wake-up, a failover and a `carrier restart --lead` that changes its option; a default skill that is absent, or an answer that cannot tell, never stops it.

The resolved skills are saved with an epic's configuration when it starts, so a reload changes nothing for a running epic, and an epic restarted from ship takes the skills of that moment.
The extra reviewers and the resolved skills of each and of the lead are saved with it too.
An epic saved before this version has none saved and reads Solve's, with no extra reviewers and no lead.
`editSkills` writes the skills a role runs in its own entry, from a role (an extra reviewer by its key) and, for each stage the role runs, a name, `none` or `null`.
The author's `ship` and `fix` go to `agents.author.skills`, the reviewer's `review` and `publish` to `agents.reviewer.skills.review`, an extra reviewer's to `agents.extraReviewers.<key>.skills.review` and the lead's to `agents.leadReviewer.skills.lead`; no other key of the file changes.
What is typed is trimmed and one leading `/` or `$` is dropped when something follows it, and what is left goes through the rule above, so `//x`, `/`, `/ x`, a path and a name with a line break are refused naming the stage, with the file as it was.
An empty value, blanks or `null` clear the stage, and so does a name equal to what the role takes without its own entry (Solve's default, or what the file's global `skills` names, found with the same resolvers the engine uses), so a default never stops an epic because it was typed; where the global `skills.review` names another skill, an extra reviewer given Solve's own name keeps it.
`none` on `publish` writes `null`, and on any other stage it is refused.
A stage the role does not run, a lead the file does not have and an extra reviewer key that does not exist are refused naming what was wrong, and a `skills` object or a role entry left empty by a clear is taken out of the file.
The sessions service answers it with the engine stopped or running: after the write it asks the engine to reload and says `applied`, `refused` or `notRunning`.
The skills the account of a role has, as its harness lists them, are read with `listSkills` (it writes nothing and the sessions service answers it; see [the socket's requests](cli.md#carrier-config)), which the Roles page shows as a line under the stage rows.
`carrier init` writes the same entries with the same rule (see [`carrier init`](cli.md#carrier-init)): its skill flags and its skills question go through the one rule `editSkills` uses (`storedSkill`), so the file is the same whichever one you used.

Carrier remembers which skills you named at any level (a global one that is Solve's own name counts as not named) and which are Solve's defaults.

Before an epic starts, resumes or changes the option of a role (a failover, or `carrier restart` with an option for a role: `--author`, `--reviewer`, `--lead` or `--extra-reviewer-option "<key>=<option>"`), Carrier asks the harness of that role for the skills of its account, from the Carrier folder and never from a repo, and checks each skill the role invokes against that list.
Only a skill you named, or one of triage or refine, stops an epic, and only when the answer is that it is absent: the epic stops in needs-human with the kind `skill_missing`, naming the skill and the role, before any agent run is spent.
Any other skill that is Solve's default never stops an epic, and neither does an answer of "cannot tell" (Carrier read the list from folders because the harness did not answer, and a place it cannot read might hold the skill), so a role that runs today keeps running.
A skill that lives only inside a repo is not on the list, so naming one stops the epic.
Claude Code and Codex are asked for their skills; Antigravity (`agy`) is read from folders for now, and [troubleshooting](troubleshooting.md) says where.
See [troubleshooting](troubleshooting.md) for what to do when it stops.

## Profiles

A profile names a GitHub identity. There are two kinds and neither holds a secret:

- `{ "kind": "forge", "agent": "<name in your Agent Forge registry>" }`: a bot (a GitHub App) through [Agent Forge](https://github.com/AshuLab/agent-forge). Each run gets a short-lived token with the minimum scope.
- `{ "kind": "gh" }`: your own `gh` login.

There is no `identities` key. An epic is **shared** when its author and reviewer resolve to the same account, and **separate** when they differ; nothing in the file says which, and the config and `carrier doctor` never require them to differ. Two names for the same bot and your own `gh` login on both roles are shared; two different bots, or a bot and your login, are separate. A shared epic's agents sign what they post (`🤖 <role> via Carrier`), because everything then comes from one account, and both roles act with everything that login's token can do. A config that still has `identities` is refused: delete the key. `carrier doctor` still checks that each profile can get a token and read each repo. See [ADR 0011](adr/agents/0011-author-and-reviewer-may-share-one-github-identity-signed-visibly.md) and [ADR 0021](adr/agents/0021-an-epic-starts-on-its-three-roles-and-a-roles-failover-chain-names-a-provider-and-a-model.md).

## Per-repo overrides

A repo inherits every value from the global `agents` and replaces only what it names:

```json
{
  "name": "AshuLab/big-repo",
  "agents": {
    "reviewer": { "provider": "claude-personal", "model": "opus" },
    "author": { "profile": "other-bot" }
  }
}
```

Profile names used in an override must exist in `profiles`, and provider names in `providers.json`.

## Sessions configuration

The sessions service and `carrier chat` start from the Carrier folder alone (`~/.carrier`, or `CARRIER_HOME`) and read no engine config. The sessions service reads `providers.json` in the same folder for its accounts, and nothing else of the engine's. Everything it owns is in `<folder>/sessions/` (`state/`, `logs/`, `projects/`, `worktrees/`), and its settings are in the optional `<folder>/sessions.json`. Every key is optional and so is the file; with neither, the sessions service uses the defaults below. Unknown keys are errors. A file that is not valid JSON or does not match makes `carrier sessions-host` exit with a message that names the file and the key, and the host does not start.

```json
{
  "agents": {
    "claude": { "account": "claude" },
    "claude-opus": { "account": "claude-work", "model": "opus", "options": { "permissionMode": "plan" } },
    "codex": { "account": "codex" }
  },
  "projectsFolder": "~/Projects/carrier",
  "githubCallTimeoutSeconds": 30,
  "logLevel": "info",
  "archiveAfterDays": 15,
  "deleteAfterDays": 30,
  "scratchArchiveAfterDays": 3,
  "scratchDeleteAfterDays": 7,
  "callDeleteAfterDays": 30,
  "worktreeStart": "remote",
  "idleCloseMinutes": 10,
  "newSession": { "agent": "claude", "model": "opus", "effort": "high", "access": { "permissionMode": "plan" }, "workIn": "newWorktree" },
  "worktreeCleanup": { "afterPrMerged": true, "afterInactiveDays": 14 }
}
```

| Key | Default | Meaning |
|-----|---------|---------|
| `agents` | `claude` and `codex` | The agents a chat can start with, by name, in the order written, and only those (`{}` means none). `carrier chat` without `--agent` uses the first. See [Chat agents](#chat-agents). Read when the host starts (the accounts they name are read from `providers.json` at each request). |
| `projectsFolder` | `<folder>/projects` | Where the host puts the repositories it clones (`<owner>/<repo>` inside it). An absolute path, or one starting with `~/`. It may not lie inside `<folder>/engine/` or the sessions service's own `state/`, `logs/` or `worktrees/`. Read at each request, so a change applies to the next clone with no restart. See [Projects folder](#projects-folder). |
| `githubCallTimeoutSeconds` | `30` | A positive whole number: how long a call to GitHub (the repository list, the login) may take. Read when the host starts. |
| `logLevel` | `info` | `debug`, `info`, `warn` or `error`. Read when the host starts. |
| `archiveAfterDays` | `15` | Days of no activity after which a session is archived: a positive whole number, or `"never"`. A wrong value (`0`, a negative, a fraction, a text such as `"15"`, `null`) stops the host naming the key. See [The session clock](#the-session-clock). |
| `deleteAfterDays` | `30` | Days of no activity after which an archived session is deleted, with its worktree and branch: a positive whole number, or `"never"`. It must be greater than `archiveAfterDays` when both are numbers (the error is reported on `deleteAfterDays`); with `"never"` on either side there is no such rule. Same checks as `archiveAfterDays`. See [The session clock](#the-session-clock). |
| `scratchArchiveAfterDays` | `3` | The same as `archiveAfterDays`, for [scratch sessions](glossary/sessions.md) only (a scratch session goes in days, [ADR 0105](adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)): a positive whole number, or `"never"`, with the same checks. The other sessions keep `archiveAfterDays`, and a scratch session ignores it. See [The session clock](#the-session-clock). |
| `scratchDeleteAfterDays` | `7` | The same as `deleteAfterDays`, for scratch sessions only: days of no activity after which an archived scratch session is deleted, with its folder. It must be greater than `scratchArchiveAfterDays` when both are numbers (the error is reported on `scratchDeleteAfterDays`); with `"never"` on either side there is no such rule. The two pairs do not judge each other. See [The session clock](#the-session-clock). |
| `callDeleteAfterDays` | `30` | Days of no activity after which a [voice call](macos/calls.md) is deleted, with its folder and archived or not: a positive whole number, or `"never"`, with the same checks as `archiveAfterDays`. A call ignores the other ages. See [The session clock](#the-session-clock). |
| `worktreeStart` | `remote` | Where a new session's worktree is cut from when its plan does not say: `remote` is `origin/<branch>` as of the last fetch, `local` is the local branch. Any other value or type stops the host naming the key. A branch that exists only locally is cut from the local branch either way, and a branch that already carries `origin/` is cut from that ref. A plan's own `worktree.startFrom` wins over it. Read at each plan, so a change applies to the next session with no restart, and a file that is wrong keeps the last value that was good. See [ADR 0037](adr/projects/0037-a-new-worktree-is-cut-from-the-remote-branch-by-default-and-choosing-a-project-fetches-it.md). |
| `idleCloseMinutes` | `10` | Minutes after which the host closes the agent of an idle session that no request names (reading its events, sending to it and changing its options name it; listing the sessions does not): `10`, `30` or `60`. The session stays in the list as asleep and wakes where it left off with the next message; one that works, waits for an approval or waits for a task it started is never closed for being idle. Any other value or type stops the host naming the key. The host takes a change of the file with no restart, at the next listing of the sessions (the app lists them every few seconds) or hourly clock pass, and uses it from the next time a session is named; a session already waiting keeps the time it was armed with until then. |
| `newSession` | `{}` | What a session starts with when whoever starts it does not say (ADR 0080, step 4): `agent` (the chat agent, by name), `model`, `effort` (reasoning) and `access` (an object of option ids and values, `permissionMode`: `plan`, `default`, `acceptEdits`, `auto` or `free`, which is what a session starts with when nothing says it), which the service applies to a session started with no agent (`carrier chat --workspace` without `--agent`, or a plan with none), and `workIn` (`baseFolder`, the default, or `newWorktree`), which the apps read to open a draft. The agent is the one named when this host lists it and its program is found, else the first whose program is found; its model and reasoning apply only when it is the agent named here, and each value only when that agent offers it (a stale value is dropped, never refused), and anything the client asked for wins. A wrong field in the file is read as its default and is never written back; the rest of the file is kept. Edited with `editSessionsSettings` or `carrier config` (every field is checked there and a wrong one is refused) and read back with `getSessionsSettings`. Read at each request, so a change applies to the next session with no restart. |
| `instructions` | `""` | The person's own instructions, which every chat session of this host is told after what Carrier tells it, whatever its project. At most 2,000 characters (UTF-16 units); a longer one, or one that is not a text, stops the host naming the key. A delegated session (a provider run) is not given them. Read each time a session's agent opens, so a change applies from the next one with no restart. Edited with `editSessionsSettings` or `carrier config` and read back with `getSessionsSettings`. |
| `worktreeCleanup` | `afterPrMerged: true`, `afterInactiveDays: 14` | When the clock removes the folder of a session's worktree and keeps its branch. The whole folder goes, including every file git ignores (build output and dependencies, but also a local `.env` or config you kept inside the worktree); a folder with uncommitted or untracked files, or whose HEAD is detached, is kept. The rules: `afterPrMerged` (`true` or `false`) once the session's pull request is merged, `afterInactiveDays` (a positive whole number or `"never"`, same checks as `archiveAfterDays`) once the session is archived and has had no activity for that many days (the clock of `archiveAfterDays` and `deleteAfterDays`: it counts from the last activity, not from the archiving). To turn it all off, set `"afterPrMerged": false` and `"afterInactiveDays": "never"`. See [ADR 0042](adr/projects/0042-a-session-worktree-folder-is-cleaned-by-default.md) and [The session clock](#the-session-clock). |

A session never works inside `<folder>/engine/`, nor through a symlink into it. The engine's config has no section for the sessions service: it rejects one like any unknown key.

### The session clock

The sessions service applies the ages in one pass when it starts and again every hour while it runs, never while it is stopped: a host that was off for 40 days catches up on its next start.

- **Scratch sessions have a clock of their own.** A [scratch session](glossary/sessions.md) is archived after `scratchArchiveAfterDays` and deleted after `scratchDeleteAfterDays` (3 and 7 by default), and only those: the other sessions keep `archiveAfterDays` and `deleteAfterDays`, and a scratch session ignores them.
  The rest of this section holds for both, with one difference: the delete takes the session's folder, `<folder>/sessions/scratch/<id>`, with every file in it, unsaved work included (there is nothing to spare and nothing is asked).
  The same happens when you delete a scratch session yourself or cancel its preparation.
  The pass also removes a folder in `<folder>/sessions/scratch` that no session points at (one whose delete failed or was cut short), and logs one it cannot remove.
  A scratch session is never forked, and no other session is started in its folder, because the folder goes with the session.
  The Archive page's note ("Deletes in N days") follows the keys of the session's own kind.
- **Calls have one age.** A voice call is deleted after `callDeleteAfterDays` (30 by default) with its folder, `<folder>/sessions/calls/<id>`, and the pass removes the folders there that no call points at.
  It needs no archiving first, so an `archiveAfterDays` of `"never"` does not keep it.
  The calls of 0.42.0 or before are in `<folder>/sessions/scratch/<id>` and follow this age too, whatever the scratch keys say.
- **Counted from the last activity.** Each age counts from the session's last message or event, not from when it was archived.
  Restoring a session from the archive counts as activity, so it is not archived again at once.
- **`"never"`.** `archiveAfterDays: "never"` archives nothing, and with it nothing is deleted by the clock, whatever `deleteAfterDays` says.
  `deleteAfterDays: "never"` archives but never deletes.
  The scratch pair works the same way for scratch sessions.
- **What the clock skips.** A session that is working, waiting for an approval or open in the host is left alone and looked at again on the next pass.
- **What an automatic delete spares.** An archived session whose worktree has uncommitted changes or commits that exist nowhere else is not deleted: it stays archived and the Archive page shows it as kept, until a later pass finds the worktree clean (and deletes it) or you restore or delete it yourself. A worktree that git cannot read is left alone, the failure is logged and the next pass tries again. A session in your own folder has no worktree and is deleted without that check. Archiving loses nothing and has no such check.
- **Cleaning up a worktree's folder.** With `worktreeCleanup` on, which is the default (a merged pull request, or archived and untouched for 14 days), the same pass removes only the folder of a session's worktree, keeping the session, its branch and its commits, pushed or not. The whole folder goes, including every file git ignores: build output and dependencies, but also a local `.env` or config you kept inside the worktree, which is not in the branch and does not come back. Copy such a file out first, turn the cleanup off, or bring it back with a `newWorktree` action of the project (they run again each time the folder comes back, so `cp "$CARRIER_PROJECT/.env" .` works; an action with no `onFail` only warns when it fails, and `"onFail": "stop"` refuses the open and goes on from that action the next time). It counts from the last activity as the two ages do, so a session archived by hand is cleaned once it has been untouched for 14 days, whatever its pull request says, and one the clock archives (after 15) is cleaned in the same pass. To keep every folder, set `"afterPrMerged": false` and `"afterInactiveDays": "never"`. It never does it for a session that is working, waiting or open, nor for a worktree with uncommitted or untracked (not ignored) files, nor one whose HEAD is detached or mid-rebase (a commit made there is held by no branch; a HEAD on another branch is cleaned, as that branch stays in the clone), nor one with an initialised submodule (it keeps its folder, edited or not), files marked `--assume-unchanged` or `--skip-worktree`, or a commit made detached and then left behind by switching back (only the worktree's own reflog holds it), which are skipped and looked at again on the next pass. The removal can take up to three minutes, and a session resumed meanwhile waits for it. A folder git cannot read (a removal killed halfway can leave one) is kept and logged on every pass: [Troubleshooting](troubleshooting.md#a-sessions-worktree-folder-is-gone) has the manual fix. The next message to that session brings the folder back on its branch first, without its dependencies until something installs them; if the branch is gone, the host refuses in words.
- **What is never deleted.** The clones in the [projects folder](#projects-folder) and anything else in it.
- **Changing it.** Edit the keys here, or in the macOS app under Settings, Sessions (Archive and delete, and Scratch sessions for the scratch pair): each age is a number of days or Never, and it is saved as you change it, and the page says in dates when a session left alone from today is archived and deleted.
  The host reads the file at each pass, so no restart is needed; if the file is wrong at that moment the pass is skipped and the log says why.
  The Archive page shows when each archived session will go ("Deletes in N days", "Deletes soon" once due) or "Kept because its worktree has unsaved work".
  If a session is kept, see [Troubleshooting](troubleshooting.md#an-archived-session-is-kept-and-not-deleted).

The reasons are in [ADR 0019](adr/sessions/0019-sessions-age-by-the-clock-and-an-automatic-delete-never-removes-unsaved-work.md).

## Chat agents

A chat (`carrier chat`) starts with one of the agents in `agents`. Each names an [account](#ai-providers) of `providers.json`, and a chat on it runs that account's harness with its login (`configDir`) and its binary (`command`), with the provider's defaults unless the agent says otherwise. Without `agents` in `sessions.json` the agents are the accounts of `providers.json`, each named as its account (so `claude-work` is an agent as soon as it is an account, with no restart); without `providers.json` those are `claude` and `codex`.

A chat applies every key of its account that starts the CLI: `configDir` and `command`, and also `autoCompact`, `idleCompaction` and `launchArgs`, as the engine does. For Claude they reach the SDK as `--autocompact`, `--settings '{"idleCompaction":…}'` and the launch arguments; for Codex, `app-server` starts with `-c model_auto_compact_token_limit=N` and then the launch arguments (a real `codex app-server` honours that pair, which the gated integration test of the Codex adapter checks); for Antigravity, `agy acp` starts with the launch arguments (it has no compaction setting). An account that sets none of them starts the CLI as before. In a chat, a `launchArgs` entry must be a long flag (`--chrome`, `--max-turns 5` or `--max-turns=5`) for Claude; any other entry stops the session from opening, naming its place and not its text. `displayName`, `label`, `icon`, `color` and `enabled` mean nothing to a chat: any declared account may be named by an agent.

An Antigravity chat runs `agy acp`, which asks for what the account's own `toolPermission` setting says (`request-review` unless you changed it in `~/.gemini/antigravity-cli/settings.json`): with `always-proceed` it never asks (`update_steps`, agy's own list of steps, is the one call it still asks for, and Carrier answers it for you), and the permission mode of the message box (Default, Accept edits, Auto, Plan) works on top of that. A chat cannot fork an Antigravity conversation.

An OpenCode chat runs `opencode acp`, a Copilot chat `copilot --acp`, a Kilo chat `kilo acp`, a Goose chat `goose acp` and a Qwen chat `qwen --acp`, each with the login and the settings of its own CLI.
OpenCode and Kilo are started so that they ask before they edit or run a command, whatever `permission` says for `edit` and `bash` in their own config; the session's access decides who answers, and their other permissions stay.
Their models are the ones `opencode models` and `kilo models` list, local servers in their config included.
Goose starts in its `approve` mode and Qwen in its `default` one, whatever their own config says, and both ask before they edit or run a command, which the session's access answers.
Goose runs on the provider and the model of `goose configure`; Carrier gives it its instructions through `CONTEXT_FILE_NAMES`, so a list of your own goes in that variable, as the one in Goose's `config.yaml` is not read in a chat.
Copilot does not list its models, so a chat runs on the one its CLI is set to, and an account of it cannot name one.
These chats cannot be forked or steered, do not start provider runs and are not counted in Usage.

#### Other agents over ACP

Carrier starts these by the command in the [ACP registry](https://agentclientprotocol.com), with the CLI and the login you already have; it installs none.
The `harness` is the name of the binary: `cursor-agent` (Cursor), `grok` (Grok), `muse` (Muse Code), `gemini` (Gemini CLI), `kimi` (Kimi Code), `droid` (Factory Droid), `kiro-cli` (Kiro), `cline`, `auggie`, `devin`, `junie`, `vibe-acp` (Mistral Vibe), `amp-acp` (Amp), `pi-acp` (Pi), `qodercli` (Qoder), `codebuddy`, `code-acp` (MiniMax Code), `deepagents-acp`, `glm-acp-agent`, `autohand`, `corust-agent-acp`, `crow-cli`, `dimcode`, `dirac`, `harn`, `kimchi`, `sigit`, `stakpak` and `vtcode`.
None has been tried on a real account ([what was tried](research/acp-agents.md)).
Their access is Ask, Edits or Free, and Carrier changes no setting of theirs: in Ask, what they ask reaches you, and their own settings say when they ask.

Any other agent that speaks the protocol is an account on `acp`, with its binary and the arguments that make it speak it:

```json
{ "providers": { "bob": { "harness": "acp", "command": "/opt/homebrew/bin/bob", "launchArgs": ["acp"] } } }
```

`providers.json` is read each time the host opens a session or answers the list of agents, so an edit reaches the next chat with no restart, and a file that does not match stops the request with the key named. A session on an account that is not in `providers.json` is refused naming the account. The list of agents says, for each one, the account it runs on (`account`) and whether that account's binary is found.

| Field | Required | Meaning |
|-------|----------|---------|
| the key | yes | The agent's name: lowercase letters, digits and hyphens, starting with a letter. |
| `account` | yes | The name of an account in `providers.json`, which sets the harness, the login and the binary. An account of any harness. `harness` and `command` are no longer keys of an agent: they are refused, naming the key. |
| `model` | no | The model the provider starts with. Not empty. For Antigravity it is a family (`gemini-4-neon`), and the level of reasoning is the option `effort`. |
| `options` | no | Default options of the provider, by the provider's own option id. An option the provider does not list is refused when the session opens. |

## Projects

The projects you work on live in `projects.json` in the Carrier folder (`~/.carrier`, or `CARRIER_HOME`), next to `engine.json`, `sessions.json` and `providers.json`: [ADR 0041](adr/projects/0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md).
The sessions service writes it (the app asks it to, [who writes each file](#who-writes-each-file)) and reads the file again just before it writes, so you can edit it by hand while Carrier runs.
It is optional: without it there are no projects.
A file that does not match is reported with the field named and the host does not write over it.
The host reads it as no projects until you fix it.

```json
{
  "projects": [
    { "path": "/Users/ana/notes", "origin": "added" },
    {
      "path": "~/work/carrier",
      "name": "Carrier",
      "origin": "cloned",
      "pinned": true,
      "hidden": false,
      "tags": ["work", "swift"],
      "icon": { "color": "teal", "mark": "bolt" },
      "defaults": { "agent": "claude", "workIn": "worktree", "baseBranch": "main" },
      "actions": [{ "name": "Install", "command": "pnpm install", "when": "newWorktree", "on": true, "onFail": "warn" }]
    }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `path` | yes | The project's folder, absolute or starting with `~/`. It is the project's identity: two projects cannot share it. |
| `name` | no | What the project is called; the folder's name when absent. Not blank. |
| `origin` | yes | How it came to be: `cloned`, `created` or `added`. |
| `pinned`, `hidden` | no | Booleans. |
| `tags` | no | A list of words, each trimmed, in lower case and listed once. |
| `icon` | no | `color`, `mark` and `image` (a file name in the app's project-icons folder), each a non-empty string. |
| `defaults` | no | What a new session starts with: `agent` with its `model`, `effort` and `access` (the provider's access options by id, as the app's picker writes them; they are read only when `agent` is named), `workIn` (`baseFolder` or `worktree`) and `baseBranch`. Absent means the same as everywhere. |
| `actions` | no | Commands the project runs: `name` and `command` (not blank), `when` (`newWorktree` or `afterClone`), `on` (a boolean) and `onFail` (`warn` or `stop`). |

The file is strict: an unknown key, a field of the wrong type, a repeated path, an empty path, a blank name or command and a tag that is not trimmed and in lower case are each refused, naming the field (`projects.1.name`).
What can be worked out is never stored: the remote, the branch, the worktrees and their size.

## Projects folder

The projects folder is `<folder>/projects` by default (`~/.carrier/projects`), at the top of the Carrier folder and owned by neither process ([ADR 0062](adr/projects/0062-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md)); `projectsFolder` in `sessions.json` replaces it.
The Projects page of the app ends with a line that says where new clones go, with a `Change…` that writes `projectsFolder` and keeps every other key of `sessions.json`.
The sessions service clones a GitHub repository for a session when the first message is sent (the `clone` step of a plan).
It goes to `<projects folder>/<owner>/<repo>`; one already there (a `.git` whose `origin` is that repository) is fetched instead, and anything else at that path stops the request and is left untouched.
The clone and the fetch use the token of your active `gh` login, handed to git in its environment, so `gh` must be installed and signed in.
Each git command has ten minutes.
A new project (the `project` step of a plan the host prepares when the first message is sent, or `newProject` from Settings, which also registers it in `projects.json` with origin `created` and may go under another folder for that one project) is a folder at `<projects folder>/local/<name>` with `git init -b main`; the name is a plain folder name (letters, digits, `_`, `.` and `-`, at most a hundred, not starting with a dot or a dash), one that is taken is refused and nothing is changed.
Its branches are listed, without the repository being on your Mac, for the draft's worktree choice (the `repoBranches` request, with the same `gh` login).
The same host lists your repositories for the app's "My GitHub repositories" step (the `githubRepos` request, thirty a page, with the same `gh` login): every repository that login can read, as owner, collaborator or organisation member, archived and disabled ones left out; it needs no config.
The Projects page of the app clones into the same folder (or into a parent chosen for that one clone), in the background, and registers the folder in `projects.json` when it ends; it never adds the repository to `engine.json`'s `repos`.
Carrier never deletes anything in the folder, except the half-made clone or project of a request that failed or was cancelled.

## Things that are checked

- Every profile named anywhere is declared in `profiles`, and every provider named anywhere in `providers.json`.
- Every `provider` of a step in `failover.roles` is declared in `providers.json`, and a step appears once per list and is not the role's own provider and model.
- Provider names are lowercase words, a `configDir` is absolute after `~` is expanded, and a provider has no field this page does not list.
- Repo names are `owner/name`, and no two repos share the same folder name (Solve's worktree paths have no owner).
- A `provider` (local model server) is only accepted for a harness that can use it (Claude Code and Codex; not Antigravity), and so is a `configDir`.
- A `command` is absolute after `~` is expanded; `autoCompact` and `idleCompaction` are accepted only where the table says, `autoCompact` in its range; `launchArgs` is a list of non-empty strings that repeats none of the flags above.
- The effective configuration of an epic is saved, without credentials, when it starts and kept when it resumes, even if you change the file in between.

## Local models

A provider defines the **harness** (the CLI that runs the loop and the tools) and where it connects. By default the connection is the harness's own cloud; it can also be a local model server. An agent can use a model served by [LM Studio](https://lmstudio.ai) or [Ollama](https://ollama.com) on this machine instead of a cloud model. The harness is still Claude Code or Codex, which talk to the local server:

```json
// providers.json
{ "providers": { "local": { "harness": "codex", "provider": "lmstudio" } } }
// engine.json
"agents": {
  "reviewer": { "profile": "reviewer-bot", "provider": "local", "model": "google/gemma-4-12b" }
}
```

In a chat there is nothing to configure: while a server is running, its models are listed under **On this machine** in the message box, for Claude, Codex and OpenCode.
A chat keeps the model it started with, and one whose server is off refuses to open instead of going to the cloud ([ADR 0123](adr/sessions/0123-a-local-model-is-one-more-model-of-the-agent-that-runs-it.md)).
An account with a `provider`, as above, lists only that server's models in a chat too; Fleet needs one, because a role names an account.

- **Codex** gets `-c model_provider="lmstudio"` (or `ollama`); **Claude Code** gets `ANTHROPIC_BASE_URL` pointing at the server (and a placeholder token, never your real API key).
- The servers are expected on their default ports (LM Studio `1234`, Ollama `11434`). Start the server and download the model first; `carrier doctor` checks both, and `carrier init` lists the models the running server has.
- Antigravity (`agy`) cannot be pointed at a local server: `provider` on an entry with `harness: "agy"` is rejected. Its models come from `agy models`, which `carrier init` lists.
- A per-repo override points a role at another provider, so to go back to a cloud model in one repo, override `provider` with one that has no local `provider`.
- Expect it to be **slow** (a trivial prompt took 15 to 140 s on a laptop, mostly loading the model and the CLI's long system prompt) and **weaker** on long agentic work. `ship` and a full review make hundreds of tool calls; small local models often lose the thread. A local reviewer is the realistic use; test it on a throwaway epic before trusting it.

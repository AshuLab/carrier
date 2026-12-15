# Config without the engine

Status: spec

## Problem

A person has to be able to configure everything in Carrier's Settings with the engine stopped, and today they cannot.
The engine stopped is a normal state: Diego leaves it off often, to spend no tokens and start no agents, and a new person runs `carrier init`, opens the app and configures all of it before the first start.

Writing already works without the engine ([ADR 0053](../adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md): `carrier config` writes through the same code when no owner answers).
What fails is what the app is allowed to show.
The app reads `skills`, `skillList`, `skillCreate`, `extraReviewers` and `reload` from the engine's hello, and with no engine there is no hello, so Settings falls back without a word to the screens that existed before them: a text field where there is a picker, no "Write a skill", no list of what the harness finds.
Diego saw it on 2026-12-03 after the 0.26.0 release and took it for a release that broke Skills; the cause was that the engine was off (after a stale `dist/` behind a symlinked install had been ruled out).

Validation does not have this hole: `carrier doctor --json` is a process of its own and works with the engine stopped.
But the app runs it only when Watching or Health opens, so a repo of `engine.json` that is not a project of `projects.json` was learned when `carrier start` refused.

It is fixed when a person opens the app with the engine stopped, adds a project, sets a role's skill from the picker, writes a skill, and is told by the app, without running `carrier start`, that something in the configuration is wrong.

## Solution

The sessions service becomes the config owner of all four files ([ADR 0067](../adr/config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md)).
It is the process the app talks to the whole time it is open: the app starts it at open, again when Settings closes and when a session starts, and an attached client keeps it alive, so with the app open there is always a host to ask.

### What moves

These requests leave the engine's control socket (`src/control/server.ts`) for the sessions socket (`src/sessions/server.ts`), with their schemas, and the host announces them in its hello: `setWatchedRepos` and `editBehavior`; the nine of `engineFileRequests` (`editRole`, `editRepoRole`, `editPersona`, `editFailover`, `setLeadReviewer`, `setOrchestratorProfile`, `addExtraReviewer`, `removeExtraReviewer`, `setRepoExtraReviewers`); `editSkills`; `listSkills`; `createSkill`.
The capabilities that announced them (`config` for the engine, `skills`, `skillList`, `skillCreate`, `extraReviewers`) leave the engine's hello and the host's hello lists them.
The code behind each is the code `carrier config` already runs in-process, so a request moves by changing the `socket` of its entry in `src/terminal/cli/commands/config.ts` and by being answered by the host, which keeps the list of skills it reads from the harness for the minute it already keeps it.
The engine keeps what only a running engine can answer: `snapshot`, `pause`, `resume`, `checkNow`, `stop`, `tail`, `sessions`, `events`, `epic`, `files`, `fileDiff`, `availableRepos`, `resumeEpic`, `recoverEpic`, `dismissEpic`, and `reload` as the receiver.

### The host writes, the engine reloads

After the host writes `engine.json` it asks the engine to `reload` with `reloadEngine` of `src/sessions/engine-reload.ts`, which it already uses for `providers.json`, and the reply says what happened: applied, refused with the engine's reason, or not running.
The app keeps recording that answer in `ReloadStatus` as it does now, with the host as the source.
The engine does not need the host: it reads `engine.json` when it starts and on `reload`, and `carrier start` works on a machine with no app.
With no host either (a first run, no app) `carrier config` writes through the same code and reloads the engine if one answers.

### The host never refuses to start on `engine.json`

The host loads the engine's schema to check and write `engine.json`, but it reads the file as data: a file that is missing, is not JSON or does not pass the schema is a problem it reports and never a reason to refuse to start.
The engine still refuses to start on it.
`sessions.json` keeps making the host refuse, as today.

### The app asks the host, always

The flags `canEditSkills`, `canListSkills`, `canCreateSkills`, `canEditExtraReviewers` and the `config` source of `canReload` are fixed from the host's hello (`SessionsLink.capabilities()`) and not from the engine's (`EpicPoller.onCapabilities`, `EpicStore`).
Nothing is backwards compatible: the app, the engine and the host are released together, so the fallback screens that exist for the absence of those capabilities (the plain text field of a skill, the group without its picker or its "Write a skill", the extra reviewers that are read-only) are deleted and Settings has one set of controls.
The engine's runtime capabilities (`epic`, `files`, `fileDiff`, `resume*`, `recover`, `dismiss`) stay as they are.

Settings is the same with the engine stopped or running.
What only means something with a live engine, the note "A change applies to the epics that start from now on" and the running epics, says that the engine is off, and does not disappear or pretend.

### A host older than the app

The app already replaces a host older than the installed `carrier` when no session is working (`hostReplacement`), and sets `restartAdvised` when one is.
Settings shows the same notice the Sessions section shows (`sessionsHostRestartNotice`) while `restartAdvised` holds, and a request that the older host does not know is refused in the words `isHostLacking` already gives, "restart the host".
There is no degraded Settings: an older host either is replaced, or the person is told to restart it, and what it cannot answer is refused with that reason.

### The doctor runs where the person already is

Removed (2026-12): the app no longer runs the doctor and the Health page is gone (story 8 does not hold); `carrier doctor` stays a terminal command.

The doctor stays `carrier doctor --json` run by `DoctorStore`.
It also runs when Settings opens, not only Watching and Health, never in the background and never after each save, and the Health row of the Settings sidebar is marked when a check failed.
It never opens a dialog and never blocks a page.
The notice on the page where the error is made (Watching, Roles) is a later improvement, because the Health page is going to change.

### Names

What is added is named for what it does (config, skills, validation) and not for the process that serves it.
`docs/specs/sessions-service.md` says nothing starts a host but a client that wants a chat, which the app's launch no longer does; it is corrected with the host's description.

## Scope

1. With no engine running, the host answers `setWatchedRepos`, `editBehavior`, the nine requests of `engineFileRequests`, `editSkills`, `listSkills` and `createSkill`, writes `engine.json` (or the skill home) with the same code as `carrier config`, and replies with `notRunning` for the engine.
2. The host's hello lists the capabilities of those requests, the engine's hello no longer lists them, and the goldens of both (and `capabilities.json` the app reads) say so.
3. With the engine running, the host asks it to reload after each write to `engine.json` and replies applied or refused with the engine's reason; the app shows that answer as it shows `ReloadStatus` today.
4. The host starts with an `engine.json` that is missing, not JSON or invalid, and reports it as a problem; the engine still refuses to start on it.
5. With the engine stopped, the Skills group of a role shows the picker with the list the harness gives, the dot of each skill and "Write a skill", and writing a skill creates it and chooses it, as with the engine running.
6. With the engine stopped, Watching, Behavior and Roles (extra reviewers included) save and show their result as they do with the engine running, and nothing falls back to a read-only or plain screen.
7. What needs a live engine says that the engine is off in the same place the control is, and the page is otherwise identical.
8. Opening Settings runs the doctor once, and the Health row of the sidebar is marked when a check fails, with no dialog and no block.
9. With a host older than the app that a working session keeps alive, Settings shows the restart notice, and a request the host does not know is refused with the words that say to restart it; with an idle one the host is replaced as today.
10. With no host and no engine, `carrier config` writes the moved requests in-process and reports `notRunning`; with a host it forwards them to the sessions socket.
11. The flags, the fallback screens and the engine-side handlers of what moved are deleted, and the documents say it: `docs/specs/sessions-service.md`, `docs/macos/settings-carrier.md`, the UI guide `macos/AGENTS.md` within its byte budget, and the glossary and ADR 0067 already written.

## Decisions

The decision to give the host every config file, and what it loses to, is [ADR 0067](../adr/config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md); this spec does not restate it.
The write path and its refusals stay as [0053](../adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md) and [0055](../adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md) say.

The protocol number of the hello (`ProtocolMatch`) was not bumped by this spec: nothing here is compatible, so the release version, which `hostReplacement` already compares, is what decides a host is older.
It rose to 2 later, with the sessions service's reads ([0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)), and the engine announces the same number.

Every request that moves keeps its zod schema and its reply, and only the socket that answers it changes, so the goldens that `UPDATE_FIXTURES=1 pnpm test` writes (`config-goldens.test.ts`, `capabilities-contract.test.ts`) change in where they are announced and not in what they carry.

Testing seams, per story, each on the broadest seam the repo already has:

- Stories 1 and 3: `src/sessions/server.test.ts` with a fake `ChatControls`, for a request answered while no engine answers and for the reload reply (applied, refused, not running); `reloadEngine` has no direct test today, so the reply of a refused and of an unreachable engine get one beside `src/sessions/providers.test.ts`.
- Story 2: the hello golden of `src/sessions/server.test.ts:158`, `src/control/server.test.ts:86` and `src/control/capabilities-contract.test.ts`, which writes `macos/Tests/Fixtures/capabilities.json`; `ContractTests` in the app reads the same file and checks that every capability is a `ControlClient.Capability`.
- Story 4: `src/sessions/host.test.ts`, beside the `SessionsConfigInvalid` test (`host.ts:96-97`), with the `engine.json` counterpart; the engine's refusal stays in its own start tests.
- Stories 5 to 7: `FixtureServer` gets a mode where the host answers and the engine does not (today it has `announcesSkills` and `announcesSkillList` for the engine hello), with `RolesPageTests`, `RoleSkillsEditTests`, `SkillPickerTests`, `NewSkillTests` and `RoleSkillsTests` driving the same page models through it; the view of "engine is off" is a pure model in `CarrierCore` like the other page models, and the view has no unit test, as the repo does, and is checked against the fixtures by the `macos-ui-change` procedure.
- Story 8: `HealthRowsTests`, `DoctorChecksTests` and `HealthTests` for the mark of the row and the single run per open.
- Story 9: the tests of `hostReplacement` and the model of the notice beside them; the refusal words in `SessionsHostRequests` tests, through a fixture host that lacks the capability.
- Story 10: `src/terminal/cli/commands/config.test.ts`, which already covers forwarding to an owner and writing in-process for both sockets.
- Story 11: no tests, they are text; the budget of `macos/AGENTS.md` is checked by the repo's own check.

## Out of scope

- Renaming the sessions service, its command, its folder and its socket.
- The redesign of the Health page and a notice on the page where a config error is made (Watching, Roles).
- The engine's runtime capabilities (`epic`, `files`, `fileDiff`, `resume*`, `recover`, `dismiss`) and the app's handling of an older engine for them; the same rule of no backwards compatibility applies to them, but it is a separate change.
- Making `carrier start` need the host, or the host need the engine: the engine keeps working alone, on a machine with no app.
- The strictness of `sessions.json`, which keeps making the host refuse to start when it is broken.
- Stopping or starting the engine from the app, which the Engine page already does.
- Running the doctor in the background, at launch or after each save.

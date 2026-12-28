# src/control

The control socket (`<folder>/engine/state/control.sock`), newline-delimited JSON for a local client: the macOS app and the CLI (`status`, `watch`, ...).
`server.ts` holds the request schema and the server.
The hello's `capabilities` list the optional requests an engine answers (`sessions`, `events`, `epic`, `files`, `fileDiff`, `availableRepos`, `availableReposPaged`, `resumeEpic`, `resumeFromStage` (`resumeEpic` takes `from` and `extraRounds`), `resumeReviewerOptions` (`resumeEpic` takes `extraReviewers`, a map from an extra reviewer's key to its option, and `lead`; a key the epic does not have is refused with `resume.extraReviewerUnknown` naming it, and an epic saved with extra reviewers that have no key with `resume.reviewersWithoutKey`), `resumeWithAnswer` (`resumeEpic` takes `answer`: `text` of at most 8000 characters, `option`, `files` under the sessions service's `pending` folder and `side` (`author`, `reviewer` or `more`), at least one of them; a `side` is only for a `review_limit` or `lead_limit` stop (`resume.sideNeedsDisagreement`) and goes without `from` (`resume.sideTakesNoStage`); a file is refused with `resume.answerFileRefused` or `resume.answerFileTooLarge`; an answer that was stored and did not restart the epic in time is refused with `resume.savedNotRestarted`, where a resume that stored none says `resume.didNotRestart`; one stored while the engine began stopping is `resume.savedWhileStopping`), `waitForQuota` (`{ repo, issue }`: schedules one epic stopped in `usage_limit` for its `quotaBackAt`; refused with `epic.unknown`, `resume.notOnQuota` or `resume.quotaTimeUnknown`), `refreshEpic` (`{ repo, issue }`: reads a live epic's slices and pull request from GitHub without waiting for them, at most once every ten seconds; it answers ok for any other epic and does nothing), `stopWhenFinished` (the requests `stopWhenFinished` and `keepRunning`, no fields: nothing new is launched and the engine stops as with `stop` after the last run, or goes back to normal; the snapshot says `stopping: true`; `resumeEpic` is refused meanwhile with `resume.stopping`, `recoverEpic` with `recover.stopping`, and `keepRunning` with `resume.shuttingDown` once the stop is under way), `recoverEpic`, `dismissEpic` and `reload`).
`resumeEpic` is refused with `resume.notStopped` while another resume of the same epic is still being taken; a new answer replaces one no agent received, and `from: 'ship'` with no answer drops an answer not yet handed over.
The engine answers only what needs a running engine: those, `snapshot`, `pause`, `resume`, `checkNow`, `stop` and `tail`.
Everything that writes a config file, and the skills (`setWatchedRepos`, `editBehavior`, the role requests, the extra reviewers' requests, `editSkills`, `listSkills`, `createSkill`), moved to the sessions service ([ADR 0067](../../docs/adr/config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md)): their schemas are `chat/engine-config-schemas.ts`, the host announces them as `engineConfig`, `skills`, `skillList`, `skillCreate` and `extraReviewers`, and the engine refuses them as `request.invalid` and lists none of those names.
The host writes `engine.json` with `config/engine-edit.ts` and `config/role-edit.ts` ([ADR 0053](../../docs/adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)) and then asks the engine to `reload`; `carrier config` ([cli](../../docs/cli.md#carrier-config); exit 0 saved, 1 refused, 2 failed) forwards a request to the host and runs the same code itself when no host answers.
The reply is `{ saved, engine }` where `engine` is `applied`, `refused` (with a `reason` of `code`, `params` and `error`: the reload kept the settings, the file is saved) or, with no engine running, `notRunning`.
`reload` makes the engine read `engine.json` and `providers.json` again and run on them, or answer the problem and keep its settings ([ADR 0023](../../docs/adr/orchestration/0023-the-engine-reloads-its-configuration-on-request-and-running-work-keeps-what-it-started-with.md)); the sessions service sends it after each write of those files, and `carrier reload` is the same request.
A refused reply is `{ id, ok: false, error, code, params }` on both sockets ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)): the words stay in `error`, and `refused(...)` in `server.ts` builds it.
The fixed errors are `request.invalidJson`, `request.invalid`, `request.extraRounds` (an invalid `extraRounds` of `resumeEpic`), `request.tooLong`, `request.internal`, `epic.unknown`, `file.unknown`, `execution.unknown` and `github.unavailable`.
`ResumeRefused`, `RecoverRefused`, `DismissRefused` and `ReloadRefused` take their code first, so `pnpm typecheck` refuses one without it.
The sessions service's `ChatRefused(code, words, params)` (`src/sessions/runner.ts`) is the same on `sessions.sock`: a code matches `textCode` (`<area>.<what>`) and a param is a string or a number, never a sentence or an object; the chat's `config` requests are in [the sessions service spec](../../docs/specs/sessions-service.md#refusals-and-config-requests-in-the-code).
A reload refused for a config problem of a known kind answers `config.problem` with `path` and `problem` (`src/config/problems.ts`: `notARepo`, `stepRepeated`, `stepOwnRole`, `providerNotDeclared`), any other `config.invalid`.
Every code is in `apple/Tests/Fixtures/text-codes.json` (`UPDATE_FIXTURES=1 pnpm test` rewrites it, `src/sessions/text-codes.test.ts` checks it against the sources).
`terminal/cli/compose.ts` starts the server before the engine recovers its running epics: until the first check is armed the snapshot has no `nextCheckAt` (the app and the panel show it as starting), and a check asked meanwhile waits for that recovery.

## Adding a request to a socket

The same steps serve the engine's `control.sock` and the sessions service's `sessions.sock`; where they differ, the sessions side is named.

1. Reply type: `src/control/replies.ts` (engine only; a `ChatControls` method returns `unknown`).
2. Handler logic: its own module under `src/control/` (like `epic.ts`, `files.ts`); for chat, `src/sessions/sessions.ts`, `src/sessions/projects.ts` or `src/usage`.
3. `src/control/server.ts`, in this order:
   a `z.strictObject` in `request`;
   the name in `Capability` (the `Exclude` in `control()` makes `answer()` handle it);
   a method on `Controls` (one that waits on git or GitHub returns a promise: `epic`, `files`, `fileDiff` and `availableRepos` do, and `answer()` replies when it settles, in the order of its connection, with the engine running meanwhile; the `git` of `epic.ts` runs at most four processes at once, and `files.ts` asks what git says about commits once, `fact`);
   the `if (parsed.data.cmd === ...)` branch in `answer()`;
   the name in the hello's `capabilities` in `startControlServer`.
   Chat: `src/sessions/server.ts`, a `z.strictObject` in `sessionsRequest`, the name in **both** `ChatCapability` and the `capabilities` array, a method on `ChatControls` and a `case` in `run()`.
4. Wiring: the `controls` object in `src/terminal/cli/compose.ts`; chat: the `startSessionsServer` call in `src/sessions/host.ts`.
5. TS tests:
   handler, refusal and invalid-field tables in `src/control/server.test.ts` (chat: `src/sessions/server.test.ts`);
   the hello lists in `src/control/server.test.ts`, `src/terminal/cli/control-client.test.ts` and `src/sessions/server.test.ts`;
   a stub in every fake `Controls`: `src/control/server.test.ts`, `epic-slices.test.ts`, `events.test.ts`, `sessions.test.ts`, `src/terminal/cli/control-client.test.ts` and the three in `src/terminal/cli/commands/status.test.ts` (chat: `controls()` in `src/sessions/server.test.ts`).
6. Golden reply: `golden(...)` in `src/control/replies.test.ts`, written by `UPDATE_FIXTURES=1 pnpm test` to `apple/Tests/Fixtures/reply-<name>.json` (and `macos/DevFixtures/` when it passes `dev`).
   The `chat-*.json` fixtures are written by hand.
   A chat request that writes a config file has a golden `chat-*.json`, or `engine-*.json` for `engine.json` (written by `src/sessions/engine-config-goldens.test.ts`), with its request and reply; `src/sessions/config-requests.test.ts` fails for one without a golden or one its schema refuses, `UPDATE_FIXTURES=1 pnpm test` rewrites `config-requests.json`, and `ContractTests` then fails until the app encodes it as its golden says.
   A new capability changes `apple/Tests/Fixtures/capabilities.json` (`capabilities-contract.test.ts`); `ContractTests.swift` then fails until Swift has its case.
7. Swift, under `macos/`:
   the case on `Capability` in `apple/Sources/CarrierCore/Server/Capability.swift`, shared by engine and chat (unknown names are dropped silently, so a missing case means the feature never shows);
   the request in `apple/Sources/CarrierCore/Connection/ControlRequests.swift` (engine) or `SessionsHost.swift` and `SocketSessionsHost.swift` (chat);
   the reply type in `apple/Sources/CarrierCore/Chat/Replies.swift` (chat replies live in `SessionsHostModels.swift`, `SessionsHostReplies.swift`, `UsageModels.swift` and the like);
   both hard-coded lists in `apple/Sources/CarrierCore/Fixtures/FixtureServer.swift` (`sessionsHello` and the engine's `names`) plus its handlers (`FixtureServer+Chat.swift`, `FixtureServer+ChatRequests.swift`), and `apple/Tests/CarrierCoreTests/Fixtures/FixtureServerTests.swift`;
   tests in `apple/Tests/CarrierCoreTests/` (`ControlRequestsTests`, `SessionsHostTests`, `RepliesTests`, `ControlClientTests`).
8. Web: its reply in `EngineReplies` (`replies.ts`), which the page's `ask` takes its type from.
9. Docs: the capability list above, the request's line in [configuration](../../docs/configuration.md#who-writes-each-file) and [cli](../../docs/cli.md#carrier-config) when it is a `config` request, the `--fixture` paragraph of `macos/README.md` when the fixture server answers it, the feature's spec and `CHANGELOG.md`.

Rules:

- A new reply field is optional in Swift: an older engine lacks it.
- The app sends a request only when the hello announces it.
- A zod limit is mirrored by a Swift guard (`fileDiff`'s section and path limits in `ControlRequests.swift`).
- Error text never echoes git or gh output: answer a fixed sentence.
- JSON field names are the same camelCase in TypeScript and Swift.

# carrier

Carrier is a local orchestrator: it polls GitHub repos for `solve:ready` epics, runs an author agent (`ship`) and a reviewer agent with another identity as child processes on this machine, and leaves the epic `ready-for-test` or `needs-human`.
It never merges the final PR.
Read [README.md](README.md) first, then [the spec](docs/specs/autonomous-orchestrator.md) when you need the why; terms are in [the glossary](docs/glossary.md).

## Commands

pnpm only (never npm or yarn). Node 26 runs the TypeScript directly.

- `pnpm typecheck` and `pnpm test` (unit, fakes and a temp SQLite: no network, no real agents). Run both before a PR.
- `pnpm test:integration`: real tools, each file skips itself unless its `CARRIER_IT_*` / `CARRIER_TEST_*` variables are set (the header of each file lists them).
- `pnpm build`: compiles to `dist/` (what is published as `@ashulab/carrier`).
- `pnpm design` writes what `design/generate.ts` generates from `design/` (the copy in English and Spanish, the tokens and the app's preferences); `pnpm design:check` fails when a committed generated file differs, and CI runs it.
- `pnpm db:generate`: new Drizzle migration after changing the schema in `src/storage`.
- `pnpm replay:events <stdout.log>`: prints the events a Claude log yields as JSON lines (`--db <file> --execution <id>` stores them).
- Run from source: `node src/terminal/cli/main.ts <init|doctor|schema|start|status|watch|stop|pause|resume|check|reload|restart|chat|sessions-host|usage>`; `--config file` points the engine at another config, the chat takes only `CARRIER_HOME`.

## Do not hurt the Carrier you are running on

A Carrier is usually working on this machine while you change this one: the installed engine, the sessions service and the app may be live.

- Never `pkill -f`, `pgrep | kill` or `kill` a PID found by matching a name or a path: the installed Carrier's processes have the same names (`carrier`; under Node `carrier-engine`, `carrier-sessions-host`).
  Kill only a PID you captured when you started it.
- `chat` and `usage` leave a sessions service running in the background when the command ends, and `start` leaves an engine.
  Stop what you started, by its PID, before you finish.
- Never run against `~/.carrier`: set `CARRIER_HOME` to a scratch folder first (the `dev-sandbox` skill, or [CONTRIBUTING.md](CONTRIBUTING.md#developing-against-a-throwaway-folder)).
- Once your task is committed and pushed, delete your own worktree's `macos/.build` (and `macos/terminal/.build`, `apple/.build`, `ios/.build`), never another session's.

## Layout

Everything a terminal user sees lives under `src/terminal`; the web page is `web/`, at the top.
What any front-end would need stays outside it.
Each folder has one job (the folder tree is in [CONTRIBUTING.md](CONTRIBUTING.md#repository-structure)); a folder with an `AGENTS.md` keeps its detail there.

- `terminal`: the command line, the terminal prompts, `carrier init` and the panel ([detail](src/terminal/AGENTS.md)).
- `status`: what the panel shows (`types.ts`) and how it is read from SQLite (`snapshot.ts`), for any front-end.
- `control`: the engine's control socket, for the macOS app and the CLI ([detail](src/control/AGENTS.md), with the checklist for a new request).
- `config`: the engine's `engine.json`, the accounts' `providers.json`, the projects' `projects.json` and every path of the Carrier folder (`places.ts`) ([detail](src/config/AGENTS.md), with the checklist for a new field).
- `protocol`: what a service says to a front-end, whatever carries it ([detail](src/protocol/AGENTS.md)).
- `connection`: how a front-end reaches a server, on the server's side: the Unix listener and the WebSockets of `carrier server` and `carrier web` ([detail](src/connection/AGENTS.md)).
- `client`: what the web page and the calls of phones share as clients of the services, with no browser API ([detail](src/client/AGENTS.md)).
- `call`: the calls of phones (`carrier call-host`), its own process: the call runs here and the phone is its microphone and speaker.
- `machine`: what a front-end asks of the machine it runs on and no service answers: start Fleet, share it, its programs, the other hosts ([detail](src/machine/AGENTS.md)).
- `sessions`: the sessions service, its own process with its own socket and database ([detail](src/sessions/AGENTS.md)).
- `audio`: the audio core, its own process: the speech models of this machine, to hear and to speak ([detail](src/audio/AGENTS.md)).
- `usage`: the quotas and the history of what was used, inside the sessions service ([detail](src/usage/AGENTS.md)).
- `doctor`: the checks, their remedies and the one detector of harnesses and accounts ([detail](src/doctor/AGENTS.md)).
- `prompts`: what the agents are told ([detail](src/prompts/AGENTS.md)).
- `orchestration` (the engine, behind the `GitHub` port), `execution` (the `AgentRunner`/`Workspaces` ports), `harnesses` (the runners), `integrations`, `storage`, `logging`: as their names say.
- `apple`: the Swift package the apps share, `CarrierCore` and `CarrierUI`, and the contract fixtures ([detail](apple/AGENTS.md)).
- `macos`: the native app, a client of the socket ([detail](macos/AGENTS.md)).
- `web`: the page `carrier web` serves, a client like the apps ([detail](web/AGENTS.md)).
- `desktop`: the Electron app around that page ([detail](desktop/AGENTS.md)).
- `ios`: the iPhone app, an Xcode project on `apple/` ([detail](ios/AGENTS.md)).
- `macos/terminal`: Carrier's own terminal, a Swift package with its own build and tests ([detail](macos/terminal/AGENTS.md)).

## Conventions

- The engine depends on ports (`GitHub`, `AgentRunner`, `Workspaces`) and a clock; tests use fakes, never real tools outside gated integration tests.
- Node strips types, it does not compile them: no `enum`, no parameter properties, relative imports end in `.ts`.
- SQLite is the authority and labels are its mirror ([ADR 0002](docs/adr/orchestration/0002-sqlite-authority-labels-mirror.md)). Importing a result and its transition is one idempotent transaction.
- No secrets in config, state or logs. Never echo a child's output that could hold a token.
- All repo content is in English except `design/copy/es.json` and `CarrierCore/Call` ([ui](docs/ui.md) has the shared look, copy and preferences).
- Every test and script deletes the temporary files it creates, even when it fails.
- Config schema lives in `src/config/schema.ts` (the engine's), `src/config/providers.ts` (the accounts' `providers.json`) and `src/sessions/config.ts` (the sessions service's `sessions.json`); changing any of them means updating `docs/configuration.md`.
- A new table file under `src/storage` goes into the list in `drizzle.config.ts`, or drizzle-kit misses it (the sessions service's tables all live in `src/sessions/schema.ts`).
- A prompt change updates the inline snapshots with `pnpm test -u`, and `src/prompts/result.ts` stays in step with `src/execution/caller-result.ts`.
- New or edited prose has one sentence per line.

## Docs

For users: [configuration](docs/configuration.md), [preparing a repo](docs/preparing-a-repo.md), [troubleshooting](docs/troubleshooting.md). Decisions: [ADRs](docs/adr/). Evidence behind them: [research](docs/research/).

**The macOS app's look** - [ui](docs/ui.md) is the guide to how `Carrier.app` is drawn and the catalog of its pieces: the kinds of button and which to use, the divider, text fields, selects, rows that open a form (chevron), lists, menus, empty states, spacing, and the mistakes already made. Read it before you touch any view under `macos/Sources/Carrier`, reuse the pieces it names instead of drawing new ones, and update it in the same change when you add or change a piece or a rule.
It holds how to use the pieces, never what a change did or how one screen behaves (that is `docs/macos/`).

**Trying a change in the app** - `./build-app.sh` with no version builds "Carrier Dev", a separate app (own bundle id and settings, no updater, DEV badge) from the installed Carrier, which you may be using right now.
Never pass it a version to try something: that build is the release one and shares the installed app's id. Details in [CONTRIBUTING.md](CONTRIBUTING.md#developing-against-a-throwaway-folder).

How to contribute: [CONTRIBUTING.md](CONTRIBUTING.md).
A change outside an epic (docs, a dependency, a contained fix, CI) goes through its [direct lane](CONTRIBUTING.md#direct-lane): no epic, no tickets.
Every user-visible change adds a line under Unreleased in [CHANGELOG.md](CHANGELOG.md), in the same PR.

A release is a pushed tag `vX.Y.Z`, run by `.github/workflows/release.yml`; how a release flows to an installed Carrier, the update key and the checks of the first real release are in [releasing](docs/releasing.md). The `release` skill (`.claude/skills/release`) does it from a Mac by running those steps by name: change a step, check the skill.

## solve skills

This repo uses the **solve** skill set - ideas ship through `sharpen -> to-spec -> to-tickets -> ship -> land`, reaching for `tdd` / `code-review` / `code-post` / `code-resolve` when they earn it.

**Tracker:** GitHub Issues via the `gh` CLI - work is labelled `solve:epic`, `solve:ticket`, `solve:refined`, `solve:raw`, `solve:ready`.

**The flow** - how work moves, who does what, when to use each skill: `docs/agents/solve-flow.md`.

**Operations** - tracker, branching and lane-worktree commands: `docs/agents/solve.md`.

# Contributing

Read [README.md](README.md) first, then [AGENTS.md](AGENTS.md) for the layout and conventions. Docs: [configuration](docs/configuration.md), [preparing a repo](docs/preparing-a-repo.md), [troubleshooting](docs/troubleshooting.md), [glossary](docs/glossary.md) and the [ADRs](docs/adr/).

## Getting started on the team

1. Install Node 26, pnpm 12, `gh` and a recent Claude Code.
   Claude Code reads `AGENTS.md` by itself, and the folders under `src/` have their own `AGENTS.md` that load when an agent works there (Claude Code 2.1.290 or later).
   There is no `CLAUDE.md` on purpose: it would shadow `AGENTS.md`.
2. Check the clone: `pnpm install && pnpm typecheck && pnpm test`.
   No tokens and no agents are needed.
3. Install the Solve skills the flow depends on, as in [preparing a repo](docs/preparing-a-repo.md#the-repo-uses-solve).
   How work moves is in [docs/agents/solve-flow.md](docs/agents/solve-flow.md).
4. Pick a ticket: an open `solve:refined` issue with no assignee and no open blocker (the query is under "find the next startable slice" in [docs/agents/solve.md](docs/agents/solve.md)).
   Claim it with `gh issue edit <n> --add-assignee @me`.
5. Branch and open the PR as in [Branches and PRs](#branches-and-prs).

[Agent Forge](https://github.com/AshuLab/agent-forge) gives Carrier separate GitHub bot identities for the author and the reviewer.
You do not need it to develop or to run the unit tests, only to run real epics (your own `gh` login also works there).

Only the maintainers merge into `main` and cut releases: see [releasing](docs/releasing.md).

## Contributing from outside the team

Anyone can open an issue or a PR; only the maintainers merge.
You have no write access to this repo, so you cannot push a branch to it: work from a fork.

1. Open an issue first for anything bigger than a small fix, so the idea is agreed before you spend time on it.
   Comment on an existing issue to say you want it: you cannot be assigned to it, and that is fine.
2. Fork and clone with `gh`:

   ```bash
   gh repo fork AshuLab/carrier --clone --remote   # your fork is "origin", this repo is "upstream"
   cd carrier
   pnpm install && pnpm typecheck && pnpm test
   ```

3. Take the [direct lane](#direct-lane): a branch `<type>/<slug>` from `main`, where `<type>` is `fix`, `docs`, `chore`, `ci` or `test`.
   Features and anything that needs a spec or more than one PR go through an issue first; the epic lane is run by the maintainers.
4. Commit with [Conventional Commits](#commits), add the [CHANGELOG](#changelog) line (or ask for the `no-changelog` label), and run `pnpm typecheck && pnpm test`.
5. Push to your fork and open the PR against `AshuLab/carrier:main`:

   ```bash
   git push -u origin <your-branch>
   gh pr create --repo AshuLab/carrier --base main
   ```

CI on a first PR from a fork waits for a maintainer to approve the run.
Keep your branch up to date by merging `upstream/main` into it, never rebasing.

## Setup and checks

pnpm only, never npm or yarn.

**Working on the repo needs Node 26**: it runs the TypeScript directly, with no build step.
The published package runs on Node 22+ (it is compiled to `dist/`), which is what the README states.

```bash
pnpm install
pnpm typecheck
pnpm test
```

Run `pnpm typecheck` and `pnpm test` before opening a PR. `pnpm test:integration` uses real tools and skips each file unless its `CARRIER_IT_*` / `CARRIER_TEST_*` variables are set (the header of each file lists them). All repo content (code, docs, tests, strings) is in English, except the Spanish translations in `design/copy/es.json` and what a call says and hears in each of its languages (`apple/Sources/CarrierCore/Call`).

| Command | What it does |
|---------|--------------|
| `pnpm build` | Compile to `dist/` (what gets published) |
| `pnpm build:aot` | The engine as one executable with Bun AOT, `dist-aot/carrier`, for the machine you run it on ([ADR 0106](docs/adr/release/0106-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md)); needs the Bun of `.bun-version`, and `scripts/check-engine-aot.sh` proves it |
| `pnpm typecheck` | Type-check the project |
| `pnpm test` | Full unit suite — fakes and a temp SQLite, no network and no real agents |
| `pnpm test:integration` | Integration tests with real tools; they skip with a clear message unless their environment variables are set |
| `pnpm db:generate` | Generate a Drizzle migration after changing the schema |
| `pnpm design` | Write the files each front-end gets from `design/` (the copy in English and Spanish, the tokens, the preferences) |
| `pnpm design:check` | Fail when a committed generated file differs from what `pnpm design` would write; CI runs it |

## Tech stack

| Layer | Technology |
|-------|-----------|
| Runtime | Node.js 22+ for the package (compiled to `dist/`); 26 to work on it, where TypeScript runs via native type stripping. ESM |
| Language | TypeScript (strict) |
| State | SQLite via `better-sqlite3`, schema and migrations with Drizzle ORM + Drizzle Kit |
| Validation | Zod (config, caller result, GitHub responses) |
| Logging | `@ashulab/universal-logger` |
| GitHub access | `gh` CLI, authenticated per profile through Agent Forge (GitHub Apps) |
| Identities | [Agent Forge](https://github.com/AshuLab/agent-forge) bot profiles, or your own `gh` login |
| Agents | Claude Code, Codex and Antigravity (`agy`) CLIs, headless; their models from the cloud or from LM Studio / Ollama |
| Workflow | [Solve](https://github.com/AshuLab/skills) skills (`ship`, `code-review`, ...) |
| Terminal UI | `@clack/prompts` for `init` and `doctor`; plain ANSI escape sequences for the panel |
| Testing | Vitest (unit, and integration gated by environment variables) |
| Package manager | pnpm 12 |

## Repository structure

```text
carrier/
├── src/
│   ├── terminal/       # everything a terminal user sees
│   │   ├── cli/        #   the command line: args, commands/ (run, start, stop/pause/resume/check, status, watch, init, doctor, schema), the control-socket client, config file, the wiring of the real engine, Ctrl+C
│   │   ├── prompts/    #   the terminal contract (`Ui`) and its clack implementation: prompts, spinners, check lines
│   │   ├── wizard/     #   `carrier init`: the flow, what it asks (questions/), what it needs from the machine (deps), the recap
│   │   └── dashboard/  #   the panel: renderers (dashboard, plain), keys and their state, agent-output tail, each epic's stage history
│   ├── status/         # what Carrier is doing right now, read from SQLite (the view any front-end draws)
│   ├── control/        # the control socket: snapshot, pause/resume, check, stop, sessions, events, epic, files, fileDiff, availableRepos (a page at a time), resumeEpic, reload
│   ├── call/           # the calls of phones: the service that holds them
│   ├── client/         # what the web page and that service share as clients of the services
│   ├── connection/     # how a front-end reaches a service: the Unix socket, `carrier server` and `carrier web`
│   ├── machine/        # what `carrier web` does on its machine for its page
│   ├── doctor/         # the checks of `carrier doctor` and the remedy for each failure
│   ├── config/         # config schema, the accounts' `providers.json`, the projects' `projects.json`, defaults, loading/merging, per-repo resolution, JSON Schema, default path
│   ├── orchestration/  # engine: polling, scheduler, stages, retries, restart, final-PR rules, ports + fakes
│   ├── execution/      # AgentRunner/Workspaces ports, caller result parsing and idempotent import
│   ├── harnesses/      # Claude, Codex and Antigravity runners, credentials, local providers, orphan detection
│   ├── integrations/   # GitHub through Agent Forge (`gh` via execFile)
│   ├── prompts/        # author and reviewer prompts (what the agents are told, not terminal prompts)
│   ├── storage/        # SQLite schema, migrations, lock, executions, events, retention
│   ├── logging/        # universal-logger integration
│   └── format/         # duration formatting
├── design/             # the one source of the look, the words and the app's preferences, generated for each front-end by `pnpm design`
│   ├── tokens.json      #   the themes, the accent presets and the semantic colours
│   ├── preferences.json #   the app's preference keys, types, defaults and Settings page
│   ├── copy/            #   the words: en.json, es.json (the Spanish translations), fixtures.json (the fixtures' texts)
│   └── generate.ts      #   writes the generated Swift and TypeScript; `--check` fails when one differs
├── apple/              # the Swift package the native apps share: CarrierCore (the core) and CarrierUI (the pieces), with their tests and the contract fixtures
├── macos/              # the native app: a client of the control socket (see its README)
├── web/                # the page `carrier web` serves: core (state and rules), features (screens), test (against the real sessions service)
├── desktop/            # the Electron app around that page: its window and the `carrier web` it runs
└── docs/
    ├── specs/          # the specs the features were built from
    ├── adr/            # architecture decision records, one folder per topic and an index
    ├── research/       # spike findings
    ├── glossary.md     # domain vocabulary: the index, one line per topic
    └── glossary/       # the terms, one file per topic
```

[`AGENTS.md`](AGENTS.md) has the detail of each folder.

## Developing against a throwaway folder

Everything the sessions service owns is in the Carrier folder, so a development run can use a scratch one and never touch your real `~/.carrier`. Keep the path short: a Unix socket path is limited to about 100 bytes and the host refuses a longer one.

```bash
export CARRIER_HOME=$(mktemp -d /tmp/carrier.XXXXXX)   # the scratch folder
node src/terminal/cli/main.ts sessions-host                # the host in the foreground; Ctrl+C or `chat --stop` ends it
node src/terminal/cli/main.ts chat --list              # from another terminal with the same CARRIER_HOME: "No chat sessions."
node src/terminal/cli/main.ts chat --stop              # ends the host
```

The host creates `$CARRIER_HOME/sessions/` (`state/`, `logs/`) on its own and uses the defaults of `sessions.json`; to try other settings, write `$CARRIER_HOME/sessions.json` before starting it (a wrong file stops the host and names the key). To run the app against it, build it (see [`macos/README.md`](macos/README.md)) and start its binary from the same terminal, so it inherits `CARRIER_HOME`:

```bash
(cd macos && ./build-app.sh)
macos/Carrier.app/Contents/MacOS/Carrier               # opens the window; with `carrier` found, starts the host in $CARRIER_HOME/sessions/ if none answers
```

A build with no version is a dev build, and a build given a version (`./build-app.sh 1.2.3`, what the release workflow does) is a release build.
The dev build is "Carrier Dev" with its own bundle id (`dev.ashulab.carrier.dev`), so it has its own settings and runs beside the installed Carrier.
It has no updater and shows a DEV badge on the Dock icon and, in the sidebar, the logo in pink with a DEV MODE badge, so you can tell it from the one you work with.
Never build with a version to try a change: that build takes the installed app's id and settings.

The app finds `carrier` by itself (the Homebrew one, `/opt/homebrew/bin/carrier`) and says in the Sessions section when it does not. To test your clone's `carrier` instead, run `pnpm build` and put the path of `dist/terminal/cli/main.js` (or of `src/terminal/cli/main.ts`) with "Use another…" under Programs in Settings > Engine; a path ending in `.ts` or `.js` runs under `node`, which the app finds from your login shell. That setting is the dev app's own preference, not part of the folder, and the installed app does not see it. The app replaces a running host only when the installed `carrier` has a newer version, and a build under development keeps the same one, so stop the host with `carrier chat --stop` after changing the code. When you are done, `carrier chat --stop`, press "Use the Homebrew one" in Settings > Engine of the dev app and delete the folder.

## Commits

[Conventional Commits](https://www.conventionalcommits.org/): `type(scope): subject`, for example `feat(macos): ...`, `fix(engine): ...`, `docs: ...`. The types in use are `feat`, `fix`, `docs`, `test`, `chore` and `ci`; the scope is optional and names the area (`macos`, `chat`, `engine`, `cli`, `config`, ...).

## Changelog

Every user-visible change adds one line under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md), in the same PR, under Added, Changed, Deprecated, Removed, Fixed or Security ([Keep a Changelog](https://keepachangelog.com/en/1.1.0/)). Short, plain English, from the point of view of someone using Carrier. A change nobody can see (tests, refactors, CI) needs no line: label the PR `no-changelog` and re-run the Changelog check, which fails a PR that changes `src/` or `macos/Sources/` without touching `CHANGELOG.md`.

Everyone edits `## [Unreleased]`, so two branches often conflict there: keep both lines.

## The public site

Every user-visible change also checks [`website/`](website/AGENTS.md), the public site, in the same PR: whether a page says something that is no longer true, whether a page is missing, and whether the `sidebar` of `website/.vitepress/config.mts` lists it.
The PR says which pages changed, or why none applies.
When `website/` changed, `pnpm install && pnpm build` in that folder passes.

## Writing docs

New or edited prose has one sentence per line.
Markdown renders it the same, and a diff then shows the sentence that changed instead of the whole paragraph.
Files are not reformatted in bulk: they get it as they are edited.

## Versions

[SemVer](https://semver.org/). While Carrier is 0.x, a breaking or large change bumps the minor version and a fix bumps the patch.

## Branches and PRs

`main` is the only long-lived branch; there is no `develop` branch.
Every change reaches `main` through a PR, and PRs merge with merge commits, never squash or rebase.
A PR into `main` that is not a draft runs CI, one workflow per subject, each only when its paths change:
Engine (types, unit tests, migrations, design (`pnpm design:check`), package smoke; not for a PR that only touches `macos/` or `apple/`, except the generated Swift and the string catalog), macOS tests (the unit tests of `apple/` and of the app, and `check-structure.sh`), macOS bundle (only when the packaging changed; the release checks it again), Changelog and Agent context (a byte budget per `AGENTS.md`).
They start together: the macOS ones do not wait for the Linux ones.
After a merge, Engine runs again on `main`, and so do the macOS tests when the app changed (that run also saves the build cache the PRs restore).
The cache only works because `macos/scripts/stable-mtimes.sh` gives every file under `macos/` a modification time decided by its content: the build tool rebuilds a file whose mtime is not the one it recorded, and a checkout stamps all of them with its own time.
If a macOS build in CI compiles everything when a PR changed one file, look there first.
`main` needs a maintainer's approval: `.github/CODEOWNERS` makes them the owners of every file, and a ruleset on `main` requires that review, merge commits only, with no force-push and no deletion.
Force-pushes to `main` are refused, and epic branches have no rules, so `ship` merges slices into them unattended.

There are two lanes.
If the change needs a decision written down (a spec, an ADR) or more than one PR, it is an epic; otherwise it goes direct.

### Epic lane

The solve flow, and what Carrier itself runs.

- The epic branch `feat/<feature>/epic` is cut from `main`, with slice branches `feat/<feature>/<NNN-slug>` as its siblings.
- Each slice gets a PR into the epic branch, and `ship` merges it.
  Slice PRs need no human review and run no CI.
- The epic branch gets one PR into `main`, which `ship` opens as a draft.
- The order to `main`: the reviewer marks the PR ready when starting the review, CI runs, and `land` merges only once CI is green.
  `land`'s own `gh pr ready` is then a no-op.

### Direct lane

Small changes that need no spec or slicing: docs, dependency updates, a contained bug fix, CI tweaks.

- Branch `<type>/<slug>` from `main`, where `<type>` is `fix`, `docs`, `chore`, `ci` or `test`.
  Never `feat/<slug>`: git forbids a branch `feat/x` next to `feat/x/epic`, so a later epic with the same slug could not start.
  Features go through the epic lane.
- One PR into `main`; CI runs, a teammate reviews, it merges with a merge commit.
- A user-visible fix still adds its CHANGELOG line.

The commands for the branches are in [docs/agents/solve.md](docs/agents/solve.md) and the flow is in [docs/agents/solve-flow.md](docs/agents/solve-flow.md).

### Numbered files

Drizzle migrations (`src/storage/migrations/`, `src/sessions/migrations/`: the `NNNN_*.sql` file plus its `meta/` snapshot and journal) and ADRs (`docs/adr/<topic>/NNNN-*.md`, the number global across topics) are numbered in sequence, so two branches can take the same number.
The branch that merges second fixes its number.
Before merging into `main`, merge `origin/main` into your branch (merge, never rebase); if your number is taken:

- Migration: delete your generated migration and its `meta/` snapshot, restore `meta/_journal.json` from `main` and run `pnpm db:generate` again.
  Never edit the journal by hand.
- ADR: rename it to the next free number and update every link to it (grep the old file name).

An epic branch lives longer, so it is usually the second: the rule applies to its PR into `main`, not to every slice.
The two ADRs already numbered `0014` and the two numbered `0023` stay as they are.
Specs and the glossary are named by slug and need no rule.

## Releases

A release is a pushed tag `vX.Y.Z`, run by [`.github/workflows/release.yml`](.github/workflows/release.yml). The procedure by hand, for when Actions is unavailable, is the `release` skill in [`.claude/skills/release`](.claude/skills/release).

# Bun AOT: what it gives Carrier, measured (2026-12-18)

Bun 1.5.0 (released 2026-12-18) compiles TypeScript to machine code at build time with `bun compile`, short for `bun build --compile --aot`.
The feature is marked experimental in Bun's documentation: [AOT](https://bun.com/docs/compiler/aot), [how it works](https://bun.com/bun-aot-how), [compatibility](https://bun.com/docs/compiler/compatibility), [the pull request](https://github.com/oven-sh/bun/pull/45631).
This page is what was measured on Carrier's own code, and what did not work the same.
[ADR 0106](../adr/release/0106-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md) is the decision.

## How it was measured

One Apple Silicon Mac (macOS), Node 26.12, Bun 1.5.0, Carrier 0.36.0, 2026-12-18.
Every run used a scratch `CARRIER_HOME` and a scratch `HOME`, and no run touched `~/.carrier`.
Each process was stopped by the PID taken when it started.

- **Variants:** Node running `dist/` (what is published), the same with `NODE_COMPILE_CACHE`, and the AOT executable.
  Earlier rounds also tried `bun compile --no-aot` (the JIT inside an executable) and `--no-aot --bytecode`.
- **Short commands:** `--version`, `--help`, `schema` and `status`, 30 runs each after 2 warm-ups, the variants interleaved, under `/usr/bin/time -l`.
- **Sessions service:** 4 repetitions, the order alternating.
  After 5 s idle, 15 s of warm-up load, then each of four read requests (`list`, `agents`, `hostInfo`, `listProjects`) alone for 8 s over 8 connections from a Node process, then 10 s idle again.
- **Engine:** 4 repetitions of 60 s watching one repo through a stand-in `gh` that answers every read with an empty list (no epic is found, so no agent starts), polling every 6 s.

The first throughput round had no warm-up and varied 3 to 4 times between identical runs, so it was thrown away: Node's own JIT needs seconds to warm.

## Results (medians)

| | Node (`dist/`) | Node + compile cache | Bun AOT |
|---|---|---|---|
| CPU of `carrier --version` | 490 ms | 480 ms | under 10 ms |
| Peak memory of a short command | 205 MB | 205 MB | 25 MB |
| Wall time of a short command | 600 to 1200 ms (noisy: the machine was busy) | same | 20 ms |
| Sessions service, memory at 5 s idle | 210 MB | | 47 MB |
| Sessions service, memory after load | 214 MB | | 71 MB |
| Engine, memory at 60 s | 197 MB | | 48 MB |
| Engine, CPU in 60 s | 790 ms | | 130 ms |
| Size on disk | 3.7 MB of JS in `dist/`, and the engine folder of `build-engine.sh` is about 82 MB ([0086](../adr/app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)), plus the person's Node | | 83 MB, nothing else |

Requests per second of the sessions service, after the warm-up:

| Request | Node | Bun AOT |
|---|---|---|
| `list` | 5,227 | 8,604 |
| `agents` | 10,843 | 22,194 |
| `hostInfo` | 10,492 | 19,160 |
| `listProjects` | 32,837 | 23,235 |

On `listProjects` the warm JIT wins, and it also uses less CPU per request (30 ms per 1000 against 42 ms).
Bun says the same of untyped, polymorphic code: the JIT learns the shapes by watching, and the compiler has to prove them.
One of four AOT repetitions dropped to about 9,000 requests per second on `hostInfo` and `listProjects`; the cause was not found.
The compile cache of Node did not change the cost of a short command.

## Does it do the same?

- `--version`, `--help`, `schema` and `status` print the same bytes with the same exit code as under Node.
- The sessions service answers `list`, `agents`, `hostInfo`, `listProjects`, `providers` and `offers` identically (process ids and paths aside), with no error under load.
- The engine polled the stand-in `gh` the same 9 times in 60 s and logged no error or warning.
- The vitest suite, run by `bun test` over the same files: 2,966 pass, 106 skip and 7 fail, with `--aot` and without it (the first run, before the fixes below).
  Node's own run passes all 2,910 of its 173 files; the two counts (3,079 and 2,910) were not reconciled, and Bun also picks up the `*.integration.test.ts` files.
- Stopping a command that ignores `SIGTERM` takes the same 3 s grace (3007 ms compiled, 3010 ms under Node) and leaves nothing behind.

The seven failures were the same with and without AOT, so AOT adds none over Bun. None is a product behaviour:

- Tests that start real processes took longer than the 5 s of `bun test`, which does not read `vitest.config.ts`; a 30 s timeout, as the vitest config has, fixed them.
- Tests that write `HOME` while they run: `os.homedir()` in Bun reads `HOME` once, when the process starts.
  A real process gets its `HOME` at start.
- Two tests that start the CLI with stubs written as `#!/usr/bin/env node` on a `PATH` that, under `bun test`, has no `node`.
- Two that read the process name from `ps`: `process.title` does not change what `ps` shows for a Bun executable, which shows the file's name.

With the tests that assume Node skipped under Bun, `bun test` passed: 2,979 pass, 113 skip, 0 fail.
That support was not kept: no job ran `bun test`, so the suite runs under Node (vitest) only.

## What building it needed

- `--asset package.json --asset src/storage/migrations --asset src/sessions/migrations`: `carrier --version` reads `package.json`, and each database reads its migrations from the folder next to its module.
  Compiled, the paths inside the executable are the repo's own, so the two `migrations` folders do not collide.
- With `--no-aot` the modules are bundled into one file and the two `migrations` folders do collide, and `../../package.json` is no longer where `version.ts` looks.
  AOT keeps the module paths.
- `better-sqlite3`, a native module, is embedded and loads with no change.
- A program that starts itself again cannot use `process.argv[1]`: in the executable it is `/$bunfs/root/...`, a path inside it.
  `selfCommand` handles that.
- The compile type-checks the program with the TypeScript 7 checker and passes without a change.
  `bun compile --explain` lists 28 places where an object read from outside (GitHub's JSON, for one) keeps the code on slower lookups; none was changed.
- 33 regular expressions of the claude-agent-sdk and 9 of zod are compiled when the program runs, not before.
- It builds only for the machine it runs on: no cross-compilation.

## Not measured

An epic running end to end with real agents, the sessions service with hundreds of sessions, Linux (the platform Bun tests most), and the memory of a process left running for days.

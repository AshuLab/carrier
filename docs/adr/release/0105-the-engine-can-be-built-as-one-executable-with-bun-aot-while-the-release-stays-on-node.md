# 0105 - The engine can be built as one executable with Bun AOT, while the release stays on Node

- Status: accepted; amended by [0106](0106-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md): the release ships the executable as the headless server
- Date: 2026-12-18

## Context

Carrier ships the engine as JavaScript that runs on the person's own Node, 22 or newer ([0086](../app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)).
That decision refused to bundle Node itself: 141 MB, a binary to sign with the JIT entitlements, one more thing to keep patched.

Bun 1.5.0, released on 2026-12-18, has `bun compile`: it type-checks the program and compiles it, its dependencies and the Bun runtime into one executable that has no JIT.
It is marked experimental.
[The measurements](../../research/bun-aot.md) on Carrier's own code, against the Node build:

- A short command (`--version`, `--help`, `schema`, `status`) takes 20 ms, against 600 to 1200 ms, in 25 MB of memory against 205 MB; the CPU of `--version` is under 10 ms against 490 ms.
- The engine watching a repo uses 48 MB and 130 ms of CPU in a minute, against 197 MB and 790 ms.
- The sessions service holds 71 MB after a load, against 214 MB, and answers three of four request kinds faster.
  The fourth, `listProjects`, is about 30% slower, because a warm JIT beats the compiler on that code.
- The executable is 83 MB, and needs no Node.
- Its output and its replies are the same as Node's, and the same tests pass with and without AOT under `bun test`.

Speed, CPU and memory are what Carrier is trying to spend least of, and the executable also removes the prerequisite that [0086](../app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md) accepted in place of bundling Node.

## Decision

**The engine can be built as one executable with Bun AOT, as a second build next to the Node one.
The release, the npm package, the formula and the app are not changed.**

- `pnpm build:aot` runs `scripts/build-engine-aot.sh` and leaves `dist-aot/carrier`, an executable with the migrations, `package.json` and the native modules inside.
  It builds for the machine it runs on, because AOT does not cross-compile.
- The Bun version is the one in `.bun-version`, and the script refuses another: AOT is experimental and the output depends on the compiler.
- A person or a front-end can use it today: the app takes any executable as `carrier` (the path override in Settings), and runs a file that is not a script as it is.
- `scripts/check-engine-aot.sh` builds it and proves it on a `PATH` with no Node: `--version`, `--help` and `schema` print what the Node build prints, and the sessions service and the engine start detached, answer and stop.
  The reusable `_engine.yml` runs it on Linux and on macOS.
- A program that starts itself again goes through `selfCommand`: `process.argv[1]` of an executable is a path inside it, not a file to hand over.

What does not change: `pnpm build`, the package `@ashulab/carrier`, `scripts/build-engine.sh` and what it packs, the server tarballs, the formula, the app's bundle and the release.
Tests keep running on Node with vitest.

## Alternatives considered

Switch the release to the executable now.
It would remove the Node prerequisite and the `node_modules` of the app's bundle, and it is the larger gain.
It needs the executable built on a runner of each platform and architecture, signing and notarizing a Mach-O with no JIT in the app, the onboarding and the Settings copy that still ask for Node, and the formula and the server tarball changed together.
None of that can be tried without a release, and the compiler is experimental.
This record makes the build and its proof exist first; the switch is its own decision, once the executable has run for a while.

`bun compile --no-aot`, the JIT inside an executable, or `--bytecode`.
Less of the gain, and they bundle every module into one file, where the two migrations folders collide and `version.ts` loses its `package.json`.
The executables measured 143 MB and 153 MB.

Node's compile cache or lazy imports.
The compile cache was measured and changed nothing (480 ms of CPU against 490 ms) for a short command.

Single executable applications of Node.
They bundle Node, 141 MB, and its JIT stays.

## Consequences

A second build to keep passing, on two platforms, in the checks of every pull request that is not a draft.
The release does not run that job (`release.yml` passes `aot: false` to `_engine.yml`): the release ships no executable, so an experimental build cannot stop it.

Bun is a new tool of the repository, pinned in one file.
Linux is checked only by that CI job, since the measurements are from macOS.

Differences a person can see in the executable: `ps` shows the executable's name where Node showed `carrier-engine`, because `process.title` does not reach it, and `HOME` is read once at the start.

The executable keeps every behaviour of the Node build that the checks cover, and nothing else is promised: an epic run end to end with real agents has not been run on it.

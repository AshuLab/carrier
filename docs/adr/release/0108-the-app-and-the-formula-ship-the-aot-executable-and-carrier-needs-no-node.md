# 0108 - The app and the formula ship the AOT executable, and Carrier needs no Node

- Status: accepted; amends [0086](../app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md) (the engine inside the app), [0106](0106-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md) (the release no longer stays on Node) and [0107](0107-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md) (the server tarball holds the addon too)
- Date: 2026-12-20

## Context

[0107](0107-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md) moved the server tarballs to the executable and left the app, the formula and the npm package on Node.
So a person with the app or the formula still needed a Node 22 or newer, and the engine and the sessions service still ran under it: on one Mac, over ten minutes, the sessions service held 272 MB on average and the server 53 MB (`phys_footprint`), and a short command such as `carrier --version` took 0.25 s and 190 MB.
The executable did the same work in [the research](../../research/bun-aot.md) with a third of the memory and a fraction of the CPU.

What kept the app on Node was its signing: the app's nested code is signed with the Developer ID and the hardened runtime, with no exception ([0087](../app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)).
Signed that way, the executable did not start.
`bun compile` puts better-sqlite3's native addon inside the executable and extracts it to `/tmp` at each start, and library validation refuses to load that copy: it is not signed with the app's Team ID ("mapping process and mapped file (non-platform) have different Team IDs").

## Decision

**The app embeds the executable and its SQLite addon, the formula installs the server tarball, and no Carrier artifact but the npm package needs Node.**

- `scripts/build-engine-aot.sh` writes `sqlite.node`, better-sqlite3's addon for the platform it builds for, beside `carrier`, and builds with `--aot-allow-code-from-disk`.
  The engine opens every database with `nativeBinding` set to the `sqlite.node` beside the real path of its executable when there is one (`src/storage/native.ts`); under Node there is none, and better-sqlite3 finds its own.
  The file is not called `better_sqlite3.node`: Bun refuses to load a file of that name from disk.
- The app's engine is `Contents/Resources/engine/carrier` and `sqlite.node`, built per architecture on the Apple Silicon runner (Intel by the x64 Bun under Rosetta).
  `macos/sign-app.sh` already signs every nested Mach-O with the identity and the hardened runtime, so both carry the app's Team ID and library validation loads the addon; neither gets an entitlement, and 0087 stays without exceptions.
  The release runs `scripts/check-engine-aot.sh --exe` on the engine inside the notarized disk image when it is signed with the Developer ID, so the dry run proves the signed engine starts.
  This was proved first on a Mac: signed with the Developer ID and the hardened runtime, the executable failed with the addon compiled in and passed the whole check with `sqlite.node` beside it.
- The Node engine folder leaves the app, and `scripts/build-engine.sh` and `scripts/check-engine.sh` are deleted.
- The server tarball holds `bin/sqlite.node` beside `bin/carrier`, so it extracts nothing to `/tmp` either.
- The formula is a template, `.github/homebrew/carrier.rb`, filled with the server tarball of each platform and architecture and its checksum; it installs `carrier` and `sqlite.node` in `libexec` and depends on `gh` and `git`, not `node`.
  It is built from the `server` jobs' tarballs, so it no longer waits for npm, and npm no longer waits for it.
- A login job installed by an older app runs `node …/engine/dist/terminal/cli/main.js`, which the app no longer has.
  A job is stale when the program it runs is gone, or it hands `node` a file that is no longer a script; any other `carrier` it runs is left, so the app and a Homebrew `carrier` do not take the job from each other.
  `carrier server start` writes a stale job again for the `carrier` that runs it before it loads it, and the app, after an update, runs `install` for a stale job whose server is up and not working for a person, and `install --at-login` (written, not started) for one whose server is down.
  A Homebrew `carrier` writes its `opt/carrier` path into the job, not the versioned Cellar one that `brew upgrade` deletes.
- The app no longer asks for Node: the first-run flow has no Node.js row, and Settings shows Node only for a `carrier` the person chose that is a `.ts` or `.js` file, which still runs under their `node`.
- The npm package `@ashulab/carrier` stays the engine's JavaScript, run by the Node of whoever installs it.

## Alternatives considered

Give the executable `com.apple.security.cs.disable-library-validation`.
It loads the extracted copy, but it is an exception 0087 refuses, and it lets the engine load any library, from a folder anyone can write to.
Rejected.

Sign the addon with the Developer ID before `bun compile` embeds it, so the copy in `/tmp` carries the Team ID.
It needs the identity at build time, in a step that today has none, and it rewrites a file of the pnpm store in place.
Rejected for the file beside the executable, which sign-app.sh already signs.

Move the engine to `bun:sqlite`.
No native addon at all, but a second database driver under Drizzle, and the npm package would keep better-sqlite3 anyway.
Not now.

Keep the formula on the npm package.
It would keep Homebrew users on Node, and the formula would keep depending on what npm serves.
Rejected.

## Consequences

The app's release now builds the executable twice per architecture (once in `check-app.sh`, once for the release bundle) and needs Bun on the runner; the Intel leg needs Rosetta, as the server's does.
`macos-bundle.yml` installs Bun too.

A person's agents installed with npm (`#!/usr/bin/env node`) still need their own Node; the app keeps the folder of the `node` it finds on the engine's `PATH`, and the login job keeps the one on the `PATH` it was installed from.

Formula users are moved from the npm package to the executable on their next `brew upgrade`.
The tap is pushed while the Release is still a draft, so for a few seconds the formula, like the cask, points at files that are not public yet.

Nothing of the app's signed engine has run on GitHub yet: the first dry run from `main` with the `release` Environment's secrets is what proves it, and a failure there stops the release before anything is published.

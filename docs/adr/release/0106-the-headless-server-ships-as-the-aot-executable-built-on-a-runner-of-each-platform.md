# 0106 - The headless server ships as the AOT executable, built on a runner of each platform

- Status: accepted; amends [0105](0105-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md) (the release no longer stays on Node for the server) and, for the server tarball, [0086](../app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)
- Date: 2026-12-19

## Context

[0105](0105-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md) made the executable an opt-in build and left the release alone, because switching the release means the app's bundle, its signing and notarization, and the onboarding that asks for Node.

The headless server is the one artifact of the release that has none of that.
It is a tarball a person downloads and runs from a terminal, it has no signing step of its own, and no front-end asks it for Node.
Today it is the engine's JavaScript, its `node_modules` and a launcher that refuses to start without a Node 22 or newer on the `PATH`.

The executable removes that prerequisite and the folder of dependencies: the macOS tarballs measured 35 MB (Apple Silicon) and 37 MB (Intel), and the executable behind each passed the same check on a `PATH` with no Node.

## Decision

**The four server tarballs ship the AOT executable, each built on a runner of its own platform.**

- `darwin-arm64` and `darwin-x64` are built on the Apple Silicon runner. The Intel executable is made by an x64 Bun of the same version under Rosetta, the way the app's Intel build is made on that runner: it was built and run that way on an Apple Silicon Mac, with the sessions service and the engine started and stopped.
- `linux-x64` and `linux-arm64` are built on a Linux runner of that architecture, since AOT does not cross-compile.
- `scripts/pack-server.sh` packs an executable made by `scripts/build-engine-aot.sh` and refuses one that is not for the platform and architecture the tarball is named for.
- Each runner unpacks its own tarball and runs `scripts/check-engine-aot.sh --exe` on it: `--version`, `--help` and `schema` match Node's, and the sessions service and the engine start, answer and stop, on a `PATH` with no Node.
- The names stay `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` with a `.sha256`, so the release's files, the cask and the docs that point at them do not move.
- A Mac's executable is signed ad hoc, which is how Bun leaves it, and not notarized: it runs when downloaded with `curl` or `gh`, and a browser's download needs `xattr -dr com.apple.quarantine`. The tarball's README and `docs/server.md` say so.

The npm package, the formula, the app's bundle and the engine folder of `scripts/build-engine.sh` do not change.

## Alternatives considered

Keep the Node tarball.
It is what ships today and it works, and it keeps the prerequisite this removes.

Ship both, the executable and the Node tarball.
Two artifacts for one server, and a person has to choose; the check would have to cover both.
Rejected: the release keeps one.

Sign with the Developer ID and notarize the Mac executables now.
It needs the secrets of the `release` Environment in this job and a notarization per tarball.
Not needed for a program run from a terminal; it can come when the app's executable is signed.

Build all four on Linux.
AOT does not cross-compile, so it cannot make a Mac executable there.

## Consequences

The release now depends on the experimental compiler: the `server` jobs are in the `release` job's `needs`, so one that fails (a runner that does not have Rosetta, an architecture runner that is not offered, an executable that fails its check) stops the release until it is fixed or re-run.
`release.yml` runs the AOT check of `_engine.yml` through these jobs and not through `verify`.

Nothing of this matrix has run on GitHub: the macOS builds, the packing and the checks ran on one Apple Silicon Mac, and the two Linux legs have not run at all.
The first dry run of the workflow (`gh workflow run release.yml --ref main`) is where Rosetta on the runner and the Linux arm64 runner are confirmed.

A server updated from the tarball unpacks the new one beside the old, as before; there is no `node_modules` to keep.

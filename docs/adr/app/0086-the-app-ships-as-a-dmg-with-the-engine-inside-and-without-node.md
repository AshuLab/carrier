# 0086 - The app ships as a dmg with the engine inside and without Node

- Status: accepted; its headless server is amended by [0107](../release/0107-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md) (the tarball is the AOT executable, with no Node); amends [0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) ("Homebrew is how the engine is installed", for the app), [0051](../release/0051-the-app-also-ships-as-an-intel-build-with-its-own-zip-and-feed.md) (the artifact is a dmg, no longer a zip) and the engine's route through Homebrew in [0022](../release/0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md); its signing plan ("Signing is ad hoc for now") is carried out by [0087](0087-the-app-is-signed-with-the-developer-id-and-notarized.md)
- Date: 2026-12-10

## Context

[0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) made Homebrew the only way to get the engine: the app finds the Homebrew `carrier`, and a Mac without Homebrew has the app and nothing to run.
It rejected bundling Node (about 141 MB, nested binaries to sign, the JIT entitlements of the hardened runtime, a native module to rebuild) and shipped the app as a zip.

That leaves out the machines where Homebrew, or the public registry it reads, cannot be reached: a company laptop behind a proxy, a Mac that is not allowed to install packages.
Those people can download a file from GitHub and drag an app to Applications.

The audience is developers.
They already need `git`, `gh` and a provider CLI, and they have Node, or can get it from the place their company allows.

What was measured, at 0.30.0:

- The engine as a folder, with its production dependencies and one native module, and without Node: 82 MB uncompressed.
- The same engine with Node, as a `tar.gz`: 55 MB.
- `Carrier.app` as it is today: 111 MB.
- The disk image of the app plus the engine, estimated at 55 to 65 MB.
  The dev app without the engine measured 35 MB as zlib and 25 MB as LZMA, so the real figure comes from the first release build and is expected at or below that estimate.
- Embedding Node as well would add 141 MB, or about 48 MB compressed.

## Decision

**The app ships as a `.dmg` with the engine inside `Carrier.app`, in `Contents/Resources/engine/`, and without Node.**

What ships:

- One disk image per architecture, as the zips were ([0051](../release/0051-the-app-also-ships-as-an-intel-build-with-its-own-zip-and-feed.md)): `Carrier-X.Y.Z.dmg` for Apple Silicon and `Carrier-X.Y.Z-intel.dmg` for Intel.
  The volume is named Carrier and holds `Carrier.app` and a link to `/Applications`: a person opens it and drags one onto the other.
- The engine is the same one the npm package and the formula carry (the sessions service, the engine and the command line), with its production dependencies and the one native module of its platform, and nothing else.
  It holds no platform package of the claude-agent-sdk (its `claude` binary alone is 393 MB).
- Node is the person's own, 22 or newer.
  The first-run onboarding ([0083](0083-the-first-run-is-a-full-window-onboarding-that-marks-itself-done-on-skip.md)) checks it and says what to do when it is missing or old.
- The provider CLIs (Claude, Codex, Antigravity) are never bundled: the engine drives the ones the person installed and signed in to.
- The appcast's enclosure is the disk image (Sparkle 2 updates from a `.dmg`), signed with the update key.
  The dSYM stays a zip.
- The same engine, packed as a tarball without Node, is the headless server: `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` for darwin and linux, arm64 and x64, each with its checksum, on the same GitHub Release.
  It is built by the same script that builds the engine for the app, so the two never differ.

Homebrew stays: the formula and the cask are alternatives, and the cask's `url` is the disk image.

**Signing is ad hoc for now.**
The release signs every Mach-O the engine brings and then the app, in a step of its own, as before ([0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md)).
There is no Node binary in the app, so no JIT entitlement to give and no hardened-runtime exception to argue for.
When the Developer ID arrives, that step signs the nested code inside out with the hardened runtime and a timestamp, the disk image is signed, notarized and stapled, and only then is it signed for Sparkle, whose signature covers the file as it is published.
Nothing else in the release changes.
Notarization is not built yet.

## Alternatives considered

Embed Node in the app.
It removes the one prerequisite, and costs 141 MB (about 48 MB compressed) on every download, a Node binary to sign inside out with the JIT entitlements, and a Node to keep up to date for every vulnerability fix.
Rejected: the audience has Node, and a Mac that has none is told so in the onboarding.

Stay Homebrew-only.
It is the cheapest and is what [0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) chose.
Rejected for the machines where Homebrew or the registry is not reachable, which it leaves with no way in.

Keep the zip and put the engine in it.
It is the same content with the same drag-and-drop gesture hidden: a person opens a zip and gets an app in Downloads, and a disk image shows where the app goes.

A universal binary and one disk image.
Rejected in [0051](../release/0051-the-app-also-ships-as-an-intel-build-with-its-own-zip-and-feed.md) and not reopened here.

## Consequences

A Mac with no Node cannot run the engine until Node is installed.
The app opens, and the onboarding says so.

The engine inside the app has no update of its own: Sparkle replaces the app, and the engine in it, together.
A person who installed the app from the disk image gets a new engine only through a new app.
The route of [0022](../release/0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md) (the app upgrades the Homebrew formula when it finds `carrier` older) no longer applies to that install.

Two engines can be on one Mac, the app's and Homebrew's.
They share the Carrier folder and the protocol decides whether they work together, as it did for the app and the formula.

The release has four more files to build and publish, the server tarballs, and its checks grow with them: the disk image is mounted and the app in it verified, and the engine in it must be this release's, with no Node, no platform package of the claude-agent-sdk and only its own native module.

A person who opens the app on a second Mac before the Developer ID exists is stopped by Gatekeeper, because a downloaded disk image is quarantined and the app is not notarized.
`xattr -dr com.apple.quarantine /Applications/Carrier.app`, or right-click then Open, lets it run.
The Homebrew cask keeps clearing the attribute itself.
That is the weak point of [0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md), unchanged, and it ends with the Developer ID.

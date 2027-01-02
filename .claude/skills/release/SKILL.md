---
name: release
description: Release Carrier from this Mac when GitHub Actions is down, out of minutes or has no macOS runners - it takes what Actions did finish and does the rest here (the apps, the server tarballs, the Homebrew tap, the GitHub Release). The normal way is pushing a tag, which runs `.github/workflows/release.yml`.
argument-hint: <X.Y.Z>
disable-model-invocation: true
---

# release - ship Carrier from this Mac

The normal release is a pushed tag `vX.Y.Z`, and `.github/workflows/release.yml` does everything.
**Use it whenever Actions works**; this is for when it does not, or when its macOS jobs wait for a runner that does not come.
How a release flows, the update key and what a stopped run leaves are in [docs/releasing.md](../../../docs/releasing.md).

`step.sh <job> "<step name>"` (beside this file) runs a step of `release.yml` on this Mac, so what is built, checked and published here is what the workflow would have.
Run the steps with it, never a copy of their commands.
If a step was renamed, `step.sh` says so: read the job in `release.yml` and follow it.

**Ask before each public step** (marked PUBLIC): say what it publishes and wait for the yes.
**The order is the workflow's and matters**: npm, the Release as a draft, the tap, the appcasts, and last the Release published.
Until that last step the installed apps still see the previous release.

An agent's shell forgets variables between commands, so set in each command the ones it uses:

```bash
VERSION=X.Y.Z
STEP=<this repository's checkout>/.claude/skills/release/step.sh   # an absolute path
ARM=/tmp/carrier-arm64; INTEL=/tmp/carrier-x86_64                  # one checkout for each architecture, as each job has its own runner
```

## 1. Before

Check all of this first and tell the person everything that is missing at once:

- Xcode 27.3, the one the workflow builds with (`xcodebuild -version` says it; choose it with `DEVELOPER_DIR`), Node 26, pnpm, Homebrew, and `gh` with push access to `AshuLab/carrier` and `AshuLab/homebrew-tap`.
- 25 GB free.
- The Bun of `.bun-version` in `~/.bun/bin/bun`, and the x64 one of the same version in `~/.bun/x64/bun` (`bun-darwin-x64.zip` of the Bun release, checked against its `SHASUMS256.txt`).
- A valid `Developer ID Application` in `security find-identity -v -p codesigning`, and `xcrun notarytool history --keychain-profile carrier-notary` answers.
  If not: [Setting up signing](../../../docs/releasing.md#setting-up-signing).
- The update key in the login keychain: `security find-generic-password -s https://sparkle-project.org -a ed25519` finds it (without `-w`, which prints the key).
- The release PR is merged: on `main`, `package.json` says `X.Y.Z` and the changelog has its section.

## 2. The tag, and what Actions finished

1. PUBLIC, if the tag is not there yet: `git tag v$VERSION <commit> && git push origin v$VERSION`.
   Push it even when Actions looks slow: its Linux jobs usually run, and they test, publish npm (with no token) and build the two Linux servers.
   Once something was published from a tag it cannot be moved.
2. See the run: `gh run list --workflow release.yml --branch v$VERSION`, then `gh run view <id>`.
   Wait for the Linux jobs (Verify, npm and the two `linux` servers).
3. Ask, then cancel it: `gh run cancel <id>`, and wait until it is `completed`.
   **Two releases at once overwrite each other's files**, so never re-run it after this.
4. Make the checkouts, from the tag and not from `main`, which may have moved on:

   ```bash
   for DIR in $ARM $INTEL; do git worktree add --detach $DIR v$VERSION && (cd $DIR && pnpm install --frozen-lockfile); done
   ```
5. Take the files of the jobs that finished: `gh run download <id> -D /tmp/carrier-files`.
   Move the content of each `server-*`, `app-*` and `desktop-*` folder to `$ARM/out/` and `formula` to `$ARM/formula`.
   **Skip below what is already there.**

## 3. Checks

Skip the ones whose job passed in the run (Verify, Native app tests):
in `$ARM`, `pnpm typecheck`, `pnpm test`, and `macos/scripts/test-ci.sh`.

## 4. Build

The two architectures are independent: run them side by side, each in its checkout.

**The servers**, for `TARGET=darwin-arm64` in `$ARM` and `TARGET=darwin-x64` in `$INTEL`:

```bash
export TARGET=darwin-arm64
$STEP server "Compile the engine" && $STEP server "Pack" && $STEP server "Check the tarball"
```

The Linux ones come from the run.
With no run at all, see [Linux servers with no Actions](#linux-servers-with-no-actions).

**The apps**, for `ARCH=arm64` in `$ARM` and `ARCH=x86_64` in `$INTEL`:

```bash
export ARCH=arm64
$STEP app "Check the app's bundle" && $STEP app "Build the app"

# only from here, as in the workflow; the SHA-1 of the Developer ID Application
# it signs the widget extension too (Contents/PlugIns/FleetActivity.appex), with its own entitlements
export CARRIER_SIGN_IDENTITY=<sha-1> CARRIER_NOTARY_PROFILE=carrier-notary
$STEP app "Sign the app" && $STEP app "Disk image"
macos/notarize.sh out/Carrier-$VERSION.dmg                 # Carrier-$VERSION-intel.dmg in $INTEL
$STEP app "Checksum" && $STEP app "Check the disk image"   # after notarizing, which changes the file
```

**The desktop app** ([ADR 0120](../../../docs/adr/release/0120-the-desktop-app-for-the-mac-ships-as-a-disk-image-beside-the-native-one-and-says-when-there-is-a-new-version.md)), in the same two checkouts, with `ARCH` and the two `CARRIER_*` of above:

```bash
$STEP desktop "Compile the engine" && $STEP desktop "Desktop app" && $STEP desktop "Try the desktop app"
macos/notarize.sh out/Carrier-Desktop-$VERSION.dmg         # Carrier-Desktop-$VERSION-intel.dmg in $INTEL
$STEP desktop "Checksum" && $STEP desktop "Check the desktop app's disk image"
```

Nothing else needs it: if it fails, go on and attach it later.

**The update signature**, once for each architecture, with the person's yes to use the key.
It goes from the keychain to the step and is never printed, exported or written; macOS may ask for permission:

```bash
key() { security find-generic-password -s https://sparkle-project.org -a ed25519 -w; }
SPARKLE_PRIVATE_KEY="$(key)" $STEP app "Sign the disk image" && $STEP app "Appcast"
SPARKLE_PRIVATE_KEY="$(key)" $STEP app "Check the appcast"
```

Then put everything together: `cp $INTEL/out/* $ARM/out/`.
From here on, everything runs in `$ARM`.

## 5. Homebrew

```bash
brew untap local/ci 2>/dev/null; $STEP formula "Formula"
gh repo clone AshuLab/homebrew-tap tap
brew untap local/ci; $STEP release "Cask"
brew untap local/ci
```

`$STEP formula "Install the formula from the tarball"` goes right after `"Formula"`, and only when `brew list --versions carrier` prints nothing: it ends in `brew uninstall carrier`, which would take the person's own.

## 6. Publish

Each one is PUBLIC and safe to repeat:

1. **npm**, only if `npm view @ashulab/carrier@$VERSION version` does not answer.
   It needs the person's `npm login` and 2FA: `pnpm build && $STEP pack "Pack"`, then `$STEP npm "Publish to npm"`.
   npm can take minutes or hours to show it; do not publish again.
2. **The draft**: `$STEP release "GitHub Release as a draft"`.
3. **The tap**, as the person and not as the workflow's bot:
   `cp formula/carrier.rb tap/Formula/ && cp cask/carrier.rb tap/Casks/ && git -C tap add Formula Casks && git -C tap commit -m "carrier $VERSION" && git -C tap push`.
4. **The appcasts**: `$STEP release "Attach the appcasts"`.
5. **The Release**: `$STEP release "Publish the release"`.
   From here the installed apps update.
6. **The desktop app**: `$STEP desktop-release "Attach the desktop app"`.

## 7. After

- `curl -sL https://github.com/AshuLab/carrier/releases/latest/download/appcast.xml | grep $VERSION` answers (allow ten seconds), and the same for `appcast-intel.xml`.
- The person's app offers the update.
  It is probably the app this session runs in, so the person accepts it: never quit, replace or `brew upgrade` it.
- The first time a release is signed with the widget extension inside, check it by hand: the box "The widget extension, signed for real" of [the first real release](../../../docs/releasing.md#5-the-first-real-release-what-only-a-real-tag-proves).
- Clean up: `git worktree remove --force $ARM $INTEL` and delete `/tmp/carrier-files` and `/tmp/ci-carrier-*`.

## When something fails

Repeat from the step that failed, not from the start.
Three steps want their folder gone first, in that checkout: `/tmp/ci-<checkout>/engine` for "Compile the engine" (`desktop-engine` for the desktop app's), `run` for "Check the tarball", `check` and `mount` for "Check the disk image".
A failure in the code needs a new version: the tag stays where it is.

Homebrew 7 asks to trust a tap's formula: `brew trust --formula ashulab/tap/carrier`.

## Linux servers with no Actions

Only when Actions ran nothing at all: the formula needs both.
With Docker running, once for `linux-arm64` and `linux/arm64`, and once for `linux-x64` and `linux/amd64` (emulated, a few minutes):

```bash
cd $ARM && mkdir -p out && git archive HEAD -o /tmp/carrier-src.tar
docker run --rm -i --platform linux/arm64 -e TARGET=linux-arm64 -v /tmp/carrier-src.tar:/src.tar:ro -v $STEP:/step.sh:ro -v $PWD/out:/out node:26-bookworm-slim bash -e <<'LINUX'
apt-get update -qq && apt-get install -qq -y git file ruby curl unzip ca-certificates procps lsof >/dev/null
mkdir /w && tar -xf /src.tar -C /w && cd /w && git init -q
npm i -g --silent "$(node -p "require('./package.json').packageManager.split('+')[0]")"
ZIP=bun-linux-aarch64; [ "$TARGET" = linux-arm64 ] || ZIP=bun-linux-x64
mkdir -p ~/.bun/bin /bun && cd /bun
for FILE in $ZIP.zip SHASUMS256.txt; do curl -fsSLO "https://github.com/oven-sh/bun/releases/download/bun-v$(cat /w/.bun-version)/$FILE"; done
grep " $ZIP.zip$" SHASUMS256.txt | sha256sum -c && unzip -q $ZIP.zip && cp $ZIP/bun ~/.bun/bin/
cd /w && for NAME in "Compile the engine" "Pack" "Check the tarball"; do /step.sh server "$NAME" </dev/null; done
cp out/* /out/
LINUX
```

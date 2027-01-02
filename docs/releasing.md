# Releasing Carrier, and how an installed Carrier updates itself

This page is for the person who cuts a release. It follows one version from the tag to a Mac that already has Carrier, then says where the update key lives and what to tick after the first real release. The decision is [ADR 0022](adr/release/0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md), the design is [the spec](specs/carrier-updates-itself.md), the facts about Sparkle and Homebrew are in [the research](research/sparkle-auto-update.md), and the terms (Appcast, Update key, Free to replace) are in the [glossary](glossary.md). The workflow is the source of truth: [`release.yml`](../.github/workflows/release.yml). When Actions is unavailable or has no macOS runners, the [`release` skill](../.claude/skills/release/SKILL.md) finishes the release from a Mac: it runs the steps of the workflow by their name, so renaming, adding or removing one means updating the skill.

## 1. Cutting a release

A release is a pushed tag `vX.Y.Z`. The tag is the version: nothing is committed back, and the workflow sets the version in its own copy of `package.json`. The minor and the patch must stay below 100, because the app's build number is `X*10000 + Y*100 + Z` and `macos/build-app.sh` refuses anything else.

```bash
git tag vX.Y.Z <commit> && git push origin vX.Y.Z
```

To rehearse, run the workflow by hand from `main`: `gh workflow run release.yml --ref main` (a branch is refused by the Environment `release`, which holds the secrets and only lets `main` and the tags `v*` use them; to rehearse a branch before it is merged, add it to the Environment's deployment branches for the day and take it out after). The app is built and tested on GitHub's `xcode-27` runner with Xcode 27.3, which `.github/scripts/select-xcode.sh` chooses by name; when GitHub takes that version out of the image the job stops there, and the version is changed in that file.
A manual run is a dry run unless it is on a tag and `dry-run` is switched off. It builds, packs, installs the formula from the tarball, builds the app (Apple Silicon, and Intel cross-compiled on the same runner), puts it in disk images, signs them and, when the Apple secrets are set, notarizes them (without them it signs ad hoc and says so as a warning), packs the server tarballs, checks the appcasts and the cask, and publishes nothing.

The run is ten jobs of `release.yml`; the tag is the version of all of them, so the engine and the app stay in sync. Jobs that do not wait for each other run side by side:

| Job | Does | Needs |
|-----|------|-------|
| **Verify** (Linux) | The checks a pull request ran: `pnpm typecheck`, `pnpm test`, the migrations, the package smoke. | |
| **Pack** (Linux) | Reads the version from the tag, `pnpm install --frozen-lockfile`, `pnpm build`, `pnpm pack`. The tarball goes to the run's files. | |
| **Native app tests** (macOS) | The app's unit tests (`macos/scripts/test-ci.sh`, `swift test` with a watchdog). A pull request and a push to `main` run them only when the app changed, and a tag starts from a cold build (no cache), so this is where what is released has passed them. | |
| **Server** (four runners) | The headless server ([ADR 0107](adr/release/0107-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md)): the engine as one AOT executable with no Node, built on a runner of each platform because AOT does not cross-compile: `darwin-arm64` and `darwin-x64` on the Apple Silicon runner (the Intel one with an x64 Bun under Rosetta), `linux-x64` and `linux-arm64` on Linux runners. Each runs `scripts/build-engine-aot.sh` and `scripts/pack-server.sh`, giving `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` and its `.sha256`, unpacks it, and runs it through `scripts/check-engine-aot.sh --exe` on a `PATH` with no Node. | Pack |
| **Formula** (macOS) | The formula installs the server tarball of the machine ([ADR 0108](adr/release/0108-the-app-and-the-formula-ship-the-aot-executable-and-carrier-needs-no-node.md)): the template `.github/homebrew/carrier.rb` is filled with the Release's URL of each of the four tarballs and its checksum, and tried in a throwaway tap: `brew audit --strict`, and an install from this runner's tarball (`darwin-arm64`), whose `carrier --version` and sessions service are checked. The tap's copy is replaced, never edited. | Pack, Server |
| **Native app** (macOS) | `macos/scripts/check-app.sh` checks the bundle (plist, Sparkle, licences, signature, the widget extension and its sandbox) and compiles it once; `macos/build-app.sh` bundles that binary with the version (the release binary is stripped of its debug symbols, which `dsymutil` first writes to `macos/Carrier.dSYM`), with the engine inside it (`scripts/build-engine-aot.sh`: one executable that needs no Node and its SQLite addon, in `Contents/Resources/engine`, compiled by the Bun of `.bun-version`, the Intel one by the x64 Bun under Rosetta; [ADR 0108](adr/release/0108-the-app-and-the-formula-ship-the-aot-executable-and-carrier-needs-no-node.md)), the workflow imports the Developer ID certificate into a keychain made for the job and signs the app with `macos/sign-app.sh` (inside out: the engine's executable and its addon, Sparkle's services, `Autoupdate`, `Updater.app` and the framework, the widget extension with `macos/FleetActivity.entitlements`, then the app with `macos/Carrier.entitlements`, all with the hardened runtime and a secure timestamp), makes the disk image with `macos/make-dmg.sh` (signed with the same identity; `Carrier-X.Y.Z.dmg` and `Carrier-X.Y.Z.dSYM.zip`), has Apple notarize it and staples the ticket (`macos/notarize.sh`, with the App Store Connect API key), then writes the `.sha256` (after stapling, which changes the file) and checks the disk image: it mounts it and verifies the app's signature, Gatekeeper's verdict (`spctl`) and that the app has the hardened runtime and no `com.apple.security.cs.*` exception, that the engine is this version's, its executable and addon of the image's architecture, with no Node engine and no platform package of the claude-agent-sdk, and, signed with the Developer ID, that the engine starts: `scripts/check-engine-aot.sh --exe` runs it from the mounted image (its addon loads only when it carries the app's Team ID), that the binary has the one architecture the image is named for, and that the dSYM's UUID is the one of the binary in it. It does all this twice, for Apple Silicon and for Intel ([0051](adr/release/0051-the-app-also-ships-as-an-intel-build-with-its-own-zip-and-feed.md)): the Intel app is `CARRIER_ARCH=x86_64`, an x86_64-only binary (never a universal one), and its files carry `-intel` (`Carrier-X.Y.Z-intel.dmg`, its `.sha256` and `Carrier-X.Y.Z-intel.dSYM.zip`). Each disk image, stapled by then, is signed with the update key (the secret `SPARKLE_PRIVATE_KEY`, which reaches the signing tool through the environment and its standard input, never a file or the log) and `.github/scripts/appcast.mjs` writes `appcast.xml` (and `appcast-intel.xml` for the Intel image), one item each, and checks it against the app inside the disk image: version, build number, the architecture (read from the binary: `hardwareRequirements arm64` for Apple Silicon and none for Intel, which Sparkle has no value for), the disk image's name and length, the signature and that the key is the app's `SUPublicEDKey`. | Pack |
| **npm** (Linux) | Publishes through trusted publishing (no token); a version already on npm is not published again. The npm package is the engine's JavaScript, run by the person's Node; nothing else of the release depends on it. | Pack, Verify |
| **Publish** (macOS) | The cask is rewritten and tried (`brew audit --cask --strict`; `.github/scripts/cask.mjs release` sets the version and, in `on_arm` and `on_intel`, each architecture's disk image and checksum, and `cask.mjs ensure` makes it declare `auto_updates true` and Sparkle's cache folder in its `zap`), then, in this order, the public steps below. | all of the above |
| **Electron app** and **Publish the Electron app** (macOS, Linux) | The disk images of the desktop app, put on the Release after it is published ([below](#the-desktop-app-for-the-mac)). | Pack; the second one, Publish too |

npm does not wait for the app or the formula: the engine is ready once its checks pass, and the app is a client matched to it by protocol, not by version. The cost is that a version can reach npm and the app then fail (see the table below).

What **Publish** does, in this order (each step needs the ones above it):

1. **The GitHub Release, as a draft,** with the two disk images, their checksums and the two dSYM zips (Apple Silicon and `-intel`), and the four server tarballs with their checksums (`.github/scripts/github-release.sh draft`). The dSYMs are the symbols to symbolicate a crash report of that version. To symbolicate an address, unzip the dSYM of the crash's architecture and run `xcrun atos -o <Carrier.dSYM>/Contents/Resources/DWARF/Carrier -arch arm64 (x86_64 for the Intel dSYM) -l <load address> <address>`; the dSYM's UUID must equal the binary's, which the release already checks. The widget extension's symbols are in the same dSYM, in `DWARF/FleetActivity`. The dSYM embeds the absolute path of the build folder (`/Users/runner` on the runner; a release by hand should be built from a clean clone in a neutral folder). A draft is never `releases/latest`, so the update feed still answers with the previous release.
2. **The tap.** The formula and the cask are pushed to `AshuLab/homebrew-tap` as `carrier X.Y.Z`. From here `brew upgrade` finds the new version.
3. **The appcasts** (`appcast.xml` and `appcast-intel.xml`) are attached to the draft (`github-release.sh attach`). It is still invisible to the apps.
4. **Publish.** `github-release.sh publish` runs `gh release edit --draft=false`. Only now do `https://github.com/AshuLab/carrier/releases/latest/download/appcast.xml` (the Apple Silicon app's feed) and `.../appcast-intel.xml` (the Intel app's) answer with the new version. Right after the release is published that address may answer 404 for about ten seconds.

The order is the point. The moment the appcast is visible an app may update, and the app then asks Homebrew for the new `carrier`, so the tap has to have it first. A run that stops in the middle therefore never leaves the feed on a version without its formula or its appcast.

### What a run that stops leaves, and how to finish it

| It stopped | What is left | The feed |
|------------|--------------|----------|
| Before npm (Verify, Pack or Formula failed) | Nothing published. | Previous release. |
| After npm, while the app or its tests fail | The version is on npm, and a version cannot be published twice. No draft, no tap. | Previous release. |
| After npm, before the draft | The version is on npm. | Previous release. |
| After the draft, before the tap | A draft with the disk images and tarballs. | Previous release. |
| After the tap, before the appcasts | A draft with the disk images and tarballs, and the tap already on the new version: `brew upgrade` already moves people. | Previous release. |
| After the appcasts, before publish | A draft with the disk images and tarballs and the appcasts. | Previous release. |
| After publish | Nothing: it is done. | New release. |

Re-run the failed run: `gh run rerun <run-id> --failed`, or "Re-run failed jobs" on the run's page. Only the jobs that failed (and the ones that waited for them) run again, with the files the others left (kept 7 days): an app that was built is not built again. A job that publishes finds the version on npm and does not publish it again, finds the release as it was left (draft or published) and replaces its files, finds the tap either already at this version (nothing to commit) or pushes it, attaches the appcast and publishes. A half-done release finishes with the same run; there is no cleanup first. Do not delete the tag: it cannot be moved once something was published from it. By hand, the [`release` skill](../.claude/skills/release/SKILL.md) repeats from the step that failed.

Failures that are not a half-done release: a missing `SPARKLE_PRIVATE_KEY` secret stops the **Native app** job at "Sign the disk image", and an appcast whose public key is not the app's stops it at "Check the appcast"; a certificate secret without the notary ones stops it at "Import the signing certificate", and Apple refusing the disk image stops it at "Notarize and staple" with the notary log in the step's output; in all of them the version may already be on npm, but nothing reaches the tap or the feed.

## 2. What the installed app does

For a person who installed with `brew install --cask ashulab/tap/carrier` (the app) and `brew install ashulab/tap/carrier` (the command):

1. **It checks.** The app embeds Sparkle. Sparkle reads the appcast at the fixed address above on its own schedule (every hour, `SUScheduledCheckInterval` in the plist, which is the least Sparkle accepts), and the app also asks for a check in the background every time it opens. A build with no feed (`swift run`) and the app under `--fixture` or `--selftest` never check.
2. **It asks, or installs.** Sparkle's own windows are not used: the app has a user driver of its own, and the update is a pill in the sidebar's title bar. A check that finds an update shows `↓ X.Y.Z`; a click downloads it with its percent in the pill, then the pill says `Restart`, and a click installs and relaunches. A failed download leaves `Retry`. If the person turned on installing by itself, Sparkle installs when the app quits and does not relaunch it. The two choices (check by itself, on by default; install by itself, off by default) are Sparkle's own preferences and have no page in Settings yet. The disk image is accepted only when its signature checks against the public key inside the installed app.
3. **It relaunches.** Sparkle replaces the app in `/Applications` and opens the new one. Sparkle also clears the quarantine attribute, and the app is signed with the Developer ID and notarized ([ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)), with the same identity as the old one, so macOS keeps the Accessibility permission across the update; the first real release is the check of both (section 5).
4. **It brings `carrier` up to date.** An app that came from the disk image carries its own engine, which Sparkle replaces together with the app, so this step is for the Homebrew `carrier` ([ADR 0086](adr/app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)). When the app opens and finds the installed `carrier` (`/opt/homebrew/bin/carrier`) older than itself, it runs `brew update` and then `brew upgrade --formula ashulab/tap/carrier` with `HOMEBREW_NO_ASK=1`, one after the other, in the background and with no question: accepting the update was the consent. The output goes to `<folder>/engine/logs/app-upgrade.log` (`<folder>` is the Carrier folder, `~/.carrier` or `CARRIER_HOME`), a new log for each job. `brew upgrade` may also move `node`, `git` and `gh`, which is Homebrew's behavior.
5. **It replaces what runs, when it is free.** The sessions service, when no session is working or waiting for an approval. The engine, only if it was running, once it has no execution in flight; while it waits the app pauses intake so the queue cannot keep it busy, then stops it, starts the new `carrier`, and pauses it again if the person had paused it. An engine the person had stopped stays stopped. Nothing is forced: a process that is not free keeps running its old version until it is.
6. **If Homebrew fails** (no network, no `brew`, another `brew update` holding the lock), nothing is changed, the old `carrier`, sessions service and engine stay, and the Sessions home and the Sessions section of the sidebar show "Carrier could not be updated" with the reason and the last lines of the log. The app does not retry in that run; it tries again the next time it opens. [Troubleshooting](troubleshooting.md#carrier-could-not-be-updated-after-the-app-updated) says what to do.

A person on a release from before Sparkle has an app that cannot update itself. The first release with Sparkle reaches them through `brew upgrade` (their app is older than the cask, and `auto_updates true` does not stop Homebrew from upgrading an app older than the cask). From then on Sparkle moves the app. Homebrew then leaves an app that Sparkle took past the cask alone, and both paths end at the same version because the cask is pushed before the appcast is published.

## 3. What a Homebrew user who never opens the app sees

Nothing happens by itself: Homebrew does not tell anyone there is a new version. They run `brew upgrade carrier` (the command) and, if they have the app, `brew upgrade --cask carrier`. The engine and the sessions service that are already running keep the old version until they are restarted (`carrier stop` and `carrier start`, `carrier chat --stop`); the next start uses the new `carrier`. The app and `carrier` are still told apart by the protocol of their sockets, so an app and a `carrier` that disagree say which one to upgrade and do not connect ([troubleshooting](troubleshooting.md#the-app-asks-to-update-carrier-or-itself)). If `carrier` is the one that is newer, the message tells them that the app updates itself and, if it has not, to run `brew upgrade --cask carrier`.

## 4. The update key

The update key is an EdDSA key pair. The private half signs every release's disk image, the public half is written in every installed app and checks the signature. It is not an Apple certificate.

- **The public half** is `macos/update-key.pub`. `macos/build-app.sh` copies it into the app's plist as `SUPublicEDKey`, and the workflow's check fails if the key derived from the secret is not that one.
- **The private half** lives in the repository secret `SPARKLE_PRIVATE_KEY` (Settings, Secrets and variables, Actions), as the one base64 line that `generate_keys -x` exports, and in a second place that survives a lost laptop and a lost GitHub account (the owner's own safe storage; it must not be this repository, a log or a chat). A release by hand needs it in the environment variable of the same name. Never write it into a file of the checkout, put it on a command line or print it.
- **Generating a new pair** (only to set up or to start over): let SwiftPM fetch Sparkle once (`cd macos && swift package resolve`), then run `macos/.build/artifacts/sparkle/Sparkle/bin/generate_keys`. It stores the private key in the login Keychain and prints the public key; `generate_keys -p` prints the public key again. Put the public key in `macos/update-key.pub`. Export the private key with `generate_keys -x <file>`, store its content in the second place, set the secret with `gh secret set SPARKLE_PRIVATE_KEY < <file>`, and delete the file. Every installed app carries the public half it was built with, so a new public key only reaches the apps built after it.
- **It cannot be rotated.** Sparkle accepts an update when its signature checks with the key in the installed app, or when the new app is signed by the same code-signing identity as the old one. Until the Developer ID the app was signed ad hoc, so a build never had the same identity as the one before it, and nothing else could vouch for a new key. With the Developer ID ([ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)) a rotation becomes possible, for a release that is signed by the same identity as the installed app, and is a decision of its own: nothing here relies on it.
- **If the private half is lost,** the apps already installed keep working but can no longer be updated by Sparkle: a release signed with a new key is refused as improperly signed. The way out is a new pair, a release signed with it, and `brew reinstall --cask carrier`, which brings a disk image with the new public key, only to the people who run it. Tell them to.
- **If it leaks,** anyone with it can sign an update that every installed app accepts. Treat it like a stolen signing certificate: there is no revocation, only the reinstall above.

## 5. The first real release: what only a real tag proves

Everything else is covered by the dry run, the app's build check (`macos/scripts/check-app.sh`, which the release runs before anything reaches the tap or the update feed) and the tests. These need a real tag and a real Mac. Tick each one after the release, and write what you saw if it differs.

- [ ] **The order of publication.** While the run goes, `gh release view vX.Y.Z --repo AshuLab/carrier --json isDraft` says `true` until the last step; the tap already has the commit `carrier X.Y.Z` before the release is published; and the feed (`curl -sIL https://github.com/AshuLab/carrier/releases/latest/download/appcast.xml`) keeps answering with the previous release (a 404 for the first release with Sparkle, since the previous one has no appcast) until the release is published, then answers 200 with an `appcast.xml` that names X.Y.Z (allow ten seconds).
- [ ] **A re-run of a half-done release finishes it.** The first time a run fails or is cancelled after the draft step (cancelling one on purpose proves it), `gh run rerun <run-id> --failed` ends with the release published, the tap at X.Y.Z, npm untouched and the feed on X.Y.Z.
- [ ] **A Sparkle update from the previous release on a real Mac.** It needs a previous release that already has Sparkle, so it is the second release with Sparkle that can tick it. Install the previous one with the two `brew install` commands, open the app, and see the update offered (or open it again to force a background check). Accept: the app quits and opens at the new version, no Gatekeeper dialog, `xattr -lr /Applications/Carrier.app | grep com.apple.quarantine` prints nothing, `carrier --version` prints the new version once the app has upgraded `carrier`, and `<folder>/engine/logs/app-upgrade.log` has the Homebrew output. For the first release with Sparkle the same Mac gets there with `brew upgrade --cask carrier` instead.
- [ ] **Apple accepts the disk images, and Gatekeeper opens them.** The run's "Notarize and staple" step ends with "notarized and stapled" for both architectures and the "Check the disk image" step's `spctl` lines say `accepted source=Notarized Developer ID`. On a second Mac that never had Carrier, download the `.dmg` from the Release, open it and drag the app out: no dialog, no `xattr`. Try it once with the network off after the drag to see whether the app, which carries no ticket of its own, needs the second stapling of [ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md).
- [ ] **The widget extension, signed for real.** Every earlier build had it ad hoc, so the first signed one is the first time Apple and macOS see it with the Developer ID.
  In the run, "Sign the app" signs `Contents/PlugIns/FleetActivity.appex` before the app, and "Notarize and staple" is accepted with the extension inside.
  On a Mac with macOS 27.3 or later, install the app from the downloaded `.dmg`.
  `codesign -dv --verbose=2 /Applications/Carrier.app/Contents/PlugIns/FleetActivity.appex` names the Developer ID and the same `TeamIdentifier` as the app, with `runtime` in its flags, and `codesign -d --entitlements -` on it shows `com.apple.security.app-sandbox` and nothing else.
  Then, with a window of Carrier on screen and an epic under way, the [Fleet activity](macos/fleet-activity.md) has the mark and the step in the Dynamic Island or the menu bar: one that is there but empty means the sandbox was lost.
  Open it and click it: Carrier comes to the front on the epic.
- [ ] **Dictation under the hardened runtime.** In the notarized app, dictate into a message box: macOS asks for the microphone once and the text appears (the microphone entitlement is the one the app holds), a model downloads and runs, and Dictate in any app pastes after Accessibility is allowed.
- [ ] **Accessibility survives an update.** Allow Accessibility for the first notarized release (macOS asks once more, since the signature changed from ad hoc), then update with Sparkle: the switch still works and `AXIsProcessTrusted()` stays true, with no Reset permission.
- [ ] **One icon in the menu bar after the relaunch (#806).** By eye: after Sparkle relaunches the app there is one Carrier icon, with the app added as a login item (System Settings, General, Login Items) and without. An icon cannot be counted from outside, which is why it is a box here and not a check.
- [ ] **The `brew upgrade` notice.** Happy path: after the update, `<folder>/engine/logs/app-upgrade.log` shows `brew update` and `brew upgrade` finishing, the sessions service and the engine that were free now report the new version (`carrier status`). Failure path, with an old `carrier` and a new app and the network off, the Sessions home shows "Carrier could not be updated" with the reason and the old `carrier` keeps working; turn the network on and open the app again, and it upgrades.

The research file records what the spike already settled on a throwaway app ([the spike's result](research/sparkle-auto-update.md#spike-result-2026-11-11-sparkle-2101-on-an-ad-hoc-app-installed-by-homebrew)); these boxes are the same questions asked of the real thing.

## Setting up signing

These are the steps only a person with the Apple Developer account can do, once ([ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)).
Never paste a certificate, a `.p12`, a `.p8` or a password into a chat, a file of the checkout or a command line: the commands below read them from files and prompts.

1. **Create the Developer ID Application certificate.**
   In Xcode, Settings, Accounts, choose the team, Manage Certificates, the + and Developer ID Application.
   Or at developer.apple.com, Certificates, IDs & Profiles, the + and Developer ID Application, with a certificate request made in Keychain Access.
   The Account Holder creates it; if the option is grayed out for you, ask them.
   Check it: `security find-identity -v -p codesigning` lists `Developer ID Application: <name> (<TEAMID>)`.
   A development certificate (`Apple Development: ...`) cannot be used: Apple notarizes nothing signed with it.
2. **Export it as a `.p12`.**
   In Keychain Access, My Certificates, open the certificate's arrow so its private key shows, select the certificate (the key comes with it), File, Export Items, format `.p12`, with a long password you keep in your password manager.
3. **Create an App Store Connect API key for notarization.**
   At appstoreconnect.apple.com, Users and Access, Integrations, App Store Connect API, Team Keys (not Individual Keys, which the notary service does not accept).
   The first time, the Account Holder has to request access to the API there.
   Generate a key and download its `.p8`: Apple lets you download it once.
   Note its Key ID and, at the top of the page, the Issuer ID (a UUID).
   Which role the key needs: the Apple pages checked do not name one (TN3147 only says `notarytool` takes the same API keys as `altool`).
   Forum reports say a Team key with the Developer role is enough for `notarytool`, and Electron's notarization guide asks for App Manager; neither is Apple's word.
   Make it App Manager (or Admin), and test it with `xcrun notarytool history --key <the .p8> --key-id <id> --issuer <issuer>`: a list (empty is fine) means it works, and a 401 means the key type, the role or the issuer is wrong.
4. **Store a notary profile for your own Mac.**
   `xcrun notarytool store-credentials carrier-notary --key <path/to/AuthKey_XXXXXXXXXX.p8> --key-id <KEYID> --issuer <ISSUER-UUID>`.
   It checks the key with Apple and keeps it in your keychain under that profile name; nothing is written to the repository.
5. **Produce a notarized disk image on your Mac, in one command.**
   Select Xcode 27.3 first, the one the release is built with.
   `CARRIER_SIGN_IDENTITY="Developer ID Application: <name> (<TEAMID>)" CARRIER_NOTARY_PROFILE=carrier-notary macos/release-local.sh X.Y.Z`.
   It builds the release app, signs it inside out, makes and signs the disk image, has Apple notarize it, staples it, runs `spctl -a -t open --context context:primary-signature -vv` on the image and `spctl -a -vv` on the app, and prints the image's path (`macos/release/Carrier-X.Y.Z.dmg`) and its sha256.
   It refuses before it builds when the identity is not a Developer ID one (for a signed image with no notarization, `CARRIER_SKIP_NOTARIZE=1`).
   A version gives the app the id of the installed Carrier: run it where that is fine.
6. **Give the secrets to GitHub, to the Environment `release`** (Settings, Environments, release, or `gh secret set <NAME> --env release --repo AshuLab/carrier`). Repository-level secrets are readable by any workflow run, a branch with an edited workflow included; the Environment is restricted to `main` and the tags `v*` and a reviewer approves each run. `TAP_TOKEN` and `SPARKLE_PRIVATE_KEY` go there too.
   All five, or none:
   - `MACOS_CERTIFICATE_P12`: the `.p12` in base64, `gh secret set MACOS_CERTIFICATE_P12 --env release --repo AshuLab/carrier < <(base64 -i Carrier-DeveloperID.p12)`.
   - `MACOS_CERTIFICATE_PASSWORD`: its password (`gh secret set` asks for it).
   - `NOTARY_API_KEY_P8`: the `.p8` in base64, the same way.
   - `NOTARY_API_KEY_ID`: the Key ID.
   - `NOTARY_API_ISSUER_ID`: the Issuer ID.
   Then delete the exported `.p12` and `.p8` from the disk, keeping them in your password manager or safe storage.
7. **See it in CI before a tag.**
   `gh workflow run release.yml --ref main` runs the dry run (and the reviewer approves its jobs that use the Environment): the log of "Import the signing certificate" says `SIGNING: Developer ID Application`, "Notarize and staple" ends with "notarized and stapled", and nothing is published.
   Without the secrets the same run says `SIGNING: AD HOC, NOT NOTARIZED` as a warning and still passes.
8. **Keep it going.**
   The certificate lasts about thirteen months (the one made on 2026-12-11 expires on 2028-01-10; read its `notAfter` with `security find-certificate -c "Developer ID Application" -p | openssl x509 -noout -dates`) and the Developer Program renews every year; put both dates somewhere you will see them. The first release after the expiry fails at "Import the signing certificate".
   If a key or the `.p12` leaks, revoke the certificate at developer.apple.com or the API key at App Store Connect, and replace the secret.

## The desktop app for the Mac

The **Electron app** job makes it, once for each architecture ([ADR 0120](adr/release/0120-the-desktop-app-for-the-mac-ships-as-a-disk-image-beside-the-native-one-and-says-when-there-is-a-new-version.md)).
`scripts/build-desktop-mac.sh` packs it with an engine inside, signs it with `macos/sign-app.sh` and makes `Carrier-Desktop-X.Y.Z.dmg` (`-intel` for Intel) with `macos/make-dmg.sh`.
The signed app is then opened, hidden, and its tests run on it (`scripts/check-desktop-mac.sh`; the Intel one, under Rosetta, runs only the essential ones), and the image is notarized.
**Publish does not wait for it.**
When it is done and the Release is published, **Publish the Electron app** attaches the two images; when it failed, the version is out without them, and "Re-run failed jobs" adds them later.
It has no appcast and is not in the cask: the installed app asks GitHub for the latest release and offers it only when its image is there.
A pull request that changes the packaging does the same with an ad hoc signature (`macos-bundle.yml`).

## The desktop app for Linux, not released yet

`release.yml` does not build it: its installers were never tried on a real Linux desktop.
What it needs is ready and is tried apart, with `gh workflow run desktop-linux.yml` (GitHub offers a workflow run by hand only once its file is on `main`).
It builds both installers on a runner of each architecture, runs the real app of each, signs them with the update key in a job that uses the Environment `release`, and leaves them as files of the run.

To release it, `release.yml` takes the steps of that workflow and attaches these to the draft, with the appcasts and before it is published:

- the AppImage and the `.deb` of each architecture;
- `latest-linux.yml` and `latest-linux-arm64.yml`, the lists the installed apps read from `releases/latest/download`, already signed (`.github/scripts/sign-desktop.mjs`).

Two things to keep in mind: the version comes from `package.json`, so the job sets the tag's there first, as the others do; and the files are signed after they are built and never changed again.

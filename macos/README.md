# Carrier.app

The macOS app of Carrier: a window, an icon in the Dock and one in the menu bar.
Building needs **Xcode** (see Toolchain).

## Install

A person does not build the app: `brew install ashulab/tap/carrier` installs the `carrier` command and `brew install --cask ashulab/tap/carrier` this app in `/Applications` (a Mac on macOS 26 or later, Apple Silicon or Intel: the cask installs the disk image of the Mac's own architecture), and the app finds that `carrier` by itself.
`brew upgrade carrier` moves the command and `brew upgrade --cask carrier` the app; the app says which one when their protocols differ.
The app also updates itself: it embeds Sparkle, checks for a new release by itself and asks before it installs, and when it opens at the new version it upgrades `carrier` with Homebrew (log: `<folder>/engine/logs/app-upgrade.log`) and replaces the sessions service and the engine that were running when they are free to replace (see the end of [Start Carrier](../docs/macos/lifecycle.md#start-carrier)).
Whether it checks and whether it installs by itself are Sparkle's preferences and have no Settings page yet.
The whole flow is in [releasing](../docs/releasing.md#2-what-the-installed-app-does).
A release is signed with the Developer ID and notarized ([ADR 0087](../docs/adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)): `sign-app.sh` signs it inside out (`CARRIER_SIGN_IDENTITY`; ad hoc without one, which is what a local build and a fork get), `notarize.sh` sends the disk image to Apple and staples it, and `release-local.sh <version>` does the whole chain on this Mac ([setup](../docs/releasing.md#setting-up-signing)). A build of your own is signed ad hoc and the cask clears the quarantine attribute after the download; if macOS still refuses it, see [troubleshooting](../docs/troubleshooting.md#macos-will-not-open-the-app).
[Install](../docs/install.md#uninstall) has the uninstall and what it leaves.
The rest of this file is for developing the app.

## Toolchain

Xcode is required, not just the Command Line Tools.
With the macOS 27 SDK SwiftUI's `@State` is a macro whose plugin ships only with Xcode, so with only the Command Line Tools selected `swift build` fails with `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`.
Install Xcode 27.3 or later.
CI and the release build and test it with Xcode 27.3 on GitHub's `xcode-27` runner, chosen by name in `.github/scripts/select-xcode.sh`, because that runner's default is an older one; a job stops when that version is not there.
The oldest macOS the app opens on is still 26, whatever the SDK: `scripts/check-app.sh` checks it in the plist and in the binary, and the bundle workflow opens both apps on macOS 26.
Select it:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer   # or: export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcode-select -p                                                  # should print the Xcode path, not .../CommandLineTools
```

`build-app.sh` checks this first: with the Command Line Tools selected it prints how to select Xcode and exits 1 without building.

Workaround, unsupported: `swift build --sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk` does build the package under the Command Line Tools (verified), because the older SDK has no `@State` macro.
`swift test` that way was not verified and `build-app.sh` does not use it.

## Build and open

This is how the app is developed; it is not how it is installed.

```sh
cd macos
./build-app.sh          # dev build wrapped in Carrier.app: "Carrier Dev", bundle id dev.ashulab.carrier.dev (its own settings), no updater, a DEV badge on the Dock icon and the sidebar's logo in pink with a "DEV MODE" badge; signed ad hoc
./build-app.sh --open   # same, then opens it
CARRIER_EMBED_ENGINE=1 ./build-app.sh   # the dev build with the engine inside (Contents/Resources/engine), to try the app the way it is installed
./build-app.sh 1.2.3    # a release build: "Carrier", bundle id dev.ashulab.carrier, the updater, 1.2.3 as the version in the plist (0.1.0 for a dev build); the release workflow does this with the tag's version
open Carrier.app
```

`build-app.sh` also embeds Sparkle (`Contents/Frameworks/Sparkle.framework`, with an rpath so the app finds it) and, for a release build only, writes `SUFeedURL`, `SUPublicEDKey` (the content of `update-key.pub`) and `SUEnableAutomaticChecks` into the plist. A dev build gets `CarrierChannel=dev` instead (`isDevBuild` in the app).
The widget extension that draws the Fleet activity is inside both builds, in `Contents/PlugIns/FleetActivity.appex`: the package's executable `FleetActivity` with a plist that `build-app.sh` writes, the app's version and architecture, and the app's identifier plus `.fleet-activity`.
It has the words and the mark of `CarrierCore` in a copy of its own, and its minimum is macOS 27.3 while the app's stays 26.
macOS can go on drawing with the extension of the build before: end the `FleetActivity` process of your own build, by its PID, to see a change.
`CFBundleVersion`, the number Sparkle compares, is `X*10000 + Y*100 + Z` for the version given (1 when none is given); a minor or patch of 100 or more is refused.
A release build always puts the engine inside the app, in `Contents/Resources/engine`: `carrier`, one executable that needs no Node.js, and beside it, where it loads them from, `sqlite.node` (its SQLite addon) and `sherpa-onnx.node` with `libsherpa-onnx-c-api.dylib` and `libonnxruntime.dylib` (speech) ([ADR 0108](../docs/adr/release/0108-the-app-and-the-formula-ship-the-aot-executable-and-carrier-needs-no-node.md), [lifecycle](../docs/macos/lifecycle.md)).
It calls `../scripts/build-engine-aot.sh` before the compile, so a broken engine build fails in seconds, with the Bun of `.bun-version` (the Intel app needs `CARRIER_BUN="arch -x86_64 /path/to/x64/bun"` on an Apple Silicon Mac, and `pnpm install --cpu arm64 --cpu x64` for the Intel speech addon), refuses an executable or an addon of another architecture than the app's, and copies them in before the signature, which seals them with the rest (`sign-app.sh` signs each with the app's identity).
A dev build leaves it out and finds `carrier` in Homebrew, so the build of every day stays fast; `CARRIER_EMBED_ENGINE=1` puts it in a dev build too (a minute or two of compile), and `CARRIER_ENGINE_DIR=<folder>` bundles a folder `build-engine-aot.sh` already made instead of building one (`check-app.sh` and the release build many bundles from one engine).
The app finds it first, before Homebrew's, and runs it as it is; `CARRIER_REUSE_BUILD` only skips `swift build`, as before.
The app starts Sparkle's updater and asks for a background check when it opens from a bundle that has `SUFeedURL`, never under `--fixture` or `--selftest`.
It also writes `NSMicrophoneUsageDescription` (dictation's microphone prompt) and fails when it is missing or empty, as it does for a missing icon.
FluidAudio and WhisperKit are linked by the `Carrier` target only, pinned with `exact:`, and so is `CarrierTerminal`, the repository's own terminal package (`terminal/`, built on libghostty-vt).
libghostty-vt is not in git: `build-app.sh` and `scripts/test-ci.sh` run `terminal/fetch-vt.sh`, which downloads it with its sha256 checked, and it is linked statically, so the bundle has no extra resource bundle for it (the terminal sets `TERM=xterm-256color`).
The libghostty-vt licence ships in `Contents/Resources/Licenses/libghostty-vt`.
`scripts/check-app.sh` builds the app and asserts all of this, including that a release has the engine (the executable and its addon, both of the app's architecture, `VERSION`, and a `carrier --version` that prints it), has no Node engine, no `claude-agent-sdk-*` platform package, no `node` binary and no symlink inside it, and that a dev build has it only with `CARRIER_EMBED_ENGINE=1` (CI runs it on a pull request that touches the packaging, and the release workflow runs it before anything reaches the tap or the update feed).
`update-key.pub` holds the update key's public half (the private half is the repository secret `SPARKLE_PRIVATE_KEY`, see [releasing](../docs/releasing.md#4-the-update-key)); change it only to start a new key pair.
The build number is that `CFBundleVersion`: the same version always gives the same number, and a build with no version is `1`, so a local build is older than any release.

Check the signature with `codesign --verify --deep --strict Carrier.app` and `codesign -dv Carrier.app` (a local build says `Signature=adhoc`; one signed with `CARRIER_SIGN_IDENTITY` says `flags=0x10000(runtime)` and its Team ID).

## Test

```sh
cd macos
terminal/fetch-vt.sh   # once on a clean checkout: libghostty-vt is not in git
swift build && swift test
(cd ../apple && swift build && swift test)   # CarrierCore and CarrierUI, with their tests
```

The shell's layers have no automated tests (of the menu bar icon, `CarrierTests` checks what blinks, that the logo is cut in its three parts and that it takes no clicks); the logic behind them is tested in `CarrierCoreTests` (in `apple/`).
Its smoke check is the self-test flag: it runs the menu's actions from code, one a second (pause, resume and check now are sent to a running Carrier, resume putting back the pause state it found; Stop is only checked, as it would end the Carrier under test), appends a line per step to the file and ends with a line saying the process was still alive.
It also opens each page of Settings in turn (`settings page <name>`, the name always in English, whatever the language of the app), so a page that cannot be drawn ends the process before that last line (under `--fixture` also the screen of the first project).

```sh
./Carrier.app/Contents/MacOS/Carrier --selftest /tmp/carrier-selftest.log
cat /tmp/carrier-selftest.log   # last line: "end: process still alive ..."
```

With `--fixture` the log also has `rings, window open` and `rings, window closed` (`rings=N animating=M`): the spinning rings of running epics, and the looping glows, lights and sparks (`LoopHostView`), turn only while the window is visible and Reduce Motion is off, so the second line must say `animating=0`.

The app keeps running afterwards; quit it from the menu or with `osascript -e 'tell application id "dev.ashulab.carrier.dev" to quit'` (`dev.ashulab.carrier` for a release build).

## Fixture mode

`--fixture [folder]` runs the app against a fake Carrier, so the window can be looked at with no engine.
The app starts an in-process control server (`CarrierCore/Fixtures/FixtureServer.swift`) on a socket in a temporary folder under `/tmp`, points `CARRIER_HOME` at it and connects as to any Carrier.
It answers `snapshot`, `sessions`, `events`, `epic` and `files` from the golden files in `apple/Tests/Fixtures`, `fileDiff` with the first reply of `reply-filediff.json` for any file, pause, resume, check now, stop, `resumeEpic`, `recoverEpic`, `dismissEpic`, `refreshEpic` and `reload` with a plain ok that does nothing (so a Resume in the fixture is confirmed and the card stays on "Resuming…": the snapshot never changes), and refuses what moved to the sessions service (`setWatchedRepos`, `editBehavior`, the role, extra reviewer and skills requests), which the fake sessions service below answers like the real one, against the `engine.json`, `providers.json` and Agent Forge registry of the fixture home (it writes the file with Node's words, keeps every other key, and answers `engine: "applied"`; the three of the Behavior and Watching pages carry Node's codes and key paths, the role ones `config.problem` with a path of `(engine.json)`), so under `--fixture` an identity, provider, model and effort of each role, a persona, a failover, adding, changing and removing an extra reviewer, the lead reviewer switch, a repo's own role with Reset to Roles, a repo's own list of extra reviewers (Same as everywhere, Own list or None) and the orchestrator profile all save, and anything else with an error.
A second socket, `<home>/sessions/state/sessions.sock`, is a fake sessions service (the app finds it through `CARRIER_HOME` like the real one at `<folder>/sessions/state/sessions.sock`): it answers `agents` and `list` from `chat-agents.json` and `chat-list.json`, `events` (by cursor, in pages, as the real host does) from the `chat-events-*.json` files, each naming its session: a finished conversation with markdown, a code block, tool calls, an approval and a failed turn (`chat-events-finished.json`), one with a message streaming (`chat-events-streaming.json`), a session with three parallel subagents, one ending after its turn and one that never ends (`chat-events-subagents.json`), and a Codex session waiting for an approval with four choices (`chat-events-approval.json`; its card answers through `answer`, which the fixture host records as an event, and the golden finished one has Claude's three); a listed session with no file has no events, one that is not listed is an error; the sessions of a fork (`chat-events-forkable.json`: a turn that cannot be forked and two that can; `chat-events-fork-preparing.json`, `chat-events-fork-no-files.json` and `chat-events-fork-handoff.json`), with `fork` (refused like the host's for a session that is not idle and a turn not marked `forkable`; otherwise a session that stays preparing) and `cancelPreparation` of a preparing fork, which deletes it (a build's own `--fixture` shows only what `AppFixture/` holds: run `--fixture apple/Tests/Fixtures` to see these), and the worktree requests: `workspace` (by folder, from `chat-workspace.json`; a folder it does not list is a plain one), `fetch` (`chat-fetch.json`), `githubRepos` (`chat-github-repos.json`, by page, the login on page 1 only; a page it does not list is refused), `newProject` (makes the folder under the fixture home and registers it in its `projects.json` with origin `created`, with no git), the nine project requests of `config` (`addProject`, `removeProject`, `updateProject`, `moveProject`, `updateProjectIcon`, `updateProjectDefaults`, `updateProjectTags`, `updateProjectActions` and `setProjectsFolder`, which write the fixture home's `projects.json` and `sessions.json` and refuse as the host does), `listProjectWorktrees` (several folders in one request, each by the project folder's name from `chat-project-worktrees.json`; a project it does not list has its main clone and no worktrees, and a folder that is not there is refused in its own entry with `folder.missing`; `listProjectRefs`, `checkProjectRefs`, `findFinishedRefs` and `removeProjectRefs` (by the project folder's name from `chat-project-refs.json`, which holds each one's check beside it: a listing leaves the check out, a removal refuses a running epic's, an open session not asked to stop and one marked `fail`, and a worktree removed without its branch is listed as that branch), `listProjectDisk` (by the project folder's name, from `chat-project-disk.json`; a project it does not list was never measured, and nothing is ever being measured), `setProjectIconImage` and `getProjectIconImage` (the image is kept in `<home>/sessions/project-icons/` under a name of its own, checked and refused with the host's codes), `deleteProjectFolder` (refused for a project Carrier did not make, blocked by the golden listing's uncommitted, not pushed or open-session worktrees, and otherwise removing the folder when it lies in the fixture home), `listWatchedRepos`, `watchProject` and `unwatchProject` (the `repos` of the fixture home's `engine.json`), `listProjectClones`, `cloneProject` and `dismissClone` (`chat-project-clones.json`: the clones running or failed at the start; a repository of the listing or of `chat-branches.json` starts cloning and stays at its progress line, any other is refused as one the login cannot see), `suggestName` (cycling through `chat-names.json`'s suggestions) and `checkName` (free unless that file says why not), `regenerateTitle` (a made-up title, or the refusal that a session's `fixtureRefuseTitle` in `chat-list.json` says), `regenerateTitles` (retitles every non-child session not yet retitled or refused when `providers.json` names a generator, and refuses otherwise), `allowedHosts`, `allowHost` and `removeAllowedHost` (kept in memory, every host taken as reachable but `build-box`, which `allowHost` refuses with `host.unreachable`), `setAccounts`, `addAccount`, `editAccount`, `removeAccount` and `setTextGenerator` (change the fixture home's `providers.json` and answer `engine: applied`, refusing as the host does: a taken name, a missing account, an account a role or chat agent names), plus `open` (a session in memory, in a worktree when asked, refused as the host does for a folder that is not a repository, a branch it did not list and an invalid or taken name) and `send` (adds the message to the session's events); anything else is an error too.
The file explorer's `sessionRoot`, `sessionFolder`, `sessionFile`, `sessionChanges`, `sessionDiff`, `sessionSearch` and `sessionLinks` answer from `chat-explorer.json`, one made-up tree for every session (and the names of the conversations that are links to it) and a state of its own for a few ([files](../docs/macos/files.md#where-it-lives-in-the-code)).
`setOption` changes the current value of an option a file lists, or is refused for one it does not list.
`switchAgent` gives an idle listed session another listed agent and a notice with `switched`, and is refused in words for a working or waiting one, the agent it has, one that is not listed and one that is not found.
So the Sessions + is enabled and a selected session shows a conversation.
`folder` defaults to the copy of the golden files that `build-app.sh` puts in `Carrier.app/Contents/Resources/Fixtures`; give one when running without the bundle.
That copy is `apple/Tests/Fixtures` with the content taken out: `AppFixture` holds the conversations below and a snapshot of Carrier with no epics, no queue and no watched repositories. What the app needs to work (agents, providers, usage, workspaces) is still the golden files'. One, "Just a conversation" (`chat-events-text.json`), is a working session of about two hours on the app's own header and background, to look at the whole conversation as a person would find it: markdown answers, thoughts, every kind of call (one failed), approvals and a question answered, a failed turn, a context compaction, two switches of agent, an attached file, four subagents (two finished, one failed, one stopped) and the pull request, diff and background processes of its header. Its events use `ago` (milliseconds before the launch), so it always looks recent; with the session idle, a subagent that never ended is shown stopped. Four more show the cuts and notices of the conversation: "Stopped turn" and "Failed turn" end where Continue and Try again are offered (a send leaves them working: `fixtureWorksOnSend`), "Cuts and notices" has every one as history, a fork's included, and in "Live" a message of `stop`, `error`, `compact`, `compactfail`, `lost` or `notice` brings that event as it arrives (`fixtureReplies`).
"Markdown" is one answer with every element the conversation draws, files with their icons included, and its turn can be forked (a fork here stays preparing: there is no host to finish it).
The row of "Just a conversation" has the marks of two accounts.
Add what a view needs to be looked at to `AppFixture`, one thing at a time; the tests keep their own sessions and epics in `apple/Tests/Fixtures`.
The temporary folder is removed when the app quits.
It holds a `projects.json` with four projects (a GitHub origin, a very long name, a folder that is not a repository and a folder that is not there) for the Projects page; to look at a file that does not match, change it by hand while the app runs and the page follows.
The Dictation page has a history to look at (`Carrier/Features/Dictation/DictationFixtures.swift`, written into its own temporary folder, not the person's): today's four dictations (pasted, copied and cleaned, cancelled, failed) and a few a day for the 20 days before, so History and Statistics have rows, cards and charts.
It combines with `--selftest`.
The session "Reaching other sessions" has a message with an agent's tag and a session's, both from `@`, and every call an agent makes on other sessions (a read, a message that was refused and one that went, a stop and a list are steps of its tool groups, a lone read and a lone list included; the sessions it creates and the runs it starts draw as cards; the session "Hand-overs, one card each" has one card of each kind, refused ones included); its host answers `agentOptions` and lists `references` and `accountDefaults`, so the list of the message box and the account defaults of Settings > Providers can be tried.
Fifteen "Preparing" sessions in `AppFixture` show a session being prepared (`chat-events-preparing-1.json` to `-15.json`, the host stores the `user` event after the `clone`, `worktree` and `agent` steps are done, which is what the waiting and answered sessions have; the clone and action ones have it after their running step, because a fixture opened from the list has no first message of the app's own to anchor the group, and the real host has stored no message yet while a clone runs): waiting for the agent (the amber notice shows after 20 seconds in the conversation), a clone at 63% and a project action with its last line (a session's `fixtureProgress` in `chat-list.json` is the `progress` the fixture adds to its `events` reply), one answered (the group stays folded as "Prepared the session" under the message, with how long it took) and four that failed at each kind of step, drawn as the failed group (`-5` a worktree, with the message above the group: its `user` event comes after the failed step, which the host never writes before the agent step is done, but a fixture opened from the list has no first message of the app's own, so it is what the group stands under; `-6` a clone, `-7` a project action and `-8` the agent, whose host has stored no message yet, so the group is at the top), and three that are not a first preparation: a fork whose group is at the top (`-9`, a restore step done and an action running; `-10`, the action failed, with Try again) and the restore of a cleaned worktree (`-11`, a conversation whose last message brought the folder back, the group right after it with only the restore's steps, over the folded group of the first preparation), and two that ended: a fork the agent answered (`-12`, its group folded at the top) a restore the agent answered (`-13`, its folded group stays under the message that brought the folder back, with a later message below it), and two that did not end well: a first message the agent answered with an error (`-14`, in the host's order: the errored end of the turn and then the failed `message` step, one failed group under the message with Try again) and a restore that stopped (`-15`, an action failed while the folder came back and the host says no preparation runs: its group stays open as one that could not be prepared, red and without Try again, under its message and over the folded first preparation).
`--fixture-epic <issue>` (with `--fixture`) replaces the snapshot's epics with the states of `timeline-epics.json`, one epic each (`acme/web` 2241 to 2277), and selects that one two seconds after the launch; `--fixture-agent <execution id>` then opens that agent's session over it (`t4` of 2243 has a cut, `t1` of 2241 has subagents).
`--fixture-long-transcript` (with `--fixture`) answers `events` with a made-up transcript of 3,600 events (edits with diffs, passing and failing commands with output) instead of the golden file, to scroll a long one, and every session of the sessions service with a made-up conversation of 3,500 events (`longChatEvents`); `--fixture-long-chat-rounds <n>` makes that conversation `n` rounds of seven events and `--fixture-long-chat-grows` adds an event to its end every second, `--fixture-long-chat-streams` writes a message of the agent at its end (a word ten times a second, stored as an event when it is long, with the sessions' notices after each word), and `--fixture-open-session` selects the first conversation four seconds after the launch (to measure it, see [Measuring performance](#measuring-performance)).
The fixture service says `offers` from its own `providers.json` and answers `harnessModels` with the golden models (`chat-harness-models.json`) when that file has an `agy` account. Under `--fixture-hosts` Mac Studio says its own account (`AppFixture/hosts.json`, `offers`: `studio-work`, briefcase, purple, and an Antigravity account found) and its own Antigravity models (`harnessModels`: Gemini 4 Argon at three levels and GPT-OSS 120B), while build-box says none of it ([ADR 0079](../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md)).
`--fixture-engine-off` (with `--fixture`) leaves nothing listening on the engine's socket, as when Carrier is stopped: the fixture host still answers, and its writes of Watching, Behavior and Roles, and the skills requests (a role's skills, the list of an account and a skill made in the app), are answered, the writes saying that the engine is not running.
Fleet's states that need no click: `--fixture-fleet` selects Fleet two seconds after the launch, `--fixture-stop-engine` closes the engine's socket eight seconds after it (Fleet stopped with what was kept) and `--fixture-start starting` or `failed` draws a start under way or failed with nothing started.
`--fixture-live-activity [seconds]` (with `--fixture`) is how to ask for a real Fleet activity of macOS, which a fixture never starts by itself: the one epic of `fleet-activity.json` goes to its next moment every so many seconds (10 when none is given), from its triage to its stops, ends with only a queue, and begins again.
With `--fixture-several-epics` too, it goes through the moments of that file with one to five epics, one of which asks something.
Start it with `open -n Carrier.app --args --fixture --fixture-live-activity 10`: macOS refuses an activity to the binary run by hand.
The app has to be where LaunchServices registers it, so not under `/tmp`, and its window on screen, with the screen unlocked, when the activity starts.
Quit the app to end the activity; one left by a killed app goes at the next launch with the same flag, or of Carrier Dev without `--fixture`.
`--fixture-old-engine` serves an engine that predates answering, waiting for a quota and stopping when the agents finish (`snapshot-old-engine.json`; with `--fixture-epic`, its epic 12 or 4).
`--fixture-stopping` makes the fixture's engine say it stops when its agents finish, and `--fixture-stop-choice` presses Stop four seconds after the launch, to look at the question.
The golden files with epics are given as `--fixture apple/Tests/Fixtures`.
`--fixture-no-engine-config` (with `--fixture`) starts a fixture with no `engine.json`, as on a Mac where Fleet is not set up: the engine is off too, `getEngineSetup` answers the login `diegog` and two bots, and `createEngineConfig` makes the file in the scratch home and refuses with `alreadySetUp` when it is there.
<a id="fixture-hosts"></a>
`--fixture-hosts` (with `--fixture`) adds two remote hosts to the app, "Mac Studio" (desktop icon) and "build-box" (server icon), each a WebSocket server on loopback answering `hello`, `list` and `events` (`FixtureHosts`) with the sessions of `AppFixture/hosts.json` (the same project on two hosts, a waiting session, a done one, a pinned one, a snoozed one, long titles; the pins, snoozes and `seen` marks are fields of its sessions (`pinned`, `snoozedIn`, `seenAgo`), which the fake hosts keep and answer `pin`, `snooze` and `seen` for; `thisMac` there adds the sessions of This Mac), so the sidebar shows By host with three hosts (both take allowed hosts, so the `@` list of a box offers each to a session of the others, and naming one asks; naming build-box and saying yes shows why it could not be given; build-box starts allowed to use Mac Studio, so Mac Studio's sheet in Remote Hosts lists it) (a third remote host, "Mac (Tailscale)", says the same server id as This Mac and two of its sessions: the app shows it only in Settings › Remote Hosts, with "Same server as This Mac", and nowhere else; Mac Studio has the color `purple` from `hosts.json`, to see a host with a color without choosing it: its `color` is one of the 15 named colors of `HostColor`, set for the launch in `sidebar.hostColors`; Settings › Sidebar › Host color shows it as the whole host); the registry is in memory. `--fixture-host-down` (implies `--fixture-hosts`) stops Mac Studio 8 s after launch, so it ends up not answering with its last rows dimmed, and `--fixture-host-reading` (implies it too) delays build-box's hello by 4 s, so it reads for a moment (the connect timeout is 5 s, so a longer wait would show "not answering"). The fixture hosts answer no project request, so in the sheet that chooses where to work each shows the card "Needs a newer Carrier"; with `--fixture-host-down`, once Mac Studio has stopped, it shows "Can't reach host" with Reconnect. `--smoke-window` names them in its `new session sheet host problems:` line (host, kind, title and button).
The fixture sessions service answers `listSkills` from `reply-skill-lists.json` by role: the Author's long list (a short one when asked again), the Reviewer's with a skill that is off, Seguridad API's empty one, Usabilidad's approximate one and a read that fails for the Lead reviewer.

`--onboarding` shows the first-run flow when the window opens, whatever the defaults say, and combines with `--fixture` and `--selftest`; without it those two and `--smoke-window` treat the flow as seen and write nothing about it, so their scripted checks open on the window as before.
Finishing it in a run with `--fixture`, `--selftest` or `--smoke-window` writes nothing either; a real run with `--onboarding` marks it as seen like any other.

Dictation's fixture flags are in [dictation](../docs/macos/dictation.md#under---fixture).

```sh
./Carrier.app/Contents/MacOS/Carrier --fixture
./Carrier.app/Contents/MacOS/Carrier --fixture --selftest /tmp/carrier-selftest.log
```

## Window smoke check

`--smoke-window` opens the window, selects the first epic Carrier reports, waits three seconds, prints what it sees and exits: the minimum content size (1100 by 600), a `columns` line (the width of the sidebar's top row and the x and width of the detail's header as AppKit has them, against what the layout says they should be, with the sidebar shown or hidden, and where the sidebar's button and the logo go), one `scroll pocket` line per scroll pocket (one for each bar over a scroll view), a `window chrome:` line (`no toolbar`, and where the window's three buttons sit against where the header wants them: x 16, middle 34), a `sessions home:` line (what the Sessions home says under its title, and `listed` or the empty state it shows), and a `transcript merge:` line, the time to merge a made-up transcript of 5,004 events (a few milliseconds).
It then selects the first session the sessions service lists and, a second and a half later, prints a `chat transcript:` line (how the conversation is laid out, from the constants of its view: a lazy stack, the newest events first and older ones when scrolled up, pages of 200 events, polled every 250 ms during a turn, every 2 s idle in front, every 5 s idle behind another app, and about every 30 s while hidden) and a `chat feed:` line (the rows the model makes of that session's events, how many of them are runs of tool calls, asked of the sessions service as the view does, and the time it took).
It needs a screen and combines with `--fixture`.

```sh
./Carrier.app/Contents/MacOS/Carrier --smoke-window --fixture
```

## Measuring performance

The app marks its work with signposts, in the subsystem of its bundle id (`dev.ashulab.carrier`, or `dev.ashulab.carrier.dev` for the dev build).
They are declared in `CarrierCore/Support/Signposts.swift`, in four categories:

- `launch`: what `applicationDidFinishLaunching` does, the first commit of the run loop, the dictation history, the model store, the terminal store and the window.
- `poll`: each request on a socket (`request` for either socket, with its command and the bytes read; `sessions request` for a sessions service call), the time a reply takes to decode (`reply envelope`, then `reply decode`, with its bytes), each poll of the epic, the sessions list and a conversation (`conversation poll`), and each page a conversation asks for (`events request`, with the events it brought).
- `feed`: each pass that makes the chat feed (`chat feed`, off the main thread, with the events it took of all those held), what the main thread does with its result (`feed apply`), and each transcript merge.
- `render`: the views that recompute in `body` (`PanelView body`, `ConversationModel init`, `history body`, `markdown`, `conversation body` and `conversation rows` with the rows they worked on), a session's opening (`session open`, from the conversation's task to the end drawn, with the events `session loaded` and `session open scrolled`), the window's state publishes and the writes to user defaults.

A signpost costs next to nothing while nobody records.
Messages carry command names and counts, never what a request or a session holds.

To see them without the full template, start the recording, then run the dev build (`./build-app.sh`, no version) and filter by the subsystem in Instruments or in the export.
`--launch` does not work here: with a Carrier installed, `xctrace` finds the name ambiguous.
`--fixture` runs on a temporary Carrier folder of its own, so `CARRIER_HOME` has no effect there.

```sh
xcrun xctrace record --instrument os_signpost --all-processes --time-limit 25s --output s.trace &
sleep 4
(trap '' PIPE; exec ./Carrier.app/Contents/MacOS/Carrier --fixture)
xcrun xctrace export --input s.trace --toc
```

To read a recording without Instruments, `scripts/signpost-summary.py <trace> --process Carrier` prints each interval's count, total, median, 95th percentile and longest time, and the events it counted; with `--from "session open"` it prints, in order, everything that happened inside that first interval, with its offset and duration.
To open a session with nobody to click, add `--fixture-open-session` (it selects the first conversation four seconds after the launch); `--fixture-long-chat-rounds <n>` sets how many rounds of seven events the long conversation has (500 are 3,500 events, 715 are 5,005), `--fixture-long-chat-grows` adds one event a second at its end, as a session being used, and `--fixture-long-chat-streams` streams a message instead (it is how the evaluations of the conversation's body for a streamed update are counted).
The sessions service's side, `list` with many sessions next to a busy `events`, is `scripts/measure-sessions-list.ts` at the root of the repository; both recipes and what they found are in [sessions opening and use](../docs/research/sessions-opening-and-use.md).

`scripts/perf-sample.sh <app-pid> [sessions-host-pid] [seconds]` samples a running app: CPU and energy, the idle wake-ups and context switches a second, the footprint and, with a sessions service's pid, its process tree with the memory of each process.
It only reads, and it takes pids you captured or were given, never a name.

`scripts/mem-loop.sh <app-pid> <seconds> <interval> <prefix>` follows the memory of a running app: the footprint, the bytes malloc holds alive and the RSS over time, and a `heap` listing at each end to diff by class.
With the app idle, the live bytes should stay flat; a steady rise is a leak, or a thread that lives as long as the app and never drains its autorelease pool (the monitor's thread grew about 1 MB a minute until each pass got its own `autoreleasepool`).
Start the app with `MallocStackLogging=lite` and ask `malloc_history <pid> <address>` (the addresses come from `heap <pid> -addresses all`) for the stack that allocated what is still alive.

The system's own reports on hangs, CPU and disk use, crashes and the daily metrics reach the app through MetricKit (`Carrier/Platform/MetricsSink.swift`) and are kept as JSON in `<Carrier folder>/app/logs/metrics/`, the newest 30.
macOS decides when to deliver them, up to a day later, and may deliver none to an app signed ad hoc (a Developer ID app does not have that doubt); a fixture, a self-test and a smoke run do not subscribe.

A performance test counts work, never time, so it gives the same answer in CI: `ConversationModel.feedWork` (the events a feed was made from), `dictationDays(_:calendar:work:)` and the `publishes(_:over:)` seam.
Where a finding is not fixed yet, the test says so with `withKnownIssue("what is missing")`: it passes today and the failed expectation shows the real number.
The day the fix lands, Swift Testing reports that the known issue did not happen, and whoever fixes it takes the `withKnownIssue` out.

For a measurement by hand, `CARRIER_PERF_FIXTURES=<folder> swift test --filter writesTheLargeFixtures` writes:

- `<folder>/fixtures`: the golden files with a `files` reply of 2,000 paths and a diff of 1,000 rows, to run with `--fixture <folder>/fixtures`.
- `<folder>/home/app/state/dictations.jsonl`: 10,000 dictations, to run with `CARRIER_HOME=<folder>/home`.

The generators are in `apple/Tests/CarrierCoreTests/Dictation/LargeFixtures.swift`; the long transcript's are in `CarrierCore/Dictation/LongTranscript.swift`.

## What the app does

How the app looks is in [ui](../docs/ui.md); what it does, area by area, is in `docs/macos/` (listed in [the docs index](../docs/README.md)); where each area lives in the code is in [AGENTS.md](AGENTS.md).

- [The app shell](../docs/macos/app-shell.md): the Dock and menu bar app, the window, the sidebar and its shortcuts, and file icons.
- [First-run onboarding](../docs/macos/onboarding.md): the five-step flow of a clean install, what it checks and saves and how to reopen it.
- [Starting Carrier and the sessions service](../docs/macos/lifecycle.md): Start Carrier, the sessions service, version checks and replacement.
- [Settings](../docs/macos/settings.md): the sheet and its rail, with a page per group: [App](../docs/macos/settings-app.md), [Chat](../docs/macos/settings.md#sessions-page), [Carrier](../docs/macos/settings-carrier.md) and [Servers](../docs/macos/settings-servers.md).
- [Sessions](../docs/macos/sessions.md): the Sessions home and the Archive.
- [Chat](../docs/macos/chat.md): the conversation, changing the agent, and the context and limits beside the microphone.
- [Files](../docs/macos/files.md): the panel beside a conversation that shows the folder the session works in.
- [Epics](../docs/macos/epics.md): the timeline, the resume card, slices and findings, and the agents' sessions.
- [Fleet](../docs/macos/fleet.md): where the epic automation stands and its setup wizard.
- [Fleet activity](../docs/macos/fleet-activity.md): the epics' step in the Dynamic Island or the menu bar.
- [Projects](../docs/macos/projects.md): the Projects page, a new project and a project's defaults.
- [New session](../docs/macos/new-session.md): the plan, the workspace and the preparation.
- [Terminal](../docs/macos/terminal.md): standalone terminals, tabs and splits, the session drawer and Settings › Terminal.
- [Usage](../docs/macos/usage.md): the quotas and the consumption.
- [Dictation](../docs/macos/dictation.md): the recognizers, the speech models and the capture.
- [Calls](../docs/macos/calls.md): the voice call with Carrier and the audio devices, in development builds only.
- [Command palette](../docs/macos/palette.md): ⌘P opens a box over the window to go to places and run actions from the keyboard.
- [Keep awake](../docs/macos/keep-awake.md): the Mac kept from sleeping by hand or while agents work.
- [Notifications](../docs/macos/notifications.md): what the app tells the person, when, and which switch turns it off.

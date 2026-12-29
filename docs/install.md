# Install, upgrade and uninstall

## Requirements

- A Mac with `git` and the GitHub CLI (`gh`), from [Homebrew](https://brew.sh) or wherever you get your tools: Carrier needs no Node.js, in the app, the formula or the server ([ADR 0108](adr/release/0108-the-app-and-the-formula-ship-the-aot-executable-and-carrier-needs-no-node.md)). The Homebrew install below brings `git` and `gh` if they are missing. Only the npm package (`@ashulab/carrier`) runs on the Node.js 22 or newer you have. The app needs a Mac on macOS 26 or later, Apple Silicon or Intel (an Intel Mac cannot go past macOS 26, so its app stops there too). Working from a clone needs Node.js 26 and pnpm 12.
- At least one agent CLI, installed and logged in from the terminal where you run Carrier. Fleet needs `claude`, `codex` or `agy` (Antigravity); a chat can also run on [other agents](configuration.md#other-agents-over-acp), such as OpenCode or GitHub Copilot. For local models, LM Studio or Ollama running.
- For Fleet, a GitHub identity for each role: [Agent Forge](https://github.com/AshuLab/agent-forge) bot profiles, or your own `gh` login. Two different ones is the clean way; if you cannot get a second one, pick the same for both and they share it: what they publish is signed with their role, and both then act with everything that login's token can do.
- For Fleet, target repos that use the [Solve](https://github.com/AshuLab/skills) flow (see [preparing a repo](preparing-a-repo.md)).

## Install

**The disk image.** Download `Carrier-X.Y.Z.dmg` (Apple Silicon) or `Carrier-X.Y.Z-intel.dmg` (Intel) from the [latest release](https://github.com/AshuLab/carrier/releases/latest), open it and drag Carrier to the Applications folder. The app carries its own engine, one executable that needs no Node.js. It does not bring `claude`, `codex` or `agy`. The app is signed with Carrier's Developer ID and notarized by Apple, so it opens with no warning ([ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)); a disk image from before that, or an app you built yourself, is signed ad hoc and macOS may stop it the first time: right-click it and choose Open, or run `xattr -dr com.apple.quarantine /Applications/Carrier.app` ([ADR 0086](adr/app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)).

**The desktop app.** `Carrier-Desktop-X.Y.Z.dmg` (Apple Silicon) and `Carrier-Desktop-X.Y.Z-intel.dmg` (Intel), of the same release, are Carrier in an Electron window, without the terminals, for a Mac on macOS 13 or later.
It goes to the Applications folder as Carrier Desktop, beside the app above if you have it, and carries its own engine too.
To update it, download the new image when it tells you, quit it and drag the new one over the old one.

**A headless server.** `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` of the same release (`darwin` or `linux`, `arm64` or `x64`) is the same engine without the app, as one executable. Extract it and run `bin/carrier server`; it needs no Node.js ([the server](server.md)).

**iPhone and iPad.** The app is not in the App Store yet: build it from the clone with Xcode, for iOS or iPadOS 27 ([the steps](../README.md#iphone-and-ipad)).

**Homebrew.**

```bash
brew install ashulab/tap/carrier          # the `carrier` command
brew install --cask ashulab/tap/carrier   # the app, in /Applications (optional)
```

The first installs the `carrier` command (with `git` and `gh` if they are missing). A formula and a cask have the same name, so the app needs `--cask`; it depends on the command, and Homebrew installs that first if it is missing. Open the app with a double click: it finds `carrier` by itself, so there is nothing to fill in. Use the full names: it trusts only that formula under Homebrew's tap trust ([ADR 0017](adr/release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md)). The app is notarized (the releases from before that were signed ad hoc), and the cask also clears the quarantine attribute for you; if macOS still refuses to open it, see [troubleshooting](troubleshooting.md#macos-will-not-open-the-app).

Without Homebrew, the command alone installs with `pnpm add -g @ashulab/carrier` (or `pnpm dlx @ashulab/carrier` to run it without installing). To work on Carrier itself, clone the repo and run `pnpm install`; the app is built from the clone as [`macos/README.md`](../macos/README.md) says.

## Upgrade

An app from the disk image updates itself with Sparkle, and the engine inside it with it. For the Homebrew install:

```bash
brew upgrade carrier          # the command: the engine and the sessions service
brew upgrade --cask carrier   # the app
```

Both move to the same release. They can be upgraded at different moments, and when they speak different protocols the app says which one to update and does not connect until you do ([troubleshooting](troubleshooting.md#the-app-asks-to-update-carrier-or-itself)).

If you have the app you do not have to type these. It checks for updates by itself (with [Sparkle](https://sparkle-project.org), once a day and each time it opens), asks before it installs, and relaunches. When it opens at the new version and the installed `carrier` is older, it runs `brew update` and `brew upgrade` for `carrier` (the log is `~/.carrier/engine/logs/app-upgrade.log`), and then replaces the sessions service and the engine that were running, each only when it is free to replace: the host when no session is working or waiting for an approval, the engine when it has no execution in flight (an engine you had stopped stays stopped). If Homebrew fails, the app keeps what you had and says why on the Sessions home. Whether the app checks and whether it installs by itself are Sparkle's own preferences and have no page in Settings yet. What Sparkle compares is the app's build number, derived from the version (`X.Y.Z` is `X*10000 + Y*100 + Z`). The update flow, the update key (its public half is `macos/update-key.pub`) and what to do if something fails are in [releasing](releasing.md) and [troubleshooting](troubleshooting.md#the-app-never-shows-an-update). Without the app, Homebrew tells nobody there is a new version: run the two commands.

## Uninstall

```bash
brew uninstall --cask carrier   # the app first: it depends on the command
brew uninstall carrier          # the command
```

This leaves `~/.carrier` (or your `CARRIER_HOME`), with your config, sessions and `projects/`, the clones and new projects Carrier made, which are your own working copies. Add `--zap` to the cask (`brew uninstall --zap --cask carrier`) to remove also the app's own preferences (`~/Library/Preferences/dev.ashulab.carrier.plist`) and its cache, where the updater keeps what it downloads (`~/Library/Caches/dev.ashulab.carrier`), and nothing else.

To remove the Carrier folder as well, stop Carrier first (`carrier stop` and `carrier chat --stop`), then delete it by hand:

```bash
rm -rf ~/.carrier
```

That deletes everything in it, for good: `engine.json`; `sessions.json`; `providers.json`; `engine/` (its `state/` with `carrier.db`, the control socket and the lock, its `logs/`, the reviewer's checkouts in `reviews/` and the epics' `worktrees/`); and `sessions/` (its `state/` with `sessions.db`, the sessions socket and the lock, its `logs/`, the session `worktrees/`, the attached files waiting in `pending/` and each session's own files in `data/`); and `app/` (the app's terminals and dictation history in `state/`, its `logs/`, and the speech models and terminal shim in `cache/`). `projects/` goes too: it holds the repositories Carrier cloned and the projects it made, which are your own working copies, with any work in them that is not pushed. Move out of it, or commit and push, whatever you want to keep before you delete the folder, and the same for the work in the worktrees. See [Where it keeps things](#where-it-keeps-things).

## Where it keeps things

Carrier's folder is `~/.carrier/` (override it with `CARRIER_HOME`). The engine's config is `~/.carrier/engine.json`. The accounts, one per login of an agent CLI, are in `~/.carrier/providers.json` ([ADR 0020](adr/agents/0020-accounts-live-in-a-file-both-processes-read.md)): the one file besides `engine.json` that both the engine and the sessions service read (the engine when it starts and on each reload, the sessions service at each request), and the app writes it. The engine's schema is `src/config/schema.ts`, the accounts' is `src/config/providers.ts` and the sessions service's is `src/sessions/config.ts`. The sessions service keeps everything else it owns in `~/.carrier/sessions/`:

- `sessions/state/` — the sessions service's `sessions.db` (with its `-wal` and `-shm` files while it is open; it also keeps what the Usage page read of each Claude and Codex log, which is its session ids, folders, models and token counts and never the text of a line), `sessions.sock` and lock; `sessions/logs/` — its logs; `sessions/worktrees/` — the worktrees of the sessions that ask for one; `sessions.json`, at the top of the folder — its optional settings ([configuration](configuration.md#sessions-configuration)).

The engine keeps its files in `~/.carrier/engine/`, in the same Carrier folder; only Carrier writes there, and `--config` changes which config file is read, never this folder:

- `engine/state/` — `carrier.db` (SQLite; `carrier.db-wal` and `carrier.db-shm` are part of it, so keep them with it), `control.sock` and `carrier.lock`.
- `engine/logs/` — `orchestrator.log`, `executions/<id>/` with each agent's full output, and `start.log`. Logs and sessions of a merged or cancelled epic are deleted 30 days after the merge or the close.
  An epic still waiting in ready-for-test keeps them; SQLite and worktrees are never touched.
- `projects/<owner>/<repo>/` and `projects/local/<name>/` at the top of the folder — the clones and new projects Carrier makes by default (`projectsFolder` in `sessions.json` changes where). They are yours: the sessions service clones and creates there, the engine fetches there, and neither process owns them.
- `engine/reviews/<repo>/<epic>/` — the reviewer's separate checkout.
- `engine/worktrees/epic-<n>/<repo>/` — the worktree Carrier cuts for each epic from the project's folder, removed when the epic ends; the lanes of a parallel batch go where the repo's `docs/agents/solve.md` says, and Carrier finds them with git.

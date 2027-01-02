<h1 align="center">
  <img alt="Carrier" src="docs/assets/carrier-logo.png" width="450" />
</h1>

<p align="center">
  <strong>One agent writes it. Another reviews it. You decide.</strong><br />
  Claude Code, Codex and Antigravity on your own machines: a native Mac app, a desktop app for older Macs too, the browser, and an iPhone and iPad app to follow them.<br />
  Work with them live, or hand over a GitHub issue and come back to a reviewed pull request.
</p>

<p align="center">
  <a href="https://ashulab.github.io/carrier/">Website</a> ·
  <a href="https://github.com/AshuLab/carrier/releases/latest">Download for Mac</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/AshuLab/carrier" />
  <img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white" />
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue" />
</p>

<p align="center">
  <img alt="Carrier on a Mac, with a conversation and the changes of a file beside it, and on an iPhone in front, asking to allow the same command" src="docs/assets/readme/hero.webp" width="100%" />
</p>

> **Status:** early (0.x) and built for personal use.
> The main app is the native one for macOS, and the desktop app (Electron) is new.
> The server and `carrier web` also run on Linux, and the iPhone and iPad app is built from source for now.
> Agents run as their regular CLIs (`claude`, `codex`, `agy` and the others) with **your permissions** and no isolation, and a new session does not ask before it acts.
> Read [Security](#security) before pointing it at anything you care about.

## New in 0.46

- **More places to run it.** `carrier web` opens Carrier in the browser of a Mac or a Linux box, and the [desktop app](#install) runs on Macs from macOS 13.
- **More agents.** OpenCode, GitHub Copilot, Kilo Code, Goose, Qwen Code and any other that speaks ACP can chat, and so can the models of LM Studio and Ollama.
- **Work on another host.** Name one of your machines with `@` and the agent starts the session there, and its answer comes back.
- **Calls and sharing from the iPhone and iPad.** Call Carrier from a host's page, and send a screenshot to a session from the share sheet.
- **Free by default.** A new session acts without asking; pick another access in the message box or in Settings › Sessions.

Everything that changed: [changelog](CHANGELOG.md).

## What it does

- **Sessions.** Chat with Claude Code, Codex, Antigravity, OpenCode, GitHub Copilot, Kilo Code, Goose, Qwen Code or another agent that speaks ACP (Cursor, Grok, Gemini and more), with several accounts and local models (LM Studio, Ollama).
  Each session works in your folder or in a worktree of its own, and starts in Free: it acts without asking, until you pick a more careful access.
  Steer it while it works, fork it, switch it to another agent or hand a task to one ([chat](docs/macos/chat.md), [new session](docs/macos/new-session.md)).
- **Agents that work together.** Ask an agent to start other sessions, write to the ones you name with `@`, work on another of your hosts, or give a task to another account or model, and their answers come back to it.
  It never has more permission than the session that asks.
  Claude and Codex can do this; the other agents only chat.
- **Fleet.** Label an epic on GitHub and one agent builds it while others review it, with nobody watching ([below](#fleet-from-a-ready-epic-to-a-tested-one)).
- **iPhone and iPad.** A native app that reaches your machines over Tailscale: see which session needs you, answer its permissions, follow and answer Fleet's epics, keep the conversation going and send it a screenshot from the share sheet ([below](#iphone-and-ipad)).
- **Terminal and files.** Carrier's own [terminal](docs/macos/terminal.md), where each command is a block, with tabs and splits, and a read-only [file explorer](docs/macos/files.md) with each session's changes.
- **Calls.** Press Call and talk to an operator that looks after your sessions, in English, Spanish or French, and with two of its three voice models also in German, Italian, Portuguese or Russian.
  Ask how they are going, have it start one or pass your answer to another, and hear when one ends, fails or needs you ([calls](docs/macos/calls.md)).
  Your voice stays on your machines: only the text goes to the Claude or Codex account that answers.
  From the iPhone and iPad you talk on the phone and the host does the rest ([calls from the iPhone](docs/ios/calls.md)).
- **In a desktop app or the browser.** The desktop app is Carrier in an Electron window, for Macs from macOS 13, and `carrier web` opens the same page in the browser of its machine, a Mac or Linux ([web](docs/web.md)).
  Sessions, Fleet, projects, usage, dictation and calls are there; the terminals are only in the native app.
- **Dictation.** Speak instead of typing, in Carrier or in any app with a shortcut.
  It runs on your machine with Whisper or Parakeet, or with Apple's recognizer in the native app, can clean up the text with a local model, and keeps a history and statistics ([dictation](docs/macos/dictation.md)).
- **Every machine in one list.** Add another Mac or a Linux box, over Tailscale or with a token, and see all their sessions together ([the server](docs/server.md)).
- **Projects.** Clone, create and clean up your repositories and their worktrees and branches ([projects](docs/macos/projects.md)).
- **Usage.** What is left on each account, live, and [where the tokens went](docs/macos/usage.md).
- **While you do something else.** [Notifications](docs/macos/notifications.md) when a session ends or needs you, a menu bar icon that shows what runs, the step of your epics in the [Dynamic Island or the menu bar](docs/macos/fleet-activity.md) (macOS 27.3 or later), and [keep awake](docs/macos/keep-awake.md) so the Mac does not sleep while agents work.
- **Made your own.** Themes and backgrounds, a [command palette](docs/macos/palette.md) and shortcuts you can change, your own instructions for every session, and the Mac app in English or Spanish.

There is no Carrier account and no server of ours in between: repos, sessions and history stay on your machines, and what a model reads goes to the provider you chose.

## Install

There are two apps for the Mac, and you can have both:

| | Native app | Desktop app (Electron) |
|---|---|---|
| macOS | 26 or later | 13 or later |
| Terminals | Yes | No |
| Updates | By itself | It tells you, and you download it |
| Apple Silicon | `Carrier-X.Y.Z.dmg` | `Carrier-Desktop-X.Y.Z.dmg` |
| Intel | `Carrier-X.Y.Z-intel.dmg` | `Carrier-Desktop-X.Y.Z-intel.dmg` |

**The native app:** download the `.dmg` of the [latest release](https://github.com/AshuLab/carrier/releases/latest), open it and drag Carrier to the Applications folder.
It carries its own engine, one executable, so it needs neither Homebrew nor Node.js.
It is signed with a Developer ID and notarized, so it opens with no warning.
Only a build from before notarization, or one you built yourself, may be stopped the first time: right-click it and choose Open, or run `xattr -dr com.apple.quarantine /Applications/Carrier.app`.

**The desktop app:** download its `.dmg` and drag Carrier Desktop to the Applications folder.
It comes with every release since 0.46.0, as `carrier web` does, and carries its own engine too.

**With Homebrew**, the command and the app (the cask installs the native one):

```bash
brew install ashulab/tap/carrier          # the `carrier` command
brew install --cask ashulab/tap/carrier   # the Mac app (optional, macOS 26+, Apple Silicon or Intel)
```

**A headless server** (a Mac or a Linux box that you reach from the app): download `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` from the same release (`darwin` or `linux`, `arm64` or `x64`), extract it and run `bin/carrier server`. It is one executable and needs no Node.js ([the server](docs/server.md)).

You also need at least one agent CLI, installed and logged in; Fleet needs `claude`, `codex` or `agy`.

More options (upgrade, uninstall): [install](docs/install.md).

## First run

Open the app: a welcome asks for your agent and how much it can do, and ends on a new session.
From a terminal, the same is:

```bash
carrier chat --workspace <folder>
```

## iPhone and iPad

<p align="center">
  <img alt="Carrier on three iPhones: the sessions of every machine, a command to allow, and an answer with its code" src="docs/assets/readme/phones.webp" width="100%" />
</p>

The app shows the sessions of all your machines, starts new ones and keeps what it last read for when there is no connection.
On an iPad or an open iPhone Duo, the list stays beside the conversation.
From the share sheet of any app, send a picture, a video or a file to a session without opening Carrier ([share](docs/ios/share.md)).
The phone button on a machine's page calls Carrier there ([calls](docs/ios/calls.md)).

<p align="center">
  <img alt="Carrier on an iPad and on an open iPhone Duo: the list of sessions beside a conversation" src="docs/assets/readme/wide.webp" width="100%" />
</p>

1. On the machine with the agents, turn on Settings › Server › *Allow other devices to connect*, or run `carrier server start --listen tailscale`.
2. Build the app: it needs iOS or iPadOS 27 and is not in the App Store yet, so open `ios/Carrier.xcodeproj` in Xcode, set your team and a bundle id of your own, and run it on your device.
3. With Tailscale on in both, scan the server code that Settings › Server or `carrier server status` shows.

## Fleet: from a ready epic to a tested one

<p align="center">
  <img alt="An epic in Fleet: its stages, the author and the reviewer going back and forth, and the findings of each round" src="website/public/home-mac-epic.webp" width="900" />
</p>

Fleet also needs:

- A GitHub profile for the author and another for the reviewer: [Agent Forge](https://github.com/AshuLab/agent-forge) bots, or your own `gh` login.
- Target repos that use the [Solve](https://github.com/AshuLab/skills) flow, version 0.35.0 or later ([how to prepare one](docs/preparing-a-repo.md)).

Set it up in the app, where Fleet shows a wizard until there is an `engine.json` ([how it works](docs/macos/fleet.md)), or in a terminal:

```bash
carrier init      # guided setup: accounts, profiles, roles, repos. Writes ~/.carrier/engine.json
carrier doctor    # checks the config and the machine, and says how to fix what fails
carrier           # starts Carrier and shows the live panel (Ctrl+C stops it)
```

Then add the label `solve:ready` to an epic in one of the watched repos.
Every question of `carrier init` has a flag ([the flags](docs/cli.md#carrier-init)).

Carrier polls those repos and, for every ready epic, runs the whole loop:

1. **Pick up.** It takes the oldest ready epic when a slot is free and relabels it `carrier:status:running`.
2. **Ship.** An _author_ agent runs [Solve](https://github.com/AshuLab/skills)'s `ship` on the epic in a worktree Carrier cuts from the project's clone, and Carrier checks the final PR on GitHub.
3. **Review.** A _reviewer_ agent with a **different GitHub identity** reviews that PR. If it asks for changes, the author fixes and the reviewer goes again, up to `maxReviews` rounds.
4. **Hand-off.** The epic ends as `carrier:status:ready-for-test` or `carrier:status:needs-human` (with the reason shown). Carrier never merges the final PR: you test it and decide.

You can also give it:

- **More reviewers.** Up to four review in parallel, each with its own model and focus, and a lead reviewer can have the last word ([reviewers](docs/configuration.md#extra-reviewers-and-the-lead-reviewer)).
- **Failover.** A second account or model takes over a role when the first one runs out ([failover](docs/configuration.md#failover)).
- **Your way of working.** A persona for each role, [skills of your own](docs/writing-a-skill.md) for each stage, and different roles for each repo.
- **Small issues.** Label one `carrier:triage` and Carrier takes it to a pull request, or stops and asks you to decide.
  It starts an agent on the text of the issue, so only people you trust should be able to put the label ([triage](docs/configuration.md#triage)).

It survives interruptions: state lives in SQLite, retries first check the real state on GitHub (no duplicate PRs or comments), and a restart picks up where it left.
More in [what the engine does](docs/cli.md#what-the-engine-does).

## Everyday commands

| Command | What it does |
|---------|--------------|
| `carrier chat --workspace <folder>` | Talk to an agent in a session |
| `carrier web` | Open Carrier in the browser of this machine |
| `carrier usage` | Show the quotas and the usage of each account |
| `carrier server start` | Let the app of another machine reach this one (`install` keeps it running) |
| `carrier start` | Run Fleet in the background; `stop`, `pause`, `resume` and `check` control it from any terminal |
| `carrier reload` | Make the running Fleet read `engine.json` and `providers.json` again, with no restart |
| `carrier status` / `carrier watch` | Show what Fleet is doing, once or live |
| `carrier restart <owner/name>#<issue>` | Resume an epic that stopped in `needs-human` |

All the commands and their options: [command line](docs/cli.md).

## Security

Fleet's unattended agents run with **your** permissions: Claude with permissions bypassed, Codex with `--dangerously-bypass-approvals-and-sandbox` and Antigravity with `--dangerously-skip-permissions` (a model served locally changes nothing about this), so they can touch files, credentials and other repos on the machine. Carrier adds no isolation in this version ([ADR 0004](docs/adr/agents/0004-agents-run-on-host-with-terminal-preferences.md)); run it on a machine or user account where you accept that. A device allowed into `carrier server` has full control of that machine ([the server](docs/server.md)). With an Agent Forge bot, each execution's GitHub token has the minimum scopes of its role; with your own `gh` login, it can do all that login can. Either way, your repos should have branch protection. Without a container, stopping an agent does not guarantee that its child processes die. Hardening unattended agents is planned follow-up work.

## Documentation

- **Using it:** [website](https://ashulab.github.io/carrier/) · [install](docs/install.md) · [command line](docs/cli.md) · [configuration](docs/configuration.md) · [preparing a repo](docs/preparing-a-repo.md) · [server](docs/server.md) · [troubleshooting](docs/troubleshooting.md) · [macOS app](macos/README.md)
- **Understanding it:** [glossary](docs/glossary.md) · [specs](docs/specs/) (start with [autonomous-orchestrator](docs/specs/autonomous-orchestrator.md)) · [ADRs](docs/adr/) · [research](docs/research/)
- **Contributing:** [`CONTRIBUTING.md`](CONTRIBUTING.md) (setup, tech stack, repo structure) · [`AGENTS.md`](AGENTS.md) (entry point for coding agents) · [changelog](CHANGELOG.md)

## License

[MIT](LICENSE)

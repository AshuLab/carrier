<h1 align="center">
  <img alt="Carrier" src="docs/assets/carrier-logo.png" width="450" />
</h1>

<p align="center">
  Your coding agents, on your own machines, in one Mac app.<br />
  Chat with Claude Code, Codex and Antigravity, or mark an epic as ready on GitHub and let one agent build it and another review it.
</p>

<p align="center">
  <img alt="Node.js 22+" src="https://img.shields.io/badge/Node.js-22%2B-339933?logo=nodedotjs&logoColor=white" />
  <img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white" />
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue" />
</p>

<p align="center">
  <img alt="A Carrier chat session: the sessions of several hosts in the sidebar and a conversation with tool calls, subagents and approvals" src="docs/assets/app-chat.png" width="900" />
</p>

> **Status:** early (0.x) and built for personal use.
> The app is for macOS, the server also runs on Linux.
> Agents run as the regular `claude`, `codex` and `agy` CLIs with **your permissions** and no isolation.
> Read [Security](#security) before pointing it at anything you care about.

## What it does

- **Sessions.** Chat with Claude Code, Codex or Antigravity, with several accounts and local models (LM Studio, Ollama). Each session works in your folder or in a worktree of its own, asks before it acts according to its permissions, and can be forked, switched to another agent or hand a task to one ([chat](docs/macos/chat.md), [new session](docs/macos/new-session.md)).
- **Fleet.** The epic automation: it takes GitHub epics you mark as ready and ships and reviews them without supervision ([below](#fleet-from-a-ready-epic-to-a-tested-one)).
- **Files and terminal.** A read-only [file explorer](docs/macos/files.md) with each session's changes, and Carrier's own [terminal](docs/macos/terminal.md) with tabs and splits.
- **Projects.** Clone, create and clean up your repositories and their worktrees and branches ([projects](docs/macos/projects.md)).
- **Other machines.** Add the server of another Mac or a Linux box, over Tailscale or with a token, and see every host's sessions together ([the server](docs/server.md)).
- **Usage and dictation.** Live [quotas and history](docs/macos/usage.md) per account, and [dictation](docs/macos/dictation.md) on your Mac, in Carrier or in any app.

## Install

**The app (a Mac on macOS 26 or later):** download the `.dmg` of the [latest release](https://github.com/AshuLab/carrier/releases/latest) (`Carrier-X.Y.Z.dmg` for Apple Silicon, `Carrier-X.Y.Z-intel.dmg` for Intel), open it and drag Carrier to the Applications folder.
The app carries its own engine, so it does not need Homebrew, but it does need [Node.js](https://nodejs.org) 22 or newer: the first run checks it.
It is signed with a Developer ID and notarized, so it opens with no warning.
Only a build from before notarization, or one you built yourself, may be stopped the first time: right-click it and choose Open, or run `xattr -dr com.apple.quarantine /Applications/Carrier.app`.

**With Homebrew**, the command and the app (the cask installs the `.dmg`'s app):

```bash
brew install ashulab/tap/carrier          # the `carrier` command
brew install --cask ashulab/tap/carrier   # the Mac app (optional, macOS 26+, Apple Silicon or Intel)
```

**A headless server** (a Mac or a Linux box that you reach from the app): download `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` from the same release (`darwin` or `linux`, `arm64` or `x64`), extract it and run `bin/carrier server`. It is one executable and needs no Node.js ([the server](docs/server.md)).

You also need at least one agent CLI (`claude`, `codex` or `agy`), installed and logged in.

More options (upgrade, uninstall): [install](docs/install.md).

## First run

Open the app: a welcome walks you through the setup, and **New Session** starts a chat with one of your agents.
From a terminal, the same is:

```bash
carrier chat --workspace <folder>
```

## Fleet: from a ready epic to a tested one

<p align="center">
  <img alt="A finished epic in Fleet: its stages, the agent output of each review round and the merged slices" src="docs/assets/app-overview.png" width="900" />
</p>

Fleet also needs:

- A GitHub profile for the author and another for the reviewer: [Agent Forge](https://github.com/AshuLab/agent-forge) bots, or your own `gh` login.
- Target repos that use the [Solve](https://github.com/AshuLab/skills) flow ([how to prepare one](docs/preparing-a-repo.md)).

Set it up in the app, where Fleet shows a wizard until there is an `engine.json` ([how it works](docs/macos/fleet.md)), or in a terminal:

```bash
carrier init      # guided setup: accounts, profiles, roles, repos. Writes ~/.carrier/engine.json
carrier doctor    # checks the config and the machine, and says how to fix what fails
carrier           # starts Carrier and shows the live panel (Ctrl+C stops it)
```

Then add the label `solve:epic:ready` to an epic in one of the watched repos.
Every question of `carrier init` has a flag ([the flags](docs/cli.md#carrier-init)).

Carrier polls those repos and, for every ready epic, runs the whole loop:

1. **Pick up.** It takes the oldest ready epic when a slot is free and relabels it `carrier:status:running`.
2. **Ship.** An _author_ agent runs [Solve](https://github.com/AshuLab/skills)'s `ship` on the epic in a worktree Carrier cuts from the project's clone, and Carrier checks the final PR on GitHub.
3. **Review.** A _reviewer_ agent with a **different GitHub identity** reviews that PR. If it asks for changes, the author fixes and the reviewer goes again, up to `maxReviews` rounds.
4. **Hand-off.** The epic ends as `carrier:status:ready-for-test` or `carrier:status:needs-human` (with the reason shown). Carrier never merges the final PR: you test it and decide.

It survives interruptions: state lives in SQLite, retries first check the real state on GitHub (no duplicate PRs or comments), and a restart picks up where it left.
More in [what the engine does](docs/cli.md#what-the-engine-does).

## Everyday commands

| Command | What it does |
|---------|--------------|
| `carrier chat --workspace <folder>` | Talk to an agent in a session |
| `carrier usage` | Show the quotas and the usage of each account |
| `carrier server start` | Let the app of another machine reach this one (`install` keeps it running) |
| `carrier start` | Run Fleet in the background; `stop`, `pause`, `resume` and `check` control it from any terminal |
| `carrier reload` | Make the running Fleet read `engine.json` and `providers.json` again, with no restart |
| `carrier status` / `carrier watch` | Show what Fleet is doing, once or live |
| `carrier restart <owner/name>#<issue>` | Resume an epic that stopped in `needs-human` |

All the commands and their options: [command line](docs/cli.md).

## Security

Fleet's unattended agents run with **your** permissions: Claude with permissions bypassed, Codex with `--dangerously-bypass-approvals-and-sandbox` and Antigravity with `--dangerously-skip-permissions` (a model served locally changes nothing about this), so they can touch files, credentials and other repos on the machine. Carrier adds no isolation in this version ([ADR 0004](docs/adr/agents/0004-agents-run-on-host-with-terminal-preferences.md)); run it on a machine or user account where you accept that. A device allowed into `carrier server` has full control of that machine ([the server](docs/server.md)). Each execution's GitHub token has the minimum scopes of its role, and your repos should have branch protection. Without a container, stopping an agent does not guarantee that its child processes die. Hardening unattended agents is planned follow-up work.

## Documentation

- **Using it:** [install](docs/install.md) · [command line](docs/cli.md) · [configuration](docs/configuration.md) · [preparing a repo](docs/preparing-a-repo.md) · [server](docs/server.md) · [troubleshooting](docs/troubleshooting.md) · [macOS app](macos/README.md)
- **Understanding it:** [glossary](docs/glossary.md) · [specs](docs/specs/) (start with [autonomous-orchestrator](docs/specs/autonomous-orchestrator.md)) · [ADRs](docs/adr/) · [research](docs/research/)
- **Contributing:** [`CONTRIBUTING.md`](CONTRIBUTING.md) (setup, tech stack, repo structure) · [`AGENTS.md`](AGENTS.md) (entry point for coding agents) · [changelog](CHANGELOG.md)

## License

[MIT](LICENSE)

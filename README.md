<h1 align="center">
  <img alt="Carrier" src="docs/assets/carrier-logo.png" width="450" />
</h1>

<p align="center">
  An autonomous epic orchestrator that runs on your machine.<br />
  Mark an epic as ready on GitHub. One AI agent builds it, a second one reviews it, and you get an epic ready to test.
</p>

<p align="center">
  <img alt="Node.js 22+" src="https://img.shields.io/badge/Node.js-22%2B-339933?logo=nodedotjs&logoColor=white" />
  <img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white" />
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue" />
</p>

<p align="center">
  <img alt="The Carrier macOS app showing a finished epic: its stages, the agent output of each review round and the merged slices" src="docs/assets/app-overview.png" width="900" />
</p>

> **Status:** first version, macOS only, built for personal use. Agents run as the regular `claude`, `codex` and `agy` CLIs with **your permissions** and no isolation. Read [Security](#security) before pointing it at anything you care about.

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

**A headless server** (a Mac or a Linux box that you reach from the app): download `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` from the same release (`darwin` or `linux`, `arm64` or `x64`), extract it and run `bin/carrier server`. It needs Node.js 22 or newer too ([the server](docs/server.md)).

Before you use it you also need:

- At least one agent CLI (`claude`, `codex` or `agy`), installed and logged in.
- A GitHub profile for the author and another for the reviewer: [Agent Forge](https://github.com/AshuLab/agent-forge) bots, or your own `gh` login.
- Target repos that use the [Solve](https://github.com/AshuLab/skills) flow ([how to prepare one](docs/preparing-a-repo.md)).

More options (upgrade, uninstall): [install](docs/install.md).

## First run

```bash
carrier init      # guided setup: accounts, profiles, one block per role, repos. Writes ~/.carrier/engine.json
carrier           # starts Carrier and shows the live panel (Ctrl+C stops it)
```

The app makes the same file without a terminal: Fleet (the epic automation) shows a setup of four or five steps when there is no `engine.json` ([how it works](docs/macos/fleet.md)).

`carrier init` asks, in this order:

1. Your AI accounts (it finds the agent CLIs and keeps the accounts you already have).
2. The GitHub profile of the orchestrator.
3. One block for each role (author, reviewer, any extra reviewers and an optional lead reviewer): its GitHub profile, its account, whether to change the model and effort, whether to customise the persona, and its failover when you have two accounts.
4. Whether every role uses Solve's skills (Enter says yes), and the skill of each stage when it does not ([writing a skill](docs/writing-a-skill.md)).
5. The repos to watch.

Every question has a flag, and `--yes` asks nothing.
An extra reviewer is named by its flags: `--extra-reviewer "<name>=<harness>:<model>"` creates one, and `--extra-reviewer-type "<name>=<type>"` and the other `--extra-reviewer-*` flags set its fields, and `--author-ship-skill`, `--reviewer-review-skill` and the other skill flags name the skill of a stage ([the flags](docs/cli.md#carrier-init)).

With every default accepted a role costs its profile and its account, then Enter for the model and effort, the persona and, with two or more accounts, the failover.
At the end it shows a recap, saves the config, runs the checks of `carrier doctor` and offers to start Carrier.
You can run `carrier doctor` yourself at any time: it checks the config and the machine and tells you how to fix what fails.

Then add the label `solve:epic:ready` to an epic in one of your repos and watch the panel. Prefer the Mac app? Open it: it finds `carrier` by itself.

## How it works

Carrier polls the repos you list and, for every epic labelled `solve:epic:ready`, runs the whole loop without supervision:

1. **Pick up.** It takes the oldest ready epic when a slot is free and relabels it `carrier:status:running`.
2. **Ship.** An _author_ agent (Claude Code, Codex or Antigravity) runs [Solve](https://github.com/AshuLab/skills)'s `ship` on the epic in a worktree Carrier cuts from the project's clone, and Carrier checks the final PR on GitHub.
3. **Review.** A _reviewer_ agent with a **different GitHub identity** reviews that PR. If it asks for changes, the author fixes and the reviewer goes again, up to `maxReviews` rounds.
4. **Hand-off.** The epic ends as `carrier:status:ready-for-test` or `carrier:status:needs-human` (with the reason shown). Carrier never merges the final PR: you test it and decide.

It survives interruptions: state lives in SQLite, retries first check the real state on GitHub (no duplicate PRs or comments), and a restart picks up where it left. More in [what the engine does](docs/cli.md#what-the-engine-does).

## Everyday commands

| Command | What it does |
|---------|--------------|
| `carrier start` | Run in the background; `stop`, `pause`, `resume` and `check` control it from any terminal |
| `carrier reload` | Make the running Carrier read `engine.json` and `providers.json` again, with no restart |
| `carrier status` / `carrier watch` | Show what the running Carrier is doing, once or live |
| `carrier restart <owner/name>#<issue>` | Resume an epic that stopped in `needs-human` |
| `carrier chat --workspace <folder>` | Talk to an agent in a session |

All the commands and their options: [command line](docs/cli.md).

## Security

Unattended agents run with **your** permissions: Claude with permissions bypassed, Codex with `--dangerously-bypass-approvals-and-sandbox` and Antigravity with `--dangerously-skip-permissions` (a model served locally changes nothing about this), so they can touch files, credentials and other repos on the machine. Carrier adds no isolation in this version ([ADR 0004](docs/adr/agents/0004-agents-run-on-host-with-terminal-preferences.md)); run it on a machine or user account where you accept that. Each execution's GitHub token has the minimum scopes of its role, and your repos should have branch protection. Without a container, stopping an agent does not guarantee that its child processes die. Hardening unattended agents is planned follow-up work.

## Documentation

- **Using it:** [install](docs/install.md) · [command line](docs/cli.md) · [configuration](docs/configuration.md) · [preparing a repo](docs/preparing-a-repo.md) · [troubleshooting](docs/troubleshooting.md) · [macOS app](macos/README.md)
- **Understanding it:** [glossary](docs/glossary.md) · [specs](docs/specs/) (start with [autonomous-orchestrator](docs/specs/autonomous-orchestrator.md)) · [ADRs](docs/adr/) · [research](docs/research/)
- **Contributing:** [`CONTRIBUTING.md`](CONTRIBUTING.md) (setup, tech stack, repo structure) · [`AGENTS.md`](AGENTS.md) (entry point for coding agents) · [changelog](CHANGELOG.md)

## License

[MIT](LICENSE)

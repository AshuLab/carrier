---
layout: home

hero:
  text: Your coding agents, on your own machines
  tagline: Chat with Claude Code, Codex and Antigravity in one Mac app, or mark an epic as ready on GitHub and let one agent build it and another review it.
  actions:
    - theme: brand
      text: Download for Mac
      link: https://github.com/AshuLab/carrier/releases/latest
    - theme: alt
      text: Get started
      link: /what-is-carrier

features:
  - title: Chat with your agents
    details: Claude Code, Codex and Antigravity in one app, with several accounts and local models. Each session works in your folder or in a worktree of its own.
    link: /mac/sessions/
    linkText: Sessions
  - title: Ship epics without supervision
    details: Mark a GitHub epic as ready. An author agent builds it, a reviewer with another identity reviews it, and you test the result.
    link: /fleet/start/what-is-fleet
    linkText: Fleet
  - title: Use your other machines
    details: Add another Mac or a Linux box over Tailscale or with a token, and see the sessions of every host in one sidebar.
    link: /server/
    linkText: Server and machines
  - title: Carrier on your iPhone and iPad
    details: Follow your sessions from the phone, answer a permission or a plan, and start new work, over Tailscale. It also fills the iPad and an open iPhone Duo. It is a client of your servers, never a server itself.
    link: /iphone/
    linkText: Carrier for iPhone and iPad
---

<script setup>
import { useData } from 'vitepress'
const { theme } = useData()
</script>

## Fleet, in four steps

1. **Mark it.** Add the label `solve:ready` to an epic in a repository Carrier watches.
2. **Build.** An author agent ships the epic in a worktree of its own.
3. **Review.** A reviewer with a different GitHub identity reviews the pull request, and the author fixes what it asks.
4. **Test.** The epic ends ready for test, or needing you. Carrier never merges: you test it and decide.

![A finished epic in Fleet: its stages, the agent output of each review round and the merged slices](/app-overview.png)

[How an epic goes](/fleet/how-it-works/how-an-epic-goes) · [Set up Fleet](/fleet/start/set-up)

## And the rest

- **[Files](/mac/files/).** A read-only explorer with each session's changes, and a quick open for any file.
- **[Terminal](/mac/terminal/).** Carrier's own terminal, with tabs, splits and groups, and a drawer under every session.
- **[Projects](/mac/projects/).** Clone, create and clean up your repositories, and their worktrees and branches.
- **[Dictation](/mac/dictation/in-carrier).** Speak instead of typing, in Carrier or in any app.
- **[Calls](/mac/calls/).** Ask aloud how your sessions are going, and answer them.
- **[Usage](/mac/usage/).** Live quotas and history per account.

## Install

```bash
brew install --cask ashulab/tap/carrier
```

Or download the `.dmg` of the [latest release](https://github.com/AshuLab/carrier/releases/latest), now **{{ theme.appVersion }}** ([what changed](https://github.com/AshuLab/carrier/blob/main/CHANGELOG.md)).
It needs a Mac on macOS 26 or later and at least one agent installed and logged in: `claude`, `codex` or `agy`.
More in [Install](/mac/get-started/install).

::: warning Early software
Carrier is 0.x and built for personal use. Agents run with your permissions and with no isolation. Read [Security](/server/reference/security) before pointing it at anything you care about.
:::

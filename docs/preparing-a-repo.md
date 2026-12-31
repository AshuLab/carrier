# Preparing a repo for Carrier

Carrier does not prepare epics, it runs them. A repo is ready for it when these hold.

## The repo uses Solve

By default Carrier runs the [Solve](https://github.com/AshuLab/skills) skills (`ship`, `code-review`, `code-post`, `code-resolve`) through the agents, so the repo needs Solve's setup (`solve:setup`): its labels and `docs/agents/solve.md`.
The skill of each stage is configurable in the `skills` block of `engine.json` ([configuration](configuration.md)); a repo that names its own needs those skills, not Solve's.
What a skill of your own has to leave for each stage, and how to install it, is in [writing a skill](writing-a-skill.md).
The sentences of the ship prompt about `solve.md` and the design artifacts on the remote are said only while the ship skill is Solve's `ship`.
Epics and tickets are GitHub issues created by Solve.
The skills have to be available to each agent CLI you use.
For Claude Code, install the Solve plugin:

```
/plugin marketplace add AshuLab/skills
/plugin install solve@ashulab
```

Codex installs it as in the [skills README](https://github.com/AshuLab/skills#install); Antigravity has its own requirement, below.

## The epic is ready

- Solve marks an epic `solve:ready` when its preparation is finished. You can also add the label by hand.
- The spec, ADRs and glossary of the epic must be **on the remote** before that, because Carrier cuts the epic's worktree from the remote branch, after a fetch in the project's folder, and a file that only exists in your working copy never reaches it. The right place is the **epic branch** (`feat/<feature>/epic`, where `<feature>` is the slug of the epic issue's title), as its first commit: `ship` reuses that branch if it exists. Until Solve has a step that does it ([AshuLab/skills#34](https://github.com/AshuLab/skills/issues/34)), do it by hand, or merge the docs into the base branch with a small PR.
- If the author cannot find what the epic refers to, it stops the epic with `needs-human` and says what is missing. It does not search your disk.
- Slices are real sub-issues of the epic with their dependencies (`--parent`, `--blocked-by`), as Solve creates them.

## The repo is a project

Carrier watches a repo only if it is a project of the app (an entry of `projects.json` whose `origin` is that repo): turn on the Carrier switch on its project's page, and a repo that is not a project is added as one first.
A repo of `engine.json` with no project is refused, and the message says to add it as a project.

## Several hosts on one repo

Several hosts can watch one repo: the first that takes an issue claims it on GitHub and the others leave it alone ([ADR 0127](adr/orchestration/0127-a-host-claims-an-issue-with-a-git-ref-and-keeps-it-to-the-end.md)).
Update every one of them: a host on an older version ignores the claims.
A `~/.carrier` copied to another machine is the same host to the claims, so delete `server.id` in the copy.
Never delete it on the machine that has epics running: it becomes another host, and cancels them ([troubleshooting](troubleshooting.md)).

## Where an epic's worktree lives

Carrier cuts each epic its own worktree from the project's folder, in `~/.carrier/engine/worktrees/epic-<n>/<repo>/` (under `CARRIER_HOME` when you set it), detached at the fetched default branch, and `ship` works in it.
Your own folder keeps its branch, its files and its index while an epic runs, and the engine removes the worktree when the epic ends, keeping what has work nowhere else.
If your folder has the epic's branch checked out, the epic stops with the reason in words: switch the folder to another branch and resume it.
The lane worktrees of a parallel batch go where the Worktrees line of the repo's `docs/agents/solve.md` says, and Carrier finds them with `git worktree list` of the project's folder.

## Identities

- The author and the reviewer are best on two different identities. Bots are the clean way: create a GitHub App per bot ([how](https://github.com/AshuLab/agent-forge/blob/main/docs/github-app.md)), install it on the owner of the repo, and register it with `agent-forge add`.
- The App must be installed on the account or org that owns the repo. Forge picks the installation from the owner of the repo it is run in; Carrier does that for you.
- Your own `gh` login can be either role, or both: if you cannot get a second identity (an organization whose owner will not install a bot), give the same one to both in `carrier init` (or `--author-profile gh --reviewer-profile gh`). The epic is then shared: what the roles publish is signed with the role, and both act with everything that login's token can do, the reviewer included. It needs `gh auth login`.

## Write access for claims

The identity Carrier writes with (`orchestratorProfile` in `engine.json`) needs write access to the repository's contents, because it claims each issue it takes with a git ref there.
For a bot that is the Contents permission of its GitHub App set to "Read and write", approved on the installation.
`carrier doctor` proves it by writing a test claim, `refs/carrier/claims/0`, and deleting it.

## Antigravity (`agy`) as a harness

Only if you use it as the author or the reviewer. It must be installed and logged in, and the Solve skills (`ship`, `code-review`, `code-post`) must be visible to it **globally**, not through a file inside your repo: a `~/.gemini/config/skills.json` with an entry whose `path` is the Solve plugin's `skills/` folder. That setup was only tested at project level (see [the spike](research/antigravity.md)); check it with a throwaway epic first.

## Safety net

The agents run on your machine with your permissions ([ADR 0004](adr/agents/0004-agents-run-on-host-with-terminal-preferences.md)). Turn on **branch protection** on the repos you point Carrier at: it never merges the final PR, but the agents can push branches.

## Check it

```bash
carrier doctor
```

It tells you if a tool is missing, if an identity cannot get a token for a repo, if the repo is not reachable, or if Carrier cannot write its claims there.

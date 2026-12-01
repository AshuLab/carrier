# An epic's worktree cut from the project's clone: what `ship` does there

Date: 2026-12-01, spike of #1656 for epic #1655 ("One clone per project, shared with the engine").
Environment: macOS, git 2.54.0 (Apple Git-157), Node 26.12.0, Claude Code 2.1.333, the `solve` plugin at the versions named below.
Every git experiment ran in a disposable repository inside `mktemp -d` with a local bare remote (no GitHub), deleted at the end.
The agent runs of section 1 used `claude -p` against the real skill text, with tools limited to reads, and created nothing.

Spec: [one-clone-per-project](../specs/one-clone-per-project.md), which links this note.
Decision: [0061](../adr/projects/0061-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md).
Earlier reading of the same skill: [shared-root](shared-root.md), written against `solve` 0.24.0.

## Short answer

1. **`ship` takes `<repo>` from the folder of the main clone, not from the directory it runs in.**
   When both are named after the repository, as the engine will make them, the lane path is the same either way: `<solve root>/worktrees/<repo>/<feature>--lane-<N>/`.
   `shared-root.md` and the ADR had it the other way round; the ADR's sentence is corrected in the same change as this note.
2. **The version of `solve` is decided per account, by Claude Code's plugin lookup for the account's `CLAUDE_CONFIG_DIR`.**
   On this machine three of the four accounts run 0.32.0 and one runs 0.31.0.
   0.32.0 never makes a worktree for an epic and drains in the directory it is given; 0.31.0 makes one when it is told to isolate the epic, which the engine's prompt does.
3. **A second epic of the same repository starts and runs while the first has no lane worktrees standing, and stops as soon as the first has any.**
   Today the engine starts two epics of one repository without any check of its own, and `cleanUp` would not remove the first epic's lanes under the new layout, so they would stop every later epic of that repository.

## 1. The path `ship` derives for its lane worktrees

The text, from `skills/ship/WORKTREES.md` of 0.32.0 (the `ship` that runs, see section 2):

> From **Worktrees** in `docs/agents/solve.md` - default `~/.solve/worktrees/<repo>/<feature>/`, `<repo>` being the repository directory's name. A lane is that path with `<feature>` replaced by `<feature>--lane-<N>`.

The skill gives no command for "the repository directory's name", so the agent reads it.
The setup is the one the spec asks for: a project's clone `projects/demo`, and an epic's worktree whose own folder is the repository's name and whose parent folder is the epic's, `engine/worktrees/epic-7/demo`, detached at the fetched default branch.
`ship` then cuts `feat/alpha/epic` inside it, as the skill says, and a parallel batch creates lane 1 with the command of *Creating a lane*.

Output of the derivation on the throwaway repository (`<root>` is the `mktemp -d`; `~/.solve` is stood in for by `<root>/solve`):

```
pwd:                                   <root>/engine/worktrees/epic-7/demo
basename of the directory:             demo
basename of rev-parse --show-toplevel: demo
basename of the parent directory:      epic-7   (the epic's folder, not the repository)
git-common-dir:                        <root>/projects/demo/.git

lane path (default Worktrees path, <repo>=demo): <root>/solve/worktrees/demo/alpha--lane-1

$ git worktree list   (from the clone, after `git worktree add --no-track -b feat/alpha/001-x <lane> origin/feat/alpha/epic`)
<root>/projects/demo                      4ae7ed2 [main]
<root>/engine/worktrees/epic-7/demo       4ae7ed2 [feat/alpha/epic]
<root>/engine/worktrees/epic-8/demo       4ae7ed2 (detached HEAD)
<root>/solve/worktrees/demo/alpha--lane-1 4ae7ed2 [feat/alpha/001-x]
```

The parent folder, the epic's, is never `<repo>`: `epic-7` does not appear in the path.
The lane is not beside the epic's worktree but under `<solve root>/worktrees/<repo>/`, where the repo's `solve.md` says.

**Which directory is `<repo>`, the worktree's or the clone's?**
With both named `demo` they cannot be told apart, so a second throwaway repository has a clone folder that is not the repository's name: clone `projects/acme-checkout`, epic worktree `engine/worktrees/epic-9/acme`.
A real agent (`claude -p --model sonnet`, 0.32.0's `WORKTREES.md` named in the prompt, working directory the epic's worktree, `<root>/solve/worktrees/<repo>/<feature>/` as the configured path) was asked for the lane path.
Run four times, it answered every time `<root>/solve/worktrees/acme-checkout/alpha--lane-1`, and said it took `acme-checkout` from the parent of `git rev-parse --git-common-dir` and not from its own directory, `acme`, "because that is a worktree folder and not the repository directory".
For `demo` it answered `<root>/solve/worktrees/demo/alpha--lane-1`.

So the answer to the spec's first question is no: `ship` does not take `<repo>` from the directory it runs in.
It takes it from the main clone's folder, which for a clone Carrier makes (`<projects folder>/<owner>/<repo>`) is the repository's name, and for a project added from any folder is that folder's name.
The engine cannot choose it, and the name of the epic's worktree directory does not change it.
This is the reading of one model on one skill text, run four times and the same each time; it is not a script that can be tested.

Consequences:

- The directory `<engine>/worktrees/epic-<n>/<repo>` stays named after the repository as the spec has it: it is harmless, it reads well in `git worktree list`, and where the clone's folder is also named after the repository the lane paths agree with it.
  It is not what puts the lanes in place.
- Two projects whose clone folders have the same name (`a/demo` and `b/demo` cloned by hand into `~/x/demo` and `~/y/demo`) share `worktrees/demo/` for their lanes, as `shared-root.md` §4 found; the feature token keeps two epics apart and only a repeated feature name collides.
- The engine does not know where the lanes are, so it has to find them by what git reports, not by a path it computes (section 3).

## 2. Which `solve` the engine runs a stage with

The engine starts a stage as `claude -p ...` with `CLAUDE_CONFIG_DIR` set to the `configDir` of the account the stage runs as (`src/harnesses/claude.ts`, from the provider of `providers.json`), and the prompt asks for `/ship` (`src/prompts/ship.ts`).
Which `solve` that is, is decided by Claude Code's plugin lookup for that config directory, the same lookup the engine's own skill check reads with `claude plugin list --json` (`src/harnesses/skills.ts`).
`plugin list` is not the decider: it prints every entry of `installed_plugins.json`, a user-scope one and a project-scope one, without saying which one loads.
The `init` event of `claude -p --output-format stream-json --verbose` names the one that loads, in the `plugins` of its first line, and it is the same from the engine's workspace and from `/tmp`.

Run on 2026-12-01 for each account of `providers.json` that uses Claude Code:

```
CLAUDE_CONFIG_DIR=~/.claude                   solve 0.32.0  (~/.claude/plugins/cache/ashulab/solve/0.32.0)   plugin list also shows a project-scope 0.31.0
CLAUDE_CONFIG_DIR=~/.claude-ashu-lab          solve 0.32.0  (its plugins folder is a symlink to ~/.claude/plugins; same two entries)
CLAUDE_CONFIG_DIR=~/.claude-ashu-lab-lu       solve 0.32.0
CLAUDE_CONFIG_DIR=~/.claude-ashu-lab-agent    solve 0.31.0
```

The author's default account, `claude-teams`, is `~/.claude-ashu-lab`, so 0.32.0; its failover goes to `claude` (0.32.0) and then to `agent` (0.31.0).
The engine can therefore run the same epic's `ship` with 0.32.0 and, after a failover, with 0.31.0.
These are the versions of this machine on this day; the lookup, not the number, is what the engine depends on.

**Does that `ship` make a worktree for an epic?**

0.32.0 does not.
`skills/ship/SKILL.md`, *Pick the tree*:

> **An epic always drains in the shared tree** - there is no per-epic worktree, and no setting that makes one (an older `solve.md` may still carry a Worktrees `off`/`on` line: ignore it). The only worktrees `ship` creates are the **lane worktrees** of a parallel batch.

"The shared tree" is the directory `ship` is given.
So with 0.32.0 `prepareAuthor` has to make the worktree, and the engine's present prompt sentence "tell it to worktree this epic, whatever mode the repo's solve.md has" asks for something 0.32.0 does not have; it is ignored.

0.31.0 does, when told to.
`skills/ship/SKILL.md` of 0.31.0, *Pick the tree*:

> *Off* or absent -> the shared tree - **unless this run was told to isolate this epic** (the invoker asked up front, or the pre-flight halt was answered `worktree`). That request is honoured in any mode: [WORKTREES.md](./WORKTREES.md) at the configured path (none configured -> `~/.solve/worktrees/<repo>/<feature>/`) - reuse the epic's worktree if already there, otherwise create it.

The engine's prompt tells it exactly that, so a 0.31.0 `ship` would make a second worktree at `~/.solve/worktrees/<repo>/<feature>/` instead of draining in the one the engine cut, because its "reuse if already there" compares against the derived path.
Without the request, 0.31.0's "Off or absent -> the shared tree" drains in the directory it is given, as 0.32.0 does (a repository whose `solve.md` has Worktrees **off**, as this one does, or none).
This was read, not run: no epic was drained.

So the answer to the spec's third question is that the engine runs both, by account, and that `prepareAuthor` makes the worktree.
The prompt must stop asking for one, so that both versions drain in the engine's.

A second effect of 0.32.0 on today's code: with the engine's own clone given to `ship`, the epic branch is checked out in the clone itself, and `GitWorkspaces.linkedWorktrees` skips the first block of `git worktree list` (the clone), so `findWorktree` answers none and the epic stops with "could not find the worktree for branch".
A worktree cut by the engine is a linked one, so it is found; nothing else needs to change there.

## 3. A second epic of the repository starts while the first has lanes standing

**Does the engine run two epics of one repository at once?**
Yes.
`reserve` (`src/orchestration/reserve.ts`) only counts the running epics against `limits.maxConcurrentEpics` (3 by default, 2 in this machine's `engine.json`); nothing looks at the repository.
Today both would be given the engine's one clone.

**What `ship` checks.**
`skills/ship/SKILL.md` of 0.32.0, *Pick the tree*:

> *Something else in flight* is three checks, any one enough:
> - `git worktree list` shows another epic's lane worktrees (`<feature>--lane-<N>` for a `<feature>` that isn't yours), or a worktree other than this epic's own lanes that has **this epic's branch** checked out - one an older `ship` left behind, which would refuse the switch to the epic branch. A worktree for anything else - a hotfix, a review - is not a signal;
> - the current branch carries another epic's `<feature>`;
> - `git status` is dirty [...]
>
> **Any one of the three stops the whole run**, not just this step: two epics can't drain in one clone. [...] Then say what clears it: a dirty tree, once whoever owns it commits or drops it; another epic's lanes or branch, once that epic is landed - its lanes stay until `land` removes them - or drain this one in another clone [...]

The check is the agent's own reading of `git worktree list`, so it was applied by hand to the throwaway repository: epic 7 has `feat/alpha/epic` in `engine/worktrees/epic-7/demo` and lane 1 standing, and epic 8 starts in `engine/worktrees/epic-8/demo`.

```
check 1: another epic's lane worktrees (<feature>--lane-<N>, <feature> not beta), or a worktree that is not ours holding this epic's branch
  signal: <root>/solve/worktrees/demo/alpha--lane-1 is a lane of 'alpha'
check 2: current branch carries another epic's feature: 0 (detached, no branch yet)
check 3: git status dirty: 0 entries
```

The same check with epic 7's worktree standing and no lane (a single-slice drain, or before the first parallel batch):

```
lane worktrees of another epic: 0
```

Epic 8's worktree does not trigger the check by being a worktree of the same repository; only a lane, or a worktree holding epic 8's own branch, does.
So two epics of one repository run side by side until one of them makes lanes, and from then on a second one that starts stops with `ship`'s report, and the engine stops it for a person.
The stop itself, `ship` ending with a report, was not run: it needs a real epic on GitHub.
0.31.0's first check reads "`git worktree list` shows another epic's worktree", which would count the engine's own `epic-<n>` worktree of another epic; that was read and not tried.

**Who removes the first epic's lanes.**
`ship` never removes them (`WORKTREES.md`, *Cleanup*: "`land` actually removes them"), and the engine's `cleanUp` removes "the author's worktree of `branch` and Solve's `<that path>--lane-N` worktrees beside it" by `path.startsWith('<author path>--lane-')`.
With the epic's worktree at `<engine>/worktrees/epic-7/demo` and its lanes under `<solve root>/worktrees/demo/`, nothing matches:

```
author path:                  <root>/engine/worktrees/epic-7/demo
cleanUp matches path.startsWith('<author path>--lane-'):
  no  <root>/projects/demo
  no  <root>/engine/worktrees/epic-7/demo
  no  <root>/engine/worktrees/epic-8/demo
  no  <root>/solve/worktrees/demo/alpha--lane-1
```

When the epic ends, its lanes would stay, show on the project's page as worktrees of the clone, and stop every later epic of that repository.
`cleanUp` has to find the lanes by what git reports: the worktrees of the clone whose folder is `<feature>--lane-<N>`, with `<feature>` taken from the epic branch (`<prefix>/<feature>/epic`), and keep the rule that a lane with work nowhere else stays.

## What was not observed

- A real `ship` draining an epic in a worktree, and the stop of a second epic, which need an epic on GitHub; they are read from the skill's text and applied by hand to `git worktree list`.
- 0.31.0's behaviour when told to isolate an epic from a directory that is already a worktree.
- Codex and Antigravity: they run `ship` from their own plugin folders and were not looked at.

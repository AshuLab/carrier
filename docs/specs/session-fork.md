# A session can be forked from the end of a turn

Status: spec

## Problem

A person holding a session with an agent sometimes wants to go on from an earlier point without losing the session as it is: to try another way from the same place, or to start a second task with the context a long session built.
Today the only options are to start a new session and explain everything again, or to keep going in the same one and lose the other path.

What they expect from the new session is the conversation up to that point and the files as they were then, in a worktree of their own, so that the two sessions cannot overwrite each other.
Carrier has neither half: it stores no id of the provider's turns and nothing about what a folder held when a turn ended.
The specs of the sessions and of the sessions service left forks and checkpoints out of scope; this spec takes them in, on the terms below.

## Solution

A fork ([glossary](../glossary/sessions.md): Fork) is a session of its own, cut from the end of a turn of another.
It is listed, sent to, archived and deleted like any session, titled `Fork: <title of the source>` (kept as a title the person gave, so the title generator does not rewrite it), and keeps a pointer to its source and to the turn it was cut at.
It does not reuse `parentSessionId`: that means a child of a delegation and brings refusals a fork must not have.
The app shows the pointer as a first line of the conversation, a notice that names the source and the turn.

**Where it can be cut.**
Only at the end of a turn that finished `ok` and has what the fork needs (the provider's id of the turn and, in a repository, a snapshot), which is the last assistant message of that turn in the transcript, and only while the source is idle.
A snapshot of the middle of a turn does not exist and both providers fork by turn.
A child session, a session that is preparing and one switching agent are not forked.
A scratch session is not forked either: its folder goes with it and is never given to a second session ([0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)).
A session made before this ships has no ids and no snapshots, so it has no Fork button at its past turns.

**The conversation** forks natively at the turn, with the agent and conversation that ran that turn (`chat_turns` already keeps `harness`, `agent` and `nativeId` per turn, so a switch of agent after it changes nothing).
Claude goes through `query({ resume, forkSession: true, resumeSessionAt, env, cwd })`, not the standalone `forkSession()`, which reads the host's `CLAUDE_CONFIG_DIR` and not the account's; the new conversation's id is taken from `system/init` as the adapter does.
Codex goes through `thread/fork` with `lastTurnId` and the new `cwd`, with `developerInstructions` and the MCP config passed again, and needs no `thread/resume`.
What each provider answers and how a fork behaves from another folder is in the [spike](../research/session-fork-spike.md).
When the native fork fails (a transcript or thread that is gone, a turn the provider does not know) the fork goes on by the handoff of the agent switch ([0032](../adr/sessions/0032-a-session-changes-agent-by-starting-a-new-conversation-and-the-new-agent-reads-the-old-one-through-the-chat-mcp.md)) and the new session says so in a notice.

**The files** come from a turn snapshot ([0082](../adr/sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md)).
When an `ok` turn ends in a git repository, the host commits the folder's state from an index file of the session's own into `refs/carrier/snapshots/<session>/<turn>`, parented on the `HEAD` of that moment; an untracked file over 10 MB is left out and the person is told.
The fork's worktree is a new `carrier/<name>` branch from that `HEAD`, with the snapshot restored on top as uncommitted changes, so it looks like the source did then (what was staged there is not staged here; empty folders do not exist in git).
It is cut from the repository of the source's folder, whether the source ran in a worktree or in the person's own checkout, and it is a session worktree like any other: it dies with its session ([0014](../adr/projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)) and the project's `newWorktree` actions run on it.
In a folder that is not a repository, or a repository with no commit, there is no snapshot: the fork has the conversation alone, runs in the same folder and says so.
The snapshot refs go with the session when it is deleted.

**The app** shows a Fork button in the footer of the last assistant message of each forkable turn, and nowhere else.
It opens the new session, which is `preparing` while its worktree and conversation are made, with the steps and the retry of any preparation.

## Scope

1. When a turn ends `ok` in a git repository, the host takes a turn snapshot and stores, beside the turn, the provider's id of it and the snapshot's ref.
   A failure of either is logged and leaves that turn without Fork; it never fails the turn.
2. A person sees Fork on the last assistant message of each forkable turn of an idle session, and does not see it on any other message, on a turn of a session made before this, or on a session that is not idle, is a child, is preparing or is switching agent.
3. Fork in a git repository makes a new session in a new session worktree whose files, branch point and uncommitted changes are those of the source at the end of that turn, with the conversation up to that turn, and opens it.
   The source is not changed.
4. Fork in a folder that is not a repository makes a session in the same folder with the conversation alone and says that the files are not rewound.
5. When the provider cannot fork natively, the fork goes on by handoff and says so; the files are the same either way.
6. The fork is a session of its own: titled `Fork: <title>`, in the list, sent to, archived and deleted without touching its source, and still working after its source is deleted.
7. A fork of a fork works the same way, since the fork takes snapshots of its own.
8. Deleting a session deletes its snapshot refs; archiving keeps them.
9. An untracked file over 10 MB is left out of a snapshot and the person is told which.

## Decisions

**Seams.**
Each story is tested through the seam the repo already has for it, the broadest one that isolates it.

- Stories 1, 2, 3, 4, 5, 6, 7 and 8: `createSessions` with `FakeChatRunner`, `FakeGit` and `FakeClock` in `src/sessions/sessions.test.ts`, which already drives open, switch and delete through the real request handlers.
  `FakeChatRunner` and `FakeConversation` learn the fork: a runner that forks, one that refuses, one that records what it was asked.
- The snapshot and the restore (1, 3, 8, 9) are git behavior, so they are also tested with real repositories in temporary folders in `src/sessions/git.integration.test.ts` (`CARRIER_IT_GIT=1`): the real index and tree untouched, ignored files absent, a restored worktree with the same `git status --porcelain -uall` as the source over modes, a deletion, a binary, a symlink and a name with spaces, the 10 MB cap, a repository with no commit, and `git gc` keeping a referenced snapshot.
- What each adapter sends and reads (1, 3, 5): `src/sessions/claude.test.ts` and `src/sessions/codex.test.ts` with their fake streams (the id of the last assistant message, the turn id, the options of the fork, the refusal on the providers' own errors); one run each in `claude.integration.test.ts` and `codex.integration.test.ts`, with the real CLIs and no network beyond them, forks a two-turn conversation and asks what the first said.
- The wire (2): the request schema in `src/sessions/server.test.ts`, as for any request ([checklist](../../src/control/AGENTS.md#adding-a-request-to-a-socket)), and a fixture in `macos/Tests/Fixtures` read by `CarrierCoreTests` for the Swift decoding.
- The button, the notice and the opening of the new session (2, 3, 4, 6): the macOS procedure ([`macos-ui-change`](../../macos/AGENTS.md)): fixtures, a smoke check of each state (forkable, not forkable, preparing fork, fork without files) and the doc update.

**Wire.**
A request `fork { sessionId, eventId }`, a strict schema like the others, where `eventId` is the stored `turn_end` event the person forked at; it answers with the new session, which is `preparing`.
The `events` answer marks a `turn_end` as `forkable` when its turn has what the fork needs, which is what the app draws the button from.
A `turn_end` whose snapshot is still being taken is left out of the answer, with what follows it, until the snapshot ends, since a client reads each event once.

**Storage.**
`chat_turns` gains `endEventId`, `providerTurnId` and `snapshot` (the ref, null when none), and `sessions` gains `forkedFromSessionId` and `forkedAtEventId`, by a migration (`pnpm db:generate`).
A fork's own refs are named by its own id.
`chat_turns` also keeps `leftOut`, the files the snapshot left out, so the fork says which, and `noCommit`, which marks a turn of a repository with no commit forkable as one outside a repository is.
The messages of the source up to the turn are copied to the fork as events of kind `inherited`, which `events` never answers: a handoff, a switch of agent, the sessions MCP and a fork of the fork read them, also after the source is deleted.
`sessions.forkPending` holds the conversation and turn to fork while the fork has no conversation of its own: Claude writes nothing until the first message, so each open forks again until then.

**The request** is refused with a code (`session.fork.*`, and the codes any request has) for an unknown session or turn, a turn that is not forkable, a source that is not idle, is preparing or is switching agent, a child and an agent that is not configured any more.
The source cannot be deleted while a fork of it is preparing or has a failed preparation, since a Try again reads its snapshot.
A row of `list` and a summary carry `forkedFrom: { id, title }`, with the source's title as it is now and null once it is deleted.

**Runner port.**
`ChatRunner.open` gains `fork?: { nativeId; turnId }`, taken instead of `resume`, and the conversation's `nativeId` is the new one.
An adapter refuses a failed fork with a `ChatRefused` of its own code (ADR 0055) so the host can tell it from a failed start; the host falls back to handoff only on that code.

**Preparation.**
A fork is made through the steps of `openPlan` (ADR 0018): `worktree` (cut from a sha instead of a branch), `restore` (the snapshot, and the notice if a file was left out), the project's `newWorktree` actions, `agent`.
A step that fails stops it with its reason and Try again repeats it, as for any preparation.
The title is written when the session is made.

**Snapshot.**
An index file of the session's own in the repository's git dir, brought back to `HEAD` with `read-tree --reset` before each snapshot (it keeps what git knows of unchanged files, and drops what an earlier one added that is ignored or too big by now); one snapshot at a time per session; `git add -A` over it, `write-tree`, `commit-tree -p HEAD`, `update-ref`.
A repository with no commit, a folder that is not a repository and a failure take no snapshot.
Restoring is `git restore --source=<snapshot> --staged --worktree :/` followed by `git reset -q`, which the spike found to match the source's status in every case tried; `git diff | git apply` and `git checkout <snapshot> -- .` did not.
Cost, measured on the two largest repositories of this machine: 0.05 to 0.08 s with the index kept.

**What is decided elsewhere.**
The snapshot, the fork's cut at the end of a turn only and while the source is idle, and the fallback to handoff: [0082](../adr/sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md).
Not verified by the spike and checked in the slice that builds each part: a Claude turn with tools or subagents and a fork after a compaction; the MCP and `developerInstructions` of a Codex fork; repositories of more than 100,000 files, submodules, LFS and autocrlf filters.

## Out of scope

Going back in place (a rewind of the source session or of its files).
Forking a session that existed before this ships at its past turns.
Forking from the middle of a turn or while the source works.
Choosing another agent for the fork (the agent switch already does that on the result).
Carrying ignored files into the worktree: the project's `newWorktree` actions do what they do for any new worktree.
Keeping what was staged.
Deleting a fork's Codex thread when its session is deleted: Carrier calls neither `thread/delete` nor `thread/archive` for any session today, and a Codex thread cannot be deleted while a fork references it, which is for the change that starts deleting them.
Anything outside the sessions service and the macOS app.

# 0082 - A fork starts from the end of a turn and brings the files of that turn from a snapshot kept in git

- Status: proposed
- Date: 2026-12-08

## Context

A person wants to continue a session from an earlier point and keep the original: to try another way, or to start a second task with the context a long session built.
What they expect of the new session is the conversation up to that point and the files as they were then, in a worktree of their own, so that the two do not step on each other.

Carrier keeps neither half.
A chat event has no id of the provider's, and nothing records what the folder held when a turn ended.
Both providers can fork a conversation natively at a turn (Claude's `forkSession` with `upToMessageId`, Codex's `thread/fork` with `lastTurnId`), but neither gives back the files: Claude's own file checkpointing covers only what its Write and Edit tools wrote, and the documentation says so of a `sed -i` or another Bash command, and Codex has no equivalent.
The specs of the sessions and of the sessions service left forks and checkpoints out of scope, so nothing here is reversed.

## Decision

A fork starts only from the end of a turn that finished `ok`, and only while the source session is idle.

The conversation is forked natively at that turn, so the sessions service keeps the provider's own id of each turn's last message beside the stored events.
When the native fork fails (the provider's transcript is gone, the thread is not found), the fork goes on by the handoff of [0032](0032-a-session-changes-agent-by-starting-a-new-conversation-and-the-new-agent-reads-the-old-one-through-the-chat-mcp.md) and the new session says so in a notice.

The files come from a turn snapshot, which the host takes when a turn ends in a git repository: a commit made from an index file of the session's own (`GIT_INDEX_FILE`, kept between turns; the person's own index is never touched), parented on the commit `HEAD` pointed at, kept under a hidden ref of that repository, one per turn.
An untracked file over 10 MB is left out of it and the person is told.
The fork's worktree is a new branch `carrier/<name>` cut from that `HEAD` with the snapshot's changes applied on top as uncommitted ones (`git restore --source=<snapshot> --staged --worktree :/` and `git reset`), so it reads as the source did at that moment, except that what was staged there is not staged here.
The snapshot refs are deleted with the session.

In a folder that is not a repository there is no snapshot: the fork has the conversation alone and runs in the same folder, and says so.

A fork is a session of its own with a pointer to its source and the turn it was cut at.
It does not use `parentSessionId`, which means a child of a delegation ([0033](0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)) and carries refusals a fork must not have.

## Alternatives considered

Conversation only, with no files.
It needs no snapshot and is the cheapest, but the person asked for the files as they were, and a fork whose worktree shows the present state of the work under a past conversation is a trap.

Claude's own file checkpointing.
It is Claude's alone and, as documented, blind to what a shell command changed; two providers would behave two ways.

The source's worktree shared by the fork.
Two sessions edit one folder and overwrite each other.

A commit of everything on the fork's branch.
It puts into the history a commit nobody made; applying the changes as uncommitted ones keeps it the same as the source.

Forking from any message, or while the source works.
A snapshot of the middle of a turn does not exist, and a native fork of a conversation in the middle of a turn is not safe on both providers.
Either can be added later.

## Consequences

Every `ok` turn in a repository costs a snapshot at its end: 0.05 to 0.08 s with the index kept, in the two largest repositories of the machine (2,700 and 2,900 tracked files; [spike](../../research/session-fork-spike.md)).
Repositories of more than 100,000 files were not measured.
A snapshot of a changed large untracked file adds that file's size each turn, which the 10 MB cap bounds.

A session that existed before this decision has no snapshots and no provider ids, so it cannot be forked at its past turns; only the sessions made after it can.

Ignored files (dependencies, `.env`) are not in a snapshot.
The fork's worktree gets them as any new worktree does, from the project's `newWorktree` actions.

A hidden ref keeps its objects alive, so a snapshot lasts as long as its session; deleting the session is what frees them.

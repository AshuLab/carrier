# Spike: what a session fork needs from Claude, Codex and git

Answers the open questions of [the fork brief](../specs/session-fork.md) and [ADR 0082](../adr/sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md).
All three held: the host can keep one provider id per turn, both providers fork natively at it and resume from another folder, and a git snapshot costs well under a second.
Run on 2026-12-08 with the Claude Agent SDK 0.3.326 (the repository pins 0.3.337, not re-read), the `claude` CLI 2.1.339, `codex app-server` 0.174.0 (the adapter names 0.169.0 in `CODEX_APP_SERVER_VERSION`, `src/sessions/codex.ts:14`) and the `git` of the machine.
Every run used a temporary folder and was cleaned up.

## Claude

The id to keep per turn is the `uuid` of the last `assistant` message of the turn that is not a subagent's, with its `session_id`.
`forkSession(sessionId, { upToMessageId, dir, title })` and the query options `resume` + `forkSession: true` + `resumeSessionAt` both cut at that message, inclusive (`sdk.d.ts` 880-925, 2263-2273; `resumeSessionAt` is "typically `SDKAssistantMessage.uuid`").
The uuid in the stream is the one in the transcript jsonl and in `getSessionMessages`; the `result` message's uuid is not in the transcript and does not work.

A fork gets new ids: its messages are renumbered (the assistant uuid `895bb688…` became `2608154a…`), each copied line records `forkedFrom: { sessionId, messageUuid }`, and it does not inherit the undo or file history (`sdk.d.ts:889`).

Where it runs.
The fork's transcript is written in the project folder of the source's cwd, whatever the cwd it is later opened from.
`query({ cwd: <other folder>, resume: forkId })` worked from a different folder and the fork answered with turn 1 present and turn 2 absent; the transcript kept growing in the source's project folder.
The docs say a session can be resumed from any working directory on the same machine ([Claude Code docs, sessions](https://code.claude.com/docs/en/agent-sdk/sessions)).
For Carrier's fork, which runs in a new worktree, that is what is needed.

A trap for the adapter: the standalone `forkSession()` reads `CLAUDE_CONFIG_DIR` from the host's own `process.env` and takes no `env`, while Carrier gives each conversation its config folder through `query({ env })` (`claude.test.ts:506`).
With several accounts in one host a standalone call would read the wrong folder (it throws `Session … not found`).
The one-step `query({ resume, forkSession: true, resumeSessionAt, env, cwd })` takes `env` and was verified; the new id arrives in `system/init`, where the adapter already reads `session_id` (`claude.ts:345`).

Failures to fall back on.
`query({ resume: <unknown> })` throws `Claude Code returned an error result: No conversation found with session ID: <id>`, which `claude.ts:85` already matches.
`forkSession` of an unknown id throws `Session <id> not found` (with `dir`: `… in project directory for <dir>`), and an unknown `upToMessageId` throws `Message <uuid> not found in session <id>`; the error class is minified, so these are matched by text.

Cases where the last assistant message is not the end of the chain: a session ended by `outputFormat: json_schema` or the `claude/endTurn` MCP tool, and an interrupted turn with finished tools (`sdk.d.ts` 2285-2320).
The fork is offered only for an `ok` turn, which leaves the first out of the way; the second is by the same rule.

File checkpointing does not replace the snapshot.
The documentation says `rewindFiles()` does not undo what `sed -i` or another Bash command did to a file unless Write or Edit had touched it in the main conversation, and it does not cover a subagent's edits ([file checkpointing](https://code.claude.com/docs/en/agent-sdk/file-checkpointing)); it also asks for `extraArgs { 'replay-user-messages': null }` to see user uuids.
Not run, the docs are plain.

Not verified by the spike, checked when the fork was built (SDK 0.3.337, CLI 2.1.339):

- The one-step `query` writes nothing until the fork's first message, and `system/init` does not arrive before it, so a fork closed unsent has nothing to resume.
- Its transcript differs from `forkSession()`'s: the copied lines keep their `uuid`, `message.id`, `requestId` and timestamp, carry no `forkedFrom`, and are written in the project folder of the new cwd.
- A fork after a turn with tools and a subagent works, and so does one at a turn that follows a compaction.
- A turn from before a compaction is refused with `No message found with message.uuid of: <uuid>`, which the handoff covers.

## Codex

The turn id is `params.turn.id` of `turn/started` and of `turn/completed`, and `result.turn.id` of `turn/start`; the three were equal (a UUIDv7).
The adapter already holds it as `turnId` (`codex.ts:405`).

`thread/fork { threadId, lastTurnId, cwd, … }` returns `ThreadForkResponse` with the new thread in `thread.id` and `thread.forkedFromId`; `thread.turns` holds the turns through `lastTurnId`, inclusive, with the source's own turn ids.
A non-last turn works (forking through turn 1 of 2 left only turn 1), a different `cwd` works, and no `thread/resume` is needed: a `turn/start` on the fork answered at once.
`approvalPolicy`, `sandbox` and the model were inherited when not passed.
`developerInstructions` and the MCP `config` were not seen on the fork, and the schema takes both, so the adapter passes them again as `thread/start` does, above all the MCP, whose token is the new session's own.
Not verified.

Errors, both `-32600`: `turn not found: <id>` and `lastTurnId '<id>' identifies an in-progress turn`.
The fork asked what the first message was and whether turn 2 existed answered correctly.
`thread/rollback` does not exist in 0.174.0; the nearest is `thread/revert { threadId, beforeTurnId }`, which rewrites the same thread and, in its own words, does not revert files.

A fork is a persistent thread: it is in the person's `thread/list` under its new cwd unless `ephemeral: true` (that a forked ephemeral is then unlisted was not tried), and `thread/list` shows `forkedFromId` as null for it even though the fork reply has it.
`thread/archive` and `thread/delete` exist, and a source thread cannot be deleted while a fork references it (`cannot delete thread <id>: forked history still references it`).
Carrier calls none of them today (`grep` finds no `thread/delete` or `thread/archive` in `src`), so Codex threads of deleted sessions already stay in the person's Codex and the fork does not change that.

Not verified by the spike, checked when the fork was built (`codex app-server` 0.174.0):

- `developerInstructions` on `thread/fork` is accepted and the model does not see it on the fork's turn; the source's own instructions come with the history.
  Carrier forks with none of its own.
- The MCP `config` on `thread/fork` is used: the fork called the chat MCP with its own token, the source's revoked.
- A fork is on disk when `thread/fork` answers: closed with no turn sent, another process resumes it by its id.
- A thread that is gone is `-32600` too (`no rollout found for thread id <id>`).
- The history of a new thread is `paginated`: its fork's rollout points at the source (`history_base`) and repeats no turn.
  The fork of a `legacy` thread copies the source's turns with their `token_count` entries, under new timestamps and the source's turn ids, and the source's `session_meta` after its own.
- Right after the reply, `thread/tokenUsage/updated` repeats the usage of the turn forked at, before any turn of the fork.

## Git snapshot

The recipe works and is cheap.
In a repository folder, with an index file of its own per session (`GIT_INDEX_FILE=<git-dir>/carrier-idx-<session>`, `git read-tree HEAD` only when it does not exist yet): `git add -A`, `git write-tree`, `git commit-tree <tree> -p HEAD`, `git update-ref refs/carrier/snapshots/<session>/<turn>`.
The person's own index and tree were untouched (same mtime and sha of `.git/index`, `git diff --cached` empty); ignored files (`node_modules`, `dist`, `.DS_Store`) are not in it; `git gc --prune=now --aggressive` keeps a commit that has a ref and `fsck` is clean; two sessions' refs in parallel did not collide; `git worktree add` works with the refs present, which are shared by every worktree.

Time, median of 5, in `carrier` (2,667 tracked files, 782 MB of ignored `node_modules`) and `encaja` (2,870 tracked, 2.3 GB ignored), the largest real repositories found; 20 modified, 5 untracked and 1 deleted file when dirty:

| Case | carrier | encaja |
|---|---|---|
| clean, index rebuilt each time | 0.32 s | 0.25 s |
| clean, index kept per session | 0.058 s | 0.078 s |
| dirty, rebuilt | 0.22 s | 0.21 s |
| dirty, kept | 0.051 s | 0.070 s |
| first build of the kept index | ~0.26 s | ~0.26 s |
| `git status`, for reference | 0.023 s | 0.065 s |

A kept index is 4 to 6 times faster and `add -A` syncs the whole tree, so a `HEAD` that moved between turns breaks nothing.
The first dirty snapshot of `carrier` added 33 loose objects and about 340 KiB; a repeated one with no change adds none.
An untracked 50 MB random file took 1.16 s the first time and added 51 MiB, then 0.05 s with a kept index, and each change to it adds another 50 MB.
A cap of 10 MB on untracked files (listed with `git ls-files -o --exclude-standard -z`, left out with `:(exclude,literal)<path>`) costs about 20 ms and was checked to leave the file out; the 10 MB is a guess, not measured use.

Restoring in a new worktree cut from the snapshot's `HEAD`: `git restore --source=<snapshot> --staged --worktree :/` then `git reset -q` gave the same `git status --porcelain -uall` as the source over modes (±x), a changed binary, a deletion, a rename, working and dangling symlinks, a new binary, names with spaces and Unicode, in 0.18 s with a 50 MB file.
`git diff --binary HEAD <snapshot> | git apply` also matched but took 1.5 s and fails on a snapshot with no changes (`No valid patches`); `git checkout <snapshot> -- .` does not delete the removed files.
What is not reproduced: which changes were staged (an `M ` in the source is ` M` in the fork; keeping the real index's tree with `git write-tree`, which only reads, would allow it, not tried), empty folders (git has none) and renames (they come out as a deletion and an untracked file, as in the source).

Not verified: two snapshots at once on one kept index (git's lock should refuse the second; one index per session and one snapshot at a time per session avoid it), submodules, LFS, autocrlf filters, a linked worktree as the source (`git rev-parse --git-dir` gives `.git/worktrees/<name>`, where the index belongs) and repositories of more than 100,000 files.

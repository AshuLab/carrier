# Codex subagents and background terminals

How `codex app-server` 0.175.0 reports a subagent and a command that outlives its turn, as the chat host's Codex adapter (`src/chat/codex.ts`) reads them. Two sources: the schema `codex app-server generate-json-schema --experimental`, and a real run through the adapter with the raw lines kept. T3 Code's adapter (`apps/server/src/orchestration-v2/Adapters/CodexAdapterV2.ts`, pingdotgg/t3code) was the reference for what to look for.

## The handshake

`initialize` has to carry `capabilities: { experimentalApi: true }`: the stable schema has no `thread/backgroundTerminals/*`; the experimental one has `list`, `terminate` and `clean`.

## Subagents

- A subagent is a thread of its own. Its notifications come down the same pipe as the main thread's, with its own `threadId` and `turnId`; no `thread/started` is sent for it in 0.175.0.
- A spawn is **not** a `collabAgentToolCall` in 0.175.0. It is a `subAgentActivity` item, `{ id: <the call>, kind: started, agentThreadId, agentPath: "/root/<task_name>", model, reasoningEffort }`, sent as `item/started` and again as `item/completed`. The same item with `kind: completed` and id `subagent-completed-<turn id>` comes when the child's turn ends. What the child was asked is not in the item: the adapter titles it with the last part of `agentPath`.
- `collabAgentToolCall` is still in the schema (`spawnAgent`, `sendInput`, `resumeAgent`, `wait`, `closeAgent`, `sendMessage`, `followupTask`, `interruptAgent`, `listAgents`, with `receiverThreadIds` and `agentsStates` of `pendingInit | running | interrupted | completed | errored | shutdown | notFound`). In the run only `wait` came that way. The adapter reads it too, for servers that spawn through it.
- The child's own turn runs after the parent's has ended when the parent did not wait: its items keep coming, and `turn/completed` of the child's thread is its end. Codex did not open a turn of the parent when the child ended.
- `turn/interrupt` of the child's thread and turn ends it (`turn/completed` with `interrupted`).

## Background terminals

- A command that Codex starts with a process id is a `commandExecution` item with `processId` and `source: unifiedExecStartup`. A command that outlives the turn stays `inProgress` with no `item/completed` until the process ends.
- No notification says that the set of terminals changed. `thread/backgroundTerminals/list { threadId, cursor?, limit? }` answers `{ data: [{ itemId, processId, command, cwd, osPid?, cpuPercent?, rssKb? }], nextCursor }`. The adapter asks it once a turn has ended with a command still open, and when a subagent's turn ends.
- `thread/backgroundTerminals/terminate { threadId, processId }` answers `{ terminated }`. After a `terminate` Codex's `item/completed` of the command comes as failed; the adapter has already written the record as stopped.
- `thread/closed { threadId }`: unloading a thread kills its terminals with no `item/completed`.

## What the adapter makes of it

| Codex | Chat event |
|---|---|
| `subAgentActivity started` | `tool_start` and `tool_end` of `Agent`, `task started`, `background` |
| items of the child's thread | the same events as the main thread's, with `parentCallId` of the spawn call; a tool of the child is a `task progress` |
| `turn/completed` of the child (or `agentsStates`, `subAgentActivity completed`) | `task completed`, `failed` or `stopped`; the summary is what the child last said |
| a command open at the end of a turn, still named by `list` | `background` with `agentWork: false` (and `parentTaskId` of the subagent that ran it) |
| `item/completed` of that command | `process`, then `background` |
| a command `list` no longer names, `thread/closed` | `process` as `stopped` |
| `stopTask(thread id)` / `stopTask(process id)` | `turn/interrupt` / `thread/backgroundTerminals/terminate` |

## Not settled

- The subagent's brief is not in any item the adapter reads, so the Subagent view has none for Codex. `thread/read` of the child may give its first message.
- Which Codex version first took `experimentalApi` and each of these requests. The adapter is pinned to 0.175.0, the one the run used.
- `thread/status/changed` (`notLoaded | idle | systemError | active`) is sent and not used.

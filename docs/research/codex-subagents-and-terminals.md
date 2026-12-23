# Codex subagents, background terminals and the rest of a turn's items

How `codex app-server` 0.175.0 reports a subagent and a command that outlives its turn, as the chat host's Codex adapter (`src/chat/codex.ts`) reads them. Two sources: the schema `codex app-server generate-json-schema --experimental`, and a real run through the adapter with the raw lines kept. T3 Code's adapter (`apps/server/src/orchestration-v2/Adapters/CodexAdapterV2.ts`, pingdotgg/t3code) was the reference for what to look for.

## The handshake

`initialize` has to carry `capabilities: { experimentalApi: true }`: the stable schema has no `thread/backgroundTerminals/*`; the experimental one has `list`, `terminate` and `clean`.

## Subagents

- A subagent is a thread of its own. Its notifications come down the same pipe as the main thread's, with its own `threadId` and `turnId`; no `thread/started` is sent for it in 0.175.0.
- A spawn is **not** a `collabAgentToolCall` in 0.175.0. It is a `subAgentActivity` item, `{ id: <the call>, kind: started, agentThreadId, agentPath: "/root/<task_name>", model, reasoningEffort }`, sent as `item/started` and again as `item/completed`. The same item with `kind: completed` and id `subagent-completed-<turn id>` comes when the child's turn ends. What the child was asked is not in the item: the adapter titles it with the last part of `agentPath`.
- A message between agents (`send_message`, `followup_task`) is a `subAgentActivity` with `kind: interacted` on the sender's thread that names the receiver (read in the 0.179.0 source, not run): `agentPath: "/root"` when a subagent reports back to the conversation. Only `followup_task` starts a turn. The adapter ignores one that names the conversation's thread, and one that names a thread it has not met is a task only once that thread takes a turn.
- `collabAgentToolCall` is still in the schema (`spawnAgent`, `sendInput`, `resumeAgent`, `wait`, `closeAgent`, `sendMessage`, `followupTask`, `interruptAgent`, `listAgents`, with `receiverThreadIds` and `agentsStates` of `pendingInit | running | interrupted | completed | errored | shutdown | notFound`). In the run only `wait` came that way. The adapter reads it too, for servers that spawn through it.
- The child's own turn runs after the parent's has ended when the parent did not wait: its items keep coming, and `turn/completed` of the child's thread is its end. Codex did not open a turn of the parent when the child ended.
- `turn/interrupt` of the child's thread and turn ends it (`turn/completed` with `interrupted`).

## Background terminals

- A command is a `commandExecution` item. When it waits for an approval, its `item/started` has `processId: null` ([interrupt-background-work](interrupt-background-work.md#when-codex-gives-the-processid)). A command that outlives the turn stays `inProgress` with no `item/completed` until the process ends.
- No notification says that the set of terminals changed. `thread/backgroundTerminals/list { threadId, cursor?, limit? }` answers `{ data: [{ itemId, processId, command, cwd, osPid?, cpuPercent?, rssKb? }], nextCursor }`. The adapter asks it once a turn has ended with a command still open, and when a subagent's turn ends, and matches its answer by `itemId`.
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

## Nobody wakes the agent

When a subagent or a background command ends after the parent's turn did, Codex opens no turn: the result sits unread until the person writes (Claude's SDK opens one). T3 Code writes the wake itself, and so does the adapter: a turn of its own (`turn_start`, then `turn/start` with the result as its text) for a direct subagent that completed or failed, and for a command of the main thread that ended on its own. Not while a turn runs (Codex tells a running turn natively), not for a subagent or command the person stopped, not for a subagent's subagent. Checked with a real run: the child ended, the adapter opened the turn and the parent answered with what the child returned.

## Fork

`thread/fork` with `lastTurnId` works on 0.175.0: a fork cut at turn 1 knew the word said in turn 1 and not the one said in turn 2, and the source kept both.

## The rest of a turn's items and requests

Found by running with Carrier's defaults (`untrusted` and `workspace-write`): an edit asks for `item/fileChange/requestApproval`, which the adapter used to answer with an error, so Codex could not edit a file at all.

| Codex | Chat event |
|---|---|
| `fileChange` item, `changes: [{ path, kind: add \| update \| delete, diff }]` | one `apply_patch` call for each file; the end's output is the diff the app reads. Codex gives an added or deleted file's whole text (all `+` or `-` lines here) and a unified diff for an update; a move names `path → move_path` |
| `item/fileChange/requestApproval` | an approval: Allow, Deny, the session (`acceptForSession`, not for a child), Deny and stop the turn. The file comes from the item's start; Codex's `reason` replaces it when it gives one |
| `item/permissions/requestApproval` | an approval for what it names (network, folders): `{ permissions, scope: turn \| session }`; denied is `{ permissions: {} }` |
| `item/tool/requestUserInput` | the agent's questions (`approval` with `questions`); the answers go back as `{ answers: { <id>: { answers: [text] } } }`; skipped is `{ answers: {} }`. A question with no options is answered in the person's words |
| `mcpServer/elicitation/request` of another server | an approval when it is a form that the adapter can fill (the option that allows once, a `false` for a persistence field, defaults); `cancel` for a link or a field only the person can fill. The chat MCP's own never arrives (its tools are approved by name) and keeps its error |
| `webSearch` | `WebSearch`; its end lists what it found (`title (domain)`). The query is in the item only when it completes |
| `imageView`, `imageGeneration`, `dynamicToolCall` | tool calls named `ImageView`, `ImageGeneration`, `<namespace>__<tool>` |
| `plan` | the plan, as an assistant message |
| `contextCompaction` | `compact` with how long it took (Codex says no sizes) |
| the command approval's `networkApprovalContext` | named after the command |

Not mapped, on purpose: `thread/name/updated` (Codex 0.175.0 never sent it for a session of ours, and `Thread.name` stayed `null`, so Carrier names its Codex sessions itself, [0069](../adr/agents/0069-a-session-takes-the-title-its-provider-gives-before-the-one-the-text-generator-writes.md)), `warning`, `configWarning`, `model/rerouted` (a notice is the host's, never an adapter's), `turn/plan/updated` (Carrier has no to-do list), `item/fileChange/outputDelta`, `enteredReviewMode` and `exitedReviewMode` (T3 Code ignores them too).

## T3 Code, where the adapter does as it does and where not

Same: registers a subagent from `subAgentActivity` and `collabAgentToolCall`, states by `agentsStates`, terminals from `thread/backgroundTerminals/*` with `experimentalApi`, the file change and permissions responses, the wake. Different: T3 never asks `list` on a timer either, but it does not offer to always allow a command prefix (the adapter keeps Carrier's own choice for it), and it turns a file change into one call with every path (the app counts the files of a group by the argument of each edit call, so the adapter makes one call for each file).

## Not settled

- A subagent's brief (what it was asked) is in no item and no `thread/read` of its thread (its turns list no items at the start): the Subagent view has none for Codex, and T3 Code has none for this path either. The adapter reads its name (`agentNickname`, `Popper`) from `thread/read` as its type.
- Which Codex version first took `experimentalApi` and each of these requests. The adapter is pinned to 0.175.0, the one the runs used.
- `item/tool/requestUserInput` and the permissions and elicitation requests are written from the schema and T3 Code, with no real request seen: Codex sent none in the runs.
- `thread/status/changed` (`notLoaded | idle | systemError | active`) is sent and not used.

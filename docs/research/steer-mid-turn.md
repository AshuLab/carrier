# Steering an active turn in Claude Code, Codex and Antigravity

Spike for the [steer-mid-turn brief](../specs/steer-mid-turn.md), 2026-12-23.
It asks whether each provider can accept a user message while a turn is actively running a tool call, pivot without killing that tool call, and what wire events arrive.

Measured on macOS with Claude Code 2.1.354 (`@anthropic-ai/claude-agent-sdk` 0.3.337, `haiku`), Codex 0.179.0 (`gpt-6-luna`, low), and Antigravity `agy` 1.6.3 (`gemini-4-hydrogen`, low).
Each run asked the agent to run `node step.mjs 1 5`, then `node step.mjs 2 1`, then reply `ORIGINAL`.
Once `1.started` appeared on disk (while step 1 still had ~4 seconds left), the harness injected a steer message telling the agent to skip step 2, run `node step.mjs steered 1`, and reply `STEERED`.

## Results

All three providers finished step 1 without killing it, skipped step 2, ran `step.mjs steered 1`, and replied `STEERED`.

| Agent | Steer mechanism | Terminal events emitted | Notable wire behaviour |
| --- | --- | --- | --- |
| Claude Code (`2.1.354`) | Push `SDKUserMessage` into the streaming `prompt` iterable **without `priority`** | **1** `result` (`num_turns: 3`) | The message is folded into the active turn right after the in-flight `tool_result`, with no intermediate `result`. |
| Claude Code (`2.1.354`, `priority: 'now'`) | Push `SDKUserMessage` with `priority: 'now'` | **2** `result`s | Emits an empty `result` (`result: ""`) right after step 1's `tool_result`, followed by a fresh `system/init` and a second `result` for `STEERED`. |
| Codex (`0.179.0`) | `turn/steer` with `{ threadId, expectedTurnId, input }` | **1** `turn/completed` | Replies in 1 ms with the same `turnId`, emits `item/started` + `item/completed` for `userMessage`, then completes the original turn once. |
| Antigravity (`agy 1.6.3`) | Second `session/prompt` while the first is in flight | **2** `session/prompt` responses | The first `session/prompt` resolves ~12 ms after the steer with `stopReason: "end_turn"` and partial `usage`, **while `step.mjs 1 5` is still running** (`tool_call_update: completed` arrives ~5 s later); the second `session/prompt` resolves once the steered work ends. |

## Adapter implications

### Claude Code

Push the steered message to `this.input` without setting `priority`.
Setting `priority: 'now'` splits the turn into two `result` events, which would prematurely flip the session idle between the tool result and the steered response.

Without a tool call in flight there are two `result`s even with no `priority`: Claude Code finishes the text it is writing, gives its `result`, and answers the steer after a fresh `system/init`.
Each message pushed with a `uuid` gets `command_lifecycle` messages (`queued`, then `started` when it is read, or `cancelled`), measured with 2.1.357: `started` comes at the tool's result when the steer is folded in, and after the first `result` when it is not.
The adapter therefore holds the `turn_end` of a `result` that comes while a steer is still queued, and the host sees one turn.
A Claude Code whose `system/init` does not list `msg_lifecycle_v1` still shows two turns there.

A plain `interrupt()` leaves a queued steer in place, and it ran right after the stop (measured).
`interrupt({ cancelQueued: true })` cancels it; the option is in the SDK's runtime and not in its public types.

### Codex

Call `turn/steer` with `expectedTurnId: this.turnId`.
Measured after `turn/completed`, a stale `expectedTurnId` rejects with `{ code: -32600, message: "no active turn to steer" }`.
The schema (`codex app-server generate-json-schema --experimental`) also documents `activeTurnNotSteerable` when the active turn cannot accept steering (for example `/review` or manual `/compact`).
When another turn is the active one, the binary's words are ``expected active turn id `…` but found `…` ``, and the adapter steers the turn it names.
A race where the turn closed just before `turn/steer` can therefore fall back to `turn/start`, once the `turn/completed` of the old turn has come, whereas `activeTurnNotSteerable` should refuse so the host or client can queue the message.

### Antigravity

Sending a second `session/prompt` mid-turn works natively, but `agy.ts` must track a prompt generation counter: when a steer supersedes the in-flight prompt, the older promise's early `end_turn` response must accumulate its `usage` into the current turn and must **not** call `finish()` or emit `turn_end`.
Only the latest prompt's response closes the turn.

# What interrupting a turn leaves running

Spike for story 15 of the [chat composer spec](../specs/chat-composer.md) (#2130), 2026-12-22.
It asks whether the adapter's `interrupt` leaves agent work and background processes running.

Measured with [`interrupt.integration.test.ts`](../../src/sessions/interrupt.integration.test.ts), two runs with the same result, on macOS.
Claude Code 2.1.354 (Agent SDK 0.3.337, `haiku`), Codex 0.179.0 (`gpt-6-luna`, low), Antigravity `agy` 1.6.2 (`gemini-4-hydrogen`, low).
In each run the processes were seen running, the turn was interrupted, and they were looked at 8 and 60 seconds later.

## Results

Every command below is run from the repo root, as `<variable>=1 pnpm test:integration src/sessions/interrupt.integration.test.ts -t '<test>'`, and prints the report.

| Agent | Kind of background task | After the interrupt | Reproduce (`<variable>`, `<test>`) |
| --- | --- | --- | --- |
| Claude Code | subagent in the background | **ended by the agent** (`task stopped`, its command got SIGTERM) | `CARRIER_IT_CLAUDE_CHAT`, `claude, background subagent` |
| Claude Code | subagent the turn waits on | **ended by the agent** (`task stopped`, its command got SIGTERM) | `CARRIER_IT_CLAUDE_CHAT`, `claude, foreground subagent` |
| Claude Code | background command | keeps running, still listed in `background` | `CARRIER_IT_CLAUDE_CHAT`, `claude, background subagent` |
| Codex | subagent | keeps working: it ran its next command and completed | `CARRIER_IT_CODEX_CHAT`, `codex` |
| Codex | background terminal | keeps running, but not listed in `background` (see below) | `CARRIER_IT_CODEX_CHAT`, `codex` |
| Antigravity | subagent | **ended by the agent** (`task stopped`) | `CARRIER_IT_AGY_CHAT`, `antigravity` |
| Antigravity | background command (`IsDaemon`) | **ended by the agent** (`process failed`) | `CARRIER_IT_AGY_CHAT`, `antigravity` |

## The command the turn itself was waiting on

It is not background work, and the agents differ: Claude Code and Antigravity end it, Codex leaves it running.

## Codex does not list what it left running

Codex 0.179.0 sent `item/started` of each command with `processId: null`.
The adapter only tracks a command that has a `processId` there, so after the turn ended it never asked `thread/backgroundTerminals/list`, and the running terminal was in no `background` event.

## Antigravity

A cancel ending the background commands was already known ([antigravity-chat](antigravity-chat.md)); it ends the subagent too.

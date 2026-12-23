# Steer an active turn

Status: spec
Source: AshuLab/carrier#2172

## Problem

When an agent is halfway through a long turn and the person notices it heading the wrong way or wants to add a constraint, Carrier only offers two blunt choices: queue the message until the turn finishes (wasting time and tokens on work the person no longer wants) or interrupt the turn (killing the tool call in progress and, in Claude Code and Antigravity, stopping running subagents).
All three providers Carrier supports can accept a message mid-turn without aborting the work in progress, so the person should be able to steer the turn directly.

## Solution

Add **Steer** as a third option of Settings › Chat › "While the agent works" (`chat.whileWorking`: `steer`, `queue`, `interrupt`) and make **`steer` the default**.
Existing installations that never changed the setting move to `steer`; installations that explicitly picked `queue` or `interrupt` keep their choice.

**Protocol and sessions service.**
The sessions service advertises `steer: true` in `offers` (matching `keepBackground: true`) and accepts an optional `steer: true` flag on `send`.
When `send` arrives with `steer: true` while a turn is open (`live.turn !== undefined`), the service claims attachments, checks references and message length as usual, stores the `user` event in SQLite at the moment it is delivered, marks `live.turn.byPerson = true`, and calls `conversation.steer(text)`.
If the turn ended just before delivery (`live.turn === undefined`), `send` with `steer: true` starts a normal turn instead of refusing.
If an approval is pending (`live.state === 'waiting_approval'`), a `/command` is sent with `steer: true`, or the adapter refuses steering (`session.notSteerable`), the service refuses with `session.notSteerable` without recording the event or cancelling the turn.
Because the steered work stays inside the running turn, the host still records one `chat_turns` row and takes one turn snapshot at `turn_end`.

**Provider adapters.**
Each adapter implements `ChatConversation.steer(text)` so steering produces a single `turn_end` ([measured](../research/steer-mid-turn.md)):
- **Claude Code:** pushes the `SDKUserMessage` to its streaming `input` iterable without setting `priority`, so Claude folds it into the running turn after the in-flight tool result with one `result`.
- **Codex:** sends `turn/steer` with `{ threadId, expectedTurnId: turnId, input }`. If Codex rejects with `no active turn to steer` (or `turnId` is absent because the turn ended), the adapter falls back to `turn/start`; if Codex rejects with `activeTurnNotSteerable` (such as `/review` or manual `/compact`), the adapter throws `ChatRefused('session.notSteerable', ...)`.
- **Antigravity (`agy`):** sends a second `session/prompt` while tracking a prompt generation counter, so the superseded prompt's early `end_turn` response accumulates its `usage` into the active turn without calling `finish()` or emitting `turn_end`, and only the latest prompt's response closes the turn.

**Message box, Send button and Queued bar.**
`SendButton` keeps its single-button rule from [chat-composer](chat-composer.md) and distinguishes all three mid-turn actions at a glance on Mac and iPhone:
- **Steer** (`Redirigir` in Spanish): accent glass with a divert/turn arrow glyph.
- **Queue** (`Poner en cola` in Spanish): neutral/secondary tint, visually subordinate to Steer.
- **Interrupt** (`Interrumpir` in Spanish): orange tint, preserving its destructive cue.

On the iPhone (circle only, no word), the circle uses the same colour and glyph distinction.
While an approval waits, sending always queues (`Queue`) regardless of the setting.
When the typed message invokes a `/command`, or when the session's host does not advertise `steer: true`, the button shows `Queue` instead of `Steer` and queues on submit.
If the host still refuses a steer with `session.notSteerable` or `request.invalid` (for example Codex during `/compact`, or an older host whose offers were not yet read), `ConversationModel` moves the message into `queued` instead of failing or interrupting.

In `QueuedMessageBar`, **Send now** (`Enviar ahora`) steers the active turn rather than interrupting it, and is hidden (or disabled) when the queued message is a `/command` so *Send now* never unexpectedly interrupts a turn.

## Scope

1. Claude Code adapter steers an active turn without splitting the turn - done when `steer(text)` pushes an `SDKUserMessage` without `priority` onto the streaming input and the conversation emits a single `turn_end` on `result` - seam: `claudeChatRunner` (`src/sessions/claude.test.ts` with fake SDK query, plus a gated run in `src/sessions/steer.integration.test.ts`).
2. Codex adapter steers an active turn with `turn/steer` and handles stale or non-steerable turns - done when `steer(text)` calls `turn/steer` with `expectedTurnId`, falls back to `turn/start` on `no active turn to steer`, refuses with `session.notSteerable` on `activeTurnNotSteerable`, and emits a single `turn_end` - seam: `codexChatRunner` (`src/sessions/codex.test.ts` with scripted transport, plus a gated run in `src/sessions/steer.integration.test.ts`).
3. Antigravity adapter steers an active turn with a second `session/prompt` without emitting a premature `turn_end` - done when the superseded prompt's early `end_turn` accumulates its `usage` into the active turn and does not emit `turn_end`, and only the latest prompt's completion emits `turn_end` - seam: `agyChatRunner` (`src/sessions/agy.test.ts` with scripted transport, plus a gated run in `src/sessions/steer.integration.test.ts`).
4. The sessions service supports `send` with `steer: true` and advertises `steer: true` in `offers` - done when steering during an active turn stores the `user` event, calls `conversation.steer`, sets `live.turn.byPerson = true`, keeps a single `chat_turns` row and turn snapshot at `turn_end`, falls back to starting a normal turn when `live.turn` just cleared, and refuses with `session.notSteerable` on pending approvals, `/command`, or adapter refusal - seam: `createSessions` (`src/sessions/sessions.test.ts` with fake runner) and the socket schema and fixtures (`src/sessions/server.test.ts`, `apple/Tests/Fixtures/`).
5. `chat.whileWorking` adds `steer` as its default with English and Spanish copy - done when `design/preferences.json` lists `["steer", "queue", "interrupt"]` with default `"steer"`, `design/copy/en.json` and `design/copy/es.json` carry the `Steer` / `Redirigir` and updated Settings and Send now strings, `pnpm design:check` passes, and explicit `queue` or `interrupt` user defaults remain intact - seam: `WhileWorking` and `Preference.chatWhileWorking` (`apple/Tests/CarrierCoreTests/`), plus `pnpm design:check`.
6. `SendButtonAction` and `sendButton` resolve `steer`, `queue`, `interrupt` and `stop` with all fallback rules - done when written text during a running turn maps to `.steer`, `.queue` or `.interrupt` by `whileWorking`, an open approval always yields `.queue`, a `/command` or a host with `canSteer == false` yields `.queue` instead of `.steer`, and an empty box yields `.stop` - seam: `sendButton` in `CarrierCore` (`apple/Tests/CarrierCoreTests/Chat/`).
7. `ConversationModel` and `SessionsClient` send steered messages and fall back cleanly to queueing - done when submitting in `steer` mode sends `send(..., steer: true)` without calling `interruptTurn`, shows `outgoing` until the host records the `user` event, moves the message to `queued` on `session.notSteerable` or `request.invalid`, and `sendQueuedNow` steers a non-command queued message while `canSendQueuedNow` is false for a queued `/command` - seam: `ConversationModel` against the fixture server (`apple/Tests/CarrierCoreTests/Chat/ChatSendTests.swift`) and `HostOffers` / `SessionsClient` decoding (`apple/Tests/CarrierCoreTests/Connection/`).
8. The conversation feed renders mid-turn steered messages without breaking feed cuts - done when a `user` event recorded while a `tool_start` is open renders at its position, the earlier tool's `tool_end` updates the row above it, later tools start a new group below it, and `FeedPiece.cut` does not cut at a mid-turn `user` event before `turn_end` - seam: `chatFeed` and `FeedPiece.cut` (`apple/Tests/CarrierCoreTests/Chat/`).
9. `SendButton` visually distinguishes Steer, Queue and Interrupt on Mac and iPhone - done when Steer (`Redirigir` in Spanish) renders in accent glass with a divert/turn arrow glyph, Queue renders in a neutral/secondary tint, Interrupt stays orange, the iPhone circle uses the same colour and glyph distinction without text, and light/dark, Glass off, Reduce Motion, keyboard and VoiceOver all work - seam: `ComponentSendButtonVariants` in the Components window and `MessageBoxSendButtonTests`; no snapshot tests, look is verified in Components.
10. Settings (Mac and iPhone), `QueuedMessageBar` and docs reflect Steer - done when Settings › Chat offers Steer, Queue and Interrupt on Mac and iPhone, `QueuedMessageBar` hides or disables Send now when `canSendQueuedNow` is false and updates its help text for steering, and `docs/components/send-button.md`, `docs/components/queued-message-bar.md`, `docs/ui.md` and `CHANGELOG.md` are updated - seam: `ComponentQueuedMessageBarVariants` in the Components window, `ConversationModel` unit tests for `canSendQueuedNow`, and documentation review.

## Decisions

- **Wire shape:** reuse `send` with an optional `steer: z.boolean().optional()` field (and advertise `steer: true` in `offers`), mirroring `interrupt`'s `keepBackground: true` pattern so attachment claiming, length checks, reference validation and the race fallback when a turn just ended stay in one path.
- **Refusal code:** `session.notSteerable` covers pending approvals, `/command` sent with `steer: true`, adapters without `steer`, and Codex's `activeTurnNotSteerable`, keeping `request.invalid` strictly for schema mismatches or older hosts that do not recognize `steer`.
- **Port signature:** `ChatConversation.steer?(text: string): Promise<void>` is optional and async so Codex can await `turn/steer` and report `activeTurnNotSteerable` before the host records the `user` event (or fall back to `turn/start` on a stale `expectedTurnId`).
- **Session state on steer:** steering a turn opened by a wake-up or subagent sets `live.turn.byPerson = true` (ADR 0090); steering while `ownOptions !== null` keeps the active turn running without closing the conversation mid-turn.
- **Queued `/command` and Send now:** hide or disable Send now when the queued bar holds a `/command`, so Send now consistently steers and never unexpectedly interrupts a turn.
- **Steer while a queued message waits:** if a queued message already sits in the dock (for example queued during an approval that was just answered) and the person sends a new message in `steer` mode, the new message steers the running turn immediately while the queued message remains queued for the end of the turn.

**Lost**

- *Keeping `queue` as the default* — lost because steering without cancelling in-flight work is the safer and more useful default now that all three providers support it.
- *Showing two buttons or a split button while working* — lost because [chat-composer](chat-composer.md) deliberately keeps one action button that reflects the setting, avoiding visual clutter.
- *Sending Claude Code steers with `priority: 'now'`* — lost because the spike showed it splits the turn into two `result` events with an empty intermediate result, which would flip the session idle mid-turn.
- *Keeping Send now on Interrupt* — lost because Stop and Esc already cancel a turn, whereas injecting a queued message without aborting running work matches the steering model.
- *Falling back to Interrupt when Send now is pressed on a queued `/command`* — lost because Send now should have one predictable effect (steer) and never cancel a turn by surprise.
- *Steering while an approval waits* — lost because sending into an open approval could dismiss or obscure a permission request the person still needs to decide.

## Out of scope

- `carrier chat` (CLI).
- Changing `Esc`, `Stop`, or background-work stop semantics.
- Answering an approval card with written text.
- Redesigning the floating dock or supporting multiple separate queued items beyond the existing queued bar.

## Open questions

- Does steering while Claude Code or Antigravity is streaming text or thinking (with no tool call running) also complete with a single `turn_end`, or does either provider behave differently from the mid-tool case measured in [steer-mid-turn](../research/steer-mid-turn.md)? A gated integration run in `steer.integration.test.ts` checks this alongside stories 1 and 3.

# The preparation of a session in the conversation's log

Status: spec

Source: AshuLab/carrier#1968

## Problem

When a person sends the first message of a new session, the conversation shows what the host is doing as one large glass card at the top, above the message that started it.
It reads backwards, because the card that says what is happening to the message sits over it, and it weighs as much as a message.
It is also a second component for "work is happening" next to the one the log already uses for the agent's calls, so a conversation looks like two different apps while the same kind of thing is going on.
And it leaves nothing: when the agent answers the card vanishes, and the worktree it made, how long the start took and a slow start can no longer be read, even though every step is stored with the session.

Nothing here is a behaviour problem. The steps, Cancel, Try again and the persistence are decided and built ([the spec](session-prepared-on-first-message.md), [0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md)). It is how the app draws them.
We know it is fixed when the first thing under the person's message reads like the rest of the log, a failure is read where it happens, and the conversation keeps a trace of how the session was made.

## Solution

The preparation is a group of the conversation's log, drawn with the quiet rows and columns of the agent's calls ([the output spec](../research/macos-app-design/explorations/agent-output-spec.html)), placed right under the first message ([0098](../adr/app/0098-the-preparation-of-a-session-is-a-group-of-the-conversations-log-under-the-first-message-and-stays-after-the-agent-answers.md) has the reasons).
It behaves as the tools do now: a row appears when its step starts, with a spinner while it runs and no tick when it finishes, and nothing is listed ahead of time.
The header reads "Preparing the session" with Cancel at its right while it runs.

A row says what the step is in the words the card uses today ("Made the worktree", `epicsStep*`), not a command; a project's action is a row of its own named as now ("Ran Install") with the terminal icon.
A finished step has no detail and no chevron, because the host keeps for it only a line in words, a reason and a progress line, and git's own output never reaches the app.
A running step shows its progress under its row: git's percentage with its thin bar for a clone, and the last line an action wrote.
The time of the step that runs shows in the row's time column once it has run five seconds, as the card shows it now, and the notice for a slow answer (twenty seconds in the step that waits for the agent, with the card's own words) is a line under the rows, in amber.

A failed step stops the preparation: its row shows the red cross and opens by itself with the reason in words in red, the header says "Could not prepare the session", and Try again sits under the list; the person's message is kept, as now.
The refusal the host gives to Try again or to Cancel is said in words under the list, as now.

When the agent answers the group folds and stays in the conversation as "Prepared the session" with how long it took, from the times of its own events, and opens to the same rows.
So a session that was prepared before this change shows the same folded line, since its `step` events are stored.
A fork, which has no first message, shows the group at the top of its conversation.
The restore of a cleaned worktree, which runs when a later message brings the folder back, is its own group where it happens, with the rule the card has today for which steps belong to it.

The card (`PreparationStepsView`) is deleted, not kept as an option, and its words stay as the copy keys of the rows; the new words ("Prepared the session", "Could not prepare the session") are copy keys in English and Spanish.

## Scope

1. As a person, sending the first message shows my message first and, right under it, the preparation group; the group does not move when the host records my message in place of the one the app showed. Done when, with a session whose events have the `clone`, `worktree` and `agent` steps stored before the `user` event, the group is placed after the first `user` row, both with the app's own first-message row and with the recorded one. Seam: a pure function of the rows and the steps in `CarrierCore`, tested in `ChatConversationTests` with those events in the order the host writes them.
2. As a person, each step appears as a row when it starts and nothing is listed ahead of it. Done when the rows are exactly the steps that have started, in the order they first appeared. Seam: `preparationSteps` (and the outline that no longer lists the steps to come), `ChatConversationTests`.
3. As a person, a row says what the step is in the words I know, in Spanish too. Done when each step's running, done and failed line is the existing copy key. Seam: `EpicViewSpanishTests` (`eachPreparationStepSaysWhereItStandsInSpanish`) stays and covers the rows.
4. As a person, a finished step offers nothing to open, and a running one shows its progress under it. Done when a row is openable only while it has a progress line or a reason, and the clone's bar shows with git's percentage. Seam: a pure value on the row (`openable`, the progress line), `ChatConversationTests`; the drawing has no automated test and is checked by the UI procedure (below).
5. As a person, a failed step is read where it happened. Done when the failed row is open with its reason in red, the header says the session could not be prepared, Try again repeats what did not finish and my message is still there. Seam: the existing model tests (`tryAgainAsksTheHostAndTheNextPollShowsThePreparationRunningAgain`, `NewSessionTests`) and the step rows; the drawing by the UI procedure.
6. As a person, Cancel while it runs is in the group's header and does what it does today. Done when Cancel stops the step, deletes the session and puts the plan and the text back in the draft. Seam: the existing `cancelPreparation` tests, unchanged.
7. As a person, a slow start tells me. Done when the time of the running step shows from five seconds and the amber notice from twenty seconds in the step that waits for the agent, and neither shows for a failed or finished step. Seam: the card's rule moves out of the view into a pure function (`slow`, `timerShown`) tested in `ChatConversationTests`.
8. As a person, when the agent answers the group folds and stays as "Prepared the session" with its duration, and opens to the same rows, in a session that was prepared before this change too. Done when `preparationSteps` returns the stored steps after the preparation has ended and the duration is the span of their events' times. Seam: `ChatConversationTests` (the gate on `preparation == nil` goes) and `SessionsHostTests` for the stored `step` events as they decode.
9. As a person, a fork shows the group at the top and a restored worktree shows its own group where it happened. Done when the placement function puts a group with no first message at the top and a restore's steps after the message that brought the folder back, keeping which steps are the restore's. Seam: `ChatConversationTests` (`theModelScopesTheStepsToTheRestoreWhenTheSessionIsNotPreparingButItsPreparationRuns` adapted).
10. As a person, there is one way a session's work is drawn. Done when `PreparationStepsView` is gone, nothing else draws the card, and the new copy keys exist in English and Spanish. Seam: `design/generate.test.ts` for the copy keys and the Spanish assertion; deletion has no test.
11. As a reader of the docs, I find the group where the card was described. Done when [new session](../macos/new-session.md) and [chat](../macos/chat.md) say it, and the sentence of [the spec](session-prepared-on-first-message.md) that says the list ends with the answer points to 0098. Seam: no tests, docs.

## Decisions

The placement is not the order of the events. The host stores the first `user` event after the `clone`, `worktree` and `agent` steps are done and before the `message` step (`src/sessions/sessions.ts`, where `stepEvent(sessionId, 'agent', 'done')` precedes `store(sessionId, { kind: 'user', … })`), so the steps of the first preparation have ids below the message and the log's own order would put the group above it, which is the problem.
So the group of the first preparation is anchored to the first `user` row of the feed, whether that is the row the app inserts at the start (`first-message`, `makeFeed`) or the recorded event, and its steps are gathered from the `step` events whatever their ids; the group of a restore follows the event order, since the message that brings the folder back is stored first.
The placement is one pure function in `CarrierCore`, given the rows and the steps, so the rule is tested and the view only draws what it is given.

`preparationSteps` no longer returns nothing when `preparation` is nil: it reads the stored steps after the answer too, and the group's state (running, failed, folded) comes from `preparation` and from the last step, not from the list being empty.
The `restoring` rule that picks which steps are a restore's stays as it is.

The group is the log's, not the card's: the same row heights, columns and quiet style as the calls (the output spec's section 1), and it is folded or open by the same gesture. It does not need to be a tool call: its data is `[StepRow]`, and what it shares with the calls is how a row and a group look.

ADR: [0098](../adr/app/0098-the-preparation-of-a-session-is-a-group-of-the-conversations-log-under-the-first-message-and-stays-after-the-agent-answers.md) records the decision. A change to a view of the app follows the UI procedure (read the UI guide, build, open it against fixtures, check every state, update the guide); the states to check are running, a clone with progress, an action, a slow answer, failed, cancelled, answered and folded, a fork and a restore, in light and dark.

Lost, with the reasons (all of them, from the brief and from the grilling):

- Keep the card and only move it under the message: fixes the order but keeps a second component, its weight, and its disappearing at the answer.
- Show each step's command and its output when a row opens, as the quiet log does for a call: the host records words and not the command, and 0018 keeps git's raw output from the app because its stderr can hold a URL; it would be a host decision with its own ADR, not a drawing one.
- Keep the steps still to come dimmed, as the card does: the log never shows what has not started, the list would change size as it advances, and the "Step 2 of 3" count it supports is not needed once the group says what runs.
- Let the group disappear when the agent answers, as the card does: the conversation would be cleaner but would lose the only place where the worktree's name, the duration and a slow start can be read afterwards, at the cost of one folded line in every conversation.
- Project cards in the draft, a sentence-and-box draft and a link-to-repository suggestion: tried in the same prototype and left out, because the draft is not what this changes.

## Out of scope

The draft before sending: its sentence, its steps card and the workspace chooser do not change.
What the host records for a step: no command, no output, no new events; if the person later wants to read what ran, that is a decision of the host with its own ADR.
The steps, their order, Cancel and Try again: what they do stays as in the spec; only how they are drawn changes.
The conversation after the agent answers.

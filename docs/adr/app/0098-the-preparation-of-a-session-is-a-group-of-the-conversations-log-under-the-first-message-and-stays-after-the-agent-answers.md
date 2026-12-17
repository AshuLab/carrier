# 0098 - The preparation of a session is a group of the conversation's log, under the first message, and it stays after the agent answers

- Status: accepted; amends the card and its ending in [0018](../sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md), whose steps and events stay as they are
- Date: 2026-12-17

## Context

[0018](../sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md) has the host prepare a session in steps and the conversation show them "as a list that fills in, ending when the agent answers". The app draws that list as `PreparationStepsView`, one glass card placed before the conversation's rows, outside the log, with a title, segments for the steps, git's progress, the steps still to come dimmed, and Cancel or Try again.

In use it reads backwards: the first message is already on screen as the person's own, and the card that says what is happening to it sits above it. It is a second component for "work is happening" next to the one the log already uses for the agent's calls, and it weighs as much as a message. It also leaves nothing once the agent answers: the worktree it made, how long the start took and a slow start are gone from the conversation, though every `step` event stays stored with the session.

## Decision

We draw the preparation as a group of the conversation's log, the same component and quiet rows as the agent's calls, placed right under the first message and not above the list. Rows appear as each step starts and are never listed ahead of time, the way calls appear while the agent works. A row says what the step is in the words the card already uses ("Made the worktree"), never a command; a project's action is a row of its own with the terminal icon, as now.

A step that finished has no detail and no chevron: the host keeps for each step a line in words, a reason when it fails and a progress line while it runs, and [0018](../sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md) keeps git's own output from reaching the app, so there is nothing else to open. A running step shows its progress line under the row (git's percentage with its thin bar for a clone, the last line an action wrote); a failed step opens by itself with its reason in words in red, the group's header says it could not prepare, and Try again sits under the list. Cancel stays in the header while it runs. A slow answer keeps its notice and the time of the step that runs is shown, both as today, drawn in the group.

When the agent answers the group folds and stays in the conversation as "Prepared the session" with how long it took, and opens to the same rows. A fork, which has no first message, shows the group at the top.

## Alternatives considered

Keep the card and only move it under the message. It fixes the order but keeps a second component and its weight, and it would still vanish at the answer.

Show each step's command and its output when a row opens, as the quiet log does for a call. It is what the prototype first drew, but the host does not have it: a step records words, not the command that ran, and 0018 forbids forwarding git's raw output because its stderr can hold a URL. Recording it would be a decision of the host, not of how the app draws.

Keep the steps still to come dimmed, as the card does, so the person sees how far there is to go. The log never shows what has not started, the list would change size as it advances, and the card's own count ("Step 2 of 3") is not needed once the group says what runs.

Let the group disappear when the agent answers, as the card does. The conversation stays cleaner, but it loses the one place where the worktree's name, the duration and a slow start can be read afterwards.

## Consequences

Every conversation gains one quiet folded line at its start, and sessions that already have `step` events show it too once the list is read after the preparation ends: `preparationSteps` today returns nothing when the session is not being prepared, and that gate goes.

The group needs a place in the order of the log, after the first message: the message is already shown as the person's own before the host records it, so the group is placed relative to it and the card's position outside the list is gone. The restore of a cleaned worktree, which runs when a later message brings the folder back, keeps its own rule for which steps belong to it.

The card's look (badge, segments, count of steps) is deleted, not kept as an option, and its words stay. The docs that say the list ends with the answer ([new session](../../macos/new-session.md), [the spec](../../specs/session-prepared-on-first-message.md)) change with the implementation.

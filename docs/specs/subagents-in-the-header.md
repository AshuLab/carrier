# Subagents have a place of their own in the window header

Status: spec

## Problem

In a conversation a subagent looks like one more tool call. Each one is a row of the same height, radius and weight as the lines of a Read, a Bash or a skill, stacked under the run that launched it ([subagents in the chat](subagents-in-the-chat.md)), so nothing says that a subagent is another actor and not another call.

The person who asked for this (Diego) does not report something that fails or is missing: what he wants is that everything that relates to subagents has an imprint of its own in the app, apart from tool calls, skills and the rest, that it is lighter than what the first prototypes drew, and that a finished subagent does not stay as a mark that keeps looking at him.

Two facts of the current build shape the answer. A row is where the subagent was launched, so it scrolls away with the conversation and, in a stored session, it is the only trace. And the host forwards a subagent's state, its steps, its last tool and its times, but not the `summary` of the provider's end notification, so the app cannot say what a subagent returned.

## Solution

A subagent stops being a row of the conversation and becomes an entity of the window's header, in the shape [ADR 0059](../adr/app/0059-subagents-live-in-the-window-header-and-a-conversation-keeps-only-the-run-line.md) records.

**The Subagents segment.** A glass segment joins the toolbar of a session next to the worktree pill, and it exists from the first subagent the session launches (a session with none has none, and so does a session stored before the host linked subagents to their calls). It shows its icon, the number of subagents running now and, smaller and grey beside it, a check and the number that finished. While any runs its icon is in the accent (the segment has no background of its own) and a thin arc turns around the capsule; with nothing running it is quiet grey with no arc, and a small red dot follows when one of the finished failed. It stays while it has finished ones and goes with the last when Clear hides it. No subagent has a colour or an avatar of its own.

**One capsule with Processes.** The Subagents segment and the Processes segment of [background processes](background-processes-apart-from-the-turn.md) are two segments of one glass capsule with a hairline between them that fades while the pointer is over either segment, so the hover fill does not run into the line (`SessionHeaderCluster`, `SeparatedButtons`), not two bubbles: the capsule has the segments the view has (running or finished ones), each segment is its own button with its own popover anchored under it, and the thin arc turns round the whole capsule while a subagent runs (a process alone never moves it). The Processes segment follows the same rules, counting processes. The header's terminal button is not a segment: it opens a drawer, it does not count anything, and its glyph (a square with a prompt) must not be read as the Processes one (the bare prompt) in the same capsule.

**Every view lists what it launched.** The conversation's segments count the subagents and processes the main agent launched; a subagent's view (with its state and Stop in the same capsule) counts the ones that subagent launched. A subagent launched by a subagent is not in the list of the conversation: it is in the list of the subagent that launched it, which is seen by opening that one, so no list has nested rows. A process belongs to the subagent its `parentTaskId` names, to the main agent when it has none or names a subagent the events do not show.

**The Subagents list.** Tapping the segment opens a list under it, and Esc or a tap outside closes it. It has two sections: "Running · N" first (rows tinted with a soft accent background and a bold title, a spinner and a live timer, Stop on hover, and Stop all in the section's line when more than one runs) and "Finished · N" below, the last to end first (rows dimmed, with a check, a red warning triangle or a stop square for how it ended, its duration and how long ago it ended, and a Clear link in the section's line). Its rows are the line the app uses for a call group, 30 pt high: the type as a chip, the title, the step it is on (or how it ended), its steps and its timer. Clear hides the finished ones of this view while the conversation stays open: it is a local dismissal, asked of no host and kept nowhere. The list scrolls when it is long.

Tapping a row opens the subagent view, as the row of the conversation did, and the capsule stays in the header while the view is open, counting what that subagent launched, so the person goes to another subagent from the list without going back to the conversation. The ‹ Back button, the title, the state pill and the subagent's Stop are as they are.

**The conversation.** It draws no subagent row, and neither does a subagent view for the subagents it launched: they are in the list of the view. It keeps the run line it has, "N subagents · Waiting for them…" while they run and how they ended after, one for each launch, and the session's sidebar row keeps its cyan ring while a subagent runs. The message box's Stop stops the turn and every subagent that runs; the list's Stop all stops the running subagents of the view only, and the subagent view keeps its own Stop for that one.

**What a subagent returned.** The host forwards the `summary` of the end notification in the subagent's `task` event, redacted and bounded as the main agent's messages are, and the app keeps it. For a subagent that completed, the subagent view shows it as a Result block after its work, folded when it is long; for one that failed, it shows the summary when the provider sent one and only "Failed" when not; for a stopped one it shows nothing, because the provider sends the title as the summary there.

**The Brief card.** What the subagent was given stops being a bubble that looks like the person's own message and becomes a glass card built on the existing card shell and `glassSurface`, pinned to the top of the subagent view while the subagent's work scrolls under it, with two lines until it is opened. The slice card of the Agent output tab opens the same view, so it wears the Brief card too; that is the only change that reaches the epic's side.

## Scope

1. The host forwards the `summary` of a subagent's end notification (completed, failed or stopped) in its `task` event, and stores it redacted and bounded.
2. The app decodes that `summary` and a subagent keeps it as what it returned.
3. A session's header has the Subagents segment from its first subagent on, and none before, and none in an epic's page.
4. The segment says how many subagents run now and how many finished; while any runs its icon is in the accent and the arc turns, and with nothing running it is grey with no arc.
5. A segment stays while it has finished subagents and goes when Clear hides the last; a failure with nothing running leaves a red dot.
6. Tapping the segment opens the Subagents list under it, and Esc or a tap outside closes it; the Processes segment opens its own list under itself.
7. A list row is one 30 pt line at every width, with the type, the title, the step or how it ended, the steps and the timer, cut and never wrapped.
8. A running row is tinted with Stop on hover and a finished one is dimmed with a check, a warning triangle or a stop square, its duration and how long ago.
9. A view lists only the subagents it launched: the conversation, the main agent's; a subagent's view, its own; nothing is nested.
10. The list has a Running section with Stop all and a Finished section with Clear.
11. Tapping a row opens the subagent view; the capsule stays in the header while it is open, with that subagent's own counts, and a tap on another row goes to that subagent.
12. A conversation draws no subagent row and keeps one run line for each run of calls that launched subagents, and a subagent view draws no row for the subagents it launched.
13. The subagent view shows a Result block for a subagent that completed, the summary of a failed one when there is one, and nothing for a stopped one.
14. The subagent view's brief is the Brief card: glass or flat by the person's Surfaces setting, the first card of the flow, scrolling with it (it was pinned at the top; under the header's blur that read as part of the header), two lines until opened; the slice card's subagent view shows it too.
15. The segment and every row read aloud what they are ("Subagents, 2 running, 3 finished"; a row by its type, title, step and steps), and no state depends on colour alone.
16. Every new word is a copy key in English and Spanish.

## Decisions

The host change is in the `task` case of `boundEvent` (`src/sessions/transcript.ts`): `summary` is cleaned and cut at `chatCaps.message`, like an assistant message, and the adapter's `task()` (`src/sessions/claude.ts`) reads `m.summary` for `completed`, `failed` and `stopped`. The event is stored as JSON, so there is no migration. The Swift `ChatEvent` gets `summary: String?`, and `Subagent` keeps it as `report`.

The model that builds the list lives in `CarrierCore/Chat` with no SwiftUI (`subagentsList(in:scope:)`): a subagent is the main agent's when it is in a `ToolGroup` of `chatFeed` and a subagent's when its `parentCallId` is that subagent's call (one whose launcher the events do not show is the main agent's); the list is in start order, split into the running ones and the finished ones, the last to end first, with the counts of the segment (`BackgroundCounts`).

The header's capsule (`SessionHeaderCluster`) and the popovers are views of `Carrier/Features/Chat` placed by `windowHeaderTrailing` (`PanelHeader.swift`), in the place the worktree pill has, and the pill keeps its place. The capsule keeps the popovers' state and reads the shell itself, and the popover reads the window's height from the environment: the header is built by `PanelView.body`, which must not depend on the window's size (see [the app shell](../macos/app-shell.md)). The subagent view keeps its header and adds the button to it. The Brief card replaces `BriefBubble` in `SubagentView.swift`, which the slice card's view uses too.

The order of the sections (running by start, finished by end) is a call of this spec and not of the person; it changes in one place.

Testing seams, by story:

- 1: `transcript.test.ts` (`boundEvent` with a `task` event that carries a secret and a long summary) and the recorded-session test of `claude.test.ts`, which already feeds `docs/research/chat-spike/claude-subagents.fixture.jsonl` through the adapter and reads the events; it asserts the `summary` on the completed and the stopped ones.
- 2: `ChatConversationTests` decode the golden `Tests/Fixtures/chat-events-subagents.json`, which gets a `summary` on the completed subagent.
- 3, 4, 5: the list model, in a `CarrierCoreTests/Chat` file, driven with the same events `SubagentRowTests` builds (`chatFeed` of `task` events); the counts running and finished, the rules of when a segment is there, and `SubagentsButtonTests` for what the capsule draws in each state.
- 6, 11: `WindowShellTests`, which already covers `subagents` and `subagentHeader`, for the button staying while a view is open and the list closing; the popover's tap and Esc are looked at under `--fixture`, as the app's other popovers are.
- 7, 8: `SubagentRowTests` style, an `ImageRenderer` height at 480, 560 and 900 pt for each state and a very long title.
- 9, 10: the list model with a nested subagent in the main agent's scope and in its launcher's, a launcher the events do not show, the order of the sections and Clear (`ConversationModel.clearFinishedSubagents`); `SubagentsListViewTests` for the sections.
- 12: `FeedRowTests` and `ChatConversationTests`: `chatFeed` of the subagents fixture gives one run line for each launch and no subagent row.
- 13: `ChatConversationTests` (`subagentWork` carries the result of a completed one and not of a stopped one) and `SubagentRowTests` style for the block's height when folded.
- 14: no test of its own beyond the view's height, because `glassSurface` is already covered; it is looked at under `--fixture` in glass and flat, in dark and light.
- 15, 16: `ChatSpanishTests` for the Spanish words, and the spoken labels asserted as strings like `Copy.chatSubagentSpoken` is.

The change to the app follows the macOS UI procedure: read [ui](../ui.md), build, open the fixture with three subagents in parallel, one that ends and one that never ends, and look at every state before updating [chat](../macos/chat.md) (which describes the rows and the view as they are today), [ui](../ui.md) and the Changelog, which CI checks.

## Out of scope

The Agent output tab, the slice card, the Carrier section and the epic's header: the person will review that experience apart and wants to change all of it, so this work touches the epic's side only through the subagent view that the slice card opens (the Brief card). No Subagents button or list for an epic.

Writing to a subagent: the view stays read only.

A name for a launch on the screen, and any colour, avatar or monogram for a subagent.

A Stop all, and anything that stops subagents from the list (Stop stays in the subagent view and in the message box).

## Open questions

None. The end notification of a failed subagent carries a `summary` like the completed one's, as the recording in [chat-subagent-failed](../research/chat-subagent-failed.md) shows; the failed subagent's block shows it, and "Failed" alone when the provider sends nothing.

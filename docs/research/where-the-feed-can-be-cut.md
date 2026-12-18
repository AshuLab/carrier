# Where the feed can be cut

The feed of a conversation (`chatFeed`) can be made in pieces and joined, and the result is the feed of all the events, if the pieces are cut at the messages of the person where the rule below allows and the feed carries one value across each cut.
This is the spike behind the open question of [the epic](../specs/sessions-that-open-fast.md) ("Whether the feed of a stretch is the same as the feed of the whole transcript").
It changes no behavior of the app; its test is `macos/Tests/CarrierCoreTests/Chat/FeedCutTests.swift`, which holds the rule as `mayCut` and the carried value as `carry` so the slice that makes older parts once can lift them.
Written on 2026-12-14, from the code of `ChatFeed.swift` at that date.

## The answer

- **The rule.**
  A feed may be cut before a message of the person (a top-level `user` event, not the first event) when the turn before it has ended and no subagent is still running.
  The turn has ended when the last event of the turn before the cut is a `turn_end`: the turn is its `user`, `assistant`, `reasoning`, `tool_start`, `tool_end`, `approval`, `approval_answered`, `compact`, `error` and `turn_end` events, and not a `notice`, a `step`, a `process`, a `task` or anything made inside a subagent (`parentCallId`).
  No subagent runs when `runningTasks` of the events before the cut is empty.
  With nothing before the cut but notices and steps, the cut is allowed.
- **What a cut carries.**
  One value: the context the last turn ended with, which a `/clear` says it freed (`FeedRow.cleared(freed:)`).
  Everything else the feed keeps from turn to turn is reset by the message of the person or by the turn's end, so it is empty at an allowed cut.
- **The proof.**
  On every golden conversation of `Tests/Fixtures` (the 18 `chat-events-*.json`), for every way of cutting at the messages of the person into two and into three pieces, in four askings (working or not, no approval waiting or all of them, a message being written or not), the rows, the fork points, the mentions, the processes that ended, `runningTasks` and `subagentsList` of the joined pieces are equal to those of the whole.
  The goldens are tidy, so the rule forbids none of their cuts, and every one is equal.
  The forbidden cuts are in conversations the test makes of events, each of which differs when cut where the rule says it must not.
- **The one that was not equal.**
  Only a `/clear` after a turn that said its context (`chat-events-everything.json`, before event 51): made apart, its row says it freed nothing.
  Every other cut of every golden was equal with nothing carried.

## Why the pieces are equal

`chatFeed` is one pass over the events with state.
Cut at a message of the person, the state of the second piece starts empty, and it is empty in the whole at that point too, except for what is named below.

| State of the pass | At an allowed cut |
|---|---|
| `held`, thoughts waiting for a call | Released by the `user` event itself (`release()`). |
| `turnStart` | Set again by the `user` event. |
| `going`, the calls still going | Stopped by the `turn_end` the rule asks for (a call that ended later is an orphan end in both). |
| `reaching`, the calls that reach another session | The same. |
| `polls`, the `delegate_wait` calls not ended | The same. A poll answer is no longer drawn (what came back is the answer row, an event of its own), so no card before a cut waits for it. |
| `subagents`, `launching`, `nested` | Each subagent lives in one stretch because none runs at the cut; `launching` and `nested` come from the task events, which are all inside one piece. |
| `asked`, approvals that can still be answered | The host drops what a turn waits for when the turn ends (`sessions.ts`, `live.approvals.clear()`), and an answer to an approval that is not pending is refused (`answer` in `claude.ts`), so no `approval_answered` comes after the `turn_end`. |
| `rows.last`, the row a call or a thought joins | The `user` row is the last, so the first call of the piece opens its row, as in the whole. |
| `lastContext` | Not empty: carried, below. |

The things derived from the events beside the feed follow the same way: `forkPoints` forgets its answer at each `user` event, `rowMentions` and `endedProcesses` look at one event at a time (the processes that ended are joined newest piece first, each once), `runningTasks` is empty before the cut, and `subagentsList` finds each subagent in one piece.
The pieces do not depend on whether the session works, on what waits for an approval, or on the message being written: at an allowed cut nothing of the older pieces is running, and `streaming` only adds the last row of the last piece.

## Where a cut changes the feed

Each is a case of the test, cut at the message the rule forbids.

1. **A subagent the turn left running, ended by a later turn.**
   The subagent goes on from events after its turn ended (the host says so: "the SDK answers a subagent that ended after the turn did", `sessions.ts`).
   Cut before the next message, the first piece shows it running forever and the second drops its `task` events, because the call that launched it is not in the piece.
   The rule forbids it: a subagent runs at the cut.
2. **A subagent that never ended, in a session that is not working.**
   The whole stops it at the time of the last event of the transcript; a first piece stops it at its own last event.
   The rule forbids every cut after it, so the pieces after a dead subagent are never made apart.
   That is a cost of the rule, not of the feed: one subagent the host lost (a crash) keeps the whole transcript after it as one piece.
3. **A message of the person in the middle of a turn.**
   The host delivers a message another session sent when it can, so a `user` event can come between a `tool_start` and its `tool_end`.
   Cut there, the end of the call has no start in its piece and is drawn as a call of its own.
   The rule forbids it: the last event of the turn before the cut is not a `turn_end`.
   The same cut is forbidden for a turn that has no end at all (the host died), and for two messages in a row.
4. **A `/clear` after the turns of another piece.**
   Allowed; it needs the carried context, below.

## What has to cross the cut

Two values cross: the context, below, and the answer rows that still wait for an event (`AnswerState`).

The answer rows (`HandBack.Reading`): a row says whether this chat has the answer from the events after it, a `wake` owed, the `notice` of the end with or without `waited`, a wait that answers, or a message of the person that is the button's message.
Those events can come after a cut, so a piece cannot say its own rows.
The rule does not wait for them (a transcript with one answer left unread would never be sealed again): `answerReadings` runs over the events of each piece, starting from the open answers the piece before ended with, and says the reading of each row the events touch, by the id of its row; `makeFeed` reads the rows of the joined pieces again with it, in one pass over the rows.
What crosses is the sessions still owed, the ones held by a wait and the ones offered, and a wait never crosses: the turn before a cut has ended, which answers them all.
`FeedCutTests` holds it: on every cut, the joined rows read again are those of the whole, and left as each piece said them they are not.

The context the last turn ended with, as `lastContext` keeps it in `chatFeed`: set by a `turn_end` that says its context, set to what a `compact` left (a failed one changed nothing), and emptied by a `/clear`.
It is read off the rows of the piece, not off the events: the last `.turnEnd` row with a context, or a `.compacted` row with no error, or a `.cleared` row.
A piece that says none (a turn with no context) passes the value on unchanged, which `theContextCrossesAPieceThatSaysNone` checks with three pieces.

Nothing else crosses besides these two.
A piece does not need the rows of the piece before it, nor its ids: the id of a row is `e<event id>`, made from the event alone.

## What the slice that applies it has to decide

- **How `chatFeed` takes the carried value.**
  It has no input for it, and the test patches the `.cleared` rows of each piece after the feed is made.
  A `contextBefore` input and the context the pass ends with as a result are the least change; the test's `carry` is the specification of what they hold.
- **The first piece of a window that starts at the tail.**
  A read from the end starts at any event.
  Starting the first piece at the first message of the person in it, the rows equal the end of the whole's, except a `/clear` before any turn of the window, which cannot know the context and has two ways out: read back to the turn before it, or draw it with no figure.
  Events of the window before its first message belong to the older part, which is drawn when it is read.
- **Checking the cut when older events are read.**
  The rule looks at the events before the cut, so a cut at the start of the window is confirmed when the older stretch is read, up to its last `turn_end` and to the start of every subagent not ended.
  Until then the window's first piece stays as it is, and the older stretch is joined to it if the rule forbids the cut.
- **What the host promises.**
  That a `turn_end` clears what waits for an approval, and that a subagent's events end with a `completed`, `failed` or `stopped`.
  The test does not break these; if the host changes them the case "a late answer" or "a late event of an ended subagent" is not covered.
- **Not measured.**
  How often a real transcript has a subagent that never ended or a message in the middle of a turn, and so how long the last piece gets.
  The goldens forbid none.

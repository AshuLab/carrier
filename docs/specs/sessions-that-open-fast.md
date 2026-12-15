# Sessions that open fast

Status: spec

## Problem

A person who works in sessions inside the app feels it slow everywhere: opening a session they never saw, going back to one they just left, and using a long one, where the whole interface feels heavier while the agent writes.
It is the same on this Mac's service and on a remote host.
Carrier is new and the person has already had more than 200 archived sessions, with much more traffic expected, so a cost that grows with the length of a transcript, or with the number of sessions, only gets worse.

None of it is measured yet; what follows is from reading the code, and the first slice measures it.
The measurements it asked for are in [sessions opening and use](../research/sessions-opening-and-use.md).
The reading shows two different costs.

Opening: the app reads a session from its first event, 200 at a time, one request after the other, and draws nothing until the last arrives (`ConversationModel.round`); nothing is kept between two openings, because each selection builds a new model (`PanelView` mounts the conversation with `.id(key)`); and once loaded the view waits about 370 ms on purpose, scrolling to the end three times before it fades the feed in, because rows of different heights are measured as they appear.
The largest session on the author's machine has 2,520 events (13 requests); the service has no way to ask for the end of a transcript.

Using: every change to a session rebuilds the whole feed from every event (the baseline of #1115 measured one new event in 5,005 as 5,006 units of work, and two tests already mark it as a known issue), the markdown of a message is parsed and laid out twice each time its row is evaluated with nothing remembered, and the conversation view is evaluated again for every change of the model, over every row.

We will know it is fixed when, on the long-transcript fixture (`--fixture-long-transcript`, 3,500 events), opening a session with its events in the cache draws its end in 100 ms or less from the click and without one (from the service's tail) in 300 ms or less, and when one new event or one streamed update in a session of 5,000 events costs the main thread about 8 ms or less, and that cost does not grow with the length of the history.

## Solution

Four tracks, ordered by what the first slice measures.

### Measure

Signposts for the time from the selection to the end drawn, for the body of the conversation view and for each step of a round, run on the long-transcript fixture and on a transcript of 5,000 events; and the cost of the sessions list with 200 sessions next to a busy `events`, because both run in the service's one synchronous loop.
The numbers are written to `docs/research/` next to the baseline of #1115.
They decide whether the cache or the feed comes first.

### The service

The service answers any stretch of a transcript ([0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)): before an id or from the end, between two times, by kinds, with a limit in bytes as well as in events, and it says whether there is more before and which database it is.
`events` and the reader the sessions MCP shares get the same filters, so an agent can find a place in a long session by time or by an event, and the MCP read offers them in its own words.
The `protocol` number rises, and the forward-only read and the reply as they were are replaced: Carrier keeps no compatibility between versions.

A read is made light, because the person feels every streamed update.
Today each read answers the whole text of the message being written (up to 64,000 characters, ten times a second, so the bytes grow with the square of the message), plus the session's summary, the options, the commands and a hash of them, even when nothing is new.
The reply sends only what the client does not have: the new end of the message being written (the client says how much it holds, and gets the whole when the message is another one), and the summary and the lists only when they changed.
The notice and pull of [0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) stands.

The one event the service takes back, the message of another session that could not be delivered (`deliver` in `sessions.ts`), is no longer taken back after it was stored: it is stored after the send succeeds, or the removal is told to the client, whichever the code allows without changing the order of the events.

### The cache

The app keeps a session cache on disk ([0094](../adr/sessions/0094-the-app-keeps-each-sessions-events-on-disk-as-the-service-sent-them-and-the-service-stays-the-authority.md)): one file of events per session, in the app's caches folder under a folder named after the database and the format, one unbroken stretch that grows at its ends.
A session enters the cache when the person opens it or the app follows it, and leaves when it is not in the list of sessions, archived included (the clock deleted it, or the person did), checked at start and whenever the list changes, and only against a list the host actually answered: a host that is off, unreachable or slow says nothing about its sessions, and its cache stays.
A host removed in Settings takes its cache folder with it.
For a remote host the files are content that was not on this Mac before, so the folder and its files are readable by the person alone, in the caches folder that backups leave out, with the excluded-from-backup flag set on every save.
A file is replaced atomically from a temporary one on the same volume.
It has no limit of its own.
The service is still the only authority, and a cache that is missing is filled again.

A file is written from the decoded event (`ChatEvent` is `Codable`), not from the raw line, so the format number of the folder changes with any change of its keys, and a test that holds the list of keys fails when one changes without it.
The reads, writes and rewrites of one session's file go through one actor, off the main thread, and the events of one read are written together.

Opening reads the tail from the cache, about 60 events, makes the rows of those alone and draws, with no loading row; and in the same moment asks the service only for what follows the last event it has (no request at all when the cursor the subscription returns is that one).
Scrolling up reads more from the cache, and then asks the service for what is before the first event it has.
A session with no cache asks the service for its tail, draws it and keeps it.
Events of a followed session are added to its file as they arrive, whether or not its view is open.
Today only an open conversation is followed (at most 50 per host), so following in the background is new: the app follows the sessions its list says are working or waiting for an approval, and the one open, and reads each once more when it stops, to catch its end; an idle session brings nothing and is caught up at opening with one light read after its last event.

### The feed

The main thread only shows: decoding, reading and writing the cache and making the rows happen off it (`chatFeed` is `nonisolated`, takes and returns values), and the main thread swaps in the rows that came out.
The models stay on the main actor and are not actors.
The feed is made for a stretch of events and not for all of them: the newest part is made again on each change, and older parts are made once and cut at the messages of the person.
Each message that can change has its own observable state, so a streamed update runs one row's body and not the feed's, and what a row keeps lives in the model.
A row is one view, not a `switch` at the top of its body as `FeedRowView` has now.
The model of the conversation is made once and not on every pass of its parent, and a change of the options or the commands that changed nothing does not evaluate the view.
The markdown of a message that ended is remembered by its text, and its height by row and width, so a row is not parsed or laid out twice; the message still being written is the only one made again on each update.

The end is kept by row and not by offset, and the wait of 370 ms goes if the end can be kept in place without it.
The scroll to the end and the fade respect Reduce Motion, which the conversation does not do today.
What is native today must not be lost: selecting and copying text across rows, find, VoiceOver on a long conversation and the scroll indicators; they are checked by hand on every slice that touches the list.

### The text

The text of the conversation moves to TextKit 2 ([0096](../adr/app/0096-the-text-of-the-conversation-is-drawn-with-textkit-2-and-the-apps-own-layout-fragments.md)), with the app's own layout fragments drawing what `ChipLayoutManager` draws today (the rounded boxes of inline code and links, the boxes of code blocks with their language and chevron, the lit link under the pointer, the ornaments a copy leaves out), the height of a message read from its layout once and kept by row and width, and no use of `layoutManager` anywhere.
The first slice of this track is a prototype of one message with every kind of chip and block that shows the same drawing, selection and copy before the rest is ported.

## Scope

1. A developer sees, for a run of the app on the long-transcript fixture, the time from selecting a session to its end drawn, the evaluations of the conversation's body, and each step of a round, and the cost of the sessions list with 200 sessions; the figures are written to `docs/research/`.
2. A client asks the service for the newest events of a session, or for the events before an id, and gets them in order with whether there are older ones.
3. A client or an agent asks for the events of a session between two times, or of some kinds, and gets only those.
4. A page of events is cut at a size in bytes, so a page of long messages does not grow without limit.
5. The service says which database it is, the same for as long as `sessions.db` lives and another for a new one.
6. While a message is being written, each read answers only the new end of it, and the summary and the lists only when they changed.
7. A message another session sent that could not be delivered is never seen by a client and then taken back.
8. An agent reads another session through the sessions MCP from a time or from a kind and from the end, and not only from the beginning.
9. An app and a service of different protocols say which side to update, and the protocol rises with this change.
10. A person opens a session they saw before and its end is drawn from the Mac, without waiting for the service, and the service is asked only for what came after.
11. A person opens a session never seen and its tail is drawn from the service's tail, in one request, and kept.
12. A person scrolls up and the older events come from the cache, and from the service when the cache has no more.
13. A session that is working, or waits for an approval, in the background keeps its events on disk as they arrive, so it is complete when the person comes.
14. The cache of a session goes when the session leaves the list the host answered, whether by the clock or by the person, and is kept when the host did not answer; a removed host takes its cache with it.
15. The cache is private to the person, outside backups, and a cache of another format or of another database is dropped and not converted.
16. One new event or one streamed update costs work in proportion to the newest part of the conversation and not to its history, off the main thread.
17. The feed of a stretch of events is the same as the feed of the whole transcript on every golden conversation.
18. A streamed update runs the body of one row.
19. A message that ended is not parsed or laid out again when its row comes back or the width stays.
20. Opening a conversation shows its end in place without the wait of 370 ms, and the scroll and the fade respect Reduce Motion.
21. The text of a message is drawn and measured with TextKit 2, looks the same and selects and copies the same as before, and is laid out once.

## Decisions

- The service's reads: [0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md).
  The cache: [0094](../adr/sessions/0094-the-app-keeps-each-sessions-events-on-disk-as-the-service-sent-them-and-the-service-stays-the-authority.md).
  The text engine: [0096](../adr/app/0096-the-text-of-the-conversation-is-drawn-with-textkit-2-and-the-apps-own-layout-fragments.md).
  The notice and pull of [0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) stands.
- The cache is files, one per session, and not SQLite, GRDB or SwiftData; there is no copy in memory beyond what the open conversation holds, and no cache of rows, which depend on live state.
- The scope of the work is the service (`src/sessions/`) and the app (`macos/`), in the same epic.
  The service's changes ship in the same release as the app's, because nothing is kept for an older version.
- Each stretch of the cache is checked by the ids of the events, not by their count: an event of another session between two of this one makes the ids skip, which is not a gap.
- Testing seams, per story:
  - Story 1: no tests, the signposts are the measurement; the figures are the result.
    `ConversationModel.feedWork` already counts work in tests.
  - Stories 2 to 5 and 7: the service's request seam, as `server.test.ts` and `sessions.test.ts` already drive it with `events` requests against a fake runner (`fake.ts`); story 5 in `db.test.ts`.
  - Story 6: the same seam, with a fake runner that streams text between two reads.
  - Story 8: the sessions MCP's tool handler, as `mcp.test.ts` drives it.
  - Story 9: `protocolMatch` in the app's tests and the hello in `server.test.ts`.
  - Stories 10 to 13: `ScriptedHost` and `ConversationModel` in `ChatConversationTests`, with the cache folder a temporary one given to the store; `FixtureServer` answers the new requests, since it pages `events` like the service and the app's smoke runs use it.
  - Stories 14 and 15: the cache store's own interface (append, tail, before, reconcile with a list) on a temporary folder: file permissions, the backup flag, the format and the keys of `ChatEvent`.
  - Story 16: the `withKnownIssue` tests of `ChatConversationTests` become plain tests of `feedWork`.
  - Story 17: a test of `chatFeed` over the golden conversations of `Tests/Fixtures`, comparing the whole transcript with its stretches.
  - Story 18: the model's observation (`withObservationTracking`) over a streamed update.
  - Story 19: a count of the parses in the markdown memory.
  - Story 20: no tests, it is a view: the fixture's smoke run and a check by hand with the conversation view, as `macos-ui-change` lays out.
  - Story 21: the prototype and the port are checked by the screens of the macOS UI procedure and by a test that the view has a text layout manager and no `layoutManager`.

## Out of scope

The speed of the sessions list: it is measured in the first slice, and if it weighs on the service it becomes its own ticket in this epic.
A size limit for the cache, and a setting for it beyond emptying it.
Searching inside the cache.
Making the markdown of the message being written incremental.
Compacting or summarising transcripts in the service.
Changing how often the app reads when it is told of a change ([0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) stands).
Any way back for an older app or service.

## Open questions

These need evidence, not another conversation; each is a prototype or a measurement that the first slices produce.

- Where the time goes, in what proportion: the requests, the decoding, the feed, the layout and the wait of 370 ms in opening; the feed, the markdown and the evaluation of the view in using.
  Slice 1 answers it and orders the cache and the feed tracks.
- Whether the feed of a stretch is the same as the feed of the whole transcript.
  The feed carries state across turns (subagents that go on after a turn ended, the processes that ended, the points a fork can be made at, the context of the last turn), so a cut in the wrong place can drop or repeat a row.
  A prototype on the golden conversations settles where it can be cut.
- Whether SwiftUI's `LazyVStack` can reach the targets.
  Its rows not yet made have only estimated heights, Apple has no chat-list API, and a forum thread reports that on iOS 27 `scrollTo` stops short with variable heights and that rows added at the top move the view, which is not known to apply on macOS and is the case of scrolling up.
  If `defaultScrollAnchor(.bottom)`, remembered heights and a shorter window are not enough, the conversation needs an AppKit list (`NSTableView`, where the app owns the height of each row).
  A prototype on the long-transcript fixture shows it before that big change is taken.
- How the TextKit 2 move is made: one text view per message, or one layout shared and reused for its height, at 5,000 events; and whether every drawing of today (a box that follows a wrapped line, a code block's box behind all its lines, the hover and the selection over them) can be made with layout fragments with the same result.
  The prototype of the text track settles both.
- Whether the sessions list slows `events` in the service with 200 sessions.
  Slice 1 measures it.

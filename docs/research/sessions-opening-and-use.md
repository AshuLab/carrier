# Where the time goes when a session opens and is used

Numbers for the epic "Sessions that open fast" (#1902), taken with the signposts of its first slice (#1903), so that the cache, feed and text tracks are ordered by evidence and each can show a before and an after.
It changes no behavior; it adds signposts, three fixture flags and two scripts.
Every figure is one machine and a few runs (three for opening, one for using); read them as orders of magnitude, not as decimals.
It sits next to [the baseline of #1115](macos-performance-baseline.md).

## The answer

- **Before the cache (the measurements this document was written from), opening a session of 3,500 events took about 1.06 s from its view's task to its end drawn; one of 5,005 took about 1.3 s.**
  Both are over the epic's goal of 300 ms without a cache and 100 ms with one.
  The answers below describe that opening.
- **After the epic's cache and tail reads, the same 3,500-event fixture opens in about 650 to 750 ms, with or without a file in the cache.**
  The figures are 718, 748 and 774 ms with the tail from the service and 717, 760 and 745 ms with the cache filled ([the description of #1932](https://github.com/AshuLab/carrier/pull/1932)), and 649 and 674 ms for the end shown in the two runs of the app in [LazyVStack or NSTableView](lazyvstack-or-nstableview.md).
  What remains is the view's own wait of 370 ms before the fade and its first layout, which the view slices and that spike address; the cache saves the request, not that.
- **Three things share the time, in this order of size: the wait the view adds on purpose and the SwiftUI work around it (about 60%), the requests (about 20%), and the first draw of the view after the data is there (about 20%).**
  The feed, the markdown and the evaluation of the view are each 1% or less of an opening.
- **The requests grow with the history, one page of 200 events at a time: 18 pages for 3,500 events, 26 for 5,005, about 10 ms a page in the app and about 1 ms of that in the service.**
  The rest of a page is the app: the decoding (1 to 2 ms) and the main thread, which every `await` of the round goes back to while the view lays out.
- **Using a session costs the main thread about 9 to 11 ms a round that brings events, at 3,500 and at 5,005 events.**
  The feed is about a third of it (3 to 5 ms) and the rest of what the round derives from the events (fork points, ended processes, subagents, times, mentions) is the other two thirds; the view's own measured work (body, rows, markdown) adds less than 1 ms.
  The epic's goal for one new event is 8 ms or less.
- **The sessions list with 200 sessions costs the service about 52 ms, in a straight line: 15 ms for 50 sessions, 25 for 100, 52 for 200, 97 for 400.**
  It does slow `events`: the service answers one request at a time, so an `events` page asked while a list runs waits for it.
  Alone a page takes 1 ms; with a list every second, one page in about 9,000 waits (up to 60 to 125 ms) and the 95th percentile stays at 2 to 3 ms; with lists back to back the 95th percentile of a page is 50 to 105 ms, about one list.
  The list is the cost to take down, not the pages.

## How it was measured

- Machine: Mac14,13 (Apple M2 Max), macOS 27.2.1, Node 26.12.
  The Mac was in use by other work: the load average was 3 to 5 during the app runs and 5 to 10 during the service runs.
  A first run of the list measurement during a Swift build (load average 24 to 36) gave 244 ms for the 200 sessions where the same run after it gave 52 ms, so every figure here is a quiet-ish one and not a floor.
- App: a dev build (`./build-app.sh`, a release build of "Carrier Dev") of this branch, on the fixture of the app with the long conversation (`--fixture --fixture-long-transcript`), the sessions service being the app's own fake one.
  The fake service answers a page in 3 to 45 ms and builds each answer from an array it walks again at each request, so the time of the requests here is an upper bound for what a real service takes; the service's own time is in the second table.
- Opening: three recordings of 44 s each for 3,500 events (500 rounds) and three for 5,005 (715 rounds), with `--fixture-open-session`, which selects the first conversation four seconds after the launch.
  The interval is the `session open` signpost: it begins in the conversation view's task and ends when the view is told it is in place (`positioned`), which is the start of the 180 ms fade that shows it; the fade is not in the figure.
- Using: one recording of 134 s for each size, with `--fixture-long-chat-grows`, which adds one event a second at the end of the conversation.
  The app was behind other windows, so it read every few seconds and each round brought the events added since the last; six rounds with events in each run.
- Service: `scripts/measure-sessions-list.ts`, which writes a `sessions.db` into a scratch Carrier folder (200 sessions, the first with 5,005 events and the others with 21, each with its turns), starts the real service on it in its own process and asks it over its socket from two clients.

## Opening

Median of three runs, in milliseconds, from the start of `session open`.

| Step | 3,500 events | 5,005 events | Signposts |
|---|---|---|---|
| Whole opening | 1,063 | 1,306 | `session open` |
| The round: the requests, the decoding and the feed | 201 (19%) | 278 (21%) | `conversation poll`, of which `events request` 191 and 266, `reply decode` 29 and 39, `chat feed` 2 and 3, `round derive` 6 and 8 |
| From the round's end to the view saying it is loaded | 202 (19%) | 206 (16%) | `session loaded` |
| From loaded to the first scroll to the end | 212 (20%) | 328 (25%) | `session open scrolled` |
| From the first scroll to the end drawn: the three sleeps of 0, 90 and 220 ms, two more scrolls and 60 ms | 442 (42%) | 500 (38%) | `session open scrolled`, `session open` |

- **The requests**: 18 and 26 pages in a row, each waiting for the one before.
  `events request` is the time of a page as the round sees it, decoding included; `reply decode` inside it is 1.5 ms a page, and `reply envelope` (reading the three fields every reply is dispatched by) 0.1 ms.
  The main thread is the one that asks and the one that receives, so the requests are slower while the view is being drawn than they would be alone.
- **The wait of 370 ms** is 0 + 90 + 220 + 60 ms of sleeps in `ConversationView`; the timers and the main thread make the last step 440 to 500 ms.
  This is the part of the opening that does not depend on what the session holds, and the largest single piece.
- **The view's own work is small**: `conversation body` ran 5 or 6 times, 0.2 to 0.4 ms each; `conversation rows` (what the rows are derived from) the same; `markdown` 11 times, 5 to 6 ms in all.
  What takes the time between the data and the end is SwiftUI laying the lazy stack out, which no signpost of ours sees: a one second sample of the main thread around that moment found it busy a little over half of the time, in AppKit's and SwiftUI's display cycle and layout (`NSHostingView.layout`); the sample was not read further than that.
  That layout work grew from 212 to 328 ms when the events went from 3,500 to 5,005 (rows 2,000 and 2,860), which is the one place the opening grows with the history apart from the requests.
- **The feed is not the opening's cost**: building it takes 2 ms at 3,500 events and 3 ms at 5,005, and everything the round derives from the events (`round derive`, the feed included) 6 and 8 ms.

## Using

A round that brings new events, as it runs on the main thread, in milliseconds (the median of six rounds):

| | 3,500 events | 5,005 events |
|---|---|---|
| `round derive`: everything made of the events after they are in | 11.0 | 8.8 |
| of it, `chat feed` | 4.6 | 3.1 |
| `conversation body` (once a round, about) | 0.3 | 0.4 |
| `conversation rows` | 0.1 | 0.2 |
| `markdown`, each evaluation | 0.2 | 0.2 |

- Six rounds are too few to tell 3,500 from 5,005 events: the figures cross, and what the baseline of #1115 counted (one new event in 5,005 is 5,006 units of work) is the better statement of how the feed grows.
  What these say is the size of the cost today: about 9 to 11 ms of the model's work a round, before the view has drawn anything, against the 8 ms the epic aims at for the whole update.
- The model's work is split by the signposts as follows: the feed about a third of `round derive`, and the other steps (`forkPoints`, `endedProcesses`, `rebuildSubagents`, the times and the mentions, each a pass over every event) the rest.
  A track that only makes the feed incremental leaves about two thirds of this cost where it is.
- `markdown` was evaluated 140 times in each 120 s run and took 0.2 ms each, with a longest of 12 ms in the 5,005 run.
  The signpost counts every evaluation of the run, those the lazy stack made on its own included, so it cannot say how many a round causes.
- Not measured: the layout SwiftUI does after a change, and a streamed update of the message in progress (the fixture adds whole events).

## The main thread's cost of a change

Since the feed is made off the main thread (#1917), the main thread's part of a change is `apply`, which assigns what the pass made (signpost `feed apply`).
The fixture app holds only the newest events of a session since the cache (#1914), so 5,000 held events are reached only by scrolling up; the cost is measured in-process on a model that holds the long-chat fixture, as a test that prints its figures and asserts nothing about time.
It makes 30 changes (one event each) at 700, 5,005 and 10,010 events held, and times `apply` and, for comparison, the whole feed and the passes beside it that the main thread made before #1917:

```sh
cd macos
CARRIER_MEASURE_FEED=1 swift test -c release -Xswiftc -enable-testing --filter theMainThreadsCostOfAChange   # prints the lines "FEEDCOST ..."
```

Release build, 30 changes each (the models hold 730, 5,035 and 10,040 events at the end), milliseconds, load average about 11 from other work on the Mac:

| Events held | `apply`, median | `apply`, max | Whole feed and passes on the main thread (before #1917), median | max |
|---|---|---|---|---|
| 700 | 0.007 | 0.011 | 1.09 | 1.18 |
| 5,005 | 0.011 | 0.018 | 7.77 | 8.20 |
| 10,010 | 0.015 | 0.034 | 15.41 | 16.43 |

`-c release` is the build the app ships; without it the times are about ten times larger.
`apply` grew with the history at first (0.02, 0.06 and 0.11 ms in debug at 700, 5,005 and 10,010 events) because the thread that assigned the new rows and tables freed the old ones, work that grows with their size; now another thread frees them.
What is left of the growth (0.007 to 0.015 ms) is the size of the tables the model replaces, and 500 times below the 8 ms the epic aims at.

## The body of the conversation for a streamed update

Before #1918 the conversation view read the whole feed in its body, so each change of the model evaluated it again, and a streamed update is a change of the feed: the text of the message being written is a row.
`--fixture-long-chat-streams` (with `--fixture-long-transcript`) writes a message of the agent at the end of the long conversation, a word every 100 ms and a notice of the sessions service after each, as the service does; it becomes an event at 3,000 characters and the next one begins.
The signposts count what the view does for it: `conversation body` and `conversation rows` (the conversation's body), `markdown` (the body of the row that draws the message being written) and the `ConversationModel init` events.

The conversation of 5,005 events (`--fixture-long-chat-rounds 715`), 42 s of streaming after the opening, a release build, the counts of the app's own process (a recording also holds the other Carrier processes of the Mac, which `--process` does not tell apart: filter by the process id):

| | Before (the epic at #1917), two runs | After |
|---|---|---|
| Polls that changed something (a streamed update each) | 324 and 340 | 320 |
| `conversation body` evaluated | 330 and 349 | 9 |
| `conversation rows` evaluated | 330 and 349 | 9 |
| `markdown`, the row that draws the message being written | 22 and 22 | 342 (one for each update; median 1.14 ms) |
| `ConversationModel init` in the run | 4 and 5 | 1 |
| `feed apply`, median | 0.055 ms | 0.042 ms |

- **The body of the conversation went from once for each update to nine times in 42 s** (the opening, the message being stored and the next one beginning); what runs for an update is the body of the one row that draws the message.
- **The `markdown` count is not comparable**: on this fixture the end of the conversation is out of view after the opening in both builds, and before the change the row that was not on screen was not evaluated while the conversation's body was.
  Now its body is evaluated for each update because it observes its own text, on screen or not, 1.1 ms each at the length of this message (up to 3,000 characters): the markdown of a message being written is still parsed whole on each update, which the spec leaves out of scope.
- **The model is made once**: the extra models before were passes of the parent's body (three in the first 130 ms of the opening).
- The same measure for one new event is the `grows` flag as before; a new event changes the rows, so it still evaluates the conversation's body once.

```sh
cd macos
./build-app.sh
xcrun xctrace record --instrument os_signpost --all-processes --time-limit 50s --output /tmp/streams.trace &
sleep 4
perl -e '$SIG{PIPE}="IGNORE"; exec @ARGV' ./Carrier.app/Contents/MacOS/Carrier --fixture --fixture-long-transcript \
  --fixture-long-chat-rounds 715 --fixture-long-chat-streams --fixture-open-session &
APP=$!; sleep 42; kill $APP; wait
scripts/signpost-summary.py /tmp/streams.trace --process Carrier --after "session open"   # count the rows `conversation body`, `markdown` and the events
```

## The sessions list next to `events`

Service in its own process on a scratch Carrier folder, 200 sessions (the first with 5,005 events), the median of three runs of `scripts/measure-sessions-list.ts`, in milliseconds.
A page is 200 events read in order, from the first, as the app opens a session.

| | p50 | p95 | longest |
|---|---|---|---|
| `events`, a page, alone | 1.0 | 1.5 | 3 |
| `list`, 200 sessions, alone | 52 | 98 | 160 to 250 |
| `events`, a page, with a `list` every second | 0.9 | 2.7 | 64 to 125 |
| `list`, while pages are read back to back | 56 | 95 | 95 to 170 |
| `events`, a page, with `list` back to back | 1.4 | 60 | 97 to 160 |
| `list`, asked back to back with the pages | 55 | 116 | 111 to 182 |

How `list` grows, alone, 100 requests each: 50 sessions 15 ms, 100 sessions 25 ms, 200 sessions 52 ms, 400 sessions 97 ms (median).

- The list does slow `events`, and by about one list each time they meet: the service runs a request to its end before it reads the next one, and `list` reads, for each session, its last message, its turns and its row (about 0.25 ms a session).
  The cost is in the list, not in the events.
- Next to an app that asks for the list about once every few seconds, a person reading a long session meets it in about one page of 9,000, which waits up to 60 to 125 ms.
  Several clients (a second window, a remote host's app, the sessions MCP) that ask for the list in turn bring it closer to the back-to-back rows.
- The list has no pages or window: 400 sessions are 97 ms of the service's loop at each ask.
  The spec says that if the list weighs on the service it becomes its own ticket in this epic; this is the evidence for that ticket.

## What decides the order

- **Opening is mostly not the requests, and not the feed.**
  The wait of 370 ms and the first draw of the view are about 60% of an opening at both sizes, the requests about 20%.
  A cache with events on disk removes the requests (about 20%, growing with the history); it does not touch the rest, which is why the goal of 100 ms needs the wait and the layout to go too (the end in place without the wait, a window of rows and not the whole feed).
  So the feed windows and the wait come with the cache, not after it.
- **Using is the model's work per round.**
  The feed is the largest single piece of it and a third of it; a feed that carries its state across rounds is the first part, and the passes over the events that sit beside it are the second.
- **The text engine's track (TextKit 2) is not supported by these figures for opening or for using**: `markdown` is 0.5% of an opening and under 1 ms of a round.
  Its case is the layout, which this measure does not split by what the layout is of.
- **The list is its own ticket**, as above.
  Done in #1944 (2027-01-01): most of the time went into building the same queries again for each session, so they are prepared once.
  With the same script on a quiet Mac, 200 sessions went from 65 to 8.5 ms and 400 from 130 to 16 ms, and the 95th percentile of an `events` page with lists back to back from 66 to 8 ms.

## To repeat it

Build the app and record it, in one command so that the app is stopped by its own process id (the app dies under `--fixture` without SIGPIPE ignored, see [Measuring performance](../../macos/README.md#measuring-performance)).
Only one `xctrace` recording can run on a Mac at a time: another session's recording makes it fail with `could not lock kperf`, and a trace with no `Carrier` in it means that.

```sh
cd macos
./build-app.sh
xcrun xctrace record --instrument os_signpost --all-processes --time-limit 44s --output /tmp/open.trace &
sleep 4
perl -e '$SIG{PIPE}="IGNORE"; exec @ARGV' ./Carrier.app/Contents/MacOS/Carrier --fixture --fixture-long-transcript \
  --fixture-long-chat-rounds 500 --fixture-long-chat-grows --fixture-open-session &
APP=$!; sleep 38; kill $APP; wait
scripts/signpost-summary.py /tmp/open.trace --process Carrier --from "session open"    # the opening, in order
scripts/signpost-summary.py /tmp/open.trace --process Carrier --after "session open"   # what follows: the rounds
```

`--fixture-long-chat-rounds 715` is 5,005 events and 500 is 3,500.
For the rounds, record 134 s (`--time-limit 134s`, `sleep 126`) and read `--after`.
`--process Carrier` also takes "Carrier Dev"'s recording, as the name contains it; the script keeps only the subsystem `dev.ashulab.carrier*`.

The service, on a scratch folder under `/tmp/carrier.*` (the script refuses any other):

```sh
D=$(mktemp -d /tmp/carrier.XXXXXX)
CARRIER_HOME=$D node scripts/measure-sessions-list.ts 200     # the number of sessions, then optionally the events of the long one (5005)
rm -rf "$D"
```

It starts the service as a child process and stops it by its process id when it ends.

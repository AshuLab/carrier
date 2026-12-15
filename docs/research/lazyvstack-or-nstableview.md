# LazyVStack or NSTableView for the conversation

The conversation's list can stay on SwiftUI's `LazyVStack` or move to an `NSTableView` whose row heights belong to the app.
This is the spike behind the open question of the epic "Sessions that open fast" (#1902) about the list, and the ticket #1920.
It changes nothing in the app; the prototype is a SwiftPM package in [lazyvstack-or-nstableview/](lazyvstack-or-nstableview/), outside `macos/`, so `swift build` and `swift test` in `macos/` do not see it.
Written on 2026-12-15, on one machine (Mac14,13, Apple M2 Max, macOS 27.2.1, Swift 6.4.2) that was busy with other work: the load average read 5.8 at the start of the benchmark, 6 to 9 while it ran, 8.9 at the end of the sweep and 7 to 17 around the runs of the app; two orphan `swiftpm-testing-helper` processes of another lane took 125% to 150% of a core each the whole time.
Read the figures as orders of magnitude and ratios.
Every figure below is from the second full run of the scripts on that day (`results.txt`, `sweeps.txt`, `real-app-logs/`); where the first run, made the same morning, disagreed, the text says so.

## The answer

- **Speed is not what decides it: both lists draw the end in 33 to 65 ms when the list holds a window of the last rows, and the table also with every row.**
  With a window of 100 rows, a lazy stack puts the end in view in 49 to 50 ms (median of 13 sets of rows) and the table in 48 to 65 ms; with every row of a 5,000-event session (2,860 rows) in the list the lazy stack takes 142 ms and the table 65 ms.
  Remembered heights take a lazy stack with a window to 33 to 37 ms.
  The 100 ms and 300 ms targets of the epic are then about when the rows arrive, not about the list: in the app, without the wait, the end is in view in the same millisecond the rows come in (332, 322 and 320 ms after the view's task, which is when the fixture's request answers).
- **The lazy stack did not always put the end in view, and no recipe tried made it always.**
  With `defaultScrollAnchor(.bottom)` alone, in 84 openings (56 of the benchmark, 28 of the sweep) 2 left the window blank (the last rows never made, the view at the stack's estimate of its end; a picture of the window shows nothing drawn): the same set of rows (seed 4) with a window of 100, both times.
  Today's recipe (the anchor and three scrolls) fails on the same set; four other recipes (one or three scrolls to the end with no anchor, `scrollPosition(id:anchor:)` on the last row with and without the default anchor) failed in 1 to 7 of 14 sets, and the scroll recipes changed from one run to the next (they failed on other sets the first time).
  The table put the end in view in all 44 openings (16 of the benchmark, 28 of the sweep), on the first frame, because the heights at the end are measured before it is shown.
- **Scrolling up while older rows are added at the top can be kept in place on both, and not with today's code.**
  `scrollPosition(id:anchor: .top)` kept the row in view where it was to within half a point across 2,200 frames of scrolling and six pages of 100 older rows; the app's own `scrollTo(id:anchor:)` after the change (as `readOlder` does) leaves the view off by 916 to 1,211 points at the worst and by 22 points at the end of it, for about 640 ms after each page; with nothing, it ends 1,389 points away.
  The table keeps it to the point by construction (the offset moves by what the rows above change in the same pass): 0.0 points off in 2,296 frames, both runs.
  The report of the iOS thread (rows added at the top move the view) is real on this macOS for the way the app does it today, and does not hold for `scrollPosition(id:)`.
- **A streamed update, memory and the scroll indicators are the same on both**: 4.7 ms (lazy stack) and 5.3 ms (table) of the main thread at the median for an update of a message of 4,000 characters, 43 MB on both, and the system's scroller on both.
  The cost is the text laid out again, which is the text track's.
- **Recommendation: the AppKit list**, behind a gate on the app's real rows, with one reason and one caveat.
  The reason is the blank opening: a conversation that opens blank on one set of rows in fourteen is a defect that the wait of 370 ms does not hide (the three scrolls do not fix it) and no recipe fixed, while the table owns the position and has no estimate to be wrong about.
  The caveat is that the prototype has not met the app's real rows, a resize, a row that changes height or the app's animations, and a lazy stack with `scrollPosition(id:)` and a window is the cheaper path if one blank set in fourteen turns out not to happen on real rows; the first slices below settle that on the real rows before the list is replaced.

## How it was measured

- **Rows.**
  Made-up and the same for both lists and every run: a bubble of the person, a card of tool calls, a message of the agent (an `NSTextView` over TextKit 2, as `MarkdownText` is), a block of code and a notice, each a SwiftUI view (`RowView`) with 14 points under it.
  Two profiles: `fixture` is the long-transcript fixture's shape (a short message, two tool calls, a short answer, over and over: rows of nearly one height) and `varied` is rows of every length (a message of 1 to 10 paragraphs, 1 to 8 tool calls, 3 to 40 lines of code), where an estimated height is most wrong.
  The 3,500 and 5,000 events of the fixture are 2,000 and 2,860 rows, as in [sessions opening and use](sessions-opening-and-use.md); 14 sets of `varied` rows are made with seeds 1 to 13 and 42.
- **The SwiftUI list**: a `ScrollView` with a `LazyVStack` (or a `VStack`), `scrollTargetLayout()` and `defaultScrollAnchor(.bottom)`; the options are in `SwiftUIOptions` (scrolls to the end after the opening, `.frame(height:)` from remembered heights, a window of the last rows, the way the view is kept when rows are put in front).
- **The AppKit list** (`AppKitList.swift`, about 190 lines): an `NSScrollView` and a view-based `NSTableView` of `NSHostingView` cells holding the same `RowView`, with `heightOfRow` answering from heights kept by row and width.
  At opening it measures the rows that fill two views from the end (a hosting controller that is only measured, 0.3 to 0.5 ms a row) and gives the rest the mean of those; on each scroll it measures the rows of one view above and below that have no height, and when the heights above the first visible row change it puts the view back on that row in the same pass; rows put in front take the estimate and the view is kept on its row the same way.
- **The probe** (`Probe.swift`) looks at the list after every turn of the main run loop, after Core Animation has committed it (an observer of the highest order), so each sample is a frame that could be seen: the offset, the height of the content, whether the last row was made, and where one chosen row is.
  *End in view* is the first sample with the last row made and the bottom of the content at the bottom of the view within a point; *stable* is where the last unbroken run of such samples begins (in every run counted here they were the same sample: nothing left the end after it came).
  The times are from the moment the list is made and given its rows (the click), in a window of 1,000 by 720 points in front on this Mac's display.
  The main thread's busy time is what lies between the run loop waking and sleeping.
  Scrolling is the window's own scroll wheel path, 48 points every 16 ms, and a page of rows is added when the view is within 40 points of the top.
- **The app** (`real-app-logs/`, `real-app.patch`): a copy of this branch's tree outside the repository (`git archive`), `ConversationView.swift` patched with `real-app.patch` to log the scroll geometry and to open without the wait (`SPIKE_OPEN=nowait`: `positioned` at once) or after one `scrollTo` (`SPIKE_OPEN=scroll1`), built with `build-app.sh` (a dev build) and run on the fixture with `--fixture --fixture-long-transcript --fixture-long-chat-rounds 500|715 --fixture-open-session` and `CARRIER_HOME` on a scratch folder.
  500 rounds are 3,500 events and 715 are 5,005.
  Each run is a launch of its own that lasts 14 seconds, and the app is stopped by its process id.

## The app opens without the wait

The patch removes the sleeps and the three scrolls; the view shows the feed as soon as the model says it is loaded.
Times from the view's task, in milliseconds, in `real-app-logs/`; the rows come at about 250 to 330 ms because that is when the fixture's request answers (the model has them 15 to 70 ms after the open starts once the cache of #1914 has them, which the fixture does not have).
The end is in place when the offset plus the height of the view is the content's height minus 60, the message box's inset (offset 2,955 at 3,920 points of content for the tail page).

| Run | The rows are in | The end in view | After that |
|---|---|---|---|
| Today, 3,500 events, run a | 295 (hidden) | 346, shown at 674 | at 847 the view goes to the top of the older rows and stays there, 3,480 points from the end, for the 7 seconds that follow |
| Today, 3,500 events, run b | 204 (hidden) | 293, shown at 649 | at 830 the same jump, 3,480 points from the end at 1,062 ms |
| Today, 5,005 events | 629 | 1,115 | the view is at the top at 750 ms and moves up and down until 880 ms, then goes to the end by 1,072 to 1,115 ms and stays |
| Without the wait, 3,500 events, two runs | 332 and 322 | 333 and 322, in the same millisecond | stays |
| Without the wait, 5,005 events | 320 | 320 | stays |
| One `scrollTo` before showing, 3,500 events, run a | 255 | 256, past the end by 140 points | at 390 it is at the top and at 864 it is 3,480 points from the end |
| One `scrollTo` before showing, 3,500 events, run b | 305 | 357 | stays |

- **The wait was not what kept the end in place**: without it the end is in view when the first rows are, and one `scrollTo` is not reliable (one run of two ended far from the end).
  The 370 ms wait (and the fade it hides the movement with) is what the table can drop, and a lazy stack too when it has a window.
- **Today's build leaves the end for the top of the stretch it read, on its own, in 2 of 3 runs here.**
  `readOlder` is called when `positioned` becomes true, whether or not the person is at the top, and it scrolls to the first row of what it had (the oldest) after the older events are read; the jumps at 830 and 847 ms come about 180 ms after `positioned` and match that, though the log does not name the caller.
  In the runs without the wait it did not happen: `positioned` turned true while the rows were still empty, so `readOlder` found no row to stay on and did not run.
  The first run of this spike, on the same code and the same fixture, saw the end kept in the two runs of 3,500 events and lost in the run of 5,005, so the cause is a race, not a rule; it does not depend on the list and is the first slice below.
- `loaded` is true with no rows (`loaded rows=0` in the logs), so today the 370 ms start on an empty list and the rows come in during it.

## Opening

Median ms from the click to the end in view (`varied` rows: 13 sets for the lazy stack with every row and with a window of 100; the other lazy recipes, the plain `VStack` of 100 rows and the table 3 sets), the end in view on the first frame in every run that is counted.
The fixture's profile was one run of each and gave the same order (2,860 rows: lazy stack with every row 138 ms, with a window of 100 48 ms; table 54 and 80 ms).

| List | 2,000 rows (3,500 events) | 2,860 rows (5,005 events) |
|---|---|---|
| Lazy stack, every row, `defaultScrollAnchor(.bottom)` | 112 | 142 |
| The same plus the three scrolls to the end of today | 114 | 139 |
| The same with remembered heights (`.frame(height:)`) | 100 | 123 |
| Lazy stack, a window of 100 rows | 50 | 49 (12 of 13 sets opened) |
| The same with remembered heights | 33 | 37 |
| Plain `VStack`, a window of 100 rows | 149 | 173 |
| Plain `VStack`, a window of 20, 30 and 50 rows | | 66, 77 and 105 (14 sets each, all opened) |
| Table, every row | 55 | 65 |
| Table, a window of 100 rows | 48 | 65 |

- Remembered heights take 10 to 20 ms off a lazy stack with a window and cost memory: 153 to 165 MB against 31 MB at 2,860 rows, the measuring pass included (it was not freed in the prototype), so they are not worth it by themselves.
  They do not fix the blank set either: seed 4 with a window of 100 and remembered heights stayed blank in 3 of 3 runs (151 MB).
- A plain `VStack` opens every set (14 of 14 at each window) and costs about 3 ms a row; it is not a candidate, because the work of an update would grow with the window (the first run of this spike had one run of a streamed update in it, 7.9 ms at 100 rows and 14.5 at 300, that was not repeated and is not a figure of this document).
- The table's 48 to 65 ms is mostly the hosting views of the 10 cells it makes; a window does not change it much because it measures only the rows at the end in both.
- The cost of knowing a height, on 600 rows in a hosting controller, three runs of each profile: 0.3 to 0.5 ms a row at the median (a message 0.7 to 1.1, a card of tools 0.3 to 0.4, a bubble 0.2), 0.8 to 1.9 at the 95th percentile; the shared TextKit 2 layout reads a message in 0.1 to 0.8 ms with no view, which is what the text track's heights would take off a table's measuring.

## Does the end stay in place

14 sets of `varied` rows, 2,860 rows each, each opened by the recipe in a process of its own (`sweep.sh`, `sweeps.txt`); a set where the end never came is a window that stayed blank (the picture of the window for seed 4 with the anchor alone and a window of 100 shows nothing drawn).

| Recipe | Window of 100 rows | Every row |
|---|---|---|
| `defaultScrollAnchor(.bottom)` alone | 13 of 14 (seed 4) | 14 of 14 |
| The same and three scrolls to the end (today) | 13 of 14 (seed 4) | 14 of 14 |
| Three scrolls, no anchor | 12 of 14 (seeds 12, 13) | 11 of 14 (seeds 2, 10, 13) |
| One scroll, no anchor | 13 of 14 (seed 12) | 11 of 14 (seeds 2, 4, 10) |
| `scrollPosition(id: last, anchor: .bottom)`, no default anchor | 10 of 14 (seeds 4, 10, 12, 13) | 12 of 14 (seeds 12, 42) |
| The same and the default anchor | 7 of 14 | 7 of 14 |
| Table | 14 of 14 | 14 of 14 |

- The recipes with the anchor alone and with `scrollPosition(id:)` failed on the same sets in both runs of the day; the recipes of explicit scrolls did not (the first run had three scrolls with a window failing none and with every row failing seeds 2 and 13; one scroll with every row failing seeds 2, 10 and 13), so a scroll is a race with the layout and its rate is between 0 and 3 of 14.
- The set that fails with the anchor depends on the set of rows and on the window: seed 4 fails with a window of 100 and not with every row.
  The rows that fail end in short rows (three bubbles, notices and one-line cards after tall ones), but the cause was not found.
  With SwiftUI `Text` for the messages instead of the text view (`SPIKE_PLAIN=1`), seed 4 with a window of 100 opened in one run, so the text view may be part of it; this was not followed.
- The fixture's rows (the same height nearly always) opened in every run, which is why the long-transcript fixture does not show it.

## Scrolling up while older rows are added

Six pages of 100 rows put in front of a window of 100, the view scrolled to within 40 points of the top each time, 2,860 rows made up, two runs of each.
*Off* is how far the row that was in view moves when the page is added, measured on every frame for 500 ms; the two figures of a cell are the two runs.

| Way of keeping the view | Largest move | Move at the end | Frames off by more than 1.5 points (per page, median) | Longest turn of the main thread | Memory |
|---|---|---|---|---|---|
| Nothing | 1,389 pt, 1,389 pt | 1,389 pt, 1,389 pt | 140 and 141 | 15 ms, 14 ms | 39 and 41 MB |
| `scrollTo(id:anchor: .top)` after the change (the app's `readOlder`) | 1,211 pt, 916 pt | 22 pt, 22 pt | 176 and 177, about 640 ms | 23 ms, 22 ms | 51 and 47 MB |
| `scrollPosition(id:anchor: .top)` | 0.4 pt, 0.3 pt | 0.4 pt, 0.3 pt | 0 | 12 ms, 12 ms | 62 and 58 MB |
| Table, the offset moved by the rows put in | 0.0 pt, 0.0 pt | 0.0 pt, 0.0 pt | 0 | 21 ms, 21 ms | 59 and 42 MB |

- With nothing, the scroll stopped after 386 frames (the view was thrown to the top of the new rows and the scroll went on from there); with the other three the 700 rows were scrolled through (2,200 frames for the lazy stack, 2,296 for the table) and the content did not move by anything but the scroll: no frame where the rows in view moved 8 points or more away from the others' movement.
  The estimate of the heights of rows not yet made did not show as a jump on a lazy stack here.
- The table's longest turn (21 ms) is the page being put in and its rows measured on the main thread; the 12 ms of the lazy stack is the same page made by SwiftUI.
  Neither misses a frame badly, and the table's can be moved off the main thread (the heights of a page are known before it is put in).

## A streamed update

A message of the agent at the end that grows by about 40 characters every 25 ms for 100 updates (from 700 to 4,100 characters), the end kept in view, the main thread's busy time for each update.
Twelve runs of the lazy stack (a window of 100 or every row, with and without an explicit scroll to the end: the anchor alone follows the growth, 0 frames off the end) and six of the table; the figures are the median of the runs' medians, 95th percentiles and longest turns.

| | median | 95th percentile | longest turn (median of runs, and the largest of any run) |
|---|---|---|---|
| Lazy stack | 4.7 ms | 6.0 ms | 14.8 ms, 17.7 ms |
| Table | 5.3 ms | 7.4 ms | 15.0 ms, 15.4 ms |

The row is one `NSTextView` that takes the whole text again each time; its cost is the text's, and the table adds 0.5 to 0.6 ms to read the row's height again.
It does not grow with the rows in the list (every row against a window of 100: the same).

## What the system sees

The prototype's accessibility tree and scroller, read from the program (not heard with VoiceOver, and not tried by hand: this job has no way to run VoiceOver).

| | Lazy stack | Table |
|---|---|---|
| Accessibility elements under the scroll view, with 2,860 rows | 8 (the rows made only) | 2,869, of them 2,860 rows of the table (109 and 100 with a window of 100) |
| The system's scroller | yes, overlay style | yes, overlay style |
| Selecting text and copying | within one message (each is a text view) | within one message |
| Find (⌘F) | the text view that has focus | the text view that has focus |

- The last two rows are from reading the code (`MarkdownView.swift`), not from running them in the prototype.
- Selecting across messages is **not** something today's list does: each message is an `NSTextView` of its own (`MarkdownText`) and a drag stays in the one it began in, whichever list holds it.
  A table does not change that, nor does it give a find over the whole conversation; both would be the app's own, over the model's rows, and are not part of this choice.
- A table tells the system its row count and rows, so VoiceOver's rotor and "row 1,200 of 2,860" should exist for the whole conversation, and a lazy stack tells only the rows it made.
  Whether that reads better is for a person with VoiceOver on the real list, which the second slice below does.

## Not tried

- The app's real rows (`FeedRowView`: tool cards that fold, code blocks, tables, a footer on hover) in either list outside the opening above; the prototype's rows are made up.
- The width of the window changing: the table keeps heights by row and width and the code measures again, but resizing was not run; a lazy stack lays out again by itself.
- A row that changes height by itself (a tool card that unfolds): a hosting cell has to tell the table (`noteHeightOfRows`), which the prototype does only for the message being written.
- The app's animations (a row that comes in from the bottom and fades), the timeline at the edge (which rows are in view, and jump to a turn), the message box over the list (the scroll view's inset), Reduce Motion.
- A person's scroll with momentum and the trackpad: the scroll here is the wheel's events at a steady pace.
- VoiceOver, selecting and copying, and find on the table were not run by hand (see above).
- The iOS thread's report of `scrollTo` stopping short with variable heights: `scrollTo(edge: .bottom)` did not stop short here in the recipes with the anchor, it was the placement of the rows that failed.

## Recommendation

Replace the conversation's `ScrollView` and `LazyVStack` with an AppKit list, keeping every row a SwiftUI view in a hosting cell (so `FeedRowView` and what is under it stay as they are), and take the 370 ms wait, the three scrolls and the fade's wait out with it.
The ticket's targets are not reached by the list alone: the rows have to arrive first (the cache of #1914 and the tail request), and the list then adds 50 to 65 ms and shows the end on the first frame.

What decides it is the blank opening (2 of 84 openings on the lazy stack with its best recipe, both on one set of rows; none of 44 on the table) and that the table owns the position: `scrollPosition(id:)` does keep a view in place, but it is a binding whose behaviour is Apple's to change, and the end of the list is the thing the person sees first on every open.
If one set in fourteen is judged not to happen on real rows, the lazy stack with a window of the last 100 rows, no scrolls and no wait, and `scrollPosition(id:anchor:)` for the older rows, reaches the same figures (49 ms, no drift) with far less to change, and the blank case would need a check after the first frame that makes the rows again.

Slices that would follow, in order:

1. **The view stays at the end when it opens** (SwiftUI, no list change): `readOlder` is not called when `positioned` turns true unless the view is at the top; today it moved the view to the oldest row in 2 of 3 runs above.
   Test: the model's `readOlder` is asked only at the top (a test of the condition); by hand, the opening log of the fixture does not leave the end.
2. **A gate on the real rows**: the table of the prototype opened on the app's own conversation (`FeedRowView`) with the fixture and with a long real session, the lazy stack's recipe next to it, 14 sets of rows each, the blank rate and the figures above measured again, with VoiceOver, selecting and find tried by hand; if the lazy stack does not go blank on the real rows, stop here and take the lazy stack's path.
3. **`ConversationList`, the table**: a representable that hosts the rows, opens on the tail with exact heights from the end and an estimate for the rest, follows new output (`model.scrolls`), reports at the end and at the top, jumps to the latest and to a turn, leaves room for the message box, and replaces the `ScrollView`, the three scrolls, the sleeps, the opacity and `ScrollState`'s position.
   Test: the height cache by row and width and the anchor arithmetic (what the view's offset becomes when heights above change or rows are put in front) as plain functions; by hand and by the smoke run, the opening and the end.
4. **Older rows put in front** with the first visible row kept, and `readOlder` on it, replacing `scrollTo(id:)`; the heights of a page measured off the main thread before it is put in.
   Test: the anchor arithmetic with pages of different heights; by hand, scroll up through 5,000 events.
5. **Rows that change** and a window that changes: a tool card or a block that unfolds, a message being written, a resize of the window; each tells the list its height changed and the view stays on its row.
   Test: the height cache invalidates by width; by hand, fold and unfold above and below the view, and resize.
6. **Motion**: the rows that come in, the cuts' entrances, the scroll to the end and Reduce Motion (as #1919 settled it), on the list's own animations.
7. **Heights from the text track**: a message's height from the shared TextKit 2 layout with no view (0.1 to 0.8 ms against 0.7 to 1.1), once the text track's slice 2 has landed.
8. **The checks by hand and the docs**: VoiceOver on a long conversation, the scroll indicators, selecting and copying in a message, find, the window's width; `docs/macos/` and `macos/AGENTS.md` say how the list works, and the lazy stack's code, `ScrollState` and the layout string of `ConversationView.layout` go.

## To repeat it

The package needs a logged-in desktop: each run opens a window of 1,000 by 720 points in front, and a run takes 3 to 60 seconds.
The benchmark took about 10 minutes and the sweep 7 on the machine above.

```sh
cd docs/research/lazyvstack-or-nstableview
./bench.sh            # opening, streaming, scrolling up, heights and the accessibility tree, into results.txt
./sweep.sh            # the 14 sets of rows by recipe, into sweeps.txt
python3 summarize.py results.txt
.build/release/SpikeList --list appkit --scenario open --rows 2860 --profile varied --seed 4 --window 100 --shot /tmp/open.png   # one run, and a picture of the window
```

`SpikeList --list swiftui|appkit --scenario open|stream|scrollup|measure|ax --rows N --profile fixture|varied [--seed n] [--window n]` and the options in `main.swift` (`--lazy`, `--anchor`, `--remember`, `--comp none|app|id`, `--scrolls`, `--start`, `--follow`) make one run and print one `RESULT` line.
`DUMP=1` prints the first frames of an opening, `ROWS=1` the last rows, `SPIKE_PLAIN=1` draws the messages with SwiftUI `Text`.
`.build/` is not kept in the repository (the folder's `.gitignore`).

The app's side, from the repository's root, in a copy of the tree outside it:

```sh
mkdir /tmp/appcopy && git archive HEAD | tar -x -C /tmp/appcopy
cp -R macos/terminal/Vendor/ghostty-vt.xcframework /tmp/appcopy/macos/terminal/Vendor/   # gitignored; sh macos/terminal/fetch-vt.sh makes it
cd /tmp/appcopy && patch -p1 < <repo>/docs/research/lazyvstack-or-nstableview/real-app.patch
cd macos && ./build-app.sh
SPIKE_OPEN=nowait SPIKE_LOG=/tmp/open.log CARRIER_HOME=/tmp/carrier-scratch perl -e '$SIG{PIPE}="IGNORE"; exec @ARGV' ./Carrier.app/Contents/MacOS/Carrier \
  --fixture --fixture-long-transcript --fixture-long-chat-rounds 500 --fixture-open-session &
APP=$!; sleep 14; kill $APP   # SPIKE_OPEN is nowait, scroll1 or left out (today's build)
```

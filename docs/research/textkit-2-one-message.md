# One message drawn with TextKit 2

A message of the conversation can be drawn, selected, copied and clicked with TextKit 2 and layout fragments of the app's own, the same as `MarkdownTextView` does today over TextKit 1, with two differences of four points and one of layering that are listed below.
This is the spike behind the text track of the epic "Sessions that open fast" (#1902) and the open question of [ADR 0096](../adr/app/0096-the-text-of-the-conversation-is-drawn-with-textkit-2-and-the-apps-own-layout-fragments.md) ("one text view per message, or one layout shared and reused for its height").
It changes nothing in the app; the prototype is a SwiftPM package in [textkit-2-one-message/](textkit-2-one-message/), outside `macos/`, so `swift build` and `swift test` in `macos/` do not see it.
Written on 2026-12-14, on one machine (Mac14,13, Apple M2 Max, macOS 27.2.1, Swift 6.4.2) that was busy with other work (load average 15 to 18 during the figures), so read them as orders of magnitude and ratios.

## The answer

- **The drawing matches.**
  On a message with every kind of content (a heading, inline code, a link, a file mention with its icon, a file named in code, a key, a box that wraps over two lines, bullets, a nested bullet, a number, a block of code with its language and chevron, a table of cells), the 11 boxes of chips are the same as today's to the hundredth of a point in x, y, width and height, at a width of 560 and of 320; the height of the message is the same (342 and 461 points) and the natural width of each of the 9 cells of the table is the same.
  Layout fragments of about 90 lines draw them (`ChipFragment` in `Tk2.swift`), and a 130 lines view around them selects, copies, answers clicks and lights the link under the pointer.
- **Selecting and copying give the same words.**
  Select all, a selection across paragraphs and a selection across the block of code each give the same string as today's view, both in `selectedWords` and in what `writeSelection(to:types:)` puts on a pasteboard, with the air around the boxes, the arrow of a link and the icon of a file left out.
  A click on a link and a click on a file mention reach `clicked(onLink:at:)` with the same URL as today.
- **The view stays on TextKit 2.**
  It reports a text layout manager before and after all of that, and nothing in `Tk2.swift` names `layoutManager`.
  The check can fail: a control view that is asked for `layoutManager` once reports none afterwards, the fall back the ADR warns about.
- **Of the two ways of building it, the shared layout wins for the height, and neither is what makes a streamed update cheap.**
  Reading the height of 5,000 messages takes about 2.7 s with one layout that is given each message in turn and 5.2 s with a view per message (today's TextKit 1 takes 5.8 s), and the shared layout keeps about 1 MB where a view per message keeps 529 MB (today's 247 MB).
  A streamed update costs 3.4 to 3.6 ms at 10,000 characters and 55 to 65 ms at 72,000 when the whole text is set again, whichever engine, and 1.4 and 2.3 ms when only the end of the same text is replaced (TextKit 1 does that in 2.0 and 2.7), so the saving is in the way an update is made and not in the engine.
- **What this does not settle is the message box.**
  The message box (`PillTextView`, `CommandTextView`, `PasteAttachment`) is 11 of the 17 uses of `layoutManager` in the app, and it is editable text with a caret, pills and undo, which a message that is only read does not have.
  The recommendation below puts a spike before porting it.

## How it was built

The package has one executable, `SpikeTextKit2`, with these parts.

- `Content.swift` builds the attributed string the way `MarkdownStyle` and `CodeBlockStyle` do (the same attribute keys, fonts and air around a box), and the sample message of the pictures.
  Both engines draw the same string.
- `Today.swift` is `MarkdownTextView` and `ChipLayoutManager` copied from the app over TextKit 1, with the app's own types taken out and the boxes recorded, so the comparison is against today's code and not against a drawing of it.
- `Tk2.swift` is the prototype.
  `Tk2View` is `NSTextView(usingTextLayoutManager: true)` and is its own layout manager's delegate, which hands a `ChipFragment` (a subclass of `NSTextLayoutFragment`) to each paragraph that has a chip, a block or a label and the system's fragment to every other.
  `ChipFragment` draws, in `draw(at:in:)`, the block's box and the chips' boxes under `super.draw` and the opening line of a block over it, from the line fragments of its paragraph (`typographicBounds`, `glyphOrigin` and `locationForCharacter(at:)` give the same numbers `boundingRect` and `location(forGlyphAt:)` give in TextKit 1).
  A block is drawn a slice by each of its paragraphs, since each line of code is a paragraph: the first has the top corners, the last the bottom ones.
  Its `renderingSurfaceBounds` is widened to the width of the container, because a fragment is drawn clipped to it.
- `Checks.swift` (`check`) asserts what the ticket asks and prints the numbers below; `Scene.swift` and the `shot` command make the pictures; `Bench.swift` (`bench`) takes the figures.

To repeat it (`shots.sh` needs a logged-in desktop, the others do not):

```sh
cd docs/research/textkit-2-one-message
.build/release/SpikeTextKit2 check    # after: swift build -c release
./shots.sh
./bench.sh
```

## Side by side

Today's view (TextKit 1, `ChipLayoutManager`) is on the left and the prototype on the right.
The block of code is in the text here as the message box has it; in the conversation a block of code is a SwiftUI view (`CodeBlockView`) and stays one, and so does a table, whose cells are each a text of their own (the prototype draws them as that grid, and each is a view of the engine it shows).

![Light](textkit-2-one-message/light.png)
![Dark](textkit-2-one-message/dark.png)

The link under the pointer is lit on both (here the one a pointer moved over by a synthesized event, as `mouseMoved(with:)` gets it), and a selection is drawn on both:

![The link lit](textkit-2-one-message/hover-dark.png)
![A selection](textkit-2-one-message/select-dark.png)

## What `check` says

Both widths, the same lines; the first number is the width of the message in points.

| What | Today | TextKit 2 |
|---|---|---|
| Height of the message, 560 and 320 wide | 342 and 461 | 342 and 461 |
| Natural width of the 9 cells of the table | 23, 48, 34, 149, 97, 15, 142, 69, 10 | the same |
| Boxes of chips (inline code, link, key, file named in code) | 11 | 11, the largest difference in x, y, width or height 0.0 |
| Box of the block of code | 1, at y 206 and 106 tall (560 wide) | 5 slices that joined are at y 202 and 106 tall |
| Select all, copied | the words, no air, arrow or icon | the same string |
| Selection across paragraphs, and across the block of code | | the same string |
| Click on a link, on a file mention | `https://example.com/docs/sessions`, `carrier-file:///src/login/index.ts:9` | the same two |
| The link lit under the pointer, and off when it leaves | 1 box, then 0 | 1 box, then 0 |
| A text layout manager, before and after | | yes, yes |

The clicks are real `mouseDown(with:)` calls with a `mouseUp` already posted, which run the text view's own tracking loop to `clicked(onLink:at:)`; the pasteboard is a private one, never the person's.

## What differs

All of it was looked at in the pictures and measured in `check` and in the heights of the 5,000 messages of the next section.

- **A block of code sits 4 points higher, with the gap moved to the other side of it.**
  The line spacing of a paragraph (4 points in the sample) is added after each line in TextKit 1 and before each line in TextKit 2, so between a paragraph that has spacing and a block that has none, TextKit 2 has 4 points less above the block and 4 more below it.
  The text above and below keeps its place; the block and its box move up 4.
  Where the gap sits is stated in the style of the paragraph, so the port restates the block's space before (6 today) and nothing else moves; it was not tried here.
- **A message that ends in a block is 4 points shorter.**
  Of the 5,000 heights, 833 differ between the engines, every one of the messages that end with a block of code, by 4 points; the other 4,167 are the same to the point.
  It is the same cause, and a conversation message does not end in a block of this kind (its code blocks are views).
- **A selection is drawn under the boxes and not over them.**
  TextKit 1 draws the selection after the boxes, so a selected chip loses its box; TextKit 2 draws the selection in the text view and the fragments over it, so the boxes stay visible and tint the selection.
  A fragment cannot draw under the selection, so this cannot be made the same; it is not worse.
- **A selection over the opening line of a block shows its fence text on both, and the label of the language only on TextKit 2** (today's selection covers the label).
  What is copied is the same either way: the fences are in the text.
- The cost of a link lit or put out is one `needsDisplay` on the subviews of the text view, with no layout: the fragments read the state when they draw.
  Asking the layout manager to invalidate the paragraphs and lay the viewport out again did not redraw them, because the views of fragments already drawn are kept.

Not looked at: the pointing hand and the tooltip over a link (they need a pointer on a screen), the find bar, VoiceOver, drag of a selection, and the text in a scroll view (the prototype's views are not in one, so their viewport is all of the text).
The Reduce Motion and scroll items of the epic are about the list, not the text.

## The figures

Messages of six kinds (a line, a heading and a paragraph, the sample's parts, three paragraphs, six bullets, five paragraphs and a block), 5,000 of them, 3,557,000 characters (711 a message) and a mean height of 218 points at 640 points wide.
Each run is its own process, so the memory of one way is not in another; the figures are the median and range of three runs, in `bench.sh`.

| Way of building it, 5,000 messages | Open (all the heights known) | Memory kept | A row coming in |
|---|---|---|---|
| Today: TextKit 1, a view per message, a second layout for its height | 5,845 ms (5,672 to 6,296) | 247 MB (246 to 249) | |
| TextKit 2, a view per message measured by its own layout | 5,198 ms (5,074 to 5,794) | 529 MB (525 to 529) | |
| TextKit 2, one layout shared and given each message in turn | 2,677 ms (2,621 to 2,914) | 1 MB (0.2 KB a message) | 1.3 to 1.5 ms for the view of a row |

- **The shared layout is twice as fast as either and keeps nothing**, because what a view per message costs (a text view, a content storage, a layout manager and a container each, 108 KB for TextKit 2 and 51 KB for TextKit 1) is about half of the time and all of the memory.
  A message takes about 0.5 ms to lay out, so the whole of these 5,000 is 2.7 s of the main thread and cannot be paid at opening: the heights are asked for the stretch of the feed the epic draws first and for the rest as it comes into reach.
  The shared layout is one object that has one message at a time, so it is used from one place (the main actor, or one queue); that it can run off the main thread was not tried.
- **A view per message takes twice the memory in TextKit 2 that it does in TextKit 1**, which is the reason to realize a view only for the rows that are on screen, as the shared way does (a row coming in is a view made, given its text and laid out: 1.3 to 1.5 ms, mostly the text laid out a second time in its own layout).
- Heights of the three ways are the same to the point apart from the blocks at the end of a message (above).

A streamed update, 200 of them, adding about 40 characters each time to the last paragraph of a message that has the length shown, in milliseconds (median, 95th percentile, worst):

| How the update is made | 2,000 characters at the start (10,000 at the end) | 64,000 at the start (72,000 at the end) |
|---|---|---|
| Today: the text set again in the view, its height from a second layout | 3.6, 5.6, 6.0 | 55.2, 58.7, 60.3 |
| TextKit 2: the text set again, its height from the view's layout | 3.4, 4.5, 4.7 | 65.2, 69.6, 73.1 |
| TextKit 1: only the changed end replaced, its height from the view's layout | 2.0, 4.0, 4.1 | 2.7, 4.6, 5.0 |
| TextKit 2: only the changed end replaced, its height from the view's layout | 1.4, 2.5, 2.7 | 2.3, 3.5, 3.8 |

- Setting the whole text again lays all of it out again, so an update costs what the message weighs: 55 to 65 ms at the largest size the host sends (64,000 characters), ten times a second.
  Replacing the end of the text from the start of its last paragraph leaves what came before laid out, and the cost no longer grows with the message.
- That is true of TextKit 1 too (the third row), which is what an honest comparison needs: it is the way the update is made that costs, and today's `show(_:)` (the whole text, and a second layout for the height) is what the epic's goal of 8 ms meets.
  TextKit 2 is a little faster again here (1.4 against 2.0 ms, 2.3 against 2.7), which is within what the busy machine can move.
- The strings were made outside the timer: the markdown of the message being written is not incremental (out of scope in the spec), so a new string comes each time, and the way to find the end that changed is a comparison of its text from the start, which is part of the figure.

## Recommendation

Go on with ADR 0096: the drawing, the selection, the copy and the clicks of a conversation message are the same on TextKit 2, with fragments that are about 90 lines, and no step of it needs `layoutManager`.
Build it as one text view for each row that is on screen, with the height read once from one shared layout and kept by row and width, and with a streamed update that replaces the end of the text and not all of it.
The figures do not say TextKit 2 is faster than TextKit 1 for what this app does; they say the two costs the spec names (a second layout for each message, a whole text set again on each update) are gone with either, and the move to TextKit 2 is what the ADR chose it for: the engine Apple builds on.

The slices that port the rest, in this order:

1. **The text of a message on TextKit 2.**
   `MarkdownTextView` takes `Tk2View` and `ChipFragment` (chips, the lit link, the clicks, `selectedWords`), keeps the cells of tables and the code blocks as views, and drops `ChipLayoutManager` from the message's path.
   The test is the spec's: the view has a text layout manager, and a copy of a message has the words and none of what is only drawn (`MarkdownTextViewTests` already asks the second); the first view of the pictures is checked by hand as `macos-ui-change` lays out, in both schemes and at two widths, including a selection and the lit link.
   It replaces the `layoutManager!` of the one test that uses it.
2. **The height once.**
   One shared layout measures a message for a width, and the height is kept by row and width; `sizeThatFits` reads it and `fitting(width:)`, with its second layout, goes.
   The test is a count of the layouts a row asks (the spec's story 19).
3. **A streamed update replaces the end.**
   `show(_:)` finds the paragraph where the new text differs from the old and replaces from there, and the height is read from the view's own layout; `isEqual` over the whole text goes with it.
   The test is the cost of an update at two lengths, as `ConversationModel.feedWork` counts the feed's work.
4. **A spike of the message box on TextKit 2, then its port.**
   `PillTextView`, `CommandTextView`, `PillTextView+CodeBlocks` and `PasteAttachment` use `layoutManager` 11 times: to find the pill or the opening line of a block under a point, to invalidate glyphs, to measure the height of a command, and in an attachment cell whose draw method takes a layout manager (a TextKit 1 API).
   The prototype's block code (a box drawn a slice by each paragraph, the opening line drawn by the fragment, the same rectangles for the hit test) is the start of it, and what it does not cover is editing: the caret, a typed fence, an input method, undo and pills that are attachments.
   Until that is ported the app has a layout manager in the box and the spec's "no use of `layoutManager` anywhere" is not met; if the spike finds editing on TextKit 2 not ready, the box stays on TextKit 1 and the spec says so.
5. **`ChipLayoutManager` goes**, with the last use.

Two things for the slices above to carry: the block's space before is restated so it sits where it does today (4 points, above), and the link is lit by marking the views of the fragments and not by invalidating layout.

# 0096 - The text of the conversation is drawn with TextKit 2 and the app's own layout fragments

- Status: proposed
- Date: 2026-12-14

## Context

Every message of a conversation is drawn by `MarkdownTextView`, an `NSTextView` built over its own `NSTextStorage` and a `ChipLayoutManager`, a subclass of `NSLayoutManager`: TextKit 1. The subclass draws what `Text` cannot for text that can be selected: the rounded boxes of inline code and links, the boxes of code blocks with their language and chevron, the link lit under the pointer. Its height is found by copying the text into a second storage and layout manager and laying it out again (`fitting(width:)`), so each message is laid out twice.

TextKit 2 is the engine Apple builds its text performance work on. It lays out what is on screen and not the whole text, and it measures a text through its layout manager. It has no `drawBackground` to override: what is drawn around text is drawn by layout fragments the app supplies. A view that touches `layoutManager` goes back to TextKit 1 for good.

The first plan kept TextKit 1 and made its cost smaller (one layout, heights kept by row and width, the markdown remembered), leaving TextKit 2 for the case that measuring showed text layout to dominate. Diego chose to move to TextKit 2 now, for the long run: a native app that should be as fast as Apple's own.

## Decision

We draw the conversation's text with TextKit 2: `NSTextView` made over an `NSTextLayoutManager` and a content storage, with layout fragments of our own that draw the chips, the blocks of code, the lit link and the ornaments, and with the height of a message read from its layout once and kept by row and width.
No code of the app touches `layoutManager` or the layout manager of a container.
The move starts with a prototype of one message that holds every kind of chip and block, which must show the same drawing, selection and copy as today before the rest is ported, and it is not done until nothing a person has now is lost (selecting and copying across a message, link and file clicks, the cells of a table asking how wide they are).

## Alternatives considered

Keep TextKit 1 and make it cheaper. It is the least work and keeps the drawing that exists, but it stays on the engine Apple is not improving, and it keeps the cost of laying out every message in full.

`Text` with an `AttributedString`. It draws inline markdown but not blocks (headings, lists, code), and a person cannot select across it as they can in an `NSTextView`.

Drawing the text ourselves with Core Text. Full control and no engine, and also our own selection, accessibility, find and copy, which are what an `NSTextView` gives for nothing.

## Consequences

The drawing of the chips and blocks is written again, and it can differ from today's until the prototype matches it; this is the risk of the move and the reason for the prototype.

A message is laid out once, and the viewport-based layout leaves long messages (up to 64,000 characters) from being laid out in full to be measured.

The app depends on the API Apple is building on, and on nothing that the engine it leaves would need.

Apple gives no figures for the cost of a TextKit 2 view per message at thousands of rows, so the prototype measures that before the whole port.

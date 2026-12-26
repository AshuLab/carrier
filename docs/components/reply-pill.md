# ReplyPillView

## Purpose

Act on words selected in an answer (Mac).

## Parts

- Reply, Copy and ⋯.
- With no message box to write in (`reply` is nil), only Copy and ⋯.
- ⋯ is a slot, because its menu is AppKit's: the caller puts the label it is given (`ReplyPillMoreGlyph`) in its menu button.

`apple/Sources/CarrierUI/Composer/ReplyPillView.swift` draws it.
Which text it floats over, and where, is the app's (`ReplyPill` and `ReplyPillLayer` in `Features/Chat/ReplyQuote.swift`).

## Measures

- Buttons 26 tall, 3 of padding.
- A capsule of glass over a solid base, with a shadow, so the words read over the text and the selection behind it.

## Behaviour

- One at a time; typing, Esc or a click elsewhere drops it.

## Keys

None of its own: a key drops it.

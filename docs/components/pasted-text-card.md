# PastedTextCard

## Purpose

A paste over 2,000 characters, kept as a card where it was pasted.

## Parts

- `PastedTextCard(text:open:)`: the log tile, "Pasted text" over its characters, lines and tokens, and Expand or Collapse; open, the text under them.
  `open:` is for a caller that keeps what is open itself (the iPhone's feed, whose cells are reused).

`apple/Sources/CarrierUI/Composer/PastedTextCard.swift` draws it in the conversation, on the Mac and the iPhone.
In the Mac's field it is `PasteCell` (AppKit, `Carrier/Platform/PasteAttachment.swift`), which takes its measures from `PastedTextCard`, opens `PastedTextEditor` on a click and has a × that takes the card out.

## Measures

- 44 tall, 440 wide at most, tile 32, 5 before the tile.
- Open, the text scrolls in at most 220.

## Behaviour

- The whole head opens and closes it; the text can be selected.
- With Reduce Motion it opens with no movement.
- VoiceOver reads the head as a button that is expanded or collapsed.

## Keys

The head is a button: Tab and Space.

# Quote

## Purpose

What a message replies to.

## Parts

- `Quote(line:dismiss:)`, in the box: a bar in the accent, the words on one line and the × that lets go of them.
- `Quote(sent:jump:)`, over the sent words: the bar and up to two lines.
  With `jump` (Mac) it is a button on a wash of the accent that goes to where the words were taken from.
  Without it (iPhone) it is only read.

`apple/Sources/CarrierUI/Composer/Quote.swift` draws both.

## Measures

- Line: bar 3×16, 10 gap, 12.5 pt, × of the `mini` size.
- Sent: 8 gap, 12 pt with a click and 13 pt without; with a click, 10 and 6 of padding and radius `Tokens.Radius.tile`.

## Behaviour

- The wash is stronger under the pointer, and the pointer is the link's.
- VoiceOver reads "Quoted" and the words, and with a click what it does.

## Keys

The × and the sent quote with a click are buttons: Tab and Space.

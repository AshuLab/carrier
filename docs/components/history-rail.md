# HistoryRail

## Purpose

Where the person is in the messages they sent, while they walk back through them with ↑ and ↓ (Mac).

## Parts

- A column of ticks, one per message, oldest at the top; the shown one in the accent and longest, its neighbours shrinking as a bell.
- A word at its left that says how far back it is (`latest`, `3 back`).
- `HistoryRailNote`: the quiet line that says no message starts as the text does.

`apple/Sources/CarrierUI/Composer/HistoryRail.swift` draws both.
The walk's rules are `PromptRecall` in `CarrierCore`.

## Measures

- 18 wide, 76 tall, one tick each 8, ticks 7 to 18 long and 2.5 thick.
- It goes 10 left of the box; the caller offsets it.
- `roomForWord` (100) is what the word needs at the left of the box; with less the caller passes `wordFits: false`.

## Behaviour

- What does not fit scrolls inside the column and fades over 16 at each end, never over the first and last tick.
- The word goes after 1.5 s of rest, and the note after 1.6 s.
- `nudges` counted up gives a small nudge: there is no older message.
- With Reduce Motion it does not scroll or nudge.
- VoiceOver reads the word; it takes no clicks.

## Keys

| Key | Does |
|---|---|
| ↑ | Older |
| ↓ | Newer; past the newest the draft returns |

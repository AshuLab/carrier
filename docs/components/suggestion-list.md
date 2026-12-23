# SuggestionList

## Purpose

What `/` or `@` leads to, floating over the message box of an open session and of New session.
It never changes the height of the box.
In New session, the title or the subtitle that the list, or a notice floating there, covers in part is not drawn until it is gone (`isHalfCovered`).

## Parts

- Tabs by kind: All, Skills and Commands for `/`; All, Agents and Sessions for `@`.
- Rows: a mark, the name, what a command takes, and what it is, all in one line.
- The line that says nothing matches.
- The key hints, always in view.

`apple/Sources/CarrierUI/Rows/SuggestionList.swift` draws it from values and closures; the mark of a row is a slot.
Which tabs and rows there are, their order and the highlighted letters are decided in `apple/Sources/CarrierCore/Chat/Suggestions.swift`.

## Measures

- At most 560 wide and 280 tall, 8 over the box.
- Radius `Tokens.Radius.card`, padding 5.
- A row is 32 tall with a 22 mark, so about seven rows are in view.

## Behaviour

- Opens on a word that starts with `/` or `@`, also when nothing matches it.
- Stays closed during a walk through the messages sent, and for `/` in a box with no commands.
- Stays closed on a command that was sent and is still in the box (it was refused), until the word changes.
- The typed letters are highlighted in the name.
- With nothing typed after the symbol, the names taken last on this device come first (the last 20, kept between runs).
- Changing the tab or typing marks the first row again.
- VoiceOver is told the marked row.

## Keys

| Key | Does |
|---|---|
| ⇥, ⇧⇥ | Next and previous tab |
| ↑, ↓ | Move the mark |
| ↵ (the send key), click | Take the row; with no row, ↵ sends |
| esc | Close until the word changes |

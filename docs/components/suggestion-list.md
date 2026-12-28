# SuggestionList

## Purpose

What `/` or `@` leads to, floating over the message box of an open session and of New session.
It never changes the height of the box.
In New session, the title or the subtitle that the list, or a notice floating there, covers in part is not drawn until it is gone (`isHalfCovered`).

## Parts

- Tabs by kind: All, Skills and Commands for `/`; All, Agents and Sessions for `@`, and Hosts when the session's host can be given other hosts to use.
- Rows: a mark, the name, what a command takes, and what it is, all in one line (on the iPhone, what it is goes under the name).
- The line that says nothing matches.
- The key hints, always in view (Mac).

`apple/Sources/CarrierUI/Rows/SuggestionList.swift` draws it from values and closures; the mark of a row is a slot.
`SuggestionParts.swift` next to it makes a `Suggestion`'s row and mark for both apps.
Which tabs and rows there are, their order and the highlighted letters are decided in `apple/Sources/CarrierCore/Chat/Suggestions.swift`.

## Measures

- At most 560 wide and 280 tall, 8 over the box.
- Radius `Tokens.Radius.card`, padding 5.
- A row is 32 tall with a 22 mark, so about seven rows are in view.
- On the iPhone a row is 52 tall, with what it is under the name, and about four and a half rows are in view.

## Behaviour

- Opens on a word that starts with `/` or `@`, also when nothing matches it.
- Stays closed during a walk through the messages sent, and for `/` in a box with no commands.
- Stays closed on a command that was sent and is still in the box (it was refused), until the word changes.
- On the iPhone it is shown only while the field has the keyboard.
- The typed letters are highlighted in the name.
- With nothing typed after the symbol, the names taken last on this device come first (the last 20, kept between runs).
- A row that cannot be taken now (a host that does not answer) is listed dimmed: the keys pass over it, a click does nothing, and with no other row ↵ sends (`SuggestionRow.disabled`, `Suggestion.selectable`).
- Changing the tab or typing marks the first row again.
- VoiceOver is told the marked row; on the iPhone, how many rows there are, or that nothing matches.

## On the iPhone

It stands over the box in the chat and in a new session's chat.
A row grows with the text size, and the list shrinks to the room over the box.
In landscape it has no tabs, shows one row of one line, 30 tall and 4 over the box, and the box of a new session goes back to one row.
There it is not shown when that row does not fit over the box (an iPhone mini in an open session), nor with the accessibility text sizes.
A tap takes a row; no row is marked and there are no keys.
An agent picked there runs with its own model and reasoning: the tag has no panel.

## Keys

| Key | Does |
|---|---|
| ⇥ (can be changed) | Take the marked row; with no row, go to the next control |
| ⇧⇥ (can be changed) | Next tab, and from the last one the first |
| ↑, ↓ | Move the mark |
| ↵ (the send key), click | Take the row; with no row, ↵ sends |
| esc | Close until the word changes |

⇥ and ⇧⇥ are the defaults of two rows of [Settings › Keybindings](../macos/settings-app.md#keybindings), "Take the marked row of the / and @ list" and "Next tab of the / and @ list" (`ShortcutCommand.takeSuggestion` and `nextSuggestionTab`).
They act only while the list is open; with it closed, or once moved to other keys, ⇥ goes to the next control as anywhere.
The send key always takes the row as well, and is chosen in Settings › Chat.
The hints under the list name the keys as they are set and leave out a tab key that was removed, and with no rows the keys that need one (`suggestionKeys`).

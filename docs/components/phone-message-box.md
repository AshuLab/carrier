# PhoneMessageBox

## Purpose

The iPhone's one message box, of New session and of the chat: where a message is written and sent from.

## Parts

- A field that grows with what is written, up to eight lines, then it scrolls.
- [`SendButton`](send-button.md) at the right.
- `plus:` (the attach button), `agent:` (the agent button, told whether the box is on two rows) and `tray:` (what goes above the field: the tags of the hosts the message names and the files attached).
- A new session's chat passes `tall:` (two rows from the start, except in landscape) and, while its first message makes the session, `sending:` (the send button is a spinner).
  The same spinner holds the box while a host the message names is tried, and `sendHelp:` is what VoiceOver says for it then.
- What it says and what its buttons open are the caller's: the box owns the field and the send button.

`apple/Sources/CarrierUI/Composer/PhoneMessageBox.swift` draws it, on [`composerSurface`](composer-surface.md), so it is glass.
`ios/Carrier/Chat/ChatFooter.swift` uses it, for both.

## Measures

- 12 from the sides of the screen and 6 from what is under it.
- The text is 17.
- The surface's padding is 2 top, 6 sides, and 2 bottom on one row or 6 on two; the field's sides are 10, its top and bottom 6 on one row, 14 and 10 on two.
  On two rows the words are 16 from the box's edge, and the round buttons the same distance at the sides and at the bottom.

## Behaviour

- One row while the text fits a line (`+`, field, agent button, send), and two once it wraps or holds a newline, with a tray, at the accessibility text sizes, or with `tall`: the field on top at full width; under it the `+` at the left, and the agent button and send at the right.
  The rule is `messageBoxExpanded` in `CarrierCore`.
- It goes to two rows when the words stop fitting on one line, before the narrow field would show them on two.
- The field is one view in both shapes, so the keyboard stays up when the box changes.
- With Reduce Motion the change of shape does not animate.
- The caller animates its own `tray` as files come and go.

## Keys

None of its own: the chat adds ↑ to take back a queued message.

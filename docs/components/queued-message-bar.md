# QueuedMessageBar

## Purpose

The message held while the agent works, as a bar in the Message box dock, on the Mac and the iPhone.

## Parts

- The clock, and on the Mac the word "Queued".
- The message, in one line on the Mac and up to two on the iPhone, where the buttons leave little width; it is the button that takes it back into the box.
- On the Mac "↑ edit"; on the iPhone an edit button.
- Send now, when the queued message can steer the running turn.
- The × that drops it.

`apple/Sources/CarrierUI/Feedback/QueuedMessageBar.swift` draws it from the line of text and its closures (`sendNow` is optional; passing `nil` hides Send now).
The caller makes the line (`messagePreview`) and passes `sendNow` only when `ConversationModel.canSendQueuedNow` is true.

## Measures

- 36 tall on the Mac, 44 on the iPhone, growing with the text size and, on the iPhone, with a second line.
- Radius `Tokens.Radius.card`, glass with the card's veil, flat with Glass off.
- 8 over the box.

## Behaviour

- One message is held: another one sent while it waits goes under it, a blank line between, with the files of both in one block at the end.
  A `/command` waits alone: when either of the two is one, the second stays in the box and a notice over the box says why.
- Send now steers the running turn without interrupting it, with its tooltip and VoiceOver hint saying so.
  It is hidden when `canSendQueuedNow` is `false` (for example a queued `/command`, a pending approval or an older host without steer) so Send now never unexpectedly interrupts a turn.
- It floats: it is never in the flow, so queuing moves neither the box nor a message in view.
- It comes and goes with a slide from below; with Reduce Motion it fades on the Mac and appears at once on the iPhone.
- VoiceOver reads "Queued" and the message, with what a press does; Edit, Send now (when shown) and Cancel are buttons of their own.

## Keys

| Key | Does |
|---|---|
| ↑ on an empty box | Puts the message back in the box (no text, file or quote there); with none queued, ↑ walks the messages sent |
| Click on the message | The same, keeping under it what is typed |

## The Message box dock

The dock is where this bar floats: `ConversationDock` on the Mac and `ChatDock` on the iPhone, a column as wide as the box, over the conversation.
Its pieces are listed from top to bottom: the queued message, then the notices ([`DockNotice`](dock-notice.md)), then the waiting approval, which is the closest to the box.
The note of a provider run, the notice of an archived session and the notes of New session stay where they are.
A message that is only held does not take the feed to its end.
The conversation gets the dock's height as room at its end and is not scrolled when something appears there (`docs/research/room-at-the-end-of-the-conversation.md`).

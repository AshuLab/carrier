# QueuedMessageBar

## Purpose

The message held while the agent works, as one line in the Message box dock, on the Mac and the iPhone.

## Parts

- The clock, and on the Mac the word "Queued".
- The message in one line; it is the button that takes it back into the box.
- On the Mac "↑ edit"; on the iPhone an edit button.
- Send now.
- The × that drops it.

`apple/Sources/CarrierUI/Feedback/QueuedMessageBar.swift` draws it from the line of text and three closures.
The caller makes the line (`messagePreview`) and passes `sendNow: nil` when sending already stops the turn (`chat.whileWorking` is `interrupt`), and then Send now is not drawn.

## Measures

- 36 tall on the Mac, 44 on the iPhone, growing with the text size.
- Radius `Tokens.Radius.card`, glass with the card's veil, flat with Glass off.
- 8 over the box.

## Behaviour

- It floats: it is never in the flow, so queuing moves neither the box nor a message in view.
- It comes and goes with a slide from below; with Reduce Motion it fades on the Mac and appears at once on the iPhone.
- VoiceOver reads "Queued" and the message, with what a press does; Edit, Send now and Cancel are buttons of their own.

## Keys

| Key | Does |
|---|---|
| ↑ on an empty box | Puts the message back in the box (no text, file or quote there); with none queued, ↑ walks the messages sent |
| Click on the message | The same, keeping under it what is typed |

## The Message box dock

The dock is where this bar floats: `ConversationDock` on the Mac and `ChatDock` on the iPhone, a column as wide as the box, over the conversation.
Its pieces are listed from top to bottom: the queued message, then the notices ([`DockNotice`](dock-notice.md)), then the waiting approval, which is the closest to the box.
Today it holds the queued message and the notices; the approval is still in the flow under it.
The note of a provider run, the notice of an archived session and the notes of New session stay where they are.
A message that is only held does not take the feed to its end.
The conversation gets the dock's height as room at its end and is not scrolled when something appears there (`docs/research/room-at-the-end-of-the-conversation.md`).

# SendButton

## Purpose

The one button of a message box, on the Mac and the iPhone, saying what a press will do.

## Parts

- A circle: the arrow, the divert arrow (`.arrowTurnUpRight`) for Steer, or the Stop square.
- On the Mac, during a turn with something written, a second drop before the circle with the word Steer, Queue or Interrupt.
- On the iPhone there is no word; the circle uses the same colour and glyph distinction, and VoiceOver says the action and its hint.

`apple/Sources/CarrierUI/Buttons/SendButton.swift` draws it.
What it says is `sendButton` in `apple/Sources/CarrierCore/Chat/SendButton.swift`, from the `SendTurn` (turn running, agent work running, approval waiting, `chat.whileWorking`, host steer support and whether the text invokes a `/command`), whether something is written and when the last send was.
A conversation makes its `SendTurn` with `ConversationModel.sendTurn`; a box with no turn (New session) passes none.

An attached file counts as written, on the Mac and the iPhone.

The caller says `written` (the box is not empty) apart from `canSend` (it can go now: no file on its way, no dictation listening).
`sends` counts the sends made by the keyboard: it kicks the arrow and starts the same pause as a click.

## Measures

- 34 across, 6 between the word and the circle; on the iPhone 44 to the finger.
- The word is 12 semibold with 14 at each side.

## Behaviour

| Box | Turn or agent work | Button |
|---|---|---|
| Empty | Either runs | Stop |
| Written | A turn runs | Steer, Queue or Interrupt, by the setting (Queue for a `/command` or a host without steer) |
| Written | An approval waits | Queue, whatever the setting |
| Any other | | Send, off while it cannot go |

- Background processes alone do not make it Stop.
- For 0.6 s after a send, Stop ignores clicks, so a double click does not stop the turn just started.
- On the Mac, Steer is accent glass with the divert arrow, Queue is neutral glass (`Color.primary` at 12 % with primary ink) visually subordinate to Steer, Interrupt is orange, and Send and Stop are accent glass; all are flat with Glass off.
- On the iPhone, Send and Steer use the accent circle (Steer with the divert arrow), Queue uses a neutral grey circle, and Interrupt uses orange.
- The Mac's word is a second drop of liquid glass that comes out of the circle and goes back into it (`GlassEffectContainer` and `glassEffectID`, bouncy 0.45 s); the circle does not move.
- Word, circle and the gap between them are one button; while the drop comes out, a click takes where it is already drawn.
- With Glass off or Reduce Motion nothing on the Mac's button animates.

## Keys

| Key | Does |
|---|---|
| The key of Settings › Chat (↩ or ⌘↩) | Sends from the text, as the button does when something is written |
| Space or Return on the focused button | Presses it |

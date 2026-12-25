# DockNotice

## Purpose

How the session stands, or what failed, as a compact card in the Message box dock, on the Mac and the iPhone: a closed session, a gone folder, a refused option and a refused send (on the iPhone, a failed read too).
On the iPhone it also stands where the message box would be in a provider run and in a subagent's view: why nothing can be typed, with Back to chat.
On the Mac it is also what the message box says of itself: a dictation that failed and a refused folder (`BoxNotices`), in the dock of an open session and just over the box in New session.

## Parts

- The symbol, in the variant's colour (grey when neutral).
- The title and, under it, the line; the line can be selected.
- One way out at the end, only where there is one (Try again).
- A × at the end, only on the message box's own notices.

`apple/Sources/CarrierUI/Feedback/DockNotice.swift` draws it from a variant (`AlertVariant`), a symbol, a title, a line and the way out.
`DockNotice(refusal:retry:)` takes the banner of a refused send (`refusalBanner`): it warns for a provider that is not signed in, with the line that says where to sign in, and fails for the rest.
Its title names the agent, so the card has no account mark.

## Measures

- At least 36 tall on the Mac, 44 on the iPhone, growing with its words, which wrap and are never cut.
- Radius, glass and veil as [`QueuedMessageBar`](queued-message-bar.md).

## Behaviour

- It floats in the dock: it is never in the flow, so it moves neither the box nor a message in view.
  The read-only notice on the iPhone is the exception: it takes the place of the box.
- At an accessibility text size the way out goes under the words.
- It comes and goes with what it says, so it has no ×.
- The exception is what nothing else takes away: a failed dictation stays until another dictation starts, and a refused folder until a file is accepted or the host changes, so both have a ×.
- While the list of `/` or `@` is open over the box, the list wins the place; with no dock, the notices of the box are not drawn until it closes.
- It comes and goes with a slide from below; with Reduce Motion it fades on the Mac and appears at once on the iPhone.
- VoiceOver reads the title and the line as one element; the way out is a button of its own.

## Keys

None of its own: the way out is a button, reached as any other.

## Seeing it

A listed session of the fixtures refuses its sends with the sentence in `fixtureRefuseSend` and its option changes with the one in `fixtureRefuseOption`, and `fixtureFolderGone` tells its folder as gone.

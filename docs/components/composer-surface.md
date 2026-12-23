# ComposerSurface

## Purpose

The box that holds what a message is made of: the Mac's message box and [the iPhone's](phone-message-box.md).

## Parts

- The content, laid by the caller: the quote, the attachments, the field and the row of controls.
- `edge`, what is drawn between the surface and the content: the Mac's dictation line.
  A drop's veil goes over the surface and is the caller's too.

`apple/Sources/CarrierUI/Composer/ComposerSurface.swift` is the modifier `composerSurface(padding:edge:)`.
It owns no state.

## Measures

- Radius `Tokens.Radius.panel` (16) on the Mac and 26 on the iPhone.
- Padding 14 top, 16 sides, 12 bottom; the iPhone's box passes its own.
- The caller lays the parts 10 apart on the Mac.

## Behaviour

- Glass, so the conversation that scrolls under it is blurred and not seen through.
- With Glass off it is flat: on the Mac a notch darker than the window in dark and a quiet fill in light (a lighter fill read as flat against the window), on the iPhone the card's color; both with a fine edge.

## Keys

None: the keys are the field's.

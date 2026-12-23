# AttachmentRow

## Purpose

The files that go with a message, in one row inside the message box, so that any number of them makes the box one chip taller and no more.

## Parts

- Its content: the chips, given by the caller (`AttachmentChip` on the Mac).

`apple/Sources/CarrierUI/Layout/AttachmentRow.swift` draws it.
The chips keep their own remove, preview and states; the row only lays them out.

## Measures

- As tall as its tallest chip (42 pt), 8 between chips.
- In the box that is 52 pt more than with no file: the chip and the 10 under it.

## Behaviour

- What does not fit scrolls sideways, with no scroll bar, so the row is as tall with the system set to always show them.
  A mouse with only a vertical wheel scrolls it with Shift.
- The chips come and go with a small scale and a fade, a fade alone with Reduce Motion.
- With no file the caller draws no row.

## Keys

None of its own: the focus goes through what the chips hold, and the row follows it.

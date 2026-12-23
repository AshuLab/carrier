# ComposerChip

## Purpose

What a message runs with, as a chip in the message box: the agent's mark, the model, the reasoning and the access; on the iPhone also the branch.

## Parts

- The mark, a slot.
- The account's label, semibold, when the account has one (Mac).
- The words: the first is the model, the rest are dimmed and each follows a dot.
- A chevron.

`apple/Sources/CarrierUI/Composer/ComposerChip.swift` draws it and is only the label: the caller wraps it in a button, opens the panel and says what VoiceOver reads.

## Measures

- Mac: 34 tall, 12 at the sides, 8 between mark, words and chevron, 5 round each dot, glass.
- iPhone: the words in one line joined by dots; 32 tall and medium, or 34 and semibold with `prominent` (the chat's agent).
  `collapsed` leaves only the mark in a 34 circle. Both take 44 to the finger.

## Behaviour

- It cuts its words before it pushes the buttons; on the iPhone at the end with `prominent`, in the middle otherwise (a branch name keeps both ends).
- With no words it shows "…".

## Keys

Those of the button around it.

# ApprovalCardView

## Purpose

What a session waits for the person on: a permission, a plan or questions.
Answered, it leaves one line in the conversation (`ApprovalDecidedView`).

## Parts

- Head: the mark (`!` or `?`), what it asks (a plan asks to be approved), and on the right "n more waiting" (or "Waiting for you") or, for questions, "1 of n".
  A question has its header, whether it takes one pick or several and the approvals behind it under the title.
- Middle: the argument, drawn by the caller (a code block on the Mac, plain text with Copy on the iPhone), or the options of the question with what was answered before above them.
- Bottom: the no on the left and the yes on the right.
  Questions have Skip, Back and Next or Send.
  On the Mac, choices that do not fit one row stack in the provider's order.
  On the iPhone they are always full width, the first on top.

`apple/Sources/CarrierUI/Approvals/` draws it from values and closures.
The rules of an answer are in `apple/Sources/CarrierCore/Chat/ApprovalRules.swift`.
The caller holds what is half answered (`ApprovalAnswer`, kept by approval id in `ConversationModel.answerDrafts`) and whether an answer is on its way (`ConversationModel.isAnswering`), which turns the card off.

## Measures

- Radius `Tokens.Radius.panel` on the Mac and `Tokens.Radius.sheet` on the iPhone, padding 12, 10 between parts.
- Buttons are 28 tall on the Mac and 44 on the iPhone.
- Only the middle scrolls, past a third of the conversation's pane (`cardRoom`).

## Behaviour

- One pick answers a question and moves on.
  The last question, one with several picks and "Other…" wait for Next or Send.
- A picked option shows its preview under it.
- The first choice is the main one; a choice that does not allow is red.
- A host takes one answer for each approval: a second one is not sent unless the first was refused.

## Keys

| Key | Does |
|---|---|
| ⌥1 to ⌥9 | The choice, or the option of the question |
| ⌘↩ | Next or Send |
| ↵ in the own answer | Next or Send |
| ⌥⎋ | Skip the questions |

On the Mac, ⌥ keys reach the card from the message box only while the box is empty.
In a box with text they type their character (`@` is ⌥2 on a Spanish keyboard).

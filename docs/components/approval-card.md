# ApprovalCardView

## Purpose

What a session waits for the person on: a permission, a plan or questions.
Answered, it leaves one line in the conversation (`ApprovalDecidedView`).

## Parts

- Head: the mark (`!` or `?`), what it asks (a plan asks to be approved), and on the right "n more waiting" (or "Waiting for you") or, for questions, "1 of n".
  A question has its header, whether it takes one pick or several and the approvals behind it under the title.
  A chevron at the end of the head minimizes the card.
- Middle: the argument, drawn by the caller (a code block on the Mac, plain text with Copy on the iPhone), or the options of the question with what was answered before above them.
- Bottom: the no on the left and the yes on the right.
  Questions have Skip, Back and Next or Send.
  On the Mac, choices that do not fit one row stack in the provider's order.
  On the iPhone they are always full width, the first on top.

Minimized, it is one capsule line: the mark, what it asks (a question's header and then the question), the first line of the argument on the Mac, the count and a chevron up.
The line is one button that opens the card, and it offers no answer.
Its VoiceOver value is the question or the first line of the argument, and the count.

It floats in the dock over the conversation, nearest the message box, so the `/` and `@` lists draw over it.

`apple/Sources/CarrierUI/Approvals/` draws it from values and closures.
The rules of an answer are in `apple/Sources/CarrierCore/Chat/ApprovalRules.swift`.
The caller holds what is half answered (`ApprovalAnswer`, minimized included, kept by approval id in `ConversationModel.answerDrafts`) and whether an answer is on its way (`ConversationModel.isAnswering`), which turns the card off.

## Measures

- Radius `Tokens.Radius.panel` on the Mac and `Tokens.Radius.sheet` on the iPhone, padding 12, 10 between parts.
- Buttons are 28 tall on the Mac and 44 on the iPhone.
- At most 440 tall or 60% of the conversation's pane (`conversationHeight`).
  Only the middle scrolls, and the actions stay in view.
  On the iPhone the whole card scrolls only when its head and actions alone do not fit, at the largest text sizes.
- Minimized, 44 tall.

## Behaviour

- One pick answers a question and moves on.
  The last question, one with several picks and "Other…" wait for Next or Send.
- A picked option shows its preview under it.
- The first choice is the main one; a choice that does not allow is red.
- A host takes one answer for each approval: a second one is not sent unless the first was refused.
- A new approval arrives open, and a minimized one stays so after leaving the session and coming back.
- A card takes no answer, pick, step or skip until 0.6 s after it appeared or was opened, whatever the input (click, tap, key, Return, VoiceOver), so what was on its way to the conversation or to the minimized line does not answer it.
  Each card counts its own, the one that takes the place of an answered one too.
  Nothing looks off during that time, and minimizing is always allowed.
  The rule is `ApprovalAnswer.takesPress` (`ApprovalRules.swift`).
- A held key counts once, and on the Mac so does a double click: its second click never picks in the next step.

## Keys

| Key | Does |
|---|---|
| ⌃1 to ⌃9 | The choice, or the option of the question; on a minimized card ⌃1 opens it |
| ⎋ | Minimizes it |
| ⌘↩ | Next or Send, while the message box holds no text, file or quote; otherwise the box takes it |
| ↵ in the own answer | Next or Send |
| ⌥⎋ | Skip the questions |

The keys work with the keyboard in the message box.
⌥ and a digit never answer, so ⌥ types its character there (`@` is ⌥2 on a Spanish keyboard).
⎋ is the message box's (see [chat](../macos/chat.md)) or the card's own when the keyboard is in the card.
The card's keys are Mac only.

# Message box pieces that leave the conversation still

Status: spec
Source: AshuLab/carrier#2129

## Problem

Whoever builds the chat cannot change the message box and what surrounds it without touching several places.
The Mac box is six files in the app (about 990 lines), the iPhone has two boxes of its own, and what waits for the person is drawn by two views with different looks.
Rules live inside views: the answers half filled in a question are view state (`QuestionCardView`), so they are lost when the view goes away.
The person using it sees the conversation jump when an approval, a question or a queued message appears, the box grow with the `/` and `@` lists, and two buttons while the agent works.

## Solution

The look and behaviour are those of the prototype `docs/research/macos-app-design/explorations/composer-spec.html`, in its Proposed mode, and each of its component cards is the description of one piece.

**Ownership.**
`CarrierCore` holds state and rules, with tests: what the button is, what Esc does, the rows and tabs of the suggestion list, and the answer being written to each approval.
`CarrierUI` draws one component for each prototype card, takes values and closures, and decides no domain rule.
The apps assemble the pieces and keep their own text field, AppKit on the Mac and SwiftUI on the iPhone.

**What floats.**
The `/` and `@` list, with tabs by kind, floats over the box and never resizes it.
The queued message, the notices, the failures and the waiting approval float in one dock over the conversation.
From the box upwards the dock holds the approval, then the notices, then the queued message.
The conversation gets room at its end and is not scrolled when something appears.

**One approval card.**
A permission, a plan and questions are one component: what it is at the top, what you read in the middle, what you do at the bottom, the no on the left and the yes on the right.
It minimizes to one line, and minimized it offers no answer, so that nothing is allowed without its text in view.
Answered, it leaves one line in the conversation.

**Button and keys.**
On the Mac one button is Stop with an empty box and grows into Queue or Interrupt, after the person's setting, once something is written: a second drop of glass with the word.
While an approval waits, sending always queues, so that asking about a request does not throw the request away.
Esc takes one step each time: ends a dictation, closes the list, leaves the history walk, takes the queued message back into the box, minimizes the approval card, and only then stops the turn.
With a card waiting, Esc never stops the turn.
Esc and Interrupt on send stop the turn and nothing else; Send now on the queued message steers the turn and stops nothing ([steer-mid-turn](steer-mid-turn.md)).
The Stop button also stops the background work, and it stays while the agent's work runs after the turn ended.
These rules are the same on the Mac and the iPhone.

**Where it applies.**
The open session and New session use the same box, so both change.
On the iPhone, where they are two boxes today, they become one that looks on each screen as it does now.
The iPhone takes the floating dock and the one approval card, and its send button keeps its circle with no word.

## Scope

Every story that draws something is also done only when it works in light and dark, with glass off, with Reduce Motion, from the keyboard alone, and with VoiceOver reaching what floats.

1. The `/` and `@` list floats over the box with tabs by kind - done when the box has the same height with the list open and closed, ⇥ takes the marked row, ⇧⇥ changes the tab, and a word with no match says so and keeps the keys in view - seam: the list's groups and tabs in `CarrierCore` (unit tests), the Components window for the look.
2. A list row is one 32 pt line, the list is at most 560 wide and 280 tall, the typed letters are highlighted and the names taken last come first - done when about seven rows are in view and a taken name leads the next list - seam: ordering and match ranges in `CarrierCore` (unit tests).
3. The queued message is a one line bar in the dock, with Send now, edit and remove, and ↑ on an empty box edits it - done when queuing moves neither the box nor the conversation, on the Mac and the iPhone - seam: `ConversationModel` (fixture server tests), the fixtures app for the look.
4. Notices and failures are in the same dock - done when a closed session, a gone folder, a refused option and a refused send appear without moving the box - seam: the fixtures app; no unit tests, it is placement.
5. The conversation can be scrolled clear of the dock - done when something appearing in the dock moves no message in view, and the last message can be scrolled above it, on both platforms - seam: the fixtures app; no unit tests, it is scroll behaviour.
6. The answer being written to an approval (step, picks, own words, minimized) is kept by approval id - done when minimizing, or leaving the session and coming back, loses none of it - seam: `ConversationModel` (unit tests).
7. A permission, a plan and questions are one card - done when `QuestionCardView` is gone, multiple picks, option previews and earlier answers work as before, the count of approvals waiting behind cannot be read as the question number, an answer leaves its line, and on both platforms the card takes no second answer while one is on its way - seam: the answer rules in `CarrierCore` (unit tests), the Components window with the approval, plan and question fixtures.
8. The card minimizes to one line that offers no answer - done when its chevron or Esc minimizes it, a click or ⌃1 opens it without answering, and a new approval arrives open - seam: the card's state in `CarrierCore` (unit tests).
9. While an approval waits, sending queues - done when, with the setting on Interrupt, a message written then is queued and the card stays - seam: `ConversationModel` (fixture server tests).
10. The button says what it will do - done when it is Stop with an empty box while a turn or agent work runs, Queue or Interrupt on the Mac once written during a turn, and Send otherwise, and the iPhone draws its circle with no word - seam: one function in `CarrierCore` from turn, agent work, text, setting and card to the button (unit tests).
11. A second click right after sending does not stop the turn - done when a double click on Queue or Interrupt leaves the turn that was just started running - seam: the same function with a clock (unit tests).
12. The Mac button grows as a drop of glass - done when the word and the circle both take the click, and with glass off or Reduce Motion the word appears without the movement - seam: the Components window; no unit tests, it is motion.
13. Esc takes one step each time, in the order above - done when each press does only the next step that applies, and none of them stops a turn while a card waits - seam: one function in `CarrierCore` from what is open to the step (unit tests).
14. Esc on a turn that has answered nothing gives the message back - done when the box is empty, Esc stops the turn and the message is in the box again with its files and quote - seam: `ConversationModel` (fixture server tests).
15. Only Stop touches background work - done when Esc and Interrupt leave agent work and background processes running, except what the agent itself ends when its turn is interrupted, even if the turn ended as the request was on its way, and the Stop button and Stop agent (⌘.) stop what they stop today - seam: the sessions service's `interrupt` (tests with the fake adapter) and `ConversationModel` (fixture server tests).
16. New session uses the same box and list - done when both work there and its own notes stay under the box - seam: the fixtures app; no unit tests, the box is the one tested above.
17. Attachments are one row that scrolls sideways - done when ten files make the box no more than 52 pt taller than none - seam: the Components window; no unit tests, it is layout.
18. The Mac box has a + button to attach, its placeholder names `/` and `@`, and its controls are all 34 pt - done when a file can be attached without dropping or pasting - seam: the fixtures app; no unit tests, the attaching is the existing one.
19. The box's surface, the model chip, the quote, the attachment chip, the pasted text card, the reply pill and the history rail are each one component in `CarrierUI` - done when every screen that shows one uses it and the copies are deleted - seam: the Components window and `macos/scripts/check-structure.sh`; no new unit tests, their rules are already tested.
20. The iPhone's New session and chat use one message box - done when `PhoneMessageBox` and `ChatMessageBox` are one view and both screens look and behave as before - seam: the iPhone app against fixtures; no new unit tests, it moves no rule.
21. Each component is documented - done when `docs/components/` has its purpose, parts, measures, behaviour and keys, and `CarrierUI/COMPONENTS.md` has its line - no tests: documentation.

## Decisions

- A component is small and simple to use: few inputs, few lines, one way to do each thing, without giving up usability.
- The new and rewritten code carries no comments; what the code cannot say goes in the component's doc.
- The text fields stay in the apps: what is drawn inside them shares measures with the shared pieces, not views.
- The answer state lives in `ConversationModel`, not in the card, keyed by approval id.
- One `ApprovalCardView` replaces `QuestionCardView`; the data is already one type, `ApprovalCard`, with questions or without; `ApprovalDecidedView` stays.
- The approval card has a surface of its own and is not a `FoldCard`; it may use `Unfold` for the motion, and as with `FoldCard` its owner holds whether it is open.
- `interrupt` says whether it may touch background work, because today the service stops background work when it finds no turn running; an older host keeps that rule, and the app sends Esc only while a turn runs.
- What an agent ends by itself when its turn is interrupted is accepted: Claude Code ends its subagents and keeps its background commands, Codex keeps both, and Antigravity ends both ([measured](../research/interrupt-background-work.md)).
  Carrier ends nothing more on its own.
- The approval card's choices answer to ⌃1 to ⌃9 and not to ⌥: ⌥ types characters (`@` is ⌥2 on a Spanish keyboard), so a message could have allowed a permission.
  They work with the keyboard in the message box too.
- Stop agent (⌘. and the command palette) is the Stop button from the keyboard.
- New words come through `design/copy` in English and Spanish.
- Each piece is shown in the Components window before a screen uses it.
- The order is: the dock and the list with tabs, then the button and Esc, then the approval card, then the sizes and the remaining pieces.

**Lost**

- Moving the whole message box into `CarrierUI`: the two text fields have little in common.
- Rebuilding it all at once: nothing could be judged until the end.
- Cards in the flow that push the conversation, and lists that grow the box: they move what the person is reading.
- Two buttons, Send and Stop, while the agent works: one says what will happen.
- A smooth morph or a bouncy animation for the button: the drop of glass was preferred.
- A word or a growing button on the iPhone: no room.
- Answering from the minimized card: it would allow a command without its whole text in view.
- Interrupting while an approval waits: a question about the request would throw it away.
- Stopping the background work with every interruption, as today: a stray key or a new message could throw away a long task.
- `FoldCard` as the approval card: its line and surface are the feed card's, and bending them would cost the feed card its single shape.

## Out of scope

- On the iPhone: the `/` and `@` list, the quote line and a native text field that draws code blocks and pasted text (later, on this base).
- Files in `@` (later).
- Answering an approval with written text.
- Changing how the queued message is held or delivered, except that a second one goes under the first instead of replacing it, and one whose folder was deleted comes back to the box.

## Open questions

- Does interrupting a turn leave its agent work and background processes running in Claude Code, Codex and Antigravity? A gated integration run for each answers it, before story 15.
- Can the conversation take room at its end without the messages in view moving, with the feed drawn in windows on the Mac and by UIKit on the iPhone? A spike in the real apps answers it, before story 5.

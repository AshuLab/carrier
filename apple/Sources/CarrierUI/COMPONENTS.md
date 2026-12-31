# Components

The catalog of the components of `CarrierUI` that the Components window draws: which one to use, and what its code does not tell.
Variants, parameters and sizes are in the code and drawn in the Components window, so they are not repeated here.
Keep it that way: an entry gets a line only for what reading the component would not say.

Carrier Dev (`./build-app.sh` with no version) has the window at Window › Components; a release build does not.
A new component gets a page there (`ComponentPage`, in `Carrier/Features/Components/`) and a row below.

What a component shares across platforms (a future iOS app among them) is plain Swift: its tokens as values (colors, sizes, durations, never `NSColor`), and what it shows decided in `CarrierCore`.
The chat's feed and the animations that run all the time may draw natively, AppKit on macOS and UIKit on iOS, each in a file of its own behind `#if os(...)`.
Everything else is SwiftUI until a measurement (the xctrace bench) shows it is too slow.
A piece that has no iOS side yet is `#if os(macOS)` with a `// macOS only:` comment that says why (`apple/AGENTS.md` lists which), and so is whatever uses it.
An icon is drawn with `Image(platform:)`, and only how the image is loaded differs: `NSImage` reads the bundled SVGs on the Mac, `SVGImage` draws them on the iPhone, reading only what `SVGSupport` lists, and `SVGSupportTests` fails on a bundled SVG that uses more.

| Component | Use it for | Not for |
|---|---|---|
| `CarrierButtonStyle` | Every button with words or an icon | A row, a tile or a swatch that is pressed (`.plain` or its row's style) |
| `CarrierButtonGroup` | Buttons that belong together (‹ ›, a button and its menu) | Buttons that only happen to be side by side |
| `EmptyStateView` | Nothing to show, or its content on its way; `EmptyLine` for a list inside a popover, a picker or a card | A button that works, rows on their way (`SkeletonRow`) |
| `SettingsGroup` | A titled group of rows of Settings | A card inside another card (`card: false`) |
| `Avatar`, `AvatarGroup` | Who or what a thing is, on its own: a project, a bot, an account, a provider, a server, a tile at the left of a row; several that are one, as a group | A mark in a line of text or a menu (`AccountMark`), a file's type (`FileIconView`), a state (`Disc`) |
| `AlertView` | Everything the app tells the person: notices, banners, problems | Nothing to show, a word that goes away (`Toast`), something that happened to a conversation (`ContextCutDivider`), a question that stops the app (the system's `.alert`) |
| `Badge` | A short word that says a state, a count or a tag: every capsule of the app, with content of its own through the slot | A pull request in a line (`PullRequestChip`), a button on glass (`ToolbarPillButton`) |
| `NumberedOptionRow` | One choice of a short list: its number (a tick once chosen), its name and a line about it, ⌃1 to ⌃9 on the Mac (`controlKey(down:)` shows the keys while ⌃ is held); the approval card's questions and an epic's answer options; `detailLines` cuts the line about it (the positions of a disagreement), `detailOpen` shows it whole and `onCut` says whether those lines cut it, measured | A setting with a few values (a picker), a menu row |
| `ApprovalCardView`, `ApprovalDecidedView` | What a session waits for, over the message box: a permission, a plan or an `AskUserQuestion` in one card that minimizes to one line (the argument drawn by the caller, the half answer and whether one is on its way passed in), and the line an answer leaves in the feed ([approval card](../../../docs/components/approval-card.md)) | A notice or a problem (`AlertView`), a question that stops the app (the system's `.alert`) |
| `ChatToolGroupView`, `KindChipView`, `DelegationCard`, `HandBackRow`, `PreparationGroupView`, `DiffView`, `FailureBannerView` | What the agent did, in the feed (`Feed/`): a run of steps with the detail of a call, the chip of the kind of step, what it handed over, what came back, the preparation of a session, an edit's lines and the banner of a failed turn. They are the Mac's views, moved with no change of look: what a tap does (`FeedActions`, the environment) and the text of an answer (`HandBackRow`'s `markdown`) come from the screen | A card of another area (`FoldCard` and its rows are what they are built from) |
| `HostTag`, `HostGlyph` | The other host a session named in the feed or in the Sessions list lives on: its icon and name in a `Badge`, or the icon alone (`Feed/HostTag.swift`) | A sidebar row's host (`HostPill`) |
| `PageCard` | An HTML page the agent shows, in the feed: its title and Expand over the page itself, whose look is the agent's; `PageContent` is the page alone, for the large view, and `PageBrowserButton` (Mac) opens its file in the browser, after asking, when it is on This Mac ([spec](../../../docs/specs/html-pages.md)) | Markdown, a file's text, a page of the internet |
| `FoldCard` | A card of the feed that is one 30 pt line (44 pt and growing with the text on the iPhone) of fixed slots and folds what is under it: a tool group, a delegation, the preparation of a session, a result; `FoldCardRow` for the rows inside | A row inside a list (`HoverRow`), a card that opens a screen (`NavigationRow`), a card with no line of its own (`WorkCard`) |
| `MessageFooter` | The line under every message of the chat: Copy, Reply and Fork, the time, the model's chip and the turn's numbers, in view whole or not at all (on the iPhone always in view, and it is also the line that closes a turn) | A line of a card (`FoldCard`) |
| `SuggestionList` | What `/` or `@` leads to, floating over the message box ([page](../../../docs/components/suggestion-list.md)) | A menu of a button or a select (`SelectMenu`), the command palette |
| `QueuedMessageBar` | The message held while the agent works, a bar in the Message box dock ([page](../../../docs/components/queued-message-bar.md)) | A notice or a problem (`AlertView`) |
| `AttachmentRow` | The files that go with a message, one row that scrolls sideways ([page](../../../docs/components/attachment-row.md)) | Chips that wrap (`FlowLayout`: the files of a message already sent) |
| `AttachmentChip`, `AttachmentThumbnail` | A file of a message, in the box or sent; the thumbnail is the iPhone box's ([page](../../../docs/components/attachment-chip.md)) | A thing the text names (a pill) |
| `PastedTextCard` | A long pasted text of a sent message ([page](../../../docs/components/pasted-text-card.md)) | A block of code (`CodeBlockView`) |
| `DockNotice` | How a session stands or what failed, in the Message box dock, and on the iPhone why there is no box ([page](../../../docs/components/dock-notice.md)) | A notice on a page, a panel or New session (`AlertView`) |
| `composerSurface` | The box that holds what a message is made of ([page](../../../docs/components/composer-surface.md)) | A card of the feed or of the dock |
| `StatusCapsule` | How a whole screen stands while it keeps what it shows: being read, offline, something that needs the person; one a screen | What failed in a session (`DockNotice`), a word that goes away (`Toast`), a tag (`Badge`) |
| `PhoneMessageBox` | The iPhone's message box, of New session and of the chat ([page](../../../docs/components/phone-message-box.md)) | The Mac's message box (`MessageBox`) |
| `ComposerChip` | What the message runs with, in the message box ([page](../../../docs/components/composer-chip.md)) | The model of a role in Settings (`ModelPickerButton`), a tag (`Badge`) |
| `Quote` | What a message replies to, in the box and over the sent words ([page](../../../docs/components/quote.md)) | A quote inside the Markdown of an answer |
| `ReplyPillView` | Reply, Copy and ⋯ over words selected in an answer ([page](../../../docs/components/reply-pill.md)) | A menu of a button |
| `HistoryRail` | The walk back through the messages sent, beside the box ([page](../../../docs/components/history-rail.md)) | The conversation's timeline |
| `SendButton` | The one button of a message box: Send, Steer, Queue, Interrupt or Stop ([page](../../../docs/components/send-button.md)) | A button with words of a form or a page (`CarrierButtonStyle`) |

## CarrierButtonStyle and CarrierButtonGroup

- Off and destructive are the system's: `.disabled` and `Button(role: .destructive)`. `danger:` is only a `.ghost` button that turns red under the pointer.
- An `iconOnly` button needs an accessibility label.
- `.neutralGlass` is the other button beside a `.glass` one (Cancel beside a sheet's main action), not a second accent and not a button of a form.
- In a group a button sets no style, except to be `selected`.

## EmptyStateView

- Its modifiers (`.media`, `.footer`, `.untiled`, `.outlined`) go before any other modifier.
- The app's ready-made states are in `Carrier/Features/Sessions/EmptyStateViews.swift`: look there first.
- On the iPhone `regular` is large, since it is what the screen is about; `compact` is for a card among other content, `medium` for a half-height sheet.

## SettingsGroup

- What is wrong with a field is its row's `problem`; a save that failed is the group's `.problem`. A word about the group is its `footer`. None of the three gets a card of its own.
- Only in a form (every Settings page but Projects) is the `.below` button at the right of the footer.

## AlertView

- Only what sits over the message box is glass, and the container says so (`.environment(\.alertSurface, .glass)`), never each alert.
- Its modifiers go before any other modifier.
- In an open session the state and the refusals are `DockNotice` in the dock; a problem in New session is `ProblemNotice`, its refused send `FailureBannerView`.
- A failed dictation and a refused folder are `DockNotice` over the message box, in New session too.

## Badge

- Its colour is a `BadgeTone`, never a `Color`: a view that needs a new colour for a state adds a tone (and `BadgeToneTests` checks its contrast), it does not tint a badge by hand.
- The pieces of a sidebar row (`HostPill`, `SessionProcessMark`, `SessionWorkPill`, a count) are `.subtle` or `.ghost` badges: they read `rowState` and need nothing from the caller.
- Content that is not a word (a model with its account's mark, a tag with its ×, a branch in code font) goes in the slot, never in a capsule of its own.
- A tone that comes from a model's own enum (a verdict, a review chip) is mapped to a `BadgeTone` in the view's file.
- A badge that is a button is the label of a plain `Button`, with an `accessibilityLabel` that says what it does.

## Avatar

- An identity standing alone is an `Avatar`; a glyph in a line of text or a menu is an `AccountMark` or a `ProviderMark`. A new tile at the left of a row is an `Avatar` of the scale (`.md` 32 or `.lg` 38), not a rounded rectangle drawn with `Tokens.Radius.tile`.
- Its colour is a fill, never a foreground drawn by hand: `.neutral` for a mark in the text colour, `.tone` for a state's colour (contrast kept), `.color` or `.glass(c)` for a colour with white in it (`c` must keep 4.5:1 with white, as `ProjectIcon.palette` does).
- A corner is a `badge`, which sits on the edge of the shape; do not offset an overlay by hand, it lands outside a circle.
- A group's label says who is in it; its avatars do not say it one by one.

## ProjectIcon

- A scratch session's tile is `ProjectIcon(scratch: true)`, never a project's tile with a grey colour: the flag comes from the row (`SessionRow.scratch`, `SessionPeek.scratch`), and the tile then ignores `color`, `image`, `mark` and `initials`.
- Its dashed outline is drawn by the tile itself (`strokeBorder` with a dashed `StrokeStyle`), not by an SVG: the iPhone's SVG renderer does not read dashes, and the glyph inside is `ProjectIcon.scratchMark`.
- Neutral grey (`ProjectIcon.scratchColor`) is for the active row only, as a project's colour is; at rest the tile is clear glass with a secondary outline.

## MessageFooter

What it is: the one line under every message of the chat on the Mac: the person's own message, an answer, and what a turn leaves when it has no answer to hang from. Never draw Copy, the time or the model by hand under a message.
(The iPhone keeps its own until it adopts this one.)

**What it draws.** Copy, Reply and Fork (`MessageFooterActions`), the time, the model as a chip and, in one line, how long the turn took and its tokens (`MessageFooterFacts`).

- It is **one unit**: in view whole or not at all, and it starts at the edge of its message (the left under an answer, the right under the person's own message, where `trailing` puts the time at the left of the buttons). A part that is not drawn leaves no gap and is not built; what is drawn fades in and out in 0.18 s (no animation with Reduce Motion).
- It is always **24 pt tall**, so a line that comes into view or goes moves nothing around it.
- `parts` (`MessageFooterParts`: `.buttons`, `.time`, `.details`) is what the caller says is drawn. `messageFooterParts(shows:showsTime:pointerOver:pinned:copied:)` in `CarrierCore` makes it from the settings and the pointer: the whole line, or none of it, and `showsTime` takes only the time out of the whole. The time is never in view by itself. `.line` (details alone) is the line of a turn with no answer, always in view.
- With VoiceOver on, the buttons stay built, unseen, when the line is not in view: a person who cannot hover has no other way to reach them.

**The settings** (Settings › Chat › Under an answer, one preview with the conversation's own rows): `chat.footerShows` (On hover; Last answer and hover, the default, which keeps the last answer's line in view; Always), `chat.footerNumbers` (Context and out, What was read, None), `chat.footerDuration` and `chat.footerTime` (on or off). The model is always in the line.

**Takes.** `parts`, `copied` (the green tick for 1.5 s after Copy), `facts` (`MessageFooterFacts?`), `numbers`, `showsDuration`, `agent` and `host` (for the chip's account), `actions` (an action that is `nil` is not drawn: your own message has Copy and Reply, an answer that is never forked has no Fork, and one that cannot be forked now has it dimmed, `canFork`, so the line does not move; Copy is a menu, Markdown or plain text, when `copyPlain` is given), `trailing`, `controlHover` and `stamp` (a slot).

- **The words are made once**: `MessageFooterFacts` (model, `234.7K context · 2.1K out`, `2M in`, the breakdown of the tooltip) is put on the turn's `TurnSummary.footer` by the feed's pass, not when a row is drawn. A count of tokens is always `tokenCount` (`85`, `234.7K`, `1.8M`, with the decimal mark of the language).
- **The line keeps no state.** The row that owns it reads the pointer, the copy tick and the settings in a small view of its own (`MessageRowFooter` in `FeedRowView.swift`), so a hover evaluates the line and not the message above it. `controlHover` tells the owner which control the pointer is over, because the menu of Copy (AppKit's) can end the row's own hover.
- **The time is the caller's** (`stamp`): it follows the format of General, which is the app's to read (`MessageTimeLabel`, built only when the time is in view, so a message at rest has no clock ticking under it).
- The details are one line of plain text, not selectable (a selectable `Text` takes all the width and pushes the numbers away from the chip) and the model's chip takes its text's width, never a frame that stretches. Both were mistakes made once.
- The chip is a `Badge` with the account's mark and label only when the account was given an icon, a color or a label.

**Tests.** The rule and the words: `MessageFooterTests` (CarrierCore, both languages). The drawing: `MessageFooterRenderTests` (macOS): the height, the edge each line starts at, the numbers next to the chip. Variants: the MessageFooter page of the Components window.

## FoldCard

- It owns the shell (`.workCard()`), the 30 pt line, the chevron, the VoiceOver value and the reveal; the line is **named slots in a fixed order**, so every card reads the same: status (lead) · title · accessory · summary · alert · time (or trailing) · chevron.
  `status` is `FoldStatus`, `title` a string or a view (with `titleKey` when it changes while it goes), `summary` the "8 steps", `alert` the red "1 failed", `time` a `FoldTime` (`.fixed(ms:)`, or `.live { now in LiveTimer }` for a run that goes).
  An accessory is `.foldAccessory { }` (avatars, a badge), the right side instead of the time is `.foldTrailing { }` (Cancel), what goes under the rows is `.foldFooter { }` (a notice, a reason in red, Try again), and it stays there while the card is folded; a button of its own at the right of the line (Cancel, the arrow that opens a session) is `.foldAction { }`, outside the button that folds.
- Open or folded is the owner's (`open`, `toggle`): a lazy feed recycles its rows, so a `@State` here would be lost; the owner also decides the default (the Tool output setting, a delegation open while it runs). `toggle` only changes it; the card moves its own height and the fade of what is under it from one value (`Unfold`), so the card never closes ahead of its rows, and the owner may wrap the change in `flip` or `flipCard` so the rest of a lazy feed moves in the same transaction.
- `label` is required: it is what VoiceOver reads for the line, with Opened or Folded as its value.
- A card that never unfolds and whose line opens something else (a working agent's latest action) is `.foldOpens(hint)`: VoiceOver says the hint and no Folded.
- Nothing to open yet is `foldable: false`, not a missing chevron: its place stays, so the right side does not move when the first step arrives. `open` does not depend on it (a preparation is open and not foldable while it goes).
- A card that goes is `live: FoldLive?`: the glow around it, the words that roll when `titleKey` changes, the lead that swaps, the timers (the turn's, and the call's, amber past 30 s) and the end (the glow fades, the tick stays and then gives its place back) all happen on the one line, so a live tool group starts folded.
- Its content opens with `Unfold` (`Modifiers/Reveal.swift`), which keeps it in the tree only while it is open or moving; the sidebar and the terminals open a group with the `.reveal` transition of the same file: never a plain `.opacity` or `.move`.
- The rows inside are `FoldCardRow`: `.call(label:subject:)` with its result at the right (`done`, `37 lines`; a result, not a time), `.thought` (two lines, all when opened) and `.step`; a `node` at the left, `failed` for red words and node, `.foldRowSubject { }` (a link where the subject is) with `.foldRowAction(_:perform:)` for what it does by VoiceOver, `spoken` for VoiceOver, and a `detail` (the Shell and Output panels, a step's progress) that starts at the column of the words.
- Out of it: the cards with a round chevron (usage, the collapsed sessions), rows that open a screen (`NavigationRow`) and a disclosure inside a text.

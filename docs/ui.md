# The look of Carrier

How the pieces of Carrier are drawn, so that a new screen or a change reuses what is there and looks like the rest, on the Mac now and in any front-end after it.
It was written down while polishing Settings (Providers and Repos first); the pieces live in `apple/Sources/CarrierUI/`.
**Before adding a button, a field, a select, a row or a line, look at the catalog below, then at the file it names, and reuse it.
Do not draw a new one, and do not use the system's plain control where a piece exists.**
When a piece is missing, add it next to the others, with its catalog entry, in the same change.

**What belongs here**: how to use the pieces and the rules that keep the app looking like one product (sizes, colours, which piece for which job, what not to do, mistakes already made).
What does not: what a screen shows and why (that is [`docs/macos/`](macos/app-shell.md)), where the code lives and what is tested (that is [`macos/AGENTS.md`](../macos/AGENTS.md)), and what changed (that is the CHANGELOG and the PR).
When a rule needs a reason to not be broken again, give it one sentence under it.

Nothing here is checked by a test: a piece is looked at, in the screens that use it and in the Components window when it is there, not only compiled.

## The rules of the look

They hold for every front-end; the sections after the catalog say how the Mac applies them.

- **The theme gives the colours.** The 32 themes, the accents and the semantic colours come from `design/tokens.json`; a piece takes them from its environment and never writes a colour of its own.
  A second front-end that wrote its own would drift from the first in a week.
- **The words are copy keys.** Every text a person reads is a key of `design/copy/` with an English and a Spanish value, read through `Copy`; a piece shows the text it is given.
  The one exception is what a call says aloud, and shows as its caption: it is in the language of the call, which the app may not be in (`CarrierCore/Call/CallLanguage.swift`).
- **A state is never the colour alone.** A word, an icon or a shape says it too (a `Badge` has its word; with "Tell states apart by shape" on, the state pieces draw their symbol).
- **The text follows the person's size.** Sizes are a base scaled by the text size, never a fixed size; the system's own styles do not follow it.
- **Light and dark are both looked at.** Every piece is seen in both before a change is done.
- **One main action.** A form or a row has one accent button (Save, Add); every other button is quiet.
- **A line is one whole point, and its padding is inside the row.** A half-point line over a translucent fill is drawn uneven on a Retina screen.
- **Spacing is 14 between blocks and 4 inside a block**, 12 between a tile and its text; a row is one line, and what does not fit goes to the group's footer.
- **A radius, a padding or a `spacing:` is a step of the scales in `design/tokens.json`** (`Tokens.Radius`, `Tokens.Space`), never a number; a frame size and an opacity stay literals.
  A value that has a step is that step (3 is `s3`, 5 is `s5`, 18 is `s18`, 22 is `s22`); a value between two steps takes the nearest, by at most one point (7 is `s8`, 9 is `s10`, 11 is `s12`, 13 is `s14`, 25 is `s24`).
  The one exception is 26, which is `s24` too and moves two points: it had no step of its own, and the spacing scale stays one set of steps rather than gaining an `s26` for the place that drew it (the gap between the sections of the Epics panel).
  A value no step is near is a step of its own with a name for what it is (`bubbleMargin`, `timelineTop`, `Radius.hair`, `Radius.roomy`, `Radius.sheet`).
- **Under the pointer a piece answers**: a faint fill in 0.12 s, a stronger one while pressed, dimmed and no fill when disabled.
  A page that wants none (Settings › Terminal) sets `\.pointerEffects` to false once: the pieces it holds then draw no pointer state and no tooltip, because they declare it with `onPointerOver` and `tooltip` (`Modifiers/PointerEffects.swift`), never `onHover` or `help`; pressed, keyboard focus, selected and disabled stay, and the pages that say nothing keep theirs.
- **Motion stops when nobody looks**: a motion runs only while the window can be seen and Reduce Motion is off.

## The words

How a screen reads a text, so every area does it the same way.

- A key is named `<area><What>` in camel case (`lifecycleStepQueued`, `setupShellNoAnswer`, `awakeStatusOff`), one flat entry in `design/copy/en.json` and in `es.json`; `pnpm design` writes `Copy.<key>(...)` and the catalog, `pnpm design:check` fails when they are out of step.
- A view passes the call to what it draws: `Text(Copy.lifecycleRunning())`, `OverviewTitle(title: Copy.lifecycleRunning(), detail: Copy.lifecycleSlotsInUse(busy: 2, total: 4))`.
  A text that needs a person's data takes it as labelled arguments (`{busy, number}`, `{branch}`); a sentence is never joined from pieces with `+`.
- A count that changes the words is a `plural` with `one` and `other` (`{hours, plural, one {# hour} other {# hours}}`), and a `=0` case when zero has words of its own; Spanish declares the same cases.
  A choice among kinds is a `select`; a number that only shows is `{n, number}`, which groups for the locale.
- A select holds every argument its branches use inside the branches (`{state, select, open {Pull request {number}, open} merged {Pull request {number}, merged}}`); an argument written outside the select is lost by the generator.
- An ordinal is a `select` on its kind, which the code works out (`queuePlaceLine`: 1st, 2nd, 3rd, 4th, 11th); a language whose ordinals do not change declares every branch alike.
- A model never lets a front-end choose by the words of a label: what a view tells apart (the mark of a row of an epic's right panel) is an identifier the model carries (`EpicPanel.Mark`).
- A list of whole phrases, each its own key, may be joined with `, `, `. ` or ` · ` (a VoiceOver label of several facts, a line of counts); a sentence is never built by joining its words.
- A pure function of `CarrierCore` that builds a sentence takes `bundle: Bundle? = nil, locale: Locale = .current` last and hands both to `Copy`; a function a view reads as a property becomes a method for it.
- A test asserts English with `english` and Spanish with `spanish` (`apple/Tests/CarrierCoreTests/Copy/Languages.swift`: `Copy.bundle("en")` and `en_US`, `Copy.bundle("es")` and `es_AR`), passing `bundle: spanish.bundle, locale: spanish.locale`; every plural a function uses has its Spanish case asserted.
- A text Node sends (a preparation step's detail, a refusal's words) is shown through its text code and is not a key of the area.
- A value never keeps a sentence it built in English: it keeps the data, and a method that takes `bundle:` and `locale:` says the words (`ToolCall.result`, `Subagent.words`), or the function that builds the value takes them (`chatFeed`).
- What a provider or the host says in its own words (a model's label, a call's summary, a tool's output) is shown as it came, in its language.

## The scales

A radius, a padding, a `spacing:` and a colour that is not a theme's are tokens of `design/tokens.json` (`Tokens.Radius`, `Tokens.Space`, and the semantic groups), never a number or a `Color(red:)` in a view; frame sizes and opacities of one view stay literals.
The scales were taken from the literals the views had, so a token is exact or one point from what a view drew; a token is added only when a literal's nearest token would show the difference, with its reason here.
A space token is named by its value (`s8` is 8) so that two areas that add the same step add the same name.

**Radius**

- `hair` (2): the squares of a file's diff and the stopped mark of a subagent, whose corner was 1.5 or 2; `tiny` would change a mark of eight points by a visible amount.
- `tiny` (3): the bars of a skeleton and the small blocks of a preview; the 4 that was there is this one, and the 2 is `hair`.
- `small` (6): chips and the smallest controls.
- `control` (8): buttons, fields, tiles in a grid and the rows that answer the pointer; the most used radius, and the 7 that was there is this one.
- `tile` (10): the square marks of a provider and an agent, a hovered Roles row and a box on the General page; the 9 that was there is this one.
- `card` (12): a card and the group of a sheet.
- `roomy` (14): the corner of the conversation's surface, which has no step next to it to share.
- `panel` (16): the cards of the starting and running windows, and the icon tiles of the stopped window.
- `sheet` (18): the approval card on the iPhone (the Mac's is `panel`).

**Space** (padding and `spacing:`)

- `none` (0): a stack whose children touch.
- `s1` (1) and `s2` (2): the gap between a title and its caption, and the nudge that lines a glyph up with its text.
- `s3` (3), `s4` (4) and `s5` (5): inside a chip and between the lines of a block.
- `s6` (6): between an icon and its words, and the vertical padding of a chip.
- `s8` (8): the standard gap between two controls; the 7 and the 9 that were there are this one.
- `s10` (10): between the lines of a row, and a row's own padding; the 9 that was there is this one.
- `s12` (12): inside a card, and between a tile and its text; the 11 that was there is this one.
- `s14` (14) and `s16` (16): between blocks and a page's side margin; the 13 that was there is `s14`.
- `s18` (18), `s20` (20), `s22` (22) and `s24` (24): between the groups of a page and the sections of a sheet; the 25 and the 26 that were there are `s24`.
- `s28` (28) and `s30` (30): the margin of the stopped window and the gap between the sections of a page.
- `s32` (32) and `s34` (34): the side margin of the Usage page and the 33 that indented a notice's lower line (`s32`); the indent of a provider's accounts under its row.
- `s40` (40): the side margin of a wide page.
- `s54` (54): the indent of the context button's text when it shows a share, so it starts under the figure.
- `s74` (74) and `s110` (110): the indent of an open history row's detail, and of a field's error under a label 110 wide; each lines up with a column beside it.
- `s90` (90): the inset that makes the second skeleton bar of the cleanup shorter than the first.
- `bubbleMargin` (120): the empty margin at the leading side of a person's message bubble and of a subagent's answer, so they do not run the width of the conversation.
- `timelineTop` (160): the room above the first message of the conversation, under the header that floats over it.

**Semantic colours**

- `tile.terminal` (`#404040`): the dark grey tile of the Terminal page in Settings' sidebar, the same in light and dark.
- `projectColor.*` (red, orange, yellow, green, teal, blue, purple, pink, and mint, cyan, indigo, brown, gray, lime, fuchsia, which only a host's color has: `HostColor`, not `ProjectColor`): the muted hues of a project's tile (and of a host's header and box tint, `HostColor.tint`), the same in light and dark; `ThemeTests` pins each to the hue it was drawn from.
- `projectColorText.*` (the same 15): the step of each hue a name or a glyph is drawn in over its own tint (a terminal group's name and tile): a darker step in light and a lighter one in dark, where `projectColor` is too dim. Each keeps 4.5:1 over the header's tint (22 %, 30 % under the pointer) and the box's (16 %) over the sidebar of every one of the twenty themes; `ProjectColorTextTests` checks it, so a new theme or hue has to pass it.
- `projectColorSwatch.*` (the same 15, [ADR 0064](adr/design/0064-the-icon-picker-draws-its-colours-in-a-bright-step-of-their-own-and-its-menu-line-names-what-the-picker-holds.md)): the bright step of each hue for the colour swatches and the mark cells of the icon picker (`ProjectColor.swatch`, `HostColor.swatch`), a light value deepened to keep 3:1 over the popover and a bright dark one; `projectColor` is made for white initials and reads dim there. `ProjectColorSwatchTests` checks the hue, the 3:1 of a circle over the popover and of a mark over its cell.
- White initials stay readable over every `projectColor`.
- What waits for the person is `Color.attention` (yellow) in every view, a mark over it `Color.onAttention`, and AppKit's menus take `NSColor.attention`; orange is left for a value that is wrong or running out.
- `status.*`, `toolCall.*` and `attention.*`: the kinds of tool call, the slow call, the working, background and done marks and the approval, as light and dark pairs where they differ; the Sessions and Chat views read them, never a `Color(red:)`.
- `pullRequest.merged` (`#b86bf2`): the purple of a merged pull request's chip and dot.
- `attachment.*` (image, pdf, folder, log, data, archive, other): the tint of an attachment's chip by kind, the same in light and dark.
- `console.*` (text, added, removed, background): the dark terminal of a conversation's console and the added and removed lines on it, the same in light and dark.
- `harness.claude` and `harness.other`: the grey of a harness's name in a session row (Claude or another).
- `status.thought` (`#c9a1ff`): the violet of the agent's thinking and of the ring of a working session, the same in light and dark (`toolCall.thought` is the deeper one of the transcript's chips).
- `resultMark.*` (green, red): the disc of the check button's result, deeper than the system's colours so its white mark is not lost at 14 pt.
- `syntax.*` (keyword, string, number, comment, function, type): the colours of a code block's words, as light and dark pairs.
- `provider.*` (claude, codex, antigravity): the colour of each provider's bars in the Usage chart.
- `projectIcon.p01` to `p24`: the 24 muted colours a project's icon takes, 12 hues each in a fuller and a greyer tone, kept to the hue and brightness the white initials need for 4.5:1.
- `milestone.plain` (`#6e6e6e`): the grey of the transcript's marker for the plain steps (read, search, shell, other, mcp).

## The nine rules of a piece

A piece is a reusable building block of the look, named here and drawn once.
[ADR 0052](adr/design/0052-the-macos-app-is-split-into-three-targets-by-layer-and-each-target-by-area.md) has the reasons; each rule has one example.

1. **It is presentational: it takes values and actions, and never reads a store, a singleton, a file or a socket.**
   `AccountMark(symbol:initials:tool:tint:size:)` draws what it is given; the area that shows an account asks the account's identity and passes it.
2. **It keeps only passing visual state (hover, pressed, focus, an animation).**
   `SegmentedChoice` keeps which segment the pointer is over; the choice itself is a `Binding` the area owns.
3. **Its look comes only from design tokens, through the environment.**
   `CarrierButtonStyle` reads the accent from `pieceTheme` and the text size from `textScale`, never from `AppTheme.shared` or `TextSize.shared`.
   Every view does the same: the size comes from `.scaledFont(...)` and the accent from `.tint` (or `pieceTheme.accent` where a `Color` is needed); `Font.scaled` and `Color.themeAccent` no longer exist.
4. **Its API is small: an enum for its variants, a slot for content, a style or modifier over the system's control where one fits.**
   `CheckButton(skin:phase:)` takes a `Skin` and a `Phase`, not a handful of booleans; `AlertView` takes the buttons its two ways out cannot say in an `.actions` slot.
5. **Its states are listed in its catalog entry.**
   The entry of `FileTree` lists a folder on its way, a folder cut and a name cut in the middle, among others.
6. **Its accessibility is part of it: a label, the text size, contrast and keyboard focus.**
   `IconButton` always has a name, which is also its tooltip, and `CardChevron` is hidden from VoiceOver because its row says it.
7. **What it shows that is more than layout comes from a pure function in `CarrierCore`, and that function is tested.**
   `sliceCard(lane:)` makes the words and marks of a slice's card and `SliceCardTests` checks them; the view draws the result.
8. **It has one file, one catalog entry and the name it will have in every front-end.**
   `AlertView(_:icon:title:line:action:)` in Swift is `<AlertView variant icon title line action />` on the web.
9. **It moves to `UI/` when a second area needs it; a piece used by one area stays in that area.**
   `FilterChip` stays in `Features/Projects/` because only the Projects page draws it; `SelectMenu` is in `UI/Selects/` because most areas use it.

## The Components window

Carrier Dev (`./build-app.sh` with no version, [CONTRIBUTING](../CONTRIBUTING.md#developing-against-a-throwaway-folder)) has it in the Window menu: Components.
It draws the variants of the components listed in [`CarrierUI/COMPONENTS.md`](../apple/Sources/CarrierUI/COMPONENTS.md), with made-up words and a Light and Dark switch; a release build does not have it.
Its pages are `Carrier/Features/Components/`.

## The catalog

The components that have been unified are listed beside their code, in [`CarrierUI/COMPONENTS.md`](../apple/Sources/CarrierUI/COMPONENTS.md), and not here: `CarrierButtonStyle`, `CarrierButtonGroup`, `EmptyStateView`, `EmptyLine`, `AlertView`, `MessageFooter`, `composerSurface`, `PhoneMessageBox`, `ComposerChip`, `Quote`, `ReplyPillView`, `HistoryRail`.

One entry per piece: every type declared at the top level of a file under `CarrierUI/`, outside `Tokens/` and `Modifiers/`, and the pieces that are modifiers (`SettingsField`, `HoverCard`, `WorkCard`) or families of one file.
`Kind` is the folder, `File` is where it lives, `Web` is its name in a web front-end, `Takes` is its API, `States` are the ones it has (hover and pressed are the live piece's, where a piece has them).
Detail on how a screen uses a piece is in the sections after the catalog.

### SeparatedButtons
Kind: Buttons · File: `apple/Sources/CarrierUI/Buttons/CarrierButtonGroup.swift` · Web: `<SeparatedButtons>`
Takes: `height` (of the hairline, 16), its buttons as content (each child is a segment; one that is not there leaves no line).
States: at rest (a hairline between each two); the pointer over a segment (the one or two hairlines beside it at 0 opacity, same size, no layout shift, 0.12 s, none with Reduce Motion).
Use for: buttons that sit side by side with a hairline between them: ‹ › of the header, the Subagents and Processes capsule of a session's header and its Terminal and Files capsule. Not for: a separator that is part of a menu or a list (that is a `Divider`).

### ToolbarSearchField
Kind: Buttons · File: `apple/Sources/CarrierUI/Fields/ToolbarSearchField.swift` · Web: `<ToolbarSearchField>`
Takes: `query` (nil while closed), `placeholder`, `focused`, `onDismiss`.
States: closed (the Search pill); open (the field and its close button).
Use for: the search of a toolbar, which opens in place into a 220 pt pill: the button's width grows to the field's in 0.25 s while the two cross-fade, and what is beside it moves with it (the width is the view's own, so the row follows it). Not for: a field of a form (that is `SettingsField`).

### OverviewCard
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/OverviewCard.swift` · Web: `<OverviewCard>`
Takes: `fullWidthDividers`, its rows as content.
States: normal; with dividers across the whole width.
Use for: the card of a Carrier home section: rows divided by hairlines. Not for: Settings groups (that is `SettingsGroup`).

### OverviewLinkRow
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/OverviewLinkRow.swift` · Web: `<OverviewLinkRow>`
Takes: `action` (nil makes it a plain row), its content.
States: with an action (a chevron); plain.
Use for: a row of an `OverviewCard` that goes somewhere. Not for: a row of Settings (that is `NavigationRow`).

### OverviewTitle
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/OverviewTitle.swift` · Web: `<OverviewTitle>`
Takes: `title`, `detail`.
States: normal; with detail.
Use for: the title of a Carrier home section, above its card. Not for: a group of Settings (that is `SettingsGroup`).

### SkillGuideBoxes
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/SkillGuideBoxes.swift` · Web: `<SkillGuideBoxes>`
Takes: `boxes` (`SkillGuideBox`: a kind, a title and its lines, from `SkillStage.guideBoxes`).
States: ship; fix; review; post (each its three boxes: what Carrier gives the agent, what the skill does and what Carrier expects back).
Use for: the first step of the screen a stage's info button opens: three groups of Settings (`SettingsGroup`, with its title and a `Badge` at the end: In, You write this, Out), each a `SettingsTabCard` of 13 pt lines split by `SettingsDivider`, the middle one (the part the person writes) with the accent's edge at 60 %; each is read by VoiceOver as one thing and its text can be selected. Not for: a list of settings (that is `SettingsGroup`).

### SettingsGroup
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/SettingsGroup.swift` · Web: `<SettingsGroup>`
Takes: `id`, `title`, `footer`, `card` (false leaves the content on the panel's background, for content that is cards itself), `accessory` (a control at the right of the title), its rows as content, `.icon(image)` (a mark before the title: a host's icon over its projects), `.below { }` (an action under the card and outside it: Add Remote Host under its list; in a form it is at the right of the footer's line), and `.problem(text)` (what went wrong with the group as a whole, a refused save, over that line).
States: normal; with a footer; with an icon; with an accessory; without the card; with an action below; with a problem.
Use for: a group of rows of a Settings page: a title over a card, or a section of a form. A row's content that scrolls sideways takes `settingsFlushSides()`: no room at its sides, so it is cut at the card's edge (it keeps that room at the ends by reading `\.settingsFlushInset`). Not for: a card inside another card (pass `card: false`), and a list of things that open a screen of their own (that is a card of `NavigationRow`).

### SettingsTabCard
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/SettingsTabCard.swift` · Web: `<SettingsTabCard>`
Takes: Its rows as content.
States: normal (drawn inside `SettingsGroup`, and alone under Rows).
Use for: the card every group of rows sits on, rounded 14. Not for: a card in the feed (that is `WorkCard`).

### StatisticsCards
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/StatisticsCards.swift` · Web: `<StatisticsCards>`
Takes: `figures` (`StatisticsFigure`: `title`, `value`, `line`, `highlighted`, `warns`; made in `CarrierCore`, where their words are tested).
States: four in a row while each has the room its longest title and value need, two by two when the window is narrow; eight are two rows of four; one tinted with the accent (`highlighted`); a line in orange (`warns`).
Use for: the figures of a page of statistics, outside the section's container (`SettingsGroup(card: false)`): Dictation's overview and records, Usage's eight cards and records. Not for: a figure inside a row of Settings or a number that is part of a table (a `Text`).

### CardFactsGrid
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/CardFactsGrid.swift` · Web: `<CardFactsGrid>`
Takes: `facts` (label, value, kind: text, path, branch or account, and a detail line), `extra` (more rows, a slot).
States: each kind of fact; with extra rows.
Use for: the facts of a card that opens on a row: a path or branch cut in the middle on one line. Not for: the rows of a form (that is `SettingsTabRow`).

### CodeBlockView
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/CodeBlockView.swift` · Web: `<CodeBlockView>`
Takes: `name`, `file`, `code`, `copyText`, `isDiff`, `runs`, `diffLines`, `monospace`, `foldAfter`, `spare`, `diagram` (`.image(PlatformImage, expand: () -> Void)` when drawn, or `.failed(String)` when not), `keepsCode` (a binding to whether the drawing shows its code, for a list that drops its views).
States: normal; a diff; folded (a long block under Show more lines); with a drawing (Diagram or Code, and Expand; the drawing shrinks to fit, 360 pt tall at most); a drawing that failed (the code, and why); hover (Copy shows, live); on the iPhone Copy is always in view with a 44 pt target, one 44 pt button changes between the drawing and its code, and Show more lines is as tall as a finger.
Use for: a fenced block of an agent's message, coloured by what each piece of code is, and the raw text of a tool or of a failed turn. Not for: a line of output (that is `MonoLines`).

### HoverCard
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/HoverCard.swift` · Web: `<HoverCard>` around a row
Takes: `.hoverCard(enabled:) { card }` on a view: the card to open, and whether it may (false for a row that is dragged or renamed: it closes and does not open; it also stays shut while any menu is open).
States: normal (point at the row and rest; the card opens beside it).
Use for: a card that opens beside a row when the pointer rests on it. Not for: a menu (that is the system's).

### WorkCard
Kind: Cards · File: `apple/Sources/CarrierUI/Cards/WorkCard.swift` · Web: `<WorkCard>`
Takes: `.workCard()` on a view.
States: normal.
Use for: the shell of a card in the feed: a fill and glass, rounded 12 (22 on the phone, `WorkCard.radius`: the tool group, the epic's slices). Not for: a notice (that is `AlertView`).

### Badge
Kind: Chips · File: `apple/Sources/CarrierUI/Chips/Badge.swift` (tones: `CarrierCore/Theme/BadgeTone.swift`) · Web: `<Badge>`
Takes: `Badge("Word", tone:, icon:, trailingIcon:, dot:, style:, size:)` or `Badge(tone:, style:, size:) { content }` for content of its own. `tone` is a `BadgeTone` (neutral, accent, success, warning, danger, info, merged, or `.color(RGBA)` for a colour that is data); `style` is `soft` (a fill: a state), `outline` (an edge: a tag), `solid` (the tone deepened under a white word: a count over an icon, a filter that is on, a hint to press), `subtle` or `ghost` (grey that follows the row's `rowState`, the second with no fill at rest: the pieces of a sidebar row); `size` is `regular` (11 pt) or `small` (10 pt).
States: one per tone in each style; with an icon, a dot or an arrow; with content of its own; long (one line, cut at the end).
Use for: every capsule with a word, a count or a tag in it. It replaces `StatusChip`, the icon badge and the capsules each view drew by hand: a new one is not drawn, it is a `Badge`. Not for: a pull request in a line (`PullRequestChip`) or a button on glass (`ToolbarPillButton`).

### CheckMarkBox
Kind: Chips · File: `apple/Sources/CarrierUI/Chips/CheckMarkBox.swift` · Web: none yet
Takes: `on`.
States: chosen; not chosen. The row or button around it gives it its name, its disabled look and its selected trait.
Use for: a row that is one of several to choose: a repository of Fleet's setup, a worktree or branch to remove. Not for: a setting (that is a `Toggle`) nor the one chosen of a list (that is `ChosenMark`).

### ChosenMark
Kind: Chips · File: `apple/Sources/CarrierUI/Chips/ChosenMark.swift` · Web: `<ChosenMark>`
Takes: Nothing.
States: selected.
Use for: the mark of the chosen row of a list: a white tick on the accent. Not for: a switch (that is a `Toggle`).

### HostPill
Kind: Chips · File: `apple/Sources/CarrierUI/Chips/HostPill.swift` · Web: `<HostPill>`
Takes: `icon` (an image, a host's icon at 10 pt), `name`, `answering` (false wears the name in the attention colour). Its fill follows the row's state (`rowState`) as `SessionProcessMark`'s does.
States: normal; warning (the host does not answer); long (the name ends in an ellipsis past 96 pt).
Use for: the host a session lives on, in a small grey capsule after the place on a row's second line, in any order that mixes hosts; This Mac's rows have none. Not for: a section that already says the host (the By host order) nor for a state in words (that is `Badge`).

### HostTag
Kind: Chips · File: `apple/Sources/CarrierUI/Feed/HostTag.swift`
Takes: `place` (a `HostPlace`: the other host's name and `HostIcon`). `HostGlyph(icon, size:)` is the host's mark alone, the one the `@` list draws.
States: one; long (the name is cut at the end).
Use for: the other host a session a card or a row names lives on. Not for: a sidebar row's host (`HostPill`).

### PullRequestChip
Kind: Chips · File: `apple/Sources/CarrierUI/Chips/PullRequestChip.swift` · Web: `<PullRequestChip>`
Takes: `number`, `dot` (the state's colour), `link`.
States: plain; with a state dot; with a link (an arrow, opens GitHub).
Use for: "PR #736" with a dot for its state. Not for: a state in words (that is `Badge`).

### SkeletonRow
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/SkeletonRow.swift` · Web: none (`SkeletonBar` is its bar)
Takes: `variant` (the lines' lengths, so rows in a column do not look stamped) and `compact` (a 32 pt tile and two lines, the shape of a picker's row, in place of the 38 pt tile and three). `SkeletonBar` takes `width`, `height` and `radius`.
States: loading (a light sweeps over the grey bars, moved by Core Animation; still with Reduce Motion).
Use for: the shape of a project's row (a tile and three lines) while the list it belongs to is first read, so the card keeps its height when the rows arrive; `SkeletonBar` alone for a line of text that is on its way. Not for: a screen with nothing yet to shape (that is `EmptyStateView`'s loading) or a list that is being read again (it keeps its rows).

### FloatingActionBar
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/FloatingActionBar.swift` · Web: none yet
Takes: `title` (what is selected, in words), `name` (what VoiceOver calls the bar), `actions` (`FloatingActionBar.Action`: a title, an `icon` when the word is not enough, and a closure; the last one is the main one), `closeName`, `close` (both optional: with no `close` there is nothing to let go of).
States: with actions (the words, a quiet capsule button for each action but the last, the last in the accent, and a button that lets go); one action; no actions and no close (a count of what is under way). Its buttons keep their words whole. Floated at the foot of a Settings page, it goes in the `SettingsFootKey` preference (`CarrierUI/Modifiers/SettingsFoot.swift`), never in an overlay of the page: the page scrolls, and the window draws the foot outside the scroll, with room under the last row.
Use for: what can be done to a selection, floated at the foot of what it is a selection of: the lines of a file (Copy, Attach to message). It sits on glass over the content and moves nothing. Not for: a notice (that is `AlertView`) or a word that says something was done (that is `Toast`).

### Twinkle
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Twinkle+macOS.swift` · Web: none
Takes: nothing.
States: working (the spark turns a little and dims, 2.4 s a turn); still (a hidden window, Reduce Motion).
Use for: the spark of thinking at the head of a tool group's line. One Core Animation animation on a layer (`SparkGlyph`). Not for: a spinner (that is `SpinningRing`).

### PulsingDot
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/PulsingDot+macOS.swift` · Web: none
Takes: nothing.
States: running (the dot beats, 0.8 s each way); still (a hidden window, Reduce Motion).
Use for: a process, a subagent or a session that runs, in the lists of the window's header. One Core Animation animation on a layer (`DotView`). Not for: a spinner (that is `SpinningRing`).

### SparkGlyph
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Twinkle+macOS.swift` · Web: part of `Twinkle`
Takes: `icon`, `size` (at the default text size: it follows the person's setting), `color`, `looking`.
States: drawn with `Twinkle`.
Use for: the glyph that turns a little and dims, as a layer drawn in `color`. Not for: an icon that does not move (that is `Glyph`).

### SparkView
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Twinkle+macOS.swift` · Web: part of `Twinkle`
Takes: `size`; `reduceMotion`, `looking`.
States: drawn with `SparkGlyph`.
Use for: the AppKit view that holds the spark's layer and stops it by the rings' rule. Not for: a view (that is `Twinkle`).

### Toast
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Toast.swift` · Web: none yet
Takes: `text`.
States: normal; long (two lines at most).
Use for: a short word, on glass, that floats over the content for a moment to say that what the person asked for is done and nothing else on screen shows it (Attached to the message, Path copied). It takes no clicks. The owner puts it up and takes it down after about two seconds, and tells VoiceOver (`NSAccessibility.post(.announcementRequested)`), which does not read what appears. Not for: a problem (that is `AlertView`) or a choice (that is a notice with actions).

### GlowEdge
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/GlowEdge+macOS.swift` · Web: `<GlowEdge>`
Takes: `color`, `waiting`, `moves`, `cornerRadius`.
States: working (an arc goes round); waiting (the edge breathes); still (no motion).
Use for: the glow on a card's edge while an agent works or waits. Both motions are Core Animation layers that the render server runs (`GlowEdgeView`: a conic gradient that turns inside a mask of the edge's stroke, or the stroke breathing), so nothing in the app ticks them; they stop by the rule of the rings (a hidden window, `Viewing`, Reduce Motion). Not for: a progress bar (that is `SegmentedProgress`).

### ProblemLine
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/ProblemLine.swift` · Web: `<ProblemLine>`
Takes: `text`, `size`, `announces` (says it to VoiceOver when it appears or changes).
States: error.
Use for: a line that says what went wrong, in orange. Not for: a problem of the whole page (that is `AlertView`).

### RollingTitle
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/RollingTitle.swift` · Web: `<RollingTitle>`
Takes: `text`, `waiting`.
States: normal; waiting (quiet, with a shimmer); the roll when the text changes (live).
Use for: a session's title in the sidebar, which rolls when it changes. Not for: a title that never changes.

### Shimmer
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Shimmer+macOS.swift` · Web: `<Shimmer>` around a text
Takes: `active`.
States: normal; working (a light sweeps over the text).
Use for: a light over a text that is being written. The light is a layer that Core Animation moves (`Sweep`), masked by the text; still, it rests outside the text. Not for: a spinner.

### Sweep
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Sweep+macOS.swift` · Web: none
Takes: `tint`, `period`, `span`, `from`, `to` (the band's width and where its middle starts and ends, as parts of the width).
States: sweeping; still (it rests at `from`, outside, so it shows nothing).
Use for: a band of light that goes across what it is masked or clipped by (`Shimmer`, `SkeletonBar`), as one Core Animation animation of `SweepView`.
It reads `Viewing` in its body and passes it down, because an update of an `NSView` does not track it.
Not for: a light that follows live values (that is `DictationIndicator`, which draws it each frame).

### SweepView
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/Sweep+macOS.swift` · Web: part of `Sweep`
Takes: the same as `Sweep`; `tint`, `reduceMotion`, `looking`.
States: drawn with `Sweep`.
Use for: the AppKit view that holds the light, keeps its place in the cycle when the width changes and stops by the rings' rule. Not for: a view (that is `Sweep`).

### FlowLines
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/FlowLines+macOS.swift` · Web: none
Takes: `lines` (`FlowLine`), `pulse` (the rectangle rings leave from, optional), `pulseColor`.
States: moving (two dots travel along each line, one when there are more than ten); still (nothing is drawn: a hidden window, `Viewing`, Reduce Motion).
Use for: the motion over a map of who connects to whom (Settings › Server › Network map). It draws only what moves; the view under it draws the lines and their ends, so the map reads the same while still. Not for: a line that does not move, or progress.

### FlowLine
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/FlowLines+macOS.swift` · Web: part of `FlowLines`
Takes: `path` (from who connects to who accepts), `color`.
States: drawn with `FlowLines`.
Use for: one line of `FlowLines`. Not for: a view.

### FlowLinesView
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/FlowLines+macOS.swift` · Web: part of `FlowLines`
Takes: the same as `FlowLines`; `reduceMotion`, `looking`.
States: drawn with `FlowLines`.
Use for: the AppKit view that holds the dots and the rings and stops them by the rings' rule. It makes its layers again only when a path changes, never for a color. Not for: a view (that is `FlowLines`).

### GlowEdgeView
Kind: Feedback · File: `apple/Sources/CarrierUI/Feedback/GlowEdge+macOS.swift` · Web: part of `<GlowEdge>`
Takes: `tint`, `cornerRadius`, `waiting`; `reduceMotion`, `looking`.
States: drawn with `GlowEdge`.
Use for: the AppKit view that holds the arc and the breathing edge and stops them by the rings' rule. Not for: a view (that is `GlowEdge`).

### NumberField
Kind: Fields · File: `apple/Sources/CarrierUI/Fields/NumberField.swift` · Web: `<NumberField>`
Takes: `key`, `value` and `unparsable` (bindings), `parse`, `format`, `step`.
States: normal; error (an orange ring, from the row's `problem`); focus (live).
Use for: a number with minus and plus buttons that Save follows as it is typed; the field is one line, 24 pt tall like the buttons and as wide as the digits typed need (at least 42 pt), so a long number is not cut. Not for: a text (that is `SettingsField`).

### SettingsField
Kind: Fields · File: `apple/Sources/CarrierUI/Fields/SettingsField.swift` · Web: `<TextField>`
Takes: `.settingsField(width:icon:focused:)` on a `TextField`.
States: empty; with text; with an icon; error (an orange ring); focus (live).
Use for: a text field of a form: a quiet fill and the accent as its ring. Not for: a search of a sidebar (that is `SidebarSearchField`).

### GlassSearchField
Kind: Fields · File: `apple/Sources/CarrierUI/Fields/GlassSearchField.swift` · Web: `<SearchField>`
Takes: `text` (a binding) and `prompt`; `size` (`.regular`, `.large` or the iPhone's `.touch`), `icon`, `label` (what VoiceOver says; the prompt when nil) and `focus` (the caller's own, which then owns Escape too).
States: empty; with text (the clear button); focus (live: the system's focus colour as the ring, the theme's accent on `.large` and `.touch`); invalid (`\.settingsInvalid`: an orange ring).
Use for: the search of a Settings page that is a list (Providers, Projects), in a card-less `SettingsGroup(title: "", card: false)`, and the explorer's filter by name at the top of its tree's column: a 28 pt glass capsule, the loupe and the text at 13, Escape clears it. `.large` (40 pt, 15 pt text) heads a sheet in the place of its title (`PickerFrame`). `.touch` (46 pt, 16 pt text) is the iPhone's search that floats at the foot of a list (New session's project picker). Not for: a field of a form (that is `SettingsField`) nor the search of the sidebar (that is `SidebarSearchField`).

### FindBar
Kind: Fields · File: `apple/Sources/CarrierUI/Fields/FindBar.swift` · Web: `<FindBar>` (`role="search"`)
Takes: `placeholder` ("Find in README.md"), `query`, `count` (what it says of the matches), `hasMatches`, `focus` (held by the caller, which gives the keyboard to the field when the bar opens), `previous`, `next`, `close`.
States: empty (nothing typed, no count, the move buttons off); with matches ("2 of 5", the move buttons on; Return goes to the next and ⇧Return to the previous); no results ("No results", the move buttons off). Esc runs `close`.
Use for: finding a word in what is open, a bar of its own under the tabs of the explorer's preview; it counts and moves, the caller draws the matches (`CodeView`'s `matches`). The count is read to VoiceOver as it changes. Not for: the search of a sidebar section (that is `SidebarSearchField`) or of a Settings list (that is `GlassSearchField`).

### SidebarSearchField
Kind: Fields · File: `apple/Sources/CarrierUI/Fields/SidebarSearch.swift` · Web: `<SidebarSearchField>`
Takes: `placeholder`, `text`, `focus`, `close`.
States: empty; with text (a clear button).
Use for: the search of a sidebar section, a row of its own. Not for: a toolbar search (that is `ToolbarSearchField`).

### CodeView
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/CodeView.swift` · Web: `<CodeView>`
Takes: `lines` (`CodeLine`: its number, its tokens and its width, from `codeLines`), `monospace` (the monospace settings: font, line height, wrap), `focus` (a `LineFocus`: the line a link of the conversation asked for, with a count that moves each time one asks), `matches` (`FindMatch`: a row and where in it, from `findMatches`), `current` (the index of the one the person is on), `selection` (a `LineSelection`: the lines the person selected), `select` (the number of a line and whether ⇧ was held; nil leaves the numbers as text), `move` (an arrow, and whether ⇧ was held), `clear` and `confirm` (Escape and Return).
States: normal (numbers, the app's code colours, a line that wraps); a long line (scrolls sideways when the settings say not to wrap; a line over 2,000 characters goes on in rows with no number); at a line (`focus`: the line is scrolled to the middle and drawn on a fill of the accent, as are the rows a long line goes on in; a line the text does not have draws and scrolls nothing); with matches (each drawn on a quiet fill of the accent and the current one on a stronger one, scrolled to the middle each time it changes); a selection (the number of a line is a button, ⇧ goes on from the last one as a range, and the selected lines are drawn on a stronger fill of the accent, a line that went on in rows as a whole; once the text has the keyboard the arrows move the selection, ⇧ extends it, Return confirms it and Escape lets go of it, and a click on the text lets go of it).
Use for: the text of a file beside its tree, a row at a time so only what is on screen is laid out; with `select` each number is read by VoiceOver as "Select line N", with an action to select up to it, and without it the numbers are not read; a selection of the text stays within its line. Not for: a block of an agent's message (that is `CodeBlockView`) or a line of output (that is `MonoLines`).

### FileList
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/FileList.swift` · Web: `<FileList>`
Takes: `entries` (`SessionEntry`, folders first as the host sends them), `open` (an entry).
States: normal (icon and name, size and date); long (a name too long for its width is cut in the middle, and the date column then the size column go before the name does); an ignored file is dimmed; hover (live).
Use for: the entries of a folder when it is the open item of the explorer: a click opens a folder in the tree and a file in the preview; a folder has no size, since its directory's says nothing. VoiceOver reads the name and its kind. Not for: the folders and files of a tree (that is `FileTree`).

### FileDiffView
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/FileDiffView.swift` · Web: `<FileDiffView>`
Takes: `rows` (`DiffRow`: its sign and text, from `cardDiff`), `style` (`DiffStyle`: unified or split), `monospace` (the monospace settings: font, line height, wrap).
States: normal (unified: removed lines in the failed colour and added ones in the done colour, each over a quiet tint of it, and a quiet row with each hunk's range); split (removed on the left and added on the right, paired in order, a hunk across both); long (a line that scrolls sideways when the settings say not to wrap).
Use for: the diff of one file beside its tree, a row at a time so only what is on screen is laid out; the sign is a column of its own, so a selection copies only the text and stays within its line. A change is said to VoiceOver by its word ("added", "deleted") and not by the colour alone. Not for: an edit's lines in the conversation's console (that is `DiffView`) or the files of an epic with their counts (a changed-files row).

### FileTree
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/FileTree.swift` · Web: `<FileTree>` (`role="tree"`)
Takes: `rows` (`FileTreeRow`: path, depth, kind, whether git ignores it, its change mark, whether a folder holds changes and the folder of a row of a flat list, and the words VoiceOver says in place of a detail too short to be said, from `fileTreeRows`, `changedFileRows` or `fileSearchRows`), `selected`, `menu` (optional: the groups of `FileTree.Action` a row offers, as its context menu), `click` (a row), `press` (a `FileTreeKey`; the owner answers with the rows and the selection, `fileTreeStep`), `choose` (optional: Return calls it instead of opening the folder), `label` (what VoiceOver calls the tree, "Session files" unsaid) and `flat` (a list of matches: no chevrons).
States: normal (closed and open folders, a file, a link, an ignored one dimmed); hover; chosen (a quiet fill, and an accent ring while the tree has the keyboard); a folder on its way (`SkeletonBar` rows); a folder cut (a plain `AlertView` at its end); a long name (cut in the middle); changed (a letter at the right, M in the attention colour, A and U in the done colour, D in the failed one; a folder with changes inside has a dot in the attention colour); a flat list (each name with its folder after it, cut at the front, and a plain `AlertView` at its end when cut); the files a search found (the same list, in the host's order, with the note "only the best 50 matches are shown" at its end); a context menu (live, with `menu`: the owner says when it opens the groups of actions the row offers, a divider between groups).
Use for: folders and files that open in place. A row is 24 pt and grows with the text, indented by its level; VoiceOver reads the name, the kind, open or closed and the level. A change is said by its letter and, to VoiceOver, by its word, never by the colour alone. Not for: the changed files of an epic, with their counts (a changed-files row).

### ImagePreview
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/ImagePreview.swift` · Web: `<ImagePreview>`
Takes: `image` (`FileImage`: the bytes the host sent, their pixels and their size in bytes, from `fileImage`), `name` (the file's, for VoiceOver).
States: image (at its own size on a quiet tile, with "W × H px · size" under it); long (narrower than the picture: it shrinks to the room and never grows past its own size).
Use for: a picture of the explorer's preview, decoded once when it arrives. Not for: a picture the app draws itself (an icon, a project's picture).

### Glyph
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/Icons.swift` · Web: `<Icon>`
Takes: `icon` (an `AppIcon`), `size`, `bold`, `label` (for an icon that is a state on its own); `Label(_:icon:)`; the effects `glyphSpinning`, `glyphBouncing`, `glyphKick`, `glyphPulsing`.
States: normal; large; bold (a white mark on a colour); working (turning); each icon set (Tabler, Lucide, SF Symbols).
Use for: an icon of the interface in the set the person chose. Not for: an icon the system draws (a menu's keeps its SF Symbol).

### IconImages
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/Icons.swift` · Web: the icon set's own image lookup
Takes: `image(_:set:weight:bold:pointSize:)`, `inline(_:side:set:weight:)`.
States: each icon set (drawn with `Glyph`).
Use for: the image of an icon where a view cannot go: an attachment, a layer, an inline text. Not for: a view (that is `Glyph`).

### FileIconImages
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/FileIconImages.swift` · Web: the file icon theme's own image lookup
Takes: `image(_:)` with the URL `fileIcon(_:in:)` gives; a view reads the set from `pieceTheme.fileIconSet`.
States: each file icon set (Material, Catppuccin, Symbols, Charmed), files and folders, in its own colours, with its light variant on a light appearance where the set has one.
Use for: the icon of a file's type or of a folder. Not for: an icon of the interface (that is `Glyph`).

### FileIconView
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/FileIconView.swift` · Web: the file icon theme's `<img>`
Takes: `path` (one that ends in `/` is a folder), `size`; the set is `pieceTheme.fileIconSet`.
States: each file icon set, a file and a folder.
Use for: a file's or a folder's icon in a row. Not for: an icon of the interface (that is `Glyph`).

### Avatar
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/Avatar.swift` · Web: `<Avatar>`
Takes: `Avatar(size:, shape:, fill:, badge:) { side in face }`, or `Avatar(initials:, color:, image:, mark:, size:, shape:, badge:)` for a coloured one that shows the photo, else the mark, else the letters (so a photo that has not arrived leaves the letters). `size` is `.xs` 14, `.sm` 22, `.md` 32, `.lg` 38 or `.xl` 72 (an `AvatarSize(n)` for the odd one); `shape` is `.tile` (a rounded square whose corner is the tile radius at 32 and a fixed part of the side at any other size) or `.circle`; `fill` is `.neutral` (a quiet grey, the mark in the text colour), `.color(c)` (white on `c`), `.tone(t)` (a `BadgeTone`'s soft fill and word, kept at 4.5:1), `.soft(c, opacity:)` (a colour under a face that has its own), `.glass(c?)` (the app's glass, tinted with `c` and white on it; flat with Glass off) or `.clear`; `badge` is `.dot(color)`, `.disc { account's mark }` or `.view(side:) { … }`, centred on the edge of the shape at its lower right (a circle's rim, a tile's rounded corner, never the empty corner of a circle's box).
States: each size in both shapes; each fill; with a photo, a mark, letters; with each badge.
Use for: who or what a thing is, standing alone: a project, a bot or a role, an account, a provider, a server, a session's profile, the tile at the left of a row. A mark in a line of text or a menu is an `AccountMark`, not an avatar. Not for: a file's type (that is `FileIconView`), a state (that is `Disc` or `StateMark`) or a word (that is `Badge`).

### AvatarGroup
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/Avatar.swift` · Web: `<AvatarGroup>`
Takes: the items, `id`, `max` (3), `size`, `shape`, `label` (what VoiceOver reads for the whole group), `fill` (of the "+n"), `expandsOnHover` (true), and the item's avatar.
States: all of them; more than `max` ("+n", one more of the same size); one over `max` (that one is drawn, not counted: `AvatarGroupLayout`); under the pointer (the avatars spread and the hidden ones come in, with a spring; instant with Reduce Motion).
Use for: several things that are one (the providers a session worked with, the kinds of step of a folded tool group, as 18 pt circles (`LogMetrics.node`) drawn like the nodes of its rows, four before the "+n"). Each avatar is cut where the next covers it, so the overlap shows the background of any row, selected or not, and not a ring of a colour. In a row of the sidebar it widens to the left under the pointer and the text beside it gives way. Not for: a list the person reads one by one.

### AccountMark
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/AccountMark.swift` · Web: `<AccountMark>`
Takes: `symbol`, `initials`, `tool`, `tint`, `size`.
States: with a symbol; with initials; with the tool's mark.
Use for: the mark of an account in a line of text, a menu or a button, and the face of an `Avatar` that stands for one. Not for: a provider (that is `ProviderMark`) or an account on its own (that is an `Avatar`).

### BrandLogo
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/BrandLogo.swift` · Web: `<BrandLogo>`
Takes: Nothing; a dev build draws it in pink with a DEV MODE badge.
States: normal.
Use for: the logo in the sidebar's top row, at its natural size (the row, `SidebarTopRow`, centres it in the sidebar's width, and keeps it clear of the window's buttons, the sidebar's button and the update pill, which the window puts over the row). Not for: anywhere else.

### CardChevron
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/CardChevron.swift` · Web: `<CardChevron>`
Takes: `open`, `width`.
States: folded; open.
Use for: the chevron at the end of a card's line, right when folded and down when open. Not for: a row that opens a screen (that is the chevron of `NavigationRow`).

### Disc
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/Disc.swift` · Web: `<Disc>`
Takes: `color`, `mark`, `symbol`, `size`.
States: normal; told apart by shape (the symbol in its colour).
Use for: a state's disc: a filled circle with a white mark. Not for: a state with a word (that is `Badge`).

### ProjectIcon
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/ProjectIcon.swift` · Web: `<ProjectIcon>`
Takes: `initials`, `color`, `mark`, `image`, `working`, `background`, `finished`, `scratch`, `side` (32 by default, `ProjectIcon.heroSize`, 72, at the head of a project's page: the corner, the mark and the letters grow with it).
States: initials; a mark; an image; large; working (an arc goes round); waiting (cyan); finished (green); scratch (a dashed outline round the pencil, neutral grey when active).
Use for: a project's icon: an `Avatar` of glass tinted with its colour (its colour as a flat fill with Glass off), with the working ring over it. `solid: true` always wears its colour: the projects of Settings, where the tile is also what the person chooses. Not for: an account (that is an `Avatar` with an `AccountMark`).
A scratch session's tile (`scratch: true`, from the row's flag, ADR 0105) is its own and never a project colour: a dashed 1.5 pt outline (`strokeBorder` with a dashed `StrokeStyle`, drawn by the tile in plain SwiftUI on both platforms; an SVG would lose its dashes on the iPhone) round `ProjectIcon.scratchMark` (the pencil), the outline at the secondary colour at 0.6 opacity and the glyph in secondary at rest, and when the row is hovered or selected the glass tinted `ProjectIcon.scratchColor` (the grey of the palette's hues) with a white glyph and outline.
It ignores `color`, `image`, `mark` and `initials`.
On the Mac `ProjectIcon(base:host:name:colorKey:scratch:)` takes the row's flag and then looks no project up; the session row, the Sessions page row, the Archive row and the hover card pass it.

### ProviderMark
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/ProviderMark.swift` · Web: `<ProviderMark>`
Takes: `name` (the tool), `size`.
States: each tool's mark; a tool with none (its first letter).
Use for: the mark of a provider in the text colour, centred by where its drawing is (Codex's sits high in its box, so it is moved), as a face of an `Avatar`. Not for: an account's own mark (that is `AccountMark`).

### FleetActivityViews
Kind: Epics · File: `apple/Sources/CarrierUI/Epics/FleetActivityViews.swift` · Web: none (only the Mac app has the Fleet activity)
Takes: `FleetActivityMark` a height; `FleetActivityLeading`, `FleetActivityPlace`, `FleetActivityTrailing` and `FleetActivityBottom` the `FleetActivityContent` the app sent, `FleetActivityStep` and `FleetActivityNarrow` too; the ones with a step, whether it is old (`stale`); `FleetActivityBottom` also the scheme its button opens, this app's own by default.
States: working (purple), needs you (amber), failed (red), ready (green) and waiting for its quota (grey), each with a symbol of its own; closed (the mark, with the count when there are several, and the step in its colour); narrow (the mark and the step's symbol, or the slices alone); open (the repository and the step at the sides of the camera, then the title and the line; of an epic that runs, the time in the step at the end of the title's row, 14 points and grey, and 14 under the words the bar of its steps, 8 high: 20 wide each and 5 apart, the current one with the rest and cut in its slices 2 apart, full or at 55%, the done ones green and the ones to come grey, or outlined when states are told apart by shape; of a stop and of a ready one, at most three lines and a button under them, a capsule as wide as the text and 36 high in the colour of the state, with black text, which fits in the 160 points of the system); open with several (the count in the place of the repository, and a row of 15 points for each of at most three, the title cut and the step whole, then how many more; a lead with a button is drawn as one epic is, and the last of its three lines says how many more there are; `FleetActivityViewsTests` holds the height); old, drawn grey, with "No recent news" in the place of the line or of how many more there are, and no time.
Use for: what the widget extension draws in the Dynamic Island or the menu bar ([fleet-activity](macos/fleet-activity.md)). Not for: a view of a window. macOS draws it over black and the extension cannot read the app's preferences, so its colours are the dark ones and its text has the sizes of [the baseline](research/mac-live-activity-spike.md#the-open-view-the-baseline), whatever the theme and the text size are.

### StateGlyph
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/StateGlyph.swift` · Web: `<StateGlyph>`
Takes: `look` (ring, disc or hollow), `label`.
States: working (a turning ring); done and error (a disc with a mark); waiting (a hollow circle).
Use for: the glyph of an epic's state, 20 points square. Not for: a one-off status (that is `StatusMark`).

### StateMark
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/StateMark.swift` · Web: `<StateMark>`
Takes: `text`, `symbol`, `size`, `weight`.
States: normal (its text); told apart by shape (its symbol).
Use for: what a state wears inside its glyph. Not for: a mark on its own.

### StatusMark
Kind: Icons · File: `apple/Sources/CarrierUI/Icons/StatusMark.swift` · Web: `<StatusMark>`
Takes: `symbol`, `color`, `label`.
States: done; warning; failed.
Use for: a state as a 16 pt round mark with a white symbol. Not for: a state of an epic (that is `StateGlyph`).

### FlowLayout
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/FlowLayout.swift` · Web: `<Flow>` (flex wrap)
Takes: `spacing`.
States: normal (a row that wraps).
Use for: chips of different widths that start a new row when the next does not fit. Not for: columns of equal width (that is `EqualWidthRow`).

### EqualWidthRow
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/EqualWidthRow.swift` · Web: `<EqualWidthRow>` (grid of equal columns)
Takes: Its children.
States: normal.
Use for: children side by side, each as wide as the widest, or with `fills` sharing the width given. Not for: chips that wrap (that is `FlowLayout`).

### TickingTimeline
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/LookingTimeline.swift` · Web: `useTicker(every)`
Takes: `every` (seconds), `content`.
States: working (a clock that ticks); still (nobody looks: only its first tick).
Use for: a clock ("Working for 1m 23s") that stops while nobody can see the window. Not for: an animation (that is `MovingTimeline`).

### MovingTimeline
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/LookingTimeline.swift` · Web: `useFrames()`
Takes: `content`.
States: working (a moving dot).
Use for: an animation at most 30 frames a second that stops while nobody can see the window, when it draws something SwiftUI must compute each frame: today only `DictationIndicator`, whose width follows the voice. A motion that only repeats (a light that goes round, a sweep, a spark) is a Core Animation layer instead (`GlowEdge`, `Shimmer`, `Twinkle`, `SkeletonBar`, the rings): it costs the app nothing per frame. Not for: a clock (that is `TickingTimeline`).

### LookingSchedule
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/LookingTimeline.swift` · Web: part of `useTicker`
Takes: `period`, `paused`.
States: drawn with `TickingTimeline`.
Use for: the schedule `TickingTimeline` runs on. Not for: a `TimelineView` of your own, which would keep drawing in a hidden window.

### SettingsDivider
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/SettingsDivider.swift` · Web: `<Divider>`
Takes: `vertical`.
States: horizontal; vertical.
Use for: the line between two rows: one whole point, quiet. Not for: the system's `Divider`, a grey hairline that stands out on dark themes.

### SettingsPageBody
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/SettingsPageBody.swift` · Web: `<SettingsPage>`
Takes: `reset` (what the toolbar's menu runs after asking), its groups as content.
States: normal (a column of cards here; a native form on a page that is one).
Use for: what a Settings page is made of. Not for: a screen of its own.

### SettingsPreview
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/SettingsPreview.swift` · Web: `<SettingsPreview>`
Takes: Its sample as content.
States: normal.
Use for: a sample of what the rows around it change, inside their group. Not for: a card on its own.

### LayoutPreview
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/LayoutPreview.swift` · Web: none
Takes: `layout` (`LayoutMetrics` of `CarrierCore/Theme`: cards and border; the radius is a fixed 12 and the gap a fixed 8), `glass` and `sidebarColor` (the color of a solid sidebar, nil while it is see-through); it reads no preference, so a page can show a choice before it is saved.
States: normal (cards with a border, glass); no border; no cards (the panel rests flat on the window and follows its rounded corner at the bottom and the right); flat (the message box a quiet fill and a fine edge); a solid sidebar (a card with cards, a column with a line at its right without); in light and dark.
Use for: the picture of the window's layout at the top of Appearance's Layout group, inside `SettingsPreview`: a miniature of the window, 360 by 220 pt: the rounded window with its three traffic lights, the sidebar (a few rows, the first selected, no block behind the others, as the real one does), the toolbar over the panel (a navigation pill, the title, two round buttons) and the panel with a message, two lines of reply and its message box. Three levels over the window's colour (a fill, a line, the accent for the message); the corners, the gap and the card's inset are drawn at 0.6 of their size, so the card has the window's own corner (the radius is the window's 12); the message's corner is concentric with the card's (`LayoutMetrics.innerRadius`). It has no text, and VoiceOver reads one line. Not for: a screen of the app (it is a sketch) or a place that needs the live preferences (the message box is drawn glass or flat from `glass`, not from `glassSurface`).

### WindowHeader
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/WindowHeader.swift` · Web: `PageHeader`
Takes: `leadingInset` (how far the first item is from the left: `HeaderMetrics.leadingInset(sidebarShown:fullScreen:)`, an `edge` with the sidebar shown, and with it hidden room for the window's three buttons and the sidebar's button, which are not in the header), `leading` (‹ › and the title: cut, never wrapped, to make room) and `trailing` (what the page contributes: keeps its size). Sizes and places are `HeaderMetrics` (`CarrierCore/Theme`): 44 pt tall, items 8 pt from the sides and the top (the 28 pt capsules leave 8 below too) and 8 apart, the title 4 more from ‹ › (`HeaderMetrics.titleGap`).
States: normal (sidebar shown); sidebar hidden, with room for the buttons, and a long title (cut).
Use for: the top row of the main window's detail column, in place of a system toolbar: inside the card with Cards on, on the window's surface with Cards off, flat (no glass; a page's glass items bring their own). It is a place to drag the window by and to double-click as the Mac is set to (`windowDragArea`); the buttons in it still get their clicks. Not for: Settings' window (that keeps its native toolbar).

### SidebarSplit
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/SidebarSplit.swift` · Web: none (a flex row with a resizable first column)
Takes: `shown` (the sidebar in or out of the window), `width` (what the sidebar opens at, kept inside `SidebarStore.widthRange`), `resized` (told the width once, when a drag of the divider ends, to keep it) and the `surface` (what the sidebar rests on, as wide as the sidebar shows; clear when it is see-through), `sidebar` and `detail` views, one view each. It reads no preference.
States: normal (the gap between the sidebar and the card is the divider, nothing drawn in it); closed (only the detail, the sidebar invisible under it).
Use for: the main window's two columns (`PanelView`), in place of `NavigationSplitView`, whose sidebar paints its own glass and leaves a seam. It draws no surface but the one it is given: the window's (`PanelBackground`) is under both columns. The sidebar is laid out at its final width and never moves, so its rows are not laid out at each step: hiding it, it fades out, shrinks to 90% and blurs 16 pt in 0.15 s while the detail grows over it (one animated value, `reveal`, `.smooth(duration: 0.25)`; none of it with Reduce Motion); the detail takes the whole width and keeps 560 pt in a narrow window (`SidebarStore.shownWidth`; the sidebar never goes under 280). The divider is the 8 pt gap at the sidebar's right edge: the resize cursor, a drag that follows the pointer, and for VoiceOver an adjustable value (20 pt a step); it takes no pointer while the sidebar is hidden. A sidebar that is out for good takes no focus and is hidden from VoiceOver; in the tree it is labelled "Sidebar". Not for: Settings' window, which keeps its `NavigationSplitView`.

### PanelCard
Kind: Layout (a modifier, `.panelCard(_:)`) · File: `apple/Sources/CarrierUI/Modifiers/PanelCard.swift` · Web: none (a card with a radius and an optional border)
Takes: `layout` (`LayoutMetrics`: cards, border; `radius` is its fixed 12 and `gap` its fixed 8). It reads `appearance.glass` itself.
States: normal (a card with a border); no border; no cards (nothing drawn, the content rests on the window and is still clipped to the radius); Glass off makes the base solid.
Use for: every panel of the main window's detail column: the page, the terminal drawer and the epic's inspector (`PanelView`). With Glass on the card is the system's glass (`glassSurface` with `veil: CardGlass.veil`: the regular glass with the window's color laid over it, not under it, at 80 % (the glass's own tint is mixed into its render and barely darkens a surface this big), so a panel this big keeps the glass's rim of light and lensing and does not read as a bright, opaque sheet; `CardGlass.veil` is the one number that makes the cards darker or lighter); with Glass off it is a 4.5 % `primary` lift over the window's solid color; the edge is a hairline, 1 pt `primary` at 10 %, only when `layout.bordered`; the content is clipped to `RoundedRectangle(layout.radius)` (the terminal drawer, `clipsWithoutCards: false`, is square with no cards, resting flat on the window under a 1 pt hairline). The card holds the page's header (`WindowHeader`) at its top; a page that scrolls runs under it and is blurred there only while content is under the header. Not for: a card inside a page (`workCard`, `glassSurface`) or a Settings group.

### BackgroundImageLayer
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/BackgroundImageLayer.swift` · Web: a `background-image` with `filter: blur() saturate()` and a veil
Takes: `image` (a `CGImage`) and `look` (`BackgroundLook` of `CarrierCore/Background`: blur, veil and saturation inside their ranges, with the least blur and veil that keep the text readable over this picture, and the window's solid color the veil is made of). It reads no preference.
States: normal (blur 12, veil 35 %); plain (no blur, no veil); quiet (blur 24, veil 80 %, saturation 50 %).
Use for: the picture behind the whole main window, drawn once by `PanelBackground` (`Carrier/Features/Epics`) under the sidebar and the cards: scaled to fill, blurred with `shownBlur` (opaque, so its edges do not fade), `saturation`, and the window's color over it at `shownVeil`. The window does not draw it while the system's Reduce Transparency is on, and with a picture the window is not translucent (see The window). Not for: a place that is not the window's background: it fills the room it is given and is hidden from VoiceOver.

### SectionScreen
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/SectionScreen.swift` · Web: `<SectionScreen>`
Takes: `title`, `detail` (the window's toolbar shows them in place of the page's), `reset` (the page's Reset), `restore` (what takes the screen's own rows back to their defaults); both are in the toolbar's ⋯ menu, named for what they reset, and the screen has no footer or button for them. Its groups are the content.
States: normal.
Use for: the screen a `SectionCard` opens: the page's body under the screen's own name; its way back is the window's own ‹, the screen sets no toolbar button for it. Not for: a page's first screen (that is `SettingsPageBody`). A sample of what a screen's rows change is one more block among its groups (a `SettingsGroup` headed "Preview"; Terminal's is `TerminalScenePreview`), never pinned above them, collapsible or given controls.

### FineTuning
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/FineTuning.swift` · Web: `<FineTuning>`
Takes: `isOpen` (a binding: the page keeps it per subsection while it lives, `FineTuningState`, and opens it for a row a search chose, as Colors › Search, Text › Line height and styles, Cursor › Shape, six of Blocks' subsections, three of Command line's and Alerts and safety › Bell do), its rows as content.
States: closed (the default); open. VoiceOver reads the line as expanded or collapsed.
Use for: the rows of a subsection that most people never touch, folded at its end and opened in place. In a form the line and the rows are rows of their own (the piece is a `Group`, not a stack), which is what lets a search scroll to a fine row. Not for: a group of rows that opens a screen (that is `NavigationRow`).

### UnderlineTabs
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/UnderlineTabs.swift` · Web: `<Tabs>`
Takes: `items` (id, title, icon, count, count colour), `selection`, `fill`.
States: normal; with icons and counts; filling the width.
Use for: a row of tabs with no box and a line under the chosen one. The explorer's preview has two for a changed file, File and Changes, and for a Markdown file Preview and Source. Not for: a few choices that exclude each other (that is `SegmentedChoice`).

### Breadcrumb
Kind: Layout · File: `apple/Sources/CarrierUI/Layout/Breadcrumb.swift` · Web: `<Breadcrumb>` (`<nav>`)
Takes: `crumbs` (`Crumb`: path and title, from `breadcrumbs(path:root:)`, the session's folder first and the open item last), `go` (a folder step).
States: normal (every step fits); long (the first, a "…" menu with the folders in between, and the last ones, from `collapseCrumbs`); small (the open item is cut in the middle too).
Use for: where the open item is, in the header of the explorer's preview. Each folder is a button that goes to it; the open item is text, a heading to VoiceOver. It collapses to fit with `ViewThatFits`, trying every step, then five, four and three. Not for: a title that only says where a page is (that is `Text`).

### QuotaBar
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/QuotaBar.swift` · Web: `<QuotaBar>`
Takes: `solid`, `hatched`, `height`.
States: empty; normal (solid and hatched); high (orange from 90 %).
Use for: a quota's track: the use that stays is solid, the use the next reset gives back is hatched. Not for: parts of one whole (that is a disk bar).

### QuotaPercent
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/QuotaPercent.swift` · Web: `<QuotaPercent>`
Takes: `used` (0 to 1).
States: normal; high (orange from 90 %).
Use for: the number of a quota, beside its bar. Not for: any other percent.

### ProgressLine
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/ProgressLine.swift` · Web: `<ProgressLine>`
Takes: the part done (0 to 1) and the words after the bar.
States: some done; done.
Use for: a model that downloads or loads, in its row (the speech models of Dictation, the voice models of Calls). Not for: a quota (that is `QuotaBar`) or steps (that is `SegmentedProgress`).

### SegmentedProgress
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/SegmentedProgress.swift` · Web: `<SegmentedProgress>`
Takes: `done`, `total`, `tint`, `current` (the colour of the first step not done: under way, or where it stopped), `height` (6 pt; 4 in a sidebar row).
States: some done; one under way or stopped; all done; more than 20 steps (it stays at 20 segments).
Use for: a progress bar of separate steps. Not for: a quota (that is `QuotaBar`).

### SpinningRing
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/SpinningRing+macOS.swift` · Web: `<SpinningRing>`
Takes: `diameter`, `lineWidth`, `color`; `RingLayer` and `RingHostView` are the layer and the AppKit view it is drawn with.
States: working (the arc turns, still under Reduce Motion or a hidden window); another colour.
Use for: a ring that turns by one Core Animation animation, for something that runs. Not for: a bar that fills.

### RingLayer
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/SpinningRing+macOS.swift` · Web: part of `<SpinningRing>`
Takes: `diameter`, `lineWidth`, `color`, `animate` (`RingLayer.make`).
States: drawn with `SpinningRing`.
Use for: the Core Animation layer of a ring: a faint track and an arc that turns with one animation. Not for: a view (that is `SpinningRing`).

### RingHostView
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/SpinningRing+macOS.swift` · Web: part of `<SpinningRing>`
Takes: `diameter`, `lineWidth`, `color` or a `symbol`; `reduceMotion`.
States: drawn with `SpinningRing` and `SpinningGlyph`.
Use for: the AppKit view that holds a `RingLayer` and stops it while nobody can see the window or Reduce Motion is on. Not for: a view (that is `SpinningRing`).

### LoopHostView
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/LoopHostView+macOS.swift` · Web: none
Takes: `windowVisible`, `reduceMotion`, `looking` (what `Viewing` says); a subclass says `setRunning` and `resolveColors`.
States: running (the window can be seen, someone looks, Reduce Motion is off); still.
Use for: the base of the AppKit views of a motion that loops (`GlowEdgeView`, `SweepView`, `SparkView`, `DotView`): the rule of the rings plus `Viewing`, the layers that take no clicks, and the loops that the self-test counts.
The rings (`RingHostView`, `WorkingRingHostView`) are public and keep their own rule, which has no `Viewing`.
Not for: a motion that SwiftUI must compute each frame (that is `MovingTimeline`).

### VoiceWave
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/VoiceWave+macOS.swift` · Web: none
Takes: `sound` (the bands of the voice at a moment, `VoiceSound`), `waits`, `dimmed`, and what goes in the middle (the time of a call), or nothing.
States: a voice (an agent's in the accent, the person's in the text's color); silence (dots); waiting (the bars breathe); dimmed (the microphone is off).
Use for: a voice as it sounds, a call or a sample.
It is a `LoopHostView`: the app sends heights twenty times a second only while something sounds, the render server makes the frames, and nothing runs while the window cannot be seen.
Not for: a voice over time (a recording has its own drawing).

### WindowVisibility
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/WindowVisibility.swift` · Web: none
Takes: a window and a closure told whether it can be seen.
States: none.
Use for: the one place that watches a window's occlusion and closing for a view that loops (the rings and `LoopHostView`), and for the `Viewing` of the Settings window.
Not for: deciding whether to animate (that is `ringAnimates`).

### SpinningGlyph
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/SpinningRing+macOS.swift` · Web: `<SpinningGlyph>`
Takes: `symbol`, `diameter`.
States: working.
Use for: an icon that turns by the ring's rule. Not for: an icon that does not move (that is `Glyph`).

### WorkingRing
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/WorkingRing+macOS.swift` · Web: `<WorkingRing>`
Takes: `finished`, `background`, `size`, `radius` (a project icon's by default, a smaller one for a Small terminal row); `WorkingRingHostView` is the AppKit view it is drawn with.
States: working; waiting (cyan); finished (green).
Use for: the arc that goes round a project icon while an agent works. Not for: a ring on its own (that is `SpinningRing`).

### WorkingRingHostView
Kind: Meters · File: `apple/Sources/CarrierUI/Meters/WorkingRing+macOS.swift` · Web: part of `<WorkingRing>`
Takes: `size`, `radius`; `reduceMotion`, `background`, `finished`.
States: drawn with `WorkingRing`.
Use for: the AppKit view that draws the arc round a project icon and stops it by the rings' rule. Not for: a view (that is `WorkingRing`).

### HoverRow
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/HoverRow.swift` · Web: `<HoverRow>`
Takes: `action`, `fill`, `content` (it is told whether the pointer is over).
States: normal; selected (`fill`); disabled; hover (live).
Use for: a row that is a button. Not for: a row of Settings (that is `SettingsTabRow`).

### MonoLines
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/MonoLines.swift` · Web: `<MonoLines>`
Takes: `lines`, `redFirst`, `monospace` (wrap, line numbers).
States: wrapped; scrolling with line numbers; the first line red.
Use for: lines of output as the monospace settings draw them. Not for: a block of code (that is `CodeBlockView`).

### NavigationRow
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/NavigationRow.swift` · Web: `<NavigationRow>`
Takes: `title`, `detail`, `leading`, `first`, `note` (a third line in mono, for a path), `titleAccessory` (chips beside the title, which stay whole while the title is cut), `problem`, `action`, `trailing` (a slot).
States: normal; with a tile before the title and a value at the end; error (`problem` replaces the detail, in orange, as `SettingsTabRow`'s does); hover (live).
Use for: a row that opens a screen, a chevron at its end and clickable all over. Not for: a row with a control (that is `SettingsTabRow`).

### RestoreIcon
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/RestoreIcon.swift` · Web: `<RestoreIcon>`
Takes: nothing of its own: a page puts a `SettingsRowRestore` (is the row with this `id` modified, and take it back) in `\.settingsRestore`, and every `SettingsTabRow` and `SettingsStackedRow` with an `id` below it asks.
States: normal (no icon: the row is as its default says); with changes (an icon-only ↺ in a round accent-tinted container, right after the title, named "Restore" and the row's title; it shows only while the pointer is over the row, `restoreHover`, and takes the room it needs always so the title does not move; it comes and goes as the preferences change). Pressed dims it.
Use for: the way back from one setting that differs from its default (Settings › Terminal). Not for: a page's whole Reset (that is the toolbar's) or a section's (that is `SectionScreen`'s `restore`).

### SettingsStackedRow
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/SettingsStackedRow.swift` · Web: `<SettingsStackedRow>`
Takes: `id`, `title`, `detail`, `first`, `control` (a slot).
States: normal.
Use for: a row whose control is wide: title and detail on top, the control under them. Not for: a row with a short control.

### ServerBlock
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/ServerBlock.swift` · Web: `<ServerBlock>`
Takes: `title`, `detail`, `dot` (the state's colour).
States: running (green dot); starting or stopping (orange); stopped (red). The dot is never alone: `detail` says the state in words.
Use for: the first row of Settings' sidebar, the server: the Carrier mark on a 36 pt tile of the accent, its name and under it a dot and one line ("Running · 0.26.0"). Not for: any other row of the sidebar (that is a `Label` with a `SettingsTile`).

### SettingsTabRow
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/SettingsTabRow.swift` · Web: `<SettingsRow>`
Takes: `id`, `title`, `detail`, `first`, `mono`, `roomy`, `note`, `problem`, `wrapsDetail`, `leading`, `titleAccessory`, `below` (a slot: a line of its own under the detail), `control` (a slot).
States: normal; with a note; with a tile; with an info button; error (`problem` replaces the detail, in orange); disabled.
Use for: a row of a Settings card: title and detail at the left, the control at the right. Not for: a row that opens a screen (that is `NavigationRow`).

### SidebarSectionRow
Kind: Rows · File: `apple/Sources/CarrierUI/Rows/SidebarSectionRow.swift` · Web: `<SidebarSectionRow>`
Takes: `title`, `icon`, `selected`, `keepActions`, `action`, `actions`, `hoverActions` and `below` (slots).
States: normal; selected; with actions (always there) and hover actions (kept while `keepActions`); hover (live).
Use for: a sidebar section: an icon, a title and its actions. Not for: a session row.

### RadioButton
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/RadioButton.swift` · Web: `<Radio>`
Takes: `name` (what choosing it does, for VoiceOver), `on`, `action`.
States: chosen; not chosen; disabled (the row dims it).
Use for: the start of a row that is the one in use of a few, each with a state or an action of its own at the end (the speech models of Dictation, the voice models and the voices of Calls). Inside a card that is itself the button it takes no clicks and is hidden from VoiceOver. Not for: a choice among a few words (that is `SelectMenu`) or a list with nothing else in its rows (that is `ChosenMark`).

### SelectMenu
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SelectMenu.swift` · Web: `<Select>`
Takes: `items` (the words), `icons` (an image for each item, optional), `action` (`SelectMenu.Action`: an item under a line after the choices that does something, such as Add Remote Host…; outside a form only), `capsule` (a height, nil by default: outside a form the face is a glass capsule of that height, for a select beside a large field), `groups` (the indexes where a group starts, none by default: a line over each, for a long list with families), `selection` (an index).
States: normal; with icons (in the menu and on the face); with an action; disabled; open (the system's menu, live).
Use for: a choice among a few words, the app's one select. Not for: a few choices at once (that is `SegmentedChoice`).

### ChoicePopUp
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/ChoicePopUp.swift` · Web: `<Select>` over values
Takes: `label`, `options` (value and title), `icons`, `action`, `capsule` and `groups` (as `SelectMenu`), `selection` (the value).
States: normal; with icons; disabled.
Use for: `SelectMenu` over a value, so a page binds the value itself. Not for: an index.

### SegmentedChoice
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SegmentedChoice.swift` · Web: `<SegmentedChoice>`
Takes: `options` (value, title, icon), `selection`, `tint` (nil is the glass piece), `fills` (the choices share the width given, in smaller type).
States: normal; with icons; selected (tinted and filling: the model panel's rows, a soft fill of the colour with an edge of it and the chosen word in the colour lifted or deepened to keep 4.5:1 over the fill); pressed (live: the piece swells into a bubble; a tinted one only follows the pointer). It has no hover effect.
Use for: a few choices that exclude each other in one capsule: the chosen one is a single piece of system glass (`glassSurface(.regular.interactive())`, a quiet fill with Glass off) that, while pressed, swells into a bubble of clear glass (20% wider, 40% taller, drawn at that size so its ends stay round), follows the pointer and settles on the nearest choice with a spring; a click chooses too. It takes a color only through `tint` (an `RGBA`), where the color says the value (the accent for reasoning, green to red for access, `riskTint`). The word is never a fixed white: `SoftPill` (`CarrierCore/Theme/SoftPill.swift`) gives the fill (the color at 28 % over the capsule, less when a very light color would make the fill too light for any word), the word (the color moved toward white in dark or black in light until it keeps 4.8:1 over the fill, so 4.5:1 holds over any panel) and the edge (3:1 over the panel); `SoftPillTests` checks it for every accent, theme accent, risk color and a grid of the whole cube, so any color the person picks reads. Not for: a filter that grows with the data.

### ValueSlider
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/ValueSlider.swift` · Web: none
Takes: `value`, `range`, `step` (nil to move smoothly), `shown` (the value as it reads at the right), `name`, `spoken`.
States: normal (7 values, a mark under the track at each); long (33 values, three marks); plain (smooth, three marks).
Use for: every slider of a settings row. The value is always at the right; a mark under the track (the system's `Slider` with `ticks`) for each value when the step gives from 2 to 20 of them, and for more (or a smooth slider) three: the first, the middle and the last. Not for: a choice among a few words (that is `SegmentedChoice`).

### SelectButtonStyle
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SelectButtonStyle.swift` · Web: `<SelectButton>`
Takes: `capsule` (a height, nil by default): it draws the face as a glass capsule of that height, the whole of it the button, for a select beside a large field (`SelectMenu(capsule:)`).
States: normal; disabled; hover and pressed (live).
Use for: the face of a button that opens a choice: its words and `SelectChevron`, a box only under the pointer. Not for: a select in a form (that is `SelectMenu`).

### SelectChevron
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SelectChevron.swift` · Web: `<SelectChevron>`
Takes: Nothing.
States: normal.
Use for: the up and down chevrons of a select in their small circle. Not for: a row that opens a screen.

### BackgroundPresetGrid
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/BackgroundPresetGrid.swift` · Web: `<BackgroundPresetGrid>`
Takes: `tone` (the dark six or the light six, by the appearance in use), `chosen` (the id of the preset marked, or nil), `none` (no background: marks the first box), `action` (the `BackgroundPreset` picked) and `clear` ("No background"); the presets themselves are `BackgroundPreset.all` of `CarrierCore/Background`; a preset of the other tone is swapped for its counterpart when the scheme changes (`BackgroundPresetFollower`), so the box of the active one is always in the grid.
States: normal (none marked); empty ("No background" marked); selected (the accent's ring 2 pt wide and 2 pt off the thumbnail's edge, the name in medium weight); focus (live: the system's ring around the thumbnail's button).
Use for: choosing one of the factory backgrounds: a "No background" box and the 16:10 thumbnails of the six presets of the appearance in use (the dark six or the light six, seven to a row), with the name under each. Every thumbnail is a button with the name as its label and `.isSelected` on the marked one. The thumbnails are ImageIO thumbnails (480 pt longest side) decoded together once off the main thread and kept, so a view body never decodes a 2560 by 1600 picture, and a box with a faint fill stands in until they are ready. It reads no preference: the Background group stores the choice. Not for: a few words to choose from (`SegmentedChoice`) or themes (`ThemeGallery`).

### SwatchGrid
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SwatchGrid.swift` · Web: `<SwatchGrid>`
Takes: `swatches` (`SwatchGrid.Swatch`: an id the search finds it by, the name VoiceOver says, its colour, whether it `changed`), `columns`, `popover` (the content of a swatch's popover, given its index).
States: normal; with changes (a small accent marker at the corner of each changed swatch); a swatch opens its popover when pressed (live).
Use for: many colours that are one setting (the terminal's sixteen ANSI colours, 8 by 2), in a row of their own: the page puts the one ↺ for all of them in that row's title (`RestoreIcon`, with a row that has the sixteen keys), and the popover is the caller's, with its own icon-only ↺ shown only for a changed colour. Not for: one colour (that is two `ColorDisc`s) or a choice of one among a few (that is `SegmentedChoice`).

### ThemeTile
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/ThemeTile.swift` · Web: `<ThemeTile>`
Takes: `theme` and `scheme` (the version of the theme to draw), or `colors` (`ThemeTileColors`, what `themeTileColors(_:scheme:)` of `CarrierCore/Theme` makes: the window, the sidebar and the accent, the text over each and over the selection, and the terminal's sixteen colours); it takes its width from the room it is given.
States: normal (a theme with an accent of its own); plain (Carrier's own, which draws the Mac's accent); in light and dark.
Use for: the picture of a theme wherever one is shown, the gallery of themes first. It draws on the window's colour "Aa" with its "a" selected (the selection colour of the terminal, the accent over the window), a prompt `~/` on the sidebar's colour with the terminal's block cursor in the accent, the accent as a hexagon and, under them, the terminal's sixteen colours as a honeycomb of two rows, the eight normal ones and the eight bright ones, with a gap wide enough to show the window's colour between hexagons whose corners are rounded (`0.22` of their width). Every size inside is a share of the width, so the card is the same drawing at any width; "Aa" is the copy key `pieceThemeSample`. A hairline around each hexagon keeps the black of a dark window and the white of a light one from vanishing. Hidden from VoiceOver: whatever holds it names the theme. Not for: a place that needs the theme's name (it draws none; the gallery puts it under the tile).

### ThemeGallery
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/ThemeGallery.swift` · Web: `<ThemeGallery>`
Takes: `cells` (`ThemeCell`: an id, the name it goes by and the theme drawn), `chosen` (a cell's id), `action` (the id picked).
States: normal (the chosen cell with the accent's edge and a tick before its name, and a ring inside the edge while the gallery has the keyboard); long (forty cells: three rows, half a column cut at the right edge, the forward arrow); at the end (the last column whole, the back arrow only); with a leading cell (the terminal's: the first cell draws a theme under "Same as app" and is the chosen one); hover and focus (live).
Use for: choosing one theme among many: cells of the theme's tile (`ThemeTile`, in the version the window shows) with the name under it, in three fixed rows that fill column by column and scroll sideways, so the page's height does not change with the number of themes; the arrows at the sides (36 pt glass circles) scroll by three columns and hide at the ends; in a card it takes `settingsFlushSides()`, so cells are cut at the card's edge; up and down move a cell inside a column and left and right one column (`themeGalleryMove`), choosing as they go and scrolling until the cell is whole. The piece draws the cells it is given, so a leading cell is only a cell the caller puts first: the terminal's page builds its list with `terminalThemeCells` (`CarrierCore/Theme`), whose first cell is the app's theme with the words "Same as app" and which is the chosen one while the terminal has no theme of its own. Not for: a choice among a few words (that is `SelectMenu` or `SegmentedChoice`).

### SkillPicker
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SkillPicker.swift` · Web: `<SkillPicker>`
Takes: `list` (`SkillListState`: the account's skills, being read or not readable), `stage` (a `ResolvedStage`: what the stage runs now and Solve's default for it), `which` (the `SkillStage`, since only a publish stage may be none), `label` (its name for VoiceOver), `pick` (what the chosen row writes) and `create` (what Create “name” and New skill do; nil leaves them out) and `footer` (a `SkillPickerFooter`: the line that says whose list it is, how many skills and when it was read, and the Refresh that reads it again, off while it is read; nil leaves it out).
States: normal; disabled; open (`SkillPickerPanel` in a popover, live).
Use for: the skill of a stage chosen from the skills the account's harness lists: the name in the monospaced face and `SelectChevron` after it, in the face of `SelectButtonStyle`, cut in the middle at 190 pt with the whole name in its tip. Not for: a choice among a few words (that is `SelectMenu`) or a name with no list to pick from (that is `CommitField`).

### SkillPickerPanel
Kind: Selects · File: `apple/Sources/CarrierUI/Selects/SkillPicker.swift` · Web: `<SkillPickerPanel>`
Takes: the same as `SkillPicker` without `label`, `query` (what the filter starts with), `choose` (what the row writes) and `create` (what Create and New skill do: open the sheet, nil when the engine cannot create skills, which leaves both rows out).
States: normal (Solve's default and none on a publish stage, then the skills by origin: Solve's, Your own, Plugins, claude.ai, each by name; the chosen row filled with the accent at 18 % and `ChosenMark`; a skill that is off drawn at half strength with an Off chip and out of the keyboard's reach); long (forty skills with a name cut in the middle and a description cut at two lines, the list scrolling at 380 pt); no results (a typed name that is not on the list: "Use “name”" and, when a skill may be called that, "Create “name”" under the count "0 of N skills"); empty (the two ways and "This account has no skills."); approximate (a note under the count: the harness did not answer, the list was read from folders and nothing on it says a skill is missing); loading (a spinner and "Reading the skill list…"); failed ("The skill list could not be read. You can still type a name."); disabled (the button).
Use for: what `SkillPicker` opens: a filter that narrows by name and by description as it is typed, the footer under the rows (the list's line, `Claude · work: 24 skills, read 2 minutes ago`, and a small Secondary Refresh at its end, over a `SettingsDivider`; the count `n of N skills` is above the rows only while something is typed), and rows of 13 pt medium over an 11.5 pt description. The filter has the keyboard when it opens; Up and Down move a faint fill through the rows that can be chosen, Return chooses the one it is on (the first skill the filter leads to, or the typed name) and Escape closes it. What each row writes is `SkillPickerMenu` (`CarrierCore/Settings/Roles/SkillPicker.swift`, `SkillPickerTests`): a skill its full name as the list gives it, Solve's default and the skill that is it the default's name (so the engine clears the entry), none `none`, a typed name the name with a leading `/` or `$` dropped; Create and New skill write nothing (`create`/`new`: the sheet opens), and New skill is the last row whenever the engine can create. VoiceOver reads each row as its name, where it comes from, "off" when it is, then its description, and the group names are headings. Not for: a list that is not a choice of one name.

## What only macOS does

A web front-end does not copy these; it draws the nearest thing its platform has.

- **Glass.** The toolbar's pills, the accent pill (`.carrier(.glass)`), the cards of the feed (`WorkCard`, `CodeBlockView`), the alerts over the message box (`AlertView`), the project icon (the host menu is the content of a popover and takes the popover's glass, with none of its own), the message box, the palette and the veils are `.glassSurface` surfaces: glass (or a system material) with Settings > Appearance > Glass on.
  A front-end without glass draws the flat surface that Settings > Appearance > Glass already offers: the window's colour under a quiet fill and a fine edge.
- **The window's furniture.** The toolbar and its pills, the sidebar `List`, the Settings window's native `Form` pages and the sheets and alerts are the system's; [the page](#the-page) and [Buttons](#buttons) say how they are used.
- **System controls with the app's tint.** `SelectMenu` is the system's pop-up, and the switches, sliders and `ProgressView` take the window's `tint`; a web front-end draws its own with the same accent.
- **AppKit inside a piece.** The rings (`SpinningRing`, `WorkingRing`), the card that opens on a row (`HoverCard`, an `NSPopover`) and the middle-click close are AppKit; the environment (text size, `PieceTheme`) reaches them through the four `NSHosting*` roots (the Settings window, the main window, the dictation widget and the hover card).
- **SF Symbols is an icon set only the Mac has**; Tabler and Lucide are drawn the same everywhere ([Icons](#icons)).
- **Things with no web counterpart**: the Dock and the menu bar, global shortcuts, the dictation widget panel ([the widget](#the-dictation-widget)), Quick Look and Show in Finder.

## The page

A Settings page is groups of rows under the window's toolbar, which says what page it is (`SettingsWindow.swift`; the rows, groups, selects and fields it is made of are under `CarrierUI/`, General, Appearance and Notifications are files of `Features/Settings/`, the Sidebar page is `Carrier/Features/Sessions/SidebarTab.swift` and the Chat page `Carrier/Features/Chat/ChatTab.swift`).
Settings is a window of its own with a native sidebar (`List` in `.sidebar` style, a colored tile before each name, `SettingsTile`: a 20 pt squircle, the size of System Settings' icons, in a bright color with a gradient and a fine dark edge, as System Settings' icons) and a toolbar: the page's name is the title and its line the subtitle, ‹ › go back and forward, the page's note (`SettingsNoteView`) and, only on a page that has a Reset, the ⋯ menu are at the right. A page with screens of its own (Providers) sets its screen's title and subtitle (`SettingsTitle`), a screen that edits something (an account) asks the toolbar for its Save or Add (`SettingsSave`), on an accent glass pill with the verb's own icon (Save a check, Add a plus), and a screen with a toggle in its header asks for a `SettingsHeaderAction` pill (`ToolbarPillButton`), and a screen with several actions puts them in `SettingsHeaderButtons` (a project's page: Pin, a toggle whose icon takes the accent while it is on, and New session here, `primary`, on accent glass). There is no header inside the page and no close button: ⌘W closes the window.
A sidebar row's mark is the system's `.badge` count: the Server's is what Carrier is missing and Permissions' is what macOS has not allowed.

| Piece | What it is |
|---|---|
| `SettingsPageBody(reset:)` | What a page is made of. A page in `SettingsPage.usesForm` gets a native `Form` (`.formStyle(.grouped)`: its groups are sections, its rows labeled content, and the form scrolls by itself); the others (the repos, the checks) keep a column of cards in the window's scroll. Give it `reset` and the toolbar's ⋯ menu runs it after asking "Reset <page>?": a page does not draw its own Reset card. |
| `SettingsGroup(title:)` | A title over a card, or a `Section` of a form. `footer:` is the longer word about the whole group (under the card or the section), so a row's own line stays short; `SettingsGroup(title:accessory:content:)` puts a control at the right of the title (the models table's recognizer chips). |
| `Badge(_:tone:icon:style:size:)` (`CarrierUI/Chips/Badge.swift`) | The one capsule with a word in it. Its colour is a `BadgeTone`, never a `Color`: neutral (grey), accent, success (green), warning (yellow), danger (red), info (blue), merged (GitHub's purple), `.color(RGBA)` for a colour that is data. The fill, the word and the edge come from `SoftPill`, so the word keeps 4.5:1 over its fill and over the bare panel in light and dark, and the edge 3:1, for any tone and any accent (`BadgeToneTests`). The word is the tone lifted (dark) or deepened (light), never the raw colour: green on its own 14 % fill did not read. `style: .outline` draws only the edge, for a tag quieter than a state; `size: .small` is 10 pt for a count or beside a small title. The state is the word, never the colour alone: add an `icon`, or a `dot` for a live state; a badge that opens something ends in `trailingIcon: .arrowUpRight`. As the label of a plain `Button` it is a small action that is also a state: Usage's `Unpriced · Map` (warning) and `Custom` (neutral) open the price sheet; give the button an `accessibilityLabel` that says what it does. |
| `DiskBar(shares:color:)` | A bar of parts of one whole (`DiskBar.swift`): one segment for each part, as wide as its share, 1 pt apart on a `primary` 12 % track, 8 pt high and hidden from VoiceOver, so the rows under it say what it draws. The colour of a part is also a 7 pt dot before its figure in its row, or the bar would be a picture with no key (a project's Worktrees and disk group). It is not a meter: a percentage of a limit is `QuotaBar`. The shares are a pure function with a test (`diskShares`). |
| A project's worktree or branch | `ProjectRefRow` (`Carrier/Features/Projects/`, a feature view): a `SettingsTabRow` whose title is the branch in monospaced type, then who it is and how old, then where its work stands, and at its end a verdict `Badge` (`WorktreeVerdict`: In use and In review in the accent, Unsaved work in orange, Safe to remove in green, PR closed, Pushed and Not checked in secondary), its `PullRequestChip` with no dot, the folder button (This Mac only), the trash (an `IconButton`, no word; disabled with the reason as its tooltip) and the size with the 7 pt dot of its part of the `DiskBar`. Until it is checked the chip is a `SkeletonBar` and the trash and the box are disabled. A row keeps its height: its last line is one line, blank or a `SkeletonBar` until there is something to say, the verdict and pull request have a column of their own width, a list being read is the same row redacted (`ProjectRefPlaceholder`), and Check again leaves what was checked on show until the new answer. The verdict is the host's: the app never calls anything safe on its own. On a category's screen the row starts with a `CheckMarkBox`. |
| A removal under way | It is said in the row and never in a chip: the chip, the pull request and the folder leave, a `SpinningRing` takes the trash's place and then a green `StatusMark`, and only the last line of the detail changes (Waiting, Checking what it holds…, Removing the folder · size · seconds with `Shimmer`, then what went and what stays), so the row keeps its height. The faces change with `AnyTransition.face` (`CarrierUI/Modifiers/FaceTransition.swift`: opacity, 4 pt and a blur, none with Reduce Motion). A failure is a `ProblemLine` in that line and the trash stays to try again. Removing more than five at once, no row moves on its own: the `FloatingActionBar` counts, the list changes once at the end and a `Toast` says how it went. |
| `SettingsTabCard` | The card: 14 pt side padding, rounded 14, `secondary` at 7 %. |
| `SettingsTabRow` | A row of a card (a `LabeledContent` in a form): title, detail (and `note`, a quiet monospaced third line, cut in the middle to one line, with its whole text as a tooltip and selectable to copy), the control at the right. `titleAccessory:` is a small control beside the title (an `IconButton(icon: .info)` that opens what the row is about, Roles' stages); the detail stays under the title alone. `leading:` is a tile at the left of the title (Providers' `AccountTile`: the account's mark, 22 pt, in a 38 pt rounded square at `primary` 7 %, so it reads as an avatar); the rest of the row keeps its place. `id:` is what the search finds the row by (see `settingsIndex`). `first: true` on the first row (no line above it). `roomy: true` for a form with many stacked fields (14 pt above and below instead of 10). `wrapsDetail: true` lets the detail run over as many lines as it has instead of two, for a report whose every line is to be read (a clean-up's skipped worktrees). |
| The Finished work group | A titled `SettingsGroup`, "Finished work", under the worktrees of a project's page and of each of its category screens: one row, "Merged or already in main", saying what it takes, with Clean up and its question; after a run, a "Last clean up" row says how it went. It takes only what the host calls safe, never deletes on origin and keeps a session's branch. It is drawn only when there is something to take or to report, and not while searching. |
| `.settingsCard()` | The card's background as a modifier (rounded 14, `secondary` at 7 %), for a list, a note or a card that is not a group of rows. Never write the fill out again. |
| `.sectionLabel()` | The type and colour of the small uppercase title (`caption2`, semibold, `secondary`, upper case by `textCase`), for a title that cannot be a `SettingsGroup` (a list's label, the owners of a picker). The caller adds the padding its place needs; write the text as a normal sentence, not in capitals. |
| `SettingsDivider` | The line between two rows: 1 pt, `primary` at 7 %. `SettingsDivider(vertical: true)` is the line between two columns (Usage's four figures); give their `HStack` `.fixedSize(horizontal: false, vertical: true)` so the line takes the height of the tallest. |
| `EmptyStateView` | Nothing to show, or its content on its way ([components](../apple/Sources/CarrierUI/COMPONENTS.md#emptystateview)). |
| `ShortcutRecorderRow` | A row to record a global shortcut (`GlobalDictationGroup.swift`, used by Dictation's and Keep awake's pages): the keys in a cap, Record (Esc cancels) and, with `emptyText`, Clear. Every parameter that belongs to a consumer is required (`current`, `save`, `taken`, its words), so a new consumer cannot write over Dictation's by leaving one out; `problem` is why a recorded shortcut is not registered and `taken` refuses keys another feature has. While it listens it lets go of both global shortcuts, or pressing the old keys would run them instead of recording. |
| `SettingsPreview` | A sample of what the rows around it change, inside their group (the time format's, Dictation's widget style). |
| `LayoutPreview` | The sketch of the window that Appearance's Layout group shows above its rows (cards, border, glass, a solid sidebar). |
| `AppearanceBackgroundGroup` | Appearance's Background group: Choose image… and Remove (only for a picture of the person's own; a preset is left with the grid's "No background"), then the Presets grid (`BackgroundPresetGrid`: "No background" and the six of the appearance in use), then Blur, Veil and Saturation, disabled with no picture; the Blur and Veil sliders start at the least that keeps the text readable and say so in their line. |

Spacing: **14 between blocks, 4 inside a block** (a name and its version), 12 between a tile and its text. A row's line is one line: what does not fit goes to the group's `footer`.
A page is a column of `settingsColumnWidth` (760 pt), centered in the window.
A list of things that open a screen (the projects) is a card of `NavigationRow`s, the first with `first: true` so no line is above it, each with its tile before the name; the empty list is an `EmptyStateView` in the same card with its one action as an `accentGlass` pill, and Add project over a list that has rows is the toolbar's button. A clone that runs or failed is a `SettingsTabRow` with its chip beside the name and no chevron; where a host's new projects go is the last row of its card, with Change… for This Mac.
A row that stands for work that is not a place yet (a clone) is the same row with no chevron and cannot be clicked: its name with a `Badge` (Cloning in the accent, Failed in orange), the progress line or the reason under it (orange when failed) and, for a failure, a small Secondary Dismiss button at the end.
**A picker sheet of several screens** (the one that [chooses where to work](macos/projects.md#projects-page)) is a sheet of the window's own, `.windowSheetSize(maxWidth:)`, drawn by `PickerFrame` and the small pieces beside it (`Carrier/Features/Projects/PickerPieces.swift`), which name no feature type.
Its margins and radii are only scale steps.
`PickerFrame` is one view for every screen: give it the `PushTrail` of its screens (each a `PushScreen` with its depth), and for the current one the title, the way back, the `PickerField`, what Escape does, Cancel, the `PickerPrimary`, and the slots `place`, `strip`, `content` and `footer`.
No title is drawn: the field is the head, so its prompt starts with what the screen is about, and the title is what VoiceOver calls the row.
The head is a 40 pt round Back button on neutral glass, a large `GlassSearchField` and `place` (a 40 pt glass capsule select, `ChoicePopUp(capsule:)`, or a quiet line) over a 34 pt strip; then a `SettingsDivider`, the body, a divider and a 62 pt foot (what would happen or what is wrong at the start, then what else the screen offers, a large Cancel on neutral glass and the large accent glass button with ↵, which names what it takes).
The frame binds Escape once and the screen says what it does.
It keeps the closures the field was first given, so what a key or a button does is asked of the current screen when it happens.
A change of screen pushes.
The head and the foot stay and morph: the field makes room as the back button comes and grows as it goes, `place` fades in and the accent button comes in.
The strip crossfades and the body pushes, forward from the trailing side and back the other way (`PushLayers(motion:)`, beside `PickerPieces.swift`).
The field has the keyboard after each change and VoiceOver is told the new screen's title; a screen going out takes no click or key and is not read; with Reduce Motion nothing moves, the screens only crossfade.
A sheet inherits the font and foreground style of where `.sheet` is attached: attach it outside a styled stack.
The pieces the screens repeat: `PickerField` and `PickerPrimary` (what a screen gives the frame for its field and its accent button), `PickerStatus` (the foot's line, orange when it is what is wrong), `PickerSectionLabel` (a `.sectionLabel()` with something before it, a quiet note and a spinner, at a fixed height), `PickerCard` (a `settingsCard()` of rows with dividers) and `RetryCard` (an `AlertView` in `.warning` with its one button, off while it runs).
A row of a picker says only what asks for the person, in yellow, never red.
What cannot be asked is a card in the place of what is missing (a `RetryCard`), never a banner above the list; nothing to list at all is an `EmptyStateView` over the whole body.
A page that is a column (`SettingsPage.isColumn`, `settingsColumnWidth`) is centered by `.contentMargins(.horizontal, _, for: .scrollContent)` on its scroll view and never by narrowing the view: the scroll bar stays at the window's edge and what scrolls under the toolbar reaches both sides of it.

**What can be searched is `settingsIndex`** (`CarrierCore/Settings/SettingsIndex.swift`): a new row or group is added there in the same change, with its page, its group and the copy keys of the words it says (the keys its page reads for the row, in English and in Spanish), and the row (`SettingsTabRow(id: "icon-style", title: …)`, also `SettingsStackedRow` and `SettingsGroup`) carries the same identifier; `SettingsIndexDriftTests` pairs them by identifier and fails for a row drawn with no entry and for an entry no view draws. A row is found by the identifiers of its page, group and row, never by a title, so a title can be changed or translated without the index; a row that is not searched (a value, an account) is drawn with no `id`. The test reads identifiers only, not descriptions: when a setting changes what it does (a text size that stops reaching the messages, a density that stops setting their gap), grep the old words in `settingsIndex`, the row's own detail, `docs/macos/settings.md` and the specs, and fix each description that now says otherwise.

## The window

The main window has one surface, `PanelBackground` (the theme's window color and, over it, the picture of Settings > Appearance > Background), drawn once behind everything and under the header.
With Translucent windows on it is the whole window that is see-through, uniformly: one behind-window blur of the desktop with the theme's window color at 60 % over it (`WindowBackdrop`), under the sidebar, the header and the gaps; the cards sit on top and stay calm. A picture wins over it, and Reduce Transparency makes it solid again. The Settings window is not part of this.
With Sidebar on Solid (Settings > Appearance > Layout) the sidebar has a surface of its own over that one, `SidebarSurface`: the theme's sidebar color, opaque.
Cards rules it like the panels: on, it is a card (`LayoutMetrics.radius`, `gap` from the window's edges, the 1 pt `primary` edge at 10 % when Border is on); off, it is a full-height column with that same line at its right only.
`onSidebarSurface()` moves the sidebar's content in by the gap on a card, and gives the views in it that color as `\.windowBackdrop`.
Otherwise the sidebar has no surface of its own: it is the full height of the window beside the detail (`SidebarSplit`, not `NavigationSplitView`: the system's sidebar paints its own glass and leaves a seam) and rests on it, so it is the same color as the gaps and the body. Whatever has to look like the sidebar (the pinned row of a list, the rows that fly to the Archive) reads `\.windowBackdrop`, not a color of its own.
The detail column is panels, each one **`.panelCard(layout)`** (the page, the epic's inspector; the terminal drawer and the Terminal page are not, see below): they sit `gap` from the sidebar, from each other and from the window's edge, with the corner radius of `layout`, and `layout` is read from Appearance (`LayoutMetrics`, built from the two `@AppStorage` keys).
With Cards off nothing is drawn and there is no padding round the page (`LayoutMetrics.margin`): it reaches the sidebar and the window's edges, and the header its top.
Only a terminal, which is a card always, keeps the `gap` round it.
The main window has no native toolbar. Its header is `WindowHeader`, 44 pt, inside the card (Cards on) or on the window's surface (Cards off), with the page's content below it: the room it takes is the page's top safe area (a `safeAreaBar(edge: .top)`), so the header and the content start at the same place with Glass on or off. A page that scrolls runs under the header, and the system blurs what is under it only while content is there (the bar extends the scroll edge effect, `scrollEdgeEffectStyle(.soft, for: .top)`, whose hairline at its bottom edge is the system's); a page that does not scroll starts below it. The window's three buttons are put in the middle of its row (`WindowChrome`), and the sidebar's button sits right after them, at the same place with the sidebar shown or hidden.
A list that is full-width (Sessions, Terminals, Archive) reaches the card's edges: give it no horizontal margin of its own.
A corner inside a card is `layout.innerRadius(inset:)`, concentric with the card's.
Secondary and tertiary text have no stronger token for use over a picture: the legibility guard (`BackgroundLook`'s veil floor) is measured against the primary text, so over a picture the secondary text is the one at risk and the veil is what protects it.

## The first-run flow

Five steps in a column of 600 pt, centered in the window under the transparent title bar (`Carrier/Features/Onboarding/`); it replaces the sidebar and the page, so it has no header and no toolbar.
Its surface is the theme's window color, solid.
It is made of the pieces above and draws two of its own, each used by this flow alone: `OnboardingSchemeCards` (the color scheme as three small windows: Auto, Light, Dark) and `OnboardingThemeStrip` (`ThemeTile`s in one row, because the three rows of `ThemeGallery` do not leave room for the rest of the step).
The rest are small parts of its own layout (the heading, the 30 pt icon tile of a row, Back with Continue, the command field and the permission row), also not for use elsewhere.

- **One accent button per step**: Continue, or Start using Carrier on the last; Back is a round `IconButton`, and Skip for now is a `.ghost` button on the first step only.
  Return presses the main button of the step on screen, never the one of a step that is leaving.
- **A step is blocks that rise** (`onboardingRise(n)`, 45 ms apart) inside a step that slides: the one that leaves fades, blurs 8 pt and shifts 28 pt in 0.16 s, the one that comes in starts 0.12 s later, slides 56 pt from the side the move came from and sharpens in 0.42 s.
  Reduce Motion makes it a crossfade, and the step the flow opens on is just there.
  A move that arrives while another is sliding does nothing.
- **The column scrolls only when the window is too short for it**; the step is otherwise centered, so no step moves the window's content around.
- **A state is a word in a `Badge`** (Ready green, Not signed in orange, Not installed grey, a spinner while it is being looked at), never the color alone.
- **An agent is a row that is chosen whole** (`OnboardingAgentLine`): its mark in the tile, its name and version, and the radio mark at its right; a row that is not chosen has its button or its command there.
  A list longer than its step scrolls inside its card, so the main button stays in sight.
- **An access is a `FleetChoiceCard`** in one column, the recommended one with a green `Badge` beside its title; none is marked until the person chooses.
- **A command is a field with Copy**, and Open in Terminal only when it signs in: the field is a 24 pt box with a quiet fill and monospaced text cut in the middle, with the whole command as its tip; an install line is one of the fixed ones (`agentInstall`, `onboardingToolCommand`), never a value a probe returned.

## Fleet's setup

While there is no `engine.json`, the page of Fleet (the sidebar's section) is a wizard of four steps with Me and five with Bots (`Carrier/Features/Fleet/`), made of the first-run flow's parts: the same slide (`OnboardingStepMotion`) and rise (`onboardingRise`), `OnboardingStage` in a column of 520 pt under the page's own header, `OnboardingHeading` (with `tip`, the ⓘ of its line) and `OnboardingMainButton`.
It draws three of its own: `FleetStepFrame` (icon, heading, content and footer), `FleetNav` and `FleetChoiceCard` (the radio card of Me and Bots, and of the access in the first run).
Its rows are `SettingsGroup` and `SettingsTabRow` with `ChoicePopUp`, the Lead reviewer's switch and `InfoTip`.

- **The footer is Back, one main button and "Step n of N"**: Continue and Finish setup are one button of 132 pt, so the word changing moves nothing; Back leaves its room when there is nothing to go back to, and the ⓘ of Finish has the same room on the other side.
- **"Skip the rest" is a quiet link at the page's bottom right** (a `.ghost` button) from the second step until the last, never a second main button.
- **A state is a mark and a word**: the summary's rows have a tick or an empty circle and say what is missing; a warning of the identities (one account for both roles, the Lead reviewer as the Author) is a caption under the group, with its reason behind an ⓘ.
- **What Finish came to is a `ProblemNotice`** at the top of the page: a warning for a choice the host refused (`fleetNotice`), an error when it did not answer; the wizard closes only when the host says there is a file.
- **Settings' Fleet pages with no `engine.json`** (Watching, Roles, Identities, Behavior) are one `EmptyStateView` with an accent button that opens the setup in the main window.

## Cards in the feed

One shell for every card that is "a line on top and rows under it": **`.workCard()`** (`WorkCard.swift`), a `primary` fill at 4.5 % under glass, rounded 12.
The tool group of a session, a markdown table, a slice, a review's findings and a closing line wear it, so the look is changed there once; never write the fill and the glass out again.
**Glass is one switch for the whole app, and `.glassSurface` is the one place that obeys it** (`CarrierUI/Modifiers/GlassSurface.swift`): a surface of the conversation (that shell, the person's bubble, a code block, an attachment, a notice, an approval, the message box and its buttons), a toolbar pill, a floating palette or a veil takes its glass from **`.glassSurface(_:flat:in:)`**, or from **`.glassSurface(material:flat:edge:in:)`** where it was a system material, and never from `glassEffect`, a `.glass` or `.glassProminent` button style or a `.regularMaterial` of its own (`scripts/check-structure.sh` fails when one appears, except in the modifier and in `LayoutPreview`, which sketches the choice before it is saved).
Settings > Appearance > Glass (`appearance.glass`) turns it flat: a quiet fill over the window's solid color and a 1 pt edge, no blur and no shadow (solid so what scrolls under it, or under a toolbar pill, is not seen through it; the fill is added first because a later `background` is drawn behind an earlier one).
It takes any shape that is insettable (`.capsule`, `.circle`, `.rect(cornerRadius:)`, `RoundedRectangle`), the glass with its tint and `.interactive()` as the system takes them (flat is never interactive), and the flat fill to use in its place (give a tinted glass its tint as the fill; a button over it keeps its label colour).
`edge: false` is for a backdrop that has no outline of its own (the sidebar's fallback under a pinned header).
Terminal translucency (`appearance.translucent`, `terminal.opacity`) is a different thing and stays separate: a terminal pane is always a card of its own, even with Cards off (`terminalSurfaceCard`, shared with the Settings previews), and it obeys Glass through `glassSurface` with the same `CardGlass.veil` as the page's card: Glass off is the theme's opaque colour under a 1 pt hairline; Glass on is the system's glass (its rim of light) with the pane painting the theme's colour at the person's opacity over it, so nothing blurs over the text; the pane is kept 2 pt in from the card's edge (`TerminalSurfaceCard.rim`) so its tone does not hide the glass's rim. The tab strip and the Terminal page's header rest on the window, not on the terminal's tone, and the card starts 8 pt below the header's row so the header's buttons have as much room under them as over them.
The message box's flat fill is a notch darker than the window in the dark scheme (black at 22 %), not a lighter one.
Work the agent did (calls, thoughts, messages, an error) is drawn with the chat's views (`ChatToolGroupView`, `MarkdownView`, `FailureBannerView`) wherever it shows; do not draw a second tool card. The tool group, its kind chip, the hand over, what came back, the preparation, the diff and the failed turn's banner live in `CarrierUI/Feed/` and draw on the iPhone too: there a line that opens is at least 44 pt and grows with the text size, an action is always in view (never only on hover), and the feed sets `solidSurfaces`. In the conversation itself a failed turn is a cut, not a banner.

- **The card and its line are `FoldCard`, and its rows `FoldCardRow`** (rules in `apple/Sources/CarrierUI/COMPONENTS.md`): a tool group, a delegation, the preparation of a session and a session's result are one card each, never a card drawn by hand; the lead, the summary (a finished tool group puts an `AvatarGroup` of its kinds of step before "N steps"), the time and the chevron are its slots.
- **Kind chip (`KindChipView`)**: a small capsule on the live line of a call group (`ChatToolGroupView`) that names what the agent is waiting on (Thinking, Read, Search, Edit, Shell, an MCP server's name, subagents, or Needs you).
  Thinking uses the thought tint; Read, Search and Edit share the files tint; Shell, MCP, subagents and Needs you each take their own colour, and a long server name is cut on one line so the line stays 30 pt.
- **Two timers on the live line, and the slow call**: the timer at the right is the running call's own (`ToolGroup.liveTimer`), and the turn's time stands beside it in `quaternary` while it is longer; while no call runs (the agent is thinking) it is the turn's alone.
  A Shell or MCP call that has run for more than 30 seconds (`slowCallMs`; exactly 30 is not slow) draws its timer in amber (`Color.slowCall`) until it ends, and a Read, Search or Edit never does; nothing else of the line changes, and both timers are fixed-size so the line stays 30 pt at every width.
- **Every call on another session is a step of the tool group, not a line or a card of its own** (`CallRowView` in `CarrierUI/Feed/ToolGroupSteps.swift`, the same row as any call): `session_read`, `session_send`, `session_stop` and `session_list` are calls of the run like any other, so thoughts and other calls between them do not split it, a lone one is a group of one, and the run keeps its live line (chip `Session`, "Reading", "Sending to", "Stopping" or "Listing" and the title), step count, timer, red "N failed" and the Tool output setting.
  The row is a call's row, never a copy of it: the node (`message`, `send`, `stopCircle` or `list`), the verb in the infinitive like the chip ("Read", "Send to", "Stop", "List sessions"), the session's title as a link that opens it (`Button` `.carrier(.link)` in the subject's place; none for a list), what it brought on the right ("3 messages", "2 sessions", "done", "failed") and the chevron, which opens a `CallDetailView` (what was read, the message sent, the sessions listed, or the host's reason with the message it tried to send under it) in a `CodeBlockView` that folds by the Output length setting.
  VoiceOver reads it as one button and adds "Open session" as an action only when the row names a session (not for a list).
  Its folded line counts the distinct sessions read, once each however many times they were read ("Explored · 3 sessions read", the `message` icon among the kinds of step); a read opens to the person's messages with a `>` before them.
  VoiceOver reads the folded line as the title, the summary and "N failed" with Opened or Folded as its value, and a row as "Read <title>, 2 messages" (failed or stopped in its place) with the same value.
- **Read-only note (`ReadOnlyNote`, in `SubagentView.swift`)**: what stands in the message box's place when nothing can be typed: a `workCard()` with a line ("Subagent work is read-only.", "This run is read-only.") and a ‹ Back to chat button (‹ Back to the session from a slice card; for a provider run, the session that started it; no button in an agent's session, whose way back is ‹ in the header).
  The subagent view and the conversation of a provider run share it; for a run an approval it waits for is the card in the dock, above the note, a refusal of its answer is in the dock, and neither the composer nor the note is drawn until the first reply says whether it is a run.
- **Agent session page (`AgentSessionView`)**: what replaces an epic's timeline when one of its agents is clicked: a `workCard()` with who it is (`AgentIdentityLine`, the attempt as a `Badge`), then its runs with the session views, a hairline with words before the run that answers a review and that review's findings card right under it, and `ReadOnlyNote` at the foot; when its agent is the one that asks, the timeline's answer piece takes the note's place until the answer is sent.
  With Fleet stopped the card of a cut run also has a "cut" `Badge`, and what is not in memory is one `EmptyLine`, never a spinner.
  Its header has no links and no Stop: only `SubagentStateSegment`, for every session, and the right panel's button.
- **An epic's right panel (`EpicPanelView`, a sheet on the iPhone)**: sections of a `headline` with its count or state in grey at the far end over an `OverviewCard`; a row is a mark of 18 pt (a `Disc` green or red, the blue `SpinningRing`, or a hollow circle for what waits), a title over a caption, and the arrow of an external link when the whole row is one.
  Yellow is not used here: nothing in the panel waits for the person.
- **Subagent view (`SubagentView`)**: what replaces the conversation when a row of the Subagents list is tapped, one component that takes `SubagentWork` (header description, brief and flow items) and so serves the epic's slice card (`SliceCardView`, a row that opens it) unchanged.
  It puts the brief first in the flow, scrolling with it (under the header's blur, never part of the header), as `SubagentBriefCard` (`.workCard()`, labelled "Brief", two lines with a header control to open the rest when longer, and hidden when there is no brief) while `FlowItemView` for the subagent's own groups, thoughts and messages (the same live line and chip, keeping one run line per launch with no nested subagent row) and `SubagentResultCard` scroll under it, and in the message box's place `ReadOnlyNote` (below).
  All three are on `glassSurface` or the work card shell, so Settings > Appearance > Glass applies.
  Its **header** is the window's header (`PanelHeader`): the sidebar's flat button, a flat ‹ Back button (to the conversation) in the place of the window's own ‹ › (back and forward through the places chosen, which a subagent view does not draw, so there are never two ‹), then `HeaderTitle` (the description, 13 pt semibold, and after it "<type> · Subagent of <session title>", 11 pt `secondary`), and one glass capsule (`SessionHeaderCluster` with the subagent: `SubagentStateSegment` first (Running with a timer, Finished · duration, Failed or Stopped), then the Subagents and Processes counts when there are any, then Stop while it runs, a hairline between each); the panel button stays; a slice card's has the epic's title in the subtitle ("Builder · <epic>") and its state in a capsule of its own, with no counts and no Stop.
  While the subagent runs, Stop (`SubagentStopSegment`: red stop icon and the word, a round fill under the pointer) is the capsule's last segment and the arc turns round the whole capsule; it is gone once the subagent ended and never drawn for a host that does not list `stopTask`, nor for a slice card's subagent.
  `HeaderTitle` is one line (a session's project with its tile, a slash, the title and, quiet, its worktree) and cuts what does not fit, the quiet words first, so the header is as high as the conversation's at any width (`SubagentHeaderTests`, 480, 560 and 900 pt, four states, a 120-character title; a slice card's, Builder and Reviewer, three states).
- **Subagents and Processes segments (`BackgroundSegment`)**: the segments of the header's capsule (`SessionHeaderCluster`: one `.glassSurface(in: .capsule)`, `HeaderMetrics.itemHeight`, 28 pt, the height of the header's other capsules, that the two segments share with a hairline between them that fades under the pointer (`SeparatedButtons`), each its own button and its own popover), at the right of a session's toolbar (after the state while a conversation's subagent view is open, where they count what that subagent launched). Each shows its icon (`Glyph(.robot, size: 12)` or `.terminal`), the number running now (13 pt medium) and, smaller (11 pt, `tertiary`) beside it, a check and the number finished.
  While something runs its icon is the accent and the segment has no background of its own; with nothing running it is grey with the number `secondary`. A segment is there while it has running or finished ones and goes when it has none (Clear). A 6 pt red dot (`StateMark` when `statesByShape` is on) follows when nothing runs and one of the finished failed.
  While a subagent runs, `GlowEdge` turns a thin arc around the whole capsule; with no subagent running it stops, and a process alone never moves it. The state never depends on colour alone: the tint, the arc, the dot and the numbers carry it, and VoiceOver reads "Subagents, 2 running, 3 finished" (and the failed count).
  The segment reads nothing from the environment in its own body (its tint is a view of its own): a button redrawn when the pointer left it for the popover its click opens closed the popover.
- **Subagents list (`SubagentsListPopover`, `SubagentsListRow`)**: the system popover opened under the Subagents segment (600 pt wide, capped at 400 pt and never taller than the window allows, scrolling when longer) that lists only what the open view launched, in two sections made by `BackgroundSectionLine` (an 11 pt uppercase semibold title with its count and, at its end, a 12 pt accent link): "Running · N" (accent, with a beating `PulsingDot`; Stop all as its link with more than one running and a host that lists `stopTask`) and "Finished · N" (grey dot; Clear as its link), the last to end first. There are no launch lines and no nesting guides.
  A running row is tinted with `LiveRowFill` (the accent at 9 %), with a bold title, a spinner, the live timer and its own Stop (`.carrier(.ghost, tint: .primary)`, which shows on hover and keeps its place so nothing moves); a finished row is dimmed (`0.55`) with `EndedMark` (a green check, a red warning triangle or a grey stop square), its duration and how long ago it ended in `tertiary` (updated each minute).
  Each row shares the 30 pt `SubagentLine` inside `HoverRow` (a 16 pt lead, `KindChipView` for the type, `12.5 pt` semibold title, the step in `tertiary` while it runs, "Failed" or "Stopped" when it ended so, and nothing when it finished, then what it did and the timer fixed, `CardChevron` at its end, with long titles and steps cut and never wrapped so the height stays 30 pt at any width), with the lead marks above.
  What it did is `SubagentCallCounts`: an 11 pt icon and a count for each kind of call it made (read, search, edit, shell, other; the icon `ToolKind` gives each kind, the generic tool for an MCP call or a tool of no kind, tinted with the files and shell colours of `toolCall.*` and a quiet grey for other), left out when it made none of that kind; where the row has no room for them beside the whole title (and the room for a running one's step), and for a subagent whose own calls are not in the events (only the provider's count is), the row says "N steps" there instead, so the counts never cost the title its width (`ViewThatFits` in `SubagentLine`).
- **Provider runs and Sessions segments (`BackgroundSegment`) and their list (`HandedOverListPopover`)**: two more segments of the header's capsule, between Subagents and Processes, for what the open chat handed to other sessions (the child sessions it started and the sessions it created).
  The segment is the Subagents one (`Glyph(.cpu, size: 12)` for provider runs, `.messages` for sessions; the number running, a check and the number finished, the accent while any runs, grey otherwise, the red dot after a failure) and is there only while one of that kind works, is preparing or needs the person (when all finished it goes, and the finished live on in the conversation); it never turns the capsule's arc, which is for the chat's own subagents; VoiceOver reads "Provider runs, 2 running, 1 finished" and "Sessions, ...".
  Its popover is 480 pt wide (capped at 400 pt tall and by the window, scrolling) with "Running · N" and "Finished · N" lines made by `BackgroundSectionLine` and no link in them, because the host owns the state (no Stop, no Clear).
  A row is 30 pt, a `HoverRow` with a `FoldStatusMark` for the state (ring while it works, the attention dot when it needs the person, a tick, the failure mark or the stop square), `AccountMark`, the title or task (12.5 pt semibold, bold while it runs, cut at the end), the state in words only where the mark is not enough (a `Badge` "Needs you" in `.warning`, "Failed" in red, "Interrupted" in grey), and the `CardChevron`; a finished row's title is `secondary` and its marks keep their colour, never dimmed with an opacity that lowers the contrast of the words, and a running one has `LiveRowFill`.
  Its words are `DelegationState.words()`, so a state reads the same in the list and in the delegation card.
- **Rows hang under the line** behind a `SettingsDivider`, edge to edge.
- **A row that opens or links is one click target as a whole**: a 4 % fill under the pointer, and no lone small icon as the only way in.
  A `Button` or a `Link`, never only `.onTapGesture`: a tap gesture is not reachable with the keyboard.
- **An arrow that says "this opens GitHub" shows under the pointer**, not all the time.
- **A notice about an account wears its mark before the title** (`AlertView`'s `.media` with an `AccountMark`; the refused send's alert), only when the account has an icon, a color or a label; one with none shows the title alone, as the footer of an answer does.
- **Say a kind in a word, not in a dot** (`BLOCKER`, `SUGGESTION`): a colour alone is not read by everyone.
- **Open and fold a card with `flipCard`**: smooth, and none with Reduce Motion.
- **One thing, one card**: what a card's rows were checked by is its foot (a line under a divider), not a second card under it.

## The ring beside the microphone

`ContextUsageButton` (`ContextUsageButton.swift`), in the message box's row, left of the microphone and in the same 34 pt frame with the same round hover, so the two read as a pair; a session that is still to begin has only the inner one and its limits (`isNew`: no line about the context), and Settings > Chat > Message box > Context and limits turns it off.
Two rings in the colors of `QuotaBar`: outside the context (`ContextUse.share`, what the last turn ended with over the model's window), inside the account's 5h (or Weekly, or Monthly, when it has no 5h); the theme's accent, orange from 90 % and no other color, over a `primary` 12 % track.
A share that is not known (no turn yet, a host that does not send the window, an account that is signed out) leaves that ring as its track alone, and the numbers of a stale check stay at half strength.
A click opens the system popover, which is glass without drawing anything: the context as a `UsageMeterLine` with what is taken and what is free under it, then the limits of the account by its name (the `Stale` chip beside it), each a `UsageMeterLine` with its own `Resets in …` under it and its bar hatched where that reset gives the use back, then Open Usage (a session of another host has no Open Usage, since the page is This Mac's).
Without meters the popover says why in words, naming the host when it is not This Mac.
It names the account, since the box's own pill says the model.
The web page draws the same, line by line.
Do not draw a third kind of meter for a percentage: the popover reuses `UsageMeterLine`.

## Rows of a feed

A feed that is a column of the window (the timeline of an epic) is not made of boxes.

- **The epic timeline is a line with a mark for each step** (`EpicTimelineView`, in `CarrierUI/Epics` with the header, GitHub's side, the findings, the slice and the result cards, which the iPhone draws too; the app gives what a step ends in as `foot`), drawn from the bottom up: a done step is a `FoldCard` with its summary and, at the end, the marks of who worked and the time; the current one has a large title and its agents on the window, separated by `Divider`; one to come is a hollow mark on a dashed line with a grey title and one sentence.
- **Only a working agent's latest action glows**: one live `FoldCard` for each, hidden while its session is open.
- **Nothing is pinned over a feed that has no background**: the rows would scroll under its text.
- **The column is as wide as the chat's message width** (`appearance.messageWidth`), never a fixed one.
- **The text of a message (the agent's answer, the person's bubble) takes `.chatText()`, not `.scaledFont`**: its size and line spacing are the chat's own, which the app's text size does not multiply (the person's bubble and a subagent's brief pass `bubble: true`: they add no room between lines at Normal), and the gap between messages is `MessageSpacing.gap`, not the density. A font outside `ScaledFont.swift` still cannot be built from a number: use `Font.chat` / `NSFont.chat`.
- **What stops an epic (a stop that needs a person) is an `AlertView` inside its current step**, never pinned: a warning for what needs a person and an error for what failed.
- **A row of a session's feed (`FeedRowView`) is `Equatable` and its `==` lists everything it draws**: a new input goes into `==`, or its change is not drawn.
  What a row asks of the conversation (Continue, Try again) comes from `\.feedActions`, a value that is equal at every pass, never from a closure made in the parent's body: a different closure each pass draws every row again.
- **A quote (Reply) is a bar in the accent and the words**: one line inside the message box (`Quote(line:)`) and, in the sent message, inside the first bubble of words over them, two lines at most (`Quote(sent:)`); a message that starts with pasted text or code gives it a bubble of its own above them. Its pill (Reply, Copy, ⋯) floats over the selection on glass and is one for the whole window.
- **What the person is told is an `AlertView`** ([components](../apple/Sources/CarrierUI/COMPONENTS.md#alertview)): its variant says what it is about, and only the ones over the message box are glass. Never a plain coloured line under the box.
- **In an open session, how it stands and what was refused is a `DockNotice` in the Message box dock** ([its page](components/dock-notice.md)): a closed session, a gone folder, a refused option, a refused send, a failed dictation and a refused folder never push the box (the last two are over the box in New session too; in an epic's answer box they sit in the flow above it, so they cover no question); an archived session and a provider run keep their own notice where the box would be.
- **Any other problem the person is told of in a session, and one in a new one, is `ProblemNotice`** (a warning for what is theirs to solve: a refusal of the host, a name that cannot be used, no provider ready, a host older than the app (also over every page of Settings); an error for what failed: a session that could not be read, a folder), or `FailureBannerView` for a refused send (it adds the line that says where to sign in).
  Something that happened to the conversation (a context cut, a stopped turn, a failed one, a lost conversation, a fork) is a cut, `ContextCutDivider`: a line across with a glass capsule, its way out (Continue, Try again) inside the capsule; every other message of the conversation that is not a message is one `AlertView`.
  A cut that happens while it is watched comes in with `CutEntrance` (as the switch of agent does), never one of the history, and not with Reduce Motion. `splitNotice` breaks a sentence into title and detail.
  What is left as a line on purpose: Settings' `ProblemLine`, the dictation widget's own notices, the sidebar's blocks (a narrow column) and the text inside a row of a list.
- **What the agent handed to another session or account is `DelegationCard`** (`CarrierUI/Feed/DelegationCard.swift`), one card for each call, a `FoldCard`: its 30 pt line, a 12 pt glyph for the kind (`.mark`) (`.messages` for a session, `.cpu` for a run, the header's own), a `Badge` with the account's mark and "provider · model · effort" only for an agent that is not the chat's own, the link as an `.arrowUpRight` glyph and the chevron.
  It is static: no state mark, no timer, no coloured bar and no status dot, so a new row for the answer is another card and not a change of this one.
- **What came back from one of them is `HandBackRow`** (`CarrierUI/Feed/HandBackRow.swift`), another `FoldCard`, put where the host's `handback` event falls: its 30 pt line with the state's mark (`FoldStatus`: the tick for "Answered", the failure mark for "Failed", the attention dot for "Needs you"), the word in 12.5 pt semibold, the title of the session in secondary, the `.arrowUpRight` link and the chevron.
  It is open until the person folds it (the choice is kept like the card's): the answer as `MarkdownView`, a failure in red, or "Wants to run" with what it asks in code type, and under it one small Secondary button that says where it goes, "Open session" for a created session and "View run" for a provider run (read-only, with a way back), the same words as the link's tooltip.
  VoiceOver reads the line as "Answered, <title>" with the card's folded/opened value and hint, and announces that same phrase when the row arrives (an event of the last three seconds), never for the history.
  Under the opened row, at the right of that button, one quiet line says whether this chat has the answer: a check and "Read in this chat" (11.5 pt, secondary) once the agent got it, from the wake or from a wait, and "This chat is waiting for it" in the accent while a `session_wait` or `provider_run_wait` of this chat still holds it.
  When nobody told the agent (the chat was archived when the session ended, or the wake failed) the line is a second small Secondary button, "Read it in this chat", which sends the answer as a message of the person, starts a turn, and at once reads "Sent to this chat" with a check.
  The button is there only while the chat takes messages (not an archived chat, never a run's read-only one) and the answer has words; while the wake is still owed, and for "Needs you", the row says nothing of the sort.
  The button is disabled while a turn is open, and VoiceOver says why in its hint ("The agent is working, so it cannot be sent yet").
  VoiceOver reads the button as "Read it in this chat, <title>"; the line is read as its words, and the folded line says them after "Folded".
  The line goes under "Open session" when the two do not fit side by side.
  A row for each end and for each time an approval starts waiting, so a session that asks twice has two; the host's wake (the turn it opens in the creator) and its notices of the end draw no line of their own, since the row is what says it.
- **A session on another host is named by `HostTag`** (`CarrierUI/Feed/HostTag.swift`) on `DelegationCard`, `HandBackRow` and the Sessions list's row, before the agent's badge; `HandedOverMark` is that row's mark, the host's glyph while the account is not known.
  Where the device does not link that host there is no link glyph, button or chevron, and the row is not clickable; a session of the chat's own host shows none of this.
- **The preparation of a new session is `PreparationGroupView`** (`CarrierUI/Feed/PreparationGroupView.swift`), a group of the log and not a card of its own: one `FoldCard` (not foldable while it goes) with its 30 pt line ("Preparing the session…", the running ring as the lead, Cancel as the `foldAction` at the right) and a `FoldCardRow` for each step that has started, never one ahead of it (the node of a call: a ring while it runs and the step's icon when it ended, no tick; the words in `primary`, the time of the running step in the result column at the right once it has run 5 seconds, and the chevron, shown only on a row that opens).
- **The way back to the end of a feed is `FeedEndButton`** (`Features/Chat/Feed/FeedList.swift`): a 30 pt glass capsule with an arrow, centred over the message box, only while the person reads further up, and with the count of new answers beside the arrow when there are any.
  Its fill and its `.bare` button are the Reply pill's, so what floats over the feed looks like one thing.
- **The line under a message is `MessageFooter`** (`CarrierUI/Feed/MessageFooter.swift`; its rules, API and states are in `apple/Sources/CarrierUI/COMPONENTS.md`, its variants in the Components window), the only one: never a Copy button, a time or a model chip drawn by hand under a message. Its look: 24 pt tall; 26 × 22 pt buttons (Copy, Reply, Fork) with a 14 pt glyph in `secondary` and `.carrier(.bare)`, 14 pt apart; the time in 12 pt `secondary`; the model as a `Badge` (the account's mark and label only when it has them); and one line of 12 pt `secondary` at 80 % with how long and the tokens, 10 pt after the chip. It is in view whole or not at all, and starts at the edge of its message. Settings > Chat > Under an answer sets it (Show it, Numbers, How long it took, Message time).
  It stands right under the person's first message (`preparationGroupPlace`), not above the list; a fork's group is at the top of its conversation, with no first message, and a restore's right under the message that brought the folder back.
  A row opens only while it has a progress line or a reason: a running clone to git's percentage with a thin 4 pt capsule in the theme's accent (`QuotaBar`'s track and gradient, without its orange from 90 %) and its line, an action to the last line it wrote; a finished step shows no chevron and opens to nothing.
  A slow answer is a line under the rows in amber (`Color.slowCall`, "Still waiting for the agent · 0:25" and what it usually means) after 20 seconds in the step that waits for the agent; neither the time nor the notice shows for a failed or finished step.
  A step that fails stops the preparation and the group says so where it happened (`preparationFailed`: the host says the preparation failed, or says nothing of it and a step failed; while the host says it runs again after Try again the old failed step is not a failure): the header is "Could not prepare the session" in red with the failed lead (`FoldStatus.failed`) and no Cancel; the failed row has a red cross on its node and opens by itself to the reason in words in red (a failure with no reason says "The preparation stopped." under the rows), no step is listed after it, and Try again (`.carrier(.glass)`) sits under the rows, in the chevron-less column of their text.
  The refusal of the host to Try again or to Cancel is said under the rows in red, above Try again. With no first message in the feed the group stands at the top (`PreparationGroupPlace.top`).
  A restore's group lists only the steps that are the restore's (`preparationSteps(restoring:)`); nothing else draws the steps of a preparation.
  When the agent answers the group folds into one line in the same card (`PreparationGroup.live` is false): "Prepared the session" in 12.5 `semibold`, how long the preparation took at the right (`formatCallDuration`, `tertiary`) and the card's chevron, with no node, no Cancel and no time; opened it lists the same 26 pt rows, and a row with a reason still opens by itself.
  A group the host is not on that never finished (a restore that failed or was cancelled: `PreparationGroup.stopped`) is not folded as prepared: it is drawn open as the failed one is, the step it was running as a failed row, with the same red header and no Cancel and no Try again (reopening the session goes on from where it stopped).
  The rows with nothing to open are plain text, not buttons.
  The time on the folded line is that of the last attempt, from the first step after the last one that failed.
  Every session whose steps are stored has this line, a restore that ended has its own under its message, and a history read only from its middle draws none for the first preparation. The thinking row between Enter and the agent's first step shows unless a group is live (`ConversationModel.preparing`).
- **Only a hand-over is a card of its own** (`DelegationCard`: "New session", "Run on"), and what comes back is `HandBackRow`; everything else an agent does with another session (read, send, stop, list) is a step of the tool group (above), never a loose line, and there is no card of the sessions that are working.
- **Background processes are a segment in the window header and a list under it (`BackgroundSegment`, `ProcessesListPopover`)**, never a card over the message box: the segment after the Subagents one in the header's capsule (`SessionHeaderCluster`, 28 pt, one glass capsule for both, a hairline between them), with the prompt glyph (`Glyph(.terminal, size: 12)`), the number running and the check and number ended, drawn while the view has a process that runs or ended and counting only the processes that view launched.
  It follows the Subagents segment's rules (accent while any runs, grey otherwise, the red dot after a failure) except that it never moves the arc, even with Reduce Motion off, so nothing in it reads as the model working; its tooltip and VoiceOver say "Processes, 1 running, 2 ended".
  The system popover under it (440 pt wide, never taller than 400 pt, scrolling when longer) has "Running · N" (30 pt rows tinted like the subagents': a `PulsingDot`, the name in monospace cut in the middle (the end of a command is what tells two apart; the tooltip has it whole), how long it has run from when the host first saw it, and its own Stop on hover; Stop all in the line with more than one) and "Ended · N" (40 pt rows dimmed: `EndedMark`, the command, "Completed", "Failed" or "Stopped" with how long it took, and how long ago; Clear in the line). No exit code is shown.
  Its buttons are `.ghost`.
  Its Stops go through the host's `stopTask`, one process at a time, and never `interrupt` (with no turn running it would stop agent work too).
  The popover never opens by itself when one starts. What it shows (the counts, whether Stop is offered, when it is gone) is `ProcessesCard` in `CarrierCore`, which the conversation hands to the window (`WindowShell.processes`); `--fixture` has it in the session "Wait for CI on the release" (two processes; stopping one leaves it under Ended), in "Add dark mode to the landing page" (one), in "Every tool, one turn each" (eight, one of them a 120-character command, so the list scrolls and the names are cut in the middle) and in "Two launches with nested subagents" (the main agent's: one running and two ended, completed and failed; open its running subagent "Review the migration diff" for its own subagents and processes, which are different).
- **The header's terminal button is `AppIcon.squareTerminal`** (a square with a prompt: it opens the session's terminal drawer), so it is not read as the Processes button next to it, whose glyph is the bare prompt (`AppIcon.terminal`, which also stands for a shell command everywhere else).
- **Links in a header are `ToolbarPillButton`s on one glass capsule** (Settings' toolbar: the item hides the toolbar's own glass, `sharedBackgroundVisibility(.hidden)`).
- **The header's glass is capsules, not the system's toolbar.** ‹ › (or a subagent view's ‹ Back), the Subagents and Processes segments (one capsule), and the terminal button each sit in a `.glassSurface(in: .capsule)` of the same height; the sidebar's and the inspector's buttons are `IconButton`s with no glass under them.
  Settings' toolbar wears the same ‹ › capsule.
- **A way into a scratch session is an existing button or menu line with the pencil, never a new style, and shows only for a host that has them.** In the sidebar's Sessions row it is an `IconButton(icon: ProjectIcon.scratchMark)` among the hover actions, before the + ("New scratch session", the tooltip says ⌥⌘N); in the Sessions page's header it is behind the arrow of New session (`NewSessionButton`: two halves on one accent glass, the second opens New session and New scratch session by name), since a pencil alone did not say what it was; the Scratch group's header has the group's `+` replaced by one that says "New session in Scratch" and starts a scratch session, not one in the scratch folder.
  A page's header items must not read the hosts' state themselves (a read of an observable inside what a page puts in `windowHeaderTrailing` left the items on the header after the page was gone): the value is worked out where the page is made (the code map of the ways in is in [macos/AGENTS.md](../macos/AGENTS.md#new-session)).
- **A screen with several actions puts them in the toolbar through `SettingsHeaderButtons`** (`settingsHeaderButtons` in the environment: `set(owner, [(button, run)])` when it appears and whenever a button's state changes, `clear(owner)` when it goes), which draws a `ToolbarPillButton` on its own glass capsule for each (Watching's Check now and Watch a project…; a project's page has Pin, a toggle whose icon takes the accent while it is on, and New session here, the screen's one main action, `primary`, on accent glass); a single toggle is `SettingsHeaderAction` (the Projects list's Add project). Not buttons in the page's first row.

## Lines

Always `SettingsDivider`, never `Divider()`: the system's is a grey hairline that stands out on the dark themes. It is one whole point on purpose; **a half-point line over a translucent fill is drawn uneven on a Retina screen, so do not use `lineWidth: 0.5`.** Put the line in the row's `.overlay(alignment: .top)` and **put extra padding inside the row, never outside it**, or the line stops being halfway between two rows.

## Icons

The interface's own icons are named by what they mean (`AppIcon`, `CarrierCore/Shell/AppIcon.swift`: `.check`, `.close`, `.search`…).
They are drawn in the set the person chose in Appearance › Interface icons (`IconSet`, `IconSets.swift`): Tabler (the default), Lucide or SF Symbols.
`iconAsset(_:in:)` says which SVG or symbol each icon is in each set.
They are drawn by `Glyph(.check, size: 14)` (`CarrierUI/Icons/Icons.swift`) and, with words, by `Label("Save", icon: .check)`.
Never write `Image(systemName:)` for a new icon of ours.
Add the case to `AppIcon`, its entry for all three sets (the `switch` does not build without them) and the SVGs (each set's `SOURCE.txt` says how).
`IconsTests` fails when a set lacks an icon or its file, and `build-app.sh` when the app lacks one.

Size is in points at the base text size.
`Glyph` scales it by the person's text size, so a `.font` after it does nothing.
The color is the one of its text (`foregroundStyle`).
A small white mark on a color (a state's check, a sidebar tile) is `bold: true`, three quarters thicker, or the weight would be too thin to read.
An icon that says something on its own (a tick that means "Pasted") takes `label:`, and one drawn in a circle or a capsule is wrapped in `.accessibilityElement(children: .ignore)` with its label; an icon beside words says nothing.

The weight is the person's too, Appearance › Icon weight (`IconWeight`, 1.5 by default, from 1 to 2.5).
For the two SVG sets the `stroke-width` is rewritten when the image is made, and the image is kept by set, icon and weight.
Every `Glyph` is drawn again when either changes; for SF Symbols the weight is the weight of the font (1.5 is the regular one).
A solid icon (`.warningFilled`, `.playFilled`) is a filled file where the set has one (Tabler), a filled outline where that stays readable (Lucide's play and stop) and an outline where it does not.

What the system draws stays in SF Symbols whatever the set is, so that it looks like the rest of the Mac.
The exception is the sessions' sort and filter menu (`sessionViewMenu`), which draws the app's icons.
That is the window's toolbar (⋯ and the like), the items of any menu (the status item's, a context menu, the composer's pop-ups), the symbols of the menu bar's icon (a call's, the cup; the logo is Carrier's own mark), the check and chevrons of a select and the disclosure of a list.
The item of a menu and the native button of the window's toolbar are `Label("Reveal", systemIcon: .folder)`.
The system draws their images, so they take the icon's SF Symbol, and a `Label(icon:)` there would lose its image.
The glass pills of the toolbar (`ToolbarPillButton`, `IconButton`) are ours and use `AppIcon`.
Provider marks (LobeHub) are their own set, and so are file and folder icons: Material Icon Theme, Catppuccin, Symbols or Charmed, as chosen in Appearance › File icons (`FileIconSet`, `FileIcons.swift`).
Another file icon set is an entry in `scripts/update-file-icons.mjs`, the folder it writes and a case of `FileIconSet`.
The icons of an account (`AccountIcon.symbol`) are SF Symbols, since the host offers them by name.

The components that take an icon (`IconButton`, `EmptyStateView`, `AlertView`, `ToolbarPillButton`, `Badge`, `FilterChip`, `SegmentedChoice`, `StateGlyph`…) take an `AppIcon`.
What the model says of an icon (`EmptyState.icon`, `ToolKind.icon`, `FileCategory.symbol`, `stateSymbol`, `SendStep.icon`) is an `AppIcon` too, so the core stays free of the names of any set.
An effect an SF Symbol had is a modifier of `Glyph`: `.glyphSpinning(_:)`, `.glyphBouncing(_:)`, `.glyphPulsing(_:)` and `.glyphKick(_:)`.
None of them moves with Reduce Motion on, and the three that repeat are only for what lasts a moment, since SwiftUI draws the window at each frame of them; they stop while the window is hidden, where there is a `Viewing` (not in the dictation widget).
An icon inside a `Text` is `Image(inline:)`.
For an `NSImage` (a text attachment, a layer) use `IconImages.image(_:)` and `.tinted(_:)`; a layer reads `IconAppearance` in `updateNSView` so it is drawn again when the set changes.
A fourth set is a folder of SVGs with its licence, a column in `iconNames` and a case of `IconSet`.
Keep the sets few, since every new icon of the app has to be found in each.

## Buttons

Every button wears `CarrierButtonStyle` ([components](../apple/Sources/CarrierUI/COMPONENTS.md#carrierbuttonstyle-and-carrierbuttongroup)).
Built on it: `IconButton` (an icon with its name), `ToolbarPillButton` (a word on a glass pill of the toolbar) and `CheckButton` (Check again).
A message box's one button is `SendButton` ([its page](components/send-button.md)): never draw Send, Stop, Steer, Queue or Interrupt by hand.
On the Mac its Steer, Queue or Interrupt word grows out of the circle as a second drop of glass (accent glass with a divert arrow for Steer, neutral glass for Queue, orange for Interrupt), still with Glass off or Reduce Motion.
These draw their own face on purpose, because what they draw is the control: `SendButton`, `DictationButton`, `ContextUsageButton`, the key cap of `KeybindingsTab`, the theme tiles (`OnboardingThemeStrip`, `ThemeGallery`), `SelectButtonStyle`, `RestoreButton`, the header's counts (`BackgroundSegment`) and its Subagents and Processes capsule (`SessionHeaderCluster`).
Here are only the rules of use.

- One `.primary` per form or row, the rest `.secondary`; `.ghost` for the actions of a page header and the chevron.
- A title bar's item with a glass pill of its own has `sharedBackgroundVisibility(.hidden)`; an item of the sidebar column's `.toolbar` goes after the window's buttons with `placement: .automatic` (`.navigation` puts it on the detail's side).
- **A button that does something has an icon** with its words: `Label("Save", icon: .check)`. Used: Save `.check`, Cancel `.close`, Remove `.trash`, Add `.plus`, Check again `.refresh`, Open on GitHub `.externalLink`, Reveal clone `.folder`, Reveal `.folder` and Open `.fileText` (a file), Detect `.refresh`, Use another… `.folderPlus`, Use the Homebrew one `.undo`. Outside a `Menu` give the label `.labelStyle(.titleAndIcon)` when it sits in a text or icon style.
- **A row that acts on a file or folder** (Behavior's Files) has a Secondary button, Reveal or Open. While the path is missing the button is disabled and reads "Not created yet" with `.folderQuestion`. Its `.accessibilityLabel` is the verb and the row ("Reveal: Logs"), so VoiceOver can tell three such buttons apart.
- **A button that works for a while** (Detect) keeps its label and its size and is disabled while it runs, with a small `ProgressView` beside it that has an `.accessibilityLabel` ("Detecting"); when it ends, the result is announced to VoiceOver. Swapping the label for the spinner makes the row jump and leaves an unnamed button.
- **A button that asks again is `CheckAgainButton`** (`Carrier/Features/Onboarding/CheckAgainButton.swift`, its states in `CheckPhase`, drawn by the piece `CheckButton`, `CarrierUI/Buttons/CheckButton.swift`, which takes the phase as a value): Check again and Check now, in every place. At rest it has the refresh icon and its words; while it checks the arrows turn and it says "Checking…"; a check the person asked for ends in a green mark that draws itself and "Up to date" (a red cross and "Check failed" when it failed, pass `failed:`), for 3 seconds, and rests. A check the page ran by itself (when it opens) ends at rest, claiming nothing. The four faces share one cell, so the button keeps its size and nothing beside it moves; it is never `.disabled` (that dims it): a click while it runs or shows its result does nothing, and one after a failure tries again. The skin is the place's: `.toolbar` (the item adds the glass), `.capsule` (a row of a form, the default) or `.text` (a page's header). Give it `checking:` from the state that already says so; do not draw a spinner beside it.
- **Fleet's block of controls is `FleetControlBlock`** (`Carrier/Features/Fleet/FleetHomeView.swift`, its words and buttons from `fleetControl` in `CarrierCore`): the first thing on the Fleet home in every state, a tinted icon, the state, one sentence and the buttons at the right.
  It is the one place of the Fleet home with Check now, Pause or Resume and Stop: its header has no buttons.
  A Fleet page that is not the home keeps it while the engine runs (`ControlsWhileRunning`).
  One button at most is Primary: Start, Resume, Retry or Keep running.
- A form that is a card has its buttons in a row: Remove on the left, then a `Spacer`, then Cancel and Save, with 10 pt more above than the fields have between them. A form that is a screen of the Settings window (the account editor) has none: Save (or Add) is the toolbar's, Remove is the last row of the form and asks first (its ellipsis is that question, an alert), and Cancel is the window's back.
- **A Stop of Fleet goes through `MenuControls.stopCarrier`** (the block, the menus and the palette), which asks with `stopCarrierAlert`: never an alert of its own ([when it asks and what it offers](macos/lifecycle.md#stop-when-the-agents-finish)).
- **Remove with more than one answer is a `confirmationDialog`, and what stops it is an alert**: a project Carrier made asks Remove from Carrier, Also delete from disk (destructive) or Cancel, with what each does in the message; an alert then names what stops the delete (a session of the project open, a failed move to the Trash) with OK, or, for unsaved work only, offers Move to the Trash anyway beside Cancel. A project the person added keeps the plain Remove alert. An idle session whose folder was deleted gets a neutral `DockNotice` with the trash mark in place of the closed-session one.
- Destructive is `role: .destructive`; a plain capsule does not turn red by itself. When a screen has one destructive action, say so with colour (`.carrier(.ghost, danger: true)` turns red under the pointer).
- Do not use the system's bordered, borderless or `.glass` buttons in Settings, and no SwiftUI `.glass` or `.glassProminent` button style anywhere: a capsule button on glass is `.carrier(.glass)`, and the other button beside one (Cancel) is `.carrier(.neutralGlass)`.
- **Middle-click close on tabs or rows uses `.onMiddleClick(perform:)` (`MiddleClickModifier.swift`)** so middle-button events are handled within the view's visible bounds without interfering with SwiftUI left-clicks, hover tracking or context menus.

## Rows that open something

A row that opens an editor or a form shows **a chevron `.chevronRight` at its right and is clickable all over**:

- The chevron is a `.ghost` `Button` with `.accessibilityLabel("Edit …")` and a `.help`; it is dimmed (`.disabled`) while that row is the one open.
- The row has `.contentShape(Rectangle()).onTapGesture { … }` (guard it so a second click on the open row does nothing). A button inside the row (Sign in, Reset, Use in a role…) keeps its own click: a `Button` takes the click before the row's gesture.
- When the row opens a form below it, the chevron **sits in a fixed 26 × 26 slot and turns 90°** (`rotationEffect`); it must not move or resize. (`RoleRailRow` in `RolesParts.swift`; Watching's list rows are drawn the same.)

## Fields and selects

- **A text field is `TextField(…).settingsField(width:)`** (`CarrierUI/Fields/SettingsField.swift`): a quiet fill with rounded corners of 8, no line while idle, the theme's accent as a 1.5 pt ring while it has the focus, and a click anywhere in the box puts the cursor in it. `width: 240` for a short value, no width to fill the space given (a multi-line field too). Do not use `.textFieldStyle(.roundedBorder)` in a form. In a form that is a page of the window a field is `TextField("", text:, prompt: Text("…"))` with an `.accessibilityLabel`: a form takes the title of a field for its label (at the left of it, with its text at the trailing edge) and `settingsField` hides it, so a title left as the title would show no prompt and leave the field with no name for VoiceOver.
- **A slider of a row is `settingsSliderWidth`** (210 pt, the width of a field, so the tracks begin on the same line) **with `.labelsHidden()`**: in a form the track is otherwise drawn at about half of its frame, right-aligned in it.
  The Terminal page's sliders are one piece, `TerminalSliderRow` (`Features/Terminal`), which stores only what the setting's clamp allows; a value that follows something else until it is set (the opacity) shows the inherited value in the same readout, and the row's ↺ gives it back once it is set.
- **The theme's own accent says so in a word** (`AccentSwatches`): on the Mac it is a capsule with its color and "Theme", a line after it, then the seven colors, and last a disc with a + that opens the color panel and is filled with the color picked there; on the iPhone, with no room for the word, it is a disc before the line.
- **A colour a setting may leave to the theme is two discs** (the accent's own piece, `ColorDisc` in `CarrierUI/Selects/AccentSwatches.swift`: an 18 pt disc (25 pt on the iPhone) that is a button, the chosen one with a ring; `AccentSwatches` and the terminal's color rows are both made of it, the rows as one view, `TerminalColorPickRow`, that Blocks and Colors share, and the popover of a palette swatch draws the same pair as `TerminalColorDiscs`): the first is what the theme gives (a line after it, on the iPhone, where the seven colors share the row) and is chosen while nothing was picked (clicking it goes back to following the theme), the one with a + opens the Mac's color panel (`ColorPanelOpener`) and is filled with the picked colour (`AnyColorFace`). Following the theme stores nothing; it is never a colour that happens to equal the theme's. Both discs have a name for VoiceOver and a tooltip (the tooltip is a pointer effect, so Settings › Terminal, which draws none, shows none there).
- **An ordered subset is one row per item, with a switch and two arrows** (Settings › Terminal › Command line's chips, in `TerminalCommandLineGroup`): the items that are on come first in their order, then the ones that are off; each row ends in an arrow up and an arrow down (`IconButton`, `arrowUp` and `arrowDown`) and then the switch. An arrow moves the item one place among the ones that are on and is disabled at the end of the list and while the item is off (its tooltip says to switch it on); a switch that turns an item on puts it at the end. Every arrow is named with the item ("Move Directory up"). There is no drag: no piece of the app orders a list by hand outside the Terminal's own lists, so this is the least built from the pieces that exist, and the rules of the order are pure (`OrderedSubset`, which `TerminalInputSettings` uses) with tests.
  A list of items a person adds (Settings › Terminal › Text › Fallback fonts) is the same rows with a remove button (`IconButton`, `close`) in place of the switch.
  A `ChoicePopUp` in the group's first row adds one: its first option ("Add a font") is the label and picks nothing.
  An empty list is allowed and says so in that row's detail.
- A search field is the same field with `icon: .search` (`settingsField(icon:)` draws the symbol inside the box) and a prompt that says what it searches ("Search repos").
- A field that saves as the person leaves it (Roles) passes its own focus: `settingsField(width:focused: $focused)`, so the ring and the save follow the same state.
- **A few fixed filters are a `SegmentedChoice`, a filter that grows with the data is a row of `FilterChip`s** (`SegmentedChoice.swift` in `UI/Selects/`, `FilterChip.swift` in `Features/Projects/`: only the Projects page uses it): the recognizer of the speech models, the outcome of a dictation and the visibility of the repositories are segmented ("All" is one more segment, there is no second click to go back to it); the tags of the projects are chips, small capsules that are on (the person's accent, as the piece of the segmented: a 24 % fill, a fine edge and the text lifted or deepened by `accentInk`) or off (a quiet fill and a fine edge), in a row under the search. `SegmentedChoice` is a few exclusive choices in one quiet capsule, the chosen one a piece tinted with the person's accent (`.tint`) that slides to the next, every choice as wide as the widest and with the same type and padding so nothing changes size (Usage's metric and range); the system's segmented `Picker` is not used: it is flat in a view (glass only in a toolbar) and takes the Mac's accent, not the theme's. Chips that exclude each other start with "All" and a second click on the one that is on goes back to it (the projects' tags); an on/off filter ("Hide watched") is a chip of its own at the right of the row; a filter with many values (the owner) is a `SelectMenu`. The filtering is a pure function in `CarrierCore` with a test (`repoGroups`), not logic in the view.
- **The two sides of a branch are drawn the same everywhere** (`WorktreeStart` in `BranchSheet.swift`): Remote is a cloud, `teal`, and Local is a drive, `indigo`.
  The branch picker of a new worktree puts them as a `SegmentedChoice` (with the number of rows of each side in its title) under the search field, full width, one list under it at a time.
  The "from" chip of the sentence and the ref of the summary wear the colour of the side the worktree is cut from, so the ref says where it comes from before it is read.
  A row of the Local tab whose branch is not on `origin` has a `Badge` "not on origin" in `secondary`.
  A row of the Local tab whose branch differs from its copy on `origin` has a `Badge` "N behind origin" (arrow down) and "N not pushed" (arrow up) in orange, each only when it is not zero.
  The summary's warning about the choice (behind with Local, not pushed with Remote) is a `ProblemLine` under the "from" line, inside the same quiet box.
  The footer's "Could not reach origin" is an orange line under when the branches were last fetched, with no button and no error card: the fetch that runs on choosing a project asks nothing of the person.
  The picker of a folder session (no worktree) has the same tabs, so the two experiences are one: it opens on the side of the branch picked (Local when none was) and its tab is only the sheet's own, never the worktree's choice. Only the picker of a repository to clone has no tabs, only the two sections it always had.
- **The Projects list is rows, one group for each host, not a table**: with the columns gone the name never competes with fixed widths, and each row says its data in words ("Last active 2h · Size 118 MB") under the name and the repository and path. The order is a Sort choice (`ChoicePopUp` over `ProjectSortKey`, a pure `ProjectOrder` with a test) and not a title that sorts; the groups are `SettingsGroup` with `.icon` (the host's icon) and `.below` (where its clones go), and a host's count or state is its accessory.
- **A choice among a few words is `SelectMenu`** (`UI/Selects/`), the one select of the app: the system's own pop-up (a SwiftUI `Picker` in the menu style, `.labelsHidden()` and `.fixedSize()`), which in a form is drawn as the Mac draws it, the chosen word at the right of the row with the up and down chevrons in a small circle, and opens the system's menu with its own check. Outside a form (Usage's filters, a card page) the system would draw a boxed pop-up, so `SelectMenu` draws the same face by hand there (the word and `SelectChevron`, `SelectButtonStyle`) over the same system menu and check: a select looks alike wherever it is. It takes the room of its word: **give it no width**. The model picker's button (`ModelPickerButton`) is the same face (`SelectButtonStyle` and `SelectChevron`: no box, the words and the circle after them) over a popover, so every select looks alike. For a value (an enum, a stored string) use `ChoicePopUp(label:options:selection:)`, which wraps it: the choices are `(value, title)` pairs and the binding is the value itself. Do not use AppKit's `NSPopUpButton` or a hand-made menu button; the first draws badly in a form and the second has its own check and highlight. The first item is "Use default" (the empty value, nothing written) or "Same as everywhere (value)" when it inherits; where the choice is among several rows and at most one holds it (Providers' Text generators, one select a server), it is "Not used", and choosing it on the row that holds the choice clears it. A value already stored that is no longer on the list stays on it, so opening the editor never changes it.
- A text of several lines (an instruction, a prompt) takes the width of the card: `SettingsStackedRow` puts the title and the detail on top and the control under them, and the box is a `TextEditor` in `settingsField()`. Turn the system's writing tools off on it (`.writingToolsBehavior(.disabled)`), or its "Write with Siri" button sits on the box.
- A box of several lines in a row (`TextEditor`, "Launch arguments"): `scrollContentBackground(.hidden)`, 4 pt padding, the same fill, and **the size goes last, around the padding**, so the row grows with it.
- Turn off the system's writing tools on a form of paths and arguments: `.writingToolsBehavior(.disabled)`.
- **A form's controls are one width**, whatever they are (a field, a box, a grid of choices; a select is the exception, it takes its word's): they end on the same line down the card, so the form reads as a column. The account editor's is `AccountEditor.controlWidth`, which is `settingsSelectWidth`; its icon and color choices are not in the form but behind a Change… button that opens them in a popover, in eight 30 pt tiles per row (`AccountEditor.gridWidth`). Do not give each field the width of its value.

## Lists and menus

- **A file of a message is looked at in `AttachmentPreview`** (a sheet of the window's size, `windowSheetSize`): its name and "n of m" and a Secondary `Show in Finder` (`folder`, small) and the `IconButton` close on top, Quick Look under, a glass circle with a chevron at each side (and ← →) only where there is a file further. A chip opens it with `AttachmentChip(open:)`, and only for a file that goes, is not a folder and is on this Mac (`canPreview`); the others reveal in Finder when this Mac has them.
- **A file of a message is an [`AttachmentChip`](components/attachment-chip.md)** and a long pasted text a [`PastedTextCard`](components/pasted-text-card.md), in the conversation on both platforms and in the Mac's box; the iPhone's box shows its files as `AttachmentThumbnail` and pasted text as text.
- **A file going to the host is its chip with a spinner** (`AttachmentChip`): the badge takes a small `ProgressView` over a dimmed badge, and the line under the name reads "Uploading · 40%" (`uploading`); a refusal or a failure stays on the chip in red, as a file that is too big does, and Send is off with its tip "Waiting for the files to finish uploading" while any chip uploads.
- **The card that opens on a row (a session's `SessionPeekView`, an epic's `EpicCardView`) draws its facts with `CardFactsGrid`**, by the fact's `kind` (`CardFact`): words wrap, but a folder or a branch is one monospaced line cut in the middle with the whole of it in its tooltip (a long path never breaks over four lines), and an agent is its account's mark and short name; a fact may have a `detail` line under its value (smaller, monospaced, wrapped: a worktree's whole path, the branch it was cut from). The state under the title wears the row's own colour (orange for what needs the person, green for Done), and says Done, as the row does, for a turn that ended unread.
- **What a session's row says of its background processes is `SessionProcessMark`** (`CarrierUI/Chips/SessionProcessMark.swift`, shared with the iPhone): the `terminal` glyph (9 pt) and the count (10.5 pt medium, monospaced digits) in a 15 pt capsule, grey, with no colour of its own, no motion, no ring and no clock, so nothing in it reads as the model working. It sits at the right of the row's second line, before the providers, and the providers go down to the third line when the row has one; the title and the time keep their line, so Pin and Archive, which take the time's place under the pointer, never cover it. It shows while the session has one process or more, a turn included (beside its arc and stopwatch), and is not there with none; its fill is the third line's pill's (`rowState`: quiet at rest, a little more under the pointer, white at 14 % on the selected row). The hover card names the processes in a line of its own (`Running`, a grey terminal glyph before each name, three at most and "+n more"), never with the cyan dot of work. VoiceOver reads "N background processes" in the row's label (`SessionRowContent.processesSpoken`) and the mark itself is hidden from it. The Sessions home's row draws the same mark at the right under the time, before the providers, and gives it `names` (up to two, then "+n more"; 200 pt at most, then an ellipsis) in the count's place and `spoken`, because that row combines its children and the mark is the one that says the count to VoiceOver.
- **A terminal group is `TerminalGroupHeader` and a name typed in place is `InlineNameField`** (`Carrier/Features/Terminal/TerminalGroupHeader.swift`: the Terminal area's own pieces, not in `CarrierUI/`): the header is as tall as a terminal's row in the size chosen on Settings › Terminal (a 32 pt tile for Large, an 18 pt one for Small, the row's own padding), tinted in the group's `ProjectColor` (`color` at 22 %, 30 % under the pointer) with its name in `ProjectColorText` (the same hue, a lighter step in dark) in the item size, semibold. Its tile sits in the column of the terminals' icons and shows the group's folder or the icon the person chose; under the pointer a chevron of the tile's size replaces it, turned down while the group is open, and a click on the row folds it. Under the pointer too: Pin or Unpin, the ⋯ that opens the group's context menu (`TerminalRowButtons`, shared with a terminal's row) and a `+` that adds a terminal to the group; they fade in with `easeOut(0.15)` and keep their room, so the row never moves. The count is a capsule at the end. A double-click or Rename Group swaps the name for `InlineNameField`, which takes the keyboard with the text selected (Return or a click elsewhere keeps it, Escape drops it) and is what the later renames of the list reuse. **Settings › Terminal › Style and theme › Theme › Group color** chooses whether the tint is the header's only or the group's (`TerminalGroupStyle`: one box of `color` at 16 %, rounded 12, behind the header and its rows, ending where the last row's own fill does, the box clipped to its rounded corners, and the header taking them under the pointer: all four while the group is folded and only the top two while its rows are under it). The chosen row of a group is filled with a darker tone of the group's colour (`PieceTheme.selectedRow(dark:group:)`, given to each row by `rowSelectionTint` from the group its terminal is in, so a pinned terminal that is in a group wears it in both its rows) and a row in no group with the person's own (`selectedRow(dark:)`); on that row the folder line is the words' own colour at 75 % and not the system's grey, which is about 2:1 on the darker fill, and the group's name keeps 4.5:1 in every theme (`ProjectColorTextTests`). The header is a heading with its state and, from the keyboard, a stop of the Terminal home's arrows that Return and Space fold. The words of a terminal's or a group's context menu come from `terminalMenu` and `terminalGroupMenu` (`nativeTerminalMenu` turns them into the native menu), so a new entry is added to that one list.
- **The sessions list moves to its final layout at once** (`SessionsSidebarView`, the constants and the card in `SessionListMotion.swift`): when a session changes, the order changes or one comes in or leaves, every line only fades and every row travels to a place that does not move, with one spring (0.25 s, a small settle: `.spring(duration: 0.2875, bounce: 0.22)`); nothing grows or closes in height, because rows chasing a height that changes at each frame take paths that cross. A row leaves with a fade of 0.15 s, faster than it comes in, and a group's title comes in 0.1 s after the rows have found their places. The row that travels because of what it did goes over the others on a card (`RowCard`: opaque in the sidebar's own color, a little lighter, with an edge and a shadow, always in the row and only its opacity changes: on at once, and off with a fade of 0.35 s from the moment it lands, since a view inserted while the row travels is born at its destination): the card is for a row whose status changed and that moved (wherever it went), and when only the sort changed, for the rows that go up; a row pushed by another, one that comes in or one that leaves has none (`SessionCards`, tested). While the list moves no row is lit by the pointer and none shows its buttons (`\.listMoving`). What is inside a row must be the same views in every state, so it travels as one thing: the title keeps one weight and the time at the right is one view whose text changes (`SessionTimeLabel`). With Reduce Motion the list does not move and the lines fade.
- **A list that opens and closes in one movement** (`TerminalSidebarView`, `TerminalsHomeView` and `TerminalRowsFold`, drawn by `TerminalBlockBox`): a group is one block (header, rows, one box) and folding does not take its rows out of the tree, since a view that leaves keeps a ghost of its old size for the ones under it to slide over; it closes them over their own height as they fade (`Reveal`, the layout animates its `progress`) and the blocks under follow that layout, then takes them out once closed, so a folded group's rows are not drawn or read (each row reads its terminal's tty every 2 s while it is in the tree), and puts them back, closed, a moment before they open; the task that does it is one `.task(id:)` on a stack (a change of the state cancels the one before, and a `Group` with its rows taken out is nothing for a task to hang on). The list is not lazy, since a lazy stack places what it has not drawn from an estimate while a height closes: every row of an open group is in the tree and reads its tty, which the sampler does in well under a millisecond for a dozen terminals, and a row's menu is made when it opens. A terminal, tab, split or block that comes in uses `reveal` and one that goes uses `collapse` with a quick fade (gone at once and giving its height back); the Sessions list used them too and no longer does. Do not draw the group's tint per line (the transition clips what a line draws outside its own bounds and leaves a seam) and do not put a `Button` around a group's name (its text moved apart from the row while the row slid).
- **The controls on a terminal block are the package's, not the app's pieces** (`TerminalPane`'s bar and `StopButton` in `macos/terminal`, drawn in the pane's own colours with SF Symbols: the app has no `IconButton` for them any more, since the app's scheme can be the opposite of the pane's). The bar ends short of the pane's floating controls (`TerminalPaneHeaderView`) where their lines meet (the app gives the package that corner), and the fade under it has no colour on a translucent pane. The words are the app's copy. Look at the package's `docs/api.md` before drawing anything over a block.
- **A thing a message names is a tag** (`PillAttachment`, `Carrier/Platform/PillAttachment.swift`: a command, a session, an agent or a host): 20 pt tall, radius 6, its tint at 20 % with a 1 pt edge at 50 %, a 12 pt mark and the name. A session's is the `message` icon in the accent; an agent's is its account's mark in its account's color, then the model and reasoning; in the box the pointer is a hand over it, because a click opens the panel that changes them (the model rows and the reasoning segments of the model picker, `ModelRow` and `ChoiceRow`). A host's is its own icon (`HostIcon`) in the accent, then its name, the same box in the message box and in a sent message. In a sent message a session's tag is a link with the icon before it, not a box.
  On the iPhone only a host's is drawn: an accent `Badge` over the field, and in a sent message its icon and name on an accent ground among the words (`ios/Carrier/Chat/HostTags.swift`).
- **A question with more than a sentence or two to say holds a view, not a longer message** (`callDownloadAlert`): the system's alert has no width to set and grows to its `accessoryView`, so a list goes there, 380 pt wide, with its text 6 pt in to line up with the alert's own.
  The system stacks the buttons under it.
- **A question a send raises is the system's alert on the root of the window whose box asked** (`hostPermissionAlerts`, `CarrierUI/Feedback/HostPermissionAlerts.swift`, shared with the iPhone: whether a server's agents may use a host a message names): each window with a message box has its own, and a window that closes settles it as Cancel. Where it grants something, Return is the button that grants nothing, as the person has just pressed it to send, and Escape keeps the message in the box. While the send waits, the box is held: Send is off and a small `ProgressView` with an `.accessibilityLabel` is beside it.
  On the iPhone the alert is on the chat screen and the spinner takes Send's place.
- **The `/` and `@` lists of the message box are one `SuggestionList` that floats over it** ([its page](components/suggestion-list.md)): a box never grows to hold a list.
- **Every control of the message box is 34 pt**, the height of a `.large` button (`CarrierButtonStyle.Size.large`): +, the model's pill, drafts, the ring, the microphone and Send, 8 apart; a new one takes the same (`IconButton(size: .control)` for an icon).
- **The files in the message box are one `AttachmentRow`** ([its page](components/attachment-row.md)): the box grows once, however many there are.
- **The queued message is one `QueuedMessageBar` in the Message box dock** ([its page](components/queued-message-bar.md)): the dock floats over the conversation, which gets that much room at its end; nothing that comes and goes there is put in the flow or moves what is being read.
  Send now steers the running turn and is hidden when the held message cannot steer (such as a `/command`, an open approval or an older host without steer).
- **A question of a stopped epic is one piece with the message box** (`AnswerPieceView`, [epics](macos/epics.md#answering-an-agent)): the question, its choices as `NumberedOptionRow`s (the approval card's rows, ⌃1 to ⌃9) and the same `MessageBox` as the chat, with `sendsContentApart` so a refused send loses nothing, no context ring and no model picker, and a chip that only names who asked. Escape minimizes it to one line, after ending a dictation.
- **What a stopped epic asks has one frame, `AskFrame`** (`CarrierUI/Epics`: mark, title, line, and minimize on the Mac; the iPhone uses it too): the question uses it with the message box, the quota piece ([epics](macos/epics.md#no-quota)) with `NumberedOptionRow`s and one Primary Continue, and no text field.
- **The waiting approval is one `ApprovalCardView` in that dock, nearest the box** ([its page](components/approval-card.md)): it minimizes to one line that offers no answer, its keys are ⌃1 to ⌃9 and never ⌥ (which types characters), and it takes no more than 440 or 60% of the pane.
  Choosing an agent opens `ReferenceTuningPanel` (model and reasoning, starting on the account's defaults), and a click on the tag opens the same panel.
- **A terminal's icon is what it runs** (`TerminalProcess`, `TerminalProcessIcon`): the program in the foreground, read from the tty (`TerminalProcessModel.kind`), else the command or title the shell sets. Claude, Codex, Antigravity and Ollama wear their provider's mark (the bundled `ProviderIcons`, in the text colour), Node, Python, Swift, Go, Rust, Docker and the databases the icon of their language or tool (`FileIcons`, in its own colours) and package managers, other command-line agents, make, git, editors, ssh and logs a symbol; a shell at its prompt is the terminal glyph. A terminal or tab with splits shows their icons together, and under the pointer the chevron takes the icons' place (a click opens or closes the splits).
- A row of a form that opens a screen (a provider, an account, a screen of Dictation, with what it holds at the right) is a `NavigationRow`: the whole row is a button with a chevron at its end, and the state it says goes before the chevron; an account's row (`AccountRow`) puts its usage at the right and, when that does not fit, under its text. A list of things to choose from (the repos) is a card with rows of 8 pt side and 6 pt top padding, a rounded 9 fill for the chosen one (`secondary` at 18 %), and a dot or a mark at the right for its state. A last row of the same shape, with a dashed tile and a plus, adds one (`AddRepoRow`).
- A tile for a thing is its mark in a rounded square: the project's `ProjectIcon` (32 pt, radius 9, its chosen image when the host has one (`ProjectIconImages` asks the project's host with `getProjectIconImage`, once for each project and image name), else its chosen colour and `AppIcon` mark when set, or its initials on a colour made from the name) for a repo or project (`ProjectIcon(base:host:name:colorKey:)` from a session's base folder and host looks the project up in that host's projects, and `ProjectIcon(repo:name:colorKey:)` from an epic's repository in This Mac's (`projectTile`), so every place that draws a project's icon draws the same one, and what is not a project draws from `name` and `colorKey` as it did before; `ProjectIcon(tile:)` is for a row of the project list itself, and a scratch session's row passes `scratch: row.scratch` to draw the dashed scratch tile, which belongs to no project), `ProviderMark(name:)` for a provider (its bundled icon in the text colour; `accountIcons` in `RepoRoleSave.swift` gives each account its provider's icon).
- **On the Roles page a role is its identity's picture, `RoleAvatar`** (`RoleAvatar.swift`; the Identities page draws the identity itself with it, 38 pt in its list and 64 pt on its screen, with no account in the corner): the bot's own logo (a rounded square of radius 28 % of its side, 38 pt in the rail, 64 pt on a role's screen) or its initials on a color made from its name, with the mark of the account the role runs on in the corner (`AccountMark` in a circle of the window's color and a 1 pt edge); a person is a person symbol and an identity that is not there a dashed square with a question mark.
  The picture is only help, so a picture that cannot be fetched is never an error: the initials stay.
- **The roles of an epic are `EpicRail`** (`RolesParts.swift`): one row of the form, the roles as buttons (a 5 % fill under the pointer) and between them a 2 pt line through the middle of the avatars' column with what passes on written beside it (dashed while the Lead reviewer is off).
  It is one row on purpose: separate rows would break the line at every edge.
  Reviewers that run at the same time (the Reviewer and the extra ones, each rowed by the name the person gave it, never by a position) are one step, `ParallelStep`: a box tinted with the theme's accent at 7 % around their rows, under a caption in the accent that says so; the rail's line goes into the box and out of it.
  The skill of a stage is a `Badge` that says where the value comes from (Solve's default in secondary; Global skills and This role's own in the accent) before what the role resolves to: a `SkillPicker` over the account's skill list (the reviewer being added has no account to list: its picker has no list and takes a typed name); the page starts the fields over from the file after each save, so they never keep what was typed.
  A value that is shown and cannot be changed (the Lead reviewer's skill while it is not in the file) is a quiet box in the monospaced face with the same chip before it, never a disabled field.
  Before the chip, one small dot says whether the account's skill list holds the skill (`SkillDot`, a 9 pt `Disc` in a 12 pt box, so the fields keep their right edge): green found, orange a named skill the list lacks, grey for what cannot be told (an approximate list, a list that could not be read), a skill that is off and a Solve default the list lacks, and a `ProgressView` ring while the list is read; why is in its tip and in what VoiceOver reads, never in a line of its own. With "Tell states apart by shape" on it is the state's symbol in its colour. An approximate list is never orange, and the picker's menu says it is approximate. Only when a name the person typed is missing from a list that is not approximate, a `ProblemLine` in a group of its own above the Skills group names it and says an epic that starts with it stops with `skill missing`. The group's footer is one line.
  The account's skill list has no row of its own: its line (whose list it is, how many skills it holds and when it was read, from `SkillListLine`) is the footer of the stage's picker, with a Refresh button at its end (`SkillPickerFooter`); an approximate list says so in plain secondary words and never in orange, and a read that failed is the picker's note.
  The stage rows of the Skills group have an `IconButton(icon: .info)` beside the title (`StageInfoButton`, the row's `titleAccessory`): it goes to the stage's own screen, a page of Settings and not a sheet (`SkillScreen`), drawn as a column of groups in a scroll view and not in the page's form (a native form drew the groups after the first dimmed: `RolesTabView.showsStage`), under the toolbar's title (the stage, and the role under it).
  For a role that is in the file the page begins with `SkillStepRail` (three segments in a `settingsCard`: a 22 pt disc with the number, or a green check once done, the step's name in 13 pt semibold and its line in 11 pt; the current one in the accent at 16 %, a done one goes back when pressed), then the step's title in 17 pt semibold over its line in 12.5 pt secondary, then the step's groups; the screen of a role that is not in the file has no rail and only the first step, and ‹ or Back comes back to the role.
  Every block of a step is a `SettingsGroup`, so the screen reads as the pages of Settings that are not forms: step 1 is the three groups of `SkillGuideBoxes` and a group "How do you want to start?" of three `NavigationRow`s (a 28 pt tile with the icon, the title over what it does; the template's has a Recommended chip); step 2 is Identity (name and description, each a `SettingsStackedRow`, `settingsField()` with the orange ring and a `ProblemLine` under it), a group with the instructions (a monospaced `TextEditor`, 240 pt high), a group of the hints (`SkillHint`: a grey or green dot before each, "n of m" at the title's end, never blocking) and a disclosure for the file as it will be written; step 3 is a group of rows (used for, name, how it is invoked, where it is written, what is linked) with the sentence about links as its footer, and a group Result with a green check line when it is chosen or an orange `ProblemLine`. Steps 2 and 3 end with a `SettingsDivider` and their buttons, Back and Continue or Create and use (Done or Try again after it).
  The Skills group's last row (`NewSkillRow`, only for a role that is in the file) has a New skill button that opens a popover of the role's stages, each a tile with the stage's icon (pull request for ship, comment for fix, eye for review, send for post), its title and what it does; a stage's missing-skill sentence has a Create “name” capsule at its end.
  What adds a role to the rail (Add a reviewer) is a row of the form under the rail, not a button inside it: a `SettingsTabRow` whose line says how many more can run, with a Secondary `Label(…, icon: .plus)` at its end that is disabled, and the line says why, when there is no room; it is always drawn, with the engine stopped or running.
  The screen of a role that is not in the file yet (a draft) says it with an orange `Badge` "Not saved yet" under its name and a footer under Who that lists what it still needs; a role that can be removed ends with a `SettingsTabRow` Remove… that asks first, as an account's does.
- **An agent role in a list that is not the Roles page (the repos') is drawn with `RoleTile`** (the provider's mark in a 34 pt tile, a power symbol when the role is off) and its settings with `roleSummary` (`Identity gh · Account pro · Model sonnet · Effort high`, the label quiet and the value in the text colour).
  In a list that is narrow, the model and the effort go on the first line in the text colour and the account and the identity under it.
  The mark follows the account's harness (`accountIcons`).
- **The model of a role (or of a failover step) is chosen with `ModelPickerButton`** (`Carrier/Features/Chat/ModelPicker.swift`), never typed: a pill with the provider's mark, the model and the reasoning that opens the chat's panel. That panel is one design with the message box's (`ComposerMenuButton`, whose button is a [`ComposerChip`](components/composer-chip.md)), made of the pieces of `Features/Chat/ModelPanel.swift`, 360 pt wide, up to 480 when a row of segments needs it to say its words whole (what has long text takes `keepsPanelWidth()`, so only the segments widen it): `AccountTabs` (each account its mark and its name, no box: the one shown is in full ink and semibold with a 2 pt line on the divider the row rests on, in the accent where it keeps 3:1 over the panel and lifted or deepened where it does not; under the pointer a quiet line (`primary` at 30 %) slides to the tab as it moves between them, with no fill behind it, and is there at once with Reduce Motion on; when the names do not fit only the chosen tab keeps its name, and when even the marks do not fit the row slides to the chosen tab and fades at its end; each tab is read by the name it draws), the models as one-line `ModelRow`s, and a `ChoiceRow` of segments for the reasoning and for each access option; no sliders or switches. The search is there only for more than five models, for a provider with no list, or after "Other model…", which is how a role names a model the list does not have. Its choices are `ModelPick` values, and the logic of what it lists (`pickerAccounts`, `modelOptions`, `effortSteps`) is in `CarrierCore/Chat/ModelPicker.swift` with tests. A role runs on its own, so the panel shows its access as full, not as a choice (why is in its tooltip). The Repos page uses the same picker for a repo's own roles, with `inherited:` (the first row of the list is "Same as everywhere", the first segment of reasoning is Default with a line saying what it follows, and the pill says what that is) and `fill: true` (the pill takes the width of the form). Settings > Sessions uses it for what a new session starts with, over the sessions service's agents and with `showsAccess: false`, since the person chooses the access in the message box.
  When the host lists local models, the list has two titles (`ModelGroupTitle`, `modelGroups`): On this machine, first because an agent's own list is long, and In the cloud; with none it has no title, and the picker of a role never lists one.
- **A list that can hold thousands of rows (the dictations of History) draws a page and ends with a Secondary `Show N more`** (small, centred, in the group of the count line), not a `LazyVStack`.
  The page sits in a form inside a `ScrollView`, and the cap is what keeps its cost bounded and testable.
  The cap and what is left are a pure function in `CarrierCore` (`dictationHistory`).
  A new search or filter goes back to the first page; a new or a deleted entry leaves the list where it was.
  Rows that the engine already caps (the files of a section at 500, a diff at 1000 rows) may be a `LazyVStack` instead, since their cost is bounded by that cap.
- **A context menu is `.nativeContextMenu { sections }` and a button that opens a menu (⋯, +) is `NativeMenuButton`** (`Carrier/Platform/NativeMenu.swift`), not SwiftUI's `.contextMenu` or `Menu` for a menu that shows icons: they draw AppKit's `NSMenu`, whose icons the system paints in the text's colour (SwiftUI's tints them with the accent, so two menus of the app looked different), built once when the menu opens (SwiftUI's rebuilds an open one and adds "Ask Siri"). The lines are `NativeMenuItem`s (title, an SF Symbol or a colour `.dot`, action, children, `destructive` in red, `disabledReason` as the tooltip of a line that is off); the sessions' and the terminals' menus are mapped to them (`SessionContextMenu`, `nativeTerminalMenu`), so a new menu is a list of items and nothing more. Still the system's, since they show no icons or are real pull-downs: `SelectMenu`, the Reset ⋯ of Settings, the copy menus of a message and of a table, and the Open pill's menu; a `Label` in one of those needs `.labelStyle(.titleAndIcon)` to show its icon. A field being typed in (a rename) turns the row's menu off (`enabled: false`) so a right click on it gets the text's own.
- Small facts of a status card are `SettingsTabRow`s: the label as the title, the value as its line under it (monospaced for a path), the action at the right; none draws its own divider. A page of this kind is a `Form` (`SettingsPage.usesForm`), so Roles' pieces (`EpicRail`, `RoleHero`) and the kit's rows keep their own margins.
- A state is shown by a green, orange or grey dot, or by `StatusMark` (`CarrierUI/Icons/StatusMark.swift`, a 16 pt round mark: `.check` green, `.exclamation` yellow, `.close` orange), at the right of a row that has no button or before one. While something runs, **each row turns its own `ProgressView` and says "Checking…"**; the page does not say it once in a corner.
- **A host's section header in the sidebar is `HostHeader`** (`Carrier/Features/Sessions/HostHeader.swift`, a feature view and not a `CarrierUI` piece: it knows `HostLabel`; its line is `HostHeaderLine`, which takes the pointer's place as a value so a test can look at it both ways). It reads like a group's title, not like a section box: the host's `HostIcon` as a bare glyph (16 pt, never in a tile, so it is not taken for a session's project tile), the name (13 pt semibold, primary), the status text only while the host is not connected (`HostLabel.statusText`: "Reading…", orange "Not answering · 2 min ago") and a status dot at the glyph's lower right. **Nothing numeric is in it.** It has no fill but the faint one every row has under the pointer; a host the person gave a color has the row tinted as `TerminalGroupHeader` tints with the `.header` style (the color at 0.22, 0.30 under the pointer) and its glyph takes the color. It is two points taller than its own hover actions (`HostHeaderLine.height`, which is `IconButton.side` + 2, so it is not thin) and their room is kept at rest (transparent, out of reach), so the pointer changes no height and moves nothing under it (`HostHeaderTests` checks the height hovered or not, in every state). The actions at the right under the pointer are the `...` `NativeMenuButton` (Reconnect, which is `HostConnection.check()`; Change Icon & Color…; Host settings…; then, after a line, Mute notifications (Turn notifications back on while muted; SF Symbol `bell.slash` and `bell`) and Hide from the sidebar, neither of which This Mac has) and the fold chevron `IconButton`; pressing the row folds it; no chevron at the left. A host whose notifications are muted (`HostSection.muted`, `HostHeaderLine.muted`) keeps its place and shows a quiet crossed bell (`Glyph(.bellOff, size: 12)`, secondary, `.fixedSize` so a long name truncates before it) right after its name, with the tooltip `hostMutedHelp` and the VoiceOver label `hostMuted` ("notifications off"); it adds nothing to the line, so the height is the same (`HostHeaderTests` checks it muted too), and the attention dot below never shows for a muted host. A folded host that answers and has a session waiting for the person (`HostSection.attention`) shows a small orange dot (8 pt, no number) at the right, which hides while the pointer is on the row because the actions take its place; VoiceOver hears it as the row's value ("needs you"). The pill of a remote host's rows in the other orders is `HostPill`; a search or a filter ignores the fold. The same mute is a switch row, "Notify me about this host" (`SettingsTabRow` with a `.switch` toggle, the last row of Host details), in the host's sheet of Settings › Remote Hosts; that sheet applies nothing before Save, so the switch is kept with it.
  Change Icon & Color… is `ProjectIconPopover` as the terminal list uses it (`HostIconPicker`): a first cell with no color (a dashed circle) and the 15 named colors of `HostColor` (13 of them an account's names with the same raw values, `AccountColor` itself is not extended; a fixed set, no free picking: with the no-color cell, 16 cells, two full rows of eight; the popover is generic over the color type, `IconPickerColor`, and a project's and a terminal's stay `ProjectColor`'s eight), and for the icon an Auto cell (the Carrier mark) and the built-in `HostIcon` set only (`marks:`, no upload: `allowsImage: false`): 24 cells, Auto and 23 marks, three full rows of the popover's eight columns. Settings › Remote Hosts lists the same `HostIcon.allCases`, in the same order, so both follow each other; a case's raw value is stored in `servers.json` and never renamed, and an icon this version does not know reads as the Carrier mark. The color is a preference of this app by host id (`sidebar.hostColors`, This Mac's included), not part of the server or of `servers.json`; the icon of a remote host is `ServerRecord.icon` (`ServerRegistry.setIcon`), the one Settings › Remote Hosts edits, so both follow each other. This Mac keeps the Carrier mark, offers its color alone and says so. Settings › Sidebar › Host color (`sidebar.hostStyle`, its own and not the Terminal's group style) chooses Header only (default) or Whole host: the host's color as one box (the color at 0.10) around the header and everything under it, as the Terminal's Whole group does, drawn by `HostBox`: the sessions list is one flat list (rows keep their identity), so the box is not a container but the slice each line draws behind itself, the lines carrying the gap under them (`SidebarMetrics.rowGap`) since a line is clipped to its own frame by the list's transitions. A host with no color has no box.
  Sort and filter are one native menu for the sidebar and the Sessions home (`sessionViewMenu`, with `SessionFilterChips` for what is on): Sort by with a check, then Show, Agent and, with two or more hosts, Host as submenus of ticks with counts.
  Its icons are the app's own set, tinted and marked as templates, and not SF Symbols, and its counts are grey words after the title, not the system's badge.
  The chips are `Badge(style: .subtle)` and a `ClearButton` after them clears them all; the sidebar's button says something is on with the accent and a dot.
  A face that is already a button (`IconButton`, `ToolbarPillButton`) opens a menu through `NativeMenuAnchor`.

## A value that is not valid

Orange, not red, and nothing moves. This is the default of every row and field: pass the message once, `SettingsTabRow(…, problem: "what is wrong")`, and the row puts it in the place of its detail line, in orange with a warning mark (the title keeps its colour), while every `settingsField` and `NumberField` inside it draws an orange ring, the same size as without it (the row tells them through `\.settingsInvalid`). A new field needs nothing for it; do not pass a flag to the field, and do not colour a whole row red. A message that has no row of its own (a refused save, a page that could not load) is a `ProblemLine`, never a bare orange `Label` or `Text`: only `ProblemLine` is read aloud. Under a field of a sheet that is not a `SettingsTabRow` (Usage's price sheet) it is `ProblemLine(text:size: 11)`. A page that failed to load shows the problem alone, not its empty state too: "No accounts to show" under an error reads as if there were none. A refused save that belongs to one row (the Engine page's GitHub identity) is that row's `problem`, next to the control that was changed, and the code that saved posts an `AccessibilityNotification.Announcement` with it, since a row's problem is not read aloud by itself.
A row that means nothing yet (Behavior's Lead rounds while the file has no lead reviewer) is dimmed to 0.4 with its control disabled, and the row under it says why and holds a small Secondary button to the place that fixes it, a `SettingsTabRow` with no `id`; it is never hidden, so the search still finds it.

## What the engine answers to a save

A page that writes `engine.json` or `providers.json` does not wait for Carrier: it asks the sessions service to write, which works with the engine stopped (Watching, Behavior and Roles today), and the host asks the engine to reload and answers what it did; the page keeps that answer (`ReloadStatus.record`, in `CarrierCore/Settings/Engine/EngineReload.swift`) and shows it when it comes; an answer older than the last save is dropped.
A Carrier that is stopped is a fact and not a problem: the host answers `notRunning`, and `ReloadNote` (and the Behavior header, and the note of Providers) says in plain secondary text "Saved. Carrier is stopped, so it uses the change when it starts.", in the same place as the answers below, so a page is the same with the engine stopped or running.
A refusal or a missing answer is a problem and is orange: `ProblemLine` (`CarrierUI/Feedback/ProblemLine.swift`) is the line with the warning mark that VoiceOver reads when it appears, and `ReloadNote` (`Carrier/Features/Settings/ReloadNote.swift`; the page passes it the engine's words) is the page's line for the last answer, with "Ask Carrier again" to ask without saving (the Behavior header offers it too).
A running Carrier that is too old to reload is not told at all: it reads the file when it starts, and the next one applies it live.
What only means something with a live engine says that Carrier is stopped, in the place where it says the other thing (`settingsNote` for a repo's note and the Status card, `skillsFooter` for the footer of a role's Skills), and neither disappears nor pretends.
A page that is a header note (`SettingsHeaderNoteKey`) wraps it under the title when it does not fit beside it (`ViewThatFits`).
The last answer lives in `ReloadStatus.shared`, not in the page's `@State`, so it is still there when the person comes back to the page, and it goes when Carrier starts or stops.

## Meters and charts

- **A quota is a `QuotaBar`** (`CarrierUI/Meters/QuotaBar.swift`), with `QuotaPercent` (`CarrierUI/Meters/QuotaPercent.swift`: its number, bold, orange from 90 %) and `QuotaMeter` (`Carrier/Features/Usage/QuotaMeter.swift`, only the Usage page draws it: name, percent and bar, for a row's header): an 8 pt capsule track, `primary` at 12 % with a 1 pt edge; the use that stays is solid, the use the next reset gives back is `Hatch`ed after it (diagonal 1.5 pt lines every 4 pt over the tint at 30 %). The tint is the theme's accent, orange from 90 %. Its numbers (the shares, the percent, the reset) come from `MeterShape` in `CarrierCore`, and the bar is hidden from VoiceOver: the percent beside it is the text.
- A chart (Swift Charts) sits in a `SettingsTabCard` under a `.sectionLabel()` title, one colour a provider, the legend at the bottom. Hovering a day shows **the chart tooltip** (`Tooltip` in `UsageDailyChart.swift`): 170 pt wide, 8 pt padding, `.regularMaterial` rounded 8 with a 1 pt `primary` at 12 % border, a line per provider with its colour dot, and a `SettingsDivider` before the total; a click keeps it, a second click lets go. The words of the tooltip are a pure function (`usageTooltip`). Every mark has its own `accessibilityLabel` (day and provider) and `accessibilityValue`, so the numbers never depend on the pointer.
- Keep a chart's expressions small and typed (a mark in its own `@ChartContentBuilder` function, `PlottableValue` written out): CI's compiler times out on a big one.
- Usage's provider rows only open and close their drawer (the whole row is the button, its chevron a round 24 pt slot); the filter by provider is a `ChoicePopUp` in the filters row, with the search at its right. A table's total is a `UsageFooter`: a band of its own (`primary` at 7 %) that reaches 8 pt past the rows' text, so it reads as a sum.

## Text

- Titles `fontWeight(.medium)`, details `.scaledFont(11)` in `secondary`, a path or a command `.scaledFont(11, design: .monospaced)`. Use `.scaledFont` (`ScaledFont.swift`), not a fixed size, so the person's text size applies: it reads the size from the environment, which the window's root sets. The system's styles (`.caption`, `.callout`, `.body`, `.title3`) do not follow it: use `.scaledFont(11)` for a detail, `.scaledFont(12)`, `.scaledFont(13)` and `.scaledFont(15)` for the others (`.scaledFont(10)` is for an uppercase label or a pill). A font that has to be a value (an attributed string's run) is `@Environment(\.textScale)`'s `font(_:weight:design:)`, and a sidebar level is `.sidebarFont(_:)` (`SidebarMetrics.Level`).
- Do not put copy-on-hover (`copyOnHover`) on text that says nothing to copy ("Not checked yet", "Checking…"); keep it on a path, a reason and a fix.
- Texts are English, short, and say what the control does, not how it works.

## The dictation widget

The widget of the global dictation (`DictationWidget.swift`) is a floating panel, not a view of the window; [dictation](macos/dictation.md#the-widget-style-and-position) says what it shows.

- **The panel takes the pointer so it can be dragged**: a drag that begins on the box moves it (`WidgetPanel.sendEvent`, from 3 points on so a click does not nudge it), except in the state that holds a copied text, where the text is the person's to select and only the box's margins drag it (the system's `isMovableByWindowBackground`). Where it is let go is kept as a `DictationWidgetSpot` (the centre across the display, the nearer edge and the gap from it, so a box that grows opens away from its edge).
- **A box has one height per style** (2, 3 and 4 lines at 340, 420 and 540 pt, text at 12, 14 and 17 pt through `.scaledFont`), so it never jumps while the text grows: the text scrolls inside it. The Pill is a 76 by 38 capsule with an icon and no text.
- **It wears `WidgetSurface`** (`.glassSurface` with no tint of its own, and the theme's colour as a fill laid over the glass while Glass is on: the panel is never the key window and the system draws the glass of such a window with no tint) and is drawn once by `WidgetBox` and `PillIcon`, which the Preview in Settings and the theme picker's swatches use too. The themes are `DictationWidgetTheme`: Default is the accent at 12 % in light and the accent mixed 60 % into black at 55 % in dark, so the text reads over a white window; Black, Dark glass and Theme glow force their text's dark appearance (`DictationWidgetTheme.appearance`: the panel's hosting view takes it, the Preview and the swatches set the colour scheme), so the text reads over their own colour whatever the app's is; Clear glass is the system's glass with no tint at all and its text follows the system's appearance. Glow is the listening line's own colours (`DictationIndicator.accentColors(_ color: Color)`: the accent and two neighbouring hues) as a gradient from the left edge to the right one (never from the centre: a wide box would show a wedge), at 60 % over dark glass, with a 1 pt light edge and an accent shadow that fits in the panel's `glow` margin. These are first numbers, to be checked by hand over a white and a dark window in light and dark appearance and then written here as the ones that hold.
- **The listening line is `DictationIndicator`, reused with the look's `radius`**, only while it listens; the panel is `DictationWidget.glow` points larger than the box on every side so the line is not cut. A box fades its first line once the text is longer than its lines (`dictationTextFit`).
- **What it draws is `dictationWidgetLook`**, never a check on the state in the view. A state that needs text or a button opens the Pill as the Small box.
- **A reason sits over the text, not inside what scrolls** (`WidgetBox(notices:)`): a text that was only copied has three more lines than its style for it, and its scroll bar shows.
- **Its buttons are `.secondary` with a `Label`** and keep only their symbols (`ViewThatFits`) when the box is too narrow for the words.
- **A failure has no clock and no finish key**, only "Esc to dismiss".
- **The panel is key only while it holds a copied text and its buttons** (`WidgetPanel.keyable`); in every other state it never takes the keyboard from the app in front.
- **The Preview shrinks to the width it is given** (`scaleEffect`), so Large never overflows a card.

## Mistakes seen

- A page drawn over another left the keyboard in the hidden page's message box: `opacity`, `disabled` and `accessibilityHidden` do not reach an AppKit view. Cover a page with `covered(by:)` (`EpicView.swift`), which the text view of the box reads (`isCovered`).
- A view that declares an `@AppStorage` and never reads it in `body` is not redrawn when the value changes: the radio stayed where it was until the page was opened again.
  When the rows read the preference some other way, read the wrapper in `body` too.
- A `Spacer` inside a view that sits in `safeAreaBar` (the page header) takes all the height the bar offers: the header filled the window. Size such a view by what it holds.
- `frame` before `padding` and `background` lets a `TextEditor` spill over the row above it. Size last.
- A page-wide `.buttonStyle(…)` reaches inside menus and forms; a control that must differ sets its own style.
- A switch is the size a native `Form` gives it (what `.controlSize(.mini)` draws, 36 pt wide) on every settings page. The pages that are not a `Form` (Projects, Watching) draw it at 54 pt unless the switch says `.controlSize(.mini)`.
- The system's switches and sliders take the `tint` of the window (`.themed()`); a view draws the accent with `.tint` as a shape style (`.fill(.tint)`, `.foregroundStyle(.tint.opacity(0.2))`), and with `@Environment(\.pieceTheme)`'s `accent` where it needs a `Color` (a ternary between colors, `mix`, an AppKit bridge); `.themed()` reads the theme while the view draws, so it must stay a modifier and not read it once when it is applied: the Settings window is built once and a color picked later has to reach it.
- A `contentShape` row with a gesture and a button inside is fine; two gestures on the same view are not.
- A row that opens on `.onTapGesture` alone is invisible to the keyboard and to Full Keyboard Access: make it a `Button` (`.buttonStyle(.plain)`).
- The window's size does not matter to a build that only compiles. **Open the app and look** at the state with a long value, a missing value, an error and the empty state.
- A bare `TimelineView(.animation)` or `.periodic` keeps drawing with the window minimized. In the window use `MovingTimeline` for a motion SwiftUI must compute each frame (30 frames a second at most), a Core Animation layer (`LoopHostView`) for one that only repeats, and `TickingTimeline` for a clock: both stop while nobody can see the window (`Viewing`). The Settings window has a `Viewing` of its own; the dictation widget and the previews outside the window have none and keep a plain timeline.
- A SwiftUI `repeatForever` draws its window at the display's rate, goes on while that window is covered or closed, and may go on after its value is set back. Use a `LoopHostView`, or take the view that has it out of the tree (`GlyphLoop`).
- A window that is kept when it closes goes on running its content's tasks and animations. Taking the content out loses what the person typed and did not save, so tell it instead: `SettingsWindowController` gives its pages a `Viewing` of their own, and a task that repeats takes it as its id (`ServerTabView`).
  What a page draws from something that changes by itself (the sessions, what each host says) goes through a `LastSeen`, which does not read it while nobody can see the window (`SettingsRoot`, the list of `ProjectsTabView`, `NetworkMapView`); the screen of one project still reads its host live, which seldom changes.
- A plain `TextField` with no box of its own, in a line of words (the Add tag chip), draws its text a point lower at rest than while it is edited, so the words jump on focus. Draw the words at rest with a `Text` and let the field draw only while focused (`ProjectAddTagChip`).

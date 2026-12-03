# Layout

Where everything in a pane goes, and which setting moves it.
Settings are written as their path in `TerminalConfiguration`; see [configuration](configuration.md) for types, defaults and ranges.

## Two styles

`configuration.style` decides how a pane works:

- **`carrier`** (default), as in Warp: the native editor pinned at the bottom with the context chips, each command a block with its own header, blocks growing upward, and the shell's own prompt set aside.
- **`classic`**: a common terminal. The shell's prompt (your theme) and its line editor are in the grid; blocks keep their room, dividers, bar and hover, but have no header.

Both can be switched live: the grid changes at once, the shell's prompt at the next prompt.

## A block, in the carrier style

```
──────────────────────────────────────────────────────────────── ← divider on the block's top edge, the first block's too
                         blocks.spacing
┃ v26.12.0 ~/DG-Projects/x git:(release/2.12.1) ± 0 4:28 pm (0.054s)   [⧉ ↻ ⋯]  ← header line: context when it ran, duration
┃ which pnpm                                                    ← the command, in bold
┃ /opt/homebrew/bin/pnpm                                        ← its output, the grid's rows
                         blocks.spacing
──────────────────────────────────────────────────────────────── ← the next block's top edge
 ↑ appearance.horizontalPadding: the status bar (blocks.statusBarWidth) lives in it, blocks.statusBarGap off the text
```

- **The header band stands in for the shell's prompt**: the rows where zsh echoed the command are not drawn, and neither are the rows of empty prompts (an Enter with no command), so only blocks show, as in Warp.
- **The header line** is the context the command started in, in the order of `input.chips` (the same list as the chips over the command line), then the duration (`blocks.showDuration`).
  It is the terminal's font `blocks.headerFontStep` points smaller, at `blocks.headerOpacity`, and `blocks.headerGap` above the command.
- **The command** is the text the shell reported, one line per line, in the bold face of the terminal's font.
- **`blocks.spacing`** is the room inside the block, above the header and below the output (`0` is Warp's compact mode).
  Blocks touch: one block's bottom edge is the next one's top edge.
- **The divider** is drawn on every block's top edge (`blocks.showDividers`, `blocks.dividerOpacity`, `blocks.dividerThickness`), over the hover too, so the hovered block keeps its line above.
- **A failed block** gets a faint background in the `failed` colour (`blocks.tintFailures`, at `blocks.failureTintOpacity`), as in Warp.
- **The status bar** spans the block's content, between its two paddings, in `blocks.colors` or the theme's green, red and yellow.
  It stops `blocks.statusBarInset` short of the content's edges.
  `blocks.statusBars` turns it on or off for each way a block can be: off for the ones that went well by default, so it only shows on failures and on what is running.
- **A block whose top scrolled away** continues from the pane's top edge, without header or padding.
- **A running block shows as running only after `blocks.runningRevealDelay`** (250 ms by default): its bar, its empty cursor row and the input panel's running state.
  Before that it is drawn as a finished block that printed nothing, so a quick `cd` or `ls` never flickers through a running state.

In the classic style a block is: top edge, `spacing`, its rows (the prompt row included), `spacing`, bottom edge.

## The pane, in the carrier style

```
┌─────────────────────────────────── pane ───────────────────────────────────┐
│                     (empty space, when there are few blocks)               │
│ ─────────────────────────────────────────────────────────────────────────  │
│ block                                                                       │
│ ─────────────────────────────────────────────────────────────────────────  │
│ block (the newest ends on the grid's bottom edge)                           │
│                         appearance.verticalPadding                          │
├────────────────────────── input panel (the host's) ────────────────────────┤
│  [⬡ v26.12.0] [▭ ~/x] [⑂ main] [± 0] [4:28 pm]      ← ContextChipsView     │
│  ▌                                                   ← CommandEditor       │
└─────────────────────────────────────────────────────────────────────────────┘
```

- **The newest row** (with its block's bottom padding) sits on the grid's bottom edge and older blocks stack above it.
  When they do not fit, the oldest go under the top edge; they are a scroll away.
- **The live prompt** (where the shell waits) is not drawn while a `CommandEditor` is on screen; the editor stands in for it.
- **While a command runs**, the anchor is the lowest of the cursor and the last row with anything on it, so a program that redraws a few lines in place does not push its output off.
- **A full-screen program** (vim, less) gets the whole pane: no input panel, no blocks.
- **The grid** is what is left inside `appearance.horizontalPadding` and `verticalPadding`, split into cells of the font's size; rows that are not drawn still exist, they only take no height.

## The pinned command

```
┌──────────────────────────────── pane ────────────────────────────────┐
│ v26.12.0 ~/x git:(main) ± 0 4:28 pm                              ⌃   │ ← the block's header and command, pinned
│ seq 1 1000                                                           │
│ ──────────────────────────────────────────────────────────────────── │
│ 812                                                                  │ ← its output, scrolling under it
│ 813                                                                  │
```

- **When**: `blocks.pinCommand` is on, no full-screen program owns the pane, and the block at the top of the pane has its header out of sight while enough of it is still on screen.
- **What**: an opaque bar across the top with the block's header line (carrier style) and the first line of its command, in bold; its status bar and failure tint as the block has them; a divider under it (`blocks.dividerThickness`).
  The bar keeps `blocks.pinnedInset` above and below its text.
- **A click on it** scrolls back so the block's first row is the top one (`engine.scroll(toTopOf:)`); its header then shows in place and the pin goes away.
- **Its controls are the package's**, the same as on a hovered block's header (the [block bar](#the-block-bar)), but always shown: `onPinnedBlock` also gives the block and where they go (`BlockFrame.header`, its first line), and the block's own hover reports nothing while it is pinned, so the controls never show twice.
  The bar adds one that folds it into a small tab on the right (`blocks.foldedTabWidth`, `foldedTabHeight`, `foldedTabCornerRadius`, `foldedTabBorderWidth`, and the chevron's `chevronWidth`), for this pane only (`session.isPinnedCommandFolded`, not saved, as Warp's "toggle in active pane"); a click on the tab unfolds it.
- **The block under the pointer** has no hover while the pointer is on the bar.
- **Scrolled into the history**, rows are read top-down instead of hanging from the bottom edge, so a block brought to the top shows its header.
  Back at the newest row, the carrier style hangs from the bottom again.

## The hover

- **It covers the block between its top and bottom edges**, the pane's full width: header, command, output and both paddings, as in Warp.
  It does not reach past the block, so the first block's hover stops at its divider.
- **`blocks.hover.margin`** insets it; above `0` it is a card with `blocks.hover.cornerRadius` corners.
- **Its fill** is the foreground mixed `blocks.hover.tint` into the background (or `blocks.hover.color`), and its border (`blocks.hover.border`) is that fill darkened by `blocks.hover.borderDarkening`.
- **Which block is under the pointer**: the one whose edges hold it; blocks touch, so moving down never falls through "no block".
- The host receives the same rectangle (`BlockFrame.rect`), the header line (`BlockFrame.header`; the first row in the classic style) and the colour under the controls (`BlockFrame.surface`), which `TerminalPane` uses for its own bar.
  Everything comes from one computation, `RowLayout`, through `PaneLayout`, which the view and `renderPNG` share.

## The block bar

`TerminalPane` draws it over the header line of the block under the pointer and of the pinned command (`blocks.showBar`, the `carrier` style only).
With `blocks.showBar` off the block under the pointer has no bar, and the pinned command's bar is its fold button alone, so a pinned command can still be folded.

- **Place**: its leading edge is the header's, its trailing end the header's less what `reservedCorner` takes where it meets the host's controls.
  It is as tall as its buttons (24 pt) or the header line if that is taller, centred on the line, and never above the top of what shows of the block.
- **Width**: the header's less the inset.
  When that is under the buttons (24 pt each: Copy Output and Run Again if offered, More, the fold on the pinned command) plus the 16 pt fade, there is no bar.
- **Fade**: the pane's background fades in over the first part, hiding a long header under the buttons softly; over a translucent pane it has no colour.
- **Colours**: the pane's text colour for the glyphs and for the fill under a hovered or pressed button (0.1, 0.2).
  The glyphs at rest take the least share of the text colour (`RGB.inkShare`, in hundredths) that is 3:1 against the surface under the bar (`BlockFrame.surface`), never under 0.6: a pane whose text is already 3:1 at 0.6 keeps 0.6, and a low-contrast theme gets more, up to full ink.
  Under the pointer they take 0.95 or the rest ink if that is higher, and disabled ones 0.3 (a disabled control has no contrast to meet).
- **Stays while hovered**: the block reports the pointer gone once the bar is under it, so the pane keeps the last block shown while the pointer is on the bar, and forgets it when the bar goes, the style changes or the session does.
- **Run Again** is enabled only at a prompt and for a block the shell reported.
- **Stop** (`StopButton`) is the command line's: Ctrl+C while the last block has not finished and `session.showsRunning`.

## What a preview draws

`TerminalPreview` (see [api](api.md#terminalpreview-swiftui)) draws nine scenes from a configuration, with the grid through `PaneLayout` and `GridRenderer` and the rest through the views above, over a fake transcript.
`TerminalPreviewLayout` says what is on screen for a scene and a simulation: which blocks and rows, the chips, the lines of the editor, which list rows fit the scene's fixed height, what a hover shows and the find bar's width at a given pane width.
The find bar is `FindBarRow` drawn with a plain field; its width is `find.barWidths(paneWidth:)`: the field takes what the pane leaves after the margins, the padding, the count, the buttons (`FixedStyle.findControlsWidth`, 104, an estimate of the system's small controls) and the gaps, between `fieldMinWidth` and `fieldMaxWidth`; a pane too narrow for the least field is `overflows`.
A preview given a `size` is the same content scaled to fit it (a host's pinned preview in a window narrower than the scene).

## Every fixed value

The audit: each fixed visual value of the package (`Configuration/FixedStyle.swift`, `Rendering/GridRenderer.swift` and every file under `Views/`), and what became of it.
A value that changes how a pane looks is a setting; what stays has its reason.
Ranges are in [configuration](configuration.md); each default is the value the setting replaced, so a pane looks the same until someone changes one.

### Settings since this audit

| Was fixed | Now |
|---|---|
| Hover's default tint (0.05) and its border's darkening (0.3) | `blocks.hover.tint`, `blocks.hover.borderDarkening` |
| A failed block's tint (0.08) | `blocks.failureTintOpacity` |
| Divider's thickness (1 pt), the pinned bar's too | `blocks.dividerThickness` |
| Status bar's gap off the text (3 pt) and inset from the content (1 pt) | `blocks.statusBarGap`, `blocks.statusBarInset` |
| Header line's font step (2 pt), gap (3 pt) and opacity (0.5) | `blocks.headerFontStep`, `blocks.headerGap`, `blocks.headerOpacity` |
| Delay before a running block shows (0.25 s) | `blocks.runningRevealDelay` |
| Pinned bar's inset (6 pt) | `blocks.pinnedInset` |
| Folded tab's size (30 × 16), corner radius (4), border (1) and chevron stroke (1.5) | `blocks.foldedTabWidth`, `foldedTabHeight`, `foldedTabCornerRadius`, `foldedTabBorderWidth`, `chevronWidth` |
| Search match's tint (0.35) and the text's contrast over a highlight (4.5) | `appearance.searchMatchTint`, `appearance.searchTextContrast` |
| Faint text's opacity (0.5) | `appearance.faintOpacity` |
| Bar and underline cursor's thickness (2 pt), unfocused cursor's stroke (1 pt) | `appearance.cursorThickness`, `appearance.unfocusedCursorStroke` |
| Underline and strikethrough thickness (1 pt each) | `appearance.underlineThickness`, `appearance.strikethroughThickness` |
| The autosuggestion's opacity (0.4), the editor's while a command runs (0.45) | `input.suggestionOpacity`, `input.inactiveOpacity` |
| Visual bell's opacity (0.12), duration (0.15 s) and minimum interval (0.2 s) | `behavior.bellFlashOpacity`, `bellFlashDuration`, `bellMinInterval` |
| "Thicken font" did nothing | `appearance.thickenFont`, drawn by the renderer and the editor (below) |
| The row's height (the font's own line) | `appearance.lineHeight` ([below](#line-height)) |
| Bold text in the default palette (never bright) | `appearance.boldAsBright` |
| The text inside a selection (always its own colour) | `theme.selectionText` |
| Programs always read the mouse (⇧ forces it off) | `behavior.programsUseMouse` |
| The wheel's speed (the system's) | `behavior.scrollSpeed` |
| The library's word rule for a double click | `behavior.wordSeparators` |
| History file read (4 MB), history menu matches (200), completions (200), menu rows (8) | `input.historyFileMaxBytes`, `historyMenuMatches`, `completionLimit`, `menuRows` |

### The literals inside the views, now settings

These were written in SwiftUI or AppKit inside `Views/`; each is a setting of `input` or `find` with its default the literal it replaced, except as noted.

| Was fixed | Now |
|---|---|
| `ContextChipsView`: the chips' gap (6) and their icon-to-text gap (4) | `input.chipGap`, `input.chipIconGap` |
| The chip's font step (2, least size 9) | `input.chipFontStep`; the least size is `Input.leastTextSize`, which stays internal (below) |
| The chip's weight (`.weight(.semibold)`, which SwiftUI ignores for a font made from an `NSFont`: the chips were drawn regular) | `input.chipWeight`, now asked of the font itself; the default is `regular`, the look it always had |
| The chip's padding (6 × 3), fill opacity (0.04), corner radius (4), border opacity (0.12) and the opacity of a chip that says nothing (0.55) | `input.chipPaddingX`, `chipPaddingY`, `chipBackgroundOpacity`, `chipCornerRadius`, `chipBorderOpacity`, `chipDimmedOpacity` |
| `InputMenuView`: a row's height (font + 8), the row gap (4), the corner radius (4), the side padding (8), the icon gap (8) and width (14) | `input.menuRowExtra`, `menuRowGap`, `menuRowCornerRadius`, `menuPaddingX`, `menuIconGap`, `menuIconWidth` |
| The icon's opacity (0.5) and font step (3), the opacity of a row that is not chosen (0.75), of the "no matches" text (0.45) and of the footer (0.4), the footer's font step (3) | `input.menuIconOpacity`, `menuIconFontStep`, `menuTextOpacity`, `menuEmptyOpacity`, `menuFooterOpacity`, `menuFooterFontStep` |
| `FindBar`: the padding (6), corner radius (8), margin (8), gap between controls (6), material (regular), field widths (120–240) and count width (56) | `find.padding`, `cornerRadius`, `margin`, `spacing`, `material`, `fieldMinWidth`, `fieldMaxWidth`, `countMinWidth` |
| `CommandEditor`: the most lines (8) | `input.editorMaxLines`; `maxLines` is now optional and nil reads it |

How these are tested is in `Tests/CarrierTerminalTests/ViewLookTests.swift`: SwiftUI views are measured with a hosting view's fitting size (padding, gaps and widths move it by exactly the change) and drawn with `ImageRenderer`, then read pixel by pixel (opacities, corners, weight), and the pure functions (`ChipBox.font`, `InputMenuView.rowHeight`, `CommandEditor.height`) are asserted directly.

### What stays, and why

| Value | Why |
|---|---|
| `renderHoldTimeout` (1 s), `redrawWait` (0.5 s), `lineEditorWait` (1 s), `lineEditorPoll` (0.02 s), `searchStep` (4 ms), `autoscrollInterval` (0.05 s), `autoscrollMaxRows` (8) | Internal timings and limits of the pipeline, not a look; a wrong one makes the terminal hang or burn the CPU, not look different. |
| `scrollerFadeDelay` (1 s) and the scroller's 0.3 s fade | The system owns the scrollbar: its style and its fade follow System Settings. |
| `clipboardPreviewLength` (300), `clipboardPreviewLines` (6) | How much of what a program wants to copy the question shows: a safety limit, so a program cannot fill the alert. |
| `emptyPromptsKept` (500) | A limit on what is remembered, not on what is drawn or listed. |
| `thickenStroke` (3 % of the font size) | The amount "Thicken font" means: one toggle, one strength, so every pane thickens the same. A strength slider is not asked for. |
| The chevron's shape (4 pt half-width, 2 pt rise, drawn at 0.6), the folded tab's border (never fainter than 0.12), the hover border's hairline (1 pt), the underline's offset (1 pt under the baseline), the strikethrough's height (0.65 of the ascent) | The geometry of a drawn mark or a typographic position, not a size someone chooses; the thickness of each is a setting. |
| The pinned bar's divider and the folded tab's border never fainter than 0.12 (`max(blocks.dividerOpacity, 0.12)`) | A floor, not a look: the bar is opaque over the rows it hides, and its edge must stay visible when someone sets the block divider's opacity to 0 (to hide those). The block divider itself follows `blocks.dividerOpacity` to 0. |
| The header line's least font size (`max(size - blocks.headerFontStep, 8)`) | A floor so a big step on a small font never makes the line unreadable; it only acts when the step would take the font below 8 pt, and the step is a setting. |
| `rowHeight - 0.01` in `RowLayout` hit-testing | Not a size: it keeps a click on a row's lower edge in that row and not the next one (the half-open interval of a point on a boundary). |
| The block bar's buttons (24 pt square, glyph 13 pt, 6 pt corners), its fade (16 pt), the colours above (and the 3:1 its rest ink reaches), and Stop's text (12 pt, 0.75 of the text colour, padding 10, least size 26) | The size of a button every host's bar shares and the strength of a hover; the bar's words, place and whether it shows are the settings and the host's. |
| The least text size of a chip, an icon and the footer (`Input.leastTextSize`, 9) | The least font size a pane can have (`Appearance.fontSizeRange`): a floor so a big step on a small font stays readable, as the header line's. It acts only where the step would go under it; the step is a setting. |
| `CommandEditor`'s fallback font sizes (14, and 13 for the suggestion) | Never drawn: they stand in only for a text view that has no font yet, and `apply` gives it the terminal's font before anything shows. The size anyone sees is `appearance.fontSize`. |
| The find bar's control size (`.small`) and the count's text style (`.caption`) | The system's: they follow the user's settings for the size of controls and text, as every other native bar. |
| The chip's `imageScale(.small)` and the icon's `.medium` weight in the list | The glyph's own proportion to its text, as the system draws a symbol next to a label: the size follows the text size, which is a setting. |
| The list's scroll anchor, the 0 spacing between its rows and the row's `minHeight` (the row height) | Geometry that makes the list read as one column of equal rows; the row height and the room around are the settings. |
| `FixedStyle.findControlsWidth` (104) | The width of the find bar's previous, next and Done controls, which the system sizes: used only to say how wide the bar is at a pane width in the preview's layout. The bar itself draws them at the system's size. |
| The editor's zero insets and the grid's cell size | The cell is the font's advance and height; the editor sits on the same baseline as the grid. |

### Line height

A row is the font's own line (ascent, descent and leading, rounded up) times `appearance.lineHeight`, rounded up to a whole point and never less than the font's.
The room that adds goes half above the text and half below (the half above rounded down), so the text sits in the middle of its row and a row of 1 is drawn as it always was.
Everything is laid out from that one height (`CellMetrics.height`): `RowLayout`, so the blocks, their dividers, the status bars, the hover and the pinned bar; the cursor, the selection and the cell backgrounds, which fill the whole row; the grid's size in rows and the cell size the shell is told; and the pointer's hits (a click is mapped to a row through the same layout).
The underline sits just under the baseline and the strikethrough at the same place of the glyph, both moved with the text.
The native command line takes the same row height as the paragraph's minimum and maximum line height, with its baseline raised by the half that belongs below, so it keeps the rhythm of the rows above it.
The package tests measure the row, the baseline, a click on each row's edges, the cursor and selection heights, a block's length and the editor's line fragment.

### How "Thicken font" is drawn

The renderer draws each run of text as before, then once more with its outline stroked in the same colour, `FixedStyle.thickenStroke` per cent of the font size wide (a fifth of a point on each side at 14 pt).
A second pass over the normal fill, not one fill-and-stroke pass, leaves the text exactly as it was under the stroke: the system's glyph rendering is heavier than a drawn path, so a single pass could come out thinner than the plain text.
It applies to every face (bold too), to the faint and the header text, and to the native editor, whose text takes a negative `strokeWidth` (fill and stroke) in the same size.
The package test draws a sample with and without it and measures the ink: more by at least a tenth and under double, and the box around the text grows by under a point on each side (two pixels at scale 2), so it thickens without blurring.

Making another value configurable is a field in its group in `TerminalConfiguration`, its range, a line in `validated()` and the use here replaced; it leaves this audit.

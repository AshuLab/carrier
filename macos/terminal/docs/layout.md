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
 ↑ appearance.horizontalPadding: the status bar (blocks.statusBarWidth) lives in it, FixedStyle.statusBarGap off the text
```

- **The header band stands in for the shell's prompt**: the rows where zsh echoed the command are not drawn, and neither are the rows of empty prompts (an Enter with no command), so only blocks show, as in Warp.
- **The header line** is the context the command started in, in the order of `input.chips` (the same list as the chips over the command line), then the duration (`blocks.showDuration`).
  It is the terminal's font `FixedStyle.headerFontStep` points smaller, at `FixedStyle.headerOpacity`.
- **The command** is the text the shell reported, one line per line, in the bold face of the terminal's font.
- **`blocks.spacing`** is the room inside the block, above the header and below the output (`0` is Warp's compact mode).
  Blocks touch: one block's bottom edge is the next one's top edge.
- **The divider** is drawn on every block's top edge (`blocks.showDividers`, `blocks.dividerOpacity`), over the hover too, so the hovered block keeps its line above.
- **A failed block** gets a faint background in the `failed` colour (`blocks.tintFailures`), as in Warp.
- **The status bar** spans the block's content, between its two paddings, in `blocks.colors` or the theme's green, red and yellow.
  `blocks.statusBars` turns it on or off for each way a block can be: off for the ones that went well by default, so it only shows on failures and on what is running.
- **A block whose top scrolled away** continues from the pane's top edge, without header or padding.
- **A running block shows as running only after `FixedStyle.runningRevealDelay`** (250 ms): its bar, its empty cursor row and the input panel's running state.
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
- **What**: an opaque bar across the top with the block's header line (carrier style) and the first line of its command, in bold; its status bar and failure tint as the block has them; a divider under it.
- **A click on it** scrolls back so the block's first row is the top one (`engine.scroll(toTopOf:)`); its header then shows in place and the pin goes away.
- **Its controls are the host's**, the same as on a hovered block's header, but always shown: `onPinnedBlock` gives the block and where they go (`BlockFrame.header`, its first line), and the block's own hover reports nothing while it is pinned, so the controls never show twice.
  The host adds one that folds it into a small tab on the right, for this pane only (`session.isPinnedCommandFolded`, not saved, as Warp's "toggle in active pane"); a click on the tab unfolds it.
- **The block under the pointer** has no hover while the pointer is on the bar.
- **Scrolled into the history**, rows are read top-down instead of hanging from the bottom edge, so a block brought to the top shows its header.
  Back at the newest row, the carrier style hangs from the bottom again.

## The hover

- **It covers the block between its top and bottom edges**, the pane's full width: header, command, output and both paddings, as in Warp.
  It does not reach past the block, so the first block's hover stops at its divider.
- **`blocks.hover.margin`** insets it; above `0` it is a card with `blocks.hover.cornerRadius` corners.
- **Which block is under the pointer**: the one whose edges hold it; blocks touch, so moving down never falls through "no block".
- The host receives the same rectangle (`BlockFrame.rect`), the header line (`BlockFrame.header`; the first row in the classic style) to place its own controls, and the colour under them (`BlockFrame.surface`).
  Everything comes from one computation, `RowLayout`, through `PaneLayout`, which the view and `renderPNG` share.

## Fixed values

These are not settings; they live in `Sources/CarrierTerminal/Configuration/FixedStyle.swift`:

| Value | | What it is |
|---|---|---|
| `hoverTint` | 0.05 | The default hover: the foreground mixed this much into the background. |
| `hoverBorderDarkening` | 0.3 | The hover's border, this much darker than its fill. |
| `statusBarGap` | 3 pt | Between the status bar and the first column. |
| `faintOpacity` | 0.5 | Faint text (SGR 2). |
| `cursorThickness` | 2 pt | The bar and underline cursors. |
| `inactiveEditorOpacity` | 0.45 | The native editor while a command runs. |
| `headerFontStep` | 2 pt | The header line's font, under the terminal's size. |
| `headerGap` | 3 pt | Between the header line and the command. |
| `headerOpacity` | 0.5 | The header line's text. |
| `failureTintOpacity` | 0.08 | A failed block's background. |
| `historyFileMaxBytes` | 4 MB | The most of the shell's history file read: its tail. |
| `historyMenuMatches` | 200 | Ctrl+R's list: the most matches listed. |
| `completionLimit` | 200 | Tab's list: the most completions listed. |
| `menuRows` | 8 | Either list's rows before it scrolls. |
| `suggestionOpacity` | 0.4 | The autosuggestion after the cursor. |
| `emptyPromptsKept` | 500 | Empty prompts remembered, so their rows stay hidden. |
| `runningRevealDelay` | 0.25 s | How long a command runs before it shows as running. |
| `pinnedInset` | 6 pt | The pinned command bar's room above and below its text. |
| `pinnedFoldedTab` | 30 × 16 pt | The folded tab. |
| `searchMatchTint` | 0.35 | A search match's default: the palette's yellow mixed this much into the background. |
| `searchTextContrast` | 4.5 | The least contrast text keeps over a search highlight. |
| `bellFlashOpacity` | 0.12 | The visual bell: the foreground this strong over the pane. |
| `bellFlashDuration` | 0.15 s | How long the visual bell fades. |
| `bellMinInterval` | 0.2 s | Bells closer than this are one. |
| `scrollerFadeDelay` | 1 s | The overlay scrollbar fades this long after the view stops. |
| `autoscrollInterval`, `autoscrollMaxRows` | 0.05 s, 8 | Dragging a selection past the edge: a scroll this often, up to this many rows. |

Making one configurable is moving it into its group in `TerminalConfiguration` and replacing its use in `FixedStyle`.

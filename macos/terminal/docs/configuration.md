# Configuration

Everything a host can set lives in one value, `TerminalConfiguration`.
Create a pane with it, change it to apply it live, encode it to save it:

```swift
var configuration = TerminalConfiguration()
configuration.appearance.fontName = "FiraCode Nerd Font Mono"
configuration.blocks.spacing = 0
configuration.shell.integrationDirectory = support.appendingPathComponent("shell").path

let session = try TerminalSession(configuration: configuration)

configuration.appearance.fontSize = 16
session.configuration = configuration          // applied at once, to this pane
```

A host with many panes keeps one value and assigns it to each session, as the lab does.
Where things land on screen, and which setting moves them, is in [layout](layout.md).

## Rules

- **Live**: assigning `session.configuration` applies every group at once, except `shell`.
- **`shell` is fixed when the session is created**: it is what runs.
  A value assigned later keeps the session's own `shell` (read it back as `session.shell`), so one shared value can carry any.
- **Validated**: the session clamps every number to its range and completes a theme whose palette is not 16 colours long, whatever the value came from.
  The ranges are public, so a settings screen can use the same ones: `Appearance.fontSizeRange`, `opacityRange`, `minimumContrastRange`, `paddingRange`, `cursorBlinkIntervalRange`, `faintOpacityRange`, `cursorThicknessRange`, `unfocusedCursorStrokeRange`, `decorationThicknessRange` (underline and strikethrough), `searchMatchTintRange`, `searchTextContrastRange`, `lineHeightRange`; `Blocks.spacingRange`, `statusBarWidthRange`, `opacityRange`, and one `<name>Range` for each of the other numbers below (`dividerThicknessRange`, `foldedTabWidthRange`…); `BlockHover.marginRange`, `cornerRadiusRange`, `tintRange`, `borderDarkeningRange`; `Input.historySizeRange`, `opacityRange` (the two opacities), `historyMenuMatchesRange`, `completionLimitRange`, `menuRowsRange`, `historyFileMaxBytesRange`, `editorMaxLinesRange`, one `chip…Range` for each chip number, `menuOpacityRange` (the four opacities of the list) and one `menu…Range` for each of its other numbers; `Find.paddingRange`, `cornerRadiusRange`, `marginRange`, `spacingRange`, `fieldMinWidthRange`, `fieldMaxWidthRange`, `countMinWidthRange`; `Behavior.scrollbackRange`, `scrollSpeedRange`, `wordSeparatorsMaxCount`, `bellFlashOpacityRange`, `bellFlashDurationRange`, `bellMinIntervalRange` (all under `TerminalConfiguration`).
  A number that is not finite (NaN, infinity) becomes the range's lower bound.
- **Tolerant, key by key**: decoding never fails on one key.
  A key that is missing, or that this build cannot read (an enum value it does not know, a colour with a channel missing, a number where a string belongs), keeps its default and is logged.
  Unknown keys are ignored.
  So a file saved by an older or a newer build still reads.
- **JSON**: the shape follows the Swift names, one object per group: `{"appearance": {"fontSize": 16}, "blocks": {"spacing": 0}}`.
  A colour is `{"r": 255, "g": 0, "b": 0}`.

## style

| Key | Type | Default | Values | What it does |
|---|---|---|---|---|
| `style` | `TerminalStyle` | `.carrier` | `carrier`, `classic` | `carrier`, as in Warp: the native editor at the bottom with the context chips, each command a block with a header (its context and duration) and the command in bold, the shell's own prompt set aside inside this terminal (the dotfiles are untouched). `classic`: a common terminal, with the shell's prompt and line editor in the grid. Switchable live; the shell's prompt changes at the next prompt. See [layout](layout.md#two-styles). |

## appearance

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `theme` | `TerminalTheme` | `.dark` | 16-colour palette | Foreground, background, cursor (`nil` the foreground), `cursorText` (the text under a block cursor, `nil` the background), `bold` (bold text in the default colour, `nil` the foreground), selection, `selectionText` (the text inside a selection, `nil` leaves each character its own colour) and ANSI 0–15. `searchMatch` and `searchCurrent` are find's highlights (`nil`: the palette's yellow at `appearance.searchMatchTint` over the background, and its bright yellow); text over them keeps `appearance.searchTextContrast`. `TerminalTheme.searchColors` is the pair resolved (public, so a host can show what a theme that sets neither gives). Colours 16–255 stay the standard cube and greys. In a saved theme, a missing `foreground`, `background`, `selection` or `palette` takes the dark theme's; a missing optional colour is `nil`, its derived default. Presets: `TerminalTheme.dark`, `.light`; a host maps its own themes with `TerminalTheme(foreground:background:cursor:cursorText:bold:selection:selectionText:palette:searchMatch:searchCurrent:)` and `RGB(r, g, b)` or `RGB(hex: 0x1E2128)`. |
| `minimumContrast` | `Double` | `1` | 1–21 | Text is made at least this readable against its background (the WCAG ratio), moved toward black or white only as far as needed. `1` leaves every colour as the program asked. |
| `backgroundOpacity` | `Double` | `1` | 0–1 | The pane's own background. Below 1 the view is not opaque and the host's view behind it shows through, so the host draws what is there (Carrier's glass card); cells a program gave a background stay solid, and the pinned command bar stays opaque. |
| `fallbackFonts` | `[String]` | `["Symbols Nerd Font Mono", "Symbols Nerd Font"]` | | Tried in order for characters the font lacks, before the system's fallback: Nerd Font icons (prompts, status lines) live in the Private Use Area, which no system font draws. Fonts that are not installed are skipped; a host can bundle one (Symbols Nerd Font is under the SIL Open Font License). |
| `fontName` | `String?` | `nil` | | A family ("Fira Code") or a face ("FiraCode-Regular"). `nil`, an unknown name, or a font that cannot size a cell is the system monospaced font. `monospacedFamilies` lists the installed ones; `resolvedFont()` gives the one actually used. |
| `fontSize` | `CGFloat` | `14` | 9–24 | In points. `Appearance.fontSizeStep` (1) is one zoom step for a host's ⌘+ and ⌘−; ⌘0 is back to this default. |
| `ligatures` | `Bool` | `true` | | Off turns off `calt`, `liga` and `dlig`, so `!=` stays two characters. Applies to the grid and the native editor. |
| `cursorShape` | `CursorShape` | `.block` | `block`, `bar`, `underline` | The default shape; a program can change it (DECSCUSR). An unfocused pane draws a hollow block. |
| `cursorBlink` | `Bool` | `true` | | Never blinks with Reduce Motion, nor in an unfocused pane. |
| `cursorBlinkInterval` | `Double` | `0.6` | 0.2–2 | Seconds on, then off. |
| `horizontalPadding` | `CGFloat` | `10` | 0–32 | Between the pane's left and right edges and the grid. The block status bar lives in the left one: below `statusBarWidth + 3` it overlaps the first column. |
| `verticalPadding` | `CGFloat` | `8` | 0–32 | Between the pane's top and bottom edges and the grid. |
| `thickenFont` | `Bool` | `false` | | Every glyph a little heavier: the text drawn again with a thin stroke along its outline (3 % of the font size), in the grid and in the native editor. See [layout](layout.md#how-thicken-font-is-drawn). |
| `faintOpacity` | `Double` | `0.5` | 0.1–1 | Faint text (SGR 2) is drawn at this opacity. |
| `cursorThickness` | `CGFloat` | `2` | 1–6 | The bar and underline cursors, in points. |
| `unfocusedCursorStroke` | `CGFloat` | `1` | 1–4 | The outline of the hollow block an unfocused pane draws, in points. |
| `underlineThickness` | `CGFloat` | `1` | 1–4 | The line under underlined text, in points. |
| `strikethroughThickness` | `CGFloat` | `1` | 1–4 | The line through struck text, in points. |
| `searchMatchTint` | `Double` | `0.35` | 0–1 | How much of the palette's yellow a find match mixes into the background when the theme sets no `searchMatch`. `TerminalConfiguration.searchColors` is the pair this configuration resolves. |
| `searchTextContrast` | `Double` | `4.5` | 1–21 | The least contrast (WCAG ratio) text keeps over a find highlight. |
| `lineHeight` | `Double` | `1` | 1–1.6 | A row's height as a multiple of the font's own line height, rounded up to a whole point (never less than the font's). The extra room is split half above and half below the text, so the text sits in the middle of its row. The cursor, the selection, the blocks, the status bars, the pointer's hits and the command line follow it ([layout](layout.md#line-height)). |
| `boldAsBright` | `Bool` | `false` | | Bold text in one of the palette's first eight colours (ANSI 0–7, however it was asked for: `31` or `38;5;1`) is drawn in the bright one (8–15). A colour a program gave in full RGB, the default colour and colours 16–255 stay as they are. |

## blocks

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `spacing` | `CGFloat` | `8` | 0–24 | Room inside each block, above its header and below its output. `0` packs them (Warp's compact mode). |
| `showDividers` | `Bool` | `true` | | A hairline on each block's top edge, the first block's too. |
| `dividerOpacity` | `Double` | `0.12` | 0–1 | The hairline is the foreground at this opacity. |
| `statusBars.succeeded` | `Bool` | `false` | | The coloured bar at the left edge of a block that ended well (exit 0, or no exit code). Off, as in Warp. |
| `statusBars.failed` | `Bool` | `true` | | The bar on a block that failed (exit code not 0). |
| `statusBars.running` | `Bool` | `true` | | The bar on the block that is running. |
| `statusBarWidth` | `CGFloat` | `3` | 1–6 | In points. |
| `colors` | `BlockColors?` | `nil` | | The bar's `succeeded`, `failed` and `running` colours. `nil` follows the theme's ANSI green, red and yellow. In a saved `colors`, a colour that cannot be read takes the dark theme's. |
| `hover.color` | `RGB?` | `nil` | | The fill of the block under the pointer. `nil` is the foreground at `hover.tint` over the background. Below a full `backgroundOpacity` the hover is see-through as well: the default washes the foreground over what is behind, a custom colour takes the background's opacity (at least 5 %). |
| `hover.border` | `Bool` | `false` | | A hairline around the hovered block, `borderDarkening` darker than its fill. |
| `hover.tint` | `Double` | `0.05` | 0–0.5 | The default fill's strength: the foreground mixed this much into the background (and the least a custom colour keeps over a see-through pane). |
| `hover.borderDarkening` | `Double` | `0.3` | 0–1 | The border is the fill mixed this much toward black. |
| `hover.margin` | `CGFloat` | `0` | 0–16 | Inset from the pane's edges and the neighbouring blocks. `0` runs edge to edge; above it the hover is a card. |
| `hover.cornerRadius` | `CGFloat` | `6` | 0–16 | The card's corners, when `margin` is above 0; never more than half its height. |
| `tintFailures` | `Bool` | `true` | | A failed block gets a faint background in its `failed` colour. |
| `showDuration` | `Bool` | `true` | | The block header (carrier style) ends with the duration, `(0.054s)`. |
| `showBar` | `Bool` | `true` | | The bar on a block's header line while the pointer is on the block (Copy Output, Run Again, More), and the pinned command's bar with its fold. `carrier` style only. Off, the right-click menu still works, and the pinned command keeps its fold button alone, so it can still be folded. See [api](api.md#the-block-controls). |
| `actions` | `Set<BlockAction>` | all four | `copyCommand`, `copyOutput`, `selectOutput`, `runAgain` | What a block offers in the bar and the menu; the order is fixed. The bar draws only Copy Output and Run Again, with More while any is on. Unknown names are skipped. |
| `pinCommand` | `Bool` | `true` | | Pinned command: while a block's output fills the pane and its header scrolled away, the header stays at the top. A click there brings the block's start back; its chevron folds it for this pane (`session.isPinnedCommandFolded`). As Warp's sticky command header. See [layout](layout.md#the-pinned-command). |
| `failureTintOpacity` | `Double` | `0.08` | 0–0.5 | A failed block's background: its `failed` colour at this opacity. |
| `dividerThickness` | `CGFloat` | `1` | 1–4 | The divider's thickness in points; the pinned bar's divider too. |
| `statusBarGap` | `CGFloat` | `3` | 0–12 | Between the status bar and the first column of text, in points. |
| `statusBarInset` | `CGFloat` | `1` | 0–8 | The room the status bar leaves above and below the block's content, in points. |
| `headerFontStep` | `CGFloat` | `2` | 0–6 | The header line's font is this many points under the terminal's size (never under 8). |
| `headerGap` | `CGFloat` | `3` | 0–12 | Between the header line and the command, in points. |
| `headerOpacity` | `Double` | `0.5` | 0.1–1 | The header line's text: the foreground at this opacity. |
| `runningRevealDelay` | `Double` | `0.25` | 0–2 | Seconds a command runs before it shows as running (its bar, its cursor row, the host's Stop button); a quicker one never flickers through it. |
| `pinnedInset` | `CGFloat` | `6` | 0–16 | The pinned command bar: room above and below its text, in points. |
| `foldedTabWidth`, `foldedTabHeight` | `CGFloat` | `30`, `16` | 20–80, 12–40 | The folded pinned command's tab, in points. |
| `foldedTabCornerRadius` | `CGFloat` | `4` | 0–12 | The tab's corners (never more than half its size). |
| `foldedTabBorderWidth` | `CGFloat` | `1` | 0–4 | The tab's border; `0` has none. |
| `chevronWidth` | `CGFloat` | `1.5` | 0.5–4 | The stroke of the tab's chevron. |

`configuration.blockColors`, `hoverColor`, `hoverBorderColor` and `searchColors` give the resolved colours (the last, `TerminalTheme.searchColors(tint:)` with the configuration's `searchMatchTint`; `TerminalTheme.searchColors` is the same with the default tint, additive), for host controls drawn over a block.
Below a full `backgroundOpacity` those controls should not paint a solid surface (the hover and the pinned bar are see-through then).

## input

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `chips` | `[ContextChip]` | `[nodeVersion, directory, gitBranch, gitChanges, time]` | `nodeVersion`, `directory`, `gitBranch`, `gitChanges`, `time` | The context shown above the command line and in each block's header line, in this order; a chip not listed is not shown, and one with nothing to show hides itself. Unknown names are skipped and repeats dropped. See [context](context.md). |
| `historySize` | `Int` | `10000` | `0`–`100000` | Commands the editor remembers for ↑/↓ and Ctrl+R: the shell's history file (`HISTFILE`), then what ran in this session, each once. `0` turns the history off and the file is not read. See [api](api.md#history-and-completion). |
| `autosuggestions` | `Bool` | `true` | | The rest of the newest command starting with what is typed, dimmed after the cursor; → takes it, ⌥→ a word of it. |
| `completions` | `Bool` | `true` | | Tab completes the word at the end of the line: programs, folders and files, git subcommands and branches. See [api](api.md#history-and-completion). |
| `suggestionOpacity` | `Double` | `0.4` | 0.1–1 | The autosuggestion after the cursor: the text's colour at this opacity. |
| `inactiveOpacity` | `Double` | `0.45` | 0.1–1 | The editor while a command runs and the keys go to the program. |
| `historyMenuMatches` | `Int` | `200` | 10–1000 | The most matches Ctrl+R lists, the newest first. |
| `completionLimit` | `Int` | `200` | 10–1000 | The most completions Tab lists. |
| `menuRows` | `Int` | `8` | 3–20 | Rows the list above the editor shows before it scrolls. |
| `showStop` | `Bool` | `true` | | `StopButton` shows while a command runs. See [api](api.md#stopbutton-swiftui). |
| `historyFileMaxBytes` | `Int` | `4_000_000` | 100 KB – 64 MB | The most of the shell's history file that is read (its tail): a long-lived file can be many megabytes. A new value makes the pane read the file again at the next prompt. |
| `editorMaxLines` | `Int` | `8` | 1–20 | The lines the native command line grows to before it scrolls (`CommandEditor(session:maxLines:)` takes this unless the host passes its own). |

The native input needs the shell to report its prompt, which our zsh, bash and fish hooks do (see `shell.integrationDirectory`).
Without them the pane is a classic terminal whatever `style` says.

### The context chips

`ContextChipsView`, and the same box wherever a host draws a chip with `ChipBox`.
Points unless noted; `Input.leastTextSize` (9, the least font size) is the floor of every text size below.

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `chipGap` | `CGFloat` | `6` | 0–16 | Between one chip and the next. |
| `chipIconGap` | `CGFloat` | `4` | 0–12 | Between a chip's icon and its text. |
| `chipFontStep` | `CGFloat` | `2` | 0–6 | The text is this many points under the terminal's font size, never under 9. |
| `chipWeight` | `ChipWeight` | `.regular` | `regular`, `medium`, `semibold`, `bold` | The text's weight, asked of the font itself (the system monospaced font has a face for each, a named family gives its nearest). The view used to say `.weight(.semibold)`, which SwiftUI ignores for a font made from an `NSFont`, so the chips were always regular: that is the default, so nothing changes until someone picks another. |
| `chipPaddingX`, `chipPaddingY` | `CGFloat` | `6`, `3` | 0–16, 0–12 | Around a chip's text and icon. |
| `chipBackgroundOpacity` | `Double` | `0.04` | 0–0.5 | A chip's fill: the foreground at this opacity, so over a see-through pane it stays see-through. |
| `chipCornerRadius` | `CGFloat` | `4` | 0–16 | A chip's corners. |
| `chipBorderOpacity` | `Double` | `0.12` | 0–1 | A chip's hairline border: the foreground at this opacity; `0` has none. |
| `chipDimmedOpacity` | `Double` | `0.55` | 0.1–1 | A chip that says nothing happened (`± 0`) draws its text at this opacity. |

### The history and completions list

`InputMenuView`, from `menuRows` above, in points unless noted.

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `menuRowExtra` | `CGFloat` | `8` | 0–24 | A row is the font's own line (rounded up to a whole point) plus this much. |
| `menuRowGap` | `CGFloat` | `4` | 0–12 | Between the rows and the footer under them. |
| `menuRowCornerRadius` | `CGFloat` | `4` | 0–16 | The chosen row's corners. |
| `menuPaddingX` | `CGFloat` | `8` | 0–24 | Left and right of each row, of the footer and of the "no matches" line. |
| `menuIconGap` | `CGFloat` | `8` | 0–16 | Between a row's icon and its text. |
| `menuIconWidth` | `CGFloat` | `14` | 8–32 | The room an icon takes, so the text of a row with an icon and of one without line up by kind. |
| `menuIconOpacity` | `Double` | `0.5` | 0.1–1 | An icon's opacity. |
| `menuIconFontStep` | `CGFloat` | `3` | 0–6 | An icon is this many points under the terminal's font size, never under 9. |
| `menuTextOpacity` | `Double` | `0.75` | 0.1–1 | A row that is not the chosen one: its text at this opacity (the chosen one is full). |
| `menuEmptyOpacity` | `Double` | `0.45` | 0.1–1 | The "no matching commands" line. |
| `menuFooterOpacity` | `Double` | `0.4` | 0.1–1 | The keys line under the rows. |
| `menuFooterFontStep` | `CGFloat` | `3` | 0–6 | The footer is this many points under the terminal's font size, never under 9. |

## find

The find bar, `FindBar`, in points unless noted.

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `material` | `FindMaterial` | `.regular` | `ultraThin`, `thin`, `regular`, `thick`, `ultraThick`, `bar` | What the bar is drawn on: the system's material of the same name (`bar` is the one for toolbars). From the most see-through to the most solid. |
| `padding` | `CGFloat` | `6` | 0–16 | Inside the bar, around its controls. |
| `cornerRadius` | `CGFloat` | `8` | 0–24 | The bar's corners. |
| `margin` | `CGFloat` | `8` | 0–24 | Between the bar and the pane's edges. |
| `spacing` | `CGFloat` | `6` | 0–16 | Between the bar's controls. |
| `fieldMinWidth`, `fieldMaxWidth` | `CGFloat` | `120`, `240` | 60–240, 120–480 | The search field is as wide as its room allows, between these; the largest is never under the least (`Find.fieldWidths`). |
| `countMinWidth` | `CGFloat` | `56` | 24–120 | The count ("3 of 12") keeps at least this room, so the bar does not jump as it changes. |

## behavior

| Key | Type | Default | Range | What it does |
|---|---|---|---|---|
| `scrollbackBytes` | `Int` | `10_000_000` | 100 KB – 1 GB | How much history the grid keeps. |
| `optionAsAlt` | `OptionAsAlt` | `.off` | `off`, `left`, `right`, `both` | Which Option key sends Alt (an ESC prefix) instead of composing (é, ñ). |
| `copyOnSelect` | `Bool` | `false` | | Selecting text in the grid puts it on the clipboard. |
| `bell` | `BellStyle` | `.sound` | `sound`, `visual`, `both`, `off` | What a program's bell (BEL) does: the system alert sound, a short flash over the pane (still, with Reduce Motion), both, or nothing. Bells closer than `bellMinInterval` are one. `signals.bellAt` is set either way; a host with `TerminalView.onBell` does its own. |
| `bellFlashOpacity` | `Double` | `0.12` | 0.02–0.5 | The visual bell: the foreground this strong over the pane at the start. |
| `bellFlashDuration` | `Double` | `0.15` | 0.05–1 | Seconds the flash takes to fade (a still flash, with Reduce Motion, lasts this long). |
| `bellMinInterval` | `Double` | `0.2` | 0–2 | Bells closer together than this many seconds are one. |
| `programsUseMouse` | `Bool` | `true` | | Whether a program that asks for the mouse (vim with `mouse=a`, tmux, htop) gets it. Off, the mouse always selects and the wheel scrolls the terminal (a full-screen program without the mouse still gets the wheel as ↑/↓, as `less` does); on, ⇧ makes the mouse select, as before. |
| `scrollSpeed` | `Double` | `1` | 0.25–4 | How far the wheel and the trackpad scroll, as a multiple of the system's own amount; it applies wherever the wheel goes (the scrollback, the program's wheel reports, the arrows). What a slow swipe leaves over is carried to the next event. |
| `wordSeparators` | `String` | `` '"│`\|:;,()[]{}<>$ `` | up to 64 scalars | The Unicode scalars (code points) that end a word when a double click selects one: the library's own rule, which is the default. Space and tab always end a word and are not part of the text; a scalar listed twice counts once (a decomposed e and its combining mark are two scalars, so a plain e would end a word); control characters are dropped; an empty text means only blanks end a word. The library does the selecting, with this set. |
| `confirmUnsafePaste` | `Bool` | `true` | | Ask before pasting text with line breaks into a program that did not ask for bracketed paste (each break would run what comes before it). A host can ask its own way with `onConfirmPaste`. |
| `clipboardWrite` | `ClipboardWrite` | `.allow` | `allow`, `ask`, `deny` | A program putting text on the clipboard (OSC 52, as nvim and tmux do, over ssh too). `allow` copies at once in the pane with the keys, and asks for a pane in the background (copying is done in the pane in use); `ask` asks every time, showing what would be copied; `deny` never copies. While a question is open, further requests are dropped. Reading the clipboard is never allowed. |
| `secureKeyboardEntry` | `SecureKeyboardEntry` | `.passwords` | `off`, `passwords`, `always` | When macOS keeps other apps from reading the keys typed in the pane, while it has the keys: `passwords` only while a program reads a password (it turned the echo off but reads whole lines, as `sudo` and `ssh` do). |

## shell

Fixed when the session is created; see the rules above.

| Key | Type | Default | What it does |
|---|---|---|---|
| `path` | `String?` | `nil` | The program, as an absolute path: it is not looked up in `PATH` (`claude` alone does not run; `/opt/homebrew/bin/claude` does). `nil` is `$SHELL`, then `/bin/zsh`. A program that is missing or not executable does not make `start()` throw: the session ends at once with `exitStatus` 127. The hooks are chosen by the file name: exactly `zsh`, `bash` or `fish`. |
| `arguments` | `[String]?` | `nil` | `nil` starts a login shell (argv[0] `-zsh`), as Terminal.app does. Given, argv is the program's name and these. |
| `environment` | `[String: String]` | `[:]` | Added to the app's environment last, so it can override ours: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=CarrierTerminal`, and `LANG=en_US.UTF-8` when the app has no `LANG`. |
| `unsetEnvironment` | `[String]` | `[]` | Taken out of the environment after the terminal set its own (`TERM`, `COLORTERM`, `TERM_PROGRAM`, `LANG`, which it can remove too) and before `environment` is added: names, or a prefix ending in `*` (`CLAUDE_*`), for variables the shell must not inherit (another agent session's, for one). `environment` can still give one back (`CLAUDE_CONFIG_DIR`). |
| `workingDirectory` | `String?` | `nil` | `nil` is `$HOME`. A folder that does not exist starts the shell where the app is. |
| `integrationDirectory` | `String?` | `nil` | Where the shell hooks are written: a few small files in its `zsh/`, `bash/` or `fish/` folder. Used when the shell is zsh, bash or fish and `arguments` is nil (a shell started with arguments, a command pane, gets none). The folder must be writable; its files are written again on every start. `nil` runs the shell without them: no blocks, no native input, a classic terminal. Every startup file of the person's still loads: zsh loads the hooks after their `.zshenv` and before `.zprofile` and `.zshrc` (the hooks set themselves up on the first prompt); bash after its login files; fish before their config (the hooks wrap the prompt on the first one). See [architecture](architecture.md#the-shell-integration). |

## Fixed values

Every value that changes how a pane looks is a setting above.
What is left (internal timings, limits, the scrollbar's fade the system owns, the strength "Thicken font" means) is listed with its reason in [layout](layout.md#every-fixed-value), and nothing is left listed as a later slice: the literals inside the context chips, the history and completions list, the find bar and the command editor are settings (`input` and `find`).

## The preview

`TerminalPreview` draws every look setting in at least one of its scenes, and a changed value changes that scene (`TerminalPreviewSettingsTests`, one test per setting); the settings it never shows are named there with their reason (the behaviour and shell groups, the cursor's blink, the history's sizes, `blocks.runningRevealDelay`, and `style`, which chooses the scene).
A new setting is drawn by a scene or named there, or that test fails.

## Adding a setting

1. A field with its default in its group in `Sources/CarrierTerminal/Configuration/Configuration.swift`.
2. Its key in that group's decoder (the extensions at the end of the file), with `values.lenient(…)`.
3. If it is a number, a public range constant and a line in `validated()`.
4. Where it takes effect: the engine (`TerminalEngine.apply`), the renderer, the view or the session.
5. Its row here, and a test in `Tests/CarrierTerminalTests/ConfigurationTests.swift`.

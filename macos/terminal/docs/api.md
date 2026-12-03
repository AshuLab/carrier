# API

What a host (Carrier, the lab) uses.
How to add the package and the rules a host follows are in [Carrier and the package](carrier-integration.md#adding-the-package).

## TerminalSession

One shell on a pseudo-terminal and the state a host shows about it.
It is `@Observable`: a SwiftUI view that reads a property redraws when it changes.
It is `@MainActor`: create it, use it and drop it on the main thread.

```swift
let session = try TerminalSession(configuration: configuration)   // throws VtError if libghostty-vt cannot start
try session.start()   // throws POSIXError (no pty, fork failed) or a hook-install error
```

`TerminalPane` calls `start()` when it is first shown and only logs a failure: call `try session.start()` first to handle it.
`TerminalView` does not start the shell: call `start()` yourself.
A session runs one shell: after `hangUp()` or the shell's end, `start()` does nothing; a restart is a new session.
`id` (a `UUID`) tells sessions apart; `isStarted` says whether `start()` ran.

### Settings

| Member | What it does |
|---|---|
| `configuration` | Read or assign every setting; see [configuration](configuration.md). |
| `shell` | The shell this session runs, fixed at creation. |

### State to show

| Property | Type | Meaning |
|---|---|---|
| `title` | `String` | What the shell or program set (OSC 0/2). Empty when nothing did. |
| `workingDirectory` | `String?` | The shell's folder: the hook's token-checked `PWD` report; without hooks, OSC 7 from this machine only. |
| `phase` | `CommandPhase` | `unknown` (no prompt reported yet), `prompt`, `input` (waiting for a command), `running`. |
| `isAtPrompt` | `Bool` | The shell waits for a command and nothing else owns the terminal. |
| `blocks` | `[CommandBlock]` | Every command run: `command`, `startedAt`, `finishedAt`, `exitCode`, `duration`, `context` (the folder and chip values when it started, its header) and `isReportedByShell` (our hook reported the command with the session's token; a block some output printed is not, and is never recorded in the history nor run again). A command whose end never arrived is closed by the next one, with no exit code. |
| `isAltScreen` | `Bool` | A full-screen program (vim, less, htop) owns the screen. |
| `foregroundProcess` | `String?` | The name of what owns the terminal: the shell itself or what it runs. |
| `hasForegroundJob` | `Bool` | Something other than the shell is running: the signal for "confirm before closing". |
| `signals` | `ProgramSignals` | What programs ask the host to notice: `bellAt` (BEL); `notification` (OSC 9, OSC 777: `title`, `body`, `at`); `progress` (OSC 9;4: `state` `set`, `error`, `indeterminate` or `paused`, and `percent`); `status` (OSC 7501: `state` `idle`, `working`, `done`, `blocked` or `error`, `need` `none`, `permission`, `question` or `auth`, and `id`, `app`, `title`, `message`). A `working` or `blocked` status clears at the next prompt; a terminal reset clears progress and status. Every string is cleaned of control characters and cut to 512 characters; show it as text. Whether one marks the pane (it is not focused, say) is the host's call. |
| `ttyName` | `String?` | The shell's terminal device (`/dev/ttys007`), for a host that samples which processes run on it. |
| `shellProcessID` | `pid_t?` | The shell's pid. Never signal it after `exitStatus` is set: it may belong to another process by then. |
| `exitStatus` | `Int32?` | Set when the shell ended: its code, or 128 + the signal that ended it (129 at once after `hangUp()`); 127 when the program could not be run (not found, not executable); -1 when its status could not be collected. The host decides whether the pane closes or stays. |
| `showsInputPanel` | `Bool` | The native input panel belongs on screen (carrier style, prompts reported, no full-screen program, shell alive). |
| `showsRunning` | `Bool` | A command has run long enough to show it (250 ms). Show a running state (a Stop button, a dimmed editor) on this rather than on `phase`, so a quick command does not flicker. |
| `isNativeInputActive` | `Bool` | The shell waits at its prompt: keys go to the native editor. False while a command runs; keys then go to the program. |
| `inputText` | `String` | What is in the native editor. Assign it to put a command there. |
| `inputMenu` | `InputMenu?` | The list above the editor while open: `kind` (`history` for Ctrl+R, `completion` for Tab), `items` (`display`, `kind`), `selected` and `query` (the typed text, to highlight). See [history and completion](#history-and-completion). |
| `suggestion` | `String?` | The rest of the newest command starting with `inputText`, for the editor to draw dimmed after the cursor. nil while nothing matches, a list is open, or `input.autosuggestions` is off. |
| `isPinnedCommandFolded` | `Bool` | This pane's pinned command is folded into a small tab. Assign it to fold or unfold from a host shortcut. |
| `searchState` | `SearchState?` | The search: `query`, `total` matches found so far (screen and scrollback), `selected` (0 is the newest; nil until one is chosen) and `isSearching` (the scrollback is still being read). nil while there is none. |
| `isFindOpen` | `Bool` | The find bar is open. The host's ⌘F sets it; setting it false ends the search. |
| `hasFocus` | `Bool` | The pane has the keys: its grid or its editor is first responder in the key window. |
| `isReadingPassword` | `Bool` | A program is reading a password: the echo is off but lines are read whole (`sudo`, `ssh`). |
| `isSecureKeyboardEntryOn` | `Bool` | macOS keeps other apps from reading what is typed here now (`behavior.secureKeyboardEntry`), for a lock in the host. |
| `context` | `PromptContext` | What the context chips show: `nodeVersion`, `git` (`branch`, `isDetached`, `changes`, `ahead`, `behind`). Read in the background; see [context](context.md). |

### Actions

| Method | What it does |
|---|---|
| `submit()` | Runs `inputText` and empties it. Only while `isNativeInputActive`. |
| `rerun(_ block:)` | Runs a block's command again. Only `isAtPrompt`, and only a block with `isReportedByShell`. |
| `send(_ text:)`, `write(_ bytes:)` | Raw input to the pty. |
| `paste(_ text:)` | Control bytes stripped, bracketed when the program asked for it, the view back at the newest rows. It never asks: check `pasteNeedsConfirmation` first (⌘V in the grid does). |
| `interrupt()` | Ctrl+C to the foreground program. |
| `search(_ query:)`, `selectNextMatch()`, `selectPreviousMatch()`, `endSearch()` | Find, with Ghostty's search over the screen and the whole scrollback (ASCII letters ignore case). Every match in view is highlighted at once; the scrollback is read a few milliseconds at a time between frames (`searchState.isSearching` until done, the count growing), and the newest match is selected once found. Next goes to the next older match and scrolls it into view, previous to the next newer one; both wrap. |
| `scroll(_ action:)` | The keyboard's scrolling: `.pageUp`, `.pageDown`, `.top`, `.bottom`, `.previousPrompt`, `.nextPrompt` (a command's prompt to the top of the view; past the newest, back to following the output). Nothing over a full-screen program. |
| `pasteNeedsConfirmation(_ text:)` | The text has a line break and the program did not ask for bracketed paste, so it would run as pasted (and `behavior.confirmUnsafePaste` is on). |
| `focus()` | Gives the pane the keys: its editor at the prompt, its grid while a program runs. Asked before the view is in a window (a pane just made), it is given when the view arrives. |
| `redraw()` | Draws the pane again, after the host changed something through `engine` (scrolled, selected), which does not redraw by itself. |
| `resize(cols:rows:cellWidth:cellHeight:)` | The grid's size; the view calls it on every resize. A host with its own view calls it too. |
| `clearScreen()` | ⌘K: screen and history gone, prompt on top. Nothing over a full-screen program. |
| `hangUp()` | Ends the shell as closing a window does (SIGHUP, the pty closed, its exit collected in the background). Dropping the session does the same. |
| `renderPNG(to:scale:hovering:focused:)` | Draws what the view shows into a PNG with the same renderer, laid out from the top (not anchored to the bottom as on screen), for tests and previews; `hovering` is a block's `id`, and `focused: false` draws the hollow cursor of an unfocused pane (`focused` is an addition; it defaults to `true`, so a caller without it is unchanged). It draws every look setting, `appearance.thickenFont` included. |

### History and completion

What the editor can bring back: the shell's history file, read once the hook reports `HISTFILE` (only its last 4 MB, only a regular file, in the background), then every command that ran in the session, whichever way it was typed.
Each command is kept once (a repeat moves to the newest place), up to `input.historySize`; one starting with a space is never kept, as zsh's `HIST_IGNORE_SPACE`.

| Method | What it does |
|---|---|
| `showOlderCommand()` | ↑: the newest older command starting with what was typed (what was typed stays the prefix while walking). `false` when there is none. |
| `showNewerCommand()` | ↓: the next newer match, then what was typed. `false` when ↑ is not in use. |
| `acceptSuggestion(wholeLine:)` | → (or ⌥→ with `wholeLine: false`, up to the next space or slash) at the end of the line: takes the suggestion. `false` without one. |
| `openHistoryMenu()` | Ctrl+R: opens the history list, filtered by `inputText` (contains, ignoring case); while open it moves to the next older match. Nothing when `input.historySize` is 0. |
| `complete()` | Tab: completes the word at the end of `inputText`. One match goes in with a space after it (a folder with its `/` and no space); several put in what they share and open the completion list; while it is open, Tab moves to the next item. It runs in the background and is dropped if the text changed meanwhile. |
| `moveMenuSelection(by:)` | Positive goes down the list's order (older history, the next completion), negative back. |
| `acceptMenu(at:)` | Puts the selected item (or the one at an index) in the editor and closes the list: a history item replaces the line, a completion the word. It does not run it. |
| `closeMenu()` | Esc: closes the list and gives the editor back what it had before it opened. |

Typing changes `inputText`: ↑ starts over from the new text, an open list filters again (a completion list closes once nothing matches or the word ends), and the suggestion follows.

What Tab completes, by where the word is (`Input/Completer.swift`; ours, since zsh's completion lives in the line editor the native one stands in for):

| The word | Completes with |
|---|---|
| The command (first word, or after `\|`, `;`, `&`, `(`) | Programs on the shell's PATH and the shell's builtins; a path when it has a `/`. |
| After `cd`, `pushd`, `rmdir` | Folders. |
| After `git` | Its subcommands; after `checkout`, `switch`, `merge`, `rebase`, `branch`, `diff`, `log`, `push`, `pull` and the like, the local and remote branches (one `git for-each-ref`, 2-second limit). |
| An option (`-x`) | Nothing. |
| Anything else | Files and folders, relative to the shell's folder, `~` for the home folder; dotfiles only when the word starts with `.`. |

Files and folders match ignoring case; programs, git subcommands and branches match as typed.
What goes in is the word rebuilt escaped for the shell (`My\ Folder/`, also when it was typed in quotes), `~/` kept as it is.
Leading assignments (`FOO=1 git …`), a redirection's `&` (`2>&1`) and git's own options (`git -C dir …`) do not change which command the word belongs to.
Only at the end of the line: Tab with the cursor inside the text does nothing.

`submit` and `rerun` type the command the same way: Ctrl+U (the shell's line emptied), the command as a paste, Return.
A multi-line command goes in as one edit: a bracketed paste where the shell turned it on (zsh, fish, bash 5.1), else each newline after Ctrl+V (macOS's bash 3.2). It is sent once the shell drew its prompt.

### The engine

`session.engine` is the terminal state underneath.
These are the members a host may use; changing something through them does not redraw: call `session.redraw()` after.

| Member | What it does |
|---|---|
| `visibleBlocks()` | The blocks on screen with their rows: `BlockSpan` (`block`, `top`, `bottom`, `outputTop` in viewport rows, `isRunning`, `contains(row:)`). |
| `outputText(of:)` | What a block's command printed, as text. |
| `selectOutput(of:)` | Selects a block's output, so ⌘C copies it. |
| `scroll(toTopOf:)` | Scrolls so a block's first row is the top one, as a click on the pinned command does; nothing for a block not on screen. |
| `scrollPosition`, `scroll(toRow:)` | Where the view is in the history (`total`, `offset`, `visible` rows) and moving it there: for a host's own scrollbar. |
| `isFollowingOutput` | The viewport follows the newest rows; false once the person scrolled into the history. |
| `selectedText`, `hasSelection`, `selectAll()`, `clearSelection()` | The grid's selection. |
| `snapshot()` | Every visible cell with its colours; `lines` gives plain text, `lastContentRow` the lowest written row. |
| `link(atColumn:row:)` | The link at a cell: an OSC 8 hyperlink, else a URL in the row. `TerminalEngine.openableSchemes` are the schemes opened without `onOpenLink`. |
| `shellVariables` | The variables the hooks reported (`PATH`, `HISTFILE`…), token-checked. |
| `mode(_:)`, `isMouseTracking` | A terminal mode the program set (2004 bracketed paste, say), and whether it asked for the mouse. Whether it gets it is `behavior.programsUseMouse`. |

`CommandBlock` has an `id` (an `Int`, its place in `blocks`) and `context`, a `CommandContext` (`directory`, `prompt`: the chips' values when it started).
The rest of `engine` (`feed`, `apply`, `pasteBytes`, `stepSearch`, `livePromptRow`…) is the session's: calling it from a host goes around the session's state.

## Views

### TerminalPane (SwiftUI)

```swift
TerminalPane(session: session,
             onBlockHover: { frame in hovered = frame },   // BlockFrame?: block, rect, header, surface (for a host that draws more)
             onPinnedBlock: { frame in pinned = frame },   // the pinned command's block
             blockMenu: { block in makeMenu(for: block) },  // a new NSMenu of the host's own items for a right click on a block
             onOpenLink: { url in … },                      // every link (⌘-click, the menu's Open Link)
             onConfirmPaste: { text, decide in … },         // a paste that would run something
             onConfirmClipboardWrite: { text, inBackground, decide in … },  // a program copying, when it asks
             onBell: { … },                                 // the host's own bell
             strings: BlockActionStrings(…),                // the words of the block controls (English by default)
             pasteboard: GeneralPasteboard(),               // where Copy Command and Copy Output put the text
             reservedCorner: BlockReservedCorner(…))        // where the host's own controls float over the pane
             .id(session.id)
```

One `TerminalPane` and one `CommandEditor` per session at a time: each takes the session's callbacks over.
Give the pane `.id(session.id)`, so SwiftUI makes a new view when the session changes.

The package draws the grid, the block decorations (status bar, dividers, hover) and the controls on the blocks, so a host only gives it words and a place to copy to.

#### The block controls

In the `carrier` style (the `classic` one has none) `TerminalPane` draws:

- **The hover bar** on the block under the pointer: Copy Output, Run Again and More (which opens the block's menu) at the end of its header line.
  It stays while the pointer is on it, since the block reports the pointer gone as soon as the bar is under it.
  It goes with the pointer, and on a style change or another session.
- **The pinned command's bar**, always shown, with the same buttons and a fold last (`session.isPinnedCommandFolded`).
- **The block menu** on a right click, in the `classic` style too: Copy Command, Copy Output, Select Output, a separator, Run Again, then the view's own items (Open Link and Copy Link over a link, Copy, Paste, Select All, Clear).
  The host's `blockMenu` items, if it gives any, come first, then a separator.

What each does, once, for the bar and the menu:

| Action | When it is on |
|---|---|
| Copy Command | Always. |
| Copy Output | The block has output. In the bar it is always on (the bar does not read the output); copying nothing does nothing. |
| Select Output | The block has output. |
| Run Again | The session is at a prompt (`isAtPrompt`) and the shell reported the block (`isReportedByShell`: any output can print an OSC 133 block, and such a block is never run). |

The bar is as tall as its buttons (24 pt; a header line is shorter), centred on the header line and never above what shows when the block's top has scrolled away.
It is not drawn when its buttons and their 16 pt fade do not fit the header's width (a narrow pane has no bar: the buttons would spill left over the block's text).
Over a translucent pane (`appearance.backgroundOpacity` under 1) the fade has no colour, since a solid one would show as a patch.

The settings are in [configuration](configuration.md): `blocks.showBar` turns the hover bar off and the pinned command's bar down to its fold button, `blocks.actions` says which actions the bar and the menu offer (the order is fixed, and the bar draws only Copy Output and Run Again, with More while any action is on), and `input.showStop` turns Stop off.

`BlockActionStrings` is the host's words: the title of each menu item, the tooltip and accessibility label of each button (`copyCommand`, `copyOutput`, `selectOutput`, `runAgain`, `more`, `foldPinnedCommand`), and `StopButton`'s `stop` and `stopHelp`.
`pasteboard` is a `BlockPasteboard` (`copy(_:)`); the default puts the text on `NSPasteboard.general`.
`reservedCorner` is where the host's own controls (split, zoom, close) float over the pane: a `width` the bar gives up at its trailing end and the `yRange` they cover from the pane's top.
A bar whose span meets that range is shorter by the width, so it never lies under them; one that would then not fit is not drawn.

`BlockFrame` (`onBlockHover`, `onPinnedBlock`) is in the view's points, top-left origin, clipped to what shows, and reported after a frame only when it changed: `rect` is the whole hover, `header` its header line in the carrier style or its first row in the classic one, inside the right padding.
A host that wants other controls turns `blocks.showBar` off and floats its own views there, with `.overlay(alignment: .topLeading)` and `.offset(x: header.minX, y: header.minY)`.
`onPinnedBlock` does the same for the block held in the pinned command bar; that block's hover reports nil meanwhile.
`blockMenu` is for items of the host's own; return a new `NSMenu` each time, since the view appends to it.
Over a program that reads the mouse a right click is the program's (⇧ forces the menu); with `behavior.programsUseMouse` off the menu is always ours.
[Layout](layout.md#the-hover) says exactly what `rect` covers.

### StopButton (SwiftUI)

`StopButton(session:strings:fontSize:)`: while a command runs, a "Stop" button that sends Ctrl+C (`session.interrupt()`) with its help text.
It shows nothing at a prompt and for a command that ends before `blocks.runningRevealDelay` (`session.showsRunning`), and nothing at all with `input.showStop` off.
`fontSize` is the text's size in points (default 12): a host that scales its interface passes its scaled size, so Stop follows the person's text size.
It belongs to the command line, so the host puts it in the row of `ContextChipsView`: `HStack { ContextChipsView(session: session); StopButton(session: session, strings: strings) }`.

### CommandEditor (SwiftUI)

```swift
if session.showsInputPanel {
    MyPanel { CommandEditor(session: session) }
}
```

`CommandEditor(session:maxLines:)`: it grows to `maxLines` lines, then scrolls; `maxLines` is `nil` by default, which is `configuration.input.editorMaxLines` (8), so the setting decides and a host can still pass its own.
The native command line: an NSTextView in the terminal's font (`resolvedFont()`, ligatures included) and colours, bound to `session.inputText`.
Enter runs, Shift+Enter breaks the line, Ctrl+C empties it, Ctrl+D on an empty line ends the shell, Ctrl+L clears.
↑ on the first line and ↓ on the last walk the history (Ctrl+P and Ctrl+N too); in a multi-line command they move between its lines first.
Ctrl+R opens the history list and Tab the completions; while one is open ↑/↓ move in it (Tab and Shift+Tab too in the completions), Enter uses the item (Tab too in the history), Esc closes it, and typing filters it.
The suggestion is drawn dimmed after the cursor; at the end of the line → (and Ctrl+E, ⌘→) takes it and ⌥→ takes a word of it.
Composition (IME), dead keys, undo, selection and plain-text paste come from AppKit.
Focus moves on its own: to the editor when the shell waits, to the grid while a command runs, and only when the pane already had the focus.
Keys typed into it while a command runs go to the program, so Ctrl+C there interrupts.
The live prompt is hidden only while a `CommandEditor` is on screen.
Everything around it (folder, git branch, running state, placeholder) is the host's.

### InputMenuView (SwiftUI)

```swift
VStack {
    if session.inputMenu != nil { InputMenuView(session: session) }
    CommandEditor(session: session)
}
```

The list above the editor, the default look: Ctrl+R's history with the newest match at the bottom, next to the editor, and Tab's completions top-down with an icon for each kind (folder, file, command, subcommand, branch).
The selected item is highlighted, the typed text is in bold, and a click uses an item.
It shows up to `input.menuRows` (8) rows and scrolls past them. The keys stay in the editor.
Its spacing, padding, row height, corners and opacities are the `menu…` settings of `configuration.input`.
A host that wants its own look draws from `session.inputMenu`.

### FindBar (SwiftUI)

```swift
TerminalPane(session: session).overlay(alignment: .bottomTrailing) { FindBar(session: session) }
```

The find bar, the default look, while `session.isFindOpen`: a search field, "3 of 12", previous and next, Done.
Typing highlights the matches and selects the newest; Enter goes to the next older, ⇧Enter to the next newer, Esc closes and gives the pane its keys back.
Its material, padding, corners, margin, spacing and widths are `configuration.find`.
A host binds ⌘F to `isFindOpen = true`, ⌘G to `selectNextMatch()` and ⇧⌘G to `selectPreviousMatch()`, or draws its own bar over `search(_:)` and `searchState`.

### ContextChipsView (SwiftUI)

```swift
HStack { ContextChipsView(session: session); Spacer() }
```

The context chips in Warp's look, in the order and set of `configuration.input.chips`.
Their gaps, text size and weight, padding, fill, border and corners are the `chip…` settings of `configuration.input`.
A host that wants its own look draws from `session.context`, `session.workingDirectory` and the same list.
`abbreviatedPath(_:)` and `Color(rgb:)` are there for that.

### TerminalPreview (SwiftUI)

```swift
TerminalPreview(configuration: configuration, scene: .blocks)
TerminalPreview(configuration: configuration, scene: .lists, simulation: simulation, size: CGSize(width: 160, height: 100))
```

A picture of the look for a settings screen, drawn from a `TerminalConfiguration` with no session, shell, pty or input: nothing in it takes a click or a key.
It draws a static fake transcript (program output, so it stays English) with the package's own renderer for the grid and its own views for the block bars, the chips, the command line, the list and the find bar, so it cannot drift from a pane.
A host builds the configuration the way it builds a pane's.

`PreviewScene` says what is drawn, each at a fixed `height` (a changed value never moves what is around it) and 640 pt wide, or as wide as the room the host gives (`PreviewSimulation.roomWidth`) when that is more:

| Scene | What it shows |
|---|---|
| `carrierStyle` | The carrier style: a block that succeeded and one that failed over the command line, with the chips and an autosuggestion. |
| `classicStyle` | The classic style: the shell's own prompt in a plain grid. |
| `colors` | Foreground, bold, the selection, the search matches, the cursor and the 16 ANSI colours as 8 by 2. |
| `text` | Bold, faint, underline, strikethrough, italic, ligature pairs, icon glyphs, CJK and box drawing. |
| `cursor` | A prompt line with the cursor, and the same cursor magnified. |
| `blocks` | Four blocks: one that succeeded, one that failed, one running and a long one with its pinned command and its fold tab; the scene keeps the default text size and vertical padding when the configuration's are larger, since four blocks in 272 points leave the long one no room for a pin at a larger size. |
| `commandLine` | The command line: output, chips, a multi-line editor with its autosuggestion, and Stop. |
| `lists` | The command line with the history list (Ctrl+R) or the completion list (Tab) over a one-line editor. |
| `search` | A pane with highlighted matches and the find bar, at `simulation.paneWidth` (280 to 640). |

`PreviewSimulation` is the states a preview can be put in: `pointerOverBlock` (the hover and the bar of its controls), `runningCommand` (chips dimmed, the editor inactive, Stop), `emptyList` (the list's message), `windowWithoutFocus` (the hollow cursor), `list` (`PreviewList.history` or `.completion`), `paneWidth` (the search's pane) and `roomWidth` (the width the host has, which a scene wider than its 640 is drawn at; 0 draws it at its own). The pane is always drawn at `appearance.backgroundOpacity` over whatever the host puts behind it: the package paints no backdrop.
Each reaches the drawing and the layout.

`TerminalPreviewLayout.make(scene:configuration:simulation:)` says what is on screen without drawing it, as a value: the grid's size and cell, its rows, the blocks (command, header, state, duration, output, status bar, divider, tint, pinned), the hover and the bar's actions, the fold tab, the chips, the editor's lines and suggestion, the list's rows (`total` and how many `fitting` the fixed height), the find bar's field width, bar width and whether it `overflows` the pane, and whether the cursor is hollow or magnified.
It is nil when the terminal could not start (logged).
A host's tests read it; `size` passed to the view draws the same content smaller, to fit it (a host's preview in a narrow window).
The settings a preview never shows (`behavior.*`, `shell.*`, the cursor's blink, the history's sizes, `blocks.runningRevealDelay`) and why are named in `TerminalPreviewSettingsTests`; the test fails for a new setting that is neither drawn by a scene nor named there.

### TerminalView (AppKit)

What `TerminalPane` wraps, for an AppKit host.
- **Keys** go through the system's input methods while a program runs, so dead keys (´ then a), Option compositions and IMEs work in the grid too; the text being composed is drawn underlined at the cursor and the candidate window opens under it. Ctrl chords, ⌘ and an Option set to send Alt are keys, not text.
- **⌘-click on a link** opens it: an OSC 8 hyperlink, else a URL written in the row. ⌘ over one shows the pointing hand. `onOpenLink` (also on `TerminalPane`) takes every link; without it only `http`, `https` and `mailto` open, in the default app.
- **Files dropped** on the pane type their paths, escaped and separated by spaces: into the native editor at the prompt, as a paste otherwise.
- **`backgroundOpacity` below 1** makes the view not opaque; the host draws what shows through.
- **Scrollbar**: the system's, on the right edge, as System Settings says (overlay, shown while the view moves and then faded, or always there). Dragging it or clicking its track scrolls the history; it hides when there is nothing to scroll and over a full-screen program. `engine.scrollPosition` and `engine.scroll(toRow:)` are there for a host's own.
- **Right click**: the host's `blockMenu` items for the block under the pointer, then Open Link and Copy Link (over a link), Copy, Paste, Select All, Clear.
- **Bell**: `behavior.bell`, with `bellFlashOpacity`, `bellFlashDuration` and `bellMinInterval` for the visual one; `onBell` (also on `TerminalPane`) takes it over.
- **Scrolling keys**: ⇧ or ⌘ with Page Up/Down a page, ⌘Home and ⌘End the top and bottom of the history, ⌘↑ and ⌘↓ the previous and next command (from the editor too, while the command is one line). A plain Page Up, and all of them over a full-screen program, are the program's.
- **Selecting past the edge**: dragging a selection above or below the pane scrolls the history under it, faster the farther out.
- **A paste that would run** (`pasteNeedsConfirmation`) asks first: `onConfirmPaste` (also on `TerminalPane`) gets the text and a closure to call with true to paste; without it, a native alert on the window. Pasting into the native editor never runs anything, and never asks.
- **Focus**: a program that asked (mode 1004: vim, tmux, Claude Code) is told when the pane gains and loses the keys; moving them between the grid and the editor is neither.
- **Synchronized output** (mode 2026): while a program holds the screen to draw a frame whole, output is not drawn until it lets go, or for at most a second.
- **The clipboard**: a program's OSC 52 copy follows `behavior.clipboardWrite`. When it is to be asked, `onConfirmClipboardWrite` (also on `TerminalPane`) gets the text, whether the pane is in the background and a closure to call with true to copy; without it, a native alert shows a short clean preview (`TerminalSession.clipboardPreview`). A read gets no answer.
- **Secure Keyboard Entry** follows `behavior.secureKeyboardEntry` while the pane has the keys, and is let go when it loses them or ends; it is one switch for the whole app, kept balanced across panes.
Responder actions a menu can target: `copy(_:)`, `paste(_:)`, `selectAll(_:)`, `clearScreen(_:)`.
The host owns the shortcuts: the lab binds ⌘K to `clearScreen(_:)`, ⌘F, ⌘G and ⇧⌘G to find, and ⌘+, ⌘− and ⌘0 to `fontSize`.

### Fonts

`configuration.appearance.resolvedFont(size:)` is the one font lookup every piece uses; a host drawing next to the terminal (chips, a panel) should use it too, so everything matches: `Font(configuration.appearance.resolvedFont())` in SwiftUI.

## What the host decides

- What happens when the shell ends (`exitStatus`): close the pane, keep it, restart.
- Shortcuts and menus.
- Every other control drawn on top: the input panel's chrome, the sidebar (or the package's default views: `CommandEditor`, `InputMenuView`, `ContextChipsView`, `StopButton`, `FindBar`).
- What shows behind a translucent pane.

## Also public

For hosts that set the shell up themselves or test it: `ShellKind` (zsh, bash, fish, from a program's name), `ShellIntegration.install(_:in:environment:token:styleFile:)` and `bashArguments(in:)` (what the session does on `start()`), `VtError` (libghostty-vt failed: the call and its code).
- Where the configuration is saved and how it maps to its own settings.

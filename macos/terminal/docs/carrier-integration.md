# Carrier and the package

How `Carrier.app` uses this package, and where each piece it once took from its Ghostty surface is now.
The replacement is done: `libghostty-spm` and `GhosttyKit` are gone from the app, and libghostty-vt is the only part of Ghostty in it.
The package is part of the Carrier repository, built by `macos/build-app.sh` and tested by CI (`.github/workflows/_macos.yml`) with the app.
What the app does with it is in `docs/macos/terminal.md` in the repository (`CarrierTerminalStore` in `macos/Sources/Carrier/Platform`).
In the tables below, the left column is what the Ghostty surface gave the app and the right column is where it is now.

## Adding the package

- A local Swift package at `macos/terminal` (`swift-tools-version` 6.2, macOS 26, Swift 5 language mode, like the app): `macos/Package.swift` depends on it and the `Carrier` target links the `CarrierTerminal` product (`TerminalLab` is the demo app, not for Carrier).
- Run `./fetch-vt.sh` in it once before building (`build-app.sh`, `scripts/test-ci.sh` and the CI workflows do): it downloads libghostty-vt 1.0.2 into `Vendor/ghostty-vt.xcframework` (a binary target) and checks its sha256.
- `import CarrierTerminal`.

## Rules for the host

- **Main thread**: `TerminalSession` is `@MainActor`; create it, use it and drop it on the main thread (its `deinit` hangs the shell up there).
- **One view per session**: one `TerminalPane` (or `TerminalView`) and one `CommandEditor` show a session at a time, since each takes its callbacks over; give `TerminalPane` `.id(session.id)`.
- **Starting**: `TerminalPane` starts the shell when first shown and only logs a failure; `TerminalView` does not start it. Call `try session.start()` to handle errors.
- **One shell per session**: after `hangUp()` or the shell's end, `start()` does nothing; restarting a pane is a new session.
- **Engine calls do not redraw**: after scrolling or selecting through `session.engine`, call `session.redraw()`.

## Host checklist

- The hooks need: zsh, bash or fish by exact file name, `shell.arguments` nil, and `shell.integrationDirectory` set to a folder Carrier can write (its files are written again on every start).
- `shell.path` absolute: it is not looked up in `PATH`. A program that cannot run ends the session at once with `exitStatus` 127.
- What shows behind a translucent pane (`backgroundOpacity` below 1): Carrier's glass card.
- Every shortcut: ⌘F, ⌘G, ⌘K, zoom, new pane. The package handles only the keys inside the pane (scrolling, the command line).
- What happens when the shell ends (`exitStatus`): close, hold, restart.
- Where the settings are saved: `TerminalConfiguration` is `Codable`.

## One pane

| Ghostty surface | Here |
|---|---|
| A `GhosttyKit` surface per pane, cached by `paneId` | A `TerminalSession` per pane, kept by the host (it owns the shell; views come and go), shown with `TerminalPane(session:)` or `TerminalView`. `TerminalPane` starts the shell when first shown; with `TerminalView`, call `start()`. |
| Closing a pane | `hangUp()`: SIGHUP, the pty closed, the exit collected in the background; `exitStatus` becomes 129 at once. |
| The shell ended | `exitStatus` (its code, or 128 + the signal; 127 if the program could not run; -1 if its status could not be collected). |
| Close confirmation (a program running) | `hasForegroundJob`, `foregroundProcess`; Carrier's process sampler can keep its own check. |
| `⌘K` (clear scrollback, Ctrl+L with the bottom prompt) | `clearScreen()`: screen and history gone, prompt on top; nothing over a full-screen program. The bottom-prompt shim was removed. |

## What the sidebar row reads

| Ghostty surface (`TerminalViewState`) | Here |
|---|---|
| `lastCommandExitCode`, `lastCommandDurationNanos` | `blocks.last`: `exitCode`, `duration`, `command`, `finishedAt` (zsh, bash or fish with the hooks). |
| Title, folder | `title`, `workingDirectory`. |
| `lastBellAt`, `lastDesktopNotificationAt` | `signals.bellAt`, `signals.notification` (`title`, `body`, `at`). |
| Running · 12m | `phase == .running` or `showsRunning`; `blocks.last.startedAt`. |
| Needs you | Carrier's `claude agents --json` poll stays as it is. `signals.status` adds what a program reports itself (OSC 7501: `blocked` with `need` and `message`), and `signals.progress` (OSC 9;4). |
| The process sampler, keyed by tty | `ttyName` (`/dev/ttys007`), `shellProcessID`. |

## Settings › Terminal

| Setting before | Here |
|---|---|
| Theme (20 themes, light and dark) | `appearance.theme`: `foreground`, `background`, `cursor`, `cursorText`, `bold`, `selection`, `palette` (16), `searchMatch`, `searchCurrent`. Carrier maps its `TerminalAppearanceProfile` onto it with `TerminalTheme(...)` and `RGB(hex:)`. |
| Translucent windows | `appearance.backgroundOpacity = 0` over Carrier's glass card (the view is then not opaque); 1 otherwise. |
| Cursor style | `appearance.cursorShape`, `cursorBlink`, `cursorBlinkInterval`. |
| Typography | `appearance.fontName`, `fontSize`, `ligatures`, `fallbackFonts`. |
| Padding | `appearance.horizontalPadding`, `verticalPadding`. |
| Minimum contrast | `appearance.minimumContrast` (the WCAG ratio, 1 off). |
| Copy on select | `behavior.copyOnSelect`. |
| Scrollback limit | `behavior.scrollbackBytes`. |
| Option as Alt | `behavior.optionAsAlt`. |
| Bottom-anchored prompt (`pinPromptToBottom`, removed) | `style = .carrier` (the native editor at the bottom), or `.classic`. |
| Inactive-pane dimming, focus follows mouse | The host's, around the view. |

How settings apply (live, except `shell`) is in [configuration](configuration.md#rules).

The screens of Settings › Terminal that have a preview (Style and theme, Colors, Text, Cursor, Blocks and Command line) draw it, pinned and as their card's thumbnail, with `TerminalPreview` (see [api](api.md#terminalpreview-swiftui)): the same mapper's configuration, no session.

## Starting a shell

| Ghostty surface | Here |
|---|---|
| `ZDOTDIR` shim for the bottom prompt (removed) | `shell.integrationDirectory`: a folder of Carrier's (say `<Carrier folder>/app/cache/terminal-shell`). The hooks hand the person's own `ZDOTDIR` back and load all their dotfiles. |
| `scrubClaudeSessionVariables` (removed) | `shell.unsetEnvironment = ["CLAUDECODE", "CLAUDE_*"]` and `shell.environment = ["CLAUDE_CONFIG_DIR": …]` to give one back; per session, the app's own environment untouched. |
| A pane with a command (`claude`, `pnpm dev`), Continue in Terminal | `shell.path` and `shell.arguments` (`["-lc", "cd … && claude"]`), `shell.workingDirectory`, `shell.environment`. With `shell.arguments` set there are no hooks, so no blocks and no native input, and nothing the command runs inherits the session's token: a classic terminal, which is what a command pane wants. Close on a clean exit or hold on a failure by reading `exitStatus` (127: the program was not found). |
| The folder of a new tab | `workingDirectory` of the active session. |

## Around the grid

| Ghostty surface | Here |
|---|---|
| ⌘-click on links | Built in; `onOpenLink` to decide for every link (only `http`, `https`, `mailto` open without it). |
| Dropping a file | Built in: its path, escaped, into the editor or the program. |
| ⌘F, ⌘G, ⇧⌘G | `isFindOpen`, `selectNextMatch()`, `selectPreviousMatch()`; `FindBar` over the pane, or Carrier's own bar over `search(_:)` and `searchState`. |
| Scrollbar, right-click menu | Built in; the block actions (Copy Command, Copy Output, Select Output, Run Again) come first, the host's `blockMenu` items before them. |
| Bell | `behavior.bell`, or `onBell` (on `TerminalPane` and `TerminalView`) for Carrier's own; the sidebar's `signals.bellAt` either way. |
| Scrolling keys, selecting past the edge | Built in (⇧/⌘ Page Up/Down, ⌘Home/End, ⌘↑/↓ between commands); `scroll(_:)` for a menu. |
| Paste protection | `behavior.confirmUnsafePaste`; `onConfirmPaste` for Carrier's own dialog. |
| ⌘+, ⌘−, ⌘0 | `appearance.fontSize` by `Appearance.fontSizeStep`, back to the default on ⌘0. |
| Secure Keyboard Entry | `behavior.secureKeyboardEntry` (`.passwords` by default); `isSecureKeyboardEntryOn` for a lock. |
| A program copying (OSC 52) | `behavior.clipboardWrite` (`allow`, `ask`, `deny`; background panes ask under `allow`); `onConfirmClipboardWrite` for Carrier's own question. |
| Focus reports, synchronized output | Built in. |
| Block controls, menus | `TerminalPane` draws the hover bar, the pinned command's bar with its fold and the block menu; `blocks.showBar` and `blocks.actions` choose them, `BlockActionStrings` is Carrier's words, `pasteboard` its clipboard and `reservedCorner` where its own pane controls float. |
| Stop | `StopButton` in the command line's row; `input.showStop`. |
| The command line | `CommandEditor`, `InputMenuView`, `ContextChipsView`, or Carrier's own views over `inputText`, `inputMenu`, `suggestion`, `context`. |

## Not here yet

What is open and what is next is in [status](status.md); the limits by design are in [architecture](architecture.md#known-limits).

## How the app uses it

- `CarrierTerminalStore` keeps one `TerminalSession` per pane id, made the first time its view asks, and mirrors `title`, `workingDirectory`, the last finished block and `exitStatus` into its registry and status model by observing the session.
- The configuration is `TerminalAppearanceMapper.configuration(for:)` (a pure function of the theme, scheme and Settings page) plus the pane's own `shell` group; every open session is assigned the new look when it changes.
- A pane with a command runs it as `shell.arguments = ["-lc", command]` through the person's login shell (`$SHELL` when absolute, else `/bin/zsh`), with no hooks; any other pane runs that shell with `shell.integrationDirectory` at `<Carrier folder>/app/cache/terminal-shell`.
- Every shell has `shell.unsetEnvironment = ["CLAUDECODE", "CLAUDE_*"]`, and `CLAUDE_CONFIG_DIR` and `CODEX_HOME` of the app's environment given back in `shell.environment` unless the pane has its own.
- When a session's shell ends the pane closes, except that a pane opened with `waitAfterCommand` holds a non-zero exit (status shown, Return closes it).
- The keys the menu would take (⌘F, ⌘G, ⇧⌘G, ⌘K, and Return on a held pane) are read in the store's key monitor, for the pane with `hasFocus`.
- `TerminalPreviewView` (in `Platform`) is `TerminalPreview` given the configuration `CarrierTerminalStore.makeAppearanceState` builds, the one the panes are given, so a preview cannot show a look no pane has; a test shows it equals a pane's for the same preferences.
- The view is `TerminalPane` (given the words of Carrier's copy, its `SystemClipboard` and the corner its pane controls take) with `FindBar` over it and, while `showsInputPanel`, `InputMenuView`, `ContextChipsView`, `StopButton` and `CommandEditor` under it, in the terminal's own colours.

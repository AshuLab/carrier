# CarrierTerminal

Carrier's own terminal: [libghostty-vt](https://ghostty.org) parses what programs print, and everything else is ours: the rendering, the input, the blocks, the native command line, the settings.
It is the terminal of `Carrier.app`: the package lives in this repository, `macos/build-app.sh` builds it into the app and CI tests it with the app.
The Ghostty surface it replaced is gone from the app; [Carrier and the package](docs/carrier-integration.md) maps each piece the app took from it to this package.

`TerminalLab` is a small app that uses only the library's public API, the way Carrier does: whatever it cannot do, the API is missing.

## What it does

- **Two styles** (`configuration.style`): `carrier`, with Warp-style blocks per command (a header with the folder, git and node, the command in bold, its output, a status bar, a hover with actions, the command pinned on top while its output scrolls) and a native command line at the bottom; `classic`, the shell's own prompt in a plain grid.
- **Native command line**: a macOS text view in the terminal's font; history with ↑/↓ by prefix and Ctrl+R, dimmed autosuggestions (→ takes them), Tab completion of paths, commands, git subcommands and branches; context chips above it.
- **Shells**: zsh, bash (macOS's 3.2 and later) and fish get our hooks and so blocks and the native input; any other shell, or one started with arguments (a command pane), is a classic terminal.
- **Terminal basics**: 256 colours and true colour, ligatures and fallback fonts, IME and dead keys, mouse reporting, bracketed paste, Kitty keyboard, links (⌘-click, OSC 8), find (⌘F) over the whole scrollback, the system scrollbar, a right-click menu, keyboard scrolling (⇧/⌘ Page Up/Down, ⌘Home/End, ⌘↑/↓ between commands), dragging a selection past the edge, zoom, file drops, focus reports, synchronized output, the bell.
- **For a sidebar**: title, folder, each command's exit code and duration, bell, notifications, progress, a program's own status (OSC 7501), the tty and the shell's pid.
- **Safety**: only the shell's token-signed reports count (a program's output cannot fake a command, a folder or a block); clipboard writes from programs follow a policy (a pane in the background asks), reads are never allowed; pastes that would run something ask first; Secure Keyboard Entry while a program reads a password; the shell gets no file descriptor or signal setting of the app.
- **Everything configurable** from one value, `TerminalConfiguration`, applied live: [Configuration](docs/configuration.md).

## Run it

Needs macOS 26 and Xcode's Swift toolchain (Swift 6.2, the app's).

```sh
./fetch-vt.sh                                   # libghostty-vt 1.0.2, sha256 checked, into Vendor/ (once)
swift test                                      # 288 tests: the engine fed bytes, and real zsh, bash and fish sessions
swift run -c release TerminalLab                # the lab window: panes, a sidebar, every setting live
swift run -c release TerminalLab --selftest     # a real zsh with no window, 48 checks; writes .run/selftest.png
LAB_SHELL=/bin/bash swift run -c release TerminalLab --selftest   # the same checks in bash (or fish)
```

`--selftest` also takes `LAB_FONT=FiraCode-Regular`, `LAB_LIGATURES=0` and `LAB_BENCH=1`.
The fish tests run only where fish is installed (`brew install fish`).

## Where everything is

| Path | What |
|---|---|
| `Sources/CarrierTerminal/` | The library Carrier links. One job per folder: |
| ├ `Configuration/` | Every setting (`TerminalConfiguration`), the values that are not settings, timings and limits (`FixedStyle`), font lookup. |
| ├ `Engine/` | libghostty-vt and what we derive from it: blocks, links, selection, search, what programs signal. |
| ├ `Session/` | `TerminalSession`: the shell on a pty, its state for a host, history, completion, focus, Secure Keyboard Entry. |
| ├ `Shell/` | The zsh, bash and fish hooks and the token-checked reports they send. |
| ├ `Input/` | The command line's history file readers and Tab completion. |
| ├ `Context/` | The context chips' data (git, node) and how it is read. |
| ├ `Rendering/` | Drawing the grid and laying out its rows and blocks. |
| ├ `Preview/` | `TerminalPreview`: the look drawn from a `TerminalConfiguration` over a fake transcript, for a settings screen, with no session. |
| └ `Views/` | What a host puts on screen: `TerminalPane` (with the block bar, the block menu), `TerminalView`, `CommandEditor`, `FindBar`, `InputMenuView`, `ContextChipsView`, `StopButton`. |
| `Sources/CPty/` | The pty and the shell's start (C: fork with only async-signal-safe calls). |
| `Sources/TerminalLab/` | The lab app (`LabApp.swift`) and the windowless self-test (`SelfTest.swift`). |
| `Tests/CarrierTerminalTests/` | The tests, one file per area. |
| `docs/` | The docs below. |
| `AGENTS.md` | The working rules for whoever (or whatever agent) changes the package. |
| `Vendor/` | libghostty-vt, from `fetch-vt.sh` (not edited). |
| `.run/` | What the lab writes: its saved settings, the shell hooks, the self-test's PNGs and history. Safe to delete. |

## Docs

- [Carrier and the package](docs/carrier-integration.md): start here to integrate; how the app uses the package and where each piece it took from Ghostty is here.
- [Status](docs/status.md): what is done and how it was checked, what to try by hand, what is not tested and what is left.
- [Decisions](docs/decisions.md): why it is built the way it is, what was tried, and what would change it.
- [API](docs/api.md): what a host uses: the session, its state and actions, the views, the callbacks, and what the host decides.
- [Configuration](docs/configuration.md): every setting, its default, its range and when it applies; how to add one.
- [Architecture](docs/architecture.md): how the pieces fit, the shell's lifecycle, the shell hooks and why they can be trusted, blocks, the native input, known limits.
- [Layout](docs/layout.md): where everything in a pane goes and which setting moves it.
- [Context chips](docs/context.md): the row above the command line, how it is read, why it can be trusted, how to add a chip.

## Known limits

In [architecture](docs/architecture.md#known-limits): no Kitty graphics, Tab completes only at the end of the line, bash with our hooks is not a login shell, themes such as Powerlevel10k and Starship, bash 5 and the Kitty keyboard with a real program are not tested yet.

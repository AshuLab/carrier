# Architecture

How the pieces fit, why they are split this way, and what is known not to work yet.

## Folders

Each folder of `Sources/CarrierTerminal` has one job:

| Folder | Job |
|---|---|
| `Configuration/` | `TerminalConfiguration` (every setting), `Fonts` (the one font lookup), `FixedStyle` (the values that are not settings: timings, limits and the thickening's amount). |
| `Engine/` | `TerminalEngine`: libghostty-vt, the phase and blocks from OSC 133, the pointer and selection, links, find, the shell's context reports; `ProgramSignals` (bell, notifications, progress, a program's status). |
| `Session/` | `TerminalSession`: the pty, the shell's lifecycle, the observable state, focus, the clipboard policy; `ChildReaper`, `SecureInput` (Secure Keyboard Entry, balanced across panes). |
| `Shell/` | What the shell runs and tells us: `ShellIntegration` (the zsh, bash and fish hooks), `ShellContext` (the context report and its token). |
| `Input/` | The native editor's data: `CommandHistory` (the shell's history file and this session's commands, ↑/↓, the suggestion and Ctrl+R's search), `Completer` (Tab) and `InputMenu` (the list either one opens, in `CommandHistory.swift`). |
| `Context/` | The context chips' data: which chips exist, their values, the sources that read them and the probe that runs them; `BlockHeaderText` (a block header's line). |
| `Rendering/` | `GridRenderer` (CoreText), `RowLayout` (where rows and blocks go), `PaneLayout` (the configuration turned into a layout, shared by the view and `renderPNG`) and `PinnedCommand` (the bar on top). |
| `Preview/` | `TerminalPreview` and `TerminalPreviewLayout`: the look drawn from a configuration over a fake transcript (`PreviewTranscript`), with the package's own renderer and views and no session; `PreviewScene` and `PreviewSimulation` say what and in which state. |
| `Views/` | What a host puts on screen: `TerminalView`/`TerminalPane` (and its block bar and menu), `CommandEditor`, `InputMenuView`, `ContextChipsView`, `StopButton`, `FindBar`; `KeyMapping`. |

Next to it, `Sources/CPty` is the C part: the pseudo-terminal and the shell's start (see [the shell's lifecycle](#the-shells-lifecycle)).

## Layers

```
host (Carrier, TerminalLab)      block controls, input panel chrome, sidebar, settings, shortcuts (or the package's default views)
  TerminalPane / TerminalView    drawing, keys, mouse, focus, hover
  CommandEditor                  the native command line
  TerminalSession                the pty, the shell's lifecycle, the observable state, the configuration
  TerminalEngine                 libghostty-vt: parser, screen, scrollback, selection, encoders; blocks and phase
  GridRenderer + RowLayout       a snapshot of cells drawn with CoreText, rows placed with gaps
  Configuration, Fonts, FixedStyle   every setting, the one font lookup, the values that are not settings (timings and limits)
```

- **libghostty-vt** (`Vendor/`, fetched by `fetch-vt.sh`, sha256 checked) is Ghostty's terminal core as a C library: it parses the bytes and keeps the screen.
  It does not draw, read the pty or open windows; everything visual and every input path is ours.
- **The engine** wraps it and adds what the library does not keep: the command blocks and the phase, from the shell's OSC 133 marks.
  It is used by one thread at a time; the session's is the main one, and the library is not reentrant.
- **The renderer** only ever sees a `GridSnapshot` (cells with resolved colours, cursor, selections, block spans).
  Replacing CoreText with Metal is replacing this one piece.
- **RowLayout** decides where each row is drawn (gaps, bottom anchoring, hidden rows) and is the one place the hover's area and the block under the pointer are computed.
  The renderer paints with it, the view reads the pointer through it, and the host receives its rectangles, so the three never disagree.
  [Layout](layout.md) describes the result.

## The shell's lifecycle

- `start()` opens a pseudo-terminal (`posix_openpt`), sets its size, and forks a child that makes only async-signal-safe calls before `execve`, so nothing of the multithreaded app (locks, allocations) runs in it: its own session (`setsid`), the terminal as its controlling one (`TIOCSCTTY`), the terminal on 0, 1 and 2, every other descriptor of the app closed, every signal back to its default. `posix_spawn` cannot do this on macOS: it opens the terminal before `POSIX_SPAWN_SETSID` makes the session, so the shell has no controlling terminal and zsh no job control (tested). The master is close-on-exec, so later shells never inherit it and closing a pane hangs up its tty.
- Output is read by a dispatch source on the main queue, without blocking.
- The shell's end comes from a process source (its exit), not from the pty's EOF: a background job can keep the tty open long after the shell is gone.
  On exit the last output is read, the status collected without waiting, and `exitStatus` set.
- The master closes only once every dispatch source on it is cancelled, as GCD requires.
- `hangUp()`, or dropping the session, sends SIGHUP and hands the pid to `ChildReaper`, which collects the exit in the background, so no shell is left a zombie.

## The shell integration

`ShellIntegration` writes the hooks for the shell into `<shell.integrationDirectory>/<zsh|bash|fish>/`, and the shell is started so it loads them alongside the person's own startup files, as each shell allows.
Only a shell started without `shell.arguments` gets them: one started with the host's (a command pane, `-lc "claude"`) is a classic terminal, and nothing it runs inherits the token or our folders.

- **zsh** starts with `ZDOTDIR` pointing there. The `.zshenv` there hands `ZDOTDIR` back, loads the person's own `.zshenv`, then the hooks; their `.zprofile`, `.zshrc` and `.zlogin` load as usual. On the first prompt the hooks put themselves first in `precmd`, so `$?` is still the command's.
- **bash** starts with `--rcfile` pointing there. The rcfile loads what a login shell would (`/etc/profile`, then the first of `~/.bash_profile`, `~/.bash_login`, `~/.profile`), then the hooks: `_carrier_precmd` first and `_carrier_prompt` last in `PROMPT_COMMAND` (a string, or the array of bash 5.1), and a `DEBUG` trap for the command's start, which only takes the first command after a prompt (not `PROMPT_COMMAND`'s, not completion functions') and keeps a trap the person had. With bash-preexec loaded (atuin, some themes) the hooks join its `precmd_functions` and `preexec_functions` instead. Written for macOS's bash 3.2 and later; bash is then not a login shell (`logout` does not work, `exit` does), because the trick that keeps it one (`--posix` with `ENV`, Ghostty's) does nothing in bash 3.2.
- **fish** finds our folder first in `XDG_DATA_DIRS` and loads its `vendor_conf.d/carrier.fish` before the person's config. The script takes the folder back out of `XDG_DATA_DIRS` (or unsets it, if it was unset), hooks fish's own events (`fish_prompt`, `fish_preexec`, `fish_postexec`), and on the first prompt, after the config defined it, goes around `fish_prompt` and `fish_right_prompt`. fish's history file (`fish_history`, under `XDG_DATA_HOME`) is reported as `HISTFILE`.

The hooks send:

| Mark | When | Carries |
|---|---|---|
| OSC 133 A | the prompt starts | |
| OSC 133 B | typing starts (in `PS1`) | |
| OSC 133 C | the command starts | the command line, percent-encoded byte by byte |
| OSC 133 D | the command ended | the exit code |
| OSC 7 | every prompt | the folder, for other tools; with the hooks the terminal reads the folder from `PWD` below |
| OSC 6973 | every prompt, before A | `<token>;NAME=value` for each reported variable that changed, `PWD` included (see [context](context.md)) |
| OSC 6973 | the command starts, just before C | `<token>;CMD=<the command line, percent-encoded>`: what makes the block the shell's own |

Any program can print OSC 133 and OSC 7, so with the hooks only token-checked reports decide anything that matters: a block is the shell's (`CommandBlock.isReportedByShell`) only when `CMD` came right before its C, and only those go into the history or can run again; the folder git runs in is the `PWD` report's.
Without the hooks (no token), OSC 7 is taken, but only for this machine's host name.

Every zsh hook function starts with `emulate -L zsh`, so options from the person's dotfiles (`ksh_arrays`, `err_exit`) do not change how it runs.
The bash hooks read every variable with a default (`set -u` in a profile does not stop them), the `DEBUG` trap always returns 0 (with `extdebug` a failing trap skips the command) and only counts at the top level (with `set -T` or `extdebug` it also runs inside functions), and `PROMPT_COMMAND` is joined with newlines (one ending in `;` or a comment stays valid) and put back in order on each prompt if something sourced later went before ours.
The command reported with the token is history's new entry, so it is the whole line as typed; a line history skips (a leading space with `ignorespace`, a repeat with `ignoredups`, history off) has no new entry and its block is not the shell's: it is neither remembered nor run again.
A command line over 2 KB is percent-encoded by `perl`, since bash's own loop slows down with the square of the length.

bash runs `PROMPT_COMMAND` between the lines of a command of several lines, without drawing a prompt.
So the bash hooks print D, OSC 7, the reports and A with the prompt itself (in `PS1`, needing `promptvars`, bash's default), not from `PROMPT_COMMAND`: between those lines nothing is printed, and the next line's C comes with no A before it.
A command from the native editor is sent once the shell drew its prompt (B), at most a second after its A: fish drops what arrives before (it is reading the terminal's answers to its queries then).
The engine takes a C with no A since the last C as the same command's next line (one block, every line in its command), and a second C where the cursor has not moved as the same mark twice (fish 4 marks its own commands too, and so does another terminal's integration someone sources).
On the first prompt zsh runs a copy of the precmd list taken before ours was set up, so a theme's precmd could run after `_carrier_prompt`; a one-shot `zle-line-init` hook applies it again and redraws the prompt.

The last `precmd` hook, `_carrier_prompt`, runs after the theme built its prompt and reads the session's style file (`<integrationDirectory>/<zsh|bash|fish>/style-<app pid>-<session id>`, which the session writes whenever `style` changes and removes on `hangUp()`; files of apps no longer running are removed when the hooks are installed). bash's `_carrier_prompt` and fish's wrapped `fish_prompt` read it the same way.
In the carrier style it sets `PS1` and `RPROMPT` aside and leaves only the B mark; in the classic style it gives them back.
That is only this shell's variables: the person's dotfiles are not touched.

## Blocks

At each mark the engine takes a tracked grid reference from the library: a pointer to a cell that follows it through scrolling, reflow and pruning.
A block is the rows from its prompt (A) to its end (D), with its output starting at C.
- A new A always re-anchors the prompt, so empty Enters stay out of the next block; the prompt left behind is remembered as empty, and the carrier style does not draw its row.
- Each block keeps the context the session had when its C arrived (`CommandBlock.context`): its header line.
- A C while the last block never got its D closes that block on the row above the new prompt, with no exit code.
- After ⌘K the shell redraws its prompt without a new A, so the session re-anchors it on the top row.
- When ⌘K or the scrollback limit drops a block's rows, its reference loses its value: the block stops being drawn and its anchors are pruned, so they are not kept or walked again.
- Copying a block's output uses the library's `select_output`, which knows the output's extent from the marks.

## The native input

With `style = .carrier` and a shell that reports its prompt:

1. `TerminalSession.inputState` (a pure function, tested) decides from position, phase, full screen, exit and foreground job whether the panel shows and whether the editor has the keys.
2. While the editor has them and is on screen, the live prompt's rows (from the last A down) are not drawn, and the newest row above them sits on the grid's bottom edge.
3. Keys go to `CommandEditor`; a click on the grid then typing still lands there.
4. Enter sends Ctrl+U (empty the shell's own line), the command as a paste (bracketed where the shell turned it on, which zsh does), and Return.
   zsh runs it as if typed; its echo goes to the hidden rows and becomes the block's header.
5. When C arrives the phase is `running`: the editor dims and the focus moves to the grid, so the program gets the keys; keys typed into the editor anyway are passed to the grid.
6. At the next prompt the focus comes back.
7. A full-screen program hides the panel and gets the whole pane.

Without the hooks (another shell, `ssh` to a machine without them) the phase stays `unknown` and the pane is a classic terminal.

## Known limits

- Tab completion is ours, not zsh's (the native editor stands in for zsh's line editor): no completions from zsh plugins or per-program options, and only at the end of the line.
- A theme that rebuilds `PS1` on every prompt (Powerlevel10k, Starship) can drop the B mark; not tested.
- bash with our hooks is not a login shell (see above).
- No Kitty graphics.
- A URL wrapped onto the next row is detected only on the part in the clicked row (OSC 8 links are not affected).
- With large spacing and a full screen, the top row can be cut in half by the top edge.
- `renderPNG` lays blocks out from the top, not anchored to the bottom as the carrier style does on screen.

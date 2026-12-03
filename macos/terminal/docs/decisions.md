# Decisions

Why the package is the way it is: each choice that was not the obvious one, what was tried, and what would make it change.
The how is in [architecture](architecture.md); this is the why.

## The terminal

**libghostty-vt plus our own UI, instead of Ghostty's whole surface.**
Carrier embedded a Ghostty surface, which drew and handled input itself: blocks, a native command line and Carrier's look could not be added to it.
libghostty-vt is only the parser and the screen state; everything on screen is ours.
It is a full replacement: the two were never linked together.

**One configuration value, applied live.**
`TerminalConfiguration` holds every setting; assigning `session.configuration` applies it (except `shell`, fixed when the session starts).
Every value that changes how a pane looks is a setting, with a public range, a default equal to the value it replaced and a clamp in `validated()`.
What is not a setting lives in `FixedStyle`, in one place: internal timings, limits, and the amount "Thicken font" means; [layout](layout.md#what-is-not-a-setting) says why each stays.

**The lab uses only the public API.**
`TerminalLab` is built like Carrier is: anything it cannot do is a gap in the API, not in the lab.

## Starting the shell

**fork with an async-signal-safe child, not `posix_spawn`.**
`posix_spawn` on macOS opens the terminal before `POSIX_SPAWN_SETSID` makes the new session, so the shell had no controlling terminal and zsh no job control: no Ctrl+Z, and no way to see that `less` is in the foreground (the self-test caught it).
The child makes only calls that are safe after `fork` in a multithreaded app (`setsid`, `TIOCSCTTY`, `dup2`, closing every other descriptor, signals back to default, `execve`), as Ghostty and WezTerm do.
The alternative, a small helper binary that does the same and that Carrier would bundle, buys nothing more.

**Hooks only for the person's own shell.**
A shell started with `shell.arguments` (a command pane: `-lc "claude"`) gets no hooks: it is a classic terminal, and nothing it runs inherits the session's token or our folders.
The review found a token leaking to command panes before this rule.

## The shell hooks

**zsh through `ZDOTDIR`.**
Our `.zshenv` hands `ZDOTDIR` back and loads the person's files, so nothing of theirs is skipped.

**bash through `--rcfile`, which makes it not a login shell.**
Ghostty's trick (`--posix` with `ENV`, which keeps a login shell) does nothing in macOS's bash 3.2: tried, `ENV` is never read.
`--rcfile` works in every bash; our rcfile loads what a login shell would (`/etc/profile`, then the first of `~/.bash_profile`, `~/.bash_login`, `~/.profile`).
The price: `logout` does not work (`exit` does), and `shopt login_shell` is off.

**fish through `XDG_DATA_DIRS`.**
fish loads `vendor_conf.d` scripts from its data directories before the person's config; our folder goes first and the script takes it back out at once.

**bash 3.2 has no `preexec`: a `DEBUG` trap, or bash-preexec when it is there.**
`PS0` (bash 4.4) and `PROMPT_COMMAND` arrays (5.1) are missing in 3.2.
The trap takes only the first command after a prompt, only at the top level (with `set -T`, `extdebug` it also runs inside functions), and keeps a trap the person had.
`PROMPT_COMMAND` is joined with newlines, not `;` (the history-sharing snippet ends in `; `, and a comment would swallow ours), and put back in order on each prompt (direnv or a profile read twice can prepend to it).

**bash prints its marks inside the prompt.**
bash runs `PROMPT_COMMAND` between the lines of a command of several lines without drawing a prompt.
Marks printed from `PROMPT_COMMAND` split such a command into broken blocks; printed from `PS1` they only go out when a prompt is drawn.

## Trust

**Only the shell's token-signed reports decide anything.**
Any output can print OSC 133 or OSC 7, so a program could fake a command (which would land in the history and in Run Again) or a folder (where git runs: a planted repository's `fsmonitor` runs code).
Each session gets a random token; the hooks keep it out of the environment and sign the command (`CMD`) and the folder (`PWD`) with it (OSC 6973).
A block is the shell's (`isReportedByShell`) only with its signed `CMD`; without hooks, OSC 7 counts only for this machine's host name; git runs with `core.fsmonitor=false`.

**bash: a line history skipped is not trusted.**
The signed command is history's new entry, the whole line as typed.
A line history skips (a leading space with `ignorespace`, a repeat, history off) has no new entry, and what bash is about to run may be only part of it: its block shows it but is not the shell's, so it is not remembered and cannot run again.
The review found an older entry being signed for such a line before this.

**The engine tells repeated marks from new lines.**
fish 4 marks its own prompts and commands, and so can another terminal's integration someone sources.
A second C where the cursor has not moved, for the same command, is the same mark; a C with no prompt since the last is the same command's next line (bash).

## The command line

**Ours, not the shell's line editor.**
The native editor stands in for zsh's, bash's and fish's: it is a macOS text view, so selection, IME, undo and accessibility come from the system.
The price: Tab completion is ours (paths, commands, git), not the shell's plugins.

**A command is sent once the shell drew its prompt (B), at most a second after A.**
fish drops what arrives before it draws its prompt (it is reading the terminal's answers to its queries then); zsh and bash keep it.

**History is recorded when a command finishes, and only the shell's.**
A command of several lines grows a line at a time while it runs (bash); one recorded at its start would be cut.

## Preview

**The preview is the package's own renderer over a real engine, not a copy of the look.**
A preview that redrew the look separately would drift from a pane; this one feeds a fake transcript (with the shell's own marks, so blocks exist) to a `TerminalEngine` and draws it with `GridRenderer`, `PaneLayout` and the views a pane uses, extracted where they were private (`FindBarRow`, `BlockBar.placed`, `ChipContent`, `PaneLayout.blockFrame`).
The layout is a value so tests prove what is on screen without a window; the drawing itself is checked by looking at the lab's Previews.
Each scene is drawn in its own style, so `style` is never a look setting of a scene; the cursor is a still picture, so the blink is never shown.

## Safety

**Programs may write the clipboard, never read it; a pane in the background asks.**
Reading is the dangerous half (a program takes what was copied last): no terminal allows it without asking, and we never do.
Writing is how nvim and tmux copy, over ssh too, so `allow` is the default as in Ghostty; but copying is something done in the pane in use, so a pane without the keys asks even under `allow`.
`ask` and `deny` are there for whoever wants them (Carrier's Settings).

**A paste that would run something asks.**
Line breaks pasted into a program that did not ask for bracketed paste run as Return, so a poisoned clipboard could run commands; Ghostty's `clipboard-paste-protection` does the same.
Pasting into the native editor never runs anything, and never asks.

**Secure Keyboard Entry while a password is read.**
A program reading a password turns the echo off but still reads whole lines (`sudo`, `ssh`); line editors turn the echo off too but read key by key.
It is one switch for the whole app, kept balanced across panes, and let go when a pane loses the keys or ends.

## Drawing

**Translucency is the terminal's and the host's.**
`backgroundOpacity` makes the pane (grid, command line, pinned bar, hover) see-through; the glass behind is the host's (Carrier's card; the lab draws one for testing).
Rows under the pinned bar are not drawn, so the bar needs no solid fill.

**Synchronized output holds the last whole frame.**
While a program holds the screen (mode 2026), anything else that redraws (the cursor's blink, a hover) draws the last whole frame; a hold never let go of ends after a second.

**Find goes a step at a time.**
Ghostty's search over a 10 MB scrollback would hold the main thread; each step works about 4 ms and the window draws in between.

**⌘↑/⌘↓ use our blocks, not libghostty's prompt jump.**
libghostty's counts every prompt, including the empty ones of a bare Enter that the carrier style does not draw, so the jump would seem not to move.

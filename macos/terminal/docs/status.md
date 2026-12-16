# Status

Where the package stands: what is done and how it was checked, what to try by hand, and what is left.
Written for whoever changes the package or the way Carrier uses it.

## Done

| Area | What | Checked by |
|---|---|---|
| Grid | Rendering (true colour, ligatures, fallback fonts, bold and italic faces, minimum contrast, translucency), selection, links, IME and dead keys, mouse, bracketed paste, Kitty keyboard, focus reports, synchronized output | Tests; self-test PNGs in `.run/` |
| Shell | pty and start (fork, controlling tty, job control), resize, hang-up, exit status, environment scrubbing | `ProcessTests`, `ForegroundTests` |
| Hooks | zsh, bash 3.2, fish 4: blocks, exit codes, folder, context reports, the carrier and classic styles, commands of several lines | `BashIntegrationTests`, `FishIntegrationTests`, the self-test in each shell |
| Blocks | Headers, dividers, status bars, hover, pinned command, folding, actions through the host | `BlockTests`, `RowLayoutTests`, `PinnedCommandTests` |
| Command line | Native editor, history (↑/↓, Ctrl+R), autosuggestions, Tab completion, context chips | `CommandHistoryTests`, `CompleterTests`, self-test |
| Basics | Find (⌘F, incremental), scrollbar, right-click menu, keyboard scrolling, selecting past the edge, zoom, bell, file drops | `TerminalBasicsTests`, `ViewChromeTests` |
| Safety | Token-signed reports, clipboard policy, paste protection, Secure Keyboard Entry | `TrustTests`, `TerminalBasicsTests` |
| Previews | `TerminalPreview`: nine scenes and the simulations drawn from a configuration with no session, the layout as a value, one test per look setting | `TerminalPreviewLayoutTests`, `TerminalPreviewSettingsTests`; the lab's Previews button for the drawing |
| For Carrier | Sidebar signals, settings mapped, command panes, every callback a host needs | [carrier-integration](carrier-integration.md) |

Automated: `swift test --no-parallel` (290 tests) and `TerminalLab --selftest` in zsh, bash and fish (48 checks each) all pass.
Two reviews by a separate agent were run over the code; what they found is fixed, except what is listed under Open below.

## Try by hand

What the tests cannot see; run `swift run -c release TerminalLab` and check:

- Translucency: Settings → Colours → Background below 100 %: grid, command line, pinned bar and hover all see-through.
- Dead keys and IME inside Claude Code or vim (´ then a; a Japanese input source).
- ⌘-click on a link; right click on a link (Open Link, Copy Link) and elsewhere.
- ⌘F with a long scrollback: the count grows with "…", typing stays smooth.
- ⌘↑/⌘↓ between commands; ⇧Page Up; dragging a selection above the pane.
- Pasting two lines into `cat`: it asks. Pasting at the prompt: it does not.
- `sudo -k; sudo ls`: a lock shows in the command line while the password is asked.
- A program copying from a pane in the background: `sleep 3; printf '\e]52;c;%s\a' $(printf hi | base64)`, then switch panes; it asks.
- `printf '\a'` with each bell setting.
- Claude Code: no flicker while it redraws (synchronized output).
- Each shell: Settings → Shell for new panes, ⌘T.

## Not tested yet

- bash 5 (only macOS's 3.2 was on the machine).
- Prompt themes that rebuild the prompt every time: Powerlevel10k, Starship, oh-my-bash.
- The Kitty keyboard with a real program (nvim with it on); the encoder follows the program's mode.
- Long daily use inside Carrier.

## Open

Known and left for later, from the reviews:

- Output that prints a forged OSC 133 A during a command of several lines can split its block in two (the trust is not affected: the halves keep their own).
- bash: the person's own `PROMPT_COMMAND` no longer sees `PIPESTATUS` (ours runs first).
- Kitty clipboard protocol (OSC 5522) under `ask`: the program is told "done" before the person decides. OSC 52, which nvim and tmux use, has no answer.

The limits by design are in [architecture](architecture.md#known-limits).

## Next, when wanted

- Kitty graphics (images in the terminal).
- VoiceOver over the grid.
- Tab completion in the middle of the line; completions from zsh plugins.
- Syntax highlighting in the command line.
- Selecting and navigating blocks with the keyboard.

# Context chips

The row above the command line that tells where you are: node's version, the folder, the git branch and its changes, the time.
Which chips show, and in what order, is `configuration.input.chips`; a chip with nothing to show hides itself.
The same list orders each block's header line in the carrier style, from the values the command started with (`BlockHeaderText`).

```
[⬡ v26.12.0] [▭ ~/DG-Projects/activity-craft] [⑂ release/2.12.1] [± 0] [04:20 pm]
```

## The chips

| Chip | Shows | Comes from | Colour (theme) | Hidden when |
|---|---|---|---|---|
| `nodeVersion` | `v26.12.0` | `node --version`, found and run with the shell's PATH | ANSI 2, green | no `node` on the shell's PATH |
| `directory` | `~/DG-Projects/activity-craft` | the hooks' `PWD` report (OSC 7 without hooks) | ANSI 6, cyan | the shell never reported a folder |
| `gitBranch` | the branch, or the short commit when detached | `git status --porcelain=v2 --branch` | ANSI 2, green | not inside a repository |
| `gitChanges` | `± 3`: files changed, staged or untracked | the same `git status` | foreground, dimmed at 0; ANSI 3, yellow, above | not inside a repository |
| `time` | the system's short time | the clock, every minute | ANSI 1, red | never |

## How it works

Four parts, one job each:

| Part | File | Job |
|---|---|---|
| The report | `Shell/ShellContext.swift`, the hook in `Shell/ShellIntegration.swift` | The shell tells us its variables. |
| The sources | `Context/ContextSource.swift`, `GitStatus.swift`, `ProcessRunner.swift` | They read a value from the system (git, node). |
| The probe | `Context/ContextProbe.swift` | Runs the sources in the background, one read at a time. |
| The view | `Views/ContextChipsView.swift` | Decides each chip's text, icon and colour. |

1. **The shell reports its variables.**
   On every prompt our shell hooks send `ESC ] 6973 ; <token> ; NAME=value BEL` for the variables in `ShellContext.variables` (PATH, VIRTUAL_ENV, CONDA_DEFAULT_ENV, AWS_PROFILE, KUBECONFIG, HISTFILE for the editor's history and PWD for the folder), and only those that changed.
   The engine keeps them in `engine.shellVariables`.
   The shell's own PATH is what matters: nvm, asdf or a virtualenv change it per folder, and the app's PATH knows nothing of that.
2. **The session asks for a read** when what the chips depend on changed: the folder, a reported variable, or a command that finished (it may have committed or switched branches).
3. **The probe runs the sources** the configured chips need, on a background queue, one read at a time.
   Requests that arrive during a read are merged into one more read, and the result of a request already superseded is dropped.
4. **The sources read the values**:
   - `NodeVersionSource` finds `node` on the shell's PATH and runs `--version`, cached per binary and its modification date, so a prompt in the same folder runs nothing.
   - `GitStatusSource` runs one `git status` without taking git's optional locks.
     It skips macOS's `/usr/bin/git` stub when the developer tools are missing, because that stub opens an install dialog.
   - Every program has a 2-second limit and is stopped past it.
5. **The session publishes `session.context`** (`PromptContext`: `nodeVersion`, `git`), and the view redraws.

`ContextChipsView` is the default look, the same as Warp's.
A host can draw its own from `session.context`, `session.workingDirectory` and `configuration.input.chips`.

## Trust

Any program can print an OSC, so a report is taken only when all of these hold:

- **It carries the session's token.** That is 16 bytes from the system's secure random generator.
  The hook moves the token out of the environment as it loads, so no command the shell runs inherits it.
- **No command is running.** The hooks report before the prompt, between a command's end and the next prompt.
  A variable printed while a command runs is ignored, token or not; only the command report (`CMD`) is taken then, with the token, since bash reports each line of a command of several lines as it starts it.
- **The variable is on the allowlist** and its value has no control characters.

So a `cat` of a hostile file cannot change the PATH the app runs `node` or `git` with, nor the folder: with the hooks the folder is the token-checked `PWD` report, not OSC 7, which any output can print.
git also runs with `core.fsmonitor=false`, since a repository's config can name an fsmonitor program.

## Adding a chip

1. **The case**: `ContextChip` in `Context/ContextChip.swift`. Decide whether it belongs in `defaultOrder`.
2. **Its value**: a field in `PromptContext`.
3. **Where the value comes from**, if it is not already known:
   - A shell variable: add it to `ShellContext.variables` and to the list in each hook's `_carrier_report` (`ShellIntegration.hooks` for zsh, `bashHooks`, `fishHooks`). The test `theHookReportsWithTheTokenAndKeepsItOutOfTheEnvironment` checks that every allowlisted name appears in each of the three scripts; it does not check the scripts report nothing more, so keep the lists the same.
   - A program or a file: a `ContextSource` that answers for the chip, added to the list in `ContextProbe.init`. Use `ProcessRunner` so it gets the time limit.
4. **Its look**: the chip's case in `ContextChipsView.content(of:now:)` (text, SF Symbol, theme colour, tooltip), and its title in the host's settings screen (`ChipList.title` in the lab).
5. **Its row** in the table above, and a test in `Tests/CarrierTerminalTests/ContextTests.swift`.

A saved configuration that lists a chip this build does not know skips it and keeps the rest in order, so a newer file still reads in an older build.

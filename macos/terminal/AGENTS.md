# carrier-terminal (`macos/terminal`)

Carrier's own terminal, as a Swift package: libghostty-vt underneath, our rendering, input, blocks and native command line on top.
Read [README.md](README.md) first, then [docs/status.md](docs/status.md) for where the work stands and [docs/decisions.md](docs/decisions.md) for why it is built this way.

## Working rules

- **One configuration**: every setting lives in `TerminalConfiguration` (`Sources/CarrierTerminal/Configuration/Configuration.swift`), decoded key by key and clamped in `validated()`. A value that changes how the pane looks is a setting, never a literal in a view or the renderer; one that is not (a timing, a limit) goes in `FixedStyle`, never inline. A new setting updates [docs/configuration.md](docs/configuration.md).
- **One job per folder** under `Sources/CarrierTerminal` (the table is in the README).
- **Native macOS pieces**: system controls, alerts, scrollers and text views, not drawn look-alikes.
- **Two styles**: every change works in `carrier` and in `classic`.
- **The lab uses only the public API**: if `TerminalLab` cannot do something, the API is missing it.
- **Trust**: only token-signed reports from our hooks decide anything (a block's command, the folder git runs in). Never act on what a program's output says without it.
- **Each change** comes with a test and updates its doc in `docs/` in the same step; [docs/status.md](docs/status.md) and [docs/decisions.md](docs/decisions.md) stay current.
- All content (code, docs, tests, strings) is in English; new or edited prose has one sentence per line.
- The package lives in this repository at `macos/terminal`: `Vendor/`, `.build/`, `.run/` and `.swiftpm/` are generated and never committed; CI runs `./fetch-vt.sh`, `swift test --no-parallel` and the self-test (the `macos-26` job in `.github/workflows/_macos.yml`).

## Commands

```sh
cd macos/terminal                                              # every command below runs from here
./fetch-vt.sh                                                  # once: libghostty-vt into Vendor/ (fetches again when its headers are missing)
scripts/check-fetch-vt.sh                                      # proves fetch-vt.sh over a throwaway copy
swift test --no-parallel --scratch-path .build/out             # every test, one at a time (parallel, the font service can stall them all)
swift build -c release --scratch-path .build/out               # the lab: .build/out/release/TerminalLab
.build/out/release/TerminalLab --selftest                      # a real zsh, no window
LAB_SHELL=/bin/bash .build/out/release/TerminalLab --selftest  # the same in bash or fish
```

Launch the lab from `.build/out/release/TerminalLab`: an older binary in `.build/out/Products/Release` once made a relaunch show stale code.
The fish tests skip themselves where fish is not installed.

## Do not hurt the Carrier you are running on

A Carrier may be running on this machine.
Never kill a process found by name (`pkill -f`, `pgrep | kill`): kill only a PID you started.
Never run anything against `~/.carrier`.
The self-test keeps its shell history in `.run/`, not in the person's own: bash gets `HISTFILE`, zsh a `ZDOTDIR` of the lab's own (macOS's `/etc/zshrc` overwrites `HISTFILE`), and the self-test fails if the shell reports a history file outside `.run/`.
When you run it on your own machine, point `HOME` at a throwaway folder as a second guard.
Every test and script deletes its temporary files, even on failure.
Once your task is committed and pushed, delete your own worktree's `.build` (and `macos/.build`), never another session's.

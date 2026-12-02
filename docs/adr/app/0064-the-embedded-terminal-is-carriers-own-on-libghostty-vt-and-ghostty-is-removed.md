# 0064 - The embedded terminal is Carrier's own, on libghostty-vt, and Ghostty's surface is removed

- Status: accepted; supersedes [0027](0027-embedded-terminal-runs-in-process-with-ghosttykit.md), and the drawer of [0028](0028-epic-continue-in-terminal-runs-in-embedded-ghostty-drawer.md) now runs on this terminal
- Date: 2026-12-01

## Context

[0027](0027-embedded-terminal-runs-in-process-with-ghosttykit.md) chose GhosttyKit (`libghostty-spm`) for the terminal inside `Carrier.app`: Ghostty's whole surface does the pty, the parsing, the input and the drawing, and Carrier keeps the domain around it (owners, tabs, split trees, settings).
That makes the terminal Ghostty's: what it looks like, how its input line behaves and what it can show are Ghostty's to decide, and Carrier can only configure and host it.
Carrier's own terminal has since been built in a package, `CarrierTerminal`, with another agent: libghostty-vt only parses what programs print, and the rendering, the input, the blocks, the native command line and the settings are ours.
The person who owns Carrier wants that terminal in the app and wants to stop using Ghostty's: the reason is control over the terminal, not a defect found in Ghostty.

## Decision

We replace the Ghostty surface with `CarrierTerminal` completely, in one step and with no switch between the two: `libghostty-spm` leaves `macos/Package.swift`, and the two are never linked together.
The package lives in `macos/terminal/`, its own Swift package that `Carrier` depends on as a local package, and `macos/` itself stays as it is.
The package follows the app's version criterion (tools 6.2, macOS 26, Swift 5 language mode), so there is one Swift and one floor to keep.
Its one binary dependency, libghostty-vt, is not committed: `fetch-vt.sh` downloads it and checks its sha256, and the app's build script and CI run it first.
The domain in `CarrierCore` (owners, tabs, the split tree, `terminals.json`) does not change; only the AppKit runtime that held a Ghostty surface per pane holds a `TerminalSession` per pane.
Every setting of the package is a preference of the app and has a place in Settings › Terminal, so the person can change all of it.
Two are the app's alone and are not preferences: `shell.arguments` (a command pane's `-lc`, which the package needs empty to install the hooks) and `shell.integrationDirectory` (the folder the app keeps for the hooks; the Shell integration preference chooses whether it is used).
The bottom-anchored prompt (`pinPromptToBottom` and its `ZDOTDIR` shim) goes, since the native command line of the `carrier` style does that job, and it goes without a migration.

## Alternatives considered

Keep Ghostty and add blocks and a native input line around its surface.
Rejected: the surface draws and takes input itself, so there is nothing to put a block or a command line into; this is the reason the package exists.

Put the new terminal behind a preference and keep Ghostty until it has been used for a while.
Rejected by the owner: two terminals to keep alive and two sets of docs and tests, for one person who will use the new one from the first release; a bad version is fixed with the next one.

Keep the package in its own repository and pull it in as a remote dependency.
Rejected: it is changed together with the app, and a version pin between two repositories would make each of those changes two pull requests.

Move the app to `macos/carrier/` so that the package sits beside it as `macos/terminal/`.
Not done here: it renames the folder that `build-app.sh`, `check-app.sh`, CI and well over a hundred references in the docs point at, and gives the terminal nothing; it can be its own change.

## Consequences

Carrier owns the terminal end to end and can change its look, its input and its blocks without waiting on anyone, and also owns its bugs: bash 5, prompt themes that rebuild the prompt (Powerlevel10k, Starship) and the Kitty keyboard with a real program are not tested yet, and the first release is where they are found.
The app updates itself with Sparkle, so a release with a broken terminal reaches the installed Carrier and is fixed by the next release.
The build needs the network once to fetch libghostty-vt, and `THIRD-PARTY-NOTICES.md` names libghostty-vt instead of `libghostty-spm`.
The panes that run a command (Continue in Terminal, `pnpm dev`) stay classic terminals without blocks or the native command line, because a shell started with arguments gets no hooks.

# Carrier's own terminal replaces Ghostty in the app

Status: implemented (unreleased)

## Problem

The terminal inside `Carrier.app` is Ghostty's: a `GhosttyKit` surface per pane draws itself, takes its own input and decides what a terminal can show ([0027](../adr/app/0027-embedded-terminal-runs-in-process-with-ghosttykit.md)).
Carrier hosts it and configures it, and that is all it can do, so its look, its input line and what a command looks like on screen are not Carrier's to design.
The owner of Carrier, who is its only known user, built a terminal of their own with another agent, `carrier-terminal`, and wants it to be the terminal of the app and to stop using Ghostty's.
The reason is control, not a defect: it is their implementation, and the one they want to keep improving.
It is done when the app has no Ghostty in it, every terminal in the app (standalone, session drawer, epic drawer, Continue in Terminal) runs on `CarrierTerminal`, and the owner has used a release of it as their terminal.

## Solution

A complete replacement in one epic, with no switch between the two terminals and no period where both are linked: `libghostty-spm` leaves `macos/Package.swift` and the package comes in as a local dependency ([0064](../adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md)).

**The package comes in at `macos/terminal/`** and the app stays where it is.
It brings its own docs, tests and lab (`TerminalLab`); its `AGENTS.md` loses "No git repository for now"; its `.build/`, `Vendor/` and `.run/` stay out of git as its own `.gitignore` already says.
Its `Package.swift` takes the app's version criterion: `swift-tools-version:6.2`, `.macOS(.v26)` and `swiftLanguageModes: [.v5]` (it said 5.10 and macOS 14), so the package and the app build with one Swift and one floor; moving both to the Swift 6 language mode is a separate change.
libghostty-vt is not committed: `fetch-vt.sh` downloads it with its sha256 checked, and `build-app.sh`, `scripts/check-app.sh`, `release.yml`, `macos-bundle.yml` and `_macos.yml` run it before they build.
Its xcframework carries arm64 and x86_64, so the Intel build of [0051](../adr/release/0051-the-app-also-ships-as-an-intel-build-with-its-own-zip-and-feed.md) is covered.
`_macos.yml` also runs the package's own `swift test` after it, on the same `macos-26` runner (zsh and bash are there; the fish tests skip themselves).
The structure rules of `check-structure.sh` read only the app's `Sources/`, so the package is under its own rules, those of its `AGENTS.md`.

**What changes in the app is the AppKit runtime and only that.**
`CarrierCore`'s owners, tabs, split tree and `terminals.json` stay as they are, and `CarrierCore` does not import the package.
The files that held a Ghostty surface per pane (`TerminalHost`, `TerminalStore{Surfaces,Builders,Closing,Workspace}`, `TerminalAppearance`, `CarrierTerminalView`, `TerminalProcessInspecting` and the Ghostty use in `TerminalTabView`) hold one `TerminalSession` per pane, kept by the store under its `paneId` as the surface was, and shown with `TerminalPane(session:)` and `.id(session.id)`.
The map of each piece the app takes from Ghostty and where it is in the package is `macos/terminal/docs/carrier-integration.md`; it is the starting point and is kept true.
Sidebar rows, the close confirmation and the status of a pane read the session: `blocks.last` for the exit code and duration, `title` and `workingDirectory`, `signals` for bell and notification, `hasForegroundJob` and `foregroundProcess`, and `ttyName` for the process sampler the sidebar already has.
A shell is started with `shell.integrationDirectory` at `<Carrier folder>/app/cache/terminal-shell`, the Claude session variables scrubbed with `shell.unsetEnvironment` and `CLAUDE_CONFIG_DIR` given back with `shell.environment`, and the person's login shell as `shell.path` unless the Settings page names another.
The package sets `TERM=xterm-256color`, so the terminfo and shell-integration bundle that came with Ghostty (`GhosttyKit_GhosttyTerminal.bundle`) is no longer copied into the app or checked.
The notices name libghostty-vt (MIT, Ghostty's copyright) where they named `libghostty-spm`.

**A pane that runs a command stays a classic terminal** by the package's own rule, so Continue in Terminal, `pnpm dev` and the epic drawer keep the rules of [0028](../adr/app/0028-epic-continue-in-terminal-runs-in-embedded-ghostty-drawer.md): close on a clean exit, hold on a failure with Return to close, `127` for a program that was not found, and one tab per resumed session.

**Settings › Terminal offers every setting of the package a person can choose**, not only the ones Carrier has today: the style (`carrier` or `classic`), appearance, blocks, input, behaviour and the shell program, about forty in all, next to the ones that are the app's own (inactive-pane dimming, focus follows mouse, close confirmation).
The rest of the package's `shell` group is set by the app for each pane and is not a preference: `arguments` (a command pane), `workingDirectory` (the tab's folder), `integrationDirectory` (the app's cache), `environment` and `unsetEnvironment` (the Claude variables); the theme's colours and `backgroundOpacity` come from the app's themes and Translucent windows.

*Note, 2026-12-02 (the last Settings slice, #1716): the paragraph above is history; what is true now is that only `arguments` and `integrationDirectory` stay the app's.*
*`backgroundOpacity` is the Opacity row (`terminal.opacity`, which follows Translucent windows until it is set), `workingDirectory` is the Start folder row (used only by a terminal with no folder to inherit), `environment` and `unsetEnvironment` are the Environment and Removed variables rows (the person's lines go under the app's own, and the removed ones are added to the app's), and a Shell integration switch chooses whether a new pane of the person's shell gets the hooks, so with it off the pane is classic.*
*The theme's colours became preferences in the slice before.*
Each is a preference declared in `design/preferences.json` with its key, type, default and Settings page, which `pnpm design` writes into the app, and its words are copy keys in English and Spanish.
The defaults are the package's: a test compares them with `TerminalConfiguration()`, so the two cannot drift.
The mapping from the preferences to a `TerminalConfiguration` lives in `Carrier/Platform`, and changes apply live except the shell, which applies to new panes.
The theme gallery keeps feeding the package's theme, so the twenty themes and "Same as app" work as they do.
The preview on that page stays the SwiftUI mock it is, with `pinPromptToBottom` gone from it, and shows what a mock can (theme, colours, padding, type, cursor); the settings it cannot show have no preview.
That mock was later replaced by the live previews of [terminal-settings-by-type](terminal-settings-by-type.md), drawn by the package from the configuration the panes get.

**The bottom-anchored prompt goes**: `pinPromptToBottom`, `TerminalZshBottomPromptShim`, its tests and the `zsh-bottom-prompt` folder are deleted with no migration, since the `carrier` style's native command line does that job.
`⌘K` is `clearScreen()`.

**Delivery.**
The work is one epic with as many slices as it takes and one integration PR for the owner to review.
The owner triggers the release by hand once it is merged, and it goes out through the normal Sparkle feed ([0022](../adr/release/0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md)): the owner tests the new terminal in it, and a fault is fixed by the next release.

What lost, and why (the record is in [0064](../adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md)):

- Keeping Ghostty and adding blocks and a command line around its surface: its surface draws and takes input itself, so there is nowhere to put them.
- A preference that switches between the two terminals: two terminals to keep, test and document, for one person who will use the new one from its first release.
- The package in its own repository, pulled in by a version: it changes together with the app, and each change would be two pull requests.
- Moving the app to `macos/carrier/` to sit beside `macos/terminal/`: it renames the folder behind the build scripts, CI and well over a hundred references, and gives the terminal nothing.

## Scope

1. The package is in the repo at `macos/terminal/` without `Vendor/`, `.build/` or `.run/`, declares tools 6.2, macOS 26 and Swift 5 language mode like the app, and `fetch-vt.sh` then `swift test` there passes.
2. CI runs `fetch-vt.sh` and the package's tests on every macOS job that needs them, and the bundle and release workflows fetch libghostty-vt before they build.
3. `macos/Package.swift` depends on the local package and no longer on `libghostty-spm`, and `Package.resolved` has no Ghostty in it.
4. A standalone terminal opens the person's shell in the `carrier` style, takes typing, resizes with its pane and shows blocks and the native command line.
5. Closing a pane hangs its shell up, and a shell that ends closes its pane; a pane that runs a command closes on exit 0 and holds on a failure, with 127 for a program that was not found.
6. Closing a pane, tab, terminal or the app asks first when a foreground job runs and the close confirmation is on, using the session's foreground job and the sampler by tty.
7. The sidebar rows, tooltips and terminal list show a pane's title, folder, last command's exit code and duration, running state, bell and notification from the session.
8. Each of the twenty themes, in light and dark, and Translucent windows, cursor, typography, padding and minimum contrast reach the terminal and change live.
9. Copy on select, scrollback, Option as Alt, inactive-pane dimming and focus follows mouse work.
10. `⌘K`, `⌘F`, `⌘G`, zoom, new pane, split, move and the other terminal shortcuts of the menu work on the new terminal.
11. The session drawer, the epic drawer and Continue in Terminal run on the new terminal with the rules of 0028, and a resumed session is never opened twice.
12. Settings › Terminal lists every package setting a person can choose, each one changes the terminal live (the shell program for new panes), the ones the app sets per pane are named and are not preferences, and the English and Spanish words are copy keys.
13. The settings' defaults equal the package's, and `pnpm design:check` passes.
14. The Settings preview no longer takes a bottom-prompt value and still follows the theme, type, padding and cursor.
15. `pinPromptToBottom`, the ZDOTDIR shim, its folder and its tests no longer exist.
16. No file imports `GhosttyTerminal`, `libghostty-spm` is gone from the package, the dev build and the release build, `build-app.sh` and `check-app.sh` check the new bundle, and the notices name libghostty-vt.
17. The arm64 and the Intel bundles both build and pass `check-app.sh`.
18. `docs/macos/terminal.md`, `docs/ui.md` if a piece changes, the package's `AGENTS.md` and README, the glossary entry of Terminal pane, the status of `embedded-terminal-core` in the specs index and the CHANGELOG say what is true now.

## Decisions

**Architecture** is [0064](../adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md): a local package at `macos/terminal/`, a session per pane, no switch, libghostty-vt fetched and not committed, every setting in Settings.

**One version criterion for the app and the package.**
The package's `Package.swift` matches `macos/Package.swift` (tools 6.2, macOS 26, Swift 5 language mode), its docs say so (the README's "Needs macOS 14", the integration doc's "swift-tools-version 5.10, macOS 14"), and a change of the app's version is a change of the package's in the same step.
The package's code is not rewritten for it: the change is the manifest and whatever the compiler asks for at tools 6.2.

**`CarrierCore` stays free of the package.**
The pure rules (owners, tabs, split tree, persistence, `TerminalSettings`' keys and defaults) stay there and keep their tests; `Carrier/Platform` maps `TerminalSettings` and the theme profile to `TerminalConfiguration`.

**The preferences are the package's settings, one each.**
A key is `terminal.<group>.<name>` after the section of `TerminalConfiguration` it belongs to, with the type and default the package has; a stored `terminal.theme`, font and the existing keys keep their names so no stored value is lost.

**A gap in the package is fixed in the package.**
When wiring a pane shows that the API lacks something the app needs, the change is made in `macos/terminal/` with its test and its doc in the same step, as its `AGENTS.md` asks, and the app uses the public API only.

**Testing seams, per story:**

- Stories 1 and 2: the package's own `swift test` in `macos/terminal/`, run by CI; its engine tests and its real zsh and bash sessions.
- Stories 3, 16 and 17: `scripts/check-app.sh` and `macos-bundle.yml` (both architectures) and `ThirdPartyNoticesTests`, which now name libghostty-vt; nothing else can see a bundle.
- Stories 4 to 7 and 9: `CarrierTerminalStoreTests` through the store, with the existing `FakeProcessInspector` and real sessions that run `/bin/sh -c` as command panes (exit 0, exit 3, a missing program), which need no shell hooks and finish at once; the sidebar's rows and tooltips through the pure functions that already build them.
- Story 8: a pure test of the mapper from `TerminalAppearanceProfile` to `TerminalConfiguration`, for the twenty themes in both schemes, translucency and the reduced-transparency case.
- Story 10: no automated test for the key bindings (they are AppKit events on the real window), covered by the package's tests for what the pane does with the key and by hand in the release.
- Story 11: the existing `embeddedResumeLaunch` and `WindowShellTests` stay; the drawer's close on exit 0, hold on failure and no second tab go through the store test above.
- Stories 12 to 14: `pnpm design:check` and `design/generate.test.ts` for the generated preferences and copy; a `CarrierTests` test that every key of `TerminalConfiguration` has a preference and that each default equals the package's; `TerminalSpanishTests` for the Spanish words; the Settings page itself is a view, checked by the `macos-ui-change` procedure with `--fixture` and `scripts/check-structure.sh`.
- Story 15: `grep` in `check-structure.sh` is not extended; the deleted tests and the compiler are the check.
- Story 18: no tests, prose; `pnpm design:check` for generated docs, and the changelog workflow.

## Out of scope

Moving the app into `macos/carrier/`.
A switch to go back to Ghostty, or keeping `libghostty-spm` in any form.
Migrating the stored `terminal.pinPromptToBottom` preference.
Features the package lists as not done yet: Kitty graphics, VoiceOver over the grid, Tab completion in the middle of the line, syntax highlighting in the command line, keyboard selection of blocks.
Fixing what the package lists as open (a forged OSC 133 splitting a block, bash's `PIPESTATUS` in the person's `PROMPT_COMMAND`, OSC 5522 under `ask`), unless the replacement makes one worse.
Making the terminal survive quitting the app (a detached pty daemon), which [0027](../adr/app/0027-embedded-terminal-runs-in-process-with-ghosttykit.md) already left out.
Testing bash 5, Powerlevel10k, Starship and oh-my-bash before the release: they are limits the docs name, and the release is how the owner finds out about their own shell.
A preview of the Settings page drawn by a real terminal session.

# Terminal sidebar: groups, pins, icons and a row that says what the terminal is doing

Status: spec

> **Superseded in part (2026-12-01, the Terminal list simplification):** a row no longer says what the terminal is doing (status line, Needs you for Claude, the dot and the lap on the icon, Done, failed), shows the git branch, a port, the ssh host or a pin mark, a group's header has no pills and there is no Mark as Unread. A row says its name and folder, what runs in it is its icon, and the hover card keeps the folder, program, last command, host and panes. Groups, pins, icons, templates, drag and drop, renaming and the tab and split rows stand as written. See `docs/macos/terminal.md` for what is true now.

## Problem

Diego runs many standalone terminals at once in the app (an agent, a build, a dev server, logs, a shell on a remote host), and the sidebar's `Terminal` section lists them as a flat list of rows that all look alike: a name and a path.
He cannot tell a terminal that waits for him from one that finished or failed, cannot tell what each one runs without opening it, cannot keep related terminals together, rename them cheaply, keep the important ones within reach or start the same set of terminals again tomorrow, and a shell on another host looks like a local one.
We know because he asked for it while using the app, and because the list today (`TerminalRows`, `TerminalSidebarView.swift`) has a name, a path and a close button and nothing else: no groups, no pin, no icons, no status, no process.
It is fixed when, with a dozen terminals open, he can say at a glance which one needs him, which finished while he was elsewhere, which one is remote and which one serves a port, and can reach the terminals he uses every day without hunting.

The terminal itself is not the subject: only the sidebar list of standalone terminals (`TerminalOwner.terminal`).
It was designed in an interactive HTML prototype kept at `docs/research/macos-app-design/explorations/terminal-sidebar.html` (it loads `shared.css` beside it), which is the reference for how every state looks; the research behind how each thing is known is in [command finished and agent waiting](../research/terminal-command-finished-and-agent-waiting.md), [git, ports and remote detection](../research/terminal-git-ports-and-remote-detection.md) and [state and reuse in the app](../research/terminal-sidebar-state-and-reuse-in-the-app.md).

## Solution

**Two sizes, Large and Small, and nothing else.**
Large is a tinted icon tile with two lines (the name, then what the terminal did and its git branch) and the splits as nested sub-rows.
Small is one line with a bare icon, the count of splits and a chevron, and the same sub-rows.
The person picks the size on the Terminal page of Settings (`TerminalTabView`), beside the other terminal preferences, and the list follows at once; there is no switch in the sidebar itself.
A collapsed rail, a divider-style grouping, a guide line down a group and a left indent for the rows of a group were tried and dropped: a group is shown by its header and a colour, and its rows are flush left like the loose ones.

**Groups.**
A terminal group is a named, coloured, collapsible header with a count and attention pills (needs you, failed, done) that stay visible when the group is folded.
Terminals are dragged onto a header or moved with a menu, taken out by dragging to the empty space or from the menu, and a group can be renamed, recoloured, reordered, ungrouped (its terminals kept) or closed with its terminals.
Groups are flat: no group holds another, because the indent that was dropped would come back and the drag rules would double.

**Rename and icons.**
A terminal, a tab, a split and a group are renamed in place (double-click, F2, the menu); empty goes back to the default name.
Every terminal and group can take one of the built-in icons, or Auto (the process icon for a terminal, the colour square for a group), or an uploaded image; a group and a loose terminal also pick a colour, from the same picker.
An uploaded image is validated at the boundary (PNG, JPEG, SVG or WebP, up to 1 MB), scaled to 64 px and stored by the app, and never read from its original path again.
A custom icon replaces the process icon in the tile; on a terminal with several splits the cluster of split icons stays and the custom icon is a small mark on it, so the number of splits is never lost.

**Tabs and splits are sub-rows.**
A terminal holds tabs and a tab holds splits.
A tab is one more nested level, drawn like a split: a terminal with one tab shows no tab row and its splits sit directly under it; with several tabs, each tab is a sub-row that opens on its own splits.
Opened, a split row shows its process, its path and its status, with its own rename and close, and clicking a row and clicking the split in the window follow each other.

**Pin.**
A terminal or a group is pinned from its menu and goes to a `Pinned` section at the top (terminals first, then groups), above the loose terminals, which sit under a `Terminals` label while anything is pinned.
A pinned terminal that is in a group stays in its group and also shows in `Pinned`, with a small pin mark on both rows, so a group never loses terminals by pinning one.
The pin works on a selection of several terminals at once.

**Status on every row, the way sessions already do it.**
The second line of a row says, in this order of weight, `Needs you` (orange), `✗ exit 1 · 3m` (red), `Done · 2m` (green), `Running · 12m` or `✓ swift build · 2m` for the last command that ended.
Done is the sessions' own unread resource and not a new badge: a command that ends in a terminal the person is not looking at turns the dot green, says Done in the place of the time, and the icon goes once round in green as `WorkingRing` does when a turn ends unread; opening the terminal marks it read, and `Mark as Unread` is in its menu (never offered for the open one).
In Small the status shows only when it matters (needs you, failed, done) and otherwise the line shows the git branch.
A group's pills count the terminals in each of those states.

**What the terminal is, at a glance.**
A git branch with a dot when the tree has changes and `↑n` for commits to push; a green `:3000` pill for a port the terminal serves, which opens `localhost` on click; for a shell on another host, a purple outline on the icon and a purple pill with the host, so a remote shell is never taken for a local one.
Hovering a row for half a second shows a tooltip with the full path, the process with its PID and how long it has run, the status, the git state, the last command with its exit code and duration, the ports, the host and the names of the splits.

**Duplicate and templates.**
`Duplicate` (terminal and split) opens another with the same folder, command and splits, right under the original.
A template is a named, coloured, iconed list of terminals (each with its splits, folders and commands) that starts a group in one step from `+` › New Group from Template; a group becomes a template with `Save as Template…` (the same name replaces it) and a template is deleted from `+`.
Starting a template asks once ("Start 3 terminals and run their commands?"), because a `claude` or a `pnpm dev` that starts by itself is a surprise; the question can go once it proves to be in the way.

**Where groups show.**
The `Terminal` home (`TerminalsHomeView`) lists the terminals with the same groups, pins and order as the sidebar, so one set of terminals is never in two orders.

**How each thing on a row is known.**
The end of a command and its exit code come from Ghostty: the pinned GhosttyKit has `GHOSTTY_ACTION_COMMAND_FINISHED` (exit code and duration, measured by Ghostty between the shell integration's marks) and the package already publishes it as `TerminalViewState.lastCommandExitCode` and `lastCommandDurationNanos`, which the app does not read yet.
There is no signal for a command that starts, so `Running · 12m` comes from the process sampler (the foreground process and its start time).
`Needs you` for Claude Code comes from polling `claude agents --json`, which lists the interactive sessions with pid, status (busy, waiting, idle) and what they wait for (a Claude Code left at a permission prompt was seen reporting `waiting` and `permission prompt` on every poll, and it answers in about 0.13 s); the pid is mapped to a terminal by the sampler's tty, and the shells the app spawns do not inherit the `CLAUDE_*` variables of another Claude session, since a Claude started with them is never registered or listed.
For any other program the only signal is a bell or a desktop notification on a pane that is not focused, shown as a plain "needs attention" with no reason.
A terminal without shell integration (a command pane such as a template's `claude`, bash 3.2, fish, tmux, a remote shell) shows its process and the bell and says nothing about Done or an exit code; the row does not pretend.
The "pin prompt to bottom" shim is changed to chain Ghostty's shell integration, so that option and Done work together; until it does, Done is absent while the option is on, and Settings says so beside the option.
Process, listening ports, the ssh destination and uptime come from one sampler on libproc keyed by each terminal's tty, every 2 seconds and only while the list is visible, which replaces the `ps` the app runs today (0.3 ms for twelve terminals against 18 ms); the ssh pill shows the host as it was typed, because `ssh -G` runs the person's `Match exec` commands and is used at most once per ssh process.
The git branch, changes and commits ahead come from a separate component that runs `git --no-optional-locks status --porcelain=v2 --branch` when the folder changes, when a command ends and when a row is shown or focused, plus a timer of 20 to 30 seconds, by repository, one at a time, with a 2 second timeout, reading `HEAD` on every tick, with no file watcher and no fsmonitor.
On relaunch the app opens fresh shells in the saved folders ([0027](../adr/app/0027-embedded-terminal-runs-in-process-with-ghosttykit.md)), so at launch every row is an idle shell with its folder and no last command, which is true; the last command is not persisted.

**Where the state lives.**
Groups, pins, names, colours, icons and templates are kept in a file of their own beside `terminals.json`, with the uploaded icons in a folder of their own, as [0061](../adr/app/0061-the-terminal-sidebar-keeps-its-own-state-in-a-file-beside-the-terminal-layout.md) records; `terminals.json` stays at schema 1.

What lost, and why: a flat list with only a pinned star (it does not scale past a handful of terminals), a tree with indentation (the person does not want margins), grouping by a coloured edge or a divider line (hard to read next to the two sizes chosen), a badge for unread (the session's own resource is already in the person's eye), pinning that takes the terminal out of its group (a group would lose terminals by being pinned), reading `ps` for each row (18 ms against 0.3 ms) and `lsof` per terminal (387 ms), and fsmonitor or file watchers for git (they change the person's repository settings and cost more than a timer).

## Scope

1. The size of the list, Large or Small, is a preference on Settings › Terminal (default Large) that changes the sidebar and the Terminal home at once and is cleared by that page's Reset.
2. A group can be created from `+`, and from the menu of a terminal (New Group…), named in place, folded and unfolded, and its fold state survives a relaunch.
3. A terminal moves into a group by dragging it onto the header or the group and by Move to Group in its menu, and out by dragging it to the empty space or Remove from Group; groups reorder by dragging; a selection of several terminals moves together.
4. Ungroup removes a group and keeps its terminals; Close Group closes the group and its terminals after one confirmation that names how many, and that confirmation is not worded for sessions.
5. A terminal, a tab, a split and a group are renamed in place by double-click, F2 or the menu; the name is trimmed, empty goes back to the default, and a very long name is capped.
6. A terminal or a group takes a built-in icon, Auto or an uploaded image (PNG, JPEG, SVG or WebP, up to 1 MB, scaled to 64 px, stored by the app); a group and a loose terminal take a colour; a file of another type or over the limit is refused with a message and nothing is stored.
7. A terminal or a group is pinned and unpinned from its menu, singly or as a selection; pinned items show in a `Pinned` section above the rest, and a pinned terminal in a group shows in both places with a pin mark.
8. Each row shows the second line of status in the order Needs you, failed, Done, Running, last command, and Small shows it only for Needs you, failed and Done.
9. A command that ends in a terminal the person is not looking at marks it unread: green dot, Done with the time, one green lap of the icon; opening it marks it read, Mark as Unread marks it again (not for the open one), and the group's pills count needs you, failed and done.
10. The app reads the exit code and duration of a finished command from Ghostty for each pane, and a failed command shows `✗ exit N` and a finished one `✓ command · time`.
11. A terminal whose foreground process is running shows `Running` with how long, from the process sampler.
12. A Claude Code left at a permission prompt or a question shows Needs you with its reason, from `claude agents --json`, and goes back to its previous state when answered; any other program shows a plain "needs attention" on a bell or notification while its pane is not focused.
13. One process sampler on libproc, keyed by each terminal's tty, replaces the `ps` inspector: it gives the foreground process, its start time, the TCP ports it listens on and the ssh destination, every 2 seconds and only while the list is on screen.
14. A listening port shows as a `:3000` pill that opens `http://localhost:3000` on click; a shell whose foreground process is ssh shows the purple outline and the host pill.
15. A terminal inside a git repository shows its branch (and a detached head), a dot for changes and `↑n` for commits to push, sampled as the solution says and never blocking the person's own git.
16. Hovering a row for half a second shows the tooltip with the details the solution lists, and it never appears while dragging, renaming or with a menu open.
17. A terminal with several tabs shows each tab as a sub-row that opens on its splits, a terminal with one tab shows its splits directly, and clicking a sub-row and clicking the pane in the window follow each other.
18. Duplicate on a terminal or a split opens another with the same folder, commands and splits, new ids, right under the original, selected.
19. A group becomes a template with Save as Template… (the same name replaces it), a template starts a group with its terminals after one confirmation, and a template is deleted from `+`.
20. The Terminal home shows the same groups, pins and order as the sidebar, and what gets selected after closing a terminal is the one that comes next in that order.
21. The groups, pins, names, colours, icons and templates survive a relaunch, a terminal that no longer exists leaves nothing behind, and a corrupt or newer sidebar file leaves every terminal visible, ungrouped, and is moved aside.
22. With "pin prompt to bottom" on, Ghostty's shell integration still works, so Done and the exit code appear; and the panes the app spawns do not carry the `CLAUDE_*` variables of another Claude session.
23. `--fixture` seeds about a dozen terminals (long names, several tabs and splits, a pinned terminal inside a group, an empty group, a remote one, each status) in its own temporary folder and never touches `~/.carrier`.
24. Every new text has its English and Spanish copy, and `docs/macos/terminal.md` and `docs/glossary/app.md` describe the new list.

## Decisions

**Persistence** is [0061](../adr/app/0061-the-terminal-sidebar-keeps-its-own-state-in-a-file-beside-the-terminal-layout.md): `<Carrier folder>/app/state/terminal-sidebar.json` with `app/terminal-icons/`, written like `terminals.json`, reconciled against the live terminal ids on every read, and never written back pruned while `terminals.json` is blocked from writing.
The types are `Codable` values in a new `CarrierCore/Terminal/TerminalSidebar.swift`, with arrays and not `[UUID: _]` dictionaries; the icon is the shape `projects.json` already uses, so an invalid name or a path-like file name is refused on read.

```swift
public struct TerminalSidebarEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID                  // the owner id of .terminal(id)
    public var name: String?             // nil is the default name
    public var color: String?            // a ProjectColor name, validated on read
    public var icon: TerminalIconChoice? // nil is Auto
    public var groupId: UUID?
    public var pinned: Bool
}
public struct TerminalRowID: Hashable, Sendable {
    public let terminal: UUID
    public let place: Place              // .pinned or .body: the same terminal is two rows
    public enum Place: Sendable { case pinned, body }
}
```

**One pure model** (`TerminalSidebarLayout` with its `mutating` operations and `reconciled(known:)`, and one function that turns the terminals and the layout into sections, pinned first, then the loose ones, then the groups, with counts and pills) feeds the sidebar, the Terminal home, the menu-bar group and the selection fallback, so they read one order; the registry's own order is only the order of creation.
Selection and `ForEach` use the row id above and never the terminal id alone.

**Status is one pure function** from a pane's facts (running or not, last exit code and duration, Needs you reason, unread, host) to the line, its colour class and whether it matters, used by Large, Small and the tooltip; the colours are tokens, never literals, and no state is said by colour alone.
`TerminalSeen` is new and keyed by terminal id; it reuses the rule, colour and words of `SessionSeen` and not its storage, because `SessionSeen` is typed on sessions and prunes any id that is not one.

**Samplers** are two components behind protocols so tests drive them with fakes: the process sampler (libproc by tty, 2 s, only while the list is visible, replacing `GhosttyTerminalProcessInspector`) and the git sampler (as the solution says, with a per-repository cache and a 2 second timeout).
`libproc.h` calls its interfaces private and subject to change, so the sampler is one file behind a protocol, and falls back to no ports and no host, never to an error on screen.
The `claude agents --json` poll runs only while some terminal's foreground process is a Claude, at a few seconds' interval, and an entry that does not parse changes nothing.
Whether `foregroundPid` and `ttyName` are non-nil is already relied on by `CarrierTerminalStoreTests` and the current inspector; the wrapper comment saying otherwise is stale.

**Icons** reuse `ProjectIcon`, `ProjectIconPopover`, `ProjectColor` and the rule of `ProjectIconStore`, with its folder and size as parameters, a 1 MB limit and a type allowlist added; an upload is loaded with `NSImage` (SVG does not decode through `CGImageSource`) and rasterised to 64 px, and gets a test for each of the four types.
A name is capped at 80 characters.

**The rest of what the app has is reused**: the sidebar's selectable row and its metrics, the hover card with its delay, the pin icons, the Settings preference pipeline (`design/preferences.json`, generated, following the `terminal.drawerHeight` pattern), and `WorkingRing` with its size as a parameter.
The sidebar is a `LazyVStack` in a `ScrollView`, not a `List`; no row writes to disk while the pointer only hovers (tab reorder does, and must not be copied).

**Traps carried into the build.**
A pinned terminal is two rows.
The fallback that picks the "first terminal" after a close, the Terminal home and the menu-bar group read the registry's order today and move to the sections function.
"Group" already names a terminal owner in the code and the glossary, so the new type is a terminal group everywhere in the code and the test variables `firstGroup` and `secondGroup` are renamed.
Duplicate mints new tab and pane ids.
The shim must chain Ghostty's integration without breaking the user's own `ZDOTDIR`.
Restored shells have no process to ask about until their pane is shown.

**Testing seams, per story.**
The pure model carries the most and is tested through its own interface in `Tests/CarrierCoreTests/Terminal` with Swift Testing, beside `TerminalCoreTests`:
- Stories 2, 3, 4, 5, 7, 20, 21: the layout operations (create, rename with trimming, empty and capping, recolour, reorder, move in and out and at an index, ungroup, delete, pin, collapse), `reconciled(known:)` against missing terminals and groups, the sections function (a pinned terminal in `Pinned` and in its group with different row ids, a pinned group only in `Pinned`, counts and pills, the first displayed terminal), and the file store (round trip, `0600`, corrupt backup, future schema left intact, nil URL, a hand-edited file with an unknown colour, a path-like icon name, a 10,000-character name and a duplicate group id), copying the shape of `TerminalCoreTests`.
- Stories 8, 9, 10, 11, 12: the status function and `TerminalSeen` as pure values (every order of weight, Small's filter, unread set by a finished command, cleared by opening, not offered for the open one), and the Claude poll's parser against recorded JSON including `waiting`, `busy`, `idle`, an entry without pid and a malformed one; `SessionSeenTests` is the shape.
- Stories 6, 13, 14, 15: the icon store (limit, type by content, the four formats, a refused file stores nothing), the process sampler and the git sampler through their protocols with fakes (ssh argv parsing including `-J` and `-o`, a detached head, a worktree whose `.git` is a file, a timeout, the repository cache), and `ProjectIconStoreTests` is the shape; the libproc reading itself is checked once by a test in `CarrierTests/Platform` that starts a listener and a child on a pty.
- Stories 18, 19: duplicate and templates as pure values (new ids, the same name replaces, a template from a group and back).
- Stories 1, 22: the preference's default and Reset like the terminal settings test; the shim's script text in `TerminalCoreTests`'s way, plus the live shell test behind `CARRIER_IT_TERMINAL=1` for the integration marks.
- Story 20 also in `CarrierTerminalStoreTests` (selection after closing, the Terminal home order) without a real shell, with `TerminalWorkspaceFileStore(fileURL: nil)`.

Stories 2, 3, 16, 17 (the drag, the tooltip, the nested rows) and the look of Large and Small ship without unit tests of the views, because nothing tests `TerminalRows` today and a SwiftUI snapshot is not a seam this repo has; each is checked in the running app against the fixture of story 23, by the `macos-ui-change` procedure (build, open against fixtures, every state, `--smoke-window` for the widths), and the pure model under them carries the behaviour.
Story 23 is the fixture and is itself checked by that procedure; story 24 has `TerminalSpanishTests` for each sentence and plural.

## Out of scope

The terminal view itself (themes, the pane header, the tab strip, the drawer of a session or an epic).
Groups and pins for the terminals of a session or an epic (`TerminalOwner.session` and `.epic`): only the standalone ones.
Groups inside groups, sorting by activity, archiving a terminal and restoring it, a remote-host manager, port forwarding and anything that edits the shell's own configuration.
A sidebar rail, a third size, or a Large/Small switch in the sidebar itself.
Syncing groups, pins and templates between Macs.
Upgrading libghostty-spm: the newer release has the same Ghostty source and nothing about commands.

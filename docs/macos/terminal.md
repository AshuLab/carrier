# Terminal

The embedded Ghostty terminal in `Carrier.app`: standalone terminals in the sidebar, split panes, the session drawer and the bottom-anchored Zsh prompt.

## Standalone terminals

The sidebar's `Terminal` section (`Carrier/Features/Terminal/TerminalSidebarView.swift`, `TerminalRows`) lists each standalone terminal instance (`TerminalOwner.terminal`), separate from chat sessions.
Each standalone terminal keeps its own ordered list of tabs, active tab and split panes.
Clicking `+` in the section header, "New Terminal Session" in the empty state (`EmptyState.noTerminals`) or "New Terminal" in the toolbar creates a new standalone terminal rooted at the home folder.
When the `Terminal` section is unfolded and has at least one terminal, clicking its magnifier or pressing `⌘F` opens the sidebar's search field (`TerminalRows`).
When `Terminal` itself is selected (`Selection.terminals`), `TerminalsHomeView` lists the open standalone terminals with toolbar Search and `+ New Terminal`.
Both lists draw a terminal in the size chosen on **Settings › Terminal › Sidebar list** (`terminal.listSize`, Large by default, put back by that page's Reset), and follow a change at once (`TerminalRowFace`).
A Large row is a tinted icon tile with the icon of what the terminal runs, its name and, under it, its folder; a Small row is one line with a bare icon, the name and the folder in a lighter tone.
What a terminal runs is read from the command it started with or the title its shell sets (`TerminalProcess`: pnpm, Claude, git, swift, tail and ssh have an icon, anything else is the plain prompt).
A terminal with several splits shows their icons together on the tile (Large) or the count of splits (Small), and a chevron that opens one sub-row per split (`TerminalSplitFace`); clicking a sub-row opens that split.
Under `--fixture` the list shows a dozen terminals made in the fixture's own folder (`fixtureTerminals`), with long names, a long path and terminals with splits; no shell starts until one is opened.
Terminals are organised in groups: a group is a header with a colour square, its name, the count of its terminals and a chevron (`TerminalGroupHeader`), and its rows are flush left like the loose ones.
The list shows the terminals in no group first and then each group in its order, and the sidebar, `TerminalsHomeView` and the menu-bar group all read that one order (`CarrierTerminalStore.sidebarSections`); the registry's own order is only the order of creation.
`+` in the section header opens a menu with New Terminal and New Group, and a terminal's menu has Move to Group (the other groups, then New Group…) and, in a group, Remove from Group; a new group opens with its name in an inline field (`InlineNameField`: Return or a click elsewhere keeps it, Escape drops it, the name is trimmed and capped at 80 characters, and an empty one leaves the name as it was).
A group is renamed later by double-clicking its header or from its menu (Rename Group), and folds and unfolds with a click or Collapse and Expand; while a search is typed every group with a match is open.
Ungroup removes the group and keeps its terminals, off with its reason while the group is empty; Close Group asks once ("Close “Servers” and its 3 terminals?", worded for terminals and not for sessions) and then closes every terminal in the group and the group, or says Delete Group and removes an empty one with no question.
A group left with no terminal stays, since it is the person's.
The menus are built by the pure functions `terminalMenu` and `terminalGroupMenu` (`TerminalSidebar.swift`), which return the items with a disabled reason where one applies, in the way `sessionMenu` does.
Closing the selected terminal selects the next one in the order the list showed (`terminalAfterClosing`), else the one before it, else the Terminal home.
Under `--fixture` they are in four groups: two open, one folded and one empty.
Closing a standalone terminal from its hover `×`, middle-click (`onMiddleClick`) or context menu asks first when running foreground processes are detected and `confirmCloseRunningProcess` is on (`CarrierTerminalStore.closeAll`), then selects the next terminal in the list or falls back to the overview.

## Workspace, tabs and splits

Selecting a standalone terminal (`Selection.terminal(id:)`) shows `TerminalDetailView` (`Carrier/Features/Terminal/TerminalDetailView.swift`).
The terminal surface extends under the translucent top toolbar across the full detail height, while top-right pane controls are inset below `safeAreaInsets.top` (`topControlsInset`) so they stay clear of toolbar buttons.
Each pane is a rounded card (`TerminalSurfaceCard`) with a margin around the split tree and an 8 pt gap between panes; the surface is glass (`glassEffect`, tinted with the theme's color) when it is translucent and the theme's color under a fine edge when it is not.
The tab strip (`Carrier/Features/Terminal/TerminalTabBarView.swift`, `TerminalTabBarView`) sits along the bottom edge as a flat group as wide as the tabs (it scrolls horizontally and fades at the end that has more; only the selected tab is glass) with the add-tab and, in the drawer, hide buttons (`TerminalBarButton`) beside it, outside the group, with drag reordering, context-menu and VoiceOver tab move actions, inline rename popovers, a pinned `+` button to add a tab in the active tab's folder, Close Tab / Close Other Tabs in the context menu and middle-click or `×` to close a tab.
Hovering near the top of a pane reveals floating glass controls (`TerminalPaneHeaderView`) to split right, split down, zoom or restore a split pane, drag a pane to another pane's edge to move it or center to swap (`terminalDropZone`), equalize splits or detach a pane into a new tab.
All tab, split, focus, zoom, equalize, detach and close actions are also available via the menu bar (`Terminal` menu, `TerminalMenuControls`), keyboard shortcuts (`⌘⌥T`, `⌘⌃T`, `⌘T`, `⌘D`, `⌘⇧D`, `⌘⇧↩`, `⌘⌥[`, `⌘⌥]`, `⌘⇧[`, `⌘⇧]`, `⌘⇧W`) and pane accessibility actions.
Split dividers (`SplitContainerView`, the gap between two cards) and the drawer's top edge (`TerminalDrawerView`) share `TerminalResizeDivider`, resize by drag or accessibility adjustment with `AppKit` resize cursors managed by `hoverCursor`, and draw a line in the window's `.tint` only while hovered or dragged.

## Appearance and theme alignment

The embedded terminal follows the app's active `Theme`, Light/Dark scheme, `AccentColor`, `Tint` (`off`, `subtle`, `strong`) and **Translucent windows** accessibility-aware preference (`TerminalAppearanceProfile`, `TerminalAppearanceMapper`).
Each of the 20 themes (`carrier`, `graphite`, `ocean`, `forest`, `sunset`, `paper`, `rose`, `lavender`, `midnight`, `solarized`, `nord`, `gruvbox`, `dracula`, `tokyoNight`, `catppuccin`, `oneDark`, `monokai`, `rosePine`, `everforest`, `ayu`) provides a curated 16-color ANSI palette in both light and dark modes alongside high-contrast foreground, `boldColor`, accent-tinted selection colors, `cursorColor` and `cursorText`.
Solarized, Nord and Gruvbox take their colours from the palettes of the same names (Ethan Schoonover's Solarized, Arctic Ice Studio's Nord, Pavel Pertsev's Gruvbox): window and sidebar are the palette's own background tones (Solarized base3/base2 and base03/base02, Nord's snow storm and polar night, Gruvbox's light and dark bg0/bg1), and the accent is Solarized's blue (nudged a little deeper in light and lighter in dark), Nord's frost (nord10 in light, nord8 in dark) and Gruvbox's yellow (the faded yellow in light, the bright yellow in dark).
Each has its own light and dark version, and its ANSI colours are the palette's own, nudged only where the contrast test needs it (deeper accents and reds in the light versions, lighter in the dark ones).
Dracula, Tokyo Night, Catppuccin and One Dark follow the same rule, each from its own published palette: Dracula and its light version Alucard (the Dracula organization's palettes; the light sidebar is by role parity, since Alucard gives none), Tokyo Night and Tokyo Night Day (folke/tokyonight.nvim), Catppuccin Mocha and Latte (catppuccin/palette) and One Dark and One Light (the Atom one-dark-syntax and one-light-syntax repositories, whose formula gives the sidebars).
Their accents are Dracula's purple (Alucard's purple in light), Tokyo Night's blue, Catppuccin's mauve and One Dark's blue, and their ANSI colours are each palette's own terminal colours, nudged only where the contrast test needs it.
Monokai, Rosé Pine, Everforest and Ayu follow the same rule: Monokai's dark version is Monokai as VS Code ships it (microsoft/vscode, `theme-monokai`, terminal colours included), Rosé Pine's are Main and Dawn (rose-pine/palette and its terminal themes), Everforest's are the dark medium and light hard variants (sainnhe/everforest) and Ayu's are Mirage and Light (ayu-theme/ayu-colors).
Monokai has no official light version: its light version is inspired by the original and is not the original, invented from the dark one's hues deepened until they read on a light window, with a deeper green for the accent.
Their accents are Monokai's green, Rosé Pine's rose (the Main rose in dark, the Dawn rose in light), Everforest's green and Ayu's orange in light and yellow in dark; their ANSI colours are each palette's own, nudged only where the contrast test needs it.
Two readings are ours: Everforest's plugin gives one colour per hue and a bright black equal to the black, so its bright black is the palette's grey; and Rosé Pine Dawn lists black as the overlay and white as the ink, which we turn round so black is the ink, like the other light themes.
The Theme row of **Settings › Terminal** is the same gallery as Appearance's (`ThemeGallery`, three rows that scroll sideways) with a first cell of its own: the app's current theme drawn with the words "Same as app (<theme>)".
That cell is the chosen one while the terminal has no theme of its own, and it redraws with the app's theme when that changes, so the terminal follows the app; picking any other cell stores it as the terminal's theme, and picking the first cell again clears it.
A theme equal to the app's that is picked from its own cell stays chosen as itself, so it keeps that theme if the app's changes.
The cells come from `terminalThemeCells` (`CarrierCore/Theme/TerminalThemeCells.swift`); the stored `terminal.theme` is still optional, nil meaning the app's, so a value stored before the gallery reads as the same choice.
When **Translucent windows** is active (with system Reduce Transparency off), with any theme, the Ghostty surface uses `backgroundOpacity = 0` over the pane card's glass and `TerminalDrawerView` is drawn over a `.regularMaterial` backdrop tinted with `chromeBackground`.
When it is off the cards paint the theme's exact tinted window color (`background`) and the chrome around them `chromeBackground`, and `CarrierTerminalStore` live-reloads changes to `UserDefaults`, system appearance and `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification`.
Theme, color scheme, cursor style, typography, padding, minimum contrast, inactive-pane dimming, hover-to-focus splits, copy on select and running-process close confirmation apply immediately in **Settings › Terminal** (`Carrier/Features/Terminal/TerminalTabView.swift`), while scrollback limit, Option-as-Alt mapping and bottom Zsh prompt pinning apply to newly opened panes and shells.
When a tab is split, `TerminalPaneHostView` dims unfocused panes when `dimInactivePanes` is enabled and moves active Ghostty focus under the pointer when `focusFollowsMouse` is enabled.

## Session terminal drawer

Open chat sessions show a terminal glass icon (`AppIcon.squareTerminal`, a square with a prompt, so it is not taken for the Processes button beside it) in the toolbar, with no words (`ToolbarGlassIconButton`, `Carrier/Features/Epics/PanelToolbar.swift`).
Toggling it opens or hides `TerminalDrawerView` under `ConversationView`, persisted in `WindowShell.terminalDrawerOwners` for the window session and sized by `AppPreferences.terminalDrawerHeightKey` (`"terminal.drawerHeight"`), which is written when the edge is released and not at every tick of the drag (the drawer is drawn from a local height meanwhile).
The drawer starts a `TerminalOwner.session` tab in the session's folder on first open, reuses the shared bottom-tab chrome with a collapse chevron on the right and collapses automatically when its last tab closes.
Archiving or deleting a session closes and prunes its terminal tabs (`SessionActions`, `ChatSessionsPoller`).

## Epic Continue in Terminal drawer

When an epic run exposes a validated resume descriptor in `SessionSectionsView`, clicking **Continue in Terminal** opens `TerminalDrawerView` beneath `EpicView` for `TerminalOwner.epic(repo:issue:)`.
Instead of launching an external terminal app, `embeddedResumeLaunch(_:)` validates folder accessibility (`isAccessibleTerminalDirectory`) and runs a fail-closed `cd` plus the interactive login shell command with inline `CLAUDE_CONFIG_DIR` or `CODEX_HOME` overrides inside the epic's working tree.
Re-clicking **Continue in Terminal** for an already open session focuses the existing tab and pane instead of spawning a duplicate session.
When the resumed agent process exits cleanly, its pane closes automatically and collapses the drawer when no tabs remain.
If opening the directory fails or the agent exits non-zero, the pane holds open until you press Return so the error stays visible.
Clicking the drawer's close (`×`) button closes its epic tabs with running-process confirmation when enabled.
Control returns to Carrier when the person explicitly triggers **Resume** in `EpicView`, and starting a run closes open epic drawer tabs so two writers cannot collide.

## Bottom-anchored Zsh prompt and Clear

When `TerminalSettings.pinPromptToBottom` (`AppPreferences.terminalPinPromptToBottomKey`, opt-in and off by default) is enabled for an interactive Zsh shell with no explicit command override, `CarrierTerminalStore` sets `ZDOTDIR` in the child environment (`resolvedEnvVars`) to `<Carrier folder>/app/cache/zsh-bottom-prompt` without altering stored pane metadata (`TerminalZshBottomPromptShim`).
The shim preserves any user `ZDOTDIR` in `CARRIER_USER_ZDOTDIR`, sources the user's `.zshenv`, `.zprofile`, `.zshrc` and `.zlogin` in order, preserves `~/.zsh_history` unless overridden by user dotfiles, wraps output positioning in synchronized updates (`\e[?2026h...\e[?2026l`), clears the initial login banner before user prompts draw, wraps `clear` only if the user has not defined a custom `clear` function or alias, and attaches a `precmd` hook (`\e[999B`) plus ZLE `clear-screen` overrides so the prompt stays anchored at the bottom row while command output scrolls upward.
Pressing `⌘K` while a terminal pane has focus runs `CarrierTerminalStore.clearScrollback(paneId:)`, which executes `clear_screen` and sends `Ctrl+L` afterwards only when bottom-prompt pinning is active and process inspection confirms without error that no foreground command is running in that pane.

## Persistence

Workspace layout, tab order and split trees are persisted in `<Carrier folder>/app/state/terminals.json` (`0600`) without environment variables (`TerminalWorkspaceFileStore`).
The groups, the fold state of each and which terminal is in which are kept in `<Carrier folder>/app/state/terminal-sidebar.json` (`0600`, its own schema version, [ADR 0061](../adr/app/0061-the-terminal-sidebar-keeps-its-own-state-in-a-file-beside-the-terminal-layout.md)), written atomically like `terminals.json` through the same `StateFile`; `terminals.json` stays at schema 1 and learns nothing about groups.
The file is reconciled against the terminals that exist every time it is read and before every write: a terminal that is gone leaves no membership, a group left empty stays, and a duplicate group, an unknown colour or a name that is empty or over 80 characters is put right.
A corrupt file is moved aside to `terminal-sidebar.json.bak.<time>` and every terminal shows in no group; a file of a newer schema is left as it is, and so is the file while `terminals.json` is blocked from writing (the registry is then empty on purpose and the pruned layout would lose every membership).
Ephemeral `TerminalOwner.epic` tabs are excluded from both persistence export and restore so resumed CLI processes and their scoped environment variables never respawn across app launches.

## Where it lives in the code

What the person sees: [terminal](terminal.md).
Pure rules (`Terminal{Core,SplitTree,Persistence,Process,Settings,ZshBottomPromptShim}.swift`) are in `CarrierCore` (`TerminalCoreTests`, `TerminalZshBottomPromptShimTests`); the groups are `TerminalSidebar.swift` (the layout and its operations, `reconciled(known:)`, the sections, the menus and the Close Group question; `TerminalSidebarTests`) and the file store both state files use is `TerminalStateFile.swift` (`StateFile`); Continue in Terminal's launch is `ContinueInTerminal.swift` (`embeddedResumeLaunch`), and the sentences of the close confirmations are `TerminalConfirmationCopy.swift` (`terminalConfirmationQuestion`), in `CarrierCore` too.
The AppKit runtime (`Carrier/Platform/Terminal{Host,Store*,Appearance,ProcessInspector}.swift`, `CarrierTerminalView.swift`) owns the `paneId`-keyed `GhosttyKit` surface cache, live settings reload, `ZDOTDIR` bottom-prompt preparation, `⌘K` scrollback clear and close confirmation; the views are the `Terminal…View` files of `Carrier/Features/Terminal`, `MainMenu.swift`, `PanelView.swift` and friends.
The store holds the layout (`CarrierTerminalStore.sidebar`, `TerminalStoreSidebar.swift`) and the views read `sidebarSections`; `CarrierTerminalStoreTests` drives it with no real shell (the list order, a search, a relaunch, the blocked and newer-schema files).
Window selection and drawer state: `CarrierCore/Shell/WindowShell.swift` (`WindowShellTests`).
`libghostty-spm` (`GhosttyTerminal`) is linked by `Carrier` only; `build-app.sh` and `scripts/check-app.sh` bundle and verify `GhosttyKit_GhosttyTerminal.bundle` and `THIRD-PARTY-NOTICES.md`.

The words of the whole area are copy keys (`terminal*` in `design/copy/`): the workspace, its tabs and bar, the terminals home, the confirmations and the Terminal page of Settings; the preview of that page prints a mock terminal's own text (a prompt, a command, a test run), which is not the app's words and stays as it is. A property that said words (`TerminalTab.title`, `TerminalPane.displayTitle`, `TerminalSettings`' option titles) is a method taking `bundle` and `locale`, `TerminalPane.untitled` is the name a pane is stored under (state, not words), and the two sentences Continue in Terminal's shell prints when the agent fails are keys too. `TerminalSpanishTests` renders each function that builds a sentence in Spanish, with every plural and select.

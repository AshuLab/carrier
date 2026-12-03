# Command palette

A box over the window, opened by ⌘P, to go to places and run actions from the keyboard.
Why it exists, the whole list it will hold and what was left out: the [spec](../specs/command-palette.md); the term is in the [glossary](../glossary/app.md).
This page says what is built.
The list holds the seven views, the Settings pages, the projects, every open session and terminal, and the Carrier controls and App actions so far; the rest of what the spec lists is added a group at a time.

## What the person sees

- **Opening**: ⌘P, or View > Command Palette, from any view, also while a terminal pane or the message box holds the keyboard.
  The box is centred over a dimmed window, 640 pt wide and 92 pt under the top, with a field (a magnifier and "Go to something or run an action…") that has the keyboard at once, the list under it and a footer that says "esc to close".
- **Closing**: ⌘P again, esc, or a click on the dimmed window.
  The keyboard goes back to where it was: the terminal pane or the message box that had it when the palette opened; when neither had it, nothing is restored.
- **The list**: with the box empty, the seven views in order: Home ⌘1, Sessions ⌘2, Terminal ⌘3, Carrier ⌘4, Archive ⌘5, Usage and Settings ⌘,.
  Each row has its icon, its name and, at the right, the key it has today.
  The key is the one the person has set in Settings > Keybindings (none when they cleared it); Settings keeps the system's ⌘, and Usage has none.
  The names are in the app's language (Inicio, Sesiones, Terminal, Carrier, Archivadas, Uso and Ajustes in Spanish).
- **Settings pages**: each of the twenty pages is a row under the views, by the title the Settings index gives it (so "keybind" finds Keybindings and "atajos" finds Atajos de teclado); Return opens the Settings window on that page.
- **Projects**: each project of the Projects list is a row by its name, with its folder and its sessions after it ("~/code/carrier · 3 sessions", the archived ones not counted); Return opens its page in Settings > Projects.
  The rows are read from the list each time the box draws, so a project added or removed shows or goes without reopening the app.
  The folder and the count are shown, not searched.
- **The open sessions and terminals** come after the views.
  A session is the sidebar's, never an archived one, the most recent first: its title, its project and state under it ("carrier · Needs you") and "Session" at the right.
  A terminal comes in the order of the sidebar's Terminal list (those in no group, then each group): its name, its folder (and its group when it has one) under it and "Terminal" at the right.
  Typing a session's title or project, or a terminal's name or folder, finds it; Return or a click opens it as the sidebar does.
  The rows are read from the lists the sidebar draws each time the box draws, so a session or terminal that opens, closes or is renamed with the palette open shows at once.
- **Typing** narrows the list; a row stays when every word of the box matches its name, ignoring case and accents, and the best match goes first (the start of the name, then the start of one of its words, then inside it).
  A word also matches a name by its letters in order, but only when the word has at least three letters and its first and last matched letters are no further apart than twice its length: "home" finds Home and not "Switch to the light theme".
  With no match it says "Nothing matches" and the words.
- **Moving and going**: ↑ and ↓ move the picked row (the first one when the box changes), Return or a click goes to it, and the palette closes first, so the keyboard is back where it was before the view takes it.
  Going to Settings opens the Settings window.
- **While it is open** every other key of the shortcut table does nothing (⌘2 typed in the field does not change the view, and the menu does not take it either); ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z reach the field as always.
- **The key** is one more entry of the table, in the Go to group of Settings > Keybindings, with ⌘P as its default; the person can move it.
  The menu item shows whatever key it has.

## Where it lives in the code

- `ShortcutCommand.palette` (`CarrierCore/Shell/Shortcuts.swift`) and `ShortcutAction.palette`, which `WindowShell.perform` turns into a `PaletteRequest` with a count, as the ⌘F search request is (`ShortcutsTests`, `WindowShellTests`).
- The window's key monitor (`WindowController.makeWindow`) takes ⌘P before the menu and the terminal; while `WindowShell.paletteOpen` it swallows every other table key.
  The terminal store's own monitor takes only ⌘K, ⌘F, ⌘=, ⌘G and ⇧⌘G, so ⌘P reaches the window's (`CarrierTerminalStoreTests`).
- The box is a SwiftUI overlay of the main window (`Carrier/Features/Palette/CommandPaletteView.swift`), shown by `PanelView` when `paletteOpen`; `Carrier/Features/Epics/PanelPalette.swift` records who had the keyboard (`CarrierTerminalStore.focusedPaneId()` or the `PillTextView` of the message box) and gives it back through `CarrierTerminalStore.focus(paneId:)` or `ConversationAction.focusBox`.
- The logic is a pure model in `CarrierCore/Palette/`: `paletteRows(query, input:)` merges the rows of the sources and narrows them (`PaletteModel.swift`, the matching rule in `PaletteMatch.swift`), and the view only draws it and runs the row picked.
  A source is a group of rows (`PaletteSource`, with an `order` that puts the group in the list), each in a file of its own (`PaletteViews.swift` makes the views), and `PaletteSources.swift` lists them one line each; `.gitattributes` keeps the lines both sides add when two branches add a source.
  A row has a stable `id`, an icon, its name, its key and what it does with a `PaletteContext` (the window's shell and the Settings opener); the keys come from `ShortcutTable`, so a moved one shows moved.
  `PaletteSettings.swift` makes the Settings pages and the projects (`PaletteInput.projects`, which the view fills from `ProjectsModel` and the sessions of the panel; `PaletteProject` counts the sessions of a folder); a row may have a `subtitle`, shown after its title and never searched.
  `PaletteThings.swift` makes the open sessions and terminals from `PaletteInput.sessions` and `PaletteInput.terminals`, which `PanelView` hands the view as closures over the sidebar's lists; a row can also have a `detail` line, a `kind` word and `keywords` (found by, not drawn).
  Tested in `Tests/CarrierCoreTests/Palette/` with fixture groups, Settings pages, projects, sessions and terminals, in both languages.
- The words are copy keys (`shortcutPalette`, `menuItem` `commandPalette`, `paletteField`, `paletteNoMatch`, `paletteCloseHint`, `paletteThingSession`, `paletteThingTerminal`) plus the names of the views (`shortcutHome` and its siblings, `sidebarUsage`, `sidebarSettings`) in English and Spanish; the menu item is in `MainMenu.swift` (`MainMenuShortcutsTests`).
- The overlay and the focus return have no automated test: the repo has no view tests, and the focus between the window's monitor, the terminal and SwiftUI cannot be seen from a unit test.

## Actions on the open session or terminal

- **Listed only while one is open**: with a session open (the selection is a session) the list has Stop agent ⌘., Archive session ⇧⌘A, Search sessions ⌘F, Focus the message box ⌘L, Copy last answer ⇧⌘C and Fold tool calls ⌥⌘E.
  With a standalone terminal open it has Rename terminal F2, New terminal tab ⌘T, Split right ⌘D, Split down ⇧⌘D, Zoom the pane ⇧⌘↵, Close the pane ⇧⌘W and Show or hide the terminal drawer ⌃⌘T.
  With neither open it has none of them.
- **Return runs it as its key or menu item does**: the palette closes first, so the keyboard is back on the pane or the message box, and then the action runs.
  A session action is the shortcut of the same name, through `WindowController.perform` (the call the menu makes), so Archive session refuses a session that works with the same notice the key gives.
  A terminal action calls the Terminal menu item's own method on `TerminalMenuControls`, so Split right splits the pane that has the keyboard and Rename terminal turns the open terminal's name in the sidebar into a field.
  An action the open view cannot do at that moment (Zoom the pane with one pane) does nothing, as its dimmed menu item would.
- **Keys**: the session actions show what the person set in Settings > Keybindings (none when cleared).
  The terminal actions are not in that table: their keys are fixed in the Terminal menu and the palette writes the same ones.
- **In the code**: `openActionsSource` and `PaletteTerminalAction` (`CarrierCore/Palette/PaletteOpenActions.swift`); the row takes the open view from `PaletteInput.selection`, and runs through `PaletteContext.perform` and `PaletteContext.terminal`.
  `PaletteTerminalAction.selector` (`Carrier/App/TerminalMenuControls.swift`) names the menu method each one runs.
  The words are the copy keys `paletteAction…` in English and Spanish.
  Tested in `PaletteOpenActionsTests` (which actions for each open view, both languages, the keys moved or cleared, what a row runs) and `MainMenuShortcutsTests` (each terminal action has a Terminal menu item with the key the palette shows).

## Carrier controls and App actions

- **The rows**: Pause intake (Resume intake while it is paused), Check GitHub now and Stop Carrier while Carrier runs, or Start Carrier while it does not; then Keep the Mac awake for one hour, Dictate now and Switch light and dark theme.
  The Carrier titles are the menu bar item's, so they follow the engine's state; Pause, Check and Stop are not listed while it is stopped, as the menu bar item hides them.
- **Keys**: Pause, Check now and Start or stop show the key the person set in Settings > Keybindings, and none by default; the App actions have no key.
- **Return runs what the menu bar item runs**: the palette closes first, then the same call the item makes.
  Stop Carrier asks first when epics are running, as the menu does; Keep the Mac awake starts one hour of manual keep awake; Dictate now starts dictation into the message box.
- **Switch light and dark theme** writes the Appearance preference Settings > Appearance reads: light becomes dark, dark becomes light, and System becomes the opposite of what the Mac shows now.
  The Appearance page shows the new choice without reopening it.
- **In the code**: `carrierAppSource`, `PaletteCarrier`, `PaletteAppAction` and `flippedColorScheme` (`CarrierCore/Palette/PaletteCarrierApp.swift`); `PaletteInput.carrier` is read from `MenuControls.paletteState`, and `PaletteApp` (`Carrier/Features/Palette/PaletteApp.swift`) runs each action through `MenuControls`, `KeepAwakeController` and `GlobalDictationController`.
  The theme row writes through `PaletteContext.preferences`.
  The words are the copy keys `paletteActionKeepAwake` and `paletteActionSwitchTheme` plus the menu bar item's own keys, in English and Spanish.
  Tested in `PaletteCarrierAppTests` (the rows by engine state, both languages, the keys, what a row asks for, the theme flip against the preference).

# Command palette

A box over the window, opened by ⌘P, to go to places and run actions from the keyboard.
Why it exists, the whole list it will hold and what was left out: the [spec](../specs/command-palette.md); the term is in the [glossary](../glossary/app.md).
This page says what is built.
The field and the list frame are there; the list has nothing in it yet, so it says "Nothing to go to yet."

## What the person sees

- **Opening**: ⌘P, or View > Command Palette, from any view, also while a terminal pane or the message box holds the keyboard.
  The box is centred over a dimmed window, 640 pt wide and 92 pt under the top, with a field (a magnifier and "Go to something or run an action…") that has the keyboard at once, the list under it and a footer that says "esc to close".
- **Closing**: ⌘P again, esc, or a click on the dimmed window.
  The keyboard goes back to where it was: the terminal pane or the message box that had it when the palette opened; when neither had it, nothing is restored.
- **While it is open** every other key of the shortcut table does nothing (⌘2 typed in the field does not change the view, and the menu does not take it either); ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z reach the field as always.
- **The key** is one more entry of the table, in the Go to group of Settings > Keybindings, with ⌘P as its default; the person can move it.
  The menu item shows whatever key it has.

## Where it lives in the code

- `ShortcutCommand.palette` (`CarrierCore/Shell/Shortcuts.swift`) and `ShortcutAction.palette`, which `WindowShell.perform` turns into a `PaletteRequest` with a count, as the ⌘F search request is (`ShortcutsTests`, `WindowShellTests`).
- The window's key monitor (`WindowController.makeWindow`) takes ⌘P before the menu and the terminal; while `WindowShell.paletteOpen` it swallows every other table key.
  The terminal store's own monitor takes only ⌘K, ⌘F, ⌘=, ⌘G and ⇧⌘G, so ⌘P reaches the window's (`CarrierTerminalStoreTests`).
- The box is a SwiftUI overlay of the main window (`Carrier/Features/Palette/CommandPaletteView.swift`), shown by `PanelView` when `paletteOpen`; `Carrier/Features/Epics/PanelPalette.swift` records who had the keyboard (`CarrierTerminalStore.focusedPaneId()` or the `PillTextView` of the message box) and gives it back through `CarrierTerminalStore.focus(paneId:)` or `ConversationAction.focusBox`.
- The words are copy keys (`shortcutPalette`, `menuItem` `commandPalette`, `paletteField`, `paletteEmpty`, `paletteCloseHint`) in English and Spanish; the menu item is in `MainMenu.swift` (`MainMenuShortcutsTests`).
- The overlay and the focus return have no automated test: the repo has no view tests, and the focus between the window's monitor, the terminal and SwiftUI cannot be seen from a unit test.

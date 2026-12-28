# Command palette

A box over the window, opened by ⌘P, to go to places and run actions from the keyboard.
Why it exists, the whole list it will hold and what was left out: the [spec](../specs/command-palette.md); the term is in the [glossary](../glossary/app.md).
This page says what is built.
Opened with nothing typed it lists what was used last and a few suggested actions; the list holds the seven views, the Settings pages, the projects, every open session and terminal, New session, New terminal, and the Carrier controls and App actions so far; the rest of what the spec lists is added a group at a time.

## What the person sees

- **Opening**: ⌘P, or View > Command Palette, from any view, also while a terminal pane or the message box holds the keyboard.
  The box is centred over a dimmed window, 640 pt wide and 92 pt under the top, with a field (a magnifier and "Go to something or run an action…") that has the keyboard at once, the list under it and a footer that says "esc to close".
- **Closing**: ⌘P again, esc, or a click on the dimmed window.
  The keyboard goes back to where it was: the terminal pane or the message box that had it when the palette opened; when neither had it, nothing is restored.
  The field lets go of the keyboard as the palette closes, and a row that was picked runs right after, so an action finds the pane or the message box with the keyboard and not the field.
- **The list**: with the box empty, see The empty box below; once something is typed, the rows below narrowed by it.
  The views are Sessions ⌘2, Terminal ⌘3, Carrier ⌘4, Archive ⌘5, Usage and Settings ⌘,.
  Each row has its icon, its name and, at the right, the key it has today.
  The key is the one the person has set in Settings > Keybindings (none when they cleared it); Settings keeps the system's ⌘, and Usage has none.
  The names are in the app's language (Inicio, Sesiones, Terminal, Carrier, Archivadas, Uso and Ajustes in Spanish).
- **Settings pages**: each of the twenty-two pages is a row under the views, by the title the Settings index gives it (so "keybind" finds Keybindings and "atajos" finds Atajos de teclado); Return opens the Settings window on that page.
- **Projects**: each project of the Projects list is a row by its name, with its folder and its sessions after it ("~/code/carrier · 3 sessions", the archived ones not counted); Return opens its page in Settings > Projects.
  A project row belongs to its host: with more than one host the same folder on two hosts is two rows (the row's id includes the host) and the subtitle names the host.
  The rows are read from the list each time the box draws, so a project added or removed shows or goes without reopening the app.
  The folder and the count are shown, not searched.
- **The open sessions and terminals** come after the views.
  A session is the sidebar's, never an archived one, the most recent first: its title, its project and state under it ("carrier · Needs you") and "Session" at the right.
  A terminal comes in the order of the sidebar's Terminal list (those in no group, then each group): its name, its folder (and its group when it has one) under it and "Terminal" at the right.
  Typing a session's title or project, or a terminal's name or folder, finds it; Return or a click opens it as the sidebar does.
  The rows are read from the lists the sidebar draws each time the box draws, so a session or terminal that opens, closes or is renamed with the palette open shows at once.
- **New terminal ⌥⌘T** is listed after the things.
  With no terminal groups Return opens a standalone terminal at once and the palette closes, asking nothing.
  With groups Return shows a second step in the same box, its field saying "Where should the terminal open?": Standalone, then each group in the order of the sidebar's list, the last one a terminal was opened in from the palette first and tagged "Last used" at the right.
  Return or a click on a choice opens the terminal there (in a group, it lands in that group of the sidebar's Terminal list, and a folded group opens) and the palette closes; typing narrows the choices; the footer says "esc to go back"; esc goes back to the first step, and esc again closes.
- **Typing** narrows the list; a row stays when every word of the box matches its name, ignoring case and accents, and the best match goes first (the start of the name, then the start of one of its words, then inside it).
  A word also matches a name by its letters in order, but only when the word has at least three letters and its first and last matched letters are no further apart than twice its length: "home" finds Home and not "Switch to the light theme".
  With no match it says "Nothing matches" and the words; a list that is empty with nothing typed (no session or terminal open to browse, no project to start a session in) says "Nothing here yet."
- **Moving and going**: ↑ and ↓ move the picked row (the first one when the box changes), Return or a click goes to it, and the palette closes first, so the keyboard is back where it was before the view takes it.
  Going to Settings opens the Settings window.
- **While it is open** every other key of the shortcut table does nothing (⌘2 typed in the field does not change the view, and the menu does not take it either); ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z reach the field as always.
  Tab and ⇧Tab do nothing: the field is the only stop of the box, and they would take the keyboard to the window behind it, where esc does not close the box.
- **The key** is one more entry of the table, in the Go to group of Settings > Keybindings, with ⌘P as its default; the person can move it.
  The menu item shows whatever key it has.

## Where it lives in the code

- `ShortcutCommand.palette` (`CarrierCore/Shell/Shortcuts.swift`) and `ShortcutAction.palette`, which `WindowShell.perform` turns into a `PaletteRequest` with a count, as the ⌘F search request is (`ShortcutsTests`, `WindowShellTests`).
- The window's key monitor (`WindowController.makeWindow`) takes ⌘P before the menu and the terminal; while `WindowShell.paletteOpen` it swallows every other table key.
  The terminal store's own monitor takes only ⌘K, ⌘F, ⌘=, ⌘G and ⇧⌘G, so ⌘P reaches the window's (`CarrierTerminalStoreTests`).
- The box itself, the dimmed window, the field, the list's room and the footer, is `Carrier/Features/Palette/PaletteBox.swift`: the command palette and the file [quick open](files.md) (⇧⌘O, which lists the files of the open session and is no part of this list) are both drawn in it, and each attaches its own keys.
- The box is a SwiftUI overlay of the main window (`Carrier/Features/Palette/CommandPaletteView.swift`), shown by `PanelView` when `paletteOpen`; `Carrier/Features/Epics/PanelPalette.swift` records who had the keyboard (`CarrierTerminalStore.focusedPaneId()` or the `PillTextView` of the message box) and gives it back through `CarrierTerminalStore.focus(paneId:)` or by making that `PillTextView` the first responder (not through `ConversationAction.focusBox`, which an action of the row would overwrite in the same turn).
  A ⌘P that only comes from a window reset (the request is cleared) opens nothing.
- The logic is a pure model in `CarrierCore/Palette/`: `paletteRows(query, input:)` merges the rows of the sources and narrows them (`PaletteModel.swift`, the matching rule in `PaletteMatch.swift`), and the view only draws it and runs the row picked.
  A source is a group of rows (`PaletteSource`, with an `order` that puts the group in the list), each in a file of its own (`PaletteViews.swift` makes the views), and `PaletteSources.swift` lists them one line each; `.gitattributes` keeps the lines both sides add when two branches add a source.
  A row has a stable `id`, an icon, its name, its key and what it does with a `PaletteContext` (the window's shell and the Settings opener); the keys come from `ShortcutTable`, so a moved one shows moved.
  `PaletteSettings.swift` makes the Settings pages and the projects (`PaletteInput.projects`, which the view fills from the projects of each host (`ProjectsModel.thisMac` and `ProjectsHostsModel.shared.rows(ofHost:)`) and the sessions of the panel; `PaletteProject` counts the sessions of a folder); a row may have a `subtitle`, shown after its title and never searched.
  `PaletteThings.swift` makes the open sessions and terminals from `PaletteInput.sessions` and `PaletteInput.terminals`, which `PanelView` hands the view as closures over the sidebar's lists; a row can also have a `detail` line, a `kind` word and `keywords` (found by, not drawn).
  `PaletteNewTerminal.swift` makes New terminal; its row opens a `PaletteStep` (see New session below) with the choices as a list, which `paletteNarrow` narrows, and `PaletteContext.newTerminal` opens the terminal through `WindowController.openNewTerminal(group:)`.
  The last group is kept by the view in the `palette.lastTerminalGroup` preference (`@AppStorage(Preference.paletteLastTerminalGroup)`, no Settings page) and read as `PaletteInput.lastTerminalGroup`.
  Tested in `apple/Tests/CarrierCoreTests/Palette/` with fixture groups, Settings pages, projects, sessions and terminals, in both languages.
- The words are copy keys (`shortcutPalette`, `menuItem` `commandPalette`, `paletteField`, `paletteNoMatch`, `paletteEmptyList`, `paletteCloseHint`, `paletteThingSession`, `paletteThingTerminal`, `paletteActionNewTerminal`, `paletteNewTerminalStandalone`, `paletteNewTerminalWhere`, `paletteLastUsed`) plus the names of the views (`shortcutHome` and its siblings, `sidebarUsage`, `sidebarSettings`) in English and Spanish; the menu item is in `MainMenu.swift` (`MainMenuShortcutsTests`).
- The overlay and the focus return have no automated test: the repo has no view tests, and the focus between the window's monitor, the terminal and SwiftUI cannot be seen from a unit test.

## Actions on the open session or terminal

- **Listed only while one is open**: with a session open (the selection is a session) the list has Stop agent ⌘., Archive session ⇧⌘A, Search sessions ⌘F, Focus the message box ⌘L, Copy last answer ⇧⌘C and Fold tool calls ⌥⌘E.
  With a standalone terminal open it has Rename terminal F2, New terminal tab ⌘T, Split right ⌘D, Split down ⇧⌘D, Zoom the pane ⇧⌘↵, Close the pane ⇧⌘W and Show or hide the terminal drawer ⌃⌘T.
  With neither open it has none of them.
- **Return runs it as its key or menu item does**: the palette closes first, so the keyboard is back on the pane or the message box, and then the action runs.
  A session action is the shortcut of the same name, through `WindowController.perform` (the call the menu makes), so Archive session refuses a session that works with the same notice the key gives.
  A terminal action calls the Terminal menu item's own method on `TerminalMenuControls`, so Split right splits the pane that had the keyboard when the palette opened and Rename terminal turns the open terminal's name in the sidebar into a field.
  The pane is named to the call, not looked up by its focus: a pane's focus settles a turn after the close gives it the keyboard, and a terminal at its prompt has an editor that the menu's text-field rule would refuse.
  An action the open view cannot do at that moment (Zoom the pane with one pane) does nothing, as its dimmed menu item would.
- **Keys**: the session actions show what the person set in Settings > Keybindings (none when cleared).
  The terminal actions are not in that table: their keys are fixed in the Terminal menu and the palette writes the same ones.
- **In the code**: `openActionsSource` and `PaletteTerminalAction` (`CarrierCore/Palette/PaletteOpenActions.swift`); the row takes the open view from `PaletteInput.selection`, and runs through `PaletteContext.perform` and `PaletteContext.terminal`.
  `PaletteTerminalAction.selector` (`Carrier/App/TerminalMenuControls.swift`) names the menu method each one runs, and `TerminalMenuControls.run(_:pane:)` gives it the pane `PaletteReturn.pane` recorded (`CarrierTerminalStore.paneTarget`).
  With no pane recorded (the keyboard was elsewhere) the action acts on the open terminal's active pane, as the menu does.
  The words are the copy keys `paletteAction…` in English and Spanish.
  Tested in `PaletteOpenActionsTests` (which actions for each open view, both languages, the keys moved or cleared, what a row runs) and `MainMenuShortcutsTests` (each terminal action has a Terminal menu item with the key the palette shows; an action acts on the pane it is given while nothing is focused and the menu's fallback is refused).

## New session

- **The row**: New session ⌘N sits after the views, with the key the person has set; Return or a click opens a second step in the same box, and the palette stays open.
- **Which project**: the field says "Which project?" and the list is the projects of the Projects list, the last one a session worked in first and tagged "Last used", then the rest by the order of the list, each on its own host; a project hidden in the Projects list is left out, as in the sheet ⌘N opens.
  Typing narrows them as in the first list; the footer says "esc to go back".
- **The first message**: Return on a project opens the third step, a field ("First message…") over the plan the project's defaults give: its project and folder, its agent and where it works (the project's own, else what Settings > Sessions says, and "First that can work" when neither names an agent; a folder that is not a git repository works in the base folder).
- **Opening the draft**: Return with no text, or ⌘↵, closes the palette and opens the new session draft with that project chosen and its defaults applied, as the draft opens today after choosing a project; nothing is created until a message is sent there.
- **Starting it**: Return with text starts a session in the chosen project, on the project's host, with the plan the draft would send for the same project and text (its agent, model, effort, access, where it works and base branch), selects the new session (its key is built from the host the start used) and closes the palette; a project whose host does not answer cannot start.
  While it starts the note under the plan says "Starting the session…" and Return does nothing more.
  The first message of the session shows in its conversation as it does when the draft sends it, and goes into the draft's history of recent prompts.
- **When it cannot start**: the palette stays on the message, keeps the text, sends nothing and shows under the plan the reason the draft shows (same words, as a notice): the host is older ("Restart…"), no agent can work (each one's "not installed" or "signed out"), `git` is missing and the project works in a worktree ("git is missing: no worktree, no branch"), or the draft's own line under Send ("Choose a workspace and write a message") for anything else it would refuse; a refusal of the open itself is shown in the host's words.
  The reason is also said aloud to VoiceOver, since the keyboard stays in the field.
  Typing, esc or ⌘↵ clears the reason, and ⌘↵ opens the draft to fix it there.
  Closing the palette while a session starts (the dimmed window, ⌘P) drops what the start answers: it neither selects the session nor shows a reason, and a session that did start is in the sidebar.
  With `git` missing, a project that works in the base folder starts as usual.
- **The draft is left alone**: the palette sends through a model of its own, built like the app's draft but with a host of its own (the chosen project's), so a message being written in the draft is never blanked, and neither a start nor a refusal changes it.
- **From a project row**: on a project row of the list, ⌘↵ goes straight to the first message of that project, skipping "Which project?", with the plan its defaults give; Return on the same row still opens its page in Settings > Projects.
  From there the step is the same one: text and Return starts the session or shows the reason, an empty Return or ⌘↵ opens the draft, esc goes back to the list with the box empty (not to "Which project?", which was skipped).
  The footer says "⌘↵ to start a session · esc to close" only while a project row is picked, in the list or in the recent ones, and on any other row ⌘↵ does nothing.
  A project hidden in the Projects list ("Show when starting a session" off) does not offer it, as it is left out of "Which project?".
- **Esc** goes back one step (the message to the projects, the projects to the list) and clears the field; on the list it closes the palette.
  ⌘N outside the palette opens the draft as it always did.
- **In the code**: `PaletteRow.create` is the step ⌘↵ opens, set on the project rows of `settingsSource` to `newSessionMessageStep`, the same step the project's row of New session opens; the view's `create()` opens it and the footer reads it (`CommandPaletteView.swift`).
  `newSessionSource` and `PaletteStep` (`CarrierCore/Palette/PaletteNewSession.swift`): a row may carry a `step` instead of running, either another list of rows or a message with its plan; the view keeps the steps it opened and draws the last.
  `PaletteContext.startNewSession` is `WindowController.startNewSession(path, host)`, and `PaletteContext.startSession` is `WindowController.startSession(path, host, text)`, which builds a `NewSessionModel` with `PanelModel.makeNewSession()` and calls `NewSessionModel.startSession(in:text:)` (`CarrierCore/Sessions/NewSessionModel+Palette.swift`): it opens the project's draft as the view does (`start(in:)`, `load`, `loadOptions`), writes the text, checks `startBlocker` (older host, then `noAgentReason`, then `git` missing for a worktree, then `canSend`, so the words are the draft's own) and `send()`s, returning `PaletteStart` (`started(SessionKey)`, the key of the host the start used, or the reason).
  The words are the copy keys `paletteProjectField`, `paletteLastUsed`, `paletteBackHint`, `paletteCreateHint`, `paletteMessage…` and `paletteLine…`.
  Tested in `PaletteNewSessionTests` (project order and tag, the plan each project gives, the folder the draft opens with, what Return with text asks of the context, which project rows lead to the first message with ⌘↵ and to what, the footer hint, both languages) and, with the fake sessions service, in `NewSessionTests` (a palette-owned model sends the project's plan, the same one the draft sends; it refuses with each blocker's reason and sends nothing; a second model standing for the draft is left as it was); the overlay is looked at in the app, not unit tested.

## Carrier controls and App actions

- **The rows**: Pause intake (Resume intake while it is paused), Check GitHub now and Stop Carrier while Carrier runs, or Start Carrier while it does not, or Keep running and Stop now while it waits for its agents to stop; then Keep the Mac awake for one hour, Dictate now and Switch light and dark theme.
  The Carrier titles are the menu bar item's, so they follow the engine's state; Pause, Check and Stop are not listed while it is stopped, as the menu bar item hides them.
- **Keys**: Pause, Check now and Start or stop show the key the person set in Settings > Keybindings, and none by default; the App actions have no key.
- **Return runs what the menu bar item runs**: the palette closes first, then the same call the item makes.
  Stop Carrier asks first when agents are working, as the menu does; Keep the Mac awake starts one hour of manual keep awake; Dictate now starts dictation into the message box.
- **Switch light and dark theme** writes the Appearance preference Settings > Appearance reads: light becomes dark, dark becomes light, and System becomes the opposite of what the Mac shows now.
  The Appearance page shows the new choice without reopening it.
- **In the code**: `carrierAppSource`, `PaletteCarrier`, `PaletteAppAction` and `flippedColorScheme` (`CarrierCore/Palette/PaletteCarrierApp.swift`); `PaletteInput.carrier` is read from `MenuControls.paletteState`, and `PaletteApp` (`Carrier/Features/Palette/PaletteApp.swift`) runs each action through `MenuControls`, `KeepAwakeController` and `GlobalDictationController`.
  The theme row writes through `PaletteContext.preferences`.
  The words are the copy keys `paletteActionKeepAwake` and `paletteActionSwitchTheme` plus the menu bar item's own keys, in English and Spanish.
  Tested in `PaletteCarrierAppTests` (the rows by engine state, both languages, the keys, what a row asks for, the theme flip against the preference).

## Browse sessions and terminals with →

- **The rows**: Sessions and Terminal, in the list of views, have a browse list.
  Return or a click on them still goes to the view; → on the picked row opens the list inside the same box, and the palette stays open.
  On any other row → does nothing.
  → browses only while the field is empty or the caret is after the last letter with nothing selected; with the caret anywhere else in the text, or a selection, it moves the caret as in any field.
- **The footer**: while the picked row is Sessions or Terminal it says "→ to browse · esc to close"; on any other row it says "esc to close".
- **Sessions**: the field says "Filter sessions…" and the list is the sidebar's sessions grouped as its "By state" grouping does: Needs you, Unread, Idle and Asleep, then Working (a group with none is left out), the most recent first in each.
  A row is the session's title with its project under it; archived and snoozed sessions are not listed.
- **Terminals**: the field says "Filter terminals…" and the list follows the sidebar's Terminal list: the pinned ones under Pinned, the ones in no group under Standalone, then each group by its name.
  A row is the terminal's name with its folder under it; a terminal that is pinned and in a group is listed once, under Pinned.
- **Typing** narrows the list as in the first one (name, project or folder), and the groups stay in their order, each header drawn once with only the rows that match.
- **Going and coming back**: Return or a click opens that session or terminal and closes the palette, as the first list does.
  Esc, or ← while the field is empty, goes back to the first list, with its box empty; esc there closes.
- **Following the sidebar**: the list is read from the same lists the sidebar draws each time the box draws, so a session or terminal that opens, closes, is renamed or changes state with the list open shows at once.
- **In the code**: `PaletteRow.browse` is a `PaletteStep` whose content is `.live`, a function of the `PaletteInput` read at draw time (`CarrierCore/Palette/PaletteBrowse.swift`; `browseSessionRows` uses `sessionGroups(by: .status)` and `browseTerminalRows` the sections of `PaletteInput.terminals`).
  `PaletteRow.group` is the header a row sits under, and `PaletteStep.rows(_:input:)` narrows a step for what is typed.
  The view handles → and ← and draws the headers (`CommandPaletteView.swift`); `[PaletteStep].goBack()` and `leftArrowGoesBack(query:)` say what esc and ← do to the steps it keeps, and `rightArrowBrowses(query:selection:)` whether → browses, given the field editor's selected range.
  The words are the copy keys `paletteBrowseHint`, `paletteBrowseBackHint`, `paletteBrowseSessionsField` and `paletteBrowseTerminalsField` plus the sidebar's own group titles, in English and Spanish.
  Tested in `PaletteBrowseTests` (which rows browse, the groups and their order for fixture sessions and terminals, the filter, what Return opens, the lists read anew each time, the step back, where the caret lets → browse, both languages); the overlay, the keys' handling and the headers' look are looked at in the app, not unit tested.

## The empty box

- **Recent**: with nothing typed, the first group is the last rows the person picked in the first list (views, Settings pages, projects, sessions, terminals, actions), the most recent first, up to five; picking one again moves it to the top.
  A row that opens a second step (New session, New terminal with groups) counts when it is picked; the choices inside a step do not.
  With no history yet the group is absent.
- **Suggested**: the second group is New session and New terminal, plus three actions of the open view: with a session open Stop agent, Focus the message box and Copy last answer, with a terminal open New terminal tab, Split right and Rename terminal.
  A row already in Recent is not repeated here.
- **Titles**: "Recent" and "Suggested" (Recientes and Sugeridas in Spanish) over the first row of each group.
  Arrows, Return and esc work as in the ranked list.
- **Typing** anything replaces both groups with the ranked list; clearing the box brings them back.
- **What is kept**: the row ids, up to twenty, in the `palette.recent` preference (one id a line, no Settings page), so they survive closing the app.
  A row is looked up in the list as it is when the box opens, so a session or terminal that no longer exists, and an action of a view that is not open, drops out instead of showing a dead row.
  Going to a thing from the sidebar or a key, not through the palette, is not recorded.
- **In the code**: `PaletteHistory` (read and written through `AppPreferences`), `paletteEmptyGroups` and `PaletteGroup` (`CarrierCore/Palette/PaletteRecent.swift`); `CommandPaletteView` records the row in `pick` and draws the titles.
  The words are the copy keys `paletteGroupRecent` and `paletteGroupSuggested`.
  Tested in `PaletteRecentTests` (the groups with and without history, the order, the de-duplication, the dead rows, the cap, the history's round trip); the overlay is looked at in the app, not unit tested.

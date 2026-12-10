# A command palette to move and create from the keyboard

Status: spec

## Problem

Diego, who uses the app all day, wants to move through it and start things without the mouse, and the app does not let him.
He asked for it while using the app; the gap is checked against `CarrierCore/Shell/Shortcuts.swift` and the area docs.

What exists is a fixed set of keys for fixed places and actions: ⌘1 to ⌘5 for the views (Home, Sessions, Terminal, Carrier, Archive), ⌘N for a new session, ⌘⌥T for a new terminal, ⌘⌥↑ and ⌘⌥↓ for the next and previous session, and ⌘F, which searches only the list of the section that is open.
What does not exist is a way to go to one particular session or terminal by name from wherever he is, one place where every action can be found, or any way to learn a shortcut he does not remember: an action without a key, or whose key he forgot, is a trip to the menu bar or the sidebar.
Giving every action a key does not scale (the free combinations run out, and nobody remembers thirty).

It is fixed when, from anywhere in the window, a few keystrokes take him to any session or terminal he has and start a new one, and he stops reaching for the mouse for those.
There is no number behind that yet: it is a feel, and the prototype is where he found out what holds.

The first person it is for is a power user of the app (him); a newcomer who does not know the shortcuts is a second beneficiary, not the one who sets the shape.

## Solution

A **command palette** (the term is in the glossary): a floating box centred over the window, opened by ⌘P, with a field and one list under it that narrows as he types, driven wholly by the keyboard (arrows, return, esc).
It runs actions the app already has and goes to places it already shows, so it adds a door to them and no new behaviour.
The reference for how it looks and behaves is the prototype `docs/research/macos-app-design/explorations/command-palette.html` (the Palette tab for the box, the Scope tab for each option inside the modal); the settings he chose there are the ones below.

**What is in the list.**
One mixed list, no prefixes and no separate modes: views, sessions, terminals, projects, Settings pages and actions, ranked as he types.
Every row that has a key today shows it at its right, which teaches the keys as a side effect.
With the box empty it shows what he used last and a few suggested actions.
A word matches a row by its letters in order when the match is tight: a word of at least three letters, whose first and last matched letters are no further apart than twice its length, so "home" finds Home and not "Switch to the light theme".
Everything is named in English and Spanish, as the rest of the app.

**The 37 options** (26 the app already does, 8 that need a little wiring, 3 that are new):

- *Go to, views*: Home ⌘1, Sessions ⌘2, Terminal ⌘3, Carrier ⌘4, Archive ⌘5, Usage, Settings ⌘,.
- *Go to, things*: each open session (by title or project, the most recent first), each open terminal (by name or folder), the Settings pages (one entry per page, found with the Settings index; the rows inside a page are not mapped), and each project, which opens that project's page in Settings > Projects.
- *Browse*: from Sessions or Terminal in Go to, → lists them inside the palette the way the sidebar does (sessions by Needs you, Working, Unread, Idle; terminals by group), filterable by typing, while Return still opens the view itself.
- *Create*:
  - New session asks which project (last used first) as a second step inside the palette, then the first message.
    With text, Return starts the session with the project's defaults (agent, model, effort, access, where it works, base branch); with none, or with ⌘↵, it opens the draft with the project chosen, so nothing exists until a message is sent, as today.
  - ⌘↵ on a project row goes straight to that step for that project.
  - New terminal opens a standalone terminal; when terminal groups exist it asks standalone or which group in a second step, and with no groups it opens at once and asks nothing.
- *On the open session* (listed only while one is open): Stop agent ⌘., Archive session ⇧⌘A, Search sessions ⌘F, Focus the message box ⌘L, Copy last answer ⇧⌘C, Fold tool calls ⌥⌘E.
- *On the open terminal* (listed only while one is open): Rename terminal F2, New terminal tab ⌘T, Split right ⌘D, Split down ⇧⌘D, Zoom the pane ⇧⌘↵, Close the pane ⇧⌘W, Show or hide the terminal drawer ⌃⌘T.
- *Carrier*: Pause or resume intake, Check GitHub now, Start or stop Carrier (asking first when epics are running), none with a key.
- *App*: Keep the Mac awake for one hour, Dictate now, Switch light and dark theme.

**What it must not skip.**
A new session started from the palette must stop for the same reasons the draft does: an older host, and the draft's own blockers (no agent offered by the host).
It does not look at whether an agent is signed in or `git` is there: that is the first-run onboarding's, and an agent that cannot start fails with its own error ([ADR 0085](../adr/app/0085-carrier-no-longer-checks-the-health-of-the-machine-after-the-first-run.md)).
It shows the reason in the palette, as the draft shows it under its Send button, and sends nothing.

**Where it lives.**
Inside the window only: it opens while Carrier's window is the key window, as one more rebindable entry of the shortcut table, so Settings > Keybindings lists it and the person can move it.
While it is open the other table shortcuts do nothing, so a ⌘2 typed in the field cannot change the view behind it; ⌘P closes it, as Esc does.
Closing it gives the focus back to where it was.

What lost:

- More shortcuts, one per action (the ⌘⌥T way): it cannot go to a thing by name and runs out of combinations.
- Making ⌘F global: search only finds and cannot act, and its per-section scope is deliberate.
- A system-wide key, like Raycast: it needs the app in front of everything, focus handling and a permission story, and it can be added later on the same palette once the inside works; he chose the window first.
- Separate modes or prefixes for views, actions and things, and sections of one list: he chose one mixed list after seeing the three.
- A silent default for a creation that needs a choice (the project of a new session): it asks in a second step instead.
- ⇧⌘P, ⌘K or two keys: ⌘K is taken by clearing the terminal, and ⌘P is free in the whole app.

## Scope

1. From anywhere in the window, ⌘P opens the palette over it, also with a terminal pane holding the keyboard; ⌘P or Esc closes it.
2. Closing it, with or without an action, gives the keyboard back to the terminal pane or the message box that had it.
3. With the box empty it lists what was used last and a few suggested actions.
4. Typing narrows one mixed list by the matching rule above, and arrows, Return and Esc drive it.
5. Each row that has a key today shows it.
6. The seven views can be gone to by name.
7. Any open session can be gone to by title or project.
8. Any open terminal can be gone to by name or folder.
9. Any page of Settings can be gone to by name, in English or Spanish.
10. A project can be gone to, and it opens its page in Settings > Projects.
11. → on Sessions or Terminal lists them inside the palette, grouped as the sidebar groups them, filterable by typing.
12. New session lists the projects, last used first, and then asks for the first message.
13. A first message with text and Return starts the session with the project's defaults; an empty one, or ⌘↵, opens the draft with the project chosen.
14. When the host is older or the draft has a blocker of its own (no agent offered), the first message step shows that reason and starts nothing; a draft being written stays as it was.
15. ⌘↵ on a project row goes to the first message step of that project.
16. New terminal opens a standalone terminal, and asks standalone or which group only when groups exist.
17. The actions on the open session and on the open terminal are listed only while one is open, and each does what its menu item or key does today.
18. The Carrier controls and the App actions run what their menu bar item or Settings row runs, and Switch light and dark theme flips the colour scheme.
19. ⌘P is one more entry of the shortcut table, listed and rebindable in Settings > Keybindings, in English and Spanish.
20. While the palette is open the other shortcuts do nothing.

## Decisions

**Opening and focus.**
`ShortcutCommand` gets a `palette` case with ⌘P as its default, in the `goTo` group, and `ShortcutAction` a `palette` case that `WindowShell.perform` turns into a request the way `searchRequest` and `conversationRequest` already are (a request with a count that a view reacts to).
The palette is a SwiftUI overlay in the main window, not a separate panel: the window's key monitor in `WindowController` only takes events whose window is the main one, and it runs before the menu, so ⌘P reaches it even when a terminal pane is the first responder (the terminal store's own monitor takes only ⌘K, ⌘F, ⌘=, ⌘G and ⇧⌘G, and ⌘P is free in the menu and the code).
While it is open the monitor ignores every table action but `palette`.
There is no window-level focus restore today: focus is per view (`@FocusState`, the terminal session's own `focus()`).
On open, the palette records whether a terminal pane or the message box had the keyboard, and on close it gives it back through what exists: `CarrierTerminalStore.shared.focus(paneId:)` for a pane and a `conversationRequest(.focusBox)` for the message box; nothing else is restored, and when the action navigated, the view it landed on takes the focus as it does today.

**What the palette is built from.**
The logic is a pure model in `CarrierCore` (the items, the ranking and matching rule, the empty-box recents and suggestions, the steps of a creation, which actions are offered for the open view); the SwiftUI view in `Carrier` only draws it.
The sources are the shortcut table (titles and keys), the sessions and terminals lists the sidebar reads, the projects of each host (`ProjectsModel.thisMac` and `ProjectsHostsModel.shared.rows(ofHost:)`) for projects, and the Settings index for the page titles (the entries that are pages, not rows).
The terminal actions (new tab, splits, zoom, close pane, drawer) are not in the shortcut table: their keys are fixed in the Terminal menu, and the palette calls the same `TerminalMenuControls` actions the menu does.
Their names and keys are the menu's own, and a test pins that each one the palette offers has a menu item with that key.

**Settings.**
Both jumps already exist and need no new plumbing: `WindowController.showSettings(_ page:)` for a page, and `showSettings(place: SettingsPlace(.projects, path: [project.path]))` for a project's page, the call the session menu already makes.
Going to a row inside a page (its anchor scroll) lives in the Settings window's navigator and is not reachable from outside, so the palette goes to pages only.

**The first message.**
The palette builds its own `NewSessionModel`, constructed the way the app's one draft is, with the same host, and sends through it: `choose(folder:)` applies the project's defaults through the path the draft uses, the text is set, and `send()` builds the `SessionPlan` and returns the session id for the caller to select.
It does not drive the app's draft instance, because `send()` blanks the draft and `reopen()` clears its workspace, which would wipe a message he is writing.
There is no function that returns a blocker, so the palette composes the reason from the same properties the sheet does (`canSend`, then `olderHostNotice`, then `noAgentReason`), so the two cannot say different things.
An empty message or ⌘↵ does not send: it calls `PanelModel.startNewSession(in:)`, which opens the draft with the folder chosen, as ⌘N plus a project does today.

**Copy and docs.**
Every title, group, step and message is a copy key in English and Spanish (`design/copy/`), the `ShortcutCommand` title included, which the Settings index picks up for Keybindings on its own.
`docs/macos/` gets a page for the palette, and the page that lists the keys gets ⌘P.

**Testing seams.**

- Stories 3 to 13, 15 to 18: the pure palette model, tested in `Tests/CarrierCoreTests/Palette/` the way `SettingsIndexTests` tests the index, with fixture sessions, terminals and projects, in both languages, asserting the rows, their order and keys, the steps, and which actions are offered for each open view.
  Story 10's test asserts the place a project row opens, `SettingsPlace(.projects, [path])`.
- Stories 12 to 14: `NewSessionTests`, with its `FakeChat`: a palette-owned model sends the plan with the project's defaults (`host.plans`), refuses with each blocker's reason (`canSend`, `noAgentReason`, `olderHostNotice`), and a second model standing for the draft is left as it was.
- Stories 1, 19 and 20: `ShortcutsTests` (the default list, no default taken twice, reserved keys), `ShellTitlesTests` (the title in both languages), `WindowShellTests` (`shortcutAction` for ⌘P, and the request `perform` raises), `MainMenuShortcutsTests` for the terminal actions' keys, and `CarrierTerminalStoreTests` with a case that the store does not take ⌘P (`handleKeyDownEvent` returns the event).
- Story 2 and the overlay itself: no automated test.
  The repo has no view tests, and the focus passing between the window monitor, the terminal and SwiftUI cannot be observed from a unit test; they are checked in the real app, following `macos-ui-change` and the `--smoke-window` report.

## Out of scope

- A key that works in any app (later, on top of this).
- New actions that the app cannot do today: the palette only reaches what exists.
- Commands written by the person, or from a plugin.
- The chat's slash commands, which are the message box's (`ChatCommand`) and a different thing from this.
- Epics and slices as things to go to: he left them out for now.
- The rows inside a Settings page, the text size of the terminal and moving between terminal panes and tabs: left out of the first version.

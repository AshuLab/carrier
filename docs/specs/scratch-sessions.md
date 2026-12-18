# Scratch sessions

Status: spec
Source: AshuLab/carrier#2055

## Problem

Diego increasingly needs to fire a session that belongs to no project, as a disposable thing: review someone's code without forking or cloning it, ask something, look into a matter, try an MCP.
Today every session works in a folder and every folder a person uses becomes a project ([0063](../adr/projects/0063-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md): the preparation registers it, `register` in `sessions.ts`), so a throwaway session either needs a folder to be picked and leaves an entry in `projects.json`, or does not happen in Carrier and goes to a terminal.
He does not want the terminal: the sessions service is the engine he wants to use, with its states, subagents, titles and the MCP between sessions.
We know it is fixed when a person starts one with a click, the session shows like any other, and a few days later it and its files are gone without the person having done anything.

## Solution

A scratch session is an ordinary session with a folder of its own and no project; the decision and what it narrows are in [0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md), the term is in the [glossary](../glossary/sessions.md).
It lives in the sessions service, so the server decides and every front-end only shows it.
It depends on [the previous spec](agent-names-the-project-of-a-created-session.md) for one case: a scratch session that creates a session in a project.

**The server, `src/sessions/`.**
The host makes `<Carrier folder>/sessions/scratch/<uuid v4>`, empty and with no git, when the first message is sent, in the preparation like for any session ([0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md)), and never reuses it, so a new one never carries the context of an old one.
Opening the page to start one creates nothing, so abandoning it leaves nothing behind.
The row has a new `scratch` flag, an additive column with its migration; the workspace stays a plain folder.
It is not a new `workspaceKind` value, which every client decodes and an older one would fail on.
The preparation skips the registration in `register`, and `checkProjectFolder` in `folder.ts` refuses `sessions/scratch`, so a bug in one place does not put a uuid in `projects.json`.
A session a scratch session creates is another scratch session with its own folder; with the previous spec's `project` it creates one in that project instead.
Archive and delete never ask and never spare files, and the clock never spares them either: the folder goes with the session.
Two keys of their own in `sessions.json`, `scratchArchiveAfterDays` (3) and `scratchDeleteAfterDays` (7), drive the clock, with the rule of the existing pair (delete after archive), documented in `docs/configuration.md` and editable in Settings beside the others.
They are the server's settings, not the client's.
The host says it has scratch sessions in its `offers` ([0079](../adr/server/0079-a-host-says-its-own-models-and-accounts.md)), a new `scratch` field the client keeps for each host (the sessions hello lists no capabilities), and a client shows the ways in only for a host that says so; an older host's offers have no such field and read as none.
The plan names it with a new workspace kind, `scratch`, which an older host would refuse and which a client therefore never sends to a host that does not say it has scratch sessions.

**The package's core, `apple/Sources/CarrierCore`.**
This is where the rules live, so the iPhone gets them with no work of its own.
The row's decoding gains `scratch`; its contract fixture in `apple/Tests/Fixtures` is written by the TypeScript tests (`UPDATE_FIXTURES=1 pnpm test`) and decoded by the Swift tests of the package.
In the list by workspace, Scratch is a group of its own, first after Pinned, and the group is told apart by the flag and not by its name, so a project called Scratch is another group.
By age or by state there are no project groups, so scratch sessions mix with the rest and the row says "Scratch" where the others say their project (`Sessions/Sessions.swift`, `Chat/SessionRows.swift`).
On the Archive page they are tagged "Scratch" and carry the note the page already writes ("Deletes in N days", "Deletes soon"), never "Kept because its worktree has unsaved work" (`Chat/ChatArchive.swift`).
The place a scratch row names is "Scratch folder" where a project row says its branch or "Base folder", and the page header subtitle is "Scratch".
The shortcut `⌥⌘N` goes in `Shell/Shortcuts.swift` (free today: `⌘N` is New session and the only `⌥⌘` keys are the arrows and `E`), and the copy keys in `design/copy` (`pnpm design`); the app's Spanish copy may say Borrador, the name stays Scratch in code and docs.

**The package's pieces, `apple/Sources/CarrierUI`.**
`ProjectIcon` takes a `scratch` flag from the row: a dashed square, neutral grey when hovered or selected and never a project colour.
The dashed outline is a `strokeBorder` with a dashed `StrokeStyle` drawn by the tile itself, in plain SwiftUI that builds on both platforms (`EmptyStateView` draws its dashed card the same way), not an SVG: the iPhone's SVG renderer does not read dashes.
The glyph inside is the iconography's, which is settled elsewhere, so this feature adds no icon work.

**The Mac app, `macos/Sources/Carrier`.**
Nothing about a scratch session is decided here except where its buttons, menus and shortcut sit, decided with [the prototype](../research/macos-app-design/explorations/scratch-sessions.html) (the whole window, drawn from the code): a scratch icon button in the Sessions row of the sidebar beside its "+" (a hover action, like the others) and in the header of the Sessions page between Filter and "+ New session" (an icon alone on a glass capsule), in `SessionsSidebarView` and `SessionsHomeView`.
The "+" that each project group header shows on hover gets its counterpart on the Scratch group.
Each opens the New session page with the workspace already set to Scratch ("Work in Scratch", no branch or worktree in the sentence, one line saying it is a new empty folder, not a project, kept a few days), the defaults of `newSession` (agent, model, access) and the cursor in the message field; the person writes and sends.
The workspace chooser in `NewSessionView` lists Scratch first, so it can be picked there and changed back to a project.
The shortcut is also in the File menu, the Dock menu and the menu bar item, in `Carrier/App`.

**The iPhone, `ios/`.**
Its new session starts by choosing the project among those of every server that answers, grouped by server ([iPhone app design](../research/ios-app-design/README.md)), so Scratch is the first row of the group of each server that says it has scratch sessions, with the dashed tile and no branch chip, only a plain note that the folder is new and empty, and the rest of the flow is the same; the way in is those two taps and no long-press.
Its screens are the iPhone epic's ([spec](iphone-app.md), #2036), which is not built yet (`ios/` is an empty shell), so this epic leaves the server, the capability and the package ready and that epic's new-session ticket takes Scratch as one of its rows.

The docs of the same change: `docs/ui.md` and `apple/Sources/CarrierUI/COMPONENTS.md` if a piece is added, `docs/macos/sessions.md` and `docs/macos/new-session.md`, and the CHANGELOG.

## Scope

1. A scratch session gets a folder when the first message is sent - done when sending the first message of a scratch plan makes an empty folder with no git under `sessions/scratch/<uuid v4>` and prepares the session there with no branch and no worktree, a second one gets another folder, and a plan that is never sent leaves nothing on disk - seam: `sessions.test.ts` (`openPlan` over the fakes, a temp Carrier folder) and `db.test.ts` for the additive `scratch` column.
2. A scratch session is never a project - done when after the preparation `projects.json` is unchanged and `checkProjectFolder` refuses a folder under `sessions/scratch` - seam: `folder.test.ts` and `sessions.test.ts`.
3. It works like any session - done when a scratch session shows the working, waiting and subagent states, takes the permission levels, gets its title from the text generator and has the sessions MCP with its tools pre-approved - seam: the existing `sessions.test.ts`, `levels.test.ts` and `mcp.test.ts` cases run with a scratch plan.
4. A session created from a scratch session lands where it should - done when `session_create` without `project` from a scratch session makes another scratch session with its own folder, and with `project` makes one in that project - seam: `mcp.test.ts`.
5. The clock runs on its own keys - done when `scratchArchiveAfterDays` (3) and `scratchDeleteAfterDays` (7) archive and delete scratch sessions and only them, a delete value not above the archive one is refused like the existing pair, and the other sessions keep their own keys - seam: `config.test.ts` and `sweep.test.ts`.
6. Deleting a scratch session takes its folder - done when archive and delete, by the person or by the clock, ask nothing and remove the folder with its files, unsaved work included - seam: `sweep.test.ts` and `sessions.test.ts`.
7. The host says it has scratch sessions - done when `offers` carries `scratch` and the client reads it, an older host's offers without it reading as none - seam: `offers.integration.test.ts` and `server.test.ts` for the reply, the decoding in `apple/Tests/CarrierCoreTests` (host offers).
8. The list row carries `scratch` - done when the `list` fixture in `apple/Tests/Fixtures` has it and the Swift decoding reads it, an older host's row without it reading as false - seam: the fixture test (`UPDATE_FIXTURES=1 pnpm test`) and `apple/Tests/CarrierCoreTests/Sessions`.
9. The list groups it by the rule - done when by workspace Scratch is a group first after Pinned and a project called Scratch stays its own group, and by age and by state scratch rows mix with the rest and read "Scratch" where the others read their project - seam: `sessionGroups` in `apple/Tests/CarrierCoreTests/Sessions` and `Chat`.
10. Archive tells it apart - done when a scratch row is tagged "Scratch", carries "Deletes in N days" or "Deletes soon" and never "Kept because its worktree has unsaved work" - seam: `archiveNote` and `archivedGroups` in `apple/Tests/CarrierCoreTests/Chat`.
11. Its tile is its own - done when `ProjectIcon` with `scratch` draws the dashed outline, neutral grey when hovered or selected and never a project colour, on macOS and iOS - seam: `apple/Tests/CarrierUITests` - no tests for the pixels themselves if the package has no render check: look at it with the `macos-ui-change` skill.
12. A person starts one from the Mac - done when the sidebar row button, the header button and the Scratch group "+" open New session with workspace Scratch, the line about the new empty folder and the cursor in the message field, only for a host that has the capability, and sending makes the scratch plan; the chooser lists Scratch first and can change it back to a project - seam: the shortcut table and copy in `apple/Tests/CarrierCoreTests/Shell` and `Copy`, the rest no tests: views, checked with the `macos-ui-change` skill and the fixture smoke check.
13. A shortcut and the menus reach it - done when `⌥⌘N` starts a scratch session and the File, Dock and menu bar items do too, and `⌘N` still opens New session - seam: `Shortcuts` tests in `apple/Tests/CarrierCoreTests/Shell` (no clash with the table), menus no tests: checked in the app.
14. The settings and the docs say it - done when Settings edits the two keys, `docs/configuration.md`, `docs/ui.md`, `docs/macos/sessions.md`, `docs/macos/new-session.md` and the CHANGELOG describe it, and `pnpm design:check` passes with the Spanish copy - seam: `pnpm design:check` for the copy, the rest no tests: prose.

## Decisions

- The shape is in [0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md): a flagged row, a folder made at the first message, never registered, deleted with the session, its own clock keys.
- The Scratch group is first after Pinned in the list by workspace; Diego chose it on 2026-12-18 over letting it fall by name.
- On the iPhone the way in is Scratch as the first row of each server's project choice, two taps; Diego chose it on 2026-12-18 over adding a long-press on "+".
- A project called Scratch is a different group: the group is keyed by the flag, not by its title.
- The offer is a field of `offers`, not of the hello: the sessions hello lists no capabilities and `offers` is what the client already keeps for each host.
- The plan's workspace gets a `scratch` kind on the wire; a client sends it only to a host that offers scratch.
- This epic depends on [the previous one](agent-names-the-project-of-a-created-session.md) (#2054) for the story that creates a session in a project, and is blocked by it: its slices start once #2054 is merged, so the epic branch is synced with `main` first.
- `⌥⌘N` is free in the table of `Shortcuts.swift` today, so it is not an open question.
- The migration of `sessions.db` is additive; if the iPhone epic's first server ticket (the marks of [0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)) lands first or second, whichever is second regenerates its migration with `pnpm db:generate` on top of the other.
- A plan with an empty folder and no repository must prepare with no branch and no worktree; story 1's test settles it when the slice is built, since `createSession` already handles a folder with no branch.
- Lost:
  - A menu on New session, the way in only through the workspace chooser and a button on the Sessions page only: the prototype drew all four, and the icon in the row and the header won.
  - Creating the folder at the click: it leaves empty folders and contradicts 0018.
  - Registering each folder as a hidden project: it fills the file with uuids, and the project removal rules are about the person's folders.
  - A single Scratch project with a worktree per session: it is not a repository.
  - A `workspaceKind` value: it breaks older clients.
  - Sparing unsaved files like a worktree: here the files are the disposable part.
  - The existing 15 and 30 days: a scratch session should go in days.
  - Saving a scratch session as a project: not wanted, what is worth keeping starts in a project.
  - An extra MCP or a `.mcp.json` per session: the sessions MCP is already there, anything more is a feature for every session.
  - Sandbox, Draft, Throwaway and Ephemeral as names: Sandbox promises an isolation there is none of, Draft is taken by New session draft.
  - The Scratch group by name: it would fall last, among the projects.
  - A long-press on "+" in the iPhone: a hidden gesture, and with several servers it must ask which.

## Out of scope

- Turning a scratch session into a project.
- A sandbox: the folder is only a folder and the agent can leave it, as in any session.
- Adding MCP servers or other configuration to one session; that is a separate feature for all sessions.
- Scratch sessions on a host other than the one that created them; each host has its own and its own clock.
- The iPhone's screens for it: the row in its project choice is a ticket of [the iPhone epic](iphone-app.md) (#2036); the list, the tile and Archive already work there because their rules are in the shared package.
- Anything about the engine's epics.

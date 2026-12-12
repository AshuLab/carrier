# Files

A read-only panel to the right of the conversation shows the folder the session works in, without leaving the window.
Why it was built and what comes next: the [spec](../specs/file-explorer.md).

## What the person sees

- **The Files button** is in one capsule with the Terminal button, at the right of the session's header.
  It opens and closes the panel and is filled while the panel is open.
  A draft, and a session whose folder is still being prepared, have no Files button.
- **The header of the panel** has the folder's name, its branch when it is a repository, a menu (⋯) with **Show generated**, and a close button.
- **The tree** shows the folder's content, folders first, each with the file icon of the set chosen in Appearance.
  A folder's content is read when it is opened, and read again each time it is opened again.
  A link that leads to a folder inside the session's folder opens like a folder; any other link is drawn as a link.
  A file git ignores is shown, dimmed.
- **What is not listed**: `.git`, always, and a generated folder (`node_modules`, `dist`, `.build`, `DerivedData`, `target` and the like) that git ignores, or, with no git, one with such a name.
  **Show generated** brings the generated folders back, until the app quits.
- **A folder with more than 2,000 entries** shows the first 2,000 and a line at its end that says it was cut.
- **The keyboard**: up and down walk the rows, right opens a folder and then goes into it, left closes it and then goes to the folder that holds the row, Home and End go to the ends, and Return or Space opens or closes.
  VoiceOver reads each row's name, kind, state and level.

Selecting a file does nothing more yet.

## States

- **Reading**: the panel says it is reading the folder, and a folder being opened has placeholder rows.
- **An empty folder** says so; a folder whose entries are all generated says they are hidden, with Show generated.
- **A folder that is gone**, the session's own, says the folder is not there.
- **A host that does not answer**: the tree that was read stays, under a notice, and the panel reads again every five seconds.
- **A host with an older Carrier** says that it needs a newer one.
- **A refusal** (a link that leads out of the folder) and **a read that failed** (no permission) say their words over the tree; the folder stays closed.

It reads the host of the session, so it is the same for a session of This Mac and of a remote host.
Reading wakes no agent and does not keep a session from closing when idle.
Whether the panel is open and what is expanded are kept while the app runs, not across restarts.

## Where it lives in the code

`CarrierCore/Files/` has the model (`FileExplorerModel`) and the tree's rows and keys (`FileTree.swift`), `CarrierUI/Rows/FileTree.swift` draws the tree and `Carrier/Features/Files/FileExplorerPanel.swift` the panel.
The host answers `sessionRoot` and `sessionFolder` (`src/sessions/explorer.ts`, [the protocol](../specs/sessions-service.md#the-socket)).
Tests: `FileExplorerTests` drives the model through `FixtureServer` (the golden `chat-explorer.json`), `explorer.test.ts` the service against real folders.

Under `--fixture` every session shows one made-up tree, whose folders `locked`, `moved`, `shared`, `slow` and `large` show a failed read, a folder gone, a refusal, a folder on its way and a cut one.
With `--fixture Tests/Fixtures`, these sessions show the other states: "Explore the pricing page layout" (empty), "Fix the sidebar order" (all generated), "Wait for CI on the release" (older host), "Write the changelog entry" (folder gone), "Review the diff of the scheduler change" (reading, then not answering) and "Build the dev app" (not answering).
"Prepare the staging branch" has no Files button.

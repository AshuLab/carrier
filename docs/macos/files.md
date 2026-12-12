# Files

A read-only panel to the right of the conversation shows the folder the session works in, without leaving the window.
Why it was built and what comes next: the [spec](../specs/file-explorer.md).

## What the person sees

- **The Files button** is in one capsule with the Terminal button, at the right of the session's header.
  It opens and closes the panel and is filled while the panel is open.
  A draft, and a session whose folder is still being prepared, have no Files button.
- **The header of the panel** has the folder's name, its branch when it is a repository, a menu (⋯) with **Show generated**, and a close button.
- **All files / N changed**, under the header of a session in a repository: the second choice counts the changed files and shows only them, as a flat list by name with each file's folder.
- **The tree** shows the folder's content, folders first, each with the file icon of the set chosen in Appearance.
  A folder's content is read when it is opened, and read again each time it is opened again.
  A link that leads to a folder inside the session's folder opens like a folder; any other link is drawn as a link.
  A file git ignores is shown, dimmed.
  A changed file has a letter at the right: **M** modified, **A** added and tracked by git, **U** not tracked by git.
  A folder with changes inside has a dot.
- **What is not listed**: `.git`, always, and a generated folder (`node_modules`, `dist`, `.build`, `DerivedData`, `target` and the like) that git ignores, or, with no git, one with such a name.
  **Show generated** brings the generated folders back, until the app quits.
- **A folder with more than 2,000 entries** shows the first 2,000 and a line at its end that says it was cut.
- **What counts as changed**: what differs from the state of the folder before the session's first message, committed by the agent or not, whoever wrote it.
  A deleted file (**D**) is only in the list of changed ones.
  Ignored files never count, nor does an untracked file over 10 MB that was there before, or a repository inside the folder.
  A folder under a repository counts only what is under it, and a fork counts from the files it was opened with.
  The list has at most 2,000 files and says so when it was cut; the count is the whole.
  The changes are read when the panel opens and when a folder is opened.
- **The keyboard**: up and down walk the rows, right opens a folder and then goes into it, left closes it and then goes to the folder that holds the row, Home and End go to the ends, and Return or Space opens or closes.
  VoiceOver reads each row's name, kind, state and level.

- **The preview** opens beside the tree when a file or a folder is picked, with a click or Return.
  The panel grows for it, as far as the conversation keeps its room, and when it is narrow the tree and the preview are shown one at a time, with a back button before the file's name.
  A text file, a script too, is drawn with line numbers and the app's code colours, in the monospace font and wrapping chosen in Appearance.
  A file over 1 MiB is drawn cut at 1 MiB, under a notice that says so.
  **A Markdown file** (`.md`, `.markdown`) is drawn as the conversation draws an agent's message, under two tabs, **Preview** and **Source**; Source is the text with line numbers like any other.
  The tab stays while the file is read again; another file starts on Preview.
  **An image** up to 5 MiB is drawn at its own size, or smaller to fit the width, on a quiet tile with its pixels and its size under it (`1,024 × 768 px · 312 KB`).
  Bytes that the Mac cannot decode as a picture are shown as a binary file.
  **A folder**, picked in the tree or from a crumb, is listed in the preview: icon and name, size and date, folders first, a click on an entry opens it (a folder opens in the tree too, with the folders above it; a file opens in the preview).
  Picking a folder in the tree also opens or closes it there, as before; a folder with more than 2,000 entries lists the first 2,000 under a notice that says so; an empty folder says it has no files, and one whose entries are all generated says they are hidden, with Show generated.
  **The breadcrumbs** at the top of the preview name the path of what is open, from the session's folder: each folder is a button that opens its list in the preview and shows it in the tree, and the last step is the open item.
  When the path does not fit they collapse to the session's folder, a "…" menu with the folders in between and the last steps, and in the end the open item is cut in the middle.
  What the host cannot draw says why, with what can be done:
  - **A probable secret** (`.env`, `*.pem`, `*.key`, `id_rsa` and the like, by its name or the name it leads to) shows nothing until **Show anyway** is pressed; the next file asks again.
  - **An app or an installer** is offered in Finder only; its bundle opens as a folder in the tree and also in the preview.
  - **A binary** and **a file too large** (an image over 5 MiB) offer **Open with the system's app**, and Show in Finder.
  - **An empty file**, **a file that is gone** and **a link that leads out of the folder** say so.
  - **A file that cannot be read** (no permission) says so over the preview, in red.
  Open with and Show in Finder are for a session of This Mac only, and Open with only for what a click with ⌘ on the file's name would open today, so a script or an app is never opened from the panel.
  Another host's files are not on this Mac's disk, so it offers neither.

## States

- **Reading**: the panel says it is reading the folder, and a folder being opened has placeholder rows.
- **An empty folder** says so; a folder whose entries are all generated says they are hidden, with Show generated.
- **No changes**: the list of changed files says nothing differs from when the session began.
- **Changes not tracked**: a folder with no git, a session with no message yet or one whose state could not be kept says once that changes are not tracked here, with no marks, count or filter.
- **The changes on their way** or **not read**: the list says it is reading them, or says why over the tree.
- **A folder that is gone**, the session's own, says the folder is not there.
- **A host that does not answer**: the tree that was read stays, under a notice, and the panel reads again every five seconds.
- **A host with an older Carrier** says that it needs a newer one.
- **Reading a file or a folder** says so in the preview, and one read again keeps what it showed.
  A host that does not answer leaves the file as it was, under its notice, and the panel reads it again with the tree.
- **A refusal** (a link that leads out of the folder) and **a read that failed** (no permission) say their words over the tree; the folder stays closed and has no preview.
- **A folder that is gone** says so in the preview when it was the one picked, and the tree has it closed.

It reads the host of the session, so it is the same for a session of This Mac and of a remote host.
Reading wakes no agent and does not keep a session from closing when idle.
Whether the panel is open and what is expanded are kept while the app runs, not across restarts.

## Where it lives in the code

`CarrierCore/Files/` has the model (`FileExplorerModel`) and the tree's rows and keys (`FileTree.swift`), `CodeLines.swift` splits a text into numbered, coloured rows and says the ways out of a file, `CarrierUI/Rows/FileTree.swift` draws the tree, `CarrierUI/Rows/CodeView.swift` the text, `CarrierUI/Rows/FileList.swift` a folder's entries, `CarrierUI/Rows/ImagePreview.swift` a picture, `CarrierUI/Layout/Breadcrumb.swift` the path, `Carrier/Features/Files/FileExplorerPanel.swift` the panel, `FilePreviewView.swift` the preview and `FolderPreviewView.swift` a folder's, and a Markdown file's, body.
`FilePreviewKinds.swift` says what is Markdown, measures a picture from its bytes and makes the breadcrumbs.
The host answers `sessionRoot`, `sessionFolder`, `sessionFile` and `sessionChanges` (`src/sessions/explorer.ts`; the state before the first message is kept by `src/sessions/snapshot.ts`, [the protocol](../specs/sessions-service.md#the-socket)).
Tests: `FileExplorerTests` drives the model through `FixtureServer` (the golden `chat-explorer.json`), `FilePreviewTests` the preview's model (Markdown, images, folders, crumbs), `explorer.test.ts` and `start-state.test.ts` the service against real folders and repositories.

Under `--fixture` every session shows one made-up tree, whose files `.env.local` (a secret), `setup.pkg` (an installer), `backup.bin`, `docs/broken.png` (bytes that are not a picture, so a binary), `wallpaper.png` (too large), `empty.txt`, `gone.md`, `escape` (a link out), `server.log` (cut), `locked.txt` (a failed read) and `slow.txt` (on its way: the host never answers it) show each state of the preview, `docs/logo.png` is an image, `README.md` and `docs/ui.md` are Markdown (the second has a table, a list, a quote and code) and `docs/guides/getting-started/` is a path deep enough to collapse its breadcrumbs, and whose folders `locked`, `moved`, `shared`, `slow` and `large` show a failed read, a folder gone, a refusal, a folder on its way and a cut one, and `docs` and `empty` a folder listed and an empty one.
With `--fixture Tests/Fixtures`, these sessions show the other states: "Explore the pricing page layout" (empty), "Fix the sidebar order" (all generated), "Wait for CI on the release" (older host), "Write the changelog entry" (folder gone), "Review the diff of the scheduler change" (reading, then not answering) and "Build the dev app" (not answering).
The tree marks seven changed files; "Fix the flaky login test" (not tracked), "Which database should we use for the cache?" (no changes), "Port the usage chart to the new colors" (changes on their way), "Drop the legacy checkout flow" (changes not read) and "Add dark mode to the landing page" (a cut list) show the states of the changes.
"Prepare the staging branch" has no Files button.

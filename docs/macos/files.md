# Files

A read-only panel to the right of the conversation shows the folder the session works in, without leaving the window.
Why it was built and what comes next: the [spec](../specs/file-explorer.md).

## What the person sees

- **The Files button** is in one capsule with the Terminal button, at the right of the session's header.
  It opens and closes the panel and is filled while the panel is open.
  A draft, and a session whose folder is still being prepared, have no Files button.
- **The header of the panel** has the folder's name, its branch when it is a repository, a menu (⋯) with **Show generated**, a button that fills the window (and goes back) and a close button.
- **The width**: the edge of the panel, in the gap between it and the conversation, is dragged to make it wider or narrower, from 316 points to what leaves the conversation 440; VoiceOver finds it as an adjustable value and moves it 24 points a step.
  The edge between the tree and the preview is dragged the same way (VoiceOver finds it as an adjustable value too): the tree is 230 points wide until it is dragged, and stays between 160 and what leaves the preview 240; the width is kept with the session.
  With no width chosen the panel is 316 points wide and, with a file open, as wide as the conversation's room allows, up to 720.
  **Fill the window** (the first button of the header) makes the panel as wide as the whole detail, over the conversation, which stays where it is, hidden and out of reach; the same button goes back to the width chosen.
- **The changed toggle**, beside the filter by name, for a session in a repository: a button that stays pressed, with a filter mark and the number of changed files; pressed, it shows only them, as a flat list by name with each file's folder (its tooltip says "All files" then, which is what a click does).
- **The filter by name**, at the top of the tree's column (not across the whole panel), a search field ("Filter files by name"): what is typed is asked of the host, which looks through the whole folder, folders that were never expanded included, and the list of the files it found takes the tree's place, best first and at most 50, each name with its folder after it and the letter of a changed one.
  A click or Return on a file opens it in the preview and opens the tree down to it; the list stays for the next one, and clearing the filter (the x, esc, or the button of the notice) brings the tree back with the folders open.
  In a narrow panel the file takes the list's place and the filter is cleared.
  It looks at what the tree shows: no `.git`, no generated folder (Show generated does not change that), and a file git ignores is found; a probable secret is found by its name, as nothing of its content is read.
  While it is asked the list says it is searching, keeping the files of the words before when there are any; with no match it says so and offers **Clear filter**; and a host that cannot answer says so in its notice.
  The changed toggle is off while a filter is typed. In a narrow panel with a file open the tree is not drawn, so neither are the filter and the toggle until the person goes back to the tree.
  A link of the conversation clears the filter, so the tree shows the file.
- **The quick open** (⇧⌘O, or View > Quick Open…) is the command palette's box with a field for the name of a file: it opens over the window for the open session, also with the panel closed, and asks the same host the same search as the filter.
  Typing lists the files best first with their folder and, for a changed one, its letter; ↑ and ↓ move, Return or a click picks one, and esc, ⇧⌘O again or a click on the dimmed window close it.
  Picking a file closes the box, opens the panel if it was closed, opens the tree down to the file and shows it in the preview.
  Nothing typed says how to search, a search on its way shows the loading state, no match says so, and a host that cannot answer says it in its notice; the footer says "only the best 50 matches are shown" when the host cut them.
  A draft, a session whose folder is not prepared yet and any page that is not a session do nothing with the key.
  It is an entry of Settings > Keybindings, in Go to, that can be moved or cleared; it does not touch ⌘P, which stays the command palette's, and ⌘F still searches the section of the sidebar.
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
  The changes are read when the panel opens, when a folder is opened and when the folder changes (see **It follows the folder**).
- **It follows the folder** while the panel is open: when files change under the session's folder, or the agent's turn ends, the host says so and the panel reads again the root, the folders that are open, the open file and the changes.
  What it showed stays until the answer arrives, with its scroll and selection, so nothing blinks.
  A burst of changes (a build, a checkout) is one read each half second at most, and what happens under `.git` or in a generated folder (`node_modules`, `dist`) is not noticed.
  After a reconnect the panel reads again, as what changed while the host was away was never said.
  A host that does not push is read only when the person acts.
- **This file changed**: when the content of the open file changes while it is open, a card over the preview says "This file changed", with **View changes**, which opens the Changes tab, and **Dismiss**.
  It names no one: it does not say whether the agent, a tool or the person changed it.
  It is not said while the Changes tab is shown (which draws the new diff itself), for a file that has no Changes tab, nor in a folder whose changes are not tracked.
- **A link in the conversation** opens the panel at the file it names, if the panel was closed, expands the tree down to it and shows it in the preview at its line, which is scrolled to the middle and drawn on a fill of the accent (`a.ts:42`).
  A link to a folder expands it in the tree and chooses it.
  A file or folder inside a generated folder that the tree hides (`node_modules`) shows its branch only, with the rest of the generated ones still left out and **Show generated** still off.
  The filter of changed files is left, so the tree shows the file.
  What the conversation does with a link, and on which host, is in [chat](chat.md#files-the-agent-names-are-links).
- **The keyboard**: up and down walk the rows, right opens a folder and then goes into it, left closes it and then goes to the folder that holds the row, Home and End go to the ends, and Return or Space opens or closes.
  VoiceOver reads each row's name, kind, state and level.

- **The preview** opens beside the tree when a file or a folder is picked, with a click or Return.
  The panel grows for it, as far as the conversation keeps its room, and under 560 points wide the tree and the preview are shown one at a time, with a back button before the file's name; wider, they are side by side, which is what filling the window gives.
  A text file, a script too, is drawn with line numbers and the app's code colours, in the monospace font and wrapping chosen in Appearance.
  A file over 1 MiB is drawn cut at 1 MiB, under a notice that says so.
  **A Markdown file** (`.md`, `.markdown`) is drawn as the conversation draws an agent's message, under two tabs, **Preview** and **Source**; Source is the text with line numbers like any other.
  The tab stays while the file is read again; another file starts on Preview.
  **An image** up to 5 MiB is drawn at its own size, or smaller to fit the width, on a quiet tile with its pixels and its size under it (`1,024 × 768 px · 312 KB`).
  Bytes that the Mac cannot decode as a picture, and a picture of more than 40 million pixels (a small file can say 30,000 by 30,000 and take a gigabyte to decode), are shown as a binary file.
  **A folder**, picked in the tree or from a crumb, is listed in the preview: icon and name, size and date, folders first, a click on an entry opens it (a folder opens in the tree too, with the folders above it; a file opens in the preview).
  Picking a folder in the tree also opens or closes it there, as before; a folder with more than 2,000 entries lists the first 2,000 under a notice that says so, centred at the bottom of the preview; an empty folder says it has no files, and one whose entries are all generated says they are hidden, with Show generated.
  **The breadcrumbs** at the top of the preview name the path of what is open, from the session's folder: each folder is a button that opens its list in the preview and shows it in the tree, and the last step is the open item.
  When the path does not fit they collapse to the session's folder, a "…" menu with the folders in between and the last steps, and in the end the open item is cut in the middle.
  What the host cannot draw says why, with what can be done:
  - **A probable secret** (`.env`, `*.pem`, `*.key`, `id_rsa` and the like, by its name or the name it leads to) shows nothing until **Show anyway** is pressed; the next file asks again.
  - **An app or an installer** is offered in Finder only; its bundle opens as a folder in the tree and also in the preview.
  - **A binary** and **a file too large** (an image over 5 MiB) offer **Open with the system's app**, and Show in Finder.
  - **An empty file**, **a file that is gone** and **a link that leads out of the folder** say so.
  - **A file that cannot be read** (no permission) says so in the middle of the preview, where its content would be, as an empty state with a red mark; a problem the person can solve (the host is down or too old, a request refused) is the same with an orange one. Beside content that is already drawn it stays a notice above it.
  Open with and Show in Finder are for a session of This Mac only, and Open with only for what a click with ⌘ on the file's name would open today, so a script or an app is never opened from the panel.
  A symbolic link (a link row of the tree) has only Show in Finder: the rules apply to the name it resolves to, which may be a secret or outside the folder, and a link out is not followed.
  Another host's files are not on this Mac's disk, so it offers neither.
- **Around the preview**, in its header: **Back** and **Forward** (arrows, before the breadcrumbs) walk through what was opened in the panel, a file or a folder's list, from the tree, a link or a crumb.
  They are off at the ends; opening something new drops what was ahead, a file opened by a link comes back at its line, and one that is gone since shows its missing state.
  The history keeps the last 50 places, and starts over with the app (the file the app was left with is its first place).
  ⌘[ and ⌘] stay the window's: back and forward in the panel are only these buttons.
  **Copy the content** (at the right of the header) puts the file's text on the pasteboard and shows a check for a moment, which VoiceOver says too.
  It copies what the preview draws as text: a file cut at 1 MiB gives that much (its tooltip says so), a probable secret only once **Show anyway** was pressed, and a file that is not drawn as text (an image, a binary, an empty or a missing one, a folder), or the Changes tab, has no button.
  **Find in the file** (the magnifier, or ⌘F while the keyboard is in the preview, that is, after a click in it or in its find field) opens a bar under the tabs: the count ("2 of 5", "No results"), up and down to move between matches (Return and ⇧Return too), and Esc or the close button to leave.
  It looks for the typed text as it is, without regard to case, in each row of the text; every match is drawn on a fill of the accent and the current one on a stronger fill, scrolled to the middle.
  A Markdown file is shown as its Source while it is searched, since that is the text the bar looks in; at most 10,000 matches are kept ("1 of 10,000+").
  A line that wraps into rows by its length (over 2,000 characters) is not found across the break.
  Another file, or closing the file, closes the bar.
  ⌘F anywhere else (the tree, the conversation, the sidebar) searches the sidebar's section, as before.
- **Selecting lines**: in the text of a file, a click on a line number selects the line, ⇧-click goes on from the last one to make a range, and a click on the only line selected, or on the text, lets go of it.
  The selected lines are drawn on a stronger fill of the accent, and a long line that wraps is selected as a whole.
  Once the text has the keyboard, up and down select the first line or move the selection, ⇧ with them makes it grow or shrink, Return attaches it and Escape lets go of it.
  A bar of glass floats at the foot of the text with what is selected (`Line 36`, `3 lines · 36–38`), **Copy**, **Attach to message** and a button that lets go.
  Copy puts the text of the lines on the pasteboard, with the file's own line breaks.
  Only a file drawn as text has lines to select: a withheld one (a probable secret before Show anyway), an image, a folder, and the Changes tab have none, and another file starts with no selection.
- **Attaching** puts a chip at the end of what is typed in the session's message box: the file's path, and after a colon the line or the lines, `src/a.ts:36-38` or `src/a.ts:36`.
  The box draws it as a pill with a file's icon; it is only text, so it is sent as those words, the host is told nothing else and a message has no new kind of reference.
  It is removed before sending as the other pills are: the caret crosses it and Delete takes it out as one.
  A word at the bottom of the panel says it was attached.
  What is attached is the reference and never the text of the lines, so a probable secret can be named without showing it.
  With the panel filling the window the box is hidden under it, and the chip waits there for the person to go back.
- **The menu of a row** (right-click on a file or a folder of the tree) offers **Attach to message** (a file, not a folder) and **Copy path** (the path from the session's folder), and for a session of This Mac only **Show in Finder** and **Open with the system's app**.
  Open with is offered for a file the panel does not withhold, under the rule the preview has for a file it does not draw: not for a probable secret (by its name), and only for what a click with ⌘ on its name would open, so a script or an app is never opened from the panel.
  A symbolic link (a link row of the tree) has only Show in Finder: the rules apply to the name it resolves to, which may be a secret or outside the folder, and a link out is not followed.
  Another host's files are not on this Mac's disk, so its sessions have only the first two.
- **The Changes tab**: a changed file of a repository (not a folder whose changes are not tracked) has two tabs under its name, **File** and **Changes**.
  Changes draws how the file differs from the state of the folder before the session's first message: the removed lines in red and the added ones in green, with git's three lines of context and a quiet row for each hunk's range, **Unified** (one under the other) or **Side by side** (removed on the left, added on the right).
  The choice is the one of Settings › Chat › Diff style, so the conversation's edits read the same way.
  A deleted file, picked in the changed filter, opens on its changes, which are its removed lines; its File tab says it is gone.
  Whoever is reading the changes of a file goes on reading those of the next one picked.
  A diff is cut at 1,000 rows and 2,000 characters a line, and says so over the rows.
  What there is nothing to draw says why: **no changes** (the file is as it began, or only its mode moved), **a binary**, **too big** (a diff of over 20,000 lines, or a new file over 1 MiB) and **a probable secret**, whose changes are withheld until **Show anyway** is pressed (the next file asks again, and so does its content).
  Nothing of the repository runs to make it: no filter, hook, textconv or external diff.

## States

- **Reading**: the panel says it is reading the folder, and a folder being opened has placeholder rows.
- **An empty folder** says so; a folder whose entries are all generated says they are hidden, with Show generated.
- **No changes**: the list of changed files says nothing differs from when the session began.
- **Changes not tracked**: a folder with no git, a session with no message yet or one whose state could not be kept says once that changes are not tracked here, with no marks, count or filter.
- **The changes on their way** or **not read**: the list says it is reading them, or says why over the tree.
- **A folder that is gone**, the session's own, says the folder is not there.
- **A host that does not answer**: the tree that was read stays, under a notice, and the panel reads again every five seconds.
- **A host with an older Carrier** says that it needs a newer one.
  Its conversations draw no file links, since it cannot say which names are files, and the same while a host does not answer: they come back when a turn ends.
- **Reading a file or a folder** says so in the preview, and one read again keeps what it showed.
  A host that does not answer leaves the file as it was, under its notice, and the panel reads it again with the tree.
- **A diff**: **reading** it says so, with the tab already drawn; a read again keeps the rows it showed, and a host that does not answer leaves them under its notice.
  **A diff that could not be read** says so in red, alone, in the middle of the preview, and one refused says its words in orange.
- **A refusal** (a link that leads out of the folder) and **a read that failed** (no permission) say their words over the tree; the folder stays closed and has no preview.
- **A folder that is gone** says so in the preview when it was the one picked, and the tree has it closed.

It reads the host of the session, so it is the same for a session of This Mac and of a remote host.
Reading, and following the folder, wake no agent and do not keep a session from closing when idle.
**What is kept**, for each session, across switching sessions and restarting the app: whether the panel is open, the file or the folder listed in the preview, its line, the tab, the width chosen, the tree's width and the folders opened (not Show generated, the filter of changed files, nor whether the panel fills the window: they start over).
It is read again when the panel opens, so a file that is gone since shows its missing state and a folder that is gone is left closed.
It is kept in the app's defaults, with the other things kept for a session, and is removed when the session is deleted (an archived session keeps it).

## Where it lives in the code

`CarrierCore/Files/` has the model (`FileExplorerModel`), what it keeps of a session (`ExplorerMemory`, saved through `OptionsMemory` like the session's other keys, `SessionMemoryKind.explorer`), the width (`explorerWidth`) and the tree's rows and keys (`FileTree.swift`), `CodeLines.swift` splits a text into numbered, coloured rows and says the ways out of a file, `CarrierUI/Rows/FileTree.swift` draws the tree, `CarrierUI/Rows/CodeView.swift` the text (and the matches of a find, and the numbers that select it), `CarrierUI/Fields/FindBar.swift` the find bar, `CarrierUI/Feedback/FloatingActionBar.swift` the bar of the selection and `Toast.swift` the word that says it was done, `CarrierUI/Rows/FileList.swift` a folder's entries, `CarrierUI/Rows/ImagePreview.swift` a picture, `CarrierUI/Layout/Breadcrumb.swift` the path, `Carrier/Features/Files/FileExplorerPanel.swift` the panel, `FileExplorerSlot.swift` its place beside the conversation with the edge that resizes it (the terminal's `TerminalResizeHandle`), `FilePreviewView.swift` the preview and `FolderPreviewView.swift` a folder's, and a Markdown file's, body.
`FileExplorerStates.swift` has the values the panel and the preview draw (the problems, the content, a folder's preview), and `FilePreviewKinds.swift` says what is Markdown, measures a picture from its bytes and makes the breadcrumbs.
Selecting lines is `LineSelection.swift` (the rules of a click and a key, the chip's words `lineReference`, the text copied) and `FileExplorerModel+Selection.swift` (the model's selection and `attachSelection`); the bar is `FilePreviewView+Selection.swift`.
The chip goes in the box through `ConversationModel.attach(chip:)` (`Chat/LineChips.swift`, which keeps the chips the box draws as pills, `tokenSpans`), and `ConversationView` gives the explorer its conversation (`FileExplorerModel.message`).
The menu of a row is `FileExplorerPanel+Actions.swift` over `FileExplorerModel+Menu.swift` (`rowWaysOut`, `looksSecret`, which mirrors the host's `SECRET` rule of `src/sessions/explorer.ts` for a name).
Following the folder is `FileExplorerModel+Follow.swift` (`follow()`, the "this file changed" state), `SessionsLink+Files.swift` (the subscription to the host's `files` notices) and, in the host, `src/sessions/file-watch.ts` and `changes.ts` ([the notice](../specs/sessions-service.md#change-notices)); the card is in `FilePreviewView.swift`, made of an `AlertView`.
A link of the conversation takes the tree down to its file in `FileExplorerModel+Reveal.swift`.
`FileExplorerModel+History.swift` has what the preview does around the open file: back and forward over `FileHistory` (`FileHistory.swift`, a pure value), copy (`copyableText`) and find, whose bar is `FileFind` and whose matches are `findMatches` (`FileFind.swift`); `Carrier/Features/Files/PreviewFocus.swift` tells whether the keyboard is in the preview, which `WindowController.search` asks before it sends ⌘F to the sidebar.
The Changes tab is `FileExplorerModel+Diff.swift` (the tab, the rows and the state of each diff), `CarrierUI/Rows/FileDiffView.swift` (the rows, unified or split, over `DiffRow` and `splitDiffPairs` of the conversation's diff) and `Carrier/Features/Files/FileChangesView.swift`.
The host answers `sessionRoot`, `sessionFolder`, `sessionFile`, `sessionChanges`, `sessionDiff`, `sessionSearch` (`src/sessions/search.ts`: the walk of what the tree shows and the ranking, `rankFiles`) and, for the names of a conversation, `sessionLinks` (`src/sessions/explorer.ts`, `diff.ts` and `links.ts`; `FileLinks` asks and remembers, `fileLinkAction` says what a click does, `FileExplorerModel.reveal` opens the file; the state before the first message is kept by `src/sessions/snapshot.ts`, which also diffs a file against it, [the protocol](../specs/sessions-service.md#the-socket)).
The search is `FileSearch` (`CarrierCore/Files/FileSearch.swift`: what is typed, the host's answer in its order, the content to draw, and `fileSearchRows`, the flat list), `FileExplorerModel+Search.swift` (the filter's list and its keys, `makeSearch` for the quick open) and `SessionSearchReply` (`CarrierCore/Connection/SessionSearch.swift`); the app does not rank.
`Carrier/Features/Files/QuickOpenView.swift` is the quick open, over `Carrier/Features/Palette/PaletteBox.swift`, the box the command palette is drawn in too; `PanelView` shows it on `WindowShell.quickOpenRequest` (⇧⌘O is `ShortcutCommand.quickOpen`) and the filter is in `FileExplorerPanel`.
Tests: `FileSearchTests` drive the filter and the search through `FixtureServer`, `search.test.ts` the walk and the ranking against real folders, `FileFindTests` and `FileHistoryTests` the find, the copy and the history (the pure functions, and the model against the fixture), `FileNoticesTests` drives the model and the subscription against `FixtureServer` and `LiveHost`, `src/sessions/changes.test.ts` the notices and a real watched folder, `FileExplorerTests`, `FileExplorerMemoryTests` (what is kept, the width) and `FileLinkRevealTests` drive the model through `FixtureServer` (the golden `chat-explorer.json`), `FilePreviewTests` the preview's model (Markdown, images, folders, crumbs), `FileChangesTabTests` the Changes tab, `FileSelectionTests` the selection, the chip and the menu, `FileLinkTests` the links, `explorer.test.ts`, `links.test.ts`, `start-state.test.ts` and `diff.test.ts` the service against real folders and repositories.

Under `--fixture` the host says nothing of a folder on its own, except in "Explore the hover card behaviour": a few seconds after its panel is open `README.md` changes once, as an agent writing to it would, so "this file changed" shows over it when it is the file open (`editsFile` in `chat-explorer.json`); the tests drive the rest (`FixtureServer.changeExplorerFile`).
Under `--fixture`, find, copy and back and forward can be tried on any text file: `README.md` ("carrier" has several matches, "zzz" none), `server.log` (cut: its copy button says it copies the first MiB), `.env.local` (a secret: no copy button until Show anyway) and `gone.md` (a file that a back button leads to, which says it is gone).
Under `--fixture` every session shows one made-up tree, whose files `.env.local` (a secret), `setup.pkg` (an installer), `backup.bin`, `docs/broken.png` (bytes that are not a picture, so a binary), `wallpaper.png` (too large), `empty.txt`, `gone.md`, `escape` (a link out), `server.log` (cut), `locked.txt` (a failed read) and `slow.txt` (on its way: the host never answers it) show each state of the preview, `docs/logo.png` is an image, `README.md` and `docs/ui.md` are Markdown (the second has a table, a list, a quote and code) and `docs/guides/getting-started/` is a path deep enough to collapse its breadcrumbs, and whose folders `locked`, `moved`, `shared`, `slow` and `large` show a failed read, a folder gone, a refusal, a folder on its way and a cut one, and `docs` and `empty` a folder listed and an empty one.
With `--fixture apple/Tests/Fixtures`, these sessions show the other states: "Explore the pricing page layout" (empty), "Fix the sidebar order" (all generated), "Wait for CI on the release" (older host), "Write the changelog entry" (folder gone), "Review the diff of the scheduler change" (reading, then not answering) and "Build the dev app" (not answering).
Typing `login`, `readme`, `env`, `md`, `test` or `part` in the filter or the quick open lists the files the host found (made up: the order is the golden file's), `item` a list cut at 50, `zzz` or anything else no match, `slow` a search that the host never answers and `locked` one that could not be read.
The tree marks fourteen changed files, and the Changes tab of each shows a state of the diff: `README.md` (several hunks, a long line), `package.json` and `src/sessions/server.ts` (a small diff), `release.sh` (a new file), `docs/old-notes.md` (deleted: its removed lines), `server.log` (cut), `.gitignore` (no changes), `backup.bin` (binary), `AGENTS.md` (too big), `.env.local` (a secret: withheld until asked), `locked.txt` (a diff that could not be read) and `slow.txt` (its diff on its way: the host never answers it); "Fix the flaky login test" (not tracked), "Which database should we use for the cache?" (no changes), "Port the usage chart to the new colors" (changes on their way), "Drop the legacy checkout flow" (changes not read) and "Add dark mode to the landing page" (a cut list) show the states of the changes.
"Prepare the staging branch" has no Files button.
In the conversations of `--fixture`, `README.md`, `AGENTS.md`, `src/login/index.ts:9`, `src/login/session.ts`, `src/login/session.test.ts:2`, `docs/` and `src/sessions/` are links to the tree (a click opens the panel at the file and its line), and `~/notes.md` and `/Users/dev/Downloads/` are links outside the session's folder, which show in Finder; the other names are not links.
`node_modules/left-pad/index.js` is a link into a generated folder.

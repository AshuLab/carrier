# A file explorer inside the window

Status: spec

## Problem

When an agent names a file in the conversation, the name is a link, and a click shows the file in Finder (`fileClick`).
To read what the agent wrote, or to check what it changed, a person leaves the window for another app and has to come back to the conversation, which breaks the thread of what they were reviewing.
A session has no place to browse the folder it works in either: the Files changed tab exists only for epics, so for a chat session the only way to see the tree or a diff is a terminal or an editor.
It hurts anyone who holds sessions with agents all day, and we know it is solved when a person can read any file the agent names, and see what the session changed, without leaving the window and without Finder.

## Solution

A read-only panel to the right of the conversation shows the folder the session works in.
The prototype in [file-explorer-prototype](../research/file-explorer-prototype/README.md) is the reference for how it looks and behaves, with the differences this document states.
Everything the panel shows is answered by the sessions service of the host that owns the session, so it works the same over the Unix socket, over Tailscale and over any connection added later, and the panel never knows which carries it.

### The panel

A Files button sits with the Terminal button in one capsule group in the conversation's header.
The panel resizes by dragging its edge, can fill the window, and shows the tree and the preview side by side or, when it is narrow, one at a time with a Back.
It remembers per session whether it is open, the file, the line, the tab, the width, the width of the tree and the expanded folders, across switching sessions and restarting the app, and that record goes when the session is deleted.
History, the filter and the search start over.
A draft and a session whose folder is not prepared yet have no Files button.

### File links

A file or folder the agent names is a link when the session's host says it is there.
A click on one inside the session's folder opens it in the panel, at its line when it carries one, and opens the panel if it was closed.
On This Mac, ⌥-click shows any link in Finder, ⌘-click keeps opening with the system's app what it opens today, and a click on a path outside the session's folder shows it in Finder with no notice.
On another host a path outside the folder is no link.

### What can be read

The tree loads one folder at a time.
It does not show `.git`, nor a generated folder: one whose name is on the list of generated ones and that git ignores, or, with no git, whose name is on the list.
Single ignored files such as `.env.local` are shown, a link into a hidden folder opens the file and makes its branch appear, and a Show generated switch turns the filter off.

The preview draws text with line numbers and the app's colours, Markdown, images and folders.
What it does not draw says why and what can be done:

- A probable secret (`.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `id_rsa`, `id_ed25519` and the like) asks for a click, and its diff does too.
- An app or an installer is offered in Finder only; a script is drawn and is never opened from the panel.
- A binary, and an image over 5 MiB, offer Open with the system's app on This Mac.
- A text file over 1 MiB is drawn cut at 1 MiB and says so.
- An empty file says it is empty.
- A symlink that leads out of the session's folder says so and is not followed.

The prototype's 25 MB limit does not survive: a reply travels as one message of at most 8 MiB, the limit both transports of the app already hold.

Around the preview: breadcrumbs that collapse to fit, copy the content, find in the file, select lines (a click on a number, ⇧-click for a range) and attach them to the message as a chip whose text is `path:36-38`, a quick open by name (⌘⇧O), back and forward through what was opened, and a context menu.

### Shortcuts

⌘P is the command palette's, so the quick open is ⌘⇧O, an entry of the shortcut table that the person can move.
⌘F finds in the open file while the preview has the keyboard focus, and searches the sidebar's section everywhere else, as today.
Back and forward in the panel are buttons: ⌘[ and ⌘] stay the window's.

### Empty, loading and problem states

The panel uses the pieces and rules [ui](../ui.md) already sets, and draws no state of its own.

| State | Piece |
|---|---|
| Nothing to show (an empty folder, no file open, no changes, a file that is not drawn, a missing file or folder, a diff with nothing to draw) | `EmptyStateView`, with its action when there is a way out |
| On its way (the tree, a file, the changes, a diff, a search) | `EmptyStateView`'s loading; `SkeletonBar` for the rows of a folder being expanded; what is read again keeps what it showed |
| Hidden by a filter (no match, everything generated) | `SectionNotice` with the button that brings it back |
| Changes not tracked | `SectionNotice` with no button |
| A problem (host down, a refusal, an older host, a read that failed) | `ProblemNotice`, orange for what the person can solve and red for what failed, alone and never beside an empty state |
| The open file changed | `NoticeCard` with its two actions |

### What changed

A file is changed when it differs from the state of the session's folder when the session began, as git reads it, whether the agent committed it or not.
The tree marks it (modified, added, untracked), the header counts the changed files, a filter lists them (a deleted one only there), and the Changes tab draws the diff of the open file, unified or side by side.
When the open file changes under the person, a notice says "this file changed" with View changes and Dismiss.
Nothing says who changed it.
A folder with no git keeps everything else and says once that changes are not tracked here.
A fork counts from the files it was opened with, so what it carried over from its source is not a change of the fork.

## Scope

### Reading the folder

1. A person opens and closes the panel from the Files button and sees the root folder of the session with its name, and its branch when it is a repository.
2. A person expands folders one at a time, with the mouse or the keyboard, and sees the file icons of the set they chose.
3. Generated folders and `.git` are not in the tree, and Show generated brings the generated ones back.
4. A person opens a file and reads it: text with line numbers and colours, Markdown drawn or as source, an image, or the content of a folder.
5. A file that is not drawn says why and offers what can be done, and a probable secret is drawn only after a click.
6. A person finds a file by name with ⌘⇧O or the tree's filter, without having expanded its folder.
7. A person finds a word in the open file, copies its content, and goes back and forward through what they opened.
8. A person selects lines and attaches them to the message as a chip.
9. A person resizes the panel, fills the window with it, and finds it as they left it after switching sessions or restarting the app.
10. All of the above works for a session of a remote host; Reveal in Finder and Open with the system's app are offered for This Mac only.
11. A host that is down, a folder that is gone and a slow read each have their own state on the panel.

### File links

12. A name of a file or folder in the conversation is a link when the host has it, for any host.
13. A click opens it in the panel at its line; ⌥-click and ⌘-click do what the Solution says, and an outside path goes to Finder on This Mac and is no link elsewhere.

### What changed

14. The tree marks the files that differ from the start of the session, the header counts them and the filter lists them, deleted ones included.
15. The Changes tab shows the diff of the open file, unified or side by side.
16. When files change while the panel is open, the tree, the open file and the marks follow without a manual refresh.
17. When the open file changes, a notice says so and takes the person to its diff.
18. A folder with no git says once that changes are not tracked, and shows no tab, mark, counter or notice.

## Decisions

The records are [0091](../adr/app/0091-the-explorer-shows-only-the-sessions-folder-and-only-reads-it.md) (only the session's folder, only reads), [0092](../adr/app/0092-the-explorer-marks-what-changed-since-the-session-began-from-git-and-never-says-who-changed-it.md) (changed since the session began, no author) and [0093](../adr/app/0093-the-explorer-reads-through-read-only-requests-of-the-sessions-service-that-name-a-session-and-never-a-path-of-this-mac.md) (read-only requests of the sessions service).

### The requests

They go in the sessions service as its other requests do ([the checklist](../../src/control/AGENTS.md#adding-a-request-to-a-socket)): strict objects, golden files, and a text code for every refusal. The sessions hello lists no capabilities, so none is added: a host that does not know a request refuses it, and the panel says it runs an older Carrier.
The names below may gain fields in the code, not lose these.

```ts
// `path` is relative to the session's folder, with `/`; '' is the folder itself
type Requests =
  | { cmd: 'sessionRoot'; sessionId: string }                         // { name, path, branch: string | null, git: boolean, tracked: boolean }
  | { cmd: 'sessionFolder'; sessionId: string; path: string; generated?: boolean }
  | { cmd: 'sessionFile'; sessionId: string; path: string; secret?: boolean }   // `secret`: the person asked for a probable secret
  | { cmd: 'sessionChanges'; sessionId: string }                      // { files: Change[], total: number, truncated: boolean }
  | { cmd: 'sessionDiff'; sessionId: string; path: string; secret?: boolean }   // the rows, `truncated` and `note` of the engine's `fileDiff` reply
  | { cmd: 'sessionSearch'; sessionId: string; query: string }        // at most 50, best first
  | { cmd: 'sessionLinks'; sessionId: string; names: string[] };      // at most 200, each as the agent wrote it

type Entry = { name: string; kind: 'folder' | 'file' | 'link'; size: number; modifiedAt: number; executable: boolean; ignored: boolean; items?: number };
type Change = { path: string; status: 'M' | 'A' | 'U' | 'D'; added: number; removed: number };
type FileContent =
  | { state: 'text'; text: string; cut: boolean; rev: string }
  | { state: 'image'; mime: string; data: string; rev: string }
  | { state: 'secret' | 'app' | 'binary' | 'tooLarge' | 'empty' | 'missing' | 'outside'; size?: number };
```

`sessionFolder` answers `{ entries: Entry[], truncated }` with at most 2,000 entries, as `listDirectory` does; the search reaches what the cut left out.
`sessionChanges` answers at most 2,000 files, with `total` for the counter.
`sessionRoot.tracked` is false when there is no git or no starting state, and is what hides the Changes parts.
`rev` is a digest of the content, which is how the app knows that the open file changed.
`sessionSearch` searches what the tree shows with Show generated off: it takes no `generated` field, so the switch does not change what it finds, and a file inside a generated folder is reached by the tree, not by the search.
`sessionLinks` answers for each name whether it is a file or a folder that exists, inside the root (with its relative path) or outside it (with its absolute path), and its line.
It is the one request that takes a name that may be absolute or start with `~`, and for a path outside the root it says only that it exists and what it is.

### What a read refuses

The service checks every `path` before it touches the disk and again on what it resolves to.
It refuses an absolute path, any `..` segment and any `.git` segment whatever its case, and it follows symlinks only while the result stays inside the resolved root and outside `.git`.
The secret rule applies to the name asked and to the name it resolves to, and to `sessionDiff` as to `sessionFile`, so no front-end can skip it.
No git filter, hook, textconv or fsmonitor of the repository runs on a read, as the engine's `fileDiff` already guarantees (`guardOf`, `SAFE_DIFF` in `src/control/files.ts`).
An error says a fixed sentence and never echoes git's output.

### The starting state

The service takes it once per session, before the first message reaches the agent, both from a plan (`prepare`) and from `send` (`deliver`), and keeps it under the session's own snapshot refs, so deleting the session removes it.
A second message stays refused while it is being taken.
It is not a turn snapshot: it is taken before any turn, and a repository with no commit yet, which is every new project, has one too.
It must hold that an untracked file nobody touched is not a change, that a committed change still is one, that ignored files are never changes, that an untracked file too big to keep is left out of the changes instead of showing as added, and that a file rewritten by a git filter and touched by nobody is not marked.
A folder with no git, or a capture that fails, leaves the session with `tracked: false`; the failure is logged and the message is sent.
A session folder that is a subfolder of a repository counts only what is under it.
A fork takes its own at its first message.

### Following changes

`subscribe` gains `fileSessionIds`, and a notice `{ event: 'changed', topic: 'files', sessionId }` with no other data, as [0076 of the server](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) sets.
While a connection is subscribed, the service watches that root (a recursive watch of the folder), drops what happens under `.git` and under generated folder names, and sends at most one notice each 500 ms, plus one when a turn ends.
The panel then pulls the root, the folders it has expanded, the open file and the changes.

The explorer's requests read the folder of a session, live or closed.
They never wake an agent and never renew a session's idle time, and a `fileSessionIds` subscription does not keep a session alive.

### The app

The explorer is a model in `CarrierCore` over the sessions host, with thin views in `Carrier/Features/`, and it never reads the disk.
The pieces are general, take everything by props and live in `CarrierUI` ([0052](../adr/design/0052-the-macos-app-is-split-into-three-targets-by-layer-and-each-target-by-area.md)): a breadcrumb, a tree with its rows, a file list, a code view with line numbers and selection, an image view, a banner, a floating action bar, a toast, a context menu and a quick-open palette, reusing what exists first.
Markdown is drawn by the chat's renderer.
The tree follows the standard pattern for keyboard and screen readers (arrows, roles, a visible focus).
Looks come from `design/tokens.json` and words are copy keys in English and Spanish.

A link is drawn from `sessionLinks`, asked in one batch for a message and remembered for the session; a name that was not there is asked again when the turn ends.
This replaces `resolvedFile`'s check of this Mac's disk.
The chip of selected lines is text in the message: the host has no new kind of reference.
The per-session state of the panel is kept where the app keeps its other per-session keys.

### Big trees

The limits above are the budget: 2,000 entries a folder, 2,000 changed files, 50 search results, 1 MiB of text and 5 MiB of image.
The slices that build the listing and the search measure them on this repository and on a tree of 50,000 files, locally and over a remote connection, and record the numbers below.

#### Listing, measured

`sessionRoot` and `sessionFolder`, median of 21 requests on an Apple M2 Max with Node 26, against a sessions service and `carrier server` of a scratch Carrier folder.
The tree of 50,000 files is one git repository: a flat folder of 10,000, 100 folders of 390 and 997 under an ignored `node_modules`.

| Request | Entries | Unix socket | `carrier server` on loopback | Reply |
|---|---|---|---|---|
| this repository, `sessionRoot` | | 9 ms | 9 ms | 0.3 KB |
| this repository, its root | 24 | 14 ms | 14 ms | 3 KB |
| this repository, a folder of 116 files | 116 | 6 ms | 6 ms | 13 KB |
| 50,000 files, `sessionRoot` | | 8 ms | 9 ms | 0.1 KB |
| 50,000 files, its root | 5 | 16 ms | 16 ms | 0.6 KB |
| 50,000 files, a folder of 100 folders | 100 | 6 ms | 5 ms | 11 KB |
| 50,000 files, a folder of 390 files | 390 | 8 ms | 8 ms | 43 KB |
| 50,000 files, the folder of 10,000 files, cut | 2,000 | 26 ms | 27 ms | 220 KB |

Asking git which names it ignores against the index cost 600 ms of that last listing, because `check-ignore` reads the whole index once per name; the service asks the patterns first and the index only about what matches.
A folder with thousands of ignored files still pays that second pass.
Loopback leaves out the time of a real network.

#### Search, measured

`sessionSearch`, median of 21 requests on an Apple M2 Max with Node 26, against a sessions service and `carrier server` of a scratch Carrier folder, on the same two trees as the listing (the tree of 50,000 files is the one described above, with the names `flat/item-00001.txt`, `group-01/part-001.ts` and `node_modules/pkg/dep-001.js`).
The queries are the ones a person types: a name that matches one file, two words that match far more than 50 files (so the answer is cut), words that match nothing, and one letter.
The machine was shared with other builds, so each figure moved by up to 10 ms between runs of the same query (the median of 21 is one run); read them as "a few tens of milliseconds", not as exact.

| Tree and query | Matches | Unix socket | `carrier server` on loopback | Reply |
|---|---|---|---|---|
| this repository, `sessions-service.md` | 1 | 39 ms | 38 ms | 0.1 KB |
| this repository, `src ts` | 50, cut | 29 ms | 30 ms | 2.6 KB |
| this repository, `qqqzzz` | 0 | 25 ms | 27 ms | 0.1 KB |
| this repository, `e` | 50, cut | 27 ms | 27 ms | 4.0 KB |
| 50,000 files, `item-07342` | 1 | 36 ms | 36 ms | 0.1 KB |
| 50,000 files, `part ts` | 50, cut | 37 ms | 42 ms | 1.7 KB |
| 50,000 files, `qqqzzz` | 0 | 42 ms | 37 ms | 0.1 KB |
| 50,000 files, `e` | 50, cut | 35 ms | 36 ms | 1.6 KB |

The walk is most of it: it reads every folder the tree shows (the 50,000 files are 102 folders read 64 at a time, `node_modules` skipped because git ignores it) and then ranks every path.
The ranking is where a query differs: `sessions-service.md` matches by letters in order against every path of the repository and cost about 10 ms more than a query whose first letter is nowhere.
The reply is at most 50 paths, so the wire is never the cost.
Loopback leaves out the time of a real network, which adds one round trip.

The host answers the requests of a connection one at a time, in the order asked (`replies` in `src/sessions/server.ts`), and there is no abort yet: a slow walk delays the next request on that connection, the listing of a folder the person opens included, until it ends.
The app asks once typing pauses (150 ms) and drops the answer of words that are no longer the typed ones, but a walk already running is not cancelled.

### Documentation

It is written with each slice and not after: a new area doc `docs/macos/files.md`, the click on a file in `docs/macos/chat.md`, an entry in `docs/ui.md` and a gallery entry for each new piece, the requests in `docs/specs/sessions-service.md`, the Spanish copy and a `CHANGELOG` line.

### Testing seams

| Stories | Seam | What it pins down |
|---|---|---|
| 1-6, 10, 11 | the service's explorer functions against real temp folders and repositories, as `src/control/files.test.ts` does | listing, generated folders, the file states, every refusal (climbing out, `.git` in any case, a symlink out or into `.git`, a secret through a symlink), search, caps |
| 1-6, 12, 14, 15 | `src/sessions/server.test.ts` | each request's shape and limits |
| 14, 15, 18 | the same real repositories, driving `send` and a plan with the fake runner | when the starting state is taken, the five rules it must hold, the second message refused, deletion removing it |
| 16, 17 | `src/sessions/changes.test.ts` with the fake clock, and one test with a real watched folder | coalescing, the notice after a turn, subscribing and leaving |
| 1-9, 11, 14-18 | the app's explorer model driven through `FixtureServer` | every state of the panel, history, selection to chip, what is remembered, the changed-file notice |
| 2, 7 | pure functions in `CarrierCore` | keyboard moves in the tree, find in file, line ranges |
| 12, 13 | a link resolver in `CarrierCore` | inside, outside, this Mac or not, line, what each click does |
| all requests | golden replies and `ContractTests` | Swift and TypeScript agree |

The pieces in `CarrierUI` and the look of the panel ship without tests: they are looked at in the gallery and under `--fixture`, as this repository does with pieces.

## Out of scope

Editing files: the panel is read-only for now and the question returns once the experience has been iterated.
Anything outside the session's folder, including other folders of the Mac.
Who edited a file, and the "You edited" case.
Several open files at once (tabs), a mode where the panel follows the agent, a symbol outline.
A per-type override of the file icons.
An explorer for epics: the Files changed tab keeps working as it does and reusing the new pieces there is a later change.
The web front-end's version of the panel; the pieces and the contract are built so it can be done, not done.

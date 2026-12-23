# New session on the iPhone

Two steps: a sheet asks where, and the person is then on the new session's chat, still empty, pushed on the stack of the tab they were in.
Nothing exists on a server until the first message is sent.

## Where: the picker

The round button of the tab bar (`+` on Sessions, Projects and Settings; Add Remote Host on Remote Hosts: [the shell](servers.md#the-shell)) opens `NewSession/NewSessionFlow`, a sheet on `ProjectPickerView`, which opens at two thirds of the screen and takes it whole for a drag or the search.
It is one list of the projects of every server that answers, by last use (`pickerGroups`, over `pickerList`: the pinned first, then the latest session in the folder, then the name).
A project of several servers is one row: the folders with the same GitHub `owner/name` (`ProjectRow.repo`, whatever its case), at most one of each server; a second clone on a server, and a folder with no repository, keep rows of their own.
Such a row has a chip per server, the latest used first: a chip picks that server, the row the server it was last used on, and on the draft's own project the server the draft is on.
`NewSessionPicker.places(of:)` says which servers have a project and at which path, whatever the list is narrowed to.
The server selector at the top right ("All machines", or one) narrows the list to one server (`NewSessionPicker.server`), with two or more, and then no row has chips.
A row of one server names it only when it is not the main one, the first of the person's list in the order they were added (`NewSessionPicker.mainHost`).
A server that does not answer, is still read, has a problem or has no projects says so under the list.

The search and a round `+` float over the foot of the list (`floatingFoot`, a safe area inset bar): the list scrolls under them, its last row scrolls clear of them, and they ride above the keyboard.
The `+` is not in the system's bottom bar, which clips a circle of its size, and draws its own accent circle: with `glassProminent`, beside the search, the menu opens but its rows take no tap (iOS 27.3).
Its glyph is in the theme's color on the accent (`PieceTheme.onAccent`).
Its menu:

- Scratch session ("No project"), on the server the list is narrowed to, else the server of the latest project, else the first that has scratch sessions.
- Open folder, an existing folder of a server.
- New project, an empty git folder.

With "All machines" and two or more servers that answer, Open folder and New project first ask which machine (`NewSessionPicker.folderHosts`); Scratch does not ask, and the draft can be moved later.
Both push a screen in the sheet and end on the empty chat, as picking a project does.

Open folder (`FolderPickerScreen`, over the Mac sheet's `FolderBrowserModel`) shows one folder at a time: the path on top, its folders, and at the foot "Use" for the folder shown.
A tap on a folder goes into it, a repository or a project also has its own Use, and the `…` has the places to jump to and the hidden folders.
New project (`NewProjectScreen`, the Mac sheet's `NewProjectForm`) asks for a name, checks it against the server as it is typed, and says where the folder will be; the server makes it when the first message is sent.
Cloning a repository is not on the iPhone.

From a server's page the picker offers that server's projects and folders alone (`NewSessionPicker(only:)`).

## The empty chat

Picking closes the sheet with the chat already pushed under it (`RootShell.pick`).
The screen is `ChatScreen(new:)` over a `NewChat` (`CarrierCore`), which holds the draft, a `NewSessionModel` (the Mac's own rules: the branch, the worktree, the name check, the warnings).
The bar says "New session" and where the draft is (server, project, branch); a tap opens the picker again, and another pick moves the draft with what was written.
A draft holding a file only its server has (a resumed draft's) does not move to another server: it says why, and moves once the file is taken out (`NewSessionModel.canMove`).
In the middle (`EmptyChat`) are the project, a line, the branch chip and the notices; the chip pushes `BranchView`, the Mac's branch sheet as a screen.
The message box is the chat's own [`PhoneMessageBox`](../components/phone-message-box.md), on two rows from the start, with the `+` of attachments and the agent button, a [`ComposerChip`](../components/composer-chip.md) that opens `MessageBox/AgentSheet`; the branch chip is one too.

A server that cannot be reached while the draft is read says so, with Try again; nothing is sent until a read gets through, and one starts when the server answers again.

Sending turns this screen into the session's chat where it is (`NewChat.send`): the box and the keyboard stay, the message rises as the first bubble, and the title, the `…` and the rest of `ChatHeader` come in.
What is typed while the message is on its way goes to the session's box; files are not added or taken out meanwhile.
A refusal is said over the box, which keeps the message and its files.
Leaving the screen unsent, or the app going to the background, keeps what is written as a draft on the server, which the list shows under Drafts (ADR 0110); a tap on it there comes back to this screen.
`NewChat.leave` saves the words at once, again when the files are up, and goes on until the server has it all, with the screen gone too; it holds that in memory, so closing the app ends it.

## Other ways in

Each pushes the empty chat without the picker (`ShellActions.startSession`, `NewChatStart`):

- a project's page (`.folder`);
- New session on a branch, in a session's info card (`.folder` with the branch, which cuts a worktree from it);
- an unsent draft in the list (`.draft`).

A cancelled preparation turns the chat itself back into a draft with the plan it gave back (`.plan`), whatever its workspace, and saves it on the server at once, its files as files of the box.
A way in that names a project no server lists opens the picker over the empty screen.

## Fixture mode

`--fixture-new <picker|folder|new-project|write|branch|agent>`, `--fixture-project <name>` (carrier by default), `--fixture-text <words>`, `--fixture-worktree` and `--fixture-send` walk it with no tapping (`RootShell.playFixture`).
The fixture servers answer the projects, the workspace (branches, ahead and behind, fetch), the agents and their options, the worktree names, `open` and the saved drafts; they take no upload.
`Mac Studio` and `Work Mac` also have the folders Open folder browses, and both have the `web` repository, so it is one row with two chips.
A project with `refuseOpen` in `hosts.json` refuses the session with that text (billing on Work Mac).

`CarrierUITests/NewSessionMenuTests.swift` taps it ([UI tests](../../ios/AGENTS.md#ui-tests)).

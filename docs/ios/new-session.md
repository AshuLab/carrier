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
One that wants a token, blocked this device or needs an update says that, as the Sessions tab does (`ServerStanding.forThePerson`).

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
The bar says "New session" and "Not sent"; a tap opens the picker again, and another pick moves the draft with what was written.
In the middle (`EmptyChat`) are the project's tile and name and one card:

- the server, which is tapped only when there is another to move to (`NewChat.machines`): the ones that have the project, the latest used first, or for Scratch the ones that have scratch sessions;
- "New worktree" with the branch that will be made, or "Current folder";
- the branch it starts from, or the folder's.

The last two rows are a git folder's (`NewSessionModel.workplace`): they open the branch sheet, hold their place while a git project's folder is read, and a Scratch session and a folder that is not git have the server alone.
Moving keeps what was written and the files.
A draft holding a file only its server has (a resumed draft's) does not move to another server: it says why, and moves once the file is taken out (`NewSessionModel.canMove`).

Under the card are the notices, only when there are any: why a send or a move was refused, a server that cannot be reached (with Try again), a folder or a branch name that cannot be used, no agent, the folder's uncommitted files (which a new worktree does not have), a branch behind or not pushed, and what sending does to the folder or the repository itself (`folderSteps`, `projectNote`).
With the keyboard up the card stays over the box, or scrolls clear of it, and with a notice showing the tile gives its room up when it does not fit.
A server that cannot be reached while the draft is read sends nothing until a read gets through, and one starts when the server answers again.

The message box is the chat's own [`PhoneMessageBox`](../components/phone-message-box.md), on two rows from the start, with the `+` of attachments and the agent button, a [`ComposerChip`](../components/composer-chip.md) that opens `MessageBox/AgentSheet`.

Sending turns this screen into the session's chat where it is (`NewChat.send`): the box and the keyboard stay, the message rises as the first bubble, and the title, the `…` and the rest of `ChatHeader` come in.
What is typed while the message is on its way goes to the session's box; files are not added or taken out meanwhile.
A refusal is said under the card, and the box keeps the message and its files.
Leaving the screen unsent, or the app going to the background, keeps what is written as a draft on the server, which the list shows under Drafts (ADR 0110); a tap on it there comes back to this screen.
`NewChat.leave` saves the words at once, again when the files are up, and goes on until the server has it all, with the screen gone too; it holds that in memory, so closing the app ends it.

## The branch sheet

`BranchSheet` is the Mac's branch sheet over the empty chat, with the project and the server under its title, Close and Fetch now.
A card has the New worktree switch and, with it on, the worktree's whole branch name, typed over in place, with the roll for another.
The warnings of the choice are under it.
The list is "Starts from" (the folder's branch with the switch off), with a Remote and a Local chip that count their branches, the chosen branch first, and when the last fetch ran under it.
A tap on a branch chooses it and closes the sheet.
The search floats at the foot as the picker's does (`floatingFoot`, `FloatingSearch`).
The card's rows and the chips are in `NewSession/CardPieces.swift`.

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

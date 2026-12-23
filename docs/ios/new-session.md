# New session on the iPhone

Two steps: a sheet asks where, and the person is then on the new session's chat, still empty, pushed on the stack of the tab they were in.
Nothing exists on a server until the first message is sent.

## Where: the picker

The round button of the tab bar (`+` on Sessions, Projects and Settings; Add Remote Host on Remote Hosts: [the shell](servers.md#the-shell)) opens `NewSession/NewSessionFlow`, a sheet on `ProjectPickerView`, which opens at two thirds of the screen and takes it whole for a drag or the search.
It is one list of the projects of every server that answers, by last use (`pickerList`: the pinned first, then the latest session in the folder, then the name).
The server selector at the top right narrows it to one server (`NewSessionPicker.server`), with two or more.
A row names its server only when it is not the main one, the first of the person's list in the order they were added (`NewSessionPicker.mainHost`).
A server that does not answer, is still read, has a problem or has no projects says so under the list.
The bar at the foot has the search and `+`, whose menu holds Scratch ("No project"; on the server the list is narrowed to, else the server of the latest project, else the first that has scratch sessions).
The `+` draws its own accent circle: with `glassProminent`, beside the search, the menu opens but its rows take no tap (iOS 27.3).
From a server's page the picker offers that server's projects alone (`NewSessionPicker(only:)`).

## The empty chat

Picking closes the sheet with the chat already pushed under it (`RootShell.pick`).
The screen is `ChatScreen(new:)` over a `NewChat` (`CarrierCore`), which holds the draft, a `NewSessionModel` (the Mac's own rules: the branch, the worktree, the name check, the warnings).
The bar says "New session" and where the draft is (server, project, branch); a tap opens the picker again, and another pick moves the draft with what was written.
In the middle (`EmptyChat`) are the project, a line, the branch chip and the notices; the chip pushes `BranchView`, the Mac's branch sheet as a screen.
The message box is the chat's own `MessageBox/ChatMessageBox`, on two rows from the start, with the `+` of attachments and the agent button (`MessageBox/AgentSheet`).

Sending turns this screen into the session's chat where it is (`NewChat.send`): the box and the keyboard stay, the message rises as the first bubble, and the title, the `…` and the rest of `ChatHeader` come in.
A refusal is said over the box, which keeps the message and its files.
Leaving the screen unsent keeps what is written as a draft on the server, which the list shows under Drafts (ADR 0110); a tap on it there comes back to this screen.

## Other ways in

Each pushes the empty chat without the picker (`ShellActions.startSession`, `NewChatStart`):

- a project's page (`.folder`);
- New session on a branch, in a session's info card (`.folder` with the branch, which cuts a worktree from it);
- an unsent draft in the list (`.draft`).

A cancelled preparation turns the chat itself back into a draft with the plan it gave back (`.plan`).
A way in that names a project no server lists opens the picker over the empty screen, with the message kept.

## Fixture mode

`--fixture-new <picker|write|branch|agent>`, `--fixture-project <name>` (carrier by default), `--fixture-text <words>`, `--fixture-worktree` and `--fixture-send` walk it with no tapping (`RootShell.playFixture`).
The fixture servers answer the projects, the workspace (branches, ahead and behind, fetch), the agents and their options, the worktree names, `open` and the saved drafts; they take no upload.
A project with `refuseOpen` in `hosts.json` refuses the session with that text (billing on Work Mac).

`CarrierUITests/NewSessionMenuTests.swift` taps it ([UI tests](../../ios/AGENTS.md#ui-tests)).

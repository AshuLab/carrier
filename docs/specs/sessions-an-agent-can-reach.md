# An agent can reach other sessions

Status: spec

## Problem

The owner has many chat sessions, and each one is closed to the others.
To reuse how something was solved, they find that session, read it and copy the answer by hand.
To start another piece of work, see how one is going, tell it something or stop it, they leave the conversation they are in.
The agent of the session could do all of it for them, and the sessions MCP only lets it see itself, its parent and its children ([0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)).

Delegation has its own gaps.
`agents` lists each agent's reasoning efforts and `delegate_start` takes none of them.
A child cannot be cancelled, so one that hangs holds one of the four places.
A parent that lost its children's ids has no way to list them.
`capabilities` and `agents` both list the agents.
And asking for a delegation means writing the agent's name, model and effort in prose.

We know it is solved when the person can write "look at how we fixed it in `@that-session`" and the agent reads it; can ask the agent to open a session, say how the others are going, write to one or stop one; and can hand a task to an account by typing `@` and picking it.

## Solution

There is one symbol in the composer for what a message names, and a set of tools in the sessions MCP.
`@` names an agent or a session (and, later, a file), and `/` stays for commands.
[The prototype](../research/macos-app-design/explorations/sessions-an-agent-can-reach.html) is the design source for the lists, the tags and the lines of the transcript; its replies are made up.
It shows `#` for sessions, which was folded into `@` afterwards (see the product calls).

### `@` lists agents and sessions

Typing `@` at the start of a word lists, in this order: the agents that can take a delegation ("Delegate to"), then the other sessions ("Other sessions"), those of the same repository first.
A session row has a session icon with its state in the corner, the title, the repository, the short id and how long ago it was active; an agent row has the account's icon and color, its name and its harness.
Typing after the `@` filters all of them: agents by name, sessions by title or by the start of the id.
Up and Down move, Enter or Tab picks, Escape closes.
While the list is open Enter picks the marked row and Escape closes it, as with `/`.
With no match there is no list, so an email address, an `@` inside a word or a name that nothing has stays as text; `#` is no symbol of the box, so an issue number such as `#1129` is text too.

### A session

The pick puts a **session reference** in the message: a tag with the session icon and the title.
It holds the session's id and shows its current title, because titles change and repeat.
In the transcript, clicking it opens that session.

### The `@` is the key

The agent reads, writes to or stops a session only when the person named it with `@` in this conversation, or when this session created it ([0089](../adr/sessions/0089-an-agent-reaches-another-session-only-when-the-person-named-it.md)).
The access lasts for the rest of the conversation.
The list of sessions with their titles and states is always visible to the agent, so it can find one by title and ask the person to name it.
The host enforces this, so "only when I ask" does not rest on the agent obeying.

### An account

When `sessions.json` lists no chat agents, the agents of the list are the accounts of `providers.json`, so an account named `diego` is `@diego`.

The pick puts a tag in the message with the account's mark, its name, and the model and effort it will run with, for example "diego, Sonnet, high".
The tag always starts with the account's default, never with what was picked last time.
Clicking the tag opens a small panel with the models and the efforts that agent lists, and changes them for that message only; the pointer is a hand over it.
An agent with no efforts says so in the panel.

With the tag, "review this change" delegates to that agent, and "open a session and do X" creates the session on it.

### The default model and effort of an account

An account already has a default `model` in `providers.json`, and it gains a default `effort`.
A chat session or a delegation on an agent takes the model and effort of the call when it names them, else the agent's own in `sessions.json`, else the account's, else the harness's.
Today the chat does not read the account's `model` at all, and this changes that.
Settings > Providers lets the person choose both for each account.

### The sessions MCP creates and drives sessions

The agent can list the sessions with their states, read a reachable one, create one, write to a reachable one and stop it.

A **created session** is a user session and not a child: it is in the sidebar and the person can go on with it.
It starts in the same repository in its own worktree, or in the same folder when that is not a repository, on the creator's agent unless the person named another.
At most four sessions that a session created can be working, waiting for an approval or stuck in their preparation at once, so a loop of creations that fail does not go on.

A **message** to another session shows there with "sent from" and a reference to the sender.
One that is closed is resumed first.
One that is working, preparing or waiting for an approval refuses it, and the person decides whether to stop it.
So does one that waits for work in the background (a server, a watcher, a subagent) when the message would have to reopen it lowered: closing its conversation would end that work, and the agent has no such right.

**Stop** ends the turn that is running and leaves the conversation as it is.
On a session with no conversation yet (it is still being prepared) there is no turn to end, so it answers that it stopped nothing; cancelling a preparation deletes the session, which is the person's.

When a created session ends its first task, a **notice** appears in the creator's transcript with a reference to it and how it ended.
No turn starts there. ([sessions-between-sessions](sessions-between-sessions.md) changes this: the end of the first task wakes the creator once, a created session starts at the higher of its creator's level and the person's default, and the tools are renamed.)

### Permissions

An agent never gets more than its own permission through another session ([0090](../adr/sessions/0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md)).
A created session has the creator's permission level.
A message to an existing session runs at the lower of the two levels, and the session has its own back when the person next writes to it.
Only a turn that the person's message started can create, write or stop, so two agents cannot keep each other going.
Only the person answers an approval, in any session.

### What the transcript shows

Each action on another session (read, send, stop, list) is a step of the run's tool group, a row that says what it did ("Read", "Send to", "Stop", "List sessions"), names the session by its current title as a link, says how many messages or sessions it brought or that it failed, and opens to what was read, the message sent or the sessions listed ([every call is a step](sessions-between-sessions.md)); a session created is a card of its own, "Session created", which opens to show the task.
A delegation shows "Delegated to" the account, with the model, the effort and whether it is still working.
Asking how the sessions are going is a step that opens to one line per session with its state; one that waits for an approval says so.

### The delegation gaps

`delegate_start` takes an effort, a parent can list its children and cancel one, and `capabilities` no longer lists the agents.

## Scope

1. A delegation that names an effort runs the child at that effort, and one the agent does not list is refused with words.
2. A parent cancels a child: it stops, and its place among the four is free.
3. A parent lists its children with their agent and state, without having kept their ids.
4. `capabilities` answers the current session and the environment; the agents come from `agents` alone.
5. The person sets a default model and effort on an account, in Settings or in `providers.json`, and chats and delegations on it start with them unless the agent or the call says otherwise.
6. Typing `@` lists the agents with their account's mark first, and picking one puts its tag in the message with the default model and effort.
7. Clicking the tag changes model and effort for that message.
8. A message with a tag makes the agent delegate, or create the session, on that agent with that model and effort.
9. The same `@` list has the sessions as described, filtered by title or id, and shows nothing when nothing matches.
10. A session reference shows the icon and the current title in the composer and the transcript, and opens the session when clicked.
11. The agent reads a session the person referenced; one that was not referenced answers as one that does not exist.
12. The agent lists the sessions with title, repository and state, and the app draws the answer as a card whose rows open them.
13. The agent creates a session: in the sidebar, in its own worktree, on the creator's or the named agent, at most four working.
    Changed by [sessions-between-sessions](sessions-between-sessions.md#permission-of-a-created-session): it starts at the higher of the creator's level and the person's default.
14. The agent writes to a reachable session: the turn runs at the lower level, the receiver says who sent it, and a busy one refuses.
15. A session whose level was lowered has its own back when the person next writes to it.
16. The agent stops a reachable session.
17. Create, write and stop are refused in a turn the person's message did not start.
18. The creator gets a notice when a session it created ends its first task, and no turn starts. Changed by [sessions-between-sessions](sessions-between-sessions.md): it wakes the creator once.
19. Reading, creating, writing and stopping each show in the transcript as a line with the reference.

## Decisions

### Product calls

These came out of the conversation with the owner and a clickable prototype, and are written here with what lost.

- One `@` for agents and sessions, and files later. The first call was `#` for sessions and `@` for accounts, because a list of sessions is a list of items, `@` was wanted for delegating, and `&`, `[[` and `>` were weighed against `#`. It changed once the prototype was in use: one symbol with one list is simpler to learn, and `@` is where files will go too. The cost is a list with two kinds of rows, so each kind has its own heading and its own icon, and a session and an agent with one name get a different tag (the session's with the start of its id).
- Model and effort are changed on the tag after picking. A panel beside the account list, and a list step by step (account, model, effort), both make the person decide on every use what is almost always the default.
- The default always, not the last choice.
- The reference is the key. Every session open to every agent lost, because one hostile text would be enough to carry any conversation to another provider.
- A message runs at the lower of the two levels. Running at the receiver's lets a session that only reads have another one write for it.
- A notice, not a wake-up. The host would start turns while the person may be typing, which 0033 already turned down for children. Reversed by [sessions-between-sessions](sessions-between-sessions.md) and [0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md).
- A busy session refuses. A queue can come later.
- `history` is renamed `session_read`, to sit with `sessions`, `session_create`, `session_send` and `session_stop`. Nothing keeps the old name working. The ADRs and specs written before keep saying `history`.
- One pull request for all of it, built in one session. Three deliveries were proposed and turned down.

### Tools of the sessions MCP

| Tool | Access level | What it does |
| --- | --- | --- |
| `sessions` | reads as the session | Lists id, title, repository, agent, state and whether this session can reach it |
| `session_read` | reads as the session | Was `history`: reads this session, its parent or its children as before, and also a reachable one |
| `session_create` | acts as the session | Takes the task, and optionally agent, model, effort and a request id |
| `session_send` | acts as the session | Takes the session id, the message and a request id |
| `session_stop` | acts as the session | Takes the session id |
| `delegate_start` | acts as the session | Gains `effort`, checked against what the agent lists, as `model` is |
| `delegate_list` | reads as the session | The caller's children |
| `delegate_cancel` | acts as the session | Stops one of the caller's children |

All are pre-approved, as [0036](../adr/sessions/0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md) has it for the rest.
A child gets none of the new reach: `sessions` refuses it, and it never has `act`.
A request id makes a retry after a lost reply answer the same session or message, as in `delegate_start`.
`instructions.ts` names every new tool, which its test already requires.
There is no tool that answers an approval, deletes, renames or archives.

### References on the wire

The app sends the references of a message as data beside its text, session ids and agent picks with their model and effort, and the host never parses them out of the words.
The host records which sessions a conversation can reach, and keeps it across a restart and an agent switch.
A fork does not inherit it.
What the agent receives names each reference in words, with the session's id, and with no leading `@`, so neither harness reads one as a file mention or a shortcut of its own.
The stored message keeps what the person wrote and its references, which is what the app draws the tags from.
The app sends them only while the hello lists the capability for it, as for any new request ([checklist](../../src/control/AGENTS.md#adding-a-request-to-a-socket)).

### Permission of a lowered turn

The host lowers the receiver's options with the same rule that lowers a child's (`childOptions`), and reopens its conversation with them before the message; before the next message of the person it reopens it with its own.
Changing the options of the live conversation is not enough: Codex keeps what the person allowed for the session above a lowered sandbox, and a reopen drops it ([research](../research/allowances-after-lowering-a-session.md)).
Rules the person saved in the harness's settings, which is what Claude's "Always allow" writes, still apply, as they do to a child.
Restoring then, and not when the turn ends, keeps background work of that turn lowered.
The restore survives a restart of the host.
A receiver with no permission option has no level to lower and stays as it is; the switch of its agent drops the options kept for the person, which were another agent's.
Two messages at once reopen it once: the second is refused as busy, and so is one for a session that is switching its agent, being deleted or restored.
A message that could not be delivered leaves no trace, so a retry with the same `requestId` sends it again.

### Seams

Each story is tested through the seam the repo already has for it.

- Stories 1 to 4, 11 to 18: `createSessions` with `FakeChatRunner`, `FakeGit` and `FakeClock` in `src/sessions/sessions.test.ts`, and the tools through the MCP server in `src/sessions/mcp.test.ts`.
- Story 5: `src/config/providers.test.ts` for the schema, `src/sessions/sessions.test.ts` for the order of the defaults, and `docs/configuration.md` updated.
- What the Claude adapter starts a conversation with for an effort and a permission (1, 14, 15): `src/sessions/claude.test.ts`; Codex takes both through the options its tests already cover.
- The wire (8, 10, 19): `src/sessions/server.test.ts`, and a fixture in `macos/Tests/Fixtures` read by `CarrierCoreTests`.
- The lists, their filtering and the tags (6, 7, 9, 10): the logic in `CarrierCore`, beside `ComposerMenuTests`.
- What is drawn (5, 6, 7, 9, 10, 12, 18, 19): the [`macos-ui-change`](../../macos/AGENTS.md) procedure, with fixtures for each state and `docs/ui.md` updated for the new pieces.

## Out of scope

- Approving another session's permission requests: only the person does.
- Deleting, renaming or archiving sessions from the sessions MCP.
- A queue of messages for a session that is working.
- Searching inside the text of all conversations: a session is found by title or id.
- Naming an archived session, or a child one: the `@` list leaves them out, so the agent cannot read or drive them.
- Changing an agent tag's model and reasoning from the keyboard: the panel opens with a click. Accessibility, for a later change.
- Driving sessions on Antigravity, which has no permission levels: they can be read.
- Anything new for child sessions: they still reach their parent only and never delegate.
- `@` in `carrier chat`, the terminal client.
- Tools about the engine's epics.

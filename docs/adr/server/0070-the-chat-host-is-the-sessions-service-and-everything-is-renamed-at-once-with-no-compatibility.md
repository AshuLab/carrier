# 0070 - The chat host is the sessions service, and everything is renamed at once with no compatibility

- Status: accepted
- Date: 2026-12-04

## Context

[0013](../sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) named the process that holds the user's sessions the chat host, and [0067](../config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md) already noted that the name is narrower than what it does and that renaming it waited until the change worked.
[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) now makes it one of the services of a server, with the engine and, last, a terminal host, and the owner wants the processes and protocols to be named for what they hold: sessions, the engine, terminals.
A person talks to a session through a chat, but what the process keeps, numbers, resumes and closes is the session.

The name `chat` was in about 340 files and in what lives on disk (`<folder>/chat/`, `chat.db`, `chat.json`, `chat.sock`), in the CLI (`carrier chat-host`) and in the MCP the agents see (`carrier-chat`).

The owner's picture of the server is one parent process with a child process per service (sessions, the engine, later terminals).
That is supervision, step 6 of 0068, and gets its own record.

## Decision

The service is called **sessions**, and everything that names the process, what it holds and where it keeps it is renamed in one change, with no compatibility: no alias, no reading of both names, no migration of the old state.
Carrier has no installed base that depends on the old names, and a rename kept beside its old name is the state this record exists to end.

The rule that decides each name: what the process is, holds and where it keeps things is **sessions**; what a person does inside one session (the messages, events, approvals and questions, the agent runner, the conversation view, `carrier chat`) stays **chat**.

- On disk: `<folder>/chat/` becomes `<folder>/sessions/`, with `sessions.db`, `sessions.sock` and `sessions.json` (the config file that was `chat.json`); the per-session data, which was `chat/sessions/<session>/`, is `sessions/data/<session>/`.
- The process and its tools: `src/chat` is `src/sessions`, the hidden command is `carrier sessions-host`, the process is `carrier-sessions-host`, and the MCP the agents see is `carrier-sessions` (tool names `mcp__carrier-sessions__*`).
- The server and the app: the service is `/sessions` in `carrier server`, `ServiceName.sessions` and the sessions types of the app's connection code; what the person reads as "chat host" becomes "sessions service".

What is already on a machine under `<folder>/chat/` is not touched by the code, which starts fresh under `<folder>/sessions/`.
The worktrees of the sessions made under the old folder keep working where they are, because git holds their absolute paths; a person who wants those sessions in the new folder moves them by hand and repairs the worktrees.

## Alternatives considered

Renaming from the outside in, in layers, with the state on disk moved once and both names read for a release.
It is the careful path, and it was the first plan, but it leaves two names for one process for as long as the layers last, and the migration of a folder that holds git worktrees is a risk (git stores their absolute paths) taken for a name.

Renaming only the name a front-end sees.
It is the smallest change and leaves the process, its files and its CLI under a name with no plan to end it.

Keeping `chat`.
It costs nothing, and it keeps the narrow name that 0067 already called wrong now that the host owns the config files and will be one of three services.

`agents` instead of `sessions`.
The agents are what runs inside a session and the engine runs them too, so the name would not tell the two services apart.

## Consequences

One name for one process, in the code, on disk, in the CLI and for the agents.
The records 0013 and 0067 keep their titles: an ADR is not edited, and the glossary points from the old name to the new.

The sessions that exist on a machine before this change are not shown by the new build: it looks in `<folder>/sessions/`.
That is the price of no migration, accepted for a project without an installed base; the sessions are not deleted.

The word `sessions` is also narrower than the config ownership 0067 gave the host (it owns the files of the engine too), a use of the word that another record may have to settle.

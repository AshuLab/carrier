# 0070 - The chat host is the sessions service, and the rename goes from the outside in

- Status: proposed
- Date: 2026-12-04

## Context

[0013](../sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) named the process that holds the user's sessions the chat host, and [0067](../config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md) already noted that the name is narrower than what it does and that renaming it waited until the change worked.
[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) now makes it one of the services of a server, with the engine and, last, a terminal host, and the owner wants the processes and protocols to be named for what they hold: sessions, the engine, terminals.
A person talks to a session through a chat, but what the process keeps, numbers, resumes and closes is the session.

The name `chat` is in about 340 files and in what lives on disk (`<folder>/chat/`, `chat.db`, `chat.json`, `chat.sock`), in the CLI (`carrier chat`, `carrier chat-host`) and in the MCP the agents see (`carrier-chat`).
Renaming all of it in one change would leave an installed app and a newer host unable to understand each other and would move the state of every existing install.

The owner's picture of the server is one parent process with a child process per service (sessions, the engine, later terminals).
That is supervision, step 6 of 0068, and gets its own record.

## Decision

The service is called **sessions**.
`chat` stays the word for the conversation a person has inside a session, and for the view that shows it.

The rename goes from the outside in, in layers, each its own commit:

1. what a front-end sees of the server: the service's name in `carrier server` (`GET /sessions`, `services.sessions` of `GET /info`), `ServiceName.sessions` in the app, and the new Swift clients named for sessions;
2. the inside: `src/chat` to `src/sessions`, the CLI command, and the state on disk (`<folder>/sessions/`, `sessions.db`, `sessions.sock`), moved once on start, with the app and the host reading both names for one release;
3. the config file `chat.json` and the MCP `carrier-chat`, each with its own record, since a person's files and the tool names an agent has seen depend on them.

Until a layer lands the old name stays in its place, and the glossary says which is which.
No alias is kept for the names of the spike (`/chat` was never released).

## Alternatives considered

Everything at once.
It is the cleanest end state and one diff to read, but an installed app and a newer host stop understanding each other, and the existing state has to be moved by hand or is lost.

Only the outside name, and nothing else.
It is the smallest change, and it leaves two names for the same process with no plan to end that.

Keeping `chat`.
It costs nothing, and it keeps the narrow name that 0067 already called wrong now that the host owns the config files and will be one of three services.

`agents` instead of `sessions`.
The agents are what runs inside a session and the engine runs them too, so the name would not tell the two services apart.

## Consequences

For a while there are two names for one process, `sessions` outside and `chat host` inside, and the glossary has to say so.
The records 0013 and 0067 keep their titles: an ADR is not edited, and the glossary points from the old name to the new.

The name `sessions` is also narrower than the config ownership 0067 gave the host, a third use of the word that another record may have to settle.

A rename of the state on disk is a migration, with the usual risk of one: it is its own layer so it can be tested alone.

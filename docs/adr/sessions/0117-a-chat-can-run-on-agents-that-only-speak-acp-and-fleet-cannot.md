# 0117 - A chat can run on agents that only speak ACP, and Fleet cannot

- Status: proposed; extends [0013](0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) and [0020](../agents/0020-accounts-live-in-a-file-both-processes-read.md)
- Date: 2026-12-28

## Context

Carrier runs three agents, Claude Code, Codex and Antigravity, and each took an adapter of its own.
Other tools of its kind run many more, and about 45 agents are in the public registry of the Agent Client Protocol.
Fleet needs more of an agent than a chat does: a headless run, its skills, its usage limits and a permission mode for unattended work.

## Decision

One adapter (`src/sessions/acp.ts`) drives any agent that speaks the protocol as it is written, and what differs between two of them is an entry of a table.
OpenCode, GitHub Copilot, Kilo Code, Goose and Qwen Code are the first five.

An account of `providers.json` can name them, and only a chat runs it: the config of Fleet is loaded without those accounts, so a role that names one is refused.

An agent enters the table after a real turn, an approval, a resume and the sessions MCP were tried with it, never from its documentation alone.
The agent is always the real one; for Kilo, Goose and Qwen the model behind it was a script on this machine that answered what each try needed.
It also needs a place for the instructions of the host, which carry the handoff of a session that changes agent: Kimi has none over the protocol, so it is not in the table.

The composer's access says what the agent does.
OpenCode, Kilo and Goose ask for nothing unless they are told to, so Carrier starts each agent asking before it edits or runs a command.

## Alternatives considered

A free `command` that speaks ACP, written by the person.
It covers every agent at once, but the tries found that each one needs something of its own: where the instructions go, which mode asks, when a call says its command.
A wrong guess about the mode that asks is an agent that edits unasked.

Moving Antigravity to the same adapter.
Its protocol carries extensions (subagents, background commands, turns of its own) that would be half of the shared code.

## Consequences

These sessions have no level on the permission scale, as Antigravity's, so they neither start provider runs nor are reached by another agent, and they cannot be forked or steered.
Usage does not count them.

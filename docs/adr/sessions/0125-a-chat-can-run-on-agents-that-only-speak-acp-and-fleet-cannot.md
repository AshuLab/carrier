# 0125 - A chat can run on agents that only speak ACP, and Fleet cannot

- Status: proposed; extends [0013](0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) and [0020](../agents/0020-accounts-live-in-a-file-both-processes-read.md); amended by [0122](0122-every-chat-has-one-access-scale-and-a-new-session-starts-free.md)
- Date: 2026-12-28

## Context

Carrier runs three agents, Claude Code, Codex and Antigravity, and each took an adapter of its own.
Other tools of its kind run many more, and about 45 agents are in the public registry of the Agent Client Protocol.
Fleet needs more of an agent than a chat does: a headless run, its skills, its usage limits and a permission mode for unattended work.

## Decision

One adapter (`src/sessions/acp.ts`) drives any agent that speaks the protocol as it is written, and what differs between two of them is an entry of a table.
OpenCode, GitHub Copilot, Kilo Code, Goose and Qwen Code have entries of their own.
The rest of the public registry is known only by its command (`plainAcpAgents` in `src/harnesses/names.ts`), and an account on `acp` names any other command.

An account of `providers.json` can name them, and only a chat runs it: the config of Fleet is loaded without those accounts, so a role that names one is refused.

An agent gets an entry of its own after a real turn, an approval, a resume and the sessions MCP were tried with it, never from its documentation alone.
The agent is always the real one; for Kilo, Goose and Qwen the model behind it was a script on this machine that answered what each try needed.

One known only by its command is taken at its word: it gets the sessions MCP when it says it takes one over HTTP, the models it lists, and the steps `default`, `acceptEdits` and `free`.
The instructions of the host, with the handoff of a session that changes agent, go before its first message.

Carrier installs no agent and signs nobody in.
When an agent asks to be told of a login, Carrier names only the method that takes the one the person already has (Grok's `cached_token`); without it the session says which command signs in.

## Alternatives considered

Only the agents that were tried.
It was the first decision: each one tried needed something of its own, and a wrong guess about the mode that asks is an agent that edits unasked.
With `free` as the start that guess no longer decides what a session does, and the person asked for every agent the protocol reaches.

Reading the registry over the network.
The list changes little, its entries are packages to install, which Carrier does not do, and some binaries have names that other programs use (`bob`, `nova`, `cortex`).

Moving Antigravity to the same adapter.
Its protocol carries extensions (subagents, background commands, turns of its own) that would be half of the shared code.

## Consequences

These sessions have no level on the permission scale, as Antigravity's, so they neither start provider runs nor are reached by another agent, and they cannot be forked or steered.
Usage does not count them.

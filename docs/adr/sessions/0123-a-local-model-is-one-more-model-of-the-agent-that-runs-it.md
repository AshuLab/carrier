# 0123 - A local model is one more model of the agent that runs it

- Status: proposed; extends [0013](0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) and [0125](0125-a-chat-can-run-on-agents-that-only-speak-acp-and-fleet-cannot.md)
- Date: 2026-12-28

## Context

LM Studio and Ollama serve models and have no harness: nothing in them reads a file or runs a command.
Claude, Codex and OpenCode can each be pointed at one of them.
Fleet already did it for Claude and Codex, through an account whose `provider` names the server.
A chat read that account and ignored its `provider`, so it ran in the cloud what the person had said to run on their machine.

## Decision

The models of a server that answers are listed among the models of Claude, Codex and OpenCode, marked `local`; the apps draw them first, because an agent's own list is long.
The id of one is `<server>:<the server's id>` (`lmstudio:qwen/qwen3-4b-2507`), so a session, a default and a plan name it like any other model.

`withLocal` (`src/sessions/local-models.ts`) wraps the agent's runner, as `withFree` does for the access, and points that one process at the server: Claude by its environment, Codex by `-c model_provider`, OpenCode by `OPENCODE_CONFIG_CONTENT`.
Nothing is written in the agent's own files.

It never falls back to the cloud: a server that is off, or a model it no longer has, refuses to open the session and says so.
An account that names a server lists only that server's models, and its chats run there.

The model is chosen when a session starts and stays for as long as the session is open.

## Alternatives considered

A provider of its own for each server, beside Claude and Codex.
It would need a harness of Carrier's, or one chosen for the person.

Another account per server and agent.
Fleet needs it, because a role names an account; in a chat it is a form to fill in for what is one choice in a list.

## Consequences

The agent still has to be signed in, even for a model that does not need it.

A turn on a local model says no price, and the context the server loaded the model with: Claude prices a model it does not know as one of the cloud, and both it and Codex guess its window.
It spends none of its account's limits, so the session shows none, and Usage counts it under Local servers, except OpenCode's, which Usage does not count at all.

Carrier does not check that a model can use tools or that its context is large enough, and a small one fails at long work.

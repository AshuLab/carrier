# OpenCode and Copilot over the Agent Client Protocol

> Research of 2026-12-28, for [ADR 0117](../adr/sessions/0117-a-chat-can-run-on-agents-that-only-speak-acp-and-fleet-cannot.md).
> Each agent was driven over stdio with a script: a turn that runs a command and edits a file, a cancel, a tool of an HTTP MCP server, instructions of the host, and a resume in a new process.
> Versions: OpenCode 1.16.2 and 2.6.7 (`opencode acp`), Copilot CLI 1.0.129 (`copilot --acp`).

## What both do

`initialize`, `session/new`, `session/prompt`, `session/cancel`, `session/set_config_option`, `session/request_permission`, and an HTTP MCP server with its bearer header in `mcpServers`.

## What differs

| | OpenCode 2.6.7 | Copilot 1.0.129 |
|---|---|---|
| Resume | `session/resume`, says nothing again | `session/load`, replays the conversation |
| Models | a `model` option, and the levels of the current model in `effort` | not listed |
| Asks before acting | no, unless its config says `permission: { edit: "ask", bash: "ask" }` | yes; the option `allow_all` is `off`, `auto` or `on` |
| Modes | `build`, `plan` | URLs ending in `#agent`, `#plan`, `#autopilot` |
| Instructions of the host | `instructions` of `OPENCODE_CONFIG_CONTENT` | `.github/instructions/*.instructions.md` in a folder of `COPILOT_CUSTOM_INSTRUCTIONS_DIRS`; an `AGENTS.md` there is not read |
| A call | announced with no input, which comes in the next update | announced whole, with the command as its title and no name |
| MCP tools | inside its own `execute` tool, as code | `<server>-<tool>`; the permission request leaves the server out |
| Usage of a turn | that turn | the total of the conversation |
| Title | written by the agent | the first message again |

- OpenCode 1.16.2 ends a turn its model refused with `end_turn`, no text and no tokens; its log said "Update OpenCode to the latest version to use free models".
  The adapter takes a turn with nothing in it as a failure.
- One free model of OpenCode (`deepseek-v4.1-flash-free`) sometimes never answered, with nothing on the wire; others answered in seconds.
- Copilot writes notices of its own ("Warning: 11 of 40 skills exceeded…") as answer chunks with no `messageId`.
- OpenCode 2.x keeps the settings of each `opencode acp` apart: a session opened with Carrier's `permission` asks while one opened without it, at the same time, does not.
  Its other commands (`opencode session delete`) start a background server that stays, so a probe deletes its conversation with `session/delete` of the protocol.
- Copilot has no command that says whether it is logged in, and no `session/delete`, so its account shows no state and a probe leaves an empty conversation in its history.

## Not tried

- The errors each sends when its quota runs out.
- Any other agent of the registry (`https://cdn.agentclientprotocol.com/registry/v1/latest/registry.json`): Cursor (`cursor-agent acp`), Grok (`grok agent stdio`), Gemini (`gemini --acp`), Kimi, Qwen and Droid are there with the arguments they take.

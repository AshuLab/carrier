# Agents over the Agent Client Protocol

> Research of 2026-12-28, for [ADR 0121](../adr/sessions/0121-a-chat-can-run-on-agents-that-only-speak-acp-and-fleet-cannot.md).
> OpenCode and Copilot were driven over stdio with a script: a turn that runs a command and edits a file, a cancel, a tool of an HTTP MCP server, instructions of the host, and a resume in a new process.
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

## Kilo, Goose and Qwen

> Same day, with a home folder of their own and no account: the agents are the real ones, and the model was a local server that spoke the OpenAI API and answered from a script (a command, an edit, a tool of the MCP server, a refused key).
> What a real model does with them was not tried.

| | Kilo 7.8.32 | Goose 1.64.0 | Qwen Code 0.33.1 |
|---|---|---|---|
| Command | `kilo acp` | `goose acp` | `qwen --acp` |
| Resume | `session/resume` | `session/load`, replays the conversation | `session/resume` |
| Asks before acting | no, unless its config says so, as OpenCode | no, unless `GOOSE_MODE=approve` | through a classifier (`auto`), unless `--approval-mode default` |
| Modes | `code`, `plan`, `ask`, `debug`, `orchestrator` | `auto` (never asks), `approve`, `smart_approve` | `plan`, `default`, `auto-edit`, `auto`, `yolo` |
| Instructions of the host | `instructions` of `KILO_CONFIG_CONTENT` | a file in `CONTEXT_FILE_NAMES`, which replaces its default list | `--append-system-prompt` |
| A call | with no input, which comes next | whole, with no kind; its tool is in `_meta.goose.toolCall` | with no input, which comes next |
| MCP tools | `<server>_<tool>` | `<server>__<tool>` in `_meta` | behind its own `tool_search` and `tool_call`; the request says the tool in `_meta.toolName` |
| Usage of a turn | that turn | that turn | only in `_meta` of the chunks, not read |
| With nothing set up | opens | `-32603` with `GOOSE_PROVIDER` in `data` | `-32000` |

- A cancel ended the running command in the three, and closing them left no process.
- Goose reads `GOOSE_MOIM_MESSAGE_FILE` too, but repeats it in every message of the conversation.
- Goose asks an MCP server for `server/discover` first, and drops the server when the answer is not the one of MCP 2026-07-28.
  The sessions MCP speaks older versions, so it now says the method is unknown, and Goose, Claude Code 2.1.358 and Antigravity 1.6.4 go on with `initialize`; Codex 0.180.0 never asks.
- Qwen's answers have no `messageId`, as Copilot's notices.

## The rest of the registry

> Same day, each in a scratch home with no account: `initialize`, then `session/new`.

| Agent | Answers | With no account | MCP over HTTP |
|---|---|---|---|
| Gemini CLI 0.74.1 | yes | `-32000` | yes |
| Kimi Code 2.11.1 | yes | `-32000` | yes |
| Factory Droid 1.42.0 | yes | `-32000`, with a pairing code in the message | yes |
| Cline 3.0.77 | yes | `-32000`; it takes a saved login by itself | does not say, so no |
| Auggie 1.3.1 | yes | `-32000` | yes |
| Grok | yes | `-32000`; it wants `authenticate` with `cached_token` for a saved login | yes |
| Qoder 1.2.7 | yes | `-32000` | yes |
| CodeBuddy | yes | `-32000` | yes |
| DeepAgents 0.0.1 | yes | opens, and the turn fails without a model's package | no |
| pi-acp 0.0.36 | yes | needs `pi` on the path | no |

- Kimi did a turn, an approval, an MCP tool and a resume with a scripted model, but takes no instructions: `--agent-file` is not an option of `acp`, and the instructions of an MCP server are not shown to its model.
  So the instructions of the host go before the first message.
- Cursor answers `initialize` and opens no session without an account.
- Muse, Kiro, Devin, Junie, Mistral Vibe, Amp and the smaller ones come from the registry's command and were not run.

## Not tried

- A turn of any agent of the table above on a real account, and what each does without asking.
- The errors each sends when its quota runs out.
- The agents left out because another program has their name (`bob`, `nova`, `cortex`, `duo`, `pool`) or because they run through `uvx` (`fast-agent`, `minion-code`): an `acp` account takes them.

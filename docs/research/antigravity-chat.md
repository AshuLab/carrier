# Antigravity (`agy`) in the chat

> Spike from 2026-12-09.
> Answers how the chat host can run a session on Antigravity as it does on Claude and Codex (`src/chat/agy.ts`).
> Everything below was run against `agy` 1.5.27 in a scratch folder, with the cheapest model.
> The second half reads how T3 Code (`packages/provider-acp`, `apps/server/src/provider/acp/Antigravity*`) drives the same protocol.

## Result

The chat speaks the Agent Client Protocol with `agy acp`: JSON-RPC over stdio, one object per line, a process per conversation.
The engine's headless runner (`agy -p --output-format stream-json`, [antigravity.md](antigravity.md)) cannot serve a chat: it has no approvals, no model change inside a conversation and no way to stop a turn.

| What the adapter needs | Result |
|---|---|
| Start, with the models and their levels | `initialize` then `session/new {cwd, mcpServers}`: `models.availableModels`, `modes` and `configOptions` (`model`, `thought_level`, `mode`) |
| Not logged in | `session/new` fails at once with `-32000 "Authentication required"`, no browser opened, no wait |
| Resume | `session/resume {sessionId, cwd, mcpServers}` restores the context and replays nothing; an unknown id fails with `-32603 "Failed to read session"` (`session/load` says `-32002`, and replays the history) |
| Choose a model, a level, a mode | `session/set_config_option {sessionId, configId, value}`, in a running conversation |
| A turn | `session/prompt {sessionId, prompt:[{type:"text"}]}` answers `{stopReason, usage}` at the end; `session/update` carries the rest |
| Approvals | the server asks `session/request_permission` (its id is a text, `"1"`) with options of kind `allow_once`, `reject_once`, and `allow_always` in some versions |
| Stop | the notification `session/cancel {sessionId}`; the prompt then answers `stopReason: "cancelled"` and the running command ends |
| Usage | `usage` of the prompt's answer, and `usage_update {used, size}` for the context |
| Commands and skills | `available_commands_update`: the built-ins (`goal`, `compact`, `plan`...) and the skills, as one list; `/name args` is sent as the text of a prompt |
| The chat MCP | `mcpServers: [{type:"http", name, url, headers:[{name, value}]}]` of `session/new`; the capability `mcpCapabilities.http` is advertised |
| The handoff of a switched session | `_meta.antigravity.systemPrompt.append` of `session/new`, when `agentCapabilities._meta.antigravity.systemPrompt.append` is true |

## Models and levels

`session/new` lists models twice.
`models.availableModels` has `gemini-4-neon-high`, `gemini-4-neon-xhigh`, `claude-sonnet-5-5-low`: a family and a level in one id, which is what `agy models` prints and what the engine's `--model` takes.
The `model` option has the families, `gemini-4-neon`, and `thought_level` has `low`, `medium`, `high`, `xhigh` for the family that is current.
A family does not have every level (`gemini-4-carbon` has no `xhigh`, `gemini-pro-orchestrator` has none), so the adapter derives the levels of a family from the suffixes it is listed with and offers them as the `efforts` of its model, which is what the message box's slider reads.
Changing the model keeps the level when the new family has it and takes `high`, else the middle one, when it does not.

## Permissions

What agy asks depends on `toolPermission` in `~/.gemini/antigravity-cli/settings.json` (`always-proceed`, `request-review` (its default), `strict`), not on the client.
With `always-proceed`, which this machine has, nothing asked, not even a write outside the workspace.
With `request-review`, tried in a scratch folder (`agy acp --gemini-dir <folder>` with a `settings.json` and a link to the login), a shell command asks, and `Deny` ends the call with "user denied permission" and the turn goes on.
The `mode` option (`default`, `accept-edits`, `auto`, `plan`) is agy's own scale; the adapter names it `permissionMode` with Claude's ids (`acceptEdits`), so the message box's access slider draws it with no change in the app.
`agy acp` takes `--dangerously-skip-permissions`; the chat does not pass it.

## Measured while answering the review

- A cancel sent at once, with no wait after the prompt, is taken: the prompt answers `cancelled` in under two seconds at 0, 50, 300 and 1500 ms (T3 Code's note that agy drops an early cancel was not seen with 1.5.27).
  The adapter still gives a turn that has said nothing two seconds before it cancels, and ends the process when the turn is not over fifteen seconds after the cancel; those two numbers guard a hung agy and were not needed here.
- `session/new` writes a conversation file (`conversations/<id>.db`) even when no turn follows, and `session/close` does not delete it.
  The options probe (`probe: true` in `open`) therefore deletes its own empty conversation with `agy conversations clean --yes <id>`, and only that one: a conversation that was resumed or that took a turn is never deleted.
- `refusal` is read by T3 Code as a quota that ran out; it was not seen here, so the adapter tells it as a refusal with no limit claimed.
- `agy -p /usage`, the doctor's login probe, takes 3.1 to 3.5 s, inside the five seconds of the chat's health limit but not by much.

## Background work and subagents

- A command that outlives its turn: `run_command` carries `IsDaemon: true` in `rawInput` for a server, and the turn ends normally while the server runs; the call gets no completed update.
  A command that is not a daemon holds the turn open until it ends, and agy wakes itself to tell it (a `sleep 12` ended the turn at 17.9 s).
  The adapter ends a call still open at the end of a turn as `ok` with the output "Left running in the background", as T3 Code does (`terminalizeOpenForegroundTools`), so it does not stay a call in progress for ever.
- agy starts such a command in a process group of its own, so killing agy's group left the server running (PID 1, still listening).
  `session/cancel`, sent even after the turn ended, makes agy end its running commands (the server was gone within three seconds); `session/close` answers `{}` and does not.
  T3 Code sends `session/close` and, on Linux only, reaps a systemd scope; on macOS it leaves such a daemon.
  `close()` therefore sends `session/cancel` and then `session/close` (three seconds at most) to a conversation that spoke, before it ends the process: measured with agy 1.5.27, the close takes 0.2 s and nothing is left.
- Subagents: `invoke_subagent` asks for approval like any call, the subagent reports with `send_message` (also asked), and the main agent answers.
  They show as ordinary calls; ACP gives them no session id, and T3 Code reads `brain/<id>/` to draw them.
  Showing subagents and background commands in the window header, as Claude and Codex do, is not done.

## What T3 Code does that this adapter does not

- It sends `authenticate` before the session and runs `agy acp --login` itself, pasting the code back: this adapter uses the login the person already has, as the other two do.
- It reads agy's SQLite log (`conversations/<id>.db`, step type 17) to learn of an API error or a quota that agy reports as `end_turn`.
- It answers the native questions agy asks (`interaction_*` permission requests and `elicitation/create`), turns the `update_steps` call into a plan, and reads subagent work from `brain/<id>/`.
- It holds a private `GEMINI_HOME` per account and links `skills.json`, `mcp_config.json` and `GEMINI.md` into it.
- It waits up to 10 s for agy's own MCP servers to be ready before the first prompt, and steers: a prompt sent in the middle of a turn changes the turn (agy 1.5+).

None of it is needed for a first version; the first, second and third are the next steps.

## What T3 Code does that this adapter also does

- `session/resume` and not `session/load`, so a resumed conversation does not replay its tool calls.
- Answers `-32601` to a request it does not serve, so it never holds a turn.
- Ignores the lines of stdout that are not JSON (the sign-in link), and never logs them.
- Reads `inputTokens` without the cache (`cachedReadTokens` is apart) and `outputTokens` with the reasoning (`thoughtTokens` is a part of it).
- Waits for the prompt to be there before it sends `session/cancel`, because agy drops a cancel that comes first, and ends the process when the turn does not end.

## Not done

- A fork: agy lists `fork` among its session capabilities, but a fork cut at a turn is not what it offers; the adapter refuses it (`agent.forkFailed`).
- Delegation: agy's permission modes are not on Carrier's scale (ADR 0036), so a session on it does not delegate.
- Attachments other than text, and the native questions of agy.
- An error that agy reports as an ordinary end of turn (a 429, an expired token in the middle of a turn).
- A test of the whole adapter against the real `agy`: it ran by hand (open, models, a turn with a command, deny, stop, resume, an unknown id); `src/chat/agy.test.ts` replays what agy answered.

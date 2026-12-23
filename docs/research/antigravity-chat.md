# Antigravity (`agy`) in the chat

> Spike from 2026-12-09.
> Answers how the chat host can run a session on Antigravity as it does on Claude and Codex (`src/sessions/agy.ts`).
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

## Checked again with agy 1.6.3 (2026-12-23)

Run against the real `agy` in scratch folders, in the `auto` mode and with `toolPermission: always-proceed`.

- agy asks for its own bookkeeping whatever the setting: `invoke_subagent`, `send_message`, `manage_task` (even `status`), `schedule` and `update_steps`.
  The adapter answers those itself: `manage_task` only for `list`, `status` and `kill` (`send_input` types into a command, so it asks), and `send_message` only to an agent of the same conversation.
  A new tool of this kind goes in `INTERNAL_TOOLS` of `src/sessions/agy.ts`.
- A subagent can launch its own, and each one's report goes to its parent, not to the main session.
  Their calls carry the id of the one that makes them and nothing of its parent, so the adapter files them under the subagent the main agent launched.
- agy gives up on a request of a subagent after 60 s and fails the call; one of the main agent waits (160 s, no end seen).
  The adapter closes the request when its call ends.
- `session/cancel` with a request open makes agy send the failed call before it ends, so events still come while a session closes.
- A command left running that ends after its turn wakes the agent: agy sends its answer with no prompt, and nothing says it is over.
  `usage_update` comes once after each answer of the model, and the calls of that answer within some milliseconds, so the adapter ends such a turn one second after a `usage_update` with no call.
- A server of `mcpServers` is hidden behind `call_mcp_tool`, and the agent reads a file to find its tools, unless `_meta.antigravity.eagerMcpServers` of `session/new` names it.
- An edit ends with `content: [{type: "diff", path, oldText, newText}]`, the whole file on both sides (no `oldText` for a new one).
- An error of the API ends the turn as `end_turn`; it is the last row of `steps` (type 17) in `~/.gemini/antigravity-cli/conversations/<id>.db`, seen for a balance that ran out (429).
  Fields 24 > 3 > 1 and 2 of its payload are the sentence for the person and the technical one.

## Permissions

What agy asks depends on `toolPermission` in `~/.gemini/antigravity-cli/settings.json` (`always-proceed`, `request-review` (its default), `strict`), not on the client.
With `always-proceed`, which this machine has, nothing asked, not even a write outside the workspace.
The exception is `update_steps`, agy's own list of steps, which asked in a real chat (2026-12-16) with that setting, so the adapter answers it without asking the person.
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

- A command that outlives its turn: `run_command` carries `IsDaemon: true` in `rawInput` for a server, and the turn ends normally while the command runs.
  A command that is not a daemon holds the turn open until it ends, and agy wakes itself to tell it (a `sleep 12` ended the turn at 17.9 s).
  The adapter ends a call still open at the end of a turn as `ok` with the output "Left running in the background", as T3 Code does (`terminalizeOpenForegroundTools`), so it does not stay a call in progress for ever.
- When a daemon ends on its own, agy says so after the turn: a late `tool_call_update` with `status: completed` and the `exit_code` (a `sleep 8` started at 5.5 s, the turn ended at 11.9 s, the update came at 13.6 s).
  The adapter lists a daemon in `background` while it runs and, on that update, stores it as a `process` that ended (`completed`, or `failed` with a bad exit code) and lists the rest again.
  T3 Code has no process of its own for it: the command is a tool row that reads "Running sleep" and then "Ran sleep".
- agy starts such a command in a process group of its own, so killing agy's group left the server running (PID 1, still listening).
  `session/cancel`, sent even after the turn ended, makes agy end its running commands (the server was gone within three seconds); `session/close` answers `{}` and does not.
  There is no way to end one command: `stopTask` of a daemon sends the cancel, and every command left running ends as `stopped` with it.
  A cancelled turn ends them too.
  T3 Code sends `session/close` and, on Linux only, reaps a systemd scope; on macOS it leaves such a daemon.
  `close()` therefore sends `session/cancel` and then `session/close` (three seconds at most) to a conversation that spoke, before it ends the process: measured with agy 1.5.27, the close takes 0.2 s and nothing is left.
- Subagents: `invoke_subagent` (`Prompt`, `Role`, `TypeName`) asks for approval like any call and answers at once (`completed` in 40 ms, no output); the subagent works on and reports with a `send_message` (`Message`, `Recipient` = the main session's id), which is asked too.
  The adapter answers both without asking the person.
  The main turn stays open while it works.
  ACP shows nothing of what the subagent does but the calls it makes, with the id of each as `<subagentId>:call_…`; its thinking and its text are not sent, and no usage of its own.
  Nothing links that id to the launching call: T3 Code finds the link on disk, in the child's inbox (`brain/<id>/.system_generated/messages/*.json`, `sourceMetadata.tool.toolCall.id`), and reads the child's state (`brain/<root>/.system_generated/subagents/<id>.json`) and thread (`logs/transcript.jsonl`).
  The adapter reads no file: it binds the first call of an unknown id to the earliest launch not yet heard from, which is right for one subagent at a time and for several that speak in the order they started.
  A task is the launching call (`taskId` = its `callId`; `Role` is the type and the first line of the `Prompt` the title); the calls of the subagent carry its `parentCallId` and count as its progress; its `send_message` to the main session ends it as `completed` with the message as summary; one that has not reported when the turn ends ends with it (`completed`, `stopped` for a cancel, `failed` for any other reason); a launch that fails fails it.
  A subagent cannot be stopped alone (a cancel would end the turn), so `stopTask` refuses one, as T3 Code's ACP adapter does not implement it either.
  Not done: a swarm (`swarm` tool), a batch launch in one call, tokens and time of a subagent, and reading `brain/`.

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
- A test of the whole adapter against the real `agy`: it ran by hand (open, models, a turn with a command, deny, stop, resume, an unknown id); `src/sessions/agy.test.ts` replays what agy answered.

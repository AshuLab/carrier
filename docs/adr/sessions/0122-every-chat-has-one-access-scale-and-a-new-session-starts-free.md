# 0122 - Every chat has one access scale, and a new session starts free

- Status: proposed; amends [0033](0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md) and [0036](0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md) (the levels) and [0125](0125-a-chat-can-run-on-agents-that-only-speak-acp-and-fleet-cannot.md) (each agent started asking)
- Date: 2026-12-28

## Context

Each agent had its own words for what it may do without asking: Claude one setting, Codex two, the ACP agents whatever they listed.
A new session started by asking, and none could be told to just do the work: the step drawn as the freest, Claude's `dontAsk`, refuses what was not allowed beforehand.
T3 Code has the same four steps for every agent and starts in the freest ([its source, 2026-12-28](https://github.com/pingdotgg/t3code)).

## Decision

One option, `permissionMode`, with the same steps for every agent:

| Step | What the agent does without asking |
|---|---|
| `plan` | reads; it changes nothing |
| `default` | reads; it asks before it edits or runs a command |
| `acceptEdits` | edits files inside the session's folder too |
| `auto` | what it judges safe |
| `free` | everything, outside the folder too |

An agent offers the steps it can keep; every one offers `default` and `free`.

A session the person starts is `free` unless they, their defaults, their project or their agent say otherwise.
A session that is already there keeps what it had, and one that never chose keeps asking.
A session an agent creates never starts freer than its creator or the person's default for that agent, as before ([0100](0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md)); no default counts as asking.
A session that changes agent takes its `free`, `acceptEdits` or `default` with it.

Codex has a free step of its own (`never` with `danger-full-access`).
For every other agent Carrier answers its requests, each time with the choice that is only for that time, so going back to asking takes effect at once and nothing is left in the agent's own settings.
A plan to approve and a question go to the person in every step.

`acceptEdits` over ACP is Carrier's answer too: only for an edit whose every path is inside the folder once its links are followed, and never for a hidden file or folder (`.git`, `.cursor`, `.env`), because a hook is a command and an agent could change its own settings.

A default the agent does not have (Plan on one with no such step) becomes `default`, never `free`.

## Alternatives considered

Claude's `bypassPermissions`.
It does the same, but refuses to run as root, and a session cannot enter it later unless it was started for it.

Each agent's own switch (`--yolo`, `--allow-all`).
There is one per agent, several last after the session, and an agent Carrier has not tried may have none.

## Consequences

A free agent can delete files, spend money and reach anything the person's user can, and nothing undoes it.
The message box says "Free" while it is on.

An agent that does not ask over the protocol is as free as its own settings let it, whatever the step: for an agent known only by its command, `default` says so.

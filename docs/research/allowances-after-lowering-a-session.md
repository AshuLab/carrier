# What a person allowed, after the session's permission is lowered

Tried on 2026-12-11 against the real Claude Code and Codex, through Carrier's own adapters, in temporary folders, for [the spec of reaching other sessions](../specs/sessions-an-agent-can-reach.md).
The question: a session where the person allowed something is lowered for one turn; does the allowance still let it run?

| What the person chose | Lowered in the running conversation | Conversation reopened at the lower level |
| --- | --- | --- |
| Claude, "Allow and switch to acceptEdits" | Gone: it asked again | Not tried, the mode is what the reopen sets |
| Claude, "Always allow <command>" | Still runs, also in `dontAsk` | Still runs, also in `dontAsk` |
| Codex, "Allow changes to these files for the session" | Still runs: it wrote the file with the sandbox `read-only` | Gone: it asked again |

So lowering the options of a live conversation is not enough: Codex keeps a session allowance above its own sandbox.
Reopening the conversation drops it.

Claude's "Always allow" is not an allowance of the session.
It writes a rule to the folder's `.claude/settings.local.json`, and the person's saved rules apply in every mode, to a child session too ([0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)).

Not tried: Claude's "Allow <folder>", and Codex's "Always allow <command>", which also saves a rule of the person's.

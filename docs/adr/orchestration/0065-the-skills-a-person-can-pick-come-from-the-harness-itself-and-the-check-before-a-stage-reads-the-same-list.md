# 0064 - The skills a person can pick come from the harness itself, and the check before a stage reads the same list

- Status: proposed
- Date: 2026-12-03

## Context

[ADR 0060](0060-a-person-names-a-stages-skill-through-the-role-and-init-and-the-app-write-the-roles-own-skills.md) lets a person name a stage's skill in free text, and the app says under each name whether the account's harness finds it.
That answer, and the engine's check before a stage (`missingSkill`), both come from `src/harnesses/skills.ts`, which guesses folders for each harness and asks about one name at a time.
Measured on one machine for Claude Code, a scan of the usual folders found 107 skills where the harness lists 32: it over-reports (`~/.agents/skills` is read by Codex and Antigravity and not by Claude, and the cache of plugins that are off or from another marketplace is on disk) and it under-reports (skills synced from claude.ai and bundled ones are in no folder).
Every change in where a harness looks turns into a false "not found" or a "cannot tell", and the person cannot pick from what exists, so they type a name and wait for a verdict.
Asking the harness works without a conversation: Claude Code answers its initialization with the commands it would offer, a never-yielding prompt makes no model call, `CLAUDE_CONFIG_DIR` picks the account, and a headless Codex `app-server` answers `skills/list` for a folder; both take about half a second and see a skill written to disk a moment before.
Starting Claude Code to list runs the account's `SessionStart` hooks unless `disableAllHooks` is set in the options, and, from the folder of a repo, starts the servers of that repo's `.mcp.json` unless `--strict-mcp-config` is passed; with both the list is the same.
A headless Codex `app-server` that only lists starts no MCP server of the account, since no thread is opened, and runs none of its hooks either: they run at the first turn ([the spike](../../research/skill-listing-hooks-and-antigravity.md)).
Antigravity answers `agy -p "/skills" --output-format json` in about two seconds with no model call.

## Decision

We ask the harness for the list of skills a role's account can run, and the Skills group of a role offers that list to pick from, with a typed name still allowed.
The list is of the global skills: it is asked from the Carrier folder and never from a repo, so a skill that exists only inside a repo is not on it, and the check before a stage does not look in the repo either.
For Claude Code we start a session without a turn, with hooks off and no MCP servers, and keep the skills and leave out its built-in commands; for Codex we ask its app-server for the folder's skills and drop the ones that are off; for Antigravity we ask `agy` for its `/skills` and keep the ones the model can invoke.
When a harness does not answer in time (Antigravity too when it is not logged in), the list is read from folders and is approximate.
The engine's check before a stage reads the same list: a name the list holds is found, and one it does not hold is missing only when the list is not approximate, as the rule of [ADR 0045](0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md) already says for cannot tell.
The answer is kept for a short time per account and folder, asked again when Roles opens and after a skill is created.
An engine that does not announce the request leaves the text field of today.
The Solve default is listed under its full name, and picking it clears the entry; any other pick is written with the name exactly as the harness lists it.

## Alternatives considered

Keep the folder scan and only fix the places it looks: it is the fragility itself, and each harness release can break it again.
Take the union of the harness and the folders: it brings back the skills that are on disk and the harness does not find, so the picker would offer what the agent cannot run.
Let the picker use the harness while the engine's check keeps the scan: the screen and the epic would disagree, a green dot with a stopped epic or an orange one with a running epic.
Ask the harness with no fallback: a machine with no usable CLI, or a Claude session that does not start, would leave the group with nothing.
Offer the skills of the repos as well, or let the check keep looking in the repo: skills are set on the Roles page, which is global, and a repo cannot set them, so one that exists only in a repo would fail in every other, and listing from a repo's folder starts its MCP servers.

## Consequences

The picker and the epic agree, and a skill the harness lists is a skill the agent can invoke.
Listing starts a process for each account about every minute at most, and an account whose harness takes long shows an approximate list for a moment.
A person who named a skill that lives only inside one repo, which the guide never promised, now has an epic that stops with `skill_missing`; the guide says so.
Antigravity's list is the account's of the logged-in user, since `agy` has no account folder, and it needs the login: without it the list falls back to folders and its dot cannot say a skill is missing.
A skill named in the file by a bare name is found when the list holds it with the prefix of a plugin, which is how `has` already treats a name with no plugin.

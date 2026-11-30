# 0060 - A person names a stage's skill through the role, and init and the app write the role's own skills

- Status: proposed
- Date: 2026-11-29

## Context

[ADR 0045](0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md) lets `engine.json` name the skill of each stage at four levels, and the order from the strongest is the repo's role, the global role, the repo's `skills` and the global `skills`, then Solve's defaults.
Only the file can write them: `carrier init` never asks, the app shows them read only, and nothing says what a skill of a stage has to leave for the engine.
Carrier is meant to run as Solve by default and as the person's own where the person wants it, so the person has to be able to name a skill without editing JSON, and to know what to write.
The screens of Roles and the blocks of `init` are per role, and a person who types a skill there means that this role runs it.

## Decision

`init`, `carrier config` and the app write the role's own `skills`: `agents.author.skills` (`ship`, `fix`), `agents.reviewer.skills` and each extra reviewer's own entry (`review` with `publish`), and `agents.leadReviewer.skills.lead`.
The top-level `skills` and a repo's `skills` stay for the file; no screen writes them in this version, and a repo's override is not set from the app yet.
The app shows the skill the role resolves, read from the same file and says when it comes from a level the screen does not write.

What the person types is one name: a single leading `/` or `$` is dropped, because the harness spells the invocation, and the config stays as strict as it is.
An empty value clears the key, and so does a name equal to the skill the role would take without its own entry (Solve's default, or what the global `skills` of the file names), so a default stays a default and never stops an epic because it was typed.
Any other name is kept as typed, a namespaced one such as `solve:code-review` included, and counts as named, so it stops an epic when it is absent; Solve's own name is kept when the role would take another, because the person asked for it.

In this version a skill the person names has to be installed globally for the account of the role that runs it, as Solve's is, and the guide, `init` and the app say so; the app's check of it is one answer for the role.
The defaults stay Solve's bare names.
A guide, `docs/writing-a-skill.md`, says what each stage does, what it receives and what its skill has to leave for the engine, and `init` and the app point to it.

## Alternatives considered

Writing the global `skills` block lost: the screens are per role, a lead or an extra reviewer has no entry there to show, and the role's own `skills` is where the rest of a role lives.
Writing the repo's `skills` from the app lost for now: the person scoped this to the global setting, and a repo's override has to go in the repo's role to beat the global role's own.
A picker of the skills a harness finds lost: the check answers whether a name exists and does not list, and a person with a skill of their own knows its name.
Keeping a typed name that equals what the role would take anyway lost, because it would turn a default into a named skill that stops epics when it is absent.
Clearing a name only when it equals Solve's default lost, because wherever the file's global `skills` names another skill, on the author, an extra reviewer or the lead, clearing would give that one where the person typed Solve's.
Making the defaults namespaced lost: Codex finds skills by folder, and a bare name is the one every harness reads.

## Consequences

A role's own skill beats a repo's `skills` the person wrote by hand, so someone with both sees the role's win; the app says where the value comes from.
A skill that lives only inside a repo works for the engine, which looks in the clone, but is not what the app's check answers about.
A repo's override stays a file edit until a later version adds it, and it then has to be written in the repo's role to win.
A namespaced name depends on the harness, and the check has to read it as it already does for `plugin:skill`.
The three places that explain a stage (the guide, `init` and the app) are three short texts that have to agree, and the guide is the one that is right.

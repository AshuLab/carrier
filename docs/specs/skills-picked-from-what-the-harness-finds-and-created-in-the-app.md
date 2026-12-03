# Skills picked from what the harness finds and created in the app

Status: spec

## Problem

The Skills group of a role (Settings, Roles) asks the person to type a skill's name, and then tells them under each name whether the account's harness finds it.
That answer is a guess: `src/harnesses/skills.ts` looks in folders for each harness, and the guess is wrong both ways.
On one machine it found 107 skills for Claude Code where the harness lists 32, because `~/.agents/skills` and the cache of plugins that are off are on disk and Claude does not read them, and it missed five that are synced from claude.ai or bundled and are in no folder.
So the check is fragile, the person cannot see what exists to pick from, and a name that is spelled wrong is learned only from a line under the field or from a stopped epic.
Around it the group says too much: a paragraph of footer, a sentence under every skill that is always visible even when all is well, and a pointer to a guide that opens on GitHub and does not know which stage the person is on.
A person who wants a skill of their own, Diego first and anyone who installs Carrier after, has to read that guide, make a folder in the exact place their harness reads for the account of the role, and only then come back to the app.
The false answer and the bare field are visible today, and the spec that made the field editable ([skills the person names from init and the app](skills-the-person-names-from-init-and-the-app.md)) left the picking and the writing of skills to a later epic on purpose.

## Solution

The list comes from the harness and everything else hangs from it ([ADR 0065](../adr/orchestration/0065-the-skills-a-person-can-pick-come-from-the-harness-itself-and-the-check-before-a-stage-reads-the-same-list.md)); a skill made in the app goes where every harness reads it ([ADR 0066](../adr/orchestration/0066-a-skill-created-in-the-app-lives-in-the-skill-home-the-engine-links-it-into-each-harness-and-the-name-is-checked-before-anything-is-written.md)).
Skills are global: Roles is global and a repo cannot set a stage's skill, so a skill that exists only inside a repo is not offered and no longer counts for the check before a stage.

### The engine lists the skills of an account

A new `list` beside `has` in `src/harnesses/skills.ts` returns, for a harness and an account's `configDir`, the skills it can run: a name, a description, where it comes from, and whether it is on, plus whether the list is approximate.
It is asked from the Carrier folder and never from a repo.
For Claude Code it starts the SDK query with a prompt that never yields (no turn, no model call), `CLAUDE_CONFIG_DIR` set to the account, `settings.disableAllHooks` and `--strict-mcp-config`, reads `initializationResult().commands`, drops the built-in ones (`builtin`), and takes the origin from `descriptionEnding` (`(user)` is the person's own, `(claude.ai sync)` is claude.ai's, a name with `plugin:` is a plugin's, Solve's among them).
For Codex it starts `codex app-server` with `CODEX_HOME` set, sends `initialize` and `skills/list` for the Carrier folder, and keeps the skills, marking the ones with `enabled: false` as off.
For Antigravity it runs `agy -p "/skills" --output-format json` from the Carrier folder and reads `command.data.skills`: `model_invocable: false` is off, and the origin comes from `plugin`, `builtin` and `path` ([the spike](../research/skill-listing-hooks-and-antigravity.md)).
For a harness that does not answer in 20 seconds (Antigravity when it is not logged in) or whose answer cannot be read, it reads folders (the places `has` reads today, minus the repo's) and the list is approximate.
The answer is kept for 60 seconds per harness, account and folder, and a request can ask for a fresh one.
`has` no longer takes a folder and is the list: a name the list holds is present, matching a bare name to a `plugin:name` as it does today; a name it does not hold is absent when the list is not approximate and cannot tell when it is.
The check before a stage (`missingSkill`) and the doctor call `has`, so the screen and the epic read the same answer; they stop looking in the repo.

### One request to read the list, announced in the hello

A request of the control socket, announced as a capability in the engine's hello, takes a role (an extra reviewer by its key) and returns the list of the account that role runs on.
It is registered with the others, so `carrier config` runs it with no more code.
The goldens that `UPDATE_FIXTURES=1 pnpm test` writes carry its reply and the new capability, and the app reads them as fixtures.

### The Skills group picks

With the capability the field of each stage becomes a picker; without it the text field of today stays.
The picker lists the skills grouped by where they come from (Solve's, the person's own, plugins, claude.ai) with each one's description and the ones that are off greyed and not choosable.
It has a filter, "none" on a publish stage, a way back to Solve's default, and "Use «name»" for a name typed that is not on the list, which is written as the rule of today writes a typed name.
A skill is shown and written by the full name the harness lists; the one that is Solve's default for the stage clears the entry instead, so a default stays a default and never stops an epic.
The line under each skill goes.
A dot says found, cannot tell or checking, from the list; a dot on an approximate list is never orange and the menu says the list is approximate.
Only when a name that was typed is missing from a list that is not approximate, a sentence sits above the group with a button to create it.
Under the rows a line says whose list it is (the harness and the account), how many skills, and when, with a button to ask again.
The footer is one line: a change applies to the epics that start from now on.
The page asks for the list when Roles opens and after a skill is created.

### The guide inside the group

A row next to each stage's title opens the sheet of the next section at its first step, so what a stage gives the agent and what it expects is where the person is.
"Writing a skill" in the group becomes a button for a new skill, with the guide on GitHub as a secondary link.
The text of the sheet comes from `docs/writing-a-skill.md`, and where they differ the guide is right; the guide's lines about a skill that lives inside a repo, and the places each harness reads, are updated to say what the app does.

### A sheet of three steps creates a skill

The first step shows three boxes for the stage: what Carrier gives the agent, what the person writes, and what Carrier expects back, and lets the person start from a template, from nothing, or leave to pick a skill they already have.
The second asks for a name, validated as it is typed, a line of description and the instructions, and marks which of the things Carrier expects the text mentions; the marks are hints and never block, and the file itself is folded away.
The third shows the folders that will be written and linked, and says that an account added later has no link, and only then does Create and use write.
The templates are in English, one for each of ship, fix, review and post, from the starting skills of the guide, which keep what the engine needs and leave a [bracketed] placeholder for what is the person's own.
The engine writes it with a request announced in the hello.
The request validates the name (below), refuses when the skill home or any folder a link would go in already has that name and says which, writes `~/.agents/skills/<name>/SKILL.md` in a temporary folder that is renamed into place, and makes a link to the skill's folder in `<configDir>/skills` of every Claude Code account Carrier knows (the `configDir` of each account of `providers.json`, and `~/.claude`) and in `~/.gemini/skills` when a role uses Antigravity.
Codex needs no link.
Each link is reported on its own and one that fails does not undo the skill.
The app then asks for a fresh list of the role's account and chooses the skill for the stage only when the list has it; otherwise the sheet says which link failed and offers to try again.
When it is chosen the sheet says the skill is ready, that it applies to the epics that start from now on, and to try it in a chat with `/name` (`$name` on Codex).
A name for a created skill is checked at the engine, the boundary, and is checked the same way in the sheet only to help the person type:

```ts
const created = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/;
```

It takes one to 64 characters, a letter or digit first, then letters, digits, `_`, `.` or `-`; it refuses an empty name, a leading `.` (so `.` and `..` never reach a path), `/`, `:` (the separator of a plugin) and a leading `/` or `$`.
A name typed into the picker still follows the config's own rule, which allows `:`.

## Scope

1. As the person, I open a role's Skills group and see a picker of the skills that role's account can run, with their descriptions and where each comes from, and the ones that are off cannot be chosen.
2. As the person, I filter the picker as I type and I can type a name that is not on it.
3. As the person, I choose a skill and the file holds its full name, and I choose the one that is Solve's default and the entry is cleared.
4. As the person, I see a dot instead of a sentence under each skill, and a sentence above the group only when a name I typed is not on the list of the account.
5. As the person, when the harness cannot be asked or does not answer I see the list marked as approximate and nothing on it says a skill is missing.
6. As the person, I read what a stage gives the agent and expects back without leaving the app.
7. As the person, I create a skill for a stage in three steps, and a name that is not valid, or already exists in any folder it would go in, is refused before anything is written, saying which.
8. As the person, I create a skill and it is on the list of the Claude Code, Codex and Antigravity accounts it should be on, and is chosen for the stage only after the list of the role's account shows it.
9. As the person, I create a skill whose link fails in one folder and the sheet says which, and offers to try again, with the skill kept and not chosen.
10. As the person with an older engine, I keep the text field.
11. As the person, an epic that is about to run a stage reads the same list the picker shows, so a skill the picker shows found does not stop the epic, and a named skill that is not on a list that is not approximate stops it with `skill_missing`.

## Decisions

Why the harness is asked and why the check shares the list is [ADR 0065](../adr/orchestration/0065-the-skills-a-person-can-pick-come-from-the-harness-itself-and-the-check-before-a-stage-reads-the-same-list.md), and where a created skill lives and how the name is checked is [ADR 0066](../adr/orchestration/0066-a-skill-created-in-the-app-lives-in-the-skill-home-the-engine-links-it-into-each-harness-and-the-name-is-checked-before-anything-is-written.md); neither is restated here.

- The engine, not the app, lists and writes, and every rule above lives in TypeScript beside `skills.ts`.
- The folder a list is asked from is the Carrier folder; the repo's folder is never passed.
- The sheet's check of the name only helps typing: it must not be built with `$` in a regular expression on the Swift side, which also matches before a final newline; the engine's is the check that counts, and a name that fails at the engine is shown with the engine's words.
- The Solve default is told apart by comparing the listed name with the stage's default name as `has` does, with or without a plugin prefix; when two plugins list the same bare name the one with the prefix `solve:` is Solve's.
- A person who named a skill that lives only inside one repo stops with `skill_missing` after this change, and the CHANGELOG and the guide say so.
- Failover accounts are not checked (out of scope); the third step says a skill is global and that an account added later needs a link.

Testing seams, by story:

1. Stories 1 to 3: the pure model of the picker in `CarrierCore` (grouping, filtering, off ones, what is written for a pick, and the default that clears), tested beside `RoleSkillsTests` and `RoleSkillsEditTests`; the views have no test and are looked at with the `macos-ui-change` procedure against fixtures that carry a long list, a short one, an off skill, a long name, an approximate list and no list.
2. Story 4 and 5: the answer model that `SkillAnswersTests` covers, rebuilt on the list (found, cannot tell, checking, approximate never missing); the view is looked at.
3. Story 6: no tests for the copy; a test that every stage has its three boxes and that the sheet's stages are the stages `skillStages` returns.
4. Stories 7 to 9: the engine's request through the seam of `role-edit.test.ts` and `config-requests.test.ts`, with a temporary home and a fake `configDir` for each account: valid and invalid names (empty, 65 characters, `.`, `..`, `/`, `a/b`, `:`, a leading `$`, a trailing newline), a name taken in the skill home and in a folder a link goes in, a link that cannot be made (a read-only folder) keeping the skill and reporting it, the rename that is never half done, and the list after the write.
5. Story 8 and the lists: `Skills.list` through the `SkillsDeps` seam of `src/harnesses/skills.test.ts` with the answers of a harness given by the test (an origin for each kind, a built-in dropped, an off skill, a harness that does not answer, a reply that cannot be read, Antigravity), plus an integration test that asks the real Claude Code and Codex, run like `claude.integration.test.ts`.
6. Story 10: `capabilities-contract.test.ts` and the golden of the hello; the app test that decodes the fixture with and without the capability.
7. Story 11: `has` and `missingSkill` over the list in `skills.test.ts` and `engine.test.ts`, and the doctor's checks in `doctor.test.ts`.

## Out of scope

- Failover accounts. The dot is about the role's own account; skills are assumed global, so the account a role fails over to has them. A check of those accounts is a later issue.
- Skills of a repo, and any way to set a stage's skill from a repo.
- Editing, renaming or deleting a skill from the app, and duplicating an existing one as a starting point.
- Linking a skill into a Claude Code account added after it was created.
- Templates in another language than English, and any check that a skill does what its stage needs beyond the engine's own verification of the result.
- Changing Solve's defaults or the stages.

## Open questions

- Answered, in [the spike](../research/skill-listing-hooks-and-antigravity.md): Antigravity lists its skills with `agy -p "/skills"`, manifests and filters included, so its dot can say missing when it is logged in; Codex's hooks do not run while only listing.

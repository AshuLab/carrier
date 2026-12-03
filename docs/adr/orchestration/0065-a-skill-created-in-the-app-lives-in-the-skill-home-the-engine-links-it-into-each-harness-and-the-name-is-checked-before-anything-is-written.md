# 0065 - A skill created in the app lives in the skill home, the engine links it into each harness, and the name is checked before anything is written

- Status: proposed
- Date: 2026-12-03

## Context

A person who wants their own skill for a stage has to read [the guide](../../writing-a-skill.md), make a folder in the exact place their harness reads for the account of the role, and write a file Carrier then cannot check except by its name.
Skills have to be global, since a role can fail over to another account and the engine looks for the skill in the account of the role that runs it.
Claude Code reads only `<account>/skills` and has no folder shared by its accounts; Codex reads the folder of its account and also `~/.agents/skills`, shared by all its accounts; Antigravity reads `~/.gemini/skills`.
Claude Code follows a link to a skill folder and lists the skill as the person's own, and a link that points nowhere reads as absent without an error.
The engine already writes the settings of a role ([ADR 0060](0060-a-person-names-a-stages-skill-through-the-role-and-init-and-the-app-write-the-roles-own-skills.md)) and registers its requests so `carrier config` runs them with no more code.

## Decision

The Skills group of a role can create a skill with a sheet of three steps (how a skill fits the stage, writing it, and a summary).
The engine writes it, with a request announced in its hello, and the app only draws the form.
The skill is written to the skill home, `~/.agents/skills/<name>/SKILL.md`, in a temporary folder that is renamed into place, and a link to it is made in the skills folder of every Claude Code account Carrier knows (the `configDir` of each account of `providers.json` and `~/.claude`) and in `~/.gemini/skills` when a role uses Antigravity.
Codex needs no link, since it reads the skill home.
The name is checked at the boundary before anything is written: a letter or a digit first, then letters, digits, `_`, `.` or `-`, at most 64 characters, with no `/`, no `..` and no `:` (a colon is the separator of a plugin, so a skill of the person's does not take one, though a typed name still may).
The request refuses when the skill home or any folder a link would go in already has that name, and says which; it never overwrites.
A failure in a link does not undo the skill: each link is reported on its own, and the screen says the skill was created only after listing the account of the role again and finding it, else it says which link failed and offers to try again without choosing the skill.
The sheet shows the folders a skill will be written and linked to before it creates anything, and tells the person to try the skill in a chat with `/name` (`$name` on Codex) before an epic does.

## Alternatives considered

Write only in the account of the role: it is not global, and the next account the role fails over to would not have the skill.
Copy the skill into each folder: the copies drift as soon as the person edits one.
Let the app write the files: the paths, the accounts and the check would be in Swift, with no `carrier config` and no tests beside `skills.ts`.
Overwrite a folder of the same name: it can destroy a skill the person wrote by hand.
Roll back everything when one link fails: a created skill that works for Codex and one account would be thrown away because another account's folder is unreadable.

## Consequences

One skill is edited in one place, and every harness account that links it sees the change.
Deleting a skill is still the person's, and leaves dangling links that the harness lists as nothing and the folder scan reads as absent.
Another Claude Code account added after the skill was created has no link until the person makes one.
The app writes into folders of the person's home, so the sheet shows each path first and nothing is written until the person confirms.
The skill's text is the person's: Carrier's hints about what the engine expects only guide, and the engine verifies the real result.

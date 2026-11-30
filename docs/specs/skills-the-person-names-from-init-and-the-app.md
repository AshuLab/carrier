# Skills the person names from init and the app

Status: spec

## Problem

Carrier is meant to run as Solve by default and as the person's own wherever they want it: every part of the process that invokes a skill can be replaced by a skill of theirs.
The engine already does this ([ADR 0045](../adr/orchestration/0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md)), but only through `engine.json`, which a person who installed Carrier with brew has no reason to open.
`carrier init` never mentions skills, so a person does not learn they can choose.
The Roles screen of the app shows each stage's skill read only, from names written into the app, so a person who did name another skill in the file is shown Solve's: the screen says something false.
And nothing says what a skill of a stage has to leave for the engine, so even someone who wants to write one does not know what it must do; that contract is only in the ADR.

It hurts whoever wants Carrier their way, Diego first and anyone who installs it after.
Two earlier specs already left it out on purpose ("a later epic makes skills editable": [roles and identities in Settings](roles-and-identities-in-settings.md), [extra reviewers with a name](extra-reviewers-with-a-name-edited-through-the-engine.md)), and the false value on the screen is visible today.

## Solution

The setting is global and per role, and the stages are the ones that already exist: the author `ship` and `fix`, the reviewer and each extra reviewer `review` with `publish` (which may be none), and the lead `lead`.
No stage is added.
A repo's override stays a file edit for now.
What is written is the role's own `skills` ([ADR 0060](../adr/orchestration/0060-a-person-names-a-stages-skill-through-the-role-and-init-and-the-app-write-the-roles-own-skills.md)).

### The engine writes a role's skills

One new write request of `engine.json`, shaped like `editPersona`: it takes a role (an extra reviewer by its key) and, for each stage that role runs, a name, `none` for no publish skill, or nothing to clear.
It sits with the other role edits (`src/config/role-edit.ts`), is dispatched by `control/config.ts`, is listed in the engine's hello as a capability so an older engine keeps working, and `carrier config` runs it with no more code, because it registers the engine's requests.
A request that would not load, a stage the role does not run, a role that is not in the file or a name the config refuses comes back naming the stage and the rule, with the file as it was.

What the person types becomes one name before anything else: it is trimmed, and a single leading `/` or `$` is dropped when something follows it, because the harness spells the invocation.
An empty value clears the stage.
A name equal to what the role would take without its own entry clears it too: Solve's default, or what the file's global `skills` names.
An extra reviewer takes the global `skills.review` and the lead the global `skills.lead` then `skills.review`, never another role's own skills (so not the Reviewer's), and the answer is the one `resolveSkills` and `resolveReviewSkills` give, so the rule is not written twice.
Any other name is kept as typed, `solve:code-review` included, and counts as named, so it stops an epic when it is absent.
The fallback is found with `resolveSkills` and `resolveReviewSkills` over the file's `skills` merged onto Solve's, so the rule lives in one place.
An empty role entry is left out of the file, as `editPersona` leaves out an empty persona.

### The doctor says which skill it checked, for which role

The doctor's check of a skill already says whether a role's harness finds it, but only in a sentence.
It also carries the repo (the checks already do), the role and the skill name, so the app can show the answer for each named skill without reading the sentence.
In this version a skill the person names has to be installed globally, for the account the role runs on, as Solve's is, so the answer the app shows is one for the role: found, not found, or cannot tell.
The doctor checks each watched repo, so the app takes the worst answer of the repos (not found in any repo reads as not found, and cannot tell if none is not found and any cannot tell), and says it is about the global install.
The app already runs `carrier doctor` and reads its checks, so no request is added for this.

### `carrier init` offers the skills

After the role blocks `init` says that Carrier runs Solve's skills (`ship`, `code-review` with `code-post`, `code-resolve`), explains each stage in two lines (what it does and what its skill has to leave for the engine), says that a skill of the person's has to be installed globally, points to the guide, and asks one question: use them for every role?
Enter says yes and nothing is asked or written.
A no asks, for each stage of each role, its skill with the name it has now ready to accept, so a person with one skill of their own changes one.
The question is for the author, the reviewer, the lead when there is one and each extra reviewer, which asks its own `review` and `publish` and takes "same as the Reviewer" as the default.
When the file already names skills the question starts on no, with those names as the answers, so an edit does not lose them; `--start-over` drops them, as its hint says.
Flags answer ahead of time as the persona's do (`--author-ship-skill`, `--author-fix-skill`, `--reviewer-review-skill`, `--reviewer-publish-skill` with `none`, the lead's, and each extra reviewer's as `"<name>=<value>"`), a flag that cannot work is refused before the Carrier folder is touched, and `--yes` takes Solve's.
The names go through the same normalisation as the request, so the file and the app agree.

### The Roles screens edit them

The Skills group of the Author, the Reviewer, the Lead reviewer and each extra reviewer becomes a field per stage, in free text.
Empty means what the role takes without its own, written as such; `none` on a publish skill means the review skill publishes by itself.
Beside each field the screen says where the value comes from (Solve's default, the file's global `skills`, or this role's own) and shows the explanation of the stage with a link to the guide.
A named skill shows whether it is found, not found or cannot be told, from the doctor's checks, with the reminder that it has to be installed globally.
An extra reviewer's screen edits its own `review` and `publish` and says where the value comes from while it names none (the file's global `skills.review`, or Solve's), which is what the engine runs: it does not take the Reviewer's own skills, so the screen no longer says Same as Reviewer for them; the lead's takes the global `skills.lead`, then `skills.review`, until it names its own, and is editable while the lead is in the file.
The app resolves the skill of a role from the file it already reads (`rolesPage`): the role's own, then the file's `skills`, then Solve's, with Solve's names read from the contract fixture the way `RolesReadinessTests` reads them today, so a configured skill is no longer shown as Solve's.
It edits only when the engine announces the request, and shows the skills read only on an engine that does not.
A change reaches the epics that start from then on, as every setting does since the engine reloads on request; an epic that is running keeps the skills it was saved with, and the group says so.

### The guide

`docs/writing-a-skill.md` is the one place that says each stage: what it does, that in this version the skill has to be installed globally for the account of each role that runs it, how to do it for Claude Code, Codex and Antigravity, what the prompt tells the agent, what the skill has to leave for the engine (the linked worktree and the open pull request that closes the epic for ship, blockers and observations with stable ids for a review, an answer to each finding with the threads left open for a fix), what `publish` and the lead's skills add, and a minimal skill that meets it.
It says how to name a skill from a plugin (`plugin:skill`) and that a skill the person names and the harness cannot find stops the epic with `skill_missing`.
`init` and the app carry a short version and the link; when they differ the guide is right.
`configuration.md` and `preparing-a-repo.md` point to it, and the glossary has the term Skill contract.

## Scope

1. As the person, I set a role's skill for a stage with `carrier config`, and a name the config refuses is refused naming the stage and the rule, with the file unchanged.
2. As the person, I can type `/solve:code-review` or `$my-review` and the file holds `solve:code-review` or `my-review`.
3. As the person, an empty value, or a name equal to what the role would take anyway, puts the stage back to that, so a default never stops an epic because I typed it.
4. As the person, I give an extra reviewer a name equal to Solve's when the file's global `skills.review` names another, and it keeps Solve's.
5. As the person, I run `carrier init`, accept Solve's skills with Enter, and no skill is written.
6. As the person, I run `carrier init`, say no, and name the skills I want for each role, after reading in two lines what each stage does and what its skill must leave.
7. As the person, I edit my config with `init` and the skills I named are the answers I start from; with `--start-over` they go.
8. As the person, I set the skills with flags, `none` for no publish skill, and a wrong one is refused before anything is written.
9. As the person, I open a role in Settings and see the skill each stage really runs, and whether it is Solve's, the file's global one or the role's own.
10. As the person, I type another skill into a stage of the Author, the Reviewer, the Lead or an extra reviewer, and leave the field empty to go back.
11. As the person, I see whether a skill I named is installed for the role's account (found, not found or cannot be told), and that it has to be installed globally.
12. As the person, I read in the app what a stage does and what its skill has to leave, and open the guide.
13. As the person, I read the guide and know what to write, how to install it globally, or how to prepare a skill, for each stage.
14. As the person with an older engine, the Skills group still shows what it ran, read only.

## Decisions

The write goes to the role's own `skills`, and `init`, `carrier config` and the app share one normalisation ([ADR 0060](../adr/orchestration/0060-a-person-names-a-stages-skill-through-the-role-and-init-and-the-app-write-the-roles-own-skills.md)); the skills themselves are [ADR 0045](../adr/orchestration/0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md)'s.

The normalisation of what is typed, run against the inputs the request takes: `'/solve:code-review'` gives `solve:code-review`, `' $x '` gives `x`, `'//x'` gives `/x` and the config refuses it, `'/'` stays `/` and the config refuses it, `'/ x'` gives ` x` and the config refuses it, and `''` or blanks clear.

```ts
// one leading / or $ goes only when something follows; the rest is the config's rule (skillName), so a path or a blank is refused there
const typed = (raw: string) => raw.trim().replace(/^[/$](?=.)/, '');
```

Where the screens put the skill:

| Role | Written at |
| --- | --- |
| author | `agents.author.skills.ship`, `.fix` |
| reviewer | `agents.reviewer.skills.review.review`, `.publish` |
| extra reviewer | `agents.extraReviewers.<key>.skills.review.review`, `.publish` |
| lead | `agents.leadReviewer.skills.lead.review`, `.publish` |

The app resolves from the file it already reads, not from a new engine answer, because everything else on the screen does and the resolution without a repo is three lines; the doctor's checks are the one new thing it reads from the engine.
The doctor's skill checks gain `role` and `skill` beside `repo`; the doctor contract fixture is rewritten and the app's decoder reads them, so the app never reads a sentence to know what a check was about.
The three texts that explain a stage (the guide, `init`, the app) are not shared by code: the guide wins, and the guide is what the other two link to.

Testing seams, by story:

- 1, 2, 3, 4: `src/config/role-edit.test.ts`, the function that writes the file over a temp `engine.json`: what is written for each role, the normalisation inputs above, the clear cases, the extra reviewer and lead cases, the refusals with the file unchanged and an empty entry left out. The request's schema and its place in the hello are `src/control/config-requests.test.ts` and `capabilities-contract.test.ts`, and the `carrier config` path is `src/terminal/cli/commands/config.test.ts`.
- 5, 6, 7, 8: `src/terminal/wizard/wizard.test.ts` through `runInit` over the fake UI and a fake `engine.json`, as its tests do for the persona: Enter writes nothing, a no asks each stage, an edit starts from the file's skills, `--start-over` drops them, `--yes` takes Solve's; and `validate-flags.test.ts` and `init-flags.test.ts` for the flags and their refusals.
- 11 (engine side): `src/doctor/doctor-contract.test.ts`, whose fixture the app's tests read: the skill checks carry `repo`, `role` and `skill`.
- 9, 11 (app side): `RolesPageTests` for the resolved skill and where it comes from, `DoctorChecksTests` for the decoded fields and the worst answer of the repos collapsed into one per role and skill, `RoleEditsTests` for what each field sends and `RolesReadinessTests` for Solve's names from the contract fixture.
- 10, 12, 14: the screens have no automated test, as the page does not today; they are built with the `macos-ui-change` procedure over fixtures and its smoke check, and the older engine is a fixture without the capability.
- 13: no tests; the guide is read.

## Out of scope

A skill that lives only inside a repo: in this version it is installed globally, as Solve's is, and the guide, `init` and the app say so (the engine still finds one inside the clone, but the app's answer is about the global install).
A repo's skills, in the app or in `init`: they stay in the file, and a repo's override has to be written in the repo's role to beat the global role's own.
A picker or a search of the skills installed on the machine.
Installing a skill for the person.
Changing the prompt around a skill, or the contract.
The skills of the extra reviewers a repo lists for itself, which still take the Reviewer's.
New stages of the process, and namespacing Solve's defaults: Codex finds skills by folder and a bare name is the one every harness reads.

## Open questions

Whether Codex runs a namespaced name such as `$solve:code-review`: the research found plugin skills namespaced in its catalog, but no run proved the invocation the prompts send.
A real run on Codex settles it before the guide and the app promise namespaced names for that harness; until then they say it for Claude Code, where `/<plugin>:<skill>` is how a plugin's skill is invoked.

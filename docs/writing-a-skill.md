# Writing a skill for a stage

Carrier runs a skill at each stage of an epic.
By default they are [Solve's](https://github.com/AshuLab/skills), and any of them can be replaced by a skill of yours.
This guide says what each stage does, what Carrier tells the agent, what your skill has to leave for the engine, and how to install it.
The reasons behind it are in [ADR 0045](adr/orchestration/0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md).

## How a skill fits in

A skill is a name, and Carrier does not read what happens inside it.
The engine reads the JSON result the agent writes at the end of its run, and checks the pull request against GitHub.
That is what lets you do the work any way you like, and it is also what your skill has to give back.

Carrier keeps the rest of the prompt for every skill: who the agent is, its rules, the summaries of earlier turns and the result contract (where to write the JSON and which shapes it can have).
Your skill does not write that JSON: the agent does, from what the skill left.
What the skill has to leave is the work and the facts the agent needs to fill in the result, so a skill that does its job and says plainly what it found or did meets the contract.

A skill that does not meet it fails in a way the engine already knows.
A missing or invalid result is retried, and a wrong pull request or no worktree stops the epic with its kind ([troubleshooting](troubleshooting.md)).

## The stages

Six stages run a skill, and each one is a skill name in `skills`:

| Stage | Who runs it | Key in `skills` | Solve's default |
| --- | --- | --- | --- |
| Triage, for an issue labelled for it | the author | `triage` | `triage` |
| Refine, when triage says so | the author | `refine.sharpen`, `refine.spec`, `refine.tickets` | `sharpen`, `to-spec`, `to-tickets` |
| Ship | the author | `ship` | `ship` |
| Review | the reviewer and each extra reviewer | `review.review`, with `review.publish` | `code-review`, with `code-post` |
| Lead's review | the lead reviewer, when there is one | `lead.review`, with `lead.publish` | the review skills |
| Fix | the author | `fix` | `code-resolve` |

### Triage

It decides whether agents can prepare an issue a person labelled `carrier:triage`, before anyone builds it.
Carrier gives it the number of the issue and a worktree at the default branch.
It leaves its decision as a label on that issue, which is all Carrier reads to go on ([Triage](configuration.md#triage)): `ready` when the issue is an epic ready to ship, `triageHuman` when a person has to decide (with a comment that says what), or `triageFull` when it has to be refined first.
The issue itself becomes the epic, so it opens no other issue, writes no code and opens no pull request.
Its result has no `pr` and no `verification`.

### Refine

It takes an issue that triage left as `triageFull` to an epic with its tickets.
Its three skills are invoked in order in one run and one worktree, so each may leave files for the next, and the last one leaves everything on the remote and puts `ready` on the issue.
Carrier goes on to ship only with that label; the rest is as in triage.

### Ship

**What it does.**
The author drains the epic: builds its slices and leaves one final integration pull request open for a person to test.

**What the prompt tells the agent.**
To invoke your skill for the epic's number, and that the epic must live in its own git worktree.
With a skill that is not Solve's `ship`, the prompt also says that the body of the final pull request must close the epic (`Closes #N`).
Also never to merge the final pull request, and not to end the turn while a subagent or a background task of its own is still running, because the run ends with the turn and stops them.
The sentences about Solve's `solve.md` and the design artifacts on the remote are said only while the skill is Solve's `ship`.

**What the skill has to leave for the engine.**
- An open final pull request whose body closes the epic (`Closes #N`).
  Without that the epic stops with `pr_invalid`.
- The epic's work in its own linked git worktree, with the pull request's branch checked out.
  The engine finds that worktree with `git worktree list` in its clone of the repo after ship, and every fix runs in it; with none the epic stops with `workspace`.
  The worktree can be anywhere.
- A pull request the agent can report with its real number and head commit (`gh pr view --json headRefOid`), and CI that is not failing.
  The engine compares the head the agent reports with GitHub's.

### Review

**What it does.**
The reviewer, and each extra reviewer, judges the final pull request with an identity different from the author's, against the epic's spec and tickets.
With several reviewers they run in parallel and the round counts the verdicts that came.

**What the prompt tells the agent.**
To confirm the pull request head is the one it was given (and return `needs_human` if not), and to invoke your `review` skill against the spec and tickets, checking that earlier findings were fixed and nothing regressed.
When there is a `publish` skill, to publish the findings with it afterwards.
To give each blocker a short stable id, reusing an earlier id when the finding persists and never reusing one for a different finding, and to list in `resolved` the ids of earlier blockers that are now fixed.
Findings that do not stop approval are observations of a completed result, with a title, a link when there is one and a stable id by the same rule.
With several reviewers, to judge only the blockers it is given and leave alone threads it did not open.

**What the skill has to leave for the engine.**
- A conclusion the agent can put in the result: blockers (what stops approval), observations (what does not), or that it could not conclude.
  The agent returns `changes_requested` with the blockers, `completed` when the review is conclusive with no blockers and the repo's verifications confirmed on that same commit, and `needs_human` when it cannot verify.
- Each finding with a title, a link when there is one, and an id that stays the same while the finding does.
  The next round compares by id.

**`publish`.**
`publish` is a second skill that posts the findings on the pull request.
It can be `none` (`null` in the file) for a review skill that publishes by itself.
The prompt then does not ask for a second step.

### The lead's review

**What it does.**
The lead reviewer is the last reviewer: it runs once after the reviewers agree, and nobody reviews after it.

**What the prompt tells the agent.**
To confirm the pull request head is the one it was given (and return `needs_human` if not), and to say what the reviewers concluded, by reviewer.
To invoke your `lead` skill against the spec and tickets, taking that into account and checking that nothing regressed, and to publish the findings with the `publish` skill when there is one.
To give each blocker a short stable id, and to list observations (what does not stop approval) in a completed result, each with a title, a link when there is one and a short stable id.
The prompt is not the review's: it has no list of the previous round's blockers, no rule to reuse ids or list `resolved`, and no sentence about other reviewers.
It returns the same three outcomes as a review.
When it finds no blocker it gives the pull request its formal approval with its own identity (`gh pr review N --approve`) and says in `approval` of the result whether it submitted it.
Where it shares the author's account, GitHub does not let it approve, and the prompt tells it not to try.

**What the skill has to leave for the engine.**
The same as a review: blockers, observations or an inconclusive result, with stable ids.
The approval is made by the agent from the prompt, so the skill does not have to submit it, and the epic goes on when it is not submitted.
A lead that asks for changes starts an exchange with the author's fix.

A lead takes its own `lead` skills, then the `lead` of `skills`, then the `review` of `skills`, then Solve's.
It never takes another role's own skills ([configuration](configuration.md#skills)).

### Fix

**What it does.**
The author answers the findings of the last review on the final pull request and fixes what applies.
It runs in the epic's worktree, the one ship left.

**What the prompt tells the agent.**
To invoke your `fix` skill on the pull request, answering every finding of the last review (the blockers, or the observations when there were no blockers) and fixing what applies.
Never to merge the final pull request.
With blockers, the prompt says to leave the blockers open: the reviewer verifies them and the agent does not resolve them.
When the last review left only observations, it also says to reply on each thread with its decision, whether or not it changes the code, and to leave every thread open: only the reviewer says a thread is satisfied.
With several reviewers each finding says whose it is, and when two reviewers contradict each other the agent decides and says in its summary which one it did not follow and why.

**What the skill has to leave for the engine.**
- An answer to each finding on the pull request, with every thread left open.
- Its changes pushed to the pull request's branch, so the head the agent reports is the head GitHub has.
- A pull request still open and still closing the epic, and CI that is not failing.

## Naming your skill

The names live in the `skills` block of `engine.json` (`~/.carrier/engine.json`), and a role's own entry beats the global one:

```json
{
  "skills": {
    "ship": "my-ship",
    "review": { "review": "my-review", "publish": null },
    "fix": "my-fix",
    "lead": { "review": "my-lead-review" }
  },
  "agents": {
    "reviewer": { "profile": "reviewer-bot", "provider": "claude", "model": "<model>", "skills": { "review": { "review": "my-review" } } }
  }
}
```

- A skill is only a name: a letter or digit first, then letters, digits, `_`, `.`, `:` or `-`, at most 64 characters.
  Write it without the `/` or `$`: the harness spells the invocation.
- To use a skill from a plugin, write `plugin:skill` (for example `solve:code-review`).
  This is how Claude Code invokes a plugin's skill.
  Codex finds skills by folder, so on Codex use the bare name of the skill until a namespaced one is confirmed to run there.
- `publish` is a name, or `null` for a review skill that publishes by itself.
- Left out, a stage takes the level below it and finally Solve's default.
  The order and the stages each role can name are in [configuration](configuration.md#skills).

Run `carrier reload` to make a running Carrier read the file.
It applies to epics that start from then on; an epic that is running keeps the skills it started with.

A skill you named that the harness does not list for the role's account stops the epic in needs-human with the kind `skill_missing`, naming the skill and the role, before any agent run is spent.
Solve's defaults never stop an epic, except those of triage and refine, and neither does an answer of "cannot tell".
`carrier doctor` shows the same answer for each role before you queue an epic.
What to do when it stops is in [troubleshooting](troubleshooting.md).

## Installing it

In this version a skill of yours has to be installed globally, for the account of each role that runs it, as Solve's is.
Carrier asks the harness for the skills of the account from its own folder, never from a repo, so a skill that lives only inside one repo is not on the list and an epic that names it stops with `skill_missing`.

The account of a role is its `configDir` (or the harness's default folder when it has none), so a role on another account needs the skill in that account.
[Troubleshooting](troubleshooting.md#start-up-errors) says where Carrier reads each harness's list.
The usual ones:

- **Claude Code.**
  A folder `<account>/skills/<name>/SKILL.md`, where the account is `~/.claude` by default, or a plugin installed for that account, as Solve's is (`/plugin marketplace add <marketplace>` and `/plugin install <plugin>@<marketplace>`, shown for Solve in [preparing a repo](preparing-a-repo.md#the-repo-uses-solve)).
  A single file `<account>/commands/<name>.md` also works.
- **Codex.**
  A folder `<account>/skills/<name>/SKILL.md`, where the account is `~/.codex` by default (its `CODEX_HOME`), or `~/.agents/skills/<name>/SKILL.md`.
  A plugin in the account's `plugins/cache` is read too.
- **Antigravity (`agy`).**
  A folder under `~/.gemini/config/skills`, `~/.gemini/antigravity-cli/skills` or `~/.gemini/skills`, or an entry in `~/.gemini/config/skills.json` whose `path` points to a `skills/` folder.
  Antigravity has to see it globally, not through a file inside the repo ([preparing a repo](preparing-a-repo.md#antigravity-agy-as-a-harness)).

Then run `carrier doctor`: it says for each role whether its harness lists each skill (a skill you just installed can take a minute to show).

You can also let Carrier make the skill instead of making the folders yourself.
In the app, Settings, Roles, the Skills group of a role does it in three steps: the stage's info button, New skill in a stage's picker, or New skill at the end of the group opens a screen that says how the stage fits, asks for a name, a line of description and the instructions (from the minimal skill below for the stage's kind, or from nothing) and shows the folders it will write and link before anything is written.
Create and use then writes it, asks the account's harness for its list again and, once the list holds the skill, chooses it for the stage; if a link failed it says which and offers to try again, and the skill is not chosen.
It applies to the epics that start from then on, and you can try it in a chat first with `/my-ship` (`$my-ship` on Codex).
The app and the command line both use the engine's `createSkill` request (`echo '{"cmd":"createSkill","name":"my-ship","description":"...","instructions":"..."}' | carrier config`, see [the CLI](cli.md#carrier-config)), which writes the skill once, in `~/.agents/skills/<name>/SKILL.md`, and makes a link to that folder in `<account>/skills` of every Claude Code account in `providers.json` and of `~/.claude`, and in `~/.gemini/skills` when a role uses Antigravity.
Codex reads `~/.agents/skills` itself, so it gets no link.
It refuses a name that is not a letter or digit followed by up to 63 letters, digits, `_`, `.` or `-`, and one that is already taken in any of those folders, and it never overwrites; a link that cannot be made is reported and the skill is kept.
A Claude Code account you add later has no link until you make one.

## Starting skills

Each one is a folder with a `SKILL.md`, and each has what the engine needs from its stage: the steps that make the result the engine reads.
Where your way of working goes, they have a placeholder in [brackets]: write there, or take it out.

### `my-ship`

```markdown
---
name: my-ship
description: Build an epic's slices in its own worktree and leave one final pull request open.
---

You are given an epic issue number.

1. Read the epic and its sub-issues with `gh issue view`.
   [Add here where else your specs live: docs, ADRs, design files.]
2. In your clone, create a linked git worktree on a branch named for the epic: `git worktree add <path> -b feat/<feature>/epic`.
   Work only inside it: Carrier finds it with `git worktree list` and runs every later fix there.
3. Build each slice in dependency order, running the repo's own tests and checks.
   [Write here how you build: your conventions, how you split commits, what you check before pushing.]
4. Push the branch and open one final pull request with `gh pr create`.
   Its body must contain `Closes #<epic>`: without it the epic stops.
5. Do not end your turn while a subagent or a background task of your own is still running.
6. Leave the pull request open and never merge it. CI must not be failing.
   Say the pull request number and its head commit (`gh pr view --json headRefOid`) in your last message.

[Write here anything else this skill should do or never do.]
```

### `my-review`

```markdown
---
name: my-review
description: Review the epic's final pull request and sort what you find into blockers and observations.
---

You are given a pull request number and its head commit.

1. Confirm the pull request's head is that commit. If it is not, stop and say so.
2. Read the epic's spec and tickets, and the pull request's diff.
   [Write here what you review against: your standards, risks, what matters most.]
3. Run the repo's own verifications on that head commit.
4. Say which earlier findings are fixed and which persist.
5. List every finding with a title, a link to the line or thread when there is one, and a short id.
   Reuse an id while the finding persists and never give one id to two findings.
6. Mark each finding as a blocker (it stops approval) or an observation (it does not).
7. Conclude: blockers if there are any; otherwise the review is complete only if the verifications passed on that commit.
   Say plainly if you could not verify something.

[Write here anything else this skill should do or never do.]
```

For a review skill that publishes by itself, add a step that posts the findings on the pull request and set `publish` to `null`.
Otherwise write a second skill that posts them, and name it in `publish`.

### `my-post`

```markdown
---
name: my-post
description: Post the review's findings on the pull request.
---

You are given a pull request number and the findings of a review.

1. Post each finding on the pull request with `gh pr review` or `gh pr comment`, with its title, its link and its id.
   [Write here how your findings should read: tone, format, what goes inline and what goes in a summary.]
2. Do not approve, merge or resolve anything.
3. Say plainly what you posted and what you could not post.

[Write here anything else this skill should do or never do.]
```

The lead's skill can be the same one: the lead is told its role in the prompt.

### `my-fix`

```markdown
---
name: my-fix
description: Answer each finding of the last review on the pull request and fix what applies.
---

You are given a pull request number and a list of findings.

1. Work in the epic's worktree, on the pull request's branch.
2. For each finding, decide and fix what applies.
   [Write here how you decide: what you always fix, what you push back on.]
3. Reply on the finding's thread with your decision, whether or not it changed the code.
   Never resolve a thread: leave it open for the reviewer.
   If two reviewers contradict each other, decide and say in your last message which one you did not follow and why.
4. Run the repo's own checks, commit, and push to the pull request's branch, so the head you report is the head GitHub has.
5. The pull request stays open and keeps closing the epic. CI must not be failing. Never merge it.
   Say the head commit you pushed in your last message.

[Write here anything else this skill should do or never do.]
```

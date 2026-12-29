# Command line

Reference for the `carrier` command. The quick tour is in the [README](../README.md); the config file is in [configuration](configuration.md).

| Command | What it does |
|---------|--------------|
| `carrier` | Runs Carrier in this terminal with the live panel until `Ctrl+C`. Reads `~/.carrier/engine.json`; `--config <path>` uses another file. One instance per Carrier folder. |
| `carrier init` | Guided setup that writes the config. |
| `carrier doctor` | Checks the config and the machine. |
| `carrier schema` | Prints the config's JSON Schema. |
| `carrier start` / `stop` / `pause` / `resume` / `check` | Run it in the background and control it from any terminal. |
| `carrier reload` | Make the running Carrier read `engine.json` and `providers.json` again, with no restart. |
| `carrier status` / `watch` | Show what the running Carrier is doing. |
| `carrier restart` | Resume an epic that stopped in `needs-human`. |
| `carrier recover` | Continue a running epic whose agent is not alive, from where it really is. |
| `carrier chat` / `sessions-host` | Talk to an agent in a session. |
| `carrier audio-host` | Hear and speak with the models of this machine. |
| `carrier call-host` | Hold the calls of phones. |
| `carrier server [start\|stop\|status\|install\|uninstall\|logs\|block\|allow\|new-token]` | The server's remote connection: one WebSocket port, behind a token, to the engine and the sessions service. `start` runs it detached, `stop` ends it, `status` says whether it runs, where, the token file and what Tailscale says; `install` makes it start at login and after a crash, `uninstall` undoes that, `logs` shows its log. |
| `carrier web [--port <number>]` | Opens Carrier in the browser of this machine and keeps it running until Ctrl+C, on 127.0.0.1 only (port 47780). Run again, it opens another tab of the one that runs. Fleet starts from a button of the page and goes on running when this ends. |
| `carrier web --attached --port <number>` | The same for the desktop app, which starts it: it opens nothing and ends with the app. |
| `carrier usage` | Live quotas of your accounts and what was used. |
| `carrier config` | Change a setting of the Carrier folder: one request as a line of JSON on standard input, the reply as a line on standard output. |

From a clone, run `pnpm build` and then `node dist/terminal/cli/main.js`, or `node src/terminal/cli/main.ts --config ...` (Node 26 runs the TypeScript directly).

## `carrier init`

It opens by saying what it will ask, then looks at the machine (stopping with the fix if `git`, `gh` or every agent CLI is missing) and shows what it found: each agent CLI with its path, version and login, and the local servers that answer.
While it waits for the machine or for GitHub it shows a spinner.
Then it asks, in this order:

1. **Accounts.** One account per agent CLI found is added for you, with the login that CLI already has, and written to `~/.carrier/providers.json` (even when `--out` moves the config).
   The accounts that file already holds are kept as they are: what is found is added to them and nothing is replaced or removed.
   You are asked only for **extra** accounts, one at a time, and Enter says no: the CLI, the local server when one is running, and for Claude and Codex the config folder (the `~/.claude`, `~/.claude-*` and `~/.codex` it finds with their login state, the environment, or a typed path; Antigravity has none), then a name that must be a lowercase word and unique.
2. **The orchestrator's GitHub profile.** A short note explains what a profile is, then you pick a bot of Agent Forge or your own `gh` login for the orchestrator, which only reads issues and PRs and changes labels.
   If there is no bot it can run `agent-forge add` for you on the spot.
3. **One block for each role**, closed before the next one starts: the author, the reviewer, any extra reviewers, and a lead reviewer if you say yes at "Add a lead reviewer?" (Enter says no).
   After the reviewer it asks "Add another reviewer?" (Enter says no); each yes opens a block for an extra reviewer that starts with its **name**, which is required and has no suggestion (a blank answer, or a name another extra reviewer has, asks again), and its **type**, a slug that starts on `general` (`security`, `ux`, anything else you write), and goes on with the questions below; after the third it is not asked again.
   The extra reviewers are written to `agents.extraReviewers` as a map in that order, each under a key `init` derives from its name (`Seguridad API` is `seguridad-api`; see [configuration](configuration.md#extra-reviewers-and-the-lead-reviewer)); one with no failover steps has no `failover` key and so uses the reviewer's.
   Going back with Esc to an extra reviewer's block and changing its name keeps the answers to the block's other questions.
   The lead reviewer comes after all of them.
   Each block asks, in this order:
   - The GitHub profile the role acts as: a bot of Agent Forge or your own `gh` login.
     Picking the same one for two roles is accepted, and the recap then says the signature will show it.
   - The account that runs it (not asked when there is only one).
   - "Model and effort: `<model>` at `<effort>`, change them?", with Enter meaning no.
     A yes opens the model and then the effort (`low`, `medium`, `high`, `xhigh` or `max`, or the CLI's own, which writes nothing).
   - "Customise the persona?", with Enter meaning no.
     A yes asks a name and a prompt, each skippable.
   - The failover, only with two or more accounts: whether to turn it on (Enter says no) and up to two steps, each an account and a model (the `failover` block).
     With one account the block prints one line saying that failover needs a second account and asks nothing.

   With every default accepted a role costs its profile, its account and Enter for the rest.
   Claude starts on `sonnet` at `high`.
   Codex starts on the model in its own `config.toml`, or the first model it lists, at `high`.
   Antigravity starts on `gemini-4-hydrogen-high`, or the first model `agy models` lists, with no effort because the effort is in the id.
4. **Skills**, one question for all the roles, after the last block.
   It says that Carrier runs Solve's skills (`ship`, `code-review` with `code-post`, and `code-resolve`), explains each stage in two lines (what it does and what its skill has to leave for the engine), says that a skill of yours has to be installed globally for the account of the role that runs it, and points to [writing a skill](writing-a-skill.md).
   Then it asks "Use Solve's skills for every role?": Enter says yes, and nothing more is asked and no skill is written.
   A no asks each stage of each role in turn: the author's `ship` and `fix`, the reviewer's `review` and `publish`, the same two for each extra reviewer and for the lead reviewer when there is one.
   Each starts on the name the stage has now, so Enter keeps it and a person with one skill of their own changes one.
   A lone `-` puts the stage back to what the role takes without its own entry, so a person does not need to know the name of the global skill to do it.
   An extra reviewer that is not in the file starts on what the reviewer ended with, because it does not take the reviewer's own skills by itself and the file has to say so.
   A leading `/` or `$` is dropped, `publish` takes `none` for a review skill that publishes by itself, and a name the config refuses is asked again.
   A name equal to what the role would take without an entry of its own (Solve's, or what the file's global `skills` names) is not written, so a default never becomes a skill that stops an epic when it is absent.
   The rest of the rule is the one `carrier config` writes through (`editSkills`), and a skill named here is written to the role's own `skills` ([configuration](configuration.md#skills)).
5. **Repos to watch**, last because nothing about a role needs them: picked from the repos your `gh` login can push to (grouped by owner and shown as `owner/name`, with "Load more…" for the next page) or typed.
   "None for now" is an answer: the config is written with no repos, and Carrier watches nothing until you add one in the file or in the Mac app's Settings.
6. **Where to save**: `~/.carrier/engine.json` (one global file per user), or another file with `--out`.

Before saving it shows a recap with three choices: save, **change an answer** or cancel; nothing is written until you save.
"Change an answer" shows a menu of the AI accounts, the orchestrator, each role (author, reviewer, the extra reviewers there are and the next one to add, lead reviewer), the skills and the repos: you pick one, `init` asks only that block's questions starting from its current answers, and every other block keeps its answers.
In `init` **Esc goes back one question** (at the start of a block, to the last question of the one before) and shows it with the answer it had; every answer already given stays, and going back does not run the GitHub or CLI calls (listing repos, adding an Agent Forge bot) again.
At the very first question Esc leaves, like Ctrl+C.
At the recap, Esc at "Which part do you want to change?" goes back to "Save it?", and Esc at the first question of a block you jumped to goes back to the recap with that block as it was.
**Ctrl+C leaves** from any question, with nothing written before Save.
`restart`, which asks its options through the same prompts, leaves on Esc as well as on Ctrl+C.
It then runs the checks of `carrier doctor`, printing only what fails (otherwise a single count), shows how many epics are waiting, and offers to start Carrier.
Ctrl+C (or Esc) at that last question, once the config is saved and checked, counts as no: it prints the closing line with what to run (`carrier`, with `--config` when the file is not the global one), exits 0, and the saved files stay.
While `init` runs, the log lines of the checks go to `engine/logs/orchestrator.log` in the Carrier folder and never to the screen.

Run again on an existing config, it offers to edit it (its answers are the starting points), start over, save a new one in another file, or leave it.
Editing keeps the accounts of `providers.json` and lets you add more (editing or removing one is done in the file), starts each role's model, effort, persona, skills and lead reviewer from the file (the skills question starts on no, with the names the file has, while it names any), and asks whether to keep the failover steps it has; `-` in a persona field clears it.
Editing keeps the rest of the file: `engine.json` is written as it is, with only the keys the wizard asks replaced.
Those are `repos` (a repo you keep keeps its entry and its per-repo overrides, a repo you leave out is dropped, a new one is `{ "name": "owner/name" }`), `profiles` (the ones you picked are set over the file's), `orchestratorProfile`, the failover of the author, the reviewer and the lead reviewer (`failover.triggers` stays), and each of those roles' `profile`, `provider`, `model`, `effort`, `persona` and own `skills`.
`agents.extraReviewers` is owned too: each extra reviewer in the file's map is walked in the order of the map as a block starting from its name, its type and its other values, "Keep `<name>`?" starts on Yes while the file has one more, and a No drops that reviewer and the ones after it.
The map is replaced by the answers: an extra keeps its key, even when you change its name, and the keys the wizard does not ask, such as the failover steps you keep; the key is removed when there are none.
Everything else survives: `limits`, `labels`, `skills`, `logLevel`, `pollIntervalMinutes` and `finishedWindowDays`; a lead reviewer you decline is removed.
A role's own `skills` are the wizard's: a stage the answers no longer name goes, and "Start over" drops them all, as its hint says.
"Start over", a new file and `--out` to another file are written whole from the answers.
A config that does not validate is not edited: the wizard prints its first error (path and message) and asks whether to start over, save a new one in another file or leave it, and writes nothing until you answer.
A file whose `agents.extraReviewers` is still a list is one of them: the error names the map it needs.
With `--yes` it replaces the file, as the flag says, and prints that first error.
`--config` is not a flag of `init`: it exits 2 and writes nothing, because `init` writes where `--out` says.

Every question has a flag (`carrier init --help`), and they all follow one pattern, with `<role>` one of `author`, `reviewer` and `lead-reviewer` (the extra reviewers' flags are below):

| Flag | Answers |
|---|---|
| `--repo <owner/name>` | The repos to watch; repeat it for several. |
| `--orchestrator-profile <forge:<agent>\|gh>` | The orchestrator's GitHub profile; without it, and when both `--author-profile` and `--reviewer-profile` are given or `--yes` is, no question asks it: it is the file's own when editing, else the author's. |
| `--<role> <harness>:<model>` | The role's account and model; it adds an account named after its harness to `providers.json` (the one found, when it matches). |
| `--<role>-profile <forge:<agent>\|gh>` | The GitHub profile the role acts as. |
| `--<role>-provider <lmstudio\|ollama>` | The local server that runs the role's model. |
| `--<role>-effort <level>` | `low`, `medium`, `high`, `xhigh` or `max`. |
| `--<role>-persona-name <text>`, `--<role>-persona-prompt <text>` | The persona, within the schema's limits. |
| `--<role>-failover <account>[:<model>]` | One failover step; repeat it, in order, for up to two. |
| `--author-ship-skill <name>`, `--author-fix-skill <name>` | The skill of the author's `ship` and `fix` stages. |
| `--reviewer-review-skill <name>`, `--reviewer-publish-skill <name\|none>` | The skill of the reviewer's `review` and `publish` stages; `none` writes `null`, a review skill that publishes by itself. |
| `--lead-reviewer-review-skill <name>`, `--lead-reviewer-publish-skill <name\|none>` | The same for the lead reviewer. |

With `--author` and `--reviewer` both given, the extra-accounts question and every role's failover question are skipped, and the failover steps the file has stay (a `--<role>-failover` flag still sets its role's steps).
The extra reviewers are named by their flags, because a free name cannot be a flag of its own:

| Flag | Answers |
|---|---|
| `--extra-reviewer "<name>=<harness>:<model>"` | Creates an extra reviewer, with its account and model as `--<role>` does; repeat it for up to three, and they are created in the order of the flags. |
| `--extra-reviewer-profile "<name>=<forge:<agent>\|gh>"` | The GitHub profile the reviewer acts as. |
| `--extra-reviewer-provider "<name>=<lmstudio\|ollama>"` | The local server that runs the reviewer's model. |
| `--extra-reviewer-effort "<name>=<level>"` | `low`, `medium`, `high`, `xhigh` or `max`. |
| `--extra-reviewer-type "<name>=<type>"` | The reviewer's type, a slug (`security`, `ux`); without it the type is asked, and `--yes` takes `general`. |
| `--extra-reviewer-persona-name "<name>=<text>"`, `--extra-reviewer-persona-prompt "<name>=<text>"` | The persona, within the schema's limits. |
| `--extra-reviewer-review-skill "<name>=<skill>"`, `--extra-reviewer-publish-skill "<name>=<skill\|none>"` | The skill of that reviewer's `review` and `publish` stages; repeat each once per reviewer. |
| `--extra-reviewer-failover "<name>=<account>[:<model>]"` | One failover step of that reviewer; repeat it, in order, for up to two. |

The name is everything before the first `=`, so a name that holds `=` can only be given at its question, and a name is compared without regard to case.
Each field flag sets that field of the reviewer it names and no other, and a flag that names a reviewer no `--extra-reviewer` created is refused, naming the flag, before anything is probed.
So are a fourth `--extra-reviewer`, a name given twice, one that is blank, longer than 40 characters or with a line break, a value with no `=`, a field given twice for one reviewer, a type that is not a slug and an effort that is not a level; a failover account the Mac does not know is refused as soon as the accounts are known, before the first question.
The key of each reviewer is derived from its name (`Seguridad API` is `seguridad-api`).
In an interactive run a reviewer created by a flag is not asked what its flags answered, its other questions are asked, and "Add another reviewer?" follows the last one while there is room.
With flags for extra reviewers the reviewers of the file being edited are not walked: the flags are the whole list.

```sh
carrier init --yes --repo acme/web \
  --extra-reviewer "Seguridad API=claude:sonnet" --extra-reviewer-type "Seguridad API=security" \
  --extra-reviewer "Usabilidad=codex:gpt-5" --extra-reviewer-effort "Usabilidad=high"
```

A skill flag answers its stage ahead of time and is written through the rule above: the leading `/` or `$` is dropped, a name the role takes anyway is not written, and an empty value puts the stage back to what the role takes.
When any skill flag is given the skills question is not asked, a flag replaces just the stage it names, and the other stages keep what the file names when editing (and are Solve's otherwise); `--yes` with no skill flag writes no skill.
A flag that cannot work is refused naming it before the Carrier folder is touched: a name the config refuses, `none` on a stage that is not a publish, a lead reviewer's flag under `--yes` with no lead reviewer (an interactive run refuses it as soon as it knows there is none), and an extra reviewer's flag that names no `--extra-reviewer`.

The failover step is split at the first colon, so `--author-failover claude:llama3:8b` is the account `claude` with the model `llama3:8b`; a step with no model uses the account's, then the harness's.
The account must be one found on this Mac or already in `providers.json` (or one a `--<role>` flag declares).
A role given failover flags is not asked its failover, and the steps replace the ones the file had.
`--yes` never asks and needs at least one `--repo`, so an agent can run it too (`--author-profile gh --reviewer-profile gh` makes both roles your `gh` login):

```bash
carrier init --yes --repo AshuLab/my-repo \
  --author-profile forge:<agent-1> --author claude:<model> \
  --reviewer-profile forge:<agent-2> --reviewer codex:<model>
```

`--yes` asks nothing, so it prints, before the checks run, the same recap the wizard shows before saving: the orchestrator's profile, for each role its profile, account, model and effort, and where the files go.
Without a terminal and without `--yes`, a config file that is already there is not replaced: `init` exits 1 and says to use `--yes` to replace it or `--out` to write another file.

Without `--author` and `--reviewer`, `--yes` gives the author the first account found and the reviewer another one when there is one, each with the model the wizard would suggest; the flags above choose them.

## `carrier doctor` and `carrier schema`

`carrier doctor` verifies that each repo of the config is a project of `projects.json` (it loads a config that has one that is not, to say so, where `start` refuses it), the tools are installed, that each profile can get a token for each repo, that the orchestrator can read it, and that each repo it could read has the labels Carrier reads (`labels.epic`, `labels.ready`, `labels.triageHuman` and `labels.triageFull`, by default `solve:epic`, `solve:ready`, `solve:triage:needs-human` and `solve:triage:needs-shaping`; the fix is to run `solve:setup` in the repo).
It checks a config of yours or a hand-written one at any time.
`carrier schema` prints the JSON Schema of the config for your editor.

For each role of each repo it also asks whether the skills the harness lists for the account the role runs on hold each skill the role invokes: the author's `ship` and `fix`, the reviewer's `review` and `publish` (none when `publish` is `null`), as `skills` in the config names them.
Each skill gets one check with one of three answers.
Present is ok.
Absent means the harness listed its skills and this one is not among them: it fails when you named the skill, and only warns when it is Solve's default, because an epic runs without it today.
Cannot tell is a warning: the harness could not be asked, or did not answer in 20 seconds, so the list was read from folders and a skill it does not hold may still exist.
Claude Code is asked for its skills as that account (its `configDir`, or `~/.claude`) from the Carrier folder, never from a repo: a skill that exists only inside a repo is not on the list.
A bare name matches `<name>` or `<plugin>:<name>`.
Codex and Antigravity are read from folders for now; [troubleshooting](troubleshooting.md) lists them.

`carrier doctor --json` prints the checks as a JSON array (`{ name, status, detail?, fix?, repo?, profiles?, role?, skill? }`, `status` `ok`, `warn` or `fail`; `repo` and `profiles`, the names under `config.profiles` the check stands for, are set together on the checks about one repo; the check of a skill a role invokes also carries `role` (`author`, `reviewer`, an extra reviewer's key or `lead`) and `skill`, its name, beside the `repo` it is about) and nothing else, with the same exit code (1 when any fails).

## Writing the config by hand

See [configuration](configuration.md): the minimal file, every field with its default, and `providers.json`. Invalid configs print every error with its field and exit without starting anything.

## Run without a terminal

`carrier start --config <path>` launches Carrier as a detached run (its own session, its output in `<folder>/engine/logs/start.log`) and returns once the control socket answers, within 15 seconds (it opens before the engine has recovered the epics that were running, and the panel says `starting` until then); in a Carrier folder where Carrier already runs it says so, does nothing and exits 0, and if it does not come up it prints the end of the log and exits 1. `carrier stop`, `pause`, `resume` and `check` do from any terminal what the panel's `Ctrl+C`, `p` and `c` do (`check` looks at GitHub now) and confirm in one line: exit 0 on success (`stop` also when none runs), 1 when no Carrier runs (or answers), 2 when it speaks another protocol. See [ADR 0010](adr/orchestration/0010-carrier-runs-in-the-background-as-a-detached-process.md).

`carrier reload` asks the running Carrier to read `engine.json` and `providers.json` again and run on them, without a restart: use it after editing the files by hand (the Mac app asks by itself after each save). It prints `Reloaded` and exits 0; when a file does not match it prints the problem with the key named, exits 1 and Carrier goes on with the settings it had. It also exits 1 when no Carrier runs or when the running one is too old to reload (restart it), and 2 when it speaks another protocol. Which settings follow, and what keeps what it started with: [configuration](configuration.md#changing-the-config-while-carrier-runs).

## Status and the panel

`carrier status` prints the panel of the running Carrier once, from any terminal; exit 0 it runs, 1 it is not running, 2 it speaks another protocol.
`carrier watch` attaches the live panel to it with the same keys as the foreground one, except `q` (and `Ctrl+C`) only leave: Carrier keeps running.
It exits 1 when none runs or when the Carrier it watches stops.
Both name the stage an epic is in, `triage` and `refine` included for an issue [labelled for triage](configuration.md#triage): `[triage] ▸ ship ▸ review ▸ fix`.
Both show each epic's stage history (running, needing you, or ready for test), asked over the socket, and under a ready-for-test epic that has them a line such as `2 unanswered observations: pass already taken` (or `last review`; [why](troubleshooting.md#an-epic-is-ready-for-test-with-observations-nobody-answered)); on a running card, `retrying in 2m` while an `api_error` waits for its retry ([why](troubleshooting.md#an-epic-waits-before-it-retries)); a Carrier that does not list `sessions` in its hello is drawn from the snapshot alone, and an epic whose request fails is drawn without it.
An epic with several reviewers also shows how many reviewers gave a verdict out of how many are configured, for its latest decided round: `reviewers 1 of 3 gave a verdict` in the dashboard and `reviewers: 1 of 3 gave a verdict` in the plain lines.
Under it each reviewer that gave none has a line with its slot (an extra reviewer's key) and why (`seguridad-api: ran out of usage`), on a running card, under an epic that needs you and, in the dashboard, under a ready-for-test epic that had fewer verdicts than reviewers, which is ready for test all the same.
An epic with one reviewer shows nothing new, and a round still waiting for a reviewer is not counted.
The same round is an event of the epic (`round_decided`) with the count and the reasons.

The panel is a dependency-free ANSI dashboard: uptime, repos watched and the next check, a line that sums up what there is (`3 running · 2 queued · ▲ 1 needs you · ✔ 1 ready`, leaving out what is zero), slots, a card per running epic (stage chain, review round, blockers, time in stage, last activity, links, errors), the queue, epics that need you and the ones ready for test, a hint when it is idle, and below it the epics that ended inside the finished window (merged, and cancelled, which is closed without a merge, with the stored reason). Plain lines when there is no TTY.
On a terminal it reads keys and keeps to the height of the window: a row is always selected (highlighted), the header and the footer stay, and what does not fit scrolls to keep the selected row in view, with `↑ N more lines` and `↓ N more lines` where it is cut (a window below about nine rows has no room for more).
Only the selected running card is whole (its stage chain, the stages with how each went, reviewers, links, three lines of `now`, what its agent is doing, and the open blockers); the others are two lines (the title, then the stage, round, blockers, slices, time in stage and last activity) plus the retry and the error when there are any.
The merged and cancelled epics are one section, `CLOSED 7 ▸`, folded until you open it (`▾`): they are done, and their rows would push the live ones out of view.
The heading is a row like the others: `↓` reaches it after the live epics, and `enter` or `→` opens it and `←` folds it (`f` does either from any row).
While it is folded its epics cannot be selected; open, it lists DONE and CANCELLED, ten each and a `+N more` line.
Ready for test is never folded: it still waits for its merge.
`carrier status` and a pipe list them as before, with no folding.
The footer lists only the keys that apply: `↑`/`↓` (or `j`/`k`) select, `enter` opens the PR or issue, `l` shows the agent's output, `enter` on the `CLOSED` heading (or `f`) shows or hides the closed epics, `d` dismisses the selected closed epic, `r` resumes the selected stopped epic, `c` checks GitHub now, `p` pauses or unpauses taking new epics, `?` lists them, `q` quits like `Ctrl+C` (stops Carrier; in `watch` it only leaves).

On a card, `active 6m 00s ago ▲` turns yellow after 5 minutes without agent output and red after 15 (the `▲` is there without color too); an epic waiting out a retry is not marked, since it is quiet on purpose.
The panel is drawn again at once when the terminal changes size, and paints nothing when `NO_COLOR` is set to a non-empty value or the terminal is `dumb`.
`r` on a row of NEEDS YOU asks first (the status bar says what it will do, and a second `r` confirms; any other key withdraws it), then resumes the epic the way `carrier restart owner/name#N` does when it has no terminal to ask in: the same agents, from ship (or from triage or refine, when the issue stopped there), as the Resume button of the Mac app (the panel never asks which agent to use).
The engine answers when the epic has started again, up to 30 seconds later, so `carrier watch` sends it on a connection of its own and the panel shows `Resuming …` until the answer, then `Resumed …` or the engine's reason.
An epic that stopped on its agent's quota says so in the question, since resuming it on the same account stops again: `carrier restart` lets you pick another agent.
The key is offered only when the Carrier lists `resumeEpic` in its hello.
`d` hides a merged or cancelled epic for good: it is not asked twice, the row leaves at the next snapshot and the selection moves to the next one, and the toast says `Dismissed owner/name#N` (or why Carrier refused).
It hides; the epic, its logs and its issue and PR on GitHub stay as they were.
Dismissing is stored by the engine, so the epic stays hidden in the next `carrier watch`, in the Mac app and after a restart.
`d` is offered only on a closed row, and only when the Carrier you watch can do it.

## Dismiss a finished epic

The panel's `d` key (on a DONE or CANCELLED row) asks the running Carrier to take that epic out of the finished lists for good: the `dismissEpic` request of the socket, `{ repo, issue }`, answering `ok` and refusing with `epic.unknown` (Carrier does not know it) or `dismiss.notClosed` (it is not merged or cancelled).
It sets `dismissedAt` on the epic and touches nothing else (its logs, sessions and events stay, and GitHub is not written); the epic is listed again if it finishes again.
A Carrier that does not list `dismissEpic` in its hello is too old: `carrier watch` then does not offer the key (restart it to get it).
See the [finished epics spec](specs/finished-epics-in-view.md#addendum-dismissing-a-finished-epic).

## Restart a stopped epic

`carrier restart <owner/name>#<issue> [--author <option>] [--reviewer <option>] [--lead <option>] [--extra-reviewer-option "<key>=<option>"] [--from <ship|review|fix>] [--extra-rounds <K>]` resumes an epic in needs-human from the terminal (the `resumeEpic` request of the socket), on the agent option of each role you choose.
In a terminal and without flags it asks for each role the epic has (the author, the reviewer, each extra reviewer by its key, and the lead), with the current option preselected and the role of the execution that failed marked; without a terminal it keeps the current options.
`--author`, `--reviewer` and `--lead` name an option for that role, and `--extra-reviewer-option "<key>=<option>"` does it for an extra reviewer by its key (the key before the first `=`, as `carrier status` and the doctor show it); repeat it to choose the option of several extra reviewers.
Carrier refuses, with the reason printed, an option the repo does not declare, a role the epic does not have and a key the epic does not have (the refusal names the key).
A restart that changes the option of one role keeps every other role of the epic, the extra reviewers and the lead included, and the `resumed` event records the options chosen.
A Carrier that does not list `resumeReviewerOptions` in its hello is not asked for the extra reviewers or the lead, and the command says it is too old (restart it).
An epic saved before its extra reviewers had names is refused, since nothing says which reviewer is which: start it again from its issue.
The same option continues the agent's session with `--resume`; another one starts a new session in the epic's worktree and pull request, rebuilt from SQLite and GitHub like a lost session.
With `--from review` or `--from fix` the epic keeps its round, pull request, worktree and blockers and starts at that stage instead of ship; it still goes through the queue and takes a slot.
Carrier refuses it, with the reason printed, when the epic has no pull request, when the pull request is not open, or, at `fix`, when its head is not the one Carrier saved, since the blockers it hands to the author belong to that head: restart it with `--from review` (which adopts the new head) or from ship then.
At `review` a head that moved is not a refusal: the epic stores the new head and its review starts on it, and the `resumed` event says which head was adopted, from which one.
An epic that stopped on the review limit and is resumed at `review` or `fix` gets more review rounds counted from the round it is at: `limits.maxReviews` of them by default, or `--extra-rounds K` (a positive whole number) of them.
`--extra-rounds` needs `--from review` or `--from fix`, and an epic that stopped on the review limit: it is refused otherwise, with the reason printed.
The epic stops again with `review_limit` when it has used them, and the panel shows its own cap in the round.
`--from ship`, or no `--from`, starts from ship with the review rounds reset, as before.
An issue that stopped in triage or refine goes on from that stage, in a new worktree and session: reply on the issue first, then restart it with no `--from` (naming a stage is refused, since it never shipped).
A Carrier that does not list `resumeFromStage` in its hello is not asked for `--from` or `--extra-rounds`, and the command says it is too old (restart it).
Every restart is an event of the epic, `resumed`, that says a command asked for it and from which stage (when none is named, `ship`, or the `triage` or `refine` where the issue stopped).
It prints one line and exits 0; a refusal prints the engine's reason and exits 1 (so does no Carrier running), a malformed argument or another protocol exits 2.

## Recover a running epic

`carrier recover <owner/name>#<issue>` asks the running Carrier to continue one epic that is `running` but has no agent alive (the `recoverEpic` request of the socket).
The engine does what it does at start for that epic: it reads the epic's last execution and GitHub, and goes on from there, through the same code as the check's recovery.
It sets no status, stage or round, and it answers once the epic was continued.
It refuses, with the reason printed, when Carrier does not know the epic, when the epic is not `running` (one in `needs-human` is resumed with `carrier restart`), and when an execution of it is alive, or a launch or a retry of it is in flight, so two agents never act on one workspace.
It also refuses while Carrier is still recovering its epics at start (that recovery launches them itself), and when the epic is in a state a recovery does not move, such as a retry that owns it or a stage it has left: nothing is changed and no event is left.
Each use that continued the epic is an event of the epic, `recovered`, that says a command asked for it.
It exits 0 on success and 1 on a refusal, with no Carrier running, or when the running Carrier is too old to list `recoverEpic` (restart it); a malformed argument or another protocol exits 2.

## Sessions service

`carrier chat --workspace <folder> [--agent <name>]` opens a conversation (it prints the answer as it streams; `/options` and `/option <id> <value>` show and change the agent's options; `/agent <name>` switches the session to another agent from `sessions.json` when it is idle, keeping the transcript and folder, so the next line goes to that agent, and prints the host's words when it refuses, as it does for a working session or the agent it already has; against a host older than this command it says the host has to be restarted; `/quit` leaves and the session stays open (the chat asks after it every 20 seconds while it is at the prompt, and the host closes an idle session that nobody names for ten minutes)), `carrier chat --list [--archived]`, `--archive`, `--unarchive` and `--delete <id>` (deleting leaves nothing of the session; a working one is refused) talk to the sessions service, a process of its own that keeps everything in `<folder>/sessions/` (the Carrier folder, `~/.carrier` or `CARRIER_HOME`), and starts it detached when none answers. It needs no engine config: with nothing but the Carrier folder it starts, its optional settings are in `<folder>/sessions.json` ([configuration](configuration.md#sessions-configuration)), and it reads the accounts its agents name from `<folder>/providers.json`, the file the engine reads too. It ends by itself a minute after the last client leaves, or at once with `carrier chat --stop`. The engine and the host run side by side and neither's stop touches the other. `carrier sessions-host` runs it in the foreground. See [ADR 0013](adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md) and [the spec](specs/sessions-service.md).

`carrier audio-host` runs the audio core in the foreground: the speech models of this machine, a process of its own that keeps everything in `<folder>/audio/`.
`carrier web` starts it detached when its page asks for it, and `carrier server` never offers it.
It ends by itself a minute after the last client leaves and the last download ends.
See [ADR 0118](adr/audio/0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md).

`carrier call-host` runs the call service in the foreground: the calls of phones, a process of its own that keeps everything in `<folder>/call/` (`settings.json` is what was chosen for them, `logs/call-host.log` its log).
`carrier server` starts it detached when a phone calls, and it starts the sessions service and the audio core when it needs them.
It ends by itself a minute after the last phone leaves.
See [calls from the iPhone](ios/calls.md) and [ADR 0121](adr/audio/0121-a-call-from-a-phone-runs-on-the-host-and-the-phone-is-its-microphone-and-speaker.md).

`carrier usage [--json] [--refresh] [--days <7|14|30>] [--provider <all|claude|codex|agy|local>] [--source <all|epic|chat|external>]` asks the sessions service (started on demand, like `carrier chat`; no engine is needed or started) for the live quotas of each account in `providers.json` (the windows used and when they reset, extra credits where the provider shows them) and for what was used over the last 7, 14 or 30 days (default 30): the total, then by model and by workspace, from epic runs, Carrier chats and the sessions the agent CLIs wrote on their own. Quotas are kept for a minute; `--refresh` asks again. Costs are the API price estimated from a bundled table, not what a plan charges, `$0.00` for local servers; a model with no price shows `unpriced` (the Mac app can map or price it). `--json` prints the host's answer as is. It takes no `--config`.

`carrier config` changes one setting of a Carrier folder file from one line of JSON: see [`carrier config`](#carrier-config).

## Server remote connection

A client on the same machine as the server opens the engine's or the sessions service's Unix socket, as the app and the CLI do.
A client on another machine comes in through `carrier server [--listen <host:port>]`, which runs in the foreground, from the Carrier folder alone, and opens one WebSocket port. `carrier server start [--listen <host:port>]` is the same as a detached run (output in `<folder>/server/logs/start.log`, exit 0 once it listens or when it already does), `carrier server stop` ends it (exit 0 also when none runs) and `carrier server status [--json] [--with-token]` says whether it runs and where, prints the server code (a QR in the terminal and the link `carrier://server?url=ws://<address>&id=<server id>` that a phone scans; `--with-token` adds `&token=<token>`; a server that listens only on loopback has none and says a phone cannot reach it; `--json` has `code: { address, link }` and never the token), and gives the token file, the server's id and what Tailscale says of this machine (`tailscale status --json`, from the PATH or `/Applications/Tailscale.app`: installed, its state, this machine's IPv4 addresses and its `.ts.net` name); as text it exits 1 when the server is not running, with `--json` it always exits 0. `--listen tailscale` (or `tailscale:<port>`) is this machine's Tailscale IPv4 address, found when the server starts: it waits, looking every five seconds, until Tailscale runs, because at login Tailscale may not be up yet, and fails at once only when Tailscale is not installed. `carrier server install [--listen …]` writes a launchd job in the user's `~/Library/LaunchAgents/dev.ashulab.carrier.server.plist` (no administrator needed) and loads it, which starts the server; it starts at every login and again after a crash (launchd's `KeepAlive` on a non-zero exit, so after 10 s at least), while `carrier server stop` ends it with a clean exit and it stays stopped until the next login or `carrier server start`, which with the job installed loads the job instead of a detached run. Running `install` again with `--listen` changes where it listens, and without it keeps where the job listens now. With the job installed, `carrier server start --listen …` fails (exit 2) and says to use `install --listen`, since the job decides where it listens; `start` alone loads the job. `uninstall` unloads and deletes the job and ends the server. `carrier server status` says in words whether the process that runs is the one the job keeps (`Supervised: yes`) or one started by hand, how long it has been up, where it listens, the job, the token file, Tailscale and the log; `--json` has `supervised`. `carrier server logs [-n <lines>] [-f]` prints the last lines (50) of `<folder>/server/logs/server.log` as time, level and message, and with `-f` follows it until Ctrl-C; exit 1 when there is no log yet. `status --json` has `startup: { installed, loaded }`. The job's output is `<folder>/server/logs/agent.log`; it runs the `carrier` it was installed from, so install again after moving it. A running server says of itself in `<folder>/server/server.json` (pid, address, start), removed when it stops; a file left by a process that died is not a running server. It starts the sessions service or the call service when a client asks for it and it is not running (each leaves a minute after its last client), never the engine.
`--listen` takes a loopback address or one of Tailscale's (100.64.0.0/10) and nothing else, so the port never reaches the open internet by mistake; it defaults to `127.0.0.1:47770`.
The token a client presents is in `<folder>/server.token` (made on first use, user-only), and the server's id, which stays the same across restarts, in `<folder>/server.id`.
Every request carries `Authorization: Bearer <token>`:

- `GET /info` answers `{ protocol, serverId, version, services: { engine, sessions } }`, where each service is whether its socket is there.
- `GET /engine`, `GET /sessions` and `GET /call` upgrade to a WebSocket joined to that service's socket. The service's own hello is the first message and from there it is that service's protocol, one JSON message per text frame (a binary frame or a frame with two lines closes the connection).
- A wrong or missing token is a 401 with no body, whatever the path, unless the connection comes from one of the owner's own devices: one that arrives on a Tailscale address (100.64.0.0/10), whose `tailscale whois` says it has no tags and belongs to the user this machine's Tailscale is signed in as, needs no token (what Tailscale said is kept 30 seconds, a refusal 5). When Tailscale does not answer (after a second try), nothing is kept and a connection without a valid token is a 503 with no body and `X-Carrier-Refusal: unanswered` instead of a 401. A loopback client or an SSH tunnel is never one, so it needs the token. A request with an `Origin` (a browser) is a 403, an unknown path a 404 and a service that is not running a 503.
- A client that stops answering pings is closed, and so is the service's connection with it.

The Unix sockets stay as they are; the services the server starts are the sessions service and the call service, and only when a remote client asks for them.
Its log is `<folder>/server/logs/server.log`.
A token is full control of this machine, so keep the file private. A device of the owner's own Tailscale account is full control too, with no token; a device shared in from another account, or a tagged one, is not let in without it.

`carrier server status` lists the devices that are connected, the ones seen in the last seven days and the blocked ones; `--json` has them as `devices` (`id`, `name`, `dnsName`, `address`, `os`, `token`, `connectedAt`, `lastSeenAt`, the times in milliseconds) and `blocked` (`null` when the file cannot be read).
`carrier server block <device>` keeps one out, by its name or id, and ends its connections; `carrier server allow <device>` lets it in again.
A blocked device is a 403 whatever it shows, the token included; every client that comes through an SSH tunnel is one entry, `tunnel`, which cannot be blocked.
`carrier server new-token` makes a new token, without printing it: whoever came in with the old one is out, and own devices stay.
A running server takes these changes within about a second; they work with it stopped too.
It keeps the devices in `<folder>/server/devices.json` and the blocked ones in `<folder>/server/blocked.json`; with a `blocked.json` that is not a list of devices the server does not start.
Blocking is not a defence against a stolen device: remove it from Tailscale ([ADR 0109](adr/server/0109-a-device-is-blocked-by-a-list-on-the-servers-machine-and-the-token-can-be-renewed.md)).

## `carrier config`

`carrier config` changes one setting of the Carrier folder (`CARRIER_HOME`, else `~/.carrier`; it takes no `--config`).
It is how the Mac app saves when the process that owns the file is not running, and it works from a terminal too ([who writes each file](configuration.md#who-writes-each-file), [ADR 0053](adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)).

- The request is one line of JSON on standard input: the request of the owner's socket without its `id`, such as `{"cmd":"editSessionsSettings","changes":{"archiveAfterDays":7,"idleCloseMinutes":null}}` (`null` removes a key).
- The reply is one line of JSON on standard output, the one the socket would give without its `id`: `{"ok":true,"data":{...}}`, or `{"ok":false,"error":"...","code":"...","params":{...}}` for a refusal.
- It forwards the request to the process that owns the file when that one answers its socket, and otherwise writes the file itself with the same code: it edits the raw file, validates the whole result with the file's strict schema and renames a temporary file over it, so a refused change leaves the file as it was.
- The exit code is 0 when it saved, 1 when it refused (`code` and `params` say what: `config.problem` carries the key path and the kind of problem) and 2 when it could not run (standard input is not JSON, or not a request of the list below: `request.invalidJson` or `request.invalid`).
- `carrier init` writes `engine.json` and `providers.json` through the same code.

The sessions service owns the files of its fifteen requests.
For `sessions.json`: `editSessionsSettings` (`archiveAfterDays`, `deleteAfterDays`, `scratchArchiveAfterDays`, `scratchDeleteAfterDays`, `callDeleteAfterDays`, `worktreeStart`, `idleCloseMinutes`, `newSession`, `instructions`) and `setProjectsFolder { folder }`.
For `providers.json`:
`setAccounts` (`{"accounts":[{"name":"agy","harness":"agy"}]}`, adds each account),
`addAccount` (`{"account":{"name":"claude-work","harness":"claude","configDir":"~/.claude-work"}}`),
`editAccount` (`{"name":"claude-work","changes":{"displayName":"Work","icon":null}}`),
`removeAccount` (`{"name":"claude-work"}`, refused while a role, a repo override, a failover list or a chat agent names it) and
`setTextGenerator` (`{"choice":{"server":"ollama","model":"qwen3:8b"}}`, `{"choice":null}` clears it).
For `projects.json`:
`addProject { folder }`, `removeProject { path }`, `updateProject { path, name?, pinned?, hidden? }` (at least one; `name: null` clears the name, `pinned: false` and `hidden: false` remove the key), `moveProject { path, folder }`, `updateProjectIcon { path, changes }` (`changes` has `color`, `mark` and `image: null`), `setProjectIconImage { path, mime, data }` (`mime` is `image/png` or `image/jpeg`, `data` is base64 of at most 32 KiB; it replaces the icon's color and mark, under the capability `projectIcons`), `updateProjectDefaults { path, changes }`, `updateProjectTags { path, add, remove }` and `updateProjectActions { path, actions }`.
Two more change the engine's `repos` list the way the Projects page does, under `engineConfig`: `watchProject { repo }` and `unwatchProject { repo }` (an `owner/name`, matched without regard to case; the reply is `{ saved, engine }` like `setWatchedRepos`).
Two work on worktrees and folders and need the sessions service running, because it knows which worktrees belong to a session and which are open (`carrier config` refuses them with `project.needsService` when none answers): `cleanProjectWorktrees { folder }` removes the worktrees of a project that are merged or in main, with a session and nothing open, and `deleteProjectFolder { path }` deletes the folder of a project that Carrier cloned or created, with its session worktrees, and takes it out of `projects.json`; it replies `{ deleted: false, blockers }` and changes nothing when the main clone or a worktree has uncommitted changes or unpushed commits, or a worktree has an open session.
`deleteProjectFolder` also refuses (with a code) a project Carrier did not make, a folder that is a link or is not inside the projects folder, the root, the home folder or one that holds it, the projects folder itself, and a folder that holds another project.

The sessions service owns the watched repos, the Behavior values and the roles of `engine.json` too: `setWatchedRepos { repos }`, `editBehavior { changes }`, `editRole { role, changes }`, `editRepoRole { repo, role, fields }` (`fields: null` removes the override), `editPersona { role, name, prompt }`, `editFailover { role, first, second }`, `setLeadReviewer { draft }` (`draft: null` turns it off) and `setOrchestratorProfile { name }`.
It also answers `editSkills`, `listSkills` and `createSkill` (below), under `skills`, `skillList` and `skillCreate`.
It owns the extra reviewers' three requests as well: `addExtraReviewer { draft }` (the draft has `name`, `type`, `identity`, `provider`, `model` and an optional `effort`; the key is derived from the name and never sent), `removeExtraReviewer { key }` and `setRepoExtraReviewers { repo, reviewers }` (`reviewers` is the repo's own list sent whole, a map from a key to `{ type, name, profile, provider, model, effort? }`; `{}` is none and `null` takes the repo's key out, so the global list applies).
It answers the ones that write `engine.json` with the engine stopped or running: the file is written, then the engine is asked to reload, and the reply is `{ saved, engine }` where `engine` is `applied`, `refused` (with a `reason`) or `notRunning`.
`editRole`, `editPersona` and `editFailover` take `"role": { "extraReviewer": "<key>" }` in place of a role name to change an extra reviewer by its key; `editRole` then also takes `name` and `type` in `changes`, and `editFailover` writes the reviewer's own `failover`.
The host answers the `extraReviewer` target of the three edits like the rest of them.
`editSkills` takes the same `role` (a role name, or `{ "extraReviewer": "<key>" }`) and `skills`, an object with the stages the role runs: `ship` and `fix` for the author, `review` and `publish` for the reviewer, each extra reviewer and the lead.
A stage with a name sets it (a leading `/` or `$` is dropped), `none` on `publish` writes `null` (no publish skill), `null` or an empty value clears it, and a stage left out is untouched.
The sessions service, like `setWatchedRepos`, answers `{ saved, engine }` with the engine stopped or running; see [Skills](configuration.md#skills) for what is written and the refusals.

`listSkills { role, fresh? }` is a read, not a write: it takes the same `role` and answers `{ harness, account, skills, approximate, at }`, the skills the harness lists for the account that role runs on (`harness` is `claude`, `codex` or `agy`; `account` is the account's display name, else its key; each skill has `name`, `description`, `origin` (`solve`, `own`, `plugin` or `claude.ai`) and `on`; `approximate` is true when the list was read from folders because the harness did not answer; `at` is when it was read, in ms).
The sessions service keeps an answer for 60 seconds per harness and account, and `"fresh": true` asks the harness again.
A role or key `engine.json` does not hold, or a provider that is not an account of `providers.json`, is refused with `config.problem` naming it.
`carrier config` sends it to the sessions service when one answers, printing `{ "ok": true, "data": { … } }`, and asks the harness itself when none does.

`createSkill { name, description, instructions }` makes a skill ([ADR 0066](adr/orchestration/0066-a-skill-created-in-the-app-lives-in-the-skill-home-the-engine-links-it-into-each-harness-and-the-name-is-checked-before-anything-is-written.md)): it writes `~/.agents/skills/<name>/SKILL.md` (the name and the description in its front matter, the instructions after it) through a temporary folder renamed into place, and makes a link to that folder in `<account>/skills` of every Claude Code account in `providers.json` and of `~/.claude`, and in `~/.gemini/skills` when a role uses Antigravity (its provider, or a failover step's, is an `agy` account); Codex reads the skill home and gets none.
The name must match `^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$` (a letter or digit first, then letters, digits, `_`, `.` or `-`, at most 64: no `/`, no `:`, no leading `.`, no trailing newline), the description is one line, and the instructions are not empty; a request that fails any of these is refused with `config.problem` (`name` with the kind `invalidName`, `description` with `invalid`, `instructions` with `empty`) and nothing is written. The socket also caps the size: a description of more than 1024 characters or instructions of more than 12000 is refused as `request.invalid` (the same refusal as a malformed request, before the engine acts on it), and nothing is written.
A name already taken in the skill home or in any folder a link would go in, a link that points nowhere included, is refused with the kind `exists` and the path, and nothing is overwritten; a skill that could not be written is `notWritten`.
The answer is `{ name, path, links }`, where each link is `{ harness, path, linked }` and, when it could not be made (a read-only folder), `linked: false` with `error`, the code of the failure: one link failing does not undo the skill nor the others, so ask `listSkills` with `"fresh": true` to see which accounts hold it.
`carrier config` sends it to the sessions service when one answers and writes in the home of the person who runs it when none does.

A reply that saved has `saved`, the part of the file it changed (`addProject` also says `added`, `removeProject` says `removed`).
For `engine.json` and `providers.json` it also has `engine`: `applied` when the running engine read the file again, `refused` (with its `reason` for `engine.json`, `engineReason` for `providers.json`: words, code and params) when it kept its settings and the file is saved all the same, and `notRunning` when no engine answers.

## What the engine does

- **Survives interruptions.** SQLite is the source of truth and labels are its mirror; technical failures are retried by a new execution that first verifies the real state (no duplicate PRs, comments or commits); `Ctrl+C` stops the agents but keeps sessions and work; a restart reconciles against GitHub before continuing.
- **Config.** A user JSON file merged over defaults, validated with Zod at startup and on each [reload](configuration.md#changing-the-config-while-carrier-runs) with one error per field; per-repo overrides for identity, agent option and persona; an epic is shared when author and reviewer resolve to the same account, derived from the roles, with no key for it.
- **Polling and queue.** FIFO across repos with pagination, rate-limit and outage handling; one instance per Carrier folder (an exclusive SQLite lock released by the OS on death).
- **Scheduler.** Atomic reservation, configurable concurrency, label management (`running`, `ready-for-test`, `needs-human` are created in each repo if missing).
- **Stages.** Ship, review and fix loops with a typed caller result (`completed`, `changes_requested`, `needs_human`) imported idempotently in a single transaction.
- **Failure handling.** Execution retries with session resume, per-execution timeouts (or `unlimited`), Forge authentication errors that stop only the affected profile, repos removed from config, and a stop rule when the final PR is merged or the epic is closed.
- **Agent runners.** Real adapters for the Claude, Codex and Antigravity (`agy`) CLIs (cloud models, or local ones from LM Studio or Ollama through Claude and Codex) as child processes (session id, resume, output capture, stop, orphan detection), with per-execution credentials and the bot's git identity.
- **Workspaces.** The engine has no clone of its own: it fetches in the project's folder (`projects.json`) and cuts each epic a worktree in `<folder>/engine/worktrees/epic-<n>/<repo>/`, plus a separate detached checkout for the reviewer in `<folder>/engine/reviews/`; the lanes of an epic are found with git, wherever they are.
- **Logging.** [`@ashulab/universal-logger`](https://github.com/AshuLab/universal-logger) to files, with token redaction, and 30-day retention of logs and sessions.

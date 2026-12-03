# Listing skills: do Codex's hooks run, and can Antigravity be asked

Date: 2026-12-03.
Versions: Codex 0.172.0, Antigravity (`agy`) 1.5.23, macOS.
Answers the two open questions of the [skills epic](../specs/skills-picked-from-what-the-harness-finds-and-created-in-the-app.md) and the last line of [ADR 0065](../adr/orchestration/0065-the-skills-a-person-can-pick-come-from-the-harness-itself-and-the-check-before-a-stage-reads-the-same-list.md).
Method: the real `codex app-server` in throwaway `CODEX_HOME` folders, and the real `agy` for its read-only commands.
The real `~/.codex` and `~/.carrier` were not touched.
The probes are in [the folder of this note](skill-listing-hooks-and-antigravity/).

- `codex-list-probe.mjs`: starts `codex app-server` on a throwaway `CODEX_HOME`, sends `initialize` and `skills/list` (with `HOOKS_LIST=1`, also `hooks/list`) and writes the replies (and stderr) to the output file; the hook's own log is checked separately.
- `codex-thread-control.mjs`: the positive control, same account, but it also opens a thread and starts a turn (`NO_TURN=1` skips the turn), to show the hook does run when a turn does.
- `agy-list-skills.sh`: runs `agy -p "/skills" --output-format json` in a cwd and prints the count and each skill's name and path; an optional second argument filters by name prefix (used for the scratch repo's test skills).

## Findings

- Codex: a hook declared in the account's config did **not** run while only `initialize` and `skills/list` were sent, so there is no setting to turn off and nothing to compare.
  It runs at the first `turn/start`, not at `thread/start`, and only when it is trusted.
  `app-server` needs no `--disable hooks` and no `-c` override to list.
- Antigravity: it **can** be asked. `agy -p "/skills" --output-format json` answers in about 2 seconds with exit 0, no model call and no conversation, and returns each skill with its name, description, path, origin and whether the model may invoke it.
  Its list is what `agy` loads, manifests and filters included, so its dot can be more than "cannot tell" when it is logged in.
  The epic's "Antigravity is always approximate" is wrong and the ADR, the spec and the glossary say so now.

## Codex: hooks while listing

Account: a `CODEX_HOME` folder with a `config.toml` that declares three command hooks (`SessionStart`, `UserPromptSubmit`, `Stop`), each `echo <event> >> hook-ran.log`, and one skill in `skills/spike-skill/SKILL.md`.
The hook feature is on by default (`codex features list`: `hooks stable true`).
`codex app-server` was started from an empty folder with that `CODEX_HOME`.

1. A hook in `config.toml` is **untrusted** until its hash is written under `[hooks.state."<key>"]` as `trusted_hash`.
   `hooks/list` shows the `key`, the `currentHash` and `trustStatus` (`untrusted`, `trusted`, `modified`, `managed`).
   An untrusted hook does not run even in a turn (checked), so the test needs a trusted one: the three hashes from `hooks/list` were appended to the config, and `hooks/list` then said `trusted` for all three.
2. Only `initialize` and `skills/list` sent (`codex-list-probe.mjs`, without `HOOKS_LIST`), 4 seconds of listening:
   `hook-ran.log` did not exist and no `hook/started` or `hook/completed` notification came.
   Sending `hooks/list` as well changed nothing.
   The reply to `skills/list` held 36 skills, `spike-skill` among them (scope `user`; the ones of `~/.agents/skills` are `user` too, since that folder does not move with `CODEX_HOME`, and the rest are `system`).
3. Positive control, same account (`codex-thread-control.mjs`): `thread/start` and then `turn/start` with the text `hi`.
   `hook-ran.log` held `sessionStart` and `userPromptSubmit`, and the stream had two `hook/started` and two `hook/completed` notifications; the turn then failed on the missing login, which does not matter here.
   With `NO_TURN=1` (a thread, no turn) the log was still absent: the hooks run at the first turn.
4. The same with the hooks in `<CODEX_HOME>/hooks.json` instead of `config.toml`: nothing at `skills/list`, `json-sessionStart` and `json-userPromptSubmit` at the turn.
5. An untrusted hook plus a turn: nothing ran.

Command that showed it, run in the folder of the probe, with the hook's log absent afterwards:

```
CODEX_HOME=<home> node codex-list-probe.mjs <home> <cwd> <out>   # initialize, initialized, skills/list
test -e hook-ran.log                                             # does not exist
```

So the second box of the ticket (the setting that stops it, and the list being the same) does not apply: the hook did not run.

What this does not show: a hook of a plugin, a project's `.codex/config.toml` (the Carrier folder is the cwd, and a project layer needs the folder trusted), and a managed hook, which `hooks/list` reports as `managed` and which was not tried.
A Codex that is not 0.172 may differ; the probe is small enough to run again.

## Antigravity: asking for the skills

### The command

`agy -p "/skills" --output-format json`, run from a folder that is not a repo, logged in, with `BROWSER` set to something inert:

- exit 0 in about 2 seconds, `status: "SUCCESS"`, `conversation_id: ""`, `num_turns: 0` and every token count 0: a slash command answered by the CLI, like `/usage` in [agent-usage-limit-signals](agent-usage-limit-signals.md).
- `--output-format text` prints one skill per line as `name<TAB>description`; `stream-json` prints a `command_result` event and then the `result`; `json` is the easiest, since it has the list as data.
- Do **not** add `--disable-slash-commands`: it sends `/skills` to the model, which answered with a prose list, started a real conversation and spent a turn (it was deleted with `agy conversations clean`).

One real reply, cut (71 skills on this machine):

```
{"conversation_id":"","status":"SUCCESS","response":"agent-browser\tBrowser automation CLI ...\n...",
 "num_turns":0,"usage":{"total_tokens":0},
 "command":{"name":"skills","data":{"skills":[
  {"name":"agent-browser","description":"Browser automation CLI for AI agents. ...",
   "path":"/Users/<me>/.gemini/config/skills/agent-browser/SKILL.md","builtin":false,"model_invocable":true},
  {"name":"chrome-devtools-plugin:chrome-devtools","plugin":"chrome-devtools-plugin",
   "path":"/Users/<me>/.gemini/config/plugins/chrome-devtools-plugin/skills/chrome-devtools/SKILL.md",
   "builtin":false,"model_invocable":true},
  {"name":"agy-customizations","path":"/Users/<me>/.gemini/antigravity-cli/builtin/skills/agy-customizations/SKILL.md",
   "builtin":true,"model_invocable":true},
  {"name":"swarm","path":".../antigravity-cli/builtin/skills/native_swarm/SKILL.md","builtin":true,"model_invocable":false}]}}}
```

The fields of a skill: `name`, `description`, `path`, `builtin`, `model_invocable`, and `plugin` for a plugin's.
A plugin's skill is named `<plugin>:<skill>`; a `..` can sit in the middle (`android-cli-plugin:..:android-cli`, a skill that lives in a plugin folder itself), so a reader must not assume two parts.
The origin comes from `path`: the folders below, `.../plugins/<plugin>/` for a plugin, `.../antigravity-cli/builtin/` (and `builtin: true`) for the ones that ship with `agy`.
`model_invocable: false` is a skill only the person can call (`swarm`), the counterpart of Codex's `enabled: false`.

### What it reads

From the machine, the documentation that ships in `~/.gemini/antigravity-cli/builtin/skills/agy-customizations/docs/` and the replies above:

| Source | Where | Seen in the reply |
| --- | --- | --- |
| Global folders | `~/.gemini/config/skills/`, `~/.gemini/skills/`, `~/.agents/skills/` | yes (12 and 20 skills here) |
| Global manifest | `~/.gemini/config/skills.json`, here one entry pointing at the Solve repo's `skills` folder | yes (17 skills from that folder) |
| Plugins | `~/.gemini/config/plugins/<plugin>/skills/`, from `agy plugin list --json` (`enabled`, `skills`) | yes |
| Built-ins | `~/.gemini/antigravity-cli/builtin/skills/` (it was `antigravity/builtin` in the 2026-11-23 note) | yes, `builtin: true` |
| Project | `<repo>/.agents/skills/` and `<repo>/.agents/skills.json` | yes, only when the cwd is in the repo |

Manifest and filters (`skills.json`: `entries[]` and `inherits[]`, each with `path`, `include_only` and `exclude`), tried with a manifest in a scratch repo:

- `path` relative to the repo root works, and so does an absolute path inside the repo.
- An absolute path **outside** the repo, in a repo manifest, loads nothing; the global manifest is where an outside path works (it is how the Solve skills got in).
- `include_only: ["keep-a"]` loaded only `keep-a` of the folder.
- `exclude: ["drop-c", "experimental-.*"]` dropped `drop-c` and **kept** `experimental-d`: a plain name is matched and the wildcard pattern the documentation shows was not, in 1.5.23.
- A skill added to a folder was in the next reply, with no cache to clear.

The list is of the cwd it runs in.
The same call from a folder that is not a repo returned one skill less than from the scratch repo (the repo's own), so asking from the Carrier folder, as the epic says, gives the global list.

### Whether its dot can be more than "cannot tell"

Yes, when `agy` is logged in: the reply is what the harness loads, including the filters, the manifests, the plugins that are on and the built-ins, which are the things a folder read could not see.
So `list` can treat Antigravity like Claude Code and Codex: a name the list does not hold is absent, not "cannot tell", and the list is approximate only when the call fails.
Two limits remain:

- It needs the login. Logged out (an empty `HOME`) it prints `Authentication required` on stderr and waits 60 seconds before `status: "ERROR"`, exit 1.
  The engine's 20-second timeout already covers it, and falls back to folders (approximate).
- There is no account folder: `HOME` is the only thing that moves `agy`'s config, and it also moves the login, so the list is always the one of the logged-in user.
  `configDir` stays refused for `agy`, as in [agent-usage-limit-signals](agent-usage-limit-signals.md), and the account of a role does not change what is listed.

`agy acp` (the Agent Client Protocol server) was tried as an alternative: `initialize` answers with no login, but `session/new`, the call that would carry a commands update, answers `Authentication required` without one, and it is a longer path for the same list, so it is not recommended.

Not tried: a plugin that is disabled (`agy plugin disable`) and what a name collision between two folders returns (the earlier note says the first found wins), since both would change the real `agy` configuration.

## What it means for the epic

1. `Skills.list` for Antigravity runs `agy -p "/skills" --output-format json` from the Carrier folder, reads `command.data.skills`, keeps the ones with `model_invocable: true` as on and the others as off, and takes the origin from `plugin`, `builtin` and `path`.
   It falls back to folders, marked approximate, when the call fails, is not logged in or takes more than 20 seconds.
2. Codex needs nothing against hooks, and no hook-related flag has to be passed.
3. The glossary, the ADR and the spec were corrected in the same change; the tickets that build `list` and the check should read them, not the first drafts.
4. The integration test of `Skills.list` for Antigravity belongs with the real-tool tests, gated like the Claude and Codex ones, since it needs a login.

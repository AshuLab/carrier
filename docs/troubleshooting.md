# Troubleshooting

First step for almost everything: `carrier doctor` (it reads `~/.carrier/engine.json`; pass `--config <file>` for another).

## When a session cannot start

In the macOS app, the New session box says why a session cannot start and offers the fix.
It checks `git`, `gh` and the `claude` and `codex` CLIs and their logins.

| Symptom | Look at | Usual cause and what to do |
|---------|---------|----------------------------|
| A session fails right after the first message | The agent chip in the New session box | `signed out`: press its button (`claude auth login` or `codex login` in Terminal). `not installed`: install the CLI from its installation page. |
| My GitHub repositories do not load, or cloning is off | The workspace sheet, where the repositories would be | `gh` signed out: press `gh auth login`. Not installed: install `gh` from its page. |
| New worktree is off | The sentence under the box says `git is missing` | Press `xcode-select --install`. |
| The engine does not start | Settings > Server | `carrier` not found: run `brew install ashulab/tap/carrier` in a terminal, or choose one with “Use another…” under Programs. Fleet not set up (no `engine.json`): open Fleet in the app and use Set up Fleet, or run `carrier init`. Otherwise run `carrier doctor` and read the failing checks and their fix text. |

`carrier doctor` checks the engine's setup in a terminal; `carrier doctor --json` prints its checks as one JSON array (`{ name, status, detail?, fix?, repo?, profiles?, role?, skill? }`, `status` being `ok`, `warn` or `fail`; the checks about one repo, the token each identity can mint, the read and the Solve labels, also carry `repo` and `profiles`, the names under `config.profiles` they stand for, and the check of a skill a role invokes also carries `role` and `skill`) and exits 1 when any fails.

Where to look: the panel in the terminal shows each epic's stage, its history, round and reason (for a Carrier started with `carrier start`, `carrier status` prints it once and `carrier watch` follows it). `<folder>/engine/logs/orchestrator.log` has the process log and `<folder>/engine/logs/executions/<id>/` the full output of each agent run (`<folder>` is the Carrier folder: `~/.carrier`, or `CARRIER_HOME`). A detached Carrier writes what it prints to `<folder>/engine/logs/start.log`, replaced at each start (the macOS app's start uses `app-start.log`). None contains tokens. In the panel, select an epic with `↑`/`↓` and press `l` to read what its agent is doing, without leaving it; `?` lists the keys.

## When a call does not work

| Symptom | Look at | Usual cause and what to do |
|---------|---------|----------------------------|
| "No provider on this Mac can take it" | Settings > Providers | A call needs a Claude or Codex account on this Mac: add one. The other agents cannot take calls. |
| It does not hear you | Settings > Permissions, then Settings > Audio | Allow the microphone, and use Test the microphone to see which one listens. |
| It hears itself or cuts by itself | Settings > Audio | Echo or noise reaches the microphone: use headphones, or pick another microphone. |
| A model cannot be loaded | Settings > Calls > Voice and models | Its row says why: press Retry. If it goes on, delete the model and download it again; one that hears is deleted in Settings > Dictation, after dictation uses another. |
| An old call is not in the history | Settings > Calls > History | It reached the age of Delete calls after (30 days at first) and was deleted. Choose a longer one, or Never, for the next ones. |

More in [calls](macos/calls.md).

## Installing and updating with Homebrew

### macOS will not open the app

A release of Carrier is signed with a Developer ID and notarized, so macOS opens it with no dialog ([ADR 0087](adr/app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md)); if it says it cannot open or verify `Carrier.app` anyway, check first that the disk image is from the Release page and not damaged (`codesign --verify --deep --strict /Applications/Carrier.app` and `spctl -a -vv /Applications/Carrier.app` should both pass), and that the Mac can reach Apple, which Gatekeeper asks the first time.
A release from before notarization ([ADR 0017](adr/release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md)) and an app you built yourself are signed ad hoc and keep the quarantine attribute from a download (the cask clears it for the first ones): clear it by hand and open it again:

```bash
xattr -dr com.apple.quarantine /Applications/Carrier.app
```

The app needs a Mac on macOS 26 or later, Apple Silicon or Intel; the cask refuses to install on an older macOS and picks the disk image of the Mac's own architecture.

### Homebrew refuses the formula because the tap is not trusted

Homebrew 7 loads the code of a tap that is not its own only once you trust it. `brew install ashulab/tap/carrier` (the full name) trusts just that formula. If you installed or upgraded by the short name (`brew install carrier`) and Homebrew refuses it as untrusted, use the full name, or trust the formula once:

```bash
brew trust --formula ashulab/tap/carrier
```

### The app asks to update `carrier` or itself

The app and `carrier` are two things `brew upgrade` can move at different moments. When their sockets speak different protocols the app says which one is behind and does not connect to that sessions service or engine:

- "The carrier that is running is older than this app": run `brew upgrade carrier` in Terminal if you have not, then `carrier stop` and `carrier chat --stop` (they also stop a Carrier that was left running from before the upgrade), and restart Carrier.
- "This app is older than carrier": the app updates itself; if it has not, run `brew upgrade --cask carrier` in Terminal, then open the app again.

Running both (`brew upgrade carrier` and `brew upgrade --cask carrier`) leaves them at the same release.

### The app never shows an update

The app checks by itself (Sparkle, once a day, and in the background each time it opens) and asks before it installs ([how the update works](releasing.md#2-what-the-installed-app-does)). If a new release does not arrive:

- **The release is not out yet.** The feed is `https://github.com/AshuLab/carrier/releases/latest/download/appcast.xml` and it moves to a version only when its release is published, the last step of a release; a run that stopped in the middle leaves a draft and the feed on the previous version. `gh release list --repo AshuLab/carrier` shows a `Draft`, and `curl -sIL` on the feed shows which version it serves. Finishing the run publishes it ([releasing](releasing.md#what-a-run-that-stops-leaves-and-how-to-finish-it)). For about ten seconds after a release is published the feed may answer 404.
- **The app does not check.** The two choices (check by itself, install by itself) are Sparkle's own preferences and Settings has no page for them yet. `defaults read dev.ashulab.carrier SUEnableAutomaticChecks` printing `0` means checking was turned off; `defaults delete dev.ashulab.carrier SUEnableAutomaticChecks` goes back to the default, on. A build with no feed (run with `swift run`, or under `--fixture`) never checks.
- **The app is older than the first release with Sparkle,** which cannot update itself: run `brew upgrade --cask carrier` once, and from then on it moves by itself.
- **The update was refused.** `log show --last 1h --predicate 'subsystem == "org.sparkle-project.Sparkle"'` says why. "The update is improperly signed" means the disk image was not signed with the key inside the installed app (see "The update key was lost" below). The line "Code signature of the new version doesn't match the old version" appears at the Error level on every update of an ad hoc app and is not a failure.
- **This Mac is not supported by the release:** the app needs macOS 26 or later. An Intel Mac gets its own build (`Carrier-X.Y.Z-intel.dmg`, updated from `appcast-intel.xml`), and cannot run macOS 27.

### Carrier could not be updated after the app updated

After Sparkle replaces the app, the app finds the installed `carrier` older than itself and upgrades it with Homebrew (`brew update`, then `brew upgrade --formula ashulab/tap/carrier`). When that fails, the Sessions home and the Sessions section of the sidebar show **"Carrier could not be updated"** with the reason: "Homebrew was not found at /opt/homebrew/bin/brew", or "`brew update` failed" / "`brew upgrade` failed, so the app kept the Carrier it has" followed by the last lines of Homebrew's output. Nothing was changed: the old `carrier`, sessions service and engine keep working with the new app, and the app tries again the next time it opens.

The whole output is in `<folder>/engine/logs/app-upgrade.log` (`<folder>` is the Carrier folder, `~/.carrier` or `CARRIER_HOME`); each job replaces the previous log. The usual causes:

- **No network.** Connect and open the app again, or run `brew update && brew upgrade --formula ashulab/tap/carrier` in Terminal.
- **Another `brew update` or `brew upgrade` is running** and holds Homebrew's lock. Wait for it, then open the app again.
- **The formula is pinned.** Homebrew skips a pinned formula, so there may be no notice at all and `carrier --version` stays old. `brew list --pinned` lists `carrier`; `brew unpin carrier` and upgrade.
- **Homebrew is not in its default folder.** The app only runs the `brew` of its own architecture's default folder (`/opt/homebrew/bin/brew` on Apple Silicon, `/usr/local/bin/brew` on Intel); upgrade in Terminal with your own.

### The engine or the sessions service is still on the old version after an update

The app replaces them only when doing so loses nothing:

- **The sessions service** is replaced when no session is working or waiting for an approval. Otherwise the Sessions home says "The sessions service is older than Carrier"; restart it when the session finishes: `carrier chat --stop`, and the next new session starts the installed one.
- **The engine** is replaced only if it was running, and once it has no execution in flight. While it waits the app pauses intake, so the panel and the app show it paused; when the last execution ends the app stops it, starts the installed `carrier` and pauses it again if you had paused it. An engine you had stopped stays stopped: start it with `carrier start`. If the app was quit during the wait, intake stays paused: `carrier resume`, then `carrier stop` and `carrier start` to move to the new version.
- If the upgrade itself failed (the section above), neither is touched.

`carrier --version` prints the installed version; a process started before the upgrade runs the old one until it is restarted.

- **A sessions service that will not start after going back to an older `carrier`** names `idleCloseMinutes` (or `worktreeStart`) as an unrecognized key of `sessions.json`: the file is strict and the older version does not know what a newer one wrote. Remove that key from `<folder>/sessions.json`, or upgrade `carrier` again.

### The update key was lost

Each release's zip is signed with the update key. If its private half is lost, the next release cannot be signed with the key the installed apps trust, so Sparkle refuses it as improperly signed; the apps keep working but stop updating, and the key cannot be rotated with an ad hoc signature ([releasing, the update key](releasing.md#4-the-update-key)). The owner makes a new pair, puts its public half in `macos/update-key.pub`, sets the repository secret `SPARKLE_PRIVATE_KEY` and cuts a release. People who already have Carrier then run `brew reinstall --cask carrier`, which brings a zip with the new public key; only those who run it are updated again, and their Carrier folder is left alone.

## A running epic does not move

A running epic whose agent is gone and that nothing is scheduled to move (its last execution ended and the engine lost the follow-up, or its stage was claimed and never launched) does not need a person.
At every check the engine continues it from where it was, with the same guards as a launch: it never starts a second agent while one is alive, a launch is in flight, a retry is in flight or a reload has parked the epic.
Each recovery is an event of the epic, `recovered`, with its stage and its number.
After three recoveries in a row the next check stops the epic in `engine_error`: the count starts again when an execution of the epic ends or its stage changes, so an epic that makes progress never reaches it.
Resume it from there like any stopped epic.

To not wait for the next check, run `carrier recover <owner/name>#<issue>`: it asks the engine to continue that one epic now, with the same guards, and refuses with its reason when the epic is not running, an agent of it is alive, Carrier is still recovering its epics at start, or the epic is in a state a recovery does not move.
The event it leaves is also `recovered`, with `by: command` instead of a number.

## An epic stopped on its quota wakes up

An epic that ran out of usage with no failover option left stops in needs-human with the kind `usage_limit`, and stays there until you resume it.
With `limits.autoResume` set to `true` (it is off by default, because resuming spends credits with nobody watching) the engine reads, from the quota check `carrier usage` uses, when the exhausted window comes back, keeps it as `resumeAt` and says so in the reason, the panel and `carrier status`; each schedule is an event of the epic, `auto_resume_scheduled`.
At the first check after that time the engine reads the quota again, without its cache, and resumes the epic only when the window is below 100%: from the stage where it stopped, with its round, pull request, worktree and session, on the option that came back, through the queue and taking a slot like any epic.
If the window is still full, or the check fails or is rate limited, the epic waits for the next check and nothing is guessed; each wake-up is an event, `auto_resumed`.
It does not resume when the wait is longer than `limits.autoResumeMaxHours` (12 by default, so a 5-hour window is covered and a weekly one is not), when the check gives no time, with the engine paused or with `limits.autoResume` turned off; the reason says why, and you resume it yourself.
A time that passes with the window still full is replaced by the new one; a full window with no time, or a check that cannot answer for an hour, ends the wait.
An epic resumes by itself at most three times in a row, and the stop after the third stays in needs-human: the count starts again when one of its executions ends with anything but a usage limit.
Resuming it yourself before the time clears `resumeAt`, and the wake-up does not run a second time.
A stage wake-up (review or fix) whose pull request is not open any more, or whose head is not the one Carrier saved, does not go on: the epic stops waiting, the reason says why it will not resume by itself, and you resume it yourself.
Turn it on in the `limits` of the configuration ([configuration](configuration.md)).

## An epic is ready for test with observations nobody answered

When a review approves with observations, the author answers them in one pass before the epic is ready for test.
That pass happens once per epic, and only when the round is not the last one the epic's cap allows.
An epic that reaches ready for test with observations left says how many and why, in the panel, in `carrier status` and in the app's epic reply (`unansweredObservations`: `count` and `reason`).
`already_taken`: the one pass was already used, so the observations of a later review (for example after the pass moved the head) are left.
`last_round`: the review was the last round the epic's cap allows (`maxReviews`, or what a resume granted), so no pass could run.
Nothing is stopped and Carrier does nothing more about them: read the observations in the epic's last round and decide whether they matter before you merge.

## An epic waits before it retries

A technical failure of an execution is retried up to `limits.maxExecutionRetries` times, and how long the retry waits depends on the failure.
An `api_error` (the service overloaded or down, a 5xx, a network error) waits 30 seconds before the first retry, 2 minutes before the second and 10 minutes before the third and any later one.
A failure of any other kind, such as a process that was killed or crashed, is retried at once.
The wait is by the kind of the failure that just ended and its position among the epic's failures of this attempt, so an `api_error` that follows a crash is the second failure and waits 2 minutes.
`carrier status`, the panel and the app's snapshot (`retryAt`) show when a waiting retry starts, and the wait is not counted as a retry until it starts.
The wait is a time saved with the epic, not a sleep: stopping Carrier does not wait for it, and a retry that came due while Carrier was stopped starts at the first check after it starts again.

## An epic ends in `carrier:status:needs-human`

The reason is in the panel and the logs. Carrier stops the epic and leaves everything as it was (sessions, worktrees, uncommitted work); the others keep going. Common reasons:

| Reason | What happened | What to do |
|--------|---------------|------------|
| `inconclusive review: ...` or any reason written by an agent | The agent decided it needs a person. | Read the reason, decide, finish the work on the PR yourself. |
| `ran out of ship retries (N attempts): ...` | The last of N technical failures, quoted with its kind and message: `the agent process ended with an error (crashed: exit code 1)`, or `the agent ended with an invalid result (invalid_result: ...)`. | Look at the execution logs. Usually auth, network or CLI trouble. |
| `... (invalid_result: no result file was written)` | `invalid_result`: the agent ended and the file it was told to write its result to does not exist. The message of a file that exists but is wrong says what is wrong with it instead. | Read the end of the execution's `stdout.log` to see why the agent stopped before writing it. |
| `... the agent process ended with an error (killed: SIGKILL)` | `killed`: a signal from outside Carrier ended the agent's process (Carrier's own stops and timeouts are not this); the detail is the signal. Often the system killing it for memory (`Exit code 137` in the agent's own commands). | Look at the host memory and load the execution row records (`hostFreeMemMb`, `hostLoad`; on macOS free memory understates what is available), and at what else ran at that time. |
| `the ship execution ran out of usage on option NAME: ...` | `usage_limit`: the agent ended on its usage limit (Claude's API status 429, or Codex's or Antigravity's own message); the detail is what the agent printed, with the time it resets. The epic stops in needs-human at once (kind `usage_limit`), naming the option that ran out, and no retry is spent. | Wait for the reset time in the reason, then Resume the epic, or `carrier restart` it on another option. With `limits.autoResume` on, the reason also says when the exhausted window comes back (read from the quota check of the account that ran out, the earliest over the options tried when the epic had failover) and the panel and `carrier status` show when it resumes; the epic then resumes by itself (see [An epic stopped on its quota wakes up](#an-epic-stopped-on-its-quota-wakes-up)), and with no time from the check the reason says so. |
| `the ship execution ran out of usage on option NAME: usage_not_included ...` | `usage_limit`: Codex answered that the account has no Codex access at all (a ChatGPT plan without it), which is not a limit that resets, so the reason has no reset time. Carrier treats it as a usage limit so it stops retrying and fails over to another option; with no option left the epic stops in needs-human. A Codex message that does not start with `usage_not_included` or another known quota prefix is an `api_error`, not a usage limit. | Add Codex to the plan (the message says how) or `carrier restart` the epic on another option. Waiting does not help. |
| `... (usage_limit: ...)` or `... (api_error: ...)` on an agent that ended with exit code 0 | The agent printed an error and exited 0, and left no valid result file, so Carrier counts it as the failure it printed (a usage limit goes to failover) and no longer as a success. An error the agent printed and recovered from, with a valid result file written, is still a success. | Read the error in the execution's `stdout.log`, as for the same kind with a nonzero exit. |
| One redacted line with the error of the engine, for example `Cannot read properties of undefined` | `engine_error`: an unexpected error of the engine itself hit this epic while it settled a result, retried or failed over, or the poll recovered it three times in a row and it was still stuck. Only this epic stops, and the others keep going; the log of the engine has the stack, and an execution that was running ends failed. | Resume the epic. If it stops the same way again, the line and the engine's log are what to report. |
| `the skill NAME (skills.KEY) is not installed for the ROLE: ...` | `skill_missing`: a skill you named in `skills`, or one of triage or refine (an older Solve lacks them), is absent for the harness and account of that role, checked before the epic started, resumed or changed option, so no agent run was spent and nothing was retried. The reason names the skill and the role: the harness lists the skills of the account it runs on, and this one is not on the list (where Carrier asks is under [Start-up errors](#start-up-errors)). A skill that exists only inside one repo is not on that list, so it stops the epic too. Any other skill that is Solve's default never stops an epic, and neither does a check that could not tell. | Install the skill for that account (a folder under its `skills`, or a plugin) so it is global, or name another one in `skills`, then Resume the epic. `carrier doctor` shows the same answer per role. |
| `no reviewer gave a verdict in review N · reviewer: ... · seguridad-api: ...` | `reviewers_failed`: every reviewer of a round with several (`agents.extraReviewers`) ended with no verdict, and the reason names each one with why (the mandatory reviewer as `reviewer`, each extra reviewer by its key in `agents.extraReviewers`). A reviewer gives no verdict when it answers `needs_human` (the reason is its own words), when it fails technically and its retries and failover steps are out (`ran out of review retries ...`), when it runs out of usage with no failover step left (`ran out of usage on option NAME ...`), or, for an extra reviewer only, when a skill you named for it is not installed (`the skill NAME (skills.review.review) is not installed for the seguridad-api ...`). One verdict out of the reviewers is enough for the round to count, so this stop only happens when there is none. When every one of them ran out of usage the epic stops in `usage_limit` instead, and wakes by itself when the last of their windows comes back. An epic with one reviewer never stops in it: it stops with the kind of that one failure. | Read why each reviewer gave none, fix that (the account, the skill, the model, the option), then Resume the epic. It does not wake by itself. |
| `the lead reviewer cannot conclude: ...` | `agent_needs_human`: the lead reviewer answered that it cannot conclude, and its own words follow. It does not retry. | Read what it says, settle it on the pull request, then Resume the epic. A resume at `review` or `fix` starts the lead's exchange over. |
| `ran out of lead retries (N attempts): ...` | `retries_exhausted`: the lead's executions failed technically in a row, with the waits and the limit (`limits.maxExecutionRetries`) of any other execution, counted for the lead alone. Failures of the reviewers do not count against it. | Read the detail, fix what it names (the account, the network, the harness), then Resume the epic. |
| `the lead execution ran out of usage on option NAME ...` | `usage_limit`: the lead ran out of usage and no step of its failover is left. The lead moves through `failover.roles.leadReviewer`, or `failover.roles.reviewer` when it declares none. With `limits.autoResume` on and a time the provider gave, the epic resumes by itself at the lead's stage, with its lead round kept and no review round repeated. | Wait for the time in the reason, or `carrier restart <repo>#<issue> --lead <option>`. |
| `the lead reviewer still asked for changes in each of its N reviews (limits.maxLeadRounds): ...` | `lead_limit`: the lead reviewer asked for changes in each of the `limits.maxLeadRounds` reviews of its exchange with the author (the author fixed the lead's blockers between them and only the lead reviewed again), and its last blockers are in the reason. The lead's rounds do not count toward `limits.maxReviews`. | Read the lead's blockers on the pull request, finish the work yourself or raise `limits.maxLeadRounds`, then Resume the epic. A resume at `review` or `fix` (`carrier restart --from`) starts the lead's exchange over, so the lead gets its rounds again once the reviewers agree, and a resume at `fix` hands the author the lead's latest blockers. |
| `... (api_error: HTTP N: ...)` | `api_error`: Claude ended on an API error with status N (not the 401 that is an authentication error, not the usage limit); the detail is the status and the message the agent printed. | Read the message; a 5xx is usually Anthropic's side, so Resume the epic later. |
| `... (crashed: exit code N)` | `crashed`: the agent's process exited with a nonzero code and no signal. | Read the end of the execution's `stdout.log` for what it printed before exiting. |
| `... (spawn_error: ...)` | `spawn_error`: the agent's binary could not start, or its command could not be built. | Check that the harness binary (`claude`, `codex` or `agy`) is installed and on the `PATH` of the machine that runs Carrier; `carrier doctor` checks the setup. |
| `... the agent session is not available` | `session_lost`: the harness no longer has the session Carrier tried to resume. Carrier starts a new one with the context rebuilt from SQLite and GitHub; it shows here only if the retries ran out. | Look at why it failed after the rebuild, in the execution's logs; the execution row keeps the kind. |
| `ran out of ship retries ...` quoting a problem with the result file | `invalid_result`: the agent ended without a complete, valid result file; the detail is the validation message. The stage does not advance and the execution is retried. | Read the message and the execution's `stdout.log` to see what the agent wrote or why it stopped before writing. |
| `... (unknown)` or `... (unknown: ...)` | `unknown`: the process failed and nothing else explains it (for example it ended without an exit code); the text has no detail when the runner gave none. | Read the execution's logs; the row has the exit code, signal, host memory and load. |
| `the ship execution exceeded the time limit of 4 h (limits.maxExecutionHours) · ...` | `timeout`: one execution went past `limits.maxExecutionHours`, and the reason names the value it ran with. Not retried; the execution has the kind and no error text, and the session and the worktree are kept. | Look at what it was doing; raise the limit or use `"unlimited"`, then Resume the epic: the new limit applies to the next execution. |
| `ran out of ship retries (N attempts): ... · limits.idleMinutes ended it: raise it or remove it` | `killed`: the process wrote nothing for `limits.idleMinutes` and Carrier killed it; the quoted detail says how many seconds of silence. It is retried like any technical failure, and this is the last of those retries. | Look at what the agent was waiting on, or raise or remove `limits.idleMinutes`, then Resume the epic. |
| `the provider answered the ship execution on option NAME with a server error, not a usage limit · ...` | An `api_error` with an HTTP 5xx status (the detail has it) on an epic with failover and no step left. It is the provider's outage and not a quota, so the reason has no reset time and the epic does not resume by itself, even with `limits.autoResume` on. The epic stops in needs-human with the kind `usage_limit`. | Wait for the provider, then Resume the epic, or `carrier restart` it on another option. |
| `review limit: review N of M still has requested changes` | `review_limit`: the reviewer still asked for changes in the last review it was allowed (`limits.maxReviews`, or the rounds a resume granted). | Decide in the app ([deciding a disagreement](macos/epics.md#deciding-a-disagreement)), or read the open findings on the PR and Resume the epic. |
| `PR #N is not open`, a PR that references another epic | The PR does not match what Carrier expected. Repeating would not fix it. | Check the PR and its commits. |
| `the head of PR #N changed during the review 3 times in a row` | `pr_invalid`: someone kept pushing to the pull request while its review ran. When the head moves during a review, Carrier sets that verdict aside (it judged a commit that is not the head any more), reviews again on the new head and counts no round, and it does so at most twice in a row (each repeat is a `review_repeated` event of the epic, with the old and the new head, and a note in the review's events). A third move stops the epic instead of spending more agent runs. | Let the pushes settle, then Resume the epic. |
| `triage left a decision for a person: ...` | `triage_human`: triage found something only a person can decide, and its comment on the issue says what. | Answer it in the app ([answering an agent](macos/epics.md#answering-an-agent)), or reply on the issue and then put `carrier:triage` back (`labels.triage`) or Resume it. `ready` alone does not restart it. |
| `triage ended without leaving a route on the issue`, or the same with `refine` | `agent_needs_human`: the agent said it was done and left none of the labels Carrier reads. | Read its comments on the issue and that Solve's labels exist in the repo (`carrier doctor`), then put `carrier:triage` back. |
| a reason saying the spec, an ADR or the glossary is missing | The epic refers to files that are not on the remote (they only exist in someone's working copy). | Commit them as the first commit of the epic branch (or merge them into the base branch), push, then put the `ready` label back (`solve:ready` unless `labels.ready` names another). |
| `could not prepare the workspace: ...` | Clone, checkout or worktree failed. | Check disk, git credentials, the project's folder and the epic's worktree (`<folder>/engine/worktrees/epic-<n>`). |
| `could not prepare the workspace: the saved workspace <path> does not exist` | `workspace`: a fix (also one a resume or a recovery reaches) found that the worktree saved for the epic is gone from the disk. No agent started and no retry was spent. | Restore the worktree at that path, or restart the epic from `ship` (`carrier restart <owner/name>#<issue>` without `--from`), which reads the worktree back. |
| `could not find the worktree for branch B in the clone of R` | `workspace`: after ship, `git worktree list` does not show the epic's branch. Stops at once. | Check that `git worktree list` in the project's folder shows the branch in a worktree, then resume the epic. |
| `the branch B is checked out in the project's folder F, where an epic cannot work: ...` | `workspace`: after ship, the project's own folder has the epic's branch checked out, and an epic never works there. Stops at once. | Switch that folder to another branch (`git switch -`), then resume the epic. |
| `could not list the worktrees of the clone of R after 4 attempts: ...` | `workspace`: `git worktree list` failed after ship. Carrier settled the result again at the next three checks before stopping. | Read the message (disk, permissions, a damaged clone), fix it and resume the epic. |
| `authentication error for profile X: <message>` | `auth`: a second authentication signal of profile X, with the message of the agent's error (redacted) as the detail. The first signal of a profile is a technical failure of that execution: it is retried at once, spends one of the epic's retries and stops nothing else. The second one, in that retry or in another epic of the profile, stops every running epic that uses the profile in any role (author, reviewer, an extra reviewer or the lead reviewer) and all the running executions of those epics, and an epic that uses it in several roles stops once, with one reason. An execution of the profile that ends with no authentication signal forgets the first one, and so does a restart of Carrier. On `agy` the plain text `Authentication required` counts only on stderr, so a tool that prints it does not set the signal. | Read the message: log the agent in again (`claude /login`, `codex login`, `agy`), or for Forge `agent-forge token --agent <name>` from a clone of the repo; fix the App, key or installation. Then Resume the epics. |
| `authentication error for profile X` | `auth`: no GitHub token could be minted for that profile, so the run did not start; it counts as an authentication signal like any other. | `agent-forge token --agent <name>` from a clone of the repo; fix the App, key or installation. |

**To continue an epic that is in `needs-human`:** a question or a disagreement can be answered or decided in the macOS app ([answering an agent](macos/epics.md#answering-an-agent)), which resumes the epic.
Otherwise fix what the reason says (outside Carrier), then use **Resume** on the epic in the macOS app, or `carrier restart <owner/name>#<issue>` in a terminal (add `--author <option>` or `--reviewer <option>` to run a role on another agent option, and `--extra-reviewer-option "<key>=<option>"` for an extra reviewer by its key, as the reason names it: the same option continues its session, another one starts a new session in the same worktree and pull request).
Underneath, Carrier does what you can do by hand: it puts the `ready` label (`solve:ready` by default) back on the issue and checks at once (`c` in the panel does the check), so the epic is queued again and starts from `ship`, which reuses the epic's worktree and its PR; the review rounds start over.
To keep the round instead, `carrier restart <owner/name>#<issue> --from review` (or `--from fix`) starts at that stage with the round, pull request, worktree and blockers the epic had; Carrier refuses it when the pull request is not open or its head is not the one it saved, and then `--from ship` is the way.
An epic that stopped on `review_limit` gets more rounds that way, counted from the round it is at: `limits.maxReviews` of them, or `--extra-rounds K` of them (it stops again with `review_limit` when they are used).
An issue that stopped in triage or refine can also be answered outside the app in two steps: reply on the issue, then Resume it, `carrier restart` it with no `--from`, or put `carrier:triage` back yourself; it goes on from that stage.
Without the app or the command, put the label back yourself and wait for the next check.
Without that label the epic stays stopped, even across restarts.
Nothing checks that the cause is fixed: if it is not, the epic stops again with the new reason.
If the app says the epic did not restart, the label is on and the next check takes it.

## A new session does not start

Choosing a folder, a repository or a project in New session changes nothing on your Mac. The session is prepared when you send the first message: the conversation shows the steps it needs (clone or fetch, project, worktree, checkout, agent, message), each running, done or failed; when the agent answers they stay in the conversation as one folded line, "Prepared the session" with how long it took, which opens to the same rows. A step that fails stops there and the session stays in the sidebar with the reason in words and your message kept. Press **Try again** to repeat the steps that did not finish (a clone, fetch, project folder or worktree already made is reused). **Cancel** while it runs stops the step, deletes the session and its worktree, and puts what you chose and typed back in the draft. A clone that already finished stays in the projects folder.

- **The checkout step fails with `The folder has N uncommitted files, so its branch was not changed to <branch>`.** You picked a branch for a folder that already existed and has uncommitted changes, and Carrier never takes the branch from under unsaved work. Commit, stash or discard the changes in that folder (or use a worktree instead, which never touches it), then press Try again.
- **The clone or fetch step fails.** The reason says whether the repository was not found or not visible to your `gh` login, `gh` is missing or signed out, there is no network, or it took longer than ten minutes. Fix that (`gh auth login` in a terminal) and press Try again.
- **The app says the host is older and to restart it.** The sessions service that is running does not know how to prepare a plan, and the app sends nothing to it. The app replaces an old host on its own when no session is working; otherwise wait for the session to finish, or stop the host with `carrier chat --stop` (the app starts a new one when you open New session).
- **The session says a step failed as interrupted (`Carrier stopped while this step was running`).** The sessions service stopped in the middle of the step. Press Try again.

## An archived session is kept and not deleted

In the macOS app the Archive page says "Kept because its worktree has unsaved work" under the session. The clock never deletes a session whose worktree has uncommitted changes or commits that exist nowhere else, so it stays archived, however old, until its worktree is clean or you act (see [The session clock](configuration.md#the-session-clock)). A worktree that git could not read is left alone too, with the failure in `<folder>/sessions/logs/sessions-host.log`, and tried again an hour later. The clones in the projects folder are never deleted.

To get rid of it, open the Archive page, hover the row and press Delete: the app first lists what would be lost ("3 uncommitted files and 2 commits that exist nowhere else will be removed with its worktree"), and nothing is deleted until you confirm. To keep the work, press Resume and commit and push it from the session's worktree; once nothing in it is unsaved, the session is archived and deleted by the clock again in time. Without the app, `carrier chat --delete <id>` deletes it at once with no question (`carrier chat --list --archived` shows the ids).

## A session's worktree folder is gone

The sessions service removes the folder of a session's worktree once its pull request is merged, or once the session is archived and untouched for 14 days (`worktreeCleanup` in `sessions.json`).
The branch and the session stay, and resuming the session brings the folder back without its dependencies.
The whole folder is removed, including every file git ignores: build output and dependencies, but also a local `.env` or config kept inside the worktree, which is not in the branch and does not come back.
Copy such a file out of the worktree, or turn the cleanup off with `"afterPrMerged": false` and `"afterInactiveDays": "never"` (see [The session clock](configuration.md#the-session-clock)).
To get one back on its own, give the project a `newWorktree` action: those run again every time the folder comes back, so an action like `cp "$CARRIER_PROJECT/.env" .` puts the file in again.
An action with no `onFail` only warns when it fails and the session goes on without the file; with `"onFail": "stop"` the open is refused, the folder stays, and the next open goes on from the action that failed.
A folder is kept when it has uncommitted or untracked files, files git is told not to show (`--assume-unchanged`, `--skip-worktree`), an initialised submodule (even with no edits), a detached HEAD, or a commit that only the worktree's own reflog holds; `<folder>/sessions/logs/sessions-host.log` says which and why.
A HEAD on another branch does not keep it: that branch lives in the clone and stays.
Removing a big folder can take up to three minutes, during which resuming that session waits and stopping the host can wait too.

A removal killed halfway (power loss, `SIGKILL`) can leave a half-removed folder, with no `.git` or with a `.git` that points nowhere.
Carrier does not delete such a folder by itself, as it cannot tell leftovers from work: the log says `kept a worktree folder git cannot read` on every pass.
To clear it, check nothing in it matters, then run `git -C <the project's clone> worktree prune` and remove the folder (`rm -rf <folder>/sessions/worktrees/<owner>/<repo>/<name>`).
The session and its branch stay, and the next message brings a fresh folder back.

## Start-up errors

- **`Invalid config <file>:` + fields.** Fix each listed field. `carrier schema` shows what is allowed.
- **`Another carrier instance is already running on <folder>/engine/state`.** One instance per Carrier folder. Stop the other one (`carrier stop`, or Ctrl+C where it runs). If none is running the lock is released by the OS when a process dies, so this message is real: look for the process (`pgrep -fl carrier`: under the app's or the formula's executable every process is `carrier`, and the engine is the one whose arguments are `--config <file>`; under Node the engine is `carrier-engine` and the sessions service `carrier-sessions-host`).
- **`carrier start` says `Carrier exited before it was ready` or `did not answer within 15 seconds`.** It prints the end of `start.log`: that is the start-up error, so read it against this list. `carrier status` says whether something runs after all.
- **`carrier status`, `watch`, `stop`... say Carrier is not running (exit 1) but it is.** They look for the control socket in `<folder>/engine/state/` of the Carrier folder they run with: run them with the same `CARRIER_HOME` the Carrier was started with (`--config` only chooses the config file, never the folder). Exit 2 means the socket speaks another protocol (a Carrier of another version).
- **`carrier failed to start: GitHub answered HTTP 404`.** The orchestrator's identity cannot see a repo in `repos`: wrong name, or the bot is not installed on that owner. `carrier doctor` names the repo.
- **`could not mint a token for <agent>`.** Forge could not mint it: agent not in the registry (`agent-forge --list`), private key unreadable, App not installed on the repo's owner.
- **An `agy` run waits about a minute and fails with `authentication failed or timed out`.** Antigravity is not logged in. Run `agy` once in a terminal and sign in; Carrier cannot shorten that wait.
- **`<harness> option <name> is logged in` fails or warns in `carrier doctor`.** That Claude or Codex option has no working login in its config folder (`configDir`, or the environment Carrier runs in when it has none). It fails when a role uses the option and only warns for any other. Log in as the remedy says: `CLAUDE_CONFIG_DIR=<dir> claude /login` or `CODEX_HOME=<dir> codex login` (the folder must exist for Codex). Doctor only reads whether the login works; it never prints the account.
- **`agy option <name> is logged in` fails or warns in `carrier doctor`.** Antigravity has no status command, so doctor runs `agy -p "/usage"` (it costs nothing) in a throwaway folder. If agy asks for a login, the option is not logged in (a failure when a role uses it, a warning otherwise): run `agy` once in a terminal and sign in. If agy neither answers nor asks within 30 seconds, doctor kills it and warns that it could not tell. The login link agy prints is never shown or logged.
- **`agent-forge: command not found`.** Install it (or use only `gh` for both roles: `carrier init --author-profile gh --reviewer-profile gh`).
- **`<role> can use the skill <name>` fails or warns in `carrier doctor`.** The harness of that role does not list the skill of a stage (`skills` in `engine.json`) for its account, or Carrier could not ask it.
  It fails when you named the skill and warns for Solve's default or when it cannot tell; install the skill where the role's account finds it, or name another.
  The list is the one the account's harness gives, asked from the Carrier folder and never from a repo: a skill that exists only inside one repo is not on it.
  The account is its `configDir`, or the default folder of the harness when it has none.
  - Claude Code is asked for its skills: Carrier starts it with no conversation, with hooks off and no MCP servers, and keeps what it lists (without its own built-in commands).
    When it does not answer in 20 seconds, or its answer cannot be read, Carrier reads folders instead: `<account>/skills/<name>/SKILL.md` and `<account>/commands/<name>.md`, and the plugins `claude plugin list --json` reports for that account.
  - Codex is asked for its skills: Carrier starts `codex app-server` with the account's `CODEX_HOME`, sends it `initialize` and `skills/list` for the Carrier folder, and keeps what it lists; a skill Codex has turned off is on the list and marked off.
    It opens no thread, so no turn runs and no hook of the account does.
    When it does not answer in 20 seconds, or its answer cannot be read, Carrier reads folders instead: `<account>/skills` and its `.system` folder, `~/.agents/skills`, `/etc/codex/skills`, and the skills of each plugin in `<account>/plugins/cache`.
  - Antigravity (`agy`) is read from folders for now.
    Antigravity: `~/.gemini/config/skills`, `~/.gemini/antigravity-cli/skills`, `~/.gemini/skills`, the entries of `~/.gemini/config/skills.json`, the built-in `~/.gemini/antigravity/builtin/skills`, and the plugins `agy plugin list --json` reports.
  A list read from folders is approximate, since a harness may read a place Carrier does not: a name that is not on it cannot be told, so it warns and never stops an epic.
  The answer is kept for 60 seconds per harness and account, so a skill you just installed may take a minute to show.
- **`LM Studio is not answering at http://localhost:1234` / `... not downloaded there`.** The agent uses a local model (`provider` in the config): start the server (LM Studio: Developer tab, or `lms server start`; Ollama: `ollama serve`) and make sure the model is downloaded. `carrier doctor` repeats the check.

## While it runs

- **A repo is skipped with `GitHub unavailable (timeout: ...)`.** GitHub answered one repo with a timeout, a 5xx or a network error while it was being read.
  Carrier skips that repo for the cycle and shows the reason where it shows a refused repo (the repo's last check, and the `REPOS GITHUB REFUSED` line).
  The other repos are read, their epics queued and launched, and nothing is reserved for the skipped repo until the next cycle, which reads it again.
  If GitHub asked for a wait, Carrier waits the longest one asked among the skipped repos before the next cycle, and no agent retry is spent.
  Nothing to do unless the same repo is skipped every cycle: then its reason says whether it is `timeout`, `server_error` or `network`.
- **GitHub is rate limiting (`GitHub unavailable (rate_limited: ...)`).** A rate limit is about the account and not about one repo, so it ends the cycle at once, in the listing and in the reads of progress, slices and pull requests alike.
  Carrier keeps the queue, shows the error and tries again after the wait GitHub indicated, or at the next interval when it indicated none.
  It does not spend agent retries and it does not keep asking meanwhile.
- **An epic ends as cancelled with `the epic issue no longer exists`.** GitHub answered 404 or 410 for the epic's issue while its repo answered normally, so the issue was deleted or transferred.
  Carrier cancels that epic, writes nothing to the issue, and the other epics of the repo go on.
  Nothing to do, unless the issue should exist: then recreate it and label it `ready`, which is a new epic.
- **An epic is cancelled and `ready` comes back.** What `ready` does depends on why it was cancelled, which Carrier stores as a kind next to the reason.
  An epic cancelled before it started (its `ready` was taken off, or its issue was closed, before any agent ran) goes back to the queue when `ready` comes back, with the reason and everything else the cancel left cleared, and its events say it was requeued.
  An epic cancelled because its final PR was closed without a merge, because its issue no longer exists, or after an agent had worked on it stays cancelled: `ready` does nothing.
  If you want the work again, open a new epic.
- **An epic ends as cancelled with `another host has the issue`.** Another host that watches the repo has the claim of that issue, so this one stopped its agent, wrote nothing on GitHub and left the work to it.
  What was not committed or pushed here stays on the disk.
  It goes back to the queue, from the beginning, when the claim is gone and the issue has `ready` again.
  If no other host has it, the `server.id` of this machine changed: Carrier then takes its own earlier claims for another host's, and cancels every epic it had live.
  Free each issue as in "An issue is held by a machine that never comes back", below.
- **A repo shows as refused with `GitHub answered HTTP 404: Not Found`.** GitHub also answers 404 for a repo the token lost access to, so a 404 of the repo itself is never taken for a deleted issue.
  No epic of that repo is cancelled, the epics of the other repos are not touched, and Carrier tries the repo again at every check.
  Fix the name in `repos`, or give the orchestrator's identity access to the repo again (`carrier doctor` names the repo).
- **`<identity> can claim issues in <repo>` fails or warns in `carrier doctor`.** A failure that says it cannot write claims means the identity of `orchestratorProfile` lacks write access to the repository's contents ([preparing a repo](preparing-a-repo.md#write-access-for-claims)).
  A warning means GitHub did not answer, or the test claim could not be deleted: run it again, or delete it by hand with `git push origin --delete refs/carrier/claims/0`.
- **An epic is not picked up.** It needs the `ready` label (`solve:ready` by default), the issue open, and a free slot (`maxConcurrentEpics`).
  A Solve older than 0.35.0 writes `solve:epic:ready`, which Carrier no longer reads by default: update Solve and run its setup again in the repo ([labels](configuration.md#labels)).
  Epics go first in, first out across all repos: by when they entered the queue (a resumed or requeued epic goes to the end of the line), asking GitHub for the oldest first.
  Check that the panel does not say `PAUSED` (`p` pauses and resumes taking epics), and press `c` to check GitHub now instead of waiting for the interval.
- **An issue is held by a machine that never comes back.** With several hosts, the one that takes an issue claims it until its epic is merged or cancelled, and the others do not show it.
  Nothing expires, so the issues of a machine that is gone, or whose `server.id` was deleted, stay taken until you delete the claim from a clone of the repository: `git push origin --delete refs/carrier/claims/<issue>`.
  Then put `ready` back on the issue (or the triage label, when it was still being triaged): Fleet took it off when it started, and no host takes an issue without one.
  Do it only when that machine is not working on the issue: otherwise two hosts work on it, on the same branches, until the first one checks again.
  The new host starts from what was pushed.
- **A repo was removed from the config.** When Carrier reloads (the app after a save, or `carrier reload`) or starts, its pending epics are parked as `repo_removed` with that reason, its active agent runs are stopped, and the epics are recovered where they were if you add the repo back (unless they were in `needs-human`).
- **Ctrl+C, `q` or `carrier stop`.** (In `carrier watch`, `q` and Ctrl+C only leave: Carrier keeps running.) Stops the agents and keeps everything; the next start reconciles with GitHub and resumes. Known limit: without a container, stopping does not guarantee an agent's child processes die (Codex leaves its command process even on SIGTERM, Claude on SIGKILL; Antigravity cleans up on SIGTERM). If you see leftover `codex`, `claude` or `agy` processes, `pgrep -fl 'codex|claude|agy'` and kill them.
- **A restart stops the agents the previous run left, and only those.** It recognises them as executions of its own database, so a live agent of another Carrier (another Carrier folder) on the same machine is never touched.
- **The app hangs or uses too much CPU.** macOS reports it to the app after the fact, and the app keeps the newest 30 reports as JSON in `<Carrier folder>/app/logs/metrics/`: attach that folder to the bug report. Nothing leaves the Mac, and a Mac that has sent no report yet has no folder.
- **A Codex reviewer ends in `needs-human` after 3 attempts writing its result.** Known residual risk: it can mangle the result path. Look at the execution log, finish the review by hand.

## The server of a Mac does not answer

Another device cannot connect, the Server page says the server is not running, or it does not come back after a login: [the server](server.md#when-it-does-not-work) has the table, starting with `carrier server status` and `carrier server logs`.

## Cleaning up

A merged or cancelled epic's worktrees, reviewer checkout and local branches are removed, except a worktree with unsaved work and a branch that is not on the remote.
The epic is marked as cleaned even then, so the cleanup does not repeat at every check, and what it kept is an event of the epic, `cleanup_kept`, with the list, and a note in the events of the epic's last execution that says the same.
Look at what was kept and delete it by hand when it is no longer needed.

Logs and sessions of a merged or cancelled epic are deleted 30 days after the merge or the close.
An epic still waiting in ready-for-test keeps them.
SQLite (`<folder>/engine/state/carrier.db`) is never deleted by Carrier.
A chat session's worktree folder is removed by the cleanup above, and an epic's worktrees when the epic is merged or cancelled ([ADR 0035](adr/projects/0035-a-worktree-folder-goes-when-its-work-is-done-and-its-branch-stays.md)).
Each agent run's `stdout.log` and `stderr.log` hold at most 50 MB: past that the file becomes `stdout.log.1` and a new one starts, so the older output of a very long run is the part that is dropped.

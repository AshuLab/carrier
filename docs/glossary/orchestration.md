# Orchestration

**Carrier** - Application that discovers ready epics and coordinates implementation, review and fix agents until the final PR is ready for test or it reports that human intervention is needed. Agent Forge manages the identities and their authentication; Solve provides the skills. The name is inspired by the StarCraft ship that deploys multiple interceptors.

**Fleet** - What a person reads on screen for Carrier's epic automation: the engine, its `engine.json`, its pages in Settings, its section of the sidebar and the setup that makes the file. The product stays Carrier; nothing in code, on the sockets or in the CLI is renamed (`engine`, `engine.json`, `carrier start`), so older records and docs that say "the engine" or "the Carrier switch" mean Fleet. See [0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md).
_Avoid_: engine (in text a person reads; fine for the process and the code), automation (the old name of its Settings group), Carrier (the product, the app and the CLI).

**Fleet badge** - The one word of a capsule that says where Fleet stands, in the sidebar row, the Fleet home and the Start Fleet item: Running, Idle or Paused (the engine answers with no problem), Stopping (it stops when its agents finish), Problem (it answers with one, or the file is one it would not load), Stopped (it is not running, whatever is in the way of starting it), Starting or Could not start (a start under way or failed) or Connecting, in grey, while the app has not heard from it. A host with no `engine.json` has no badge of its own: it is Stopped, and the page says Fleet is not set up. The app computes it from `FleetState`.
_Avoid_: status, pill (that is its shape).

**Ready for test** - The final PR has a conclusive review with no blockers and repo checks confirmed by the agents on the same commit. In a repo without CI, the review and the test evidence reported by the skills are enough, and that absence is recorded. Diego still has to test it and decide the merge.
_Avoid_: approved for merge, delivered, epic finished.

**Execution retry** - A new execution after a technical failure of the process or infrastructure, once its effects have been checked. It is not a code fix or a new review. The agent timeout has its own human-intervention outcome and is not retried automatically.
_Avoid_: retry without specifying what failed.

**Test/CI fix** - Internal work by the author and its skills to resolve failed checks before reporting the state of its execution. The orchestrator does not count these attempts or add a loop to manage them.
_Avoid_: execution retry, orchestrator fix counter.

**Epic** - `solve:epic` issue with a spec and prepared tickets; the unit that Carrier queues, executes and delivers. It is identified by repo and issue, because different repos reuse numbers.
_Avoid_: feature, task, job.

**Stage** - Segment of an epic in charge of one role: triage and refine, for an issue labelled for triage, then implementation with `ship`, review, fix or the lead's review. The orchestrator combines the stage with the caller result to decide the next turn.
_Avoid_: step, phase, epic state.

**Execution** - One invocation of an agent (author or reviewer) with its session, time limit and result. It is the unit of the technical retry and of the timeout; it does not represent the duration of the epic.
_Avoid_: process (technical termination is something else), epic.

**Caller result** - Structured conclusion of an execution, in JSON: `completed`, `changes_requested` or `needs_human`. It is independent of whether the process ended well or badly.
_Avoid_: process success/failure, CLI state.

**Human intervention** - State of an epic that is stopped (`carrier:status:needs-human`) by `needs_human`, timeout, exhausted limit, inconclusive review or authentication error. Diego answers or resumes it from the app or with `carrier restart`, or resolves it outside Carrier and puts `solve:ready` on the issue again.
_Avoid_: error, failure, pause.

**Control socket** - Local channel (a Unix socket, `engine/state/control.sock` in the Carrier folder) a running Carrier opens so another process can watch it and drive it: the snapshot and the agent's output come out, and pause, check now and stop go in. The macOS app is a client of it. It is the engine's [local connection](server.md); from another machine the same protocol arrives through the server's remote connection. See [0005](../adr/app/0005-engine-independent-of-the-macos-app.md).
_Avoid_: API, daemon, IPC.

**Slice progress** - How many of an epic's slices (its sub-issues) are closed out of the total, read from GitHub on every poll, when the agent runs a command that changes the slices, and once a minute for live epics. The list behind the count is kept in SQLite as a cache of GitHub, never as authority ([0008](../adr/orchestration/0008-slices-are-kept-in-sqlite-as-a-cache-of-github.md)); the agent running `ship` works the slices inside its own session.
_Avoid_: ticket progress, issue status.

**Lane** - One of the up to three parallel worktrees inside a `ship` execution (`<epic worktree>--lane-N`). A lane is a place, not a worker: it is reused, so lane 1 builds one slice and then another, and the subagent that builds a slice runs in a lane. Solve decides the lanes; the engine does not know them, and a lane has no session of its own, so it cannot be resumed apart from the ship session.
_Avoid_: slot (that counts epics), thread, worker, subagent (a lane holds one at a time).

**Slot** - One of the places the engine has for running epics at once (`maxConcurrentEpics`). It is a counter with no identity, so the app shows how many are in use and which epics occupy them, never "slot 2".
_Avoid_: lane (that is inside one epic), thread, concurrency.

**Done** - The group of epics whose final PR was merged, shown for the finished window after the merge. Not Ready for test: nothing is waiting for a person any more. In the terminal panel it is a section of the same name.
_Avoid_: finished (the window and the snapshot field use it, the group does not), closed, completed.

**Cancelled** - The group of epics that ended without a merge (the final PR or the epic issue was closed), with the reason Carrier stored, shown for the finished window. Apart from Done so a fallen epic is never read as a delivered one.
_Avoid_: failed, aborted.

**Finished window** - How many days after an epic ends it stays listed under Done or Cancelled (`finishedWindowDays`, 15 by default, at most 30 because the retention purge deletes logs and sessions at 30). Counted from when the epic left `running`. After it the epic is only reachable by its issue and PR on GitHub; its row stays in SQLite.

**Dismissed epic** - A merged or cancelled epic a person took out of the finished lists (`dismissEpic` of the control socket; the `d` key of the terminal panel).
Kept in SQLite as `dismissedAt`, so it stays out across restarts and for every client, until the epic finishes again after it.
Only the listing changes: the row, its logs, sessions and events are untouched, and GitHub is not written.
_Avoid_: deleted, archived, cleared.

**Detached run** - Carrier started with `carrier start`: its own session, no terminal, its output in a log under the engine's logs folder (`engine/logs/` in the Carrier folder), reached through its control socket (`carrier status`, `watch`, `stop`, or the macOS app). Nothing starts it but a person; it is not a login service and nothing restarts it if it dies.
_Avoid_: daemon, service (a launchd service is the alternative that was not chosen), background process.

**Resume (an epic)** - Putting an epic that stopped in needs-human back in the queue once a person has dealt with the cause.
It does what the person did by hand before: `solve:ready` goes back on the issue, the `needs-human` mirror comes off, and the epic starts again from ship, reusing its worktree and its pull request, with the review rounds starting over (a resume that names a stage keeps them: see Resume from a stage).
A resume that carries an answer goes on at the stage that stopped instead (see Answer).
Nothing checks that the cause is really fixed: if it is not, the epic stops again with the new error.
The macOS app asks the engine to do it, with a confirmation first; in a terminal it is `carrier restart`, which can also change the option of each role.
_Avoid_: retry (an execution retry is the automatic one after a technical failure), continue (continue in terminal is about a session).

**Answer (to a stop)** - What a person gives an epic in human intervention from the app: text, a chosen option, files, or a side in a disagreement.
It resumes the epic at the stage that stopped and goes into the session of the agent that asked; it is internal and is never posted on GitHub ([0116](../adr/orchestration/0116-a-person-answers-a-stopped-epic-from-the-app-and-the-answer-goes-into-the-agents-session.md)).
_Avoid_: comment (that is on the issue), message, reply (that is the control socket's).

**Stop when finished** - Stopping Fleet by letting each agent end the stage run it is in and starting no other; the epics go on from there at the next start.
_Avoid_: pause (it takes nothing new, but running epics go on through all their stages), drain, graceful stop.

**GitHub unavailable** - GitHub answered with a failure that clears by itself, so Carrier keeps its state and tries again on the next poll. It has a kind, which only diagnoses: `rate_limited` (HTTP 429, or 403 with a rate limit), `server_error` (5xx), `timeout` and `network`. The kind and its detail are in the error's message, so the log and the last check of a repo say why. An authentication error and any other HTTP failure are not GitHub unavailable.
_Avoid_: GitHub down, GitHub refused (that is the panel's section for the repos whose last check failed), the control socket's `github unavailable` reply (a different, fixed string).

**Failure kind** - Why an agent execution ended badly, one value from a closed list kept on the execution beside its status: `usage_limit`, `api_error`, `killed` (a signal from outside Carrier ended the process), `crashed` (a nonzero exit), `spawn_error`, `auth`, `session_lost`, `timeout`, `invalid_result` and `unknown`. It mostly diagnoses: only `usage_limit` changes anything, because it stops the epic at once in needs-human, naming the option that ran out, and spends no retry (like `timeout`, it does not count in the failure streak). It stays on the execution, so the history says why long after the epic's last error was cleared. An execution that ended `ok`, or that Carrier itself stopped, has none.
_Avoid_: error type, exit reason, technical failure kind (a technical failure is what an execution retry answers; the kind says which one it was), GitHub unavailable's kind (a different list, for GitHub calls).

**Reload** - The engine reading `engine.json` and `providers.json` again while it runs, when the app or `carrier reload` asks, and applying them if they are valid; if not, it keeps what it has and says why. What is running keeps what it started with (an agent run its agent and timeout, an epic the configuration it stored) and what starts later uses the new settings.
_Avoid_: restart (Carrier keeps running and nothing is interrupted), refresh, hot reload.

**Label role** - Each label Carrier reads or writes on an epic's issue has a role, and the config names the label of each role in `labels`: `epic` and `ready` are written by Solve and by people, `triage` by people, the routes `triageHuman` and `triageFull` by Solve, `running`, `readyForTest` and `needsHuman` by Carrier.
No two roles, stages or reasons may share a label.
See [ADR 0043](../adr/orchestration/0043-labels-are-named-by-who-writes-them-and-every-one-is-configurable.md).
_Avoid_: tag, state label (a status label is only the three Carrier writes).

**Status label** - The label Carrier puts on an epic's issue to mirror its status: `running`, `ready for test` or `needs human`, by default `carrier:status:*`.
Only Carrier writes it, and it takes off the ones that no longer apply.
_Avoid_: state label, epic label (that is the `epic` role, the marker Solve writes).

**Stage label** - An optional label, named in `labels.stages` for `triage`, `refine`, `ship`, `review`, `fix` or `lead`, that Carrier puts beside `running` while the epic is in that stage.
It is off until named, because it is one more write to GitHub at every stage change.
_Avoid_: phase label, step label.

**Reason label** - An optional label, named in `labels.reasons` for a kind of stop (review limit, agent asked for help, retries exhausted, timeout, authentication, workspace, invalid pull request, usage limit, a stage skill that does not exist, an engine error, no reviewer giving a verdict, the lead's limit), that Carrier puts beside `needs human` while the epic waits.
It is off until named.
_Avoid_: cause label, error label.

**Recover (an epic)** - Asking the engine to continue one running epic whose agent is not alive, from its real state: it reads the epic's last execution and GitHub and goes on from there, as the engine does at start.
It refuses when an execution of that epic is really alive, and it never sets a status, stage or round the caller picked.
An epic in needs-human is resumed, not recovered.
See [ADR 0044](../adr/orchestration/0044-recover-continues-an-epic-from-its-real-state-and-no-command-sets-one.md).
_Avoid_: unstick, fix the state, reset, retry (an execution retry is the automatic one after a technical failure).

**Resume from a stage** - Resuming an epic at `review` or `fix` instead of `ship`, keeping its round, pull request, worktree and blockers.
When the epic stopped on the review limit, resuming gives it more rounds counted from the current one, by default the same number as `maxReviews`, which a flag can change.
The epic keeps that cap as its `roundLimit`; an epic with none follows the live `maxReviews`, and a restart from ship clears it with the rounds.
_Avoid_: restart from review, rewind.

**Stage skill** - The skill a stage invokes, named in the `skills` block of the config (a repo's `skills` replaces what it names): by default Solve's `triage`, `sharpen` with `to-spec` and `to-tickets` for refine, `ship`, `code-review` with `code-post` to publish, and `code-resolve`.
The prompts invoke the names the epic was saved with, so a reload does not change a running epic and a restart from ship takes the new ones.
Only the name is configurable; Carrier keeps the prompt around it and the result contract, and the skill has to leave what the engine checks, above all a linked worktree and an open pull request that closes the epic after ship.
See [ADR 0045](../adr/orchestration/0045-each-stage-runs-a-skill-the-config-names-and-carrier-keeps-the-contract.md).
_Avoid_: command, plugin, custom prompt (the prompt is not configurable).

**Skill contract** - What the skill of a stage has to leave for the engine to accept it: after ship, an open final pull request that closes the epic, made in its own linked worktree; after review, blockers and observations in the result; after fix, an answer to each finding on the pull request with the threads left open.
It is what a person needs to know to write a skill of their own for a stage, and `docs/writing-a-skill.md` says it per stage.
_Avoid_: skill API, skill interface.

**Skill list** - The skills a role's account can run, as its harness says when asked, and never a guess from folders; the harness's own built-in commands are left out.
It is what the Skills group of a role offers to pick from, and what the check before a stage reads, so the screen and the epic cannot disagree.
See [ADR 0065](../adr/orchestration/0065-the-skills-a-person-can-pick-come-from-the-harness-itself-and-the-check-before-a-stage-reads-the-same-list.md).
_Avoid_: installed skills (a folder holding a skill says nothing of whether the harness finds it), skill inventory.

**Approximate list** - A skill list read from folders because the harness did not answer (Antigravity when it is not logged in, for one).
It can miss a skill the harness finds and show one it does not, so the screen marks it as approximate and never says from it that a skill is missing.
_Avoid_: fallback list.

**Skill home** - The folder `~/.agents/skills`, where a skill created in the app lives; each harness that does not read it gets a link to the skill in its own folder.
See [ADR 0066](../adr/orchestration/0066-a-skill-created-in-the-app-lives-in-the-skill-home-the-engine-links-it-into-each-harness-and-the-name-is-checked-before-anything-is-written.md).
_Avoid_: global folder, skills folder.

**Attempt (of an epic)** - The stretch of an epic since its current start: the engine sets its start when it reserves the epic, and a resume starts a new one.
Only the executions of the current attempt count for recovering the epic and for its retry budget, and the retries are back to the maximum with each attempt.
It is not a retry: a retry is the automatic new execution after a technical failure inside an attempt.
_Avoid_: run, try, session (a session belongs to an agent, not to the epic).

**Engine error** - The kind of stop (`engine_error`) for an epic whose own path hit an unexpected error of the engine, or that the poll recovered three times in a row without success.
The reason is the error in one redacted line, and the epic can be resumed.
See [ADR 0046](../adr/orchestration/0046-an-unexpected-error-stops-the-epic-it-happened-on-and-the-poll-recovers-an-epic-that-lost-its-agent.md).
_Avoid_: crash, internal error.

**Wake-up (on quota)** - An epic stopped in `usage_limit` that resumes by itself once the provider's probe says the exhausted window is back, from the stage where it stopped.
It is off until `limits.autoResume` is set, saves the time as `resumeAt`, checks the probe again before resuming, and does nothing when the wait is longer than `limits.autoResumeMaxHours`.
See [ADR 0049](../adr/orchestration/0049-a-quota-stop-wakes-up-by-itself-when-the-provider-says-the-window-is-back.md).
_Avoid_: auto-retry (a retry is the automatic new execution after a technical failure), auto-restart, resume by timer.

**Cancelled before it started** - An epic cancelled with no execution yet, because the label that queued it (`ready`, or the trigger of triage) was removed or its issue closed; it goes back to the queue when the label returns, with nothing of the cancel left on it.
One cancelled because its pull request was closed, because its issue no longer exists or after it had worked is not this, and stays cancelled.
_Avoid_: dropped, withdrawn.

**Triage** - The first stage of an issue a person labelled `carrier:triage`: Solve's `triage` decides whether agents can prepare it, comments why, and leaves the route as a label. It writes no code.
See [ADR 0113](../adr/orchestration/0113-an-issue-labelled-for-triage-is-prepared-by-fleet-and-its-route-is-read-from-its-labels.md).
_Avoid_: classification, pre-check (another Solve skill).

**Refine** - The stage between triage and ship of an issue whose route is `needs-shaping`: `sharpen`, `to-spec` and `to-tickets` in one run, with nobody answering.
_Avoid_: preparation (that is triage and refine together), sharpen (one of its three skills).

**Route** - What triage decided for an issue, read by the engine from the labels on GitHub: contained (ready to ship), needs-shaping (refine first) or needs-human (a person decides).
_Avoid_: result (that is the caller result, which does not decide the route), verdict (a review's).

**Envelope** - What an agent may decide alone while it prepares an issue; anything outside it is a person's call. Solve's `triage` fixes it and writes it in its comment.
_Avoid_: permissions, scope.

**Claim** (of an issue) - The mark on GitHub that says which host has an issue: the git ref `refs/carrier/claims/<issue>`, which only one host can create. The host keeps it until the epic is merged or cancelled.
_Avoid_: lock (it does not expire or block anybody), assignee (Solve assigns the slices to an account, which several hosts can share), reservation (taking a slot inside one engine).

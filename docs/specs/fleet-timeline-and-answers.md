# Fleet: a timeline for each epic, and answering it from the app

Status: implemented (unreleased)
Source: AshuLab/carrier#2229

The approved prototype is [fleet-redesign-final.html](../research/macos-app-design/explorations/fleet-redesign-final.html); its points are numbered 1.1 to 6.7 and this spec cites them.

## Problem

Whoever runs Fleet cannot tell at a glance where an epic is, what already happened and what is left: the steps bar, the list and the agents' output each tell a part of it, and some of it twice.
When an agent stops to ask something, the app shows the question but takes no answer: the person has to go to GitHub, write a comment, come back and resume.
Starting, pausing and stopping look different depending on the state, and stopping always cuts the agents halfway.

## Solution

**An epic is one vertical timeline.**
Done steps are folded to one line each, the current one is large, and what is to come sits on top saying what has to happen to reach it.
The current step has a verb (Triaging, Refining, Building, Reviewing, Fixing) and the others a noun (Triage, Refine, Build, Review 1, Final review, Ready for test, Merged).
"Round" is never shown: a review and the fixes it asked for are one step, "Review 2".
Each working agent has one `FoldCard` with its latest action, and shows its provider, account, model, effort and identity, only what is set.
The model of the steps is built in `CarrierCore` from what the engine already sends (the snapshot, `sessions` and `epic`), and the view only draws it.

**An epic that asks is answered where it asks.**
The question and the chat's message box are one piece, there only while an agent waits for the person.
The answer is internal and goes into the session of the agent that asked ([ADR 0116](../adr/orchestration/0116-a-person-answers-a-stopped-epic-from-the-app-and-the-answer-goes-into-the-agents-session.md)), and stays in the timeline as "You".
Each kind of stop has one piece:

| Stop | Kinds | Piece |
| --- | --- | --- |
| Question | `agent_needs_human`, `triage_human` | The agent's words, its options when it gives them, and the box |
| Disagreement | `review_limit`, `lead_limit` | The reviewer's open blockers and the author's last summary to choose from, more reviews, and the box for detail |
| No quota | `usage_limit` | Wait until the time the provider gives, or go on with another account; no text field |
| Error | `retries_exhausted`, `timeout`, `auth`, `workspace`, `pr_invalid`, `skill_missing`, `engine_error`, `reviewers_failed` | `ResumeCardView` in red: cause, how to fix it, Resume; no text field |

A kind the app does not know keeps today's card with Resume, in the colour of what waits for the person.

**Clicking an agent opens its session**, read only, with a way back and only the subagents' state at the top right.

**Fleet has one block of controls in every state.**
Pause takes nothing new and lets what runs go on.
Stop asks only when agents are working: "When they finish", the default, lets each agent end the stage run it is in and starts no other; "Right now" is today's stop.
While it waits, Fleet reads Stopping, and the person can stop now or keep running.
With the engine off the app shows the last snapshot it had, dimmed.

## Scope

Engine

1. A resume carries an answer (text, a chosen option, files, or a side) - done when `resumeEpic` with `answer` stores it with the epic before the label is written, a restart of the engine keeps it, and an epic that is not in needs-human refuses it and stores nothing - seam: `createEngine` with the fakes (`engine.test.ts`) and the request table of `control/server.test.ts`
2. The answer resumes the stage that stopped, in the session of the agent that asked, keeping round and pull request - done when, for triage, refine, ship, review, fix and lead, the next task has that session in `resumeSession` and the answer in its context, and with another account or a lost session it is a new one with `verifyStateFirst` - seam: `createEngine` with the fake runner
3. The prompt hands the answer over as the person's words, with the paths of its files - done when the prompt of each stage includes them after the task and a task without an answer has the prompt of today - seam: `buildPrompt` snapshots
4. Files travel with the answer - done when files under the sessions service's `pending` folder are copied into the engine's state before the resume, any other path is refused, and the retention purge deletes them with the epic's results - seam: `createEngine` with a temporary folder, `retention.test.ts`
5. An agent can offer options - done when `needs_human`, and the completed triage that leaves the issue to a person, accept two to four `options` (`title`, optional `detail`), a malformed list is dropped without failing the result, and the snapshot carries them - seam: `parseCallerResult`, `parseTriageResult`, `snapshot.test.ts`
6. A disagreement is decided - done when siding with the reviewer resumes at `fix`, siding with the author resumes at `review`, more reviews resumes at `fix` with no side, and the decision is in the next author's task and in every later review of that attempt - seam: `createEngine` with the fakes
7. One epic waits for its quota - done when, with `limits.autoResume` off, a `usage_limit` stop carries the time the provider gives, `waitForQuota` schedules that epic alone, it wakes once, and the next stop does not schedule itself - seam: `createEngine` with the fake clock and probe
8. Fleet stops when its agents finish - done when `stopWhenFinished` launches nothing more, imports what ends, shuts down ten seconds after the last run, `keepRunning` goes back to normal and launches what was held, the snapshot says `stopping`, and the next start continues each epic at its next stage with no recovery counted - seam: `createEngine` with the fakes, `server.test.ts`
9. The app can tell the story - done when `epic` returns the answers of the epic (time, stage, round, text, option, file names) - seam: the golden `reply-epic.json`

App

10. The timeline's model - done when each prototype state (queued, triage, refine, build, review, fix, several reviewers, final review, second attempt, ready, merged, cancelled, stopped) gives its steps, names, times and next-step sentence - seam: `CarrierCore`, new `EpicTimeline` tests over fixtures
11. The timeline is drawn in the epic page in place of the steps bar and the list - done when every state of story 10 matches the prototype in light and dark - no tests: layout, checked with captures of the fixtures app
12. An agent opens its session and comes back - done when the session is read only, has the cut for each review in the author's, and shows at the top right only the subagents' state - seam: `CarrierCore` for the cuts; the view with captures
13. The kind of a stop picks its piece and its colour - done when each needs-human kind maps to the table above and the three new error kinds are red everywhere `Attention` is used - seam: `CarrierCore` (`Attention`, `ResumeCard` tests)
14. The answer box - done when text, options, files, dictation, draft and minimize work, sending shows it as "You" and the box goes, and a refusal keeps the draft and says why - seam: `ControlRequestsTests` and a draft test in `CarrierCore`; the view with captures and by hand
15. Quota and error pieces - done when waiting shows the time and leaves the box, going on with another account sends the existing option of the role that ran out, and Wait is not offered without a time - seam: `CarrierCore` model tests
16. The controls - done when the same block shows in Running, Idle, Paused, Starting, Stopping, Stopped and Problem, and Stop asks only with agents working - seam: `CarrierCore` over `FleetState`
17. Fleet stopped shows the last snapshot - done when stopping the engine leaves its epics dimmed with what was left halfway, also after the app opens again - seam: `CarrierCore`, a test that saves and reads the snapshot
18. The sidebar - done when Fleet has play or pause beside it, a single issue has the spark icon, a row shows the providers working in place of the pull request number, and Ready for test is its own group - seam: `SidebarTests`; the view with captures

Close

19. Copy, docs and an older engine - done when English and Spanish copy pass `pnpm design:check`, the glossary (Fleet badge, Attention colours, Resume), `docs/ui.md`, `docs/macos/epics.md`, `docs/macos/lifecycle.md`, `docs/configuration.md` and `CHANGELOG.md` say what is built, and an engine without the new capabilities shows the timeline with today's Resume and Stop - seam: `ContractTests` with `snapshot-old-engine.json`

## Decisions

- [ADR 0116](../adr/orchestration/0116-a-person-answers-a-stopped-epic-from-the-app-and-the-answer-goes-into-the-agents-session.md) decides how an answer travels; it amends 0113.
- **It ships as one pull request into `main`**, built in order with one commit for each block: engine (1 to 9), timeline and session (10 to 12), answer box and stops (13 to 15), controls and sidebar (16 to 18), close (19).
- `answer` is a new field of `resumeEpic`, not a new request: it is a resume. Its capability is `resumeWithAnswer`; the other two requests are `waitForQuota` and `stopWhenFinished` (with `keepRunning`). The app offers a piece only when the engine announces it.
- With an answer and no `from`, the engine picks the stage that stopped, `lead`, `triage` and `refine` included; the public `from` keeps its three values.
- The answers have a table of their own, because an epic can have several and each one stays in the timeline.
- An answer's text is at most 8,000 characters, and the control socket's line limit goes from 16 KiB to 64 KiB so it fits; files keep the chat's limit of 25 MB each.
- The box uploads its files as the chat does, through the sessions service, and the engine copies them: only paths inside `pending` are accepted, resolved to their real path first.
- The text of an answer never goes to the log.
- Siding or asking for more reviews grants what a resume of a review limit grants today: `maxReviews` more.
- In a review with several reviewers, one that asks gives no verdict and the others go on, as today; only if none gives a verdict does the epic stop, as an error.
- A lead's disagreement goes back through the reviewers before the lead reviews again, as a person's resume does today.
- A wait a person asked for is not bound by `limits.autoResumeMaxHours` nor by the limit of three automatic resumes in a row.
- Stop when finished lives in memory: an engine that restarts meanwhile runs as usual. An epic waiting for a retry does not hold the stop.
- The box has no context ring, because the engine does not keep how full an agent's context is.
- **First thing to prove**: that a finished review, triage or refine session continues in Claude, Codex and Antigravity, since today only the author's does. If one cannot, that harness takes the new-session path of story 2.
  Proven by hand on 2026-12-26: a finished session of Claude, Codex and Antigravity was resumed from another folder; a real Fleet run of the review, triage and refine stages is still to be done.

**Lost**

- One lane for each agent: it shows who works, not where the epic goes.
- A steps bar above a list: both said the same thing.
- A message box that is always there: it invites writing to agents that cannot read until they end.
- A border on every live card: only the latest action glows.
- Posting the answer on the issue: it publishes what a person wrote to their own agent.
- "Stop when the epic finishes": it could take several more reviews, so it waits for the stage run.
- The app waiting to stop: closing it would lose the stop, so the engine waits.
- An epic of three parts: the pieces only make sense together.
- The Files changed tab of the epic's page: it added little next to the timeline, so the page has no tabs; the changed files are a link to GitHub in the right panel, and the engine still answers `files` and `fileDiff`.
- The right panel's Slices, Review and Details tabs: they told again what the timeline tells, so the panel says only how the epic is on GitHub now.

## Out of scope

- Onboarding and Settings.
- The iPhone. The web page and the desktop app have it too, over the same requests (`web/src/features/fleet`).
- Writing to an agent while it works.
- Merging from Fleet: Ready for test leads to the pull request.

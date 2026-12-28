# Epics

An epic in the window: its timeline, its right panel, its resume card, its slices and findings, and its agents' sessions; the epic's starting card is in [the app shell](app-shell.md#starting), and the session views they reuse are in [chat](chat.md).

## The timeline

An epic's page is its header and its timeline, drawn from the bottom up (`CarrierCore/Epics/EpicTimeline.swift` decides the steps and every word, `Carrier/Features/Epics/EpicTimelineView.swift` draws them).
What is to come is on top, each step saying what has to happen to reach it, the current step is large, and the done ones are folded to one line each with what they left, who worked and how long it took.
A review and the fixes it asked for are one step ("Review 2", "2 changes, fixed").
The current step says "review 2 of 5" and its time, and an epic stopped in needs-human stops at its step.
A time is time worked: the sessions' own spans, parallel ones once, so the hours an epic sat stopped are left out.
A review is told apart by the sessions it had, so a restart from the build, which counts reviews from 1 again, keeps each attempt's verdicts.
A review set aside because the head moved, or run again by a resume, decides no line and shows no verdict.
The pass after an approval says "Working on the 2 suggestions", and its done step "approved, 2 suggestions".
What GitHub says of the epic is read when something changes it, not only by the engine's poll ([ADR 0008](../adr/orchestration/0008-slices-are-kept-in-sqlite-as-a-cache-of-github.md)): opening the epic, or coming back to the app, asks for it too (`refreshEpic`, sent by `EpicPoller`).
The page never waits for `sessions`: while it is missing or failing the timeline draws what the snapshot and `epic` say, the resume card included.
An agent shows its role, account, model, effort and GitHub identity, only what is set; while it works, one card under it shows its latest action.
Clicking an agent opens [its whole session](#an-agents-session) in the centre.
A single issue says so in its page header.
An engine that does not send the newer reply fields (the review slot, the other reviewers' blockers, the lead, what a preparation does) gives the same steps with less in them.
A queued epic shows when it starts and no Triage or Final review, which are not known before it starts.
The engine's `sessions` reply gives the key of `profiles` a session acted as (`profile`), and the app reads `engine.json` to say whose account that is (`RoleIdentities`): a `forge` profile is named by its Agent Forge bot, a `gh` profile has no name in the file, and a key the file does not have stays as sent.
An engine that sends no key gets the bot of `agents.author` or `agents.reviewer`, and the role's `effort` when the session ran on the role's model.
A repository's own `agents` override is not read.

While Fleet is stopped, the step that was running is halfway (a pause on the line), its agent says "cut" and that it goes on in the same session, and the pill under the title says where it stopped ([what is kept](lifecycle.md#the-fleet-home-while-the-engine-starts-stops-and-is-off)).

## The right panel

It answers one question: how the epic is on GitHub now (`CarrierCore/Epics/EpicPanel.swift` decides every word, `Carrier/Features/Epics/EpicPanelView.swift` draws it).
What happened, who did it and how long it took is the timeline's, so none of it is here.

- **Pull request**: draft, open, merged, closed or not yet; its checks, with the first two that fail by name; whether it has conflicts, only while it is open; and how many files it changes.
  Before there is one, a line says when it opens.
- **Unresolved comments**: the review threads nobody resolved, in GitHub's order; with none, no section.
- **Slices**: how many are done, a bar, and the ones under way with what their agent does; an epic with none has no section.

A row that leads somewhere is one link: the checks, the changed files, the comment, and a slice's pull request (its issue when it has none).
The last line says when GitHub was read; an epic that ended is not read again.
With Fleet stopped, checks that were running are drawn still.
The names of the checks and the number of files come from the pull request block of the `epic` reply (`failing`, `files`, `state`, `readAt`); an older engine sends none and its rows have less in them.
Right after a push GitHub is still looking for conflicts and tells nobody when it ends, so the engine reads the pull request again, twice at most, ten seconds apart.

The links to the repository, the issue and the pull request are the chips under the title, and nowhere else but the Ready step's Open the pull request.
Tested in `EpicPanelTests`; the view with the fixture states `con` (`--fixture-epic 2241`), `fix` (2243), `single` (2251), `ready` (2259) and `merged` (2260).

## With an older engine

The app offers a piece only when the engine's hello lists it, and every newer reply field is optional.
Against an engine without them the timeline shows with less in it, a stop has the [resume card](#resume-card) (no answer box, no side to take, no waiting for a quota), Stop asks the old question, and the sidebar marks no single issue.
`--fixture --fixture-old-engine` shows it over `snapshot-old-engine.json` (`--fixture-epic 12` running, `4` stopped); `ContractTests` runs the app's models over it.

## An agent's session

It takes the timeline's place, read only, and the timeline stays mounted under it: ‹ in the header goes back through the history; Esc always returns to the timeline, where it was, scroll and folds included.
It is a place of the window's history (`Selection.agent`), so › opens it again.
Esc does nothing while the epic's terminal drawer or the command palette is open.
The session of the agent the epic waits for has the [box of the timeline](#answering-an-agent) in the place of the read-only note, with the same draft and the same send; while the person writes in it, Esc is the box's, and ‹ in the header is the way back.
The note returns once the answer is sent.
The timeline's own box, under the page, is hidden: it holds no keyboard focus and takes no key.
A disagreement is answered in the timeline only.
An answer is shown after the run that asked, as "You".
The builder has one session through its ship and fix runs, with a cut before each run that answers a review ("Review 1 · 2 changes"), followed by what that review left.
A reviewer, the lead reviewer, triage and refine have one for each review, and a run that resumes after a question goes on in the same session.
Runs that share a provider conversation (`resume.sessionId`) are one session, a retry or a run after an interruption included.
A review set aside, a review launched again, a lost conversation or another account or tool ends the session: the next run is a session of its own ("2nd attempt" after a failure).
The header says the agent's role (and the review, for a reviewer) over "Agent of <epic>", and at the right the session's state and the right panel's button.
A running session opens at its end and follows it, a finished one opens at its start.
Only the runs of the open session are read, a page at a time: the running one live, the others newest first.
A run that ended with no events says its transcript was not kept.
A session that cannot be read says so, and is asked again every 10 s.
While Fleet is stopped nothing is read: the page shows what is in memory, says in one line that the rest can be read once Fleet starts, and marks the run it cut ("cut"), with no Continue in Terminal for it.
`CarrierCore/Epics/AgentSession.swift` decides the runs, the cuts and the header (`AgentSessionTests`), and `Carrier/Features/Epics/AgentSessionView.swift` draws it.

## Resume card

An epic stopped in needs-human shows a notice in its current step, under the agents (`CarrierCore/Epics/Resume.swift` builds it from the stuck kind, `Carrier/Features/Epics/ResumeCardView.swift` draws it as an `AlertView`): the reason as the title, one line of what resuming does for that kind, a warning when a person's input is needed and an error when something failed.
The errors (the red [attention colour](../glossary/app.md)) say their cause and how to fix it in that line, with the engine's own reason, selectable, under it; no error has a text field.
An authentication error names Settings › Providers when the agent's account was refused, and Settings › Identities when its GitHub identity was removed or no token could be made.
The same line is the epic's text in the menu bar menu and the notification; the Fleet home's row gives only the kind and the age, and the red is the one of the header, the home, the menu and the menu bar icon's dot.
It has a Resume button only when the engine's hello lists `resumeEpic` (`EpicStore.canResume`, read from the connection the epic poller uses) and Fleet is not stopping; otherwise the card shows the reason and the words with no button.
While Fleet is stopped, an epic that needs the person says to start Fleet to answer or resume it.
Resume opens a sheet saying what will happen; confirming sends `resumeEpic` with the epic's repository and number on a connection of its own (the engine answers when the epic has started, up to 30 seconds), the button reads "Resuming…" until then and until the snapshot shows the epic out of needs-human, or stopped again after the answer (kept in `EpicStore.resuming`, so selecting another epic and coming back does not lose it), and a refusal (`unknown epic`, `not stopped`, `github unavailable`, `did not restart`) is shown in words, in yellow, under the notice's line.

## Answering an agent

A stop of kind `agent_needs_human` or `triage_human` ends its step in the question and the chat's message box, one piece (`CarrierCore/Epics/EpicAnswer.swift` decides what shows and what is sent, `Carrier/Features/Epics/AnswerPieceView.swift` draws it).
It needs a running engine whose hello lists `resumeWithAnswer`; with any other, and for every kind but these and a [disagreement](#deciding-a-disagreement), the [resume card](#resume-card) is as before.
The question is the title when the agent gave options and its words fit a line; otherwise the title says who needs an answer and the words are under it.
For a triage that leaves the issue to a person the words are the ones of its session, not the engine's reason, which points to GitHub.
Everywhere else in the app that stop is "the agent needs you", with "Triage left a decision for you." where the reason goes.
The options, the text and the files can each go alone; files are uploaded to This Mac's `pending` folder as the chat uploads them, and a folder is refused, a saved draft that holds one too, which stays in the list.
A file that did not go up stays in the draft and is tried again from where it was; one that is gone says so on its chip.
The 8,000 characters, the 10 files and a file that cannot go are said before sending.
The draft is kept in the preferences, one for each epic and stop (`finishedAt` tells stops apart), so it survives another epic being selected and the app closing, and a new stop starts empty.
While `resumeEpic` is on its way the box says it is sending; a refusal keeps the draft and says why.
An answer the engine saved and has not restarted the epic on (`resume.savedWhileStopping`, `resume.savedNotRestarted`) counts as sent, and a line where the box was says so.
From then the agent reads "asked" and the step is no longer yellow, although the snapshot still says stopped.
When the reply is lost, another send waits: the draft goes if the `epic` reply lists the answer or the epic is no longer stopped, and unlocks if a minute later it still is.
The sent answer shows as "You" in its step at once and then as the `epic` reply lists it (`answers`), above the agent that asked, in done steps too; an epic resumed from GitHub shows none.
A side taken in a disagreement is one line under "You".
An answer just sent is never dated before the newest run, so it sorts above the agent that asked.
The notice of a refused folder or a failed dictation sits between the question and the message box, over no text.
Under the box, Resume without answering is still there for whoever did what was asked some other way.
It is disabled while the box has text or files.
The engine refuses a second resume of an epic while one is still being taken.
A newer answer replaces one that no agent received, and a resume with `from: 'ship'` and no answer drops an answer not yet handed over.
Minimized it is one line; Escape minimizes it.
The global dictation shortcut and Focus message box do not reach this box: its own microphone does.
Tested in `EpicAnswerTests`, `ResumeTests` (the request) and `EpicTimelineTests`; the view with the fixture states `ask`, `stopped` and `answered` of `timeline-epics.json` (`--fixture-epic 2268`, `2255`, `2269`).

## Deciding a disagreement

A stop of kind `review_limit` or `lead_limit` ends its step in the same piece and box, sent the same way, with three options built from the snapshot's `positions`: go with the reviewer (its open blockers), go with the builder (its last summary, or a line saying it left none), or let them go on with more reviews.
The option says how many only when `positions.more` does (the review limit: the engine's live `limits.maxReviews`, never the epic's `maxReviews`, which counts earlier grants); at the lead's limit it has no number.
The reviewer option names the lead reviewer or an extra reviewer by its name.
A side goes as `answer.side`, alone or with text and files.
Text or files with no option picked go as side `more`, so the decision reaches the builder and every later review.
Under "You", `more` with text or files reads "You decided the disagreement", since the engine cannot tell it from the option picked.
A position is cut at four lines, and "Show the full positions" shows while one does not fit them at the column's width (measured), opening both.
The box is marked "Both", since the decision reaches both, with the icon of the builder and of the reviewer it is with, from the epic's sessions.
Under it, Resume without deciding is the resume card's own Resume, disabled too while the box has text or files.
With no `positions`, no blockers or an engine without `resumeWithAnswer`, the [resume card](#resume-card) is all there is.
Fixture states `limit` (2256), `lead_limit` (2270), `limit_long` (2271), `limit_silent` (2272) and `limit_decided` (2273).

## No quota

A `usage_limit` stop ends its step in a piece with no text field (`CarrierCore/Epics/Quota.swift` decides it, `Carrier/Features/Epics/QuotaPieceView.swift` draws it): the account that ran out, its choices and Continue.
It needs a running engine whose hello lists `waitForQuota`; with any other, while Fleet is stopping, for a stop on a server error (`cause` `serverError`) and with nothing to offer, the [resume card](#resume-card) is as before.
Wait until the time shows only when the snapshot carries `quotaBackAt`, and sends `waitForQuota`.
Once that time has passed the title says the account has its quota back and the choice reads "Go on with" it: the same request, which the engine takes at its next check.
Each other account the epic declares (`options.names`), but the ones that already ran out in the attempt, is a choice: it sends `resumeEpic` with that account for every role that ran out (`needsHumanParams.roles`: `author`, `reviewer`, `lead` or an extra reviewer's key; `role` on an engine that names one) and `from` the stage that stopped; a stop at the lead goes back through the reviewers.
An account that ran out for any of them (`ranOut`, `outOptions`) is not offered: one choice moves them all.
A move from `fix` that the engine refuses because the author pushed before running out (`resume.pullRequestHeadChanged`) is sent again from `review`.
The lead and the extra reviewers need `resumeReviewerOptions`.
A refusal of the wait is shown in the engine's words, under the choices.
Under the choices, Resume on the same account is the resume card's own Resume.
An epic that waits (`resumeAt`, whoever scheduled it, `limits.autoResume` included) asks nothing: it is not in Needs you, Your turn, the menu bar's attention or its notifications.
Its step is paused, its agent says when it goes on (in the Time format's clock; "tomorrow" or the day when it is not today; "at the next check" once the time passed), and one line under it keeps Resume.
With Fleet paused or stopping the engine wakes nothing, so every place says it goes on when Fleet is resumed instead of a time.
In the sidebar it is in Working, holding no slot, and left halfway while Fleet is stopped, as its step is in the timeline.
The header and the home say "No quota"; the engine's reason is the header pill's tooltip and the resume card's detail.
Tested in `QuotaTests`; the view with the fixture states `quota` (`--fixture-epic 2274`), `quota-untimed` (2275) and `quota-waiting` (2276).

## Slices and findings in an epic's log

In the builder's session each slice is a glass card of its own, in the order it happened between what the builder said and did: its state, `#730` and title, a quiet line (the step it is on while it works, calls, edits, test runs, errors, the lane, when it ran) and its pull request with a dot for its state (merged, open, draft), which opens GitHub.
Tapping the card opens that subagent's **Subagent view** over the session, the one a row of the Subagents list opens in a conversation (`subagentWork(lane:in:epic:)` gives it the lane's own call groups, thoughts and messages, all the runs of a resumed subagent in one view, and `brief: nil`, wearing the same Brief card when a brief is present and none without one).
The window's header then has a ‹ Back button next to the sidebar's, the slice's title as the title (the subagent's own description when the slice is not in the epic's list), "<Builder or Reviewer> · <the epic's title>" under it and the state (Running with a timer, or alone while the lane's start has not arrived; Finished with its duration; Failed) at the right, with no Stop button; Back, or the ‹ Back to the session button where the message box would be, returns to the session.
In a reviewer's session a second card shows the review: its verdict ("Ready", "Changes requested"), the review's number and the reviewer's name, its blockers first and then its suggestions, each with its kind as a word, its id, a line, whether it is new, carried (still open) or fixed (verified by the next review, dimmed), and the whole row opens the discussion on GitHub.
An approval's suggestions wait behind one line ("4 suggestions").
The reviewer's verification (CI passed or no CI) is the foot of that card and opens on its evidence, so the reviewer's session has no separate "Completed" row (a stop keeps its row); the engine sends no commit, so the foot names none.
The fixer's session shows the same review's blockers with the ones the next review verified marked fixed, under its own result row.
A note "created 946 (branch)", which Claude Code emits when the agent publishes a change (`code_change_published`), is a quiet line with the pull request as a link; a skill, the closing result and Continue in Terminal are lines of the same card family.
The mark of a step says how it goes by its colour, in the header too: blue at work, green done or ready for test, yellow waiting for the person, red failed, grey to come; never the theme's accent, which can look like one of them.
The marks of the header and of the steps are one column, and everything a step says (its title, each agent, its account with its mark, its words, its card) starts at one edge.
How they are drawn is in [the look of the app](../ui.md#cards-in-the-feed).

## What an agent's session draws

An agent's session draws its work with these same views.
The engine's events (`ExecEvent`, from the harness parser) are turned into the chat's `ToolCall`s and `ToolGroup`s by `Transcript` and `flowItems` (`CarrierCore/Chat/TranscriptItems.swift`, `CarrierCore/Dictation/TranscriptFlow.swift`), so a run reads the same as in a session: one work card per run of calls, folded until opened (open already when Settings has Tool output on expanded), the agent's text as markdown, an error as the red banner.
An edit with a diff shows as a call with its diff inside the card, as in a session.
The newest run of a running session is live (shimmer, ring, glow), and a call that never ended in a session that is over shows as stopped.
A thought is drawn if the events carry one (`reasoning`; today's parsers send none) and follows Settings, Show reasoning.
What is only the epic's stays between the runs, in event order: notes (a change the agent published, "created 736 (main)", is a quiet line with the pull request as a link), skills as a row of their own, and a subagent's slice row, which opens its Subagent view.
A harness with no parser shows its summarised `tail` lines instead.
The calls are hidden when Tool output is hidden.

## Where it lives in the code

What the person sees: [an agent's session](#what-an-agents-session-draws) and [the log's slices and findings](#slices-and-findings-in-an-epics-log); the resume card words and request are tested, the sheet, its "Resuming…" state and layout not.
The rows, words and marks are two pure functions, `sliceCard(lane:)` (`SliceCard.swift`, `SliceCardTests`) and `findingsCard(_:stage:round:)` (`FindingsCard.swift`, `FindingsCardTests`, which also reads the golden epic reply); the views only for their heights (`LaneHeaderTests`).
The words of the whole area are copy keys (`epics*` in `design/copy/`), and `EpicsSpanishTests` and `EpicViewSpanishTests` render each function that builds a sentence in Spanish.
The timeline is one pure function, `epicTimeline` (`EpicTimelineTests` over `timeline-epics.json`, whose states `--fixture --fixture-epic <issue>` opens in the app); the epic's events become the chat's calls in `flowItems` (`EpicTranscriptAdapterTests`).

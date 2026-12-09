# Sessions

The Sessions home and the Archive; a session's conversation is in [chat](chat.md) and a new session in [new session](new-session.md).

## Sessions home

Selecting the Sessions row shows the Sessions home (`Carrier/Features/Sessions/SessionsHomeView.swift`; the values are `CarrierCore/Sessions/SessionsHome.swift` and `sessionGroups`): the title with its count ("5 active · 1 waits for you", "1 of 5 · …" with a filter on, "N results" with a search), one glass group with Search and Filter, and New session, which follows the Sessions flag and does nothing yet.
The list is grouped by workspace (or by age or status), one row per session with the state glyph, title, agent, the branch of a worktree session and the age; a session that waits for the person is orange and a click selects it.
Search is a field in the group (Escape or ✕ closes and clears it) that finds by title, workspace and agent across active and archived sessions, flat, with the workspace as a tag and archived matches dimmed and tagged.
Filter is one popover with the sort (`sidebar.sessionSort`, the sidebar's own, so both agree) and what to show by status and by agent; the button shows how many are on, chips under the header remove one each and Clear filters removes them all.
The search and the filters are not remembered.
Without sessions the page says "No sessions yet"; a search or filter that matches none says "No sessions match" with Clear filters.

## Archive

Selecting the Archive row shows the Archive page (`Carrier/Features/Sessions/ArchiveView.swift`; the values are `CarrierCore/Chat/ChatArchive.swift`, `archivePage`): the title with its count ("5 sessions", "N results" with a search), the same glass group with Search and Filter, and, on the right, Clear sessions…, disabled when nothing is archived.
Filter only sorts, by date archived (Last 30 days, Older) or by project, remembered in `SidebarStore.archiveSort` (the host does not say when a session was archived, so the date is the session's last activity).
Search finds by title, workspace and agent.
Nothing archived says "Nothing archived" ("Archived sessions are kept here."), a search with no result "No sessions match".
On hover a row shows Open (selects the session's conversation, read only: the session stays archived and the message box gives way to a notice with Resume), Resume (`archive` with false, then opens it) and Delete (asks first, then `delete`).
Clear sessions asks with an alert that names the count ("Delete all 5 archived sessions?", Cancel is the default button) and deletes all of them, not only what a search shows; a refusal of the host is told in an alert in its words.
Under each archived row a line says when the session will be deleted ("Deletes in 12 days", "Deletes soon" once it is due) or, for a session the clock spares because its worktree holds unsaved work, "Kept because its worktree has unsaved work" (`archiveNote`, `ArchivePage.notes`): the host's `list` rows carry `kept` and `deleteAt`, and a host that leaves them out reads as not kept and no date, so the row has no line.
On a row of the sidebar's list the pointer brings Pin (Unpin), Snooze and Archive in place of the age, the three the context menu has (`SessionRowView`, `hoverActions`); the column keeps the room of the three buttons, so the title does not move, and a refusal of the host (an archive of a working session) is told in an alert as the menu does.
Archiving (or deleting) the session that is on screen takes the window to a new session, so the next task starts there instead of the conversation staying (`WindowShell.sessionRemoved`).
## Snooze

Snooze puts a session off until a time: the sidebar's list leaves it out and the Snoozed section has it until then, when it comes back to the list by itself.
It is the clock button of the row's hover (between Pin and Archive), which opens the menu of `SnoozeMenu` (`Carrier/Features/Sessions/SnoozeMenu.swift`): This evening (6:00 PM, not offered once it is past six), In 1 hour, In 3 hours, Tomorrow (9:00 AM), Next week (Monday 9:00 AM), each with the hour at its right, and Custom…, which swaps the list for a date and an hour to pick (`snoozeOffers`, `snoozeDate`, `CarrierCore/Sessions/Snooze.swift`, `SnoozeTests`).
The row's context menu, in the sidebar and on the Sessions home, has a Snooze submenu with the same five options (Bring back, for a snoozed row), and no Custom…, which needs the popover.
Only a session with nothing pending can be snoozed, as only one can be archived: while it works, waits for an answer or has a subagent running, the clock button and the menu's options are off with the reason as their tooltip ("Stop the session to snooze it"; `snoozeBlock`).
A background process does not block it, and snoozing leaves it running.
A snoozed session that starts to work or to wait (it was opened from the Snoozed section and answered, say) is back in the list at once, and so is one that is archived (`activeSnoozes`): a session that needs the person is never put off.
Snoozes are kept on this Mac, in the preference `sidebar.snoozed` (`SnoozeStore`; `id=seconds` pairs, as the pins are ids), and not by the host: they survive a relaunch, and `PanelModel` sets `SessionRow.snoozedUntil` from them each time it reads the lists and wakes the first one when its time comes (`scheduleWake`).
A snoozed row leaves the sidebar's list, the counts (the badge of Sessions, the sessions that wait), the groups and the status menu's list; on the Sessions home it stays, dimmed and tagged "Snoozed", with when it comes back where the age would be.

The Snoozed section is the Archive's section for the other list (`FootSection`, one view for both, `kind`): it is in the sidebar's foot above the Archive, only while a session is snoozed, with the same row (the clock icon, the count, the magnifier on hover), the same list under it (grouped by the day they come back, Today, Tomorrow and Later, soonest first; no sort, as there is nothing to choose) and the same way to unfold: pressing the row.
Only one of the two is unfolded at a time (`OpenSection.snoozed`).
Its rows bring Bring back (the `undo` glyph) in place of the time, which ends the snooze now, and choosing one opens the session with the section still open (`WindowShell.chooseSnoozed`).
A session snoozed from the list flies to the Snoozed exactly as an archived one flies to the Archive, and the section takes the hit as it lands (`SessionFlights`, one `FootKind` for each section).

A row is drawn so that it moves as one piece when the list moves (a session archived, one that changes group when its state changes): its second line, where it works, is an icon and a text side by side (`SessionRowView.place`, `meta` of the Sessions home), never one `Text` with the icon inside it (`Image(inline:)`), which SwiftUI draws apart from the row and animates on its own time, so that line crossed over the title while the rows moved.
The Archive section's rows bring Restore (`restores`, the `undo` glyph) in the same place, and it puts the session back in the sidebar's list (`SessionActions.restore`; a refusal is told in an alert); they are not inside a button, so the hover can carry it, and choosing the row still opens the session read only.
The Archive row has no chevron: pressing the row unfolds and folds its list, and the page of the Archive is opened from the View menu's Archive (⌘5).
VoiceOver reaches the same through the row's Fold / Unfold action.
The Archive is only in the sidebar while something is archived: the first archived session brings the section in (it reveals over 0.3 s, and the row waits for it, then flies), and restoring or deleting the last one takes it out, folded for the next time.
When a row is archived from the sidebar's list (`SessionFlights`, `FlightsLayer`; a snoozed row goes the same way to the Snoozed) it goes in two moves, and nothing crosses it.
First the row shrinks where it stood (0.22 s): its copy, an opaque card in the sidebar's color, narrows over it until only the project's icon is left, and the row stays in the list, hidden, so the ones under it do not move (`PanelModel.refreshUnread` holds it as not archived until then, whatever the host says).
Then it is let go: the icon flies to the Archive's icon (0.42 s, whole until the last fifth of the way, with a shadow, so the rows it crosses never show through it) while the hole closes and the rows under it move up.
The first archived session brings the Archive section in at that moment, and the icon goes to where its icon will be.
As it lands the Archive's row takes the hit: a dip of 3 pt with a spring back, a 2.5 % swell and a flush of the accent that fades in 0.7 s; the count rises then, and not when the host answers.
A refusal of the host before the row is let go keeps the row where it was.
Settings' preview draws the row without the buttons.
Settings > Sidebar's preview shows three rows (idle, Done, Needs you); Reset of that page also clears the remembered width (`Preference.sidebarWidth`), which the window reads at launch.
A "Base folder" session says it with a folder mark, as a worktree's branch has its own.

A session whose turn ended and that the person has not opened since (`SessionRow.unread`, `SessionStatus.unread`) says "Done" in green, with how long ago it ended beside it in the colour of a time, in the place of the time (on the second line, as the word alone, when the time is switched off), as "Needs you" does in orange; opening it brings the time back.
"Needs you" is for a permission or a question the agent is blocked on, "Done" for a turn that simply ended.
When the turn ends while the row is on screen, the icon's glow turns green and goes once round, fast, from where the arc was (`WorkingRing`, `finished`); with Reduce Motion the lap is skipped and the word still appears.
What was seen is kept in `sessions.seen`.
A terminal's row does not say that a command ended: it says its name and folder, and what runs in it is its icon ([terminal](terminal.md)).
A list the host does not answer (not started yet, being replaced) changes nothing: the lists keep the last rows and no mark is lost, and before the first list that answered nothing is pruned or stored.
When the check of the chat host at open answers, the window's session list is read at once and not at the next tick.

The title of a row (`RollingTitle`) rolls when it changes: the new words come in from below and the old ones leave above, as the words of a run's line do (a crossfade with Reduce Motion).
"Regenerate title" in the row's menu shows it waiting while the host writes the new one (`TitleRegeneration`): the title goes quiet and shimmers for at least two seconds, even when the model answers at once, and for as long as the model takes when that is longer; then the new title rolls in.
The title just written is held for ten seconds, until the list has caught up with it, and a refusal of the host (no generator chosen, no model answering) stops the wait, leaves the old title and is told in words.
The window's own title in the toolbar is the system's and changes at the next read of the list, with no effect.

A row of the sidebar's list has room around its lines (`Density.sessionRowPadding`: 12 points, 7 compact) and the branch in monospace.
A session that has a pull request, or lines it changed, has a third line: one capsule (`SessionWorkPill`) with the pull request ("#412 · ✓", "#979 · CI ✕", "#412 · CI running", "#983 · Draft", "#88 · Merged"; a click opens it) and the lines it changed as "+86 −12", then the providers, which go down from the second line with it; with only one of the two, the capsule has only that one. The only colour is a dot before the pull request (green open, red failing, purple merged, a hollow grey ring for a draft or a closed one); the words are grey. The capsule is always laid out, so nothing moves: it has no fill at rest, a quiet one under the pointer and a lighter one on the selected row.
Without either the row has two lines, as before.
While the session has a background process (`SessionRow.processes`) its row carries a still mark (`SessionProcessMark`) at the right of the second line, before the providers: the terminal glyph and how many, in a small grey capsule with no colour, no motion, no ring and no clock.
The providers are the marks of the accounts the session has worked on, one per account, as each one's identity in `providers.json` says (the host's `providers` names a chat agent for each; a harness stands for an agent that is no longer listed).
The providers go down to the third line when the row has one, and the mark has the second line to itself; the title and the time keep their line, so Pin and Archive never cover it, and a long place is cut by the mark and not the mark by the place.
It shows from one process on, also while the model works a turn (beside the arc and the stopwatch), and is not there with none; VoiceOver reads "1 background process" or "N background processes" in the row's label.
Both come from the host's `list` (`pr` and `diff`, read by git on this Mac and by the person's own `gh`; the host does not wait for them, so a row has them a few seconds after it appears); a host that does not say leaves the row as it was, and the Archive section draws its rows without the third line.
Settings › Sidebar › Session rows has a switch for the chip (Pull request) and one for the lines (Lines changed), both on (`SidebarStore.showsPullRequestKey`, `showsDiffKey`; `SessionRowParts`, `SessionRowContent.hasThirdLine`): with one off the third line has only the other, and with both off the row has two lines again.
A card opens when the pointer rests on a row (`hoverCard`, `HoverCard.swift`, an `NSPopover`) and takes no click from the window under it: its behavior is `applicationDefined`, so the system does not close it for a click outside it, which swallowed that click (the first click on a row or on its Archive did nothing while the card was open), and it ends itself with the first click or scroll in the window, the click going on to the row, or when the app goes to the background.
The card (`SessionPeekView`) says what the row's third line says, whatever the switches: the state in the row's colours (violet while it writes, cyan while it waits for what it started, orange when it waits for the person, green for Done), the pull request's chip with its lines (the lines alone for a session without one) and, while the agent waits for something it started, what it waits for (up to three, with "+n more"), and the processes in a line of their own ("Running", a grey terminal glyph before each name, up to three with "+n more", not in the cyan of work); a path and a branch are in monospace.
For a worktree the card says "Worktree of <project>", the branch with "cut from <branch>" under it, and the folder by its name with the whole path under it (`CardFact.detail`), so two worktrees of one project are told apart.

A session that works keeps its place in the lists: the host moves a session's last activity with every event of its agent, so two that work at once would swap places over and over in a list that puts the newest first.
While a session works, waits for the person or waits for what it started, the lists place it by the time its turn began, as the app first saw it (`SessionRow.orderedAt`, held by `WorkingOrder` in `refreshUnread`), whatever its agent does; when it stops it has its last activity again and takes its place once.
The sidebar, the Sessions home, its search and the next and previous session shortcuts all order by it (`SessionRow.sortedAt`), the age buckets too, so a session does not change bucket because its agent spoke.

A session whose turn ended while the agent waits for agent work it started (a subagent, a workflow, a teammate, a remote agent) is working, not idle: `SessionRow.background` is what the host's `list` says, and `isWorking` is true while any of its tasks has `agentWork` ([0056](../adr/sessions/0056-a-session-is-working-only-while-the-model-acts-and-a-background-process-does-not-hold-it.md)).
Its ring and its clock go on, in cyan and not in the violet of one that writes, it is in the Working group, it can be stopped (Stop in its menu, which stops those tasks) and it cannot be archived or deleted ("Stop the background task to archive it"), and it is not "Done" until the last one ends.
The Claude adapter decides which task is agent work, and the app only reads the `agentWork` of each `BackgroundTask`; a host that does not send it reads as agent work, as before.
A task with `agentWork` false is a background process (a command, a monitor, a dev server): it does not hold the session, so one left with only processes is Done while unread and idle after, with no ring and no clock, in its age group and not in Working (`SessionRow.processes` lists them, for the views that show them).
A session that waits for the person is still waiting whatever it runs, and one in a turn is working whatever its tasks are.
A session with only processes can be archived or deleted: `processesStopped(row)` (`ChatArchive.swift`) names what that stops, the app asks first ("This stops pnpm dev", up to three names and "+n more", as the hover card does) wherever the archive or the delete is started (the row's Archive button, the context menu, the Sessions home and the archive page, and the delete's own confirmation, which gains the line), and the host stops each process through `stopTask` before it closes the session; a session with no process is archived without asking, as before.
`archiveBlock` reads agent work alone, so a session with a subagent still cannot be archived.

In the conversation, the host's background tasks (`ConversationModel.background`, from the `session` summary of the `events` reply, or from `list` for a host that does not say) are said by the header: the Subagents segment for the agent work and the Processes segment for the processes, each with its list and its Stop.
Nothing sits over the message box for them: a message is sent at once while subagents run.

Archiving is felt at once: the row is drawn archived as soon as it is asked (`SessionActions.archiving`, put on the list by `refreshUnread`), the host answers without waiting for the agent to end, and the lists are read again right away (`ChatLink.refresh`) and not at the next tick.
A session that works or waits for an answer cannot be archived (the host refuses it), and a session with running subagents counts as working after its turn ended, so it is drawn working and cannot be archived or deleted until the last subagent ends (a session with only background processes is not blocked, see above); so the Archive button of the hover, the one of the Sessions home and the item of the context menu are off, with the reason as their tooltip ("Stop the session to archive it"; `archiveBlock`), and the shortcut says it in an alert.
If the host refuses anyway, the row comes back and an alert says why.
A row that leaves the sidebar's list (archived, filtered out) and a group title that goes with its last row use `.reveal`: they give their height back while they fade (the row also slides 14 pt to the right), so the rows under them close the gap without passing over them; a row that comes in grows the same way.
With Reduce Motion it is a plain fade.
Put to sleep, a snooze or any other way a row leaves takes this same transition, since it is on the row and not on the action.

A row of the Sessions home says what the sidebar's row does (`SessionHomeRow`): the icon with its violet ring while the session writes and its cyan one while it waits for something it started, what takes the time's place at the right (`SessionTimeLabel`, shared with the sidebar: "Needs you", the stopwatch, "Done" or the age), and, on the line of where it works, the branch in monospace, its turns and model, its pull request's chip and the lines it changed.
Under the title it says what the agent last wrote, in up to two lines, or what the session is doing (`SessionRow.homeStatus`, tested in `ChatSessionsTests`): "Working" in violet while a turn runs, as its icon says, with the agent work it also waits for beside it in cyan ("Working · Waiting on review"); "Waiting on review" alone in cyan once the turn ended and a subagent still runs (the cyan ring); "Waiting for you" in orange while it waits for an answer.
A background process is never named there, it has its own mark.
The home shows the pull request and the lines whatever the Sidebar switches say: those are for the sidebar's rows.
Its row carries the same still mark of the background processes as the sidebar's (`SessionProcessMark`), at the right under the time, before the providers, but with room to name them in the count's place ("pnpm dev, tsc +2 more", `SessionRow.processNames`, cut at 200 pt); VoiceOver reads "N background processes" in the row's label.
Under the pointer the time, the mark and the providers give way to Pin, Snooze (the clock, which opens `SnoozeMenu` and is off with its reason while the session works, waits or has a subagent running) and Archive; a snoozed row has Bring back in the clock's place, and an archived one Restore.

A session row's context menu (`sessionMenu` in `CarrierCore/Chat/ChatArchive.swift`, tested in `SessionMenuTests`) is in four groups: Stop (while it works), Pin (Unpin), Mark as unread (Mark as read once it has the dot) and Send to sleep; Rename and Regenerate title; New session on its branch, Project settings…, Open in Terminal, Copy (path, branch name, session id) and, on the home, Filter; Archive (Restore for an archived one) and Delete….
Send to sleep (`SessionActions.sleep`, the host's `close`) closes the session's agent now, as the idle clock does after ten minutes, and the session stays listed as asleep until a message wakes it where it left off. It is only offered while the agent is idle and awake: one that works or waits ends with Stop or an answer (closing it would cut the turn), one asleep already has nothing to close, and an archived one has no agent.
In the sidebar and on the home (`inWindow`) the menu also has Mark as unread, which forgets what the person saw of the session (`PanelModel.setUnread`), so it is unread again when it is idle and answered; it is off for the session that is open, since opening one marks it read. It is not in the Archive.
New session on <branch> (or New session in this project for a session that works in the folder itself) opens the new session draft in the session's project with a worktree cut from that branch (`NewSessionModel.start(in:branch:)`: its local branch, else the remote one; a branch the folder no longer has leaves the draft as the project sets it). It sends nothing until the person writes a message. An archived session has none.
Project settings… opens the project's page in Settings; it is only there when the session's folder is in Carrier's list of projects.
Delete… asks first, naming what its worktree holds (`deleteSessionQuestion`), as it did for an archived session, and, before that, what it stops when the session has processes (even with the question switched off in Settings), and is off while the session works or waits, with the reason as its tooltip, like Archive.
`SessionActions` (`CarrierCore/Chat/SessionActions.swift`) runs archive, restore, delete and clear through `ChatHost` and tells `SocketChatHost.refreshSessions(archived: true)` after each, so the Archive row's count is right within a second.
Before a Delete and before Clear sessions the app asks the host `deletePreview` (`SessionActions.confirmDelete` and `confirmClear`; the words are `deleteSessionQuestion` and `clearSessionsQuestion`): a session in a worktree says "3 uncommitted files and 2 commits that exist nowhere else will be removed with its worktree" (or only that its worktree will be removed when it holds nothing to lose), a session in a base folder keeps the plain text, and the Clear alert adds how many of the sessions work in worktrees that would lose work and the totals of files and commits; if the preview itself is refused or the host does not answer, that is told in words and nothing is deleted.
A refusal of `delete` (a worktree that cannot be removed) is told in the host's words and the session stays in the list.
The fixture host answers `deletePreview` from `chat-delete-preview.json`.
It keeps the changes in memory and refuses to archive or delete a working or waiting session, as the real one does.
`--smoke-window` ends by selecting the Archive and printing an `archive:` line (the count, the groups, `listed` or the empty state, and whether Clear is enabled) and the layout again.

## Conversation

The conversation of a session, changing its agent and the context and limits beside the microphone are in [chat](chat.md); an epic's Agent output is in [epics](epics.md#the-epics-agent-output).

## How the app reads the chat host

`ChatLink` (`CarrierCore/Connection/ChatLink.swift`) is the one reader of the chat host's socket, one per socket path (`ChatLink.link(for:)`), and `SocketChatHost` goes through it for what the app asks again and again: `list`, a conversation's `events`, the hello's capabilities (`capabilities()`) and the sessions' updates (`sessionUpdates()`).
Everything else (`send`, `resume`, `usage`, a clone, `health`...) is an action and keeps one connection per request, as before.
The host answers a connection one request at a time, so only requests that return at once go over the kept connection.
Two costs are known and accepted.
A host that is wedged (it takes the connection and does not answer) holds the requests queued behind the first one: each pays up to its own 5 s timeout in turn, which drops the connection, so with N open conversations the last poll of a round waits about 5N s.
A caller whose task is cancelled still waits for its reply or the timeout (the continuation is not cancellable); nothing is left half-read, and the next request is not affected.

- **One connection, one hello.** The connection is opened on the first read, its hello is read once and kept, and its socket work runs on a queue of its own (`ChatConnection`), so no thread of the cooperative pool waits on it. A connection whose host closed it (a stopped host, a replaced one: the app replaces a host when `carrier` has a newer version) is seen before it is used (`ControlClient.peerClosed`), opened again with a new hello, and a request that finds it closed anyway is made once more on a new one. A timeout or a bad line drops it; an error reply does not.
- **Capabilities** come from that hello, so `UsageStore`, `HealthStore` and a conversation's first poll open no connection for them.
- **Two asks for the same list at the same time share one request** (`list(archived:)`; the active and the archived list are two requests).
  A message sent to a session that may have been closed asks the active list (`deliver`) and can join a read that began a few milliseconds earlier: against a rule that closes a session after ten minutes idle, the window is too small to matter.
  A `refresh` ends the sharing: a read that began before it still answers its own callers, and the ask after it is a read of its own, so a list read before an archive is never taken for the one the refresh asked for.
  A conversation's `events` are not shared: each open session has one reader, and `ConversationModel.poll` never reads one cursor twice at a time.
- **The sessions are read by one loop for everyone who listens** (`sessions()`; the sidebar's `ChatSessionsPoller`, `watchChatSessions` for the notifications and the menu, and `NewSessionModel` while a repository waits to be watched). It starts with the first listener and stops with the last. A listener gets the last update at once (`replayed`, never `authoritative`), then one at each read, always the newest.
  The notifications' listener lasts as long as the app runs, so the loop, and the archived list every 60 s with it, goes on with the window closed.
- **The pace** is `PollPace.seconds`: 2 s in front, 5 s behind another app, 10 s in Low Power Mode. While the host does not answer the wait doubles with each miss (the first miss waits twice the pace: 4 s at a pace of 2 s) up to 10 s while the window is in front or on screen (`PollPace.looking`), so a host restarted by hand shows within 10 s, and up to 30 s while nobody can see it (`sessionsPollWait`); the wait ends at once when the app starts or replaces the host (`ChatHostStarter`) and when the window comes to the front.
- **The archived list** is read every 60 s, in the same cycle after an archive, a restore or a delete of the app's own (`refresh(archived: true)`), and when a session leaves the active list without being in the archived one, so a session that something else archived is never missing from active plus archived (what `CarrierTerminalStore.reconcileKnownSessions` prunes by). `SessionsReader` holds these rules.
- **A miss is told once**, here: the update carries the last good lists with `stale` (never an empty list for a host that did not answer; empty with `stale` only when none was ever read), the first miss after an answer is logged, and the ones after it add nothing. A listener ignores a stale update: the sidebar keeps its rows and what the person has seen, and the notifications keep their last list (the Mac is let sleep: `KeepAwakeController.sessions(working: 0)`).
- **`authoritative`** is true only for a cycle that read both lists and the host answered: what feeds the terminals' pruning.
- **`readAt`** is when a read began. `NewSessionModel` looks only at reads that began after the session was opened, as a list read before it cannot say it is gone.
- **The keep-alive of a session is not the link's.** The loop names no session, so it renews none; a conversation's own `events` do. The kept connection counts as a client of the host for as long as the app runs, so the host does not end itself while the app is open (as the polls every few seconds did not let it) and ends itself after the app quits.

A host that is not a `SocketChatHost` (a test's fake) gets a default `sessionUpdates()` that reads `list` at the same pace and by the same rules.
`ChatLinkTests` runs the link against `FixtureServer` and `TestServer` with a ticker in place of the wait; `ChatSessionsTests` has the reader's rules.

# App

**Call group** - A run of the agent's tool calls (and thoughts, when the events carry them) with nothing between them but other calls, drawn in an epic's agent session and in a session's conversation as the same one glass card: "Ran 4 commands" (or Explored, Changed, Worked), what it counted, "N failed", and a timer and shimmer while the agent works in it. It folds until opened and then lists its steps. A message, a note, an error, a skill or a slice ends the run; a lone call is a group of one.
_Avoid_: batch (that is slices started together), step, turn.

**Slice card** - The card of an epic's agent session that stands for one subagent building one slice: its state, its slice and title, its counts and pull request, placed in the log where the slice was taken and opening the subagent's view on its own calls.
One card per subagent; a resumed one is still one card.
_Avoid_: lane (the place it runs in), lane card, task.

**Subagent view** - What replaces the conversation when a row of the Subagents list is opened: the window's header with a ‹ Back button, the subagent's title, its state and Stop, and the subagent's own brief, call groups, thoughts and messages drawn as the main agent's are.
It is read only: a subagent cannot be written to from the host.
_Avoid_: subagent tab, subagent panel, subagent session (it has none of its own).

**Subagents button** - The segment of the window header's glass capsule that stands for the subagents the open view launched (the session's own, or a subagent's own when a subagent view is open): a robot, the count running now (its icon in the accent while above zero) and, smaller and grey, a check with the count finished. A thin arc turns around the capsule while a subagent runs, and when nothing runs the segment is quiet, with a small red dot if one failed. It opens its own popover, the Subagents list, and it stays in the header while a subagent view is open.
_Avoid_: subagent cluster, subagent dock, agents button, roster.

**Subagents list** - What the Subagents button opens: the subagents that view launched, those running first under Running (tinted rows, timer, Stop) and the finished ones below under Finished (dimmed, with a check, a warning or a stop mark, and how long ago), with Clear to hide the finished. A subagent launched by another subagent is not listed here: it is seen by opening its launcher.
The launch that runs comes first and the finished ones below, each under a line with its age and count.
It is the only place where a session's subagents are listed, and tapping a row opens the subagent view.
_Avoid_: subagent popover, subagent panel, subagent menu.

_Avoid_: round, batch (that is slices started together), wave.

**Brief card** - The glass card at the top of the subagent view with what the subagent was given ("Encargo" in Spanish): it stays at the top while the subagent's work scrolls under it, shows two lines until opened and wears the person's Surfaces setting like every card of the conversation. The slice card's subagent view wears it too.
_Avoid_: brief bubble, prompt.

**Kind chip** - The small label at the start of a live line that says what the agent is waiting on: Thinking, Read, Search, Edit, Shell, the server of an MCP call, "N subagents" or "Needs you".
The timer beside it is the running call's.
_Avoid_: badge, tag, status.

**Your turn** - The Carrier home's list of what needs the person: epics in human intervention and engine problems, each with its action, with the finished epics waiting to be tested under their own title, Ready for test. It is not a status list; the sidebar already says which epics exist.
_Avoid_: inbox, notifications, to-do.

**Epic timeline** - The page of an epic as one vertical line of timeline steps, read from the bottom up: done ones folded, the current one large, what is to come on top.
_Avoid_: steps bar, pipeline, lanes, history.

**Timeline step** - One stop of the epic timeline, as a person reads it: a verb while it is current (Reviewing) and a noun before and after (Review 2).
It is not a stage: a review and the fixes it asked for are one step, and Ready for test and Merged are steps with no stage.
_Avoid_: stage, phase, round (the engine's word, never shown).

**Running epic card** - The Carrier home's card for an epic that is running: its progress and one row for each agent working on it. A dashed card after the running ones stands for free room and names the next queued epic.
_Avoid_: slot tile, agent list.

**Sidebar group** - A section of the Carrier section's list in the app's sidebar that collects epics by state (Needs you, Ready for test, Working, Up next, Finished) or, when asked, by repository. Every group collapses; Finished starts collapsed.
_Avoid_: category, folder.

**Carrier home** - (The Fleet home on screen.) The page of the Carrier world, opened by selecting the Carrier section: what the Overview was (Your turn, Ready for test, the running epic cards, up next, the watched repositories) and, first, the block of controls (Check now, Pause or Resume, Stop, Start), which it has in every state. The Sessions world has its own, the Sessions home.
_Avoid_: Overview (its old name), dashboard.

**Sessions home** - The page of the Sessions world, opened by selecting the Sessions row. An empty state ("No sessions yet") until user sessions exist. The Carrier world has its own, the Carrier home.

**Archive page** - The page opened by the sidebar's Archive row, which stands on its own outside Sessions and shows the count of archived user sessions. An empty state until user sessions can be archived.

**Carrier section** - The sidebar section for the automation, drawn like every other: an icon, the title Fleet, the [Fleet badge](orchestration.md), a play or pause button, the search and group-by actions, and its slots as bars at full width, grey while nothing runs. It shows no counters: the groups under it carry their own counts. Selected, it unfolds into the sidebar groups and the Carrier home shows in the centre. Only one of the Sessions, Carrier and Archive sections is open at a time.
_Avoid_: Carrier card (its old name, when it was a filled card with counters), status bar, footer, pill (the pill is the engine's state inside the section).

**Sidebar section** - A destination of the sidebar that is drawn as an icon, a title and its actions, with no fill at rest and a light grey fill, never the system blue, only on that row when it is selected. Sessions, Carrier, Archive and Settings are sidebar sections; Sessions, Carrier and Archive unfold a list under the row that has no fill of its own, a search field under the row, and an empty state when there is nothing to list or nothing matches.
_Avoid_: card, tab, panel.

**Attention colours** - The two colours the macOS app uses for an epic that cannot go on alone: yellow when a person's input is needed (the review limit was reached, the agent asks for help), red when something failed (retries exhausted, a timeout, failed authentication, a workspace problem, an invalid pull request, a missing skill, an error of Fleet itself, a review without its verdicts). A kind the app does not know is yellow, because a person has to act either way. Cancelled is neither: nothing is asked and nothing failed, so it is grey. Both colours still sit under the same "Needs you" group; only the colour tells which of the two it is.
_Avoid_: warning colour, error orange, problem state.

**Settings group** - One part of the Settings sidebar, with a heading or without one. A divider splits the sidebar in two: the server's side above it (the Server tile alone, Remote Hosts alone, Work and Fleet) and this app's below (General to Keybindings with no heading, Workspace, Voice, System). Work and Fleet hold the pages of This Mac's server (the accounts of `providers.json`, the sessions' ages, the projects; and, in Fleet, what it watches, who works on an epic with the identity it reads GitHub as, and how it runs, with its logs). The Engine page is gone: what the app chooses about starting Fleet and the programs it runs is on the Server page. Below the divider are how the app looks and behaves, the chat, the sidebar and the terminal, dictation and calls with their audio, keeping the Mac awake, the permissions and About. A page belongs to one group.
_Avoid_: tab (a page is a row of the sidebar, not a tab), section (that is a part of a page, or a sidebar section), category.

**Terminal owner** - The Carrier context that owns a set of embedded terminal tabs (`session` for a chat session, `epic` for an epic's Continue in Terminal, or `terminal` for a standalone terminal of the sidebar), defining their lifecycle boundary and default working folder.
_Avoid_: project workspace (in Carrier UI and docs, workspace means the project folder), thread, terminal parent.

**Terminal tab** - One named workspace item inside a terminal owner's strip that holds a binary split tree of one or more terminal panes, tracks its active and zoomed pane, and can be reordered, restored on launch, or closed as a unit.
_Avoid_: terminal session (session already refers to an agent conversation).

**Terminal pane** - One live shell inside a terminal tab, held by a `TerminalSession` that keeps its state, scrollback, folder and running status while the pane is split, resized, focused, moved across split edges or tabs, or closed.
_Avoid_: panel, split (when naming the leaf terminal itself).

**Keep awake** - Holding the Mac from sleeping on its own, with the system's power assertions and no password, so a long job is not cut by sleep.
It is asked for by hand (a length, or no end) or, with its switch on, by the agents working (an epic running or a chat session working, and for a grace after).
It pauses on a low battery as the person set it, and it does not stop the lid or Sleep in the Apple menu.
See [keep-awake](../macos/keep-awake.md).
_Avoid_: caffeinate (the command it replaces), prevent sleep, wake lock.

**Terminal group** - A named, coloured and collapsible header in the sidebar's Terminal section that collects standalone terminals, with a count and pills for those that need you, failed or are done. It is only how the list is organised: it owns no terminal and no folder, and it is flat (no group holds another). Pinned terminals and groups are listed first under `Pinned`; a pinned terminal also stays in its group.
_Avoid_: workspace (the project folder), sidebar group (the Carrier section's states), folder, tab group.

**Terminal template** - A saved, named list of terminals (each with its splits, folders and commands) with a colour and an icon, that starts a terminal group in one step; a group becomes one with Save as Template.
_Avoid_: preset, layout, workspace.

**Terminal style** - How a terminal pane works, one setting of the terminal: `carrier`, where each command is a block and the person types in a native command line at the bottom, or `classic`, the shell's own prompt in a plain grid.
A pane that runs a command is always classic.
_Avoid_: mode, theme (that is the colours), skin.

**Block** - One command in a `carrier`-style terminal: a header (folder, git, node), the command, its output and a status bar with the exit code and duration, drawn as a unit and known to the app through the shell's own signed reports.
_Avoid_: card (a pane is the card), cell, entry.

**Command line** - The native text field at the bottom of a `carrier`-style terminal where the person types a command, with history, suggestions, Tab completion and the context chips above it; the shell receives the line when it is sent.
_Avoid_: prompt (that is the shell's own, drawn only in `classic`), input box.

**Command pane** - A terminal pane started with a program to run (`claude`, `pnpm dev`, Continue in Terminal) instead of the person's shell; it is a classic terminal, closes on a clean exit and holds on a failure.
_Avoid_: run pane, task terminal.

**Command palette** - A box that floats centred over the window, opened by a key, where the person types to narrow a list of places to go to and actions to run, and picks one with the keyboard.
It only reaches what the app already has (it adds a door, not behaviour), and it lives inside the window.
See [command-palette](../specs/command-palette.md).
_Avoid_: command (alone: a chat command is the message box's slash command, a shortcut action is a row of the Keybindings table, and the command line and the command pane are the terminal's), spotlight, quick switcher, command bar.

**Fleet setup** - The wizard that makes `engine.json` from the app, shown in place of Fleet's pages when the host has none (the Fleet home, and each Fleet page of Settings behind a "Set up Fleet" button). Me mode has four steps (who, providers, repositories, summary) and Bots mode five (an identity per role comes after who); from the second step "Skip the rest" saves the choices made with the defaults, and Finish saves them. It asks the host to create the file (`createEngineConfig`) and never replaces one, and it leaves Fleet stopped: starting is the person's switch. Not the [onboarding](../macos/onboarding.md), which is the app's first run. See [0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md) and [Fleet](../macos/fleet.md).
_Avoid_: init (that is `carrier init`, the terminal's way to the same file), onboarding.

**Fleet mode** - The first choice of Fleet setup, Me or Bots: how Fleet appears on GitHub. Me posts every role under the person's own `gh` login, so a review can only comment, since GitHub does not let an account approve its own pull request; Bots posts the Author and the Reviewer (and the Lead reviewer, when there is one) as separate Agent Forge bots, so a review can approve. The mode is not saved: the file holds only the identity of each role, and the mode is what the setup asked to get there.
_Avoid_: profile type, account type.

**Onboarding** - The first-run flow: five steps (welcome, agent, access, look, system permissions) that replace the window's sidebar and page until the person finishes or skips, and that they can open again from the Carrier menu or Settings › About.
Skipping and finishing both mean the person has seen it, so it does not open by itself again; an install that was used before it existed is marked as seen without showing it.
See [onboarding](../macos/onboarding.md) and [0083](../adr/app/0083-the-first-run-is-a-full-window-onboarding-that-marks-itself-done-on-skip.md).
_Avoid_: setup wizard (nothing is installed or required), welcome screen (that is its first step), tour.

**File explorer** - The read-only panel to the right of a session's conversation that shows the folder the session works in: a tree, a preview of the open file, a Changes tab with its diff and a quick open. It opens from the Files button, which sits with the Terminal button, or from a file link, and it is drawn from what the session's host answers, so it works for a session of any host ([0091](../adr/app/0091-the-explorer-shows-only-the-sessions-folder-and-only-reads-it.md), [0093](../adr/app/0093-the-explorer-reads-through-read-only-requests-of-the-sessions-service-that-name-a-session-and-never-a-path-of-this-mac.md)).
_Avoid_: file browser, Files view, Files panel.

**Session root** - The folder the explorer reaches: the session's workspace, or its session worktree, on the host that owns the session. A path is inside the session or outside it, and only what is inside opens in the explorer.
_Avoid_: project folder, base folder (that is the workspace's own folder as opposed to a worktree made from it), working directory.

**File link** - A file or folder the agent writes in its text, drawn as a link when the host says it is there. A click opens it in the explorer if it is inside the session root; outside it, on This Mac, it shows it in Finder, and on another host it is no link. On This Mac, ⌥-click shows it in Finder and ⌘-click opens it with the system's app when it cannot run.
_Avoid_: file reference, path link.

**Changed file** - In the explorer, a file that differs from the state of the session root when the session began, read from git; it is marked in the tree, counted and given a diff, and it never says who changed it ([0092](../adr/app/0092-the-explorer-marks-what-changed-since-the-session-began-from-git-and-never-says-who-changed-it.md)). A folder with no git has none.
_Avoid_: modified file, dirty file, edited file, touched file.

**Generated folder** - A folder a program makes (dependencies, build output, caches) that the explorer does not show: one whose name is on the list of generated ones and that git ignores, or, in a folder with no git, whose name is on the list. A link into one opens the file anyway, and the Show generated switch turns the filter off.
_Avoid_: ignored folder (an ignored file such as `.env.local` is shown), build folder.

**Withheld file** - A file the explorer lists but does not draw, with the reason and what can be done: a probable secret that asks for a click, an app or an installer which is shown in Finder only, a binary, an image over the size the preview takes, a symlink that leads out of the session root, or an empty one. A script is drawn and never opened from the explorer.
_Avoid_: blocked file, unsupported file, hidden file.

**Message box** - Where the person writes to a session, in an open session and in a New session draft.
_Avoid_: composer, input, chat box.

**Message box dock** - The place that floats over the Message box, above the conversation, for what is about the session and is not part of the message: the queued message, notices and the waiting Approval.
_Avoid_: dock on its own (the macOS Dock), tray.

**Fleet activity** - The one Live Activity of the Mac app: the step of this Mac's epics under way, in the Dynamic Island or the menu bar, drawn by macOS while Carrier is behind other windows. It exists only while an epic is under way. With several it says how many and the step of one: the one that needs the person, else one that failed, else the one that changed last ([fleet-activity](../macos/fleet-activity.md)).
_Avoid_: widget (that is the dictation one), notification, menu bar icon (Carrier's own, which stays).

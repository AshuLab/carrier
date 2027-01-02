# Changelog

All notable changes to Carrier are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- The agent knows when you write from another device: "open it here" means your MacBook or your iPhone, and not the machine the agent runs on.
  It needs `carrier server` and the sessions service of that machine on this version; the apps need nothing.
- In the Mac app, on macOS 27.3 or later, Fleet has a Live Activity: the step of this Mac's epics ("Build 3/5", "Review 2", "Needs you") in the Dynamic Island, or in the menu bar of a Mac without one, while you work in another app.
  Open it to see how far the epic is, or your epics in a list; a button takes you to the epic that needs you, or to the pull request that is ready.
  It opens by itself when an epic needs you or fails.
  macOS lets it appear only while a Carrier window is on screen, behind others or not.
  Turn it off with Live Activity in Settings › Notifications.

### Changed

- What Carrier tells an agent beside your words (another session wrote this, a session you started ended, you talked over the call) now has one form, which the agent cannot take for something you wrote.
  The history of a call no longer shows those notes, nor the order to greet you, as if you had said them.

### Fixed

- The Mac, iPhone and iPad apps no longer connect to a host again and again, using a whole core, when it answers something the app does not understand.
- The Mac app's sidebar no longer stalls with projects of a Linux host: it does not look for that host's `/home` folders on this Mac.
- With many sessions, opening or reading one no longer waits as long for the list of sessions: the sessions service makes the list about eight times faster.
- The Mac app's Settings window no longer follows sessions and projects while it is closed, minimized or covered, which used battery for nothing.

## [0.47.0] - 2027-01-01

Fleet is on the iPhone, the iPad and the iPhone Duo, and several hosts can work on the same repository without taking the same issue.

### Added

- Fleet can watch the same repository from several hosts: the first one to take an issue marks it on GitHub and keeps it until it is merged or cancelled, and the others leave it alone.
  Update every host that shares a repository before you rely on it, since an older Carrier does not look at the mark.
  Fleet's GitHub identity now needs write access to the contents of each repository; without it, Fleet starts nothing there.
- `carrier doctor` says when that identity cannot write the mark: it writes a test one in each watched repository and deletes it.
- Fleet is on the iPhone, the iPad and the iPhone Duo, in its own tab: the epics of every host you added in one list, each with its host's name when there are several.
  An epic opens with its steps, GitHub's checks and its pull request, and from there you answer its question or resume it.
  You can also pause, resume and check each host's Fleet.
- In the iPhone app, a side menu has your hosts and Settings: the button at the left of the title opens it, or a drag from the left edge.

### Fixed

- In the Mac app, the Supertonic 3 voice no longer fails with "The file … doesn't exist", after its download or in a call, when the folder of the other call voices is not there, and it is kept when the disk is full.
- The Mac app uses less battery: the beating dot of the lists of processes, subagents and sessions no longer draws its list again at every frame, a turning icon stops when its work ends or its window is covered, and the Server page of Settings no longer looks again every few seconds while the window is closed, minimized or covered.
- Attaching a file to a session on another host no longer fails with "The sessions service is not answering" when that host cannot check a new connection with Tailscale: the file goes over the connection the app already has.
- When something you do on another host fails because that host cannot check with Tailscale whose device this is, the message in the Mac and iPhone apps says so instead of saying that the sessions service is not answering.
- In the Mac app's conversation, a new message or step no longer comes in over the one above it, a card that unfolds or takes in a step no longer covers what is under it for a moment, and the feed no longer jumps when something arrives while it moves to its end.
- The line under an answer no longer moves when you send a message: Fork stays in its place, dimmed while the agent works.
- In an open card of the agent's work, a new step pushes the card's edge as it comes in, on the Mac and in a subagent's view on the iPhone and iPad.
- The clock of the agent's work no longer starts at thousands of days for a moment after you send a message, on the Mac, iPhone and iPad.
- The question before a call downloads its models is clearer, on the Mac, on the web and in the desktop app: it names each model with what it is for and its size, and says apart where what you say goes.
- In the Mac app, "Thinking" turns into the finished work smoothly: the glow fades, the words roll and a tick shows for a moment, and it is no longer replaced at once.

## [0.46.0] - 2026-12-29

Carrier runs in the browser and as a desktop app, calls work from the iPhone, any agent that speaks ACP can chat, and `@` puts an agent to work on another of your hosts.

### Added

- Chat with OpenCode, GitHub Copilot, Kilo Code, Goose and Qwen Code, with the CLI and login you already have.
  Settings › Providers offers to add them when it finds them.
  Fleet still runs on Claude, Codex and Antigravity only, and calls and the work given with `@` go to Claude and Codex only.
- Chat with Cursor, Grok, Muse Code, Gemini, Kimi, Droid, Kiro, Cline and 21 more agents that speak ACP, when you have them installed.
  Any other one is an account with its command in `providers.json`.
  They have the access steps Ask, Edits and Free.
- Settings › Providers shows how to install an agent you do not have: its maker's command to copy and its page.
  Carrier installs nothing.
- Free, an access step for every agent: it does the work without asking, and still brings you its questions and its plans.
- Name another of your hosts with `@` in a message ("run the tests on `@linux-box` while you keep going here, and fix what only fails there") on the Mac, iPhone, iPad, `carrier web` and the desktop app, and the agent starts the session there.
  Carrier asks once before the agents of one host may use another; you see who may, and remove it, in Settings › Remote Hosts.
  The agent sees which accounts, models and projects each host has, so it says what cannot be done and what could be done instead.
  The session works in its own worktree, with the access set on that host, and its answer comes back by itself, after a lost connection or a restart too.
  Its card names the host and opens the session there. Both hosts need this version of Carrier.
- Chat on a model of LM Studio or Ollama with Claude, Codex or OpenCode: choose it in the message box, under On this machine, when the session starts.
- The first run asks two things: the agent to start with, of all the ones on your machine, and how much it can do, with Free recommended.
  It adds the agents it finds, shows how to sign in or install the others, and ends on a new session.
- Call Carrier from the iPhone and iPad, with the phone button on a host's page: you talk and hear on the phone, and the host does the rest.
  An eclipse shows how the call goes; tap it to read what Carrier says, and write instead of talking when you prefer.
  The host needs this version of Carrier too.
- Choose what the calls from a phone are like (provider, model, language, voice and message box) in each host's Edit host › Calls; that host keeps it for every device.
- On the iPhone and iPad, Carrier is in the share sheet: send a screenshot, a video or a file to a session, with a message if you want, without opening Carrier.
- On the iPhone and iPad, paste a picture, a video, a PDF or a zip in the message box, or drag it there from another app, to attach it.
- The Supertonic 3 voices have names and say what each is like.
- On the iPhone and iPad, a host with no projects says how to add one.
- The desktop app can be downloaded for a Mac: `Carrier-Desktop-X.Y.Z.dmg`, for Apple Silicon and for Intel, signed and notarized, from macOS 13.
  It goes beside the Mac app as Carrier Desktop, and tells you when there is a new version to download.
- `carrier web` opens Carrier in the browser of this machine: sessions, their chat and files, usage, Fleet, sharing and the other hosts, with notifications while the tab is open.
  Its screens have the parts of the Mac app's, in the same places: the first run, the sidebar, the chat with its files, Settings, Usage, Fleet with its setup and each epic, the command palette and the quick open.
  Settings opens over what you look at, and closes with Esc.
  Settings › Appearance has the Mac app's themes, layouts, backgrounds, icons and code fonts, and Settings › Sidebar what each session shows: its project's icon, its pull request, the lines it changed and the accounts it used.
  Settings › Server stops the server, keeps it running after you log in, and has the map of who connects to whom.
  Settings › Calls lets you hear each voice, and the desktop app's dictation widget has the Mac app's sizes and themes.
  A project's page removes several worktrees and branches at once, and Settings › Roles draws the path of an epic and writes a new skill from a template.
  Settings › Behavior shows where Carrier keeps its files, and Settings › Server says whether macOS takes SSH here and gives the line that tests the tunnel.
  A table in the chat can be copied as Markdown or for a spreadsheet.
  An answer in the chat shows its diagrams, formulas and notes, what it folds and its reports as the Mac app does; words selected in it can be answered, also in another session or by another agent, and a long conversation has its marks at the left.
  An agent named with `@` can be given its model and its reasoning for that message.
  The files of a session can fill the window; a Markdown file is drawn, a folder shows what it has, and what is picked in a file can be copied or put in the message.
  Stopping on a session or an epic of the sidebar opens a card with more of it, a session can be put off until any day and hour, and each project has a button that begins a session in it.
  Usage shows what each day used, provider by provider, and errors and notifications are in the language of the browser.
  Fleet has the timeline of each epic, its answers and its right panel, as in the Mac app.
  An HTML page an agent shows is drawn in the conversation and opens large; a browser tab asks before it draws one, since it cannot keep it wholly off the network as the desktop app does.
  In the Sessions page ↑ and ↓ go from row to row and Enter opens one, ⌘S puts a message aside, and a right click on a draft deletes it.
  The message box has one button for the account, the model, its reasoning and its access, and beside Send the drafts, what the account used and the microphone, in a new session too.
  While you dictate, a light goes round the message box and the dictation widget with your voice, as in the Mac app.
  The work of a subagent opens in the place of the conversation with its brief and its result, and a turn that failed can be tried again from the conversation.
  The box that answers an epic takes dictation and drafts too.
  What is written in a new session goes to the sidebar as a draft when you leave its page.
  A session in a list says what it does as the Mac app does: a light round its project's icon and a clock while it works, and "Needs you" or "Done" in the place of its time.
  The chat, its header and the message box are drawn as the Mac app's: a run of steps with an icon for each kind and a light while it works, the agents and processes in one capsule, and the microphone always beside Send.
  A session with something written and not sent says Draft in the sidebar, and its text can be thrown away from there.
  Its buttons and the row on screen take the accent you chose, the theme's, or the system's.
  A message you sent shows its time and can be answered or copied, code and links stand out from the words, a command and its output have a box each, and a diagram has its code and opens large with zoom.
  A session that left a process running has a mark in the lists, the lists of `/` and `@` say what each thing is, and the call, the marks of a long conversation and the walk through what you sent look and move as in the Mac app.
  Its chats and lists are kept in the browser to open fast and to read with no connection, and Settings › General says how much they take, limits them and clears them.
  Usage has the Mac app's cards, chart and tables, and Settings › About the updates of the desktop app.
  Settings › Identities and Roles show the GitHub picture of who signs.
  It has no terminals.
- New session in the Mac app has the ring of the limits of the account you chose, beside the microphone.
- A row of the Archive shows the session's pull request and the lines it changed, and a pull request merged after the session was archived says so.
- Dictation and calls in `carrier web`, with speech models that run on this machine and need no Apple chip: Parakeet Ultra, Parakeet TDT v3 and Whisper large v3 turbo to hear, and Supertonic 3 to speak.
  They are downloaded when you ask for them, into `audio/models` of the Carrier folder.
  Supertonic 3 speaks every language of the calls.
- The Mac app can use those models too, as Built-in: one more recognizer in Dictation and one more choice to hear and to speak in Calls; FluidAudio, WhisperKit and Apple stay the defaults.
- Settings in `carrier web` and in the desktop app is drawn page by page as the Mac app's: the icons and states of its rows, the previews, the tables of speech models, the pictures of roles and projects, and one button for an account, its model and its reasoning.
- An HTML page an agent shows opens in your browser from the Mac app and `carrier web`, when the session runs on that machine.
  In the browser the page has internet access, which it does not have inside Carrier, so it asks first.

### Changed

- A new session starts in Free.
  Pick another access in the message box, or your default in Settings › Sessions; the sessions you already have keep theirs.
- Codex has the same access steps as the other agents, in place of its approvals and its sandbox.
- The Usage page asks Claude itself for its limits, and Carrier no longer reads Claude's login: macOS does not ask for the Keychain any more.
- Claude Code is called Claude in the app and the command line.
- A project of another host can be changed from the Mac app, as from the web page: its name, icon, tags, what its sessions start with, its actions, its worktrees and whether Fleet watches it, with a notice that says whose it is.
  Its folder can be located again among the folders of that host, or deleted from its disk after a question that names the host, and a project can be added there.
- What a conversation notes in one line, such as a question that no longer waits, is in the text font and no longer in the code one.
- The top of the Mac app's window is one thinner line, with the project and the title together, and with Cards off the page reaches the window's edges.
- In the Sessions page a scratch session begins from the arrow of New session, in place of a pencil alone.
- The ring beside the microphone says how much of the context is free, and when each limit of the account resets.
- In the Sessions page the buttons of a row are larger, and its words fade out under them.
- The light round the counts of a session's header also turns while a process, a provider run or a session it started goes on.
- The words and the lines of a diagram in the chat are easier to read.
- The rows of Settings › Dictation in the Mac app have an icon each, as in Server and Providers, and the titles of a project's page are written as everywhere else, no longer in capitals.
- The projects in Settings › Projects of the Mac app show their color at rest, not only under the pointer.
- Settings › Appearance names the theme's own accent and keeps it apart from the other colors, and the disc for any color is no longer multicolored.

### Fixed

- In the web page, a project whose folder could not be deleted, as it holds work that is not saved or an open session, says why and stays, where before the page closed as if it was gone.
- The subagents and processes of a session that ended are counted over all of it, with the same number in every app, and Clear is kept by the server: before, each app counted only the part of the conversation it had read, and what was cleared came back.
- A session whose turn ended while its agents go on shows its clock and its ring in blue, and in violet only while a turn runs.
- A host that is removed while it was being asked something is no longer connected to again.
- The Usage page of the Mac app fits in a narrow window: its search shrinks, where before the page was cut at the right.

## [0.45.0] - 2026-12-28

Fleet shows each epic as one timeline, and an epic that stops to ask you something is answered from the Mac app.

### Added

- An epic's page is a timeline of what is done, what is going on and what is left, in place of the steps bar and the list of agents.
  Click an agent to open its session, read only unless that agent is waiting for you.
- Answer an agent's question from the app, with text, one of its options or files, and settle a disagreement between the builder and a reviewer by picking a side or granting more reviews.
  An epic out of quota can wait for it or go on with another account.
  The answer goes into the session of the agent that asked and is never posted on GitHub.
- Fleet stops when its agents finish, if you choose to: each one ends the step it is in and nothing new starts.
- An agent can show an HTML page in the conversation (a chart, a mockup, a report), on the Mac and the iPhone: ask for one, or it shows one when it helps.
  The page works where it stands and opens large with Expand.
  It has no internet access, and a link in it shows its address and asks before it opens in your browser.

### Changed

- Fleet has one block of controls in every state, with the steps of a start, and a stopped Fleet still shows its epics as they were.
- The Fleet sidebar has play and pause, groups what needs you, what is ready for test and what is working, and each epic shows its step and who is working on it.
- An epic's pull request, its checks and its comments are read from GitHub when they change, when an agent pushes and when you open the epic or come back to the app, not only every five minutes, and an epic you merge on GitHub ends at once.
  It uses `gh event listen`; where your `gh` or your account does not have it, the rest still works and the five-minute check stays.
- The right panel of an epic says how it is on GitHub now, in place of its three tabs: the pull request with the checks that fail by name, its conflicts and its changed files, the comments nobody resolved, and the slices under way.
- What waits for you is yellow in the whole app, in place of orange; in Fleet, blue is at work, green is done or ready for test and red is an error.
- Errors are red with their cause and how to fix it, and reviews are counted as "reviews", no longer as "rounds", in the app and in the terminal.
- With `limits.autoResume`, a scheduled wait ends after about an hour without an answer from the provider, is cancelled when the new time is beyond `limits.autoResumeMaxHours`, and is removed when you turn `autoResume` off.

### Removed

- The Files changed tab of an epic's page in the Mac app: the page is the timeline alone.
- Buttons that did the same as another one in Fleet: See and Open issue in the rows of its home, Open PR and Open issue in the window's header, Back under an agent's session, and the sidebar's play and pause while the home is open.
  When the next check is, only the home's block of controls says.

## [0.44.0] - 2026-12-27

The sidebar of the Mac app can be solid, in the theme's own color.
Calls can be held in French, and with the Qwen3 voice also in German, Italian, Portuguese and Russian.
Dictation with Parakeet Ultra shows the text while you speak, and no longer stops at two minutes.

### Added

- Settings › Appearance › Layout › Sidebar makes the sidebar of the Mac app solid, in the theme's own sidebar color, so it stands apart from the content.
  With Cards on it is a card like the rest of the window; with Cards off, a column with a fine line.
  See-through, as it was, is still the default.
- Calls can be held in French, and with the Qwen3 voice also in German, Italian, Portuguese and Russian.

### Changed

- In the list that `/` and `@` open over the message box, Tab takes the marked row, as Return does, and ⇧Tab goes to the next tab.
  Both keys can be changed in Settings › Keybindings, under Conversation.
- The words a dictation may still change are told apart by their colour alone, with no dotted underline, which looked like a spelling mark.
  The underline stays for who has Differentiate without colour or Increase contrast on in macOS.
- Dictation with Parakeet Ultra shows the text while you speak, as Parakeet TDT v3 does, and no longer stops listening at two minutes.
- The language of calls is now in Settings › Calls › Voice and models, with the languages the chosen voice speaks.
  Automatic follows a Mac set to any of them.
- A change of the language or the voice model during a call applies to the next one.
- Listening to a voice waits until its model is downloaded, instead of downloading it without asking.
- Voice and models says what is left to download, and the question before a download names the language of the call.

### Fixed

- The time of the turn that runs counts from the message that began it, and no longer from an older message of the conversation.
- The pointer over the Copy button of a table in a message is the arrow and not the text cursor.
- A new worktree starts from the repository's default branch (`origin/main`) and no longer from whatever branch the project's folder has checked out.
- Dictation with a Parakeet model no longer comes back empty when the voice is very quiet.
- Settings › Dictation shows a new speech model, language or memory choice as soon as you click it, not only after leaving the page and coming back.
- The headers of Speech recognition and of Voice and models follow the model and the language as you choose them.

## [0.43.0] - 2026-12-26

The calls you made to Carrier are kept in a history you can search and go through, each with a conversation of its own.
Settings has a Voice group with Dictation, Calls and Audio, and the page of Calls is simpler.
The icon in the Mac's menu bar is now Carrier's logo, and it shows when epics run and when a call needs you.

### Added

- Settings › Calls › History lists every call of this Mac by day, with a search, and chooses after how long a call is deleted (30 days at first, or never).
- The conversation of a call says its day, its time and how long it lasted, and goes back and forward from call to call.

### Changed

- Settings › Calls keeps the simple choices in one page, says at the top what a call still needs, and moves the voices and the models to Voice and models.
  The models are shown and chosen as in Dictation, and a lighter one that hears (Parakeet TDT v3) can be chosen.
- The sidebar of Settings has a Voice group with Dictation, Calls and Audio, and Keep awake is in System.
- Dictation and calls share the models that hear, so Parakeet Ultra is no longer downloaded and kept twice.
- Each call has a conversation of its own, kept in `sessions/calls` apart from the scratch sessions.
  Before, one made soon after another went on in the same conversation, and all of them were deleted after 7 days.
  The calls you already have follow the age of Settings › Calls › History too (30 days at first), even when scratch sessions are set to never be deleted.
- The conversation of a call no longer has the terminal, the files or the message box.
  Settings › Calls › Show the message box brings it back for the current call and the last one.
- The icon in the Mac's menu bar is now Carrier's logo.
  Its trail moves while epics run, with their number beside it, and a call shows in a dark pill that turns orange, with a hand, when it asks for permission.
  The logo stays in full while Carrier is stopped, the cup of a Mac kept awake comes last, and the tooltip and VoiceOver say what the icon shows.

### Fixed

- Reply is not offered in a conversation with no message box: a past call, an archived session or a provider run.
- The floating control of a call, and its preview in Settings, get narrower when its words go away: the microphone and the handset stayed outside it.
- A Codex session can create, list, write to and stop sessions again, a voice call on Codex included: it was not offered those tools.
- A call no longer sends notifications about its own answers and permissions, nor counts in the Dock badge.

### Removed

- The icon style setting of the menu bar and the progress bar it drew. How far each epic is stays in the menu and in Fleet.

## [0.42.0] - 2026-12-26

You can call Carrier on the Mac: ask aloud how your sessions are going, hear when one ends or needs you, and answer it, with the listening and the voice running on your Mac.
The iPhone app now fills the iPad and the open iPhone Duo, and a small issue can go from a label to a pull request with nobody watching.
Fleet's label is now `solve:ready`: update Solve to 0.35.0 with this version and put the new label on the issues that wait, as told under Changed.

### Added

- Calls: talk with Carrier on the Mac. Press Call at the foot of the sidebar or in the menu bar, ask how your sessions are going, and tell it what to answer them; it speaks Spanish and English.
  It tells you aloud when a session ends, fails or needs you, and you can talk over it at any time.
  Listening and speaking run on your Mac, with models it asks to download before the first call (about 700 MB); the text of what you say goes to the Claude or Codex account you choose, and uses its quota ([Calls](docs/macos/calls.md)).
- During a call, a floating control stays over the other apps with what Carrier says, and permissions are answered right there. The conversation opens in a window of its own.
- Settings › Calls chooses who answers, the language, the voice (16 to try) and the shortcuts, and deletes the downloaded models.
- Settings › Audio chooses the microphone and the speaker of dictation and calls, the same for both or one for each, with a test.
- The iPhone app now runs on the iPad and on an open iPhone Duo, with all your sessions in a sidebar and the conversation beside them.
  Folding the phone or turning the iPad keeps the conversation, what you were writing and the place you were reading.
  While the sidebar is hidden, the conversation's bar says how many other sessions need you.
- On the iPhone, Mermaid diagrams are drawn in the conversation, as on the Mac: tap one to see it large and pinch to zoom, or switch to its code.
- On the iPhone, an arrow over the message box takes you to the last message whenever you are reading further up, as on the Mac.
- Put `carrier:triage` on a small issue and Carrier takes it to a pull request with nobody watching: it runs Solve's `triage`, refines the issue when it has to (`sharpen`, `to-spec` and `to-tickets` in one run), and ships it.
  What follows is read from the labels the skill leaves on the issue; when a decision is a person's it stops with the kind `triage_human`: reply on the issue, then put the label back or resume it.
  It starts an agent on the text of an issue, so only people you trust should be able to put the label ([Triage](docs/configuration.md#triage)).
- `carrier status` and `carrier watch` show triage and refine as stages of their own, before ship.
- `carrier doctor` checks the labels and the skills of triage, and `engine.json` can name them (`labels.triage`, `triageHuman`, `triageFull`, `skills.triage`, `skills.refine`).
- The iPhone app's message box now lists commands and skills when you type `/`, and agents and sessions when you type `@`.

### Changed

- On the iPhone, the read-only notice of a provider run and of a subagent is one row, as on the Mac, instead of a tall card.
- The label that queues an epic is `solve:ready` instead of `solve:epic:ready`, as Solve 0.35.0 writes it.
  Update Solve to 0.35.0 together with this version, run its setup again in each repo, and put `solve:ready` on the open issues that have the old label: they are not queued otherwise.
- On the iPhone, the agent sheet with no models to list now says why with an icon and a title: still loading, session asleep, or the host could not list them, with Try again.
  On the Mac, the agent panel's note tells loading from a failure and from an agent with no models, and shows what the host said.

### Fixed

- On the iPhone, the sessions in the Archive no longer look disabled.
- "Prepared the session" no longer keeps spinning once the agent has answered, on the Mac and the iPhone.
- On the iPhone, the theme's color now reaches behind the keyboard: its rounded corners no longer show black.
- An epic resumed from review or fix goes on from that stage when Carrier is cut before it started, instead of from ship.
- With SF Symbols as the icon set, subagents no longer wear the chip of provider runs, on the Mac and the iPhone.

## [0.41.0] - 2026-12-23

A message sent while the agent works can steer the turn that is running, and the apps on the Mac and the iPhone open at once with what they last read, even with no connection.
On the iPhone, New session is one list of projects that leads straight to the chat, and a connection problem is told in one place.
Antigravity sessions no longer hang or ask permission for their own bookkeeping.
0.40.0 was only published to npm, so this is also the version that brings its changes to the apps and to Homebrew.

### Added

- Steer: a message sent while the agent works goes into the running turn without stopping what it is doing, with Claude Code, Codex and Antigravity, on the Mac and the iPhone.
- The Mac and iPhone apps show each server's sessions as it last read them as soon as they open, dimmed until the server answers, and keep showing them when it does not, so the chats it has kept can be read offline.
- Settings › General has Storage, on the Mac and the iPhone: how much the offline cache takes, Clear cache, and its limit (1 GB on the Mac and 200 MB on the iPhone unless you choose another). Over it, the chats used longest ago go first.

### Changed

- The empty states of the iPhone app are larger, with a full-width button.
- The iPhone app tells a connection problem in one capsule at the top of the screen instead of rows, cards and alerts: it waits a few seconds, says "Reconnecting…" and then "Offline", turns orange when you have to act, and a tap shows what to do.
  While a host does not answer, sending, answering permissions and stopping are off and what you wrote stays in the box.
- Settings › Chat › "While the agent works" starts on Steer instead of Queue; a choice you already made is kept.
- Send now on a queued message steers the running turn instead of stopping it.
- New session on the iPhone: the sheet is one list of projects by last use, a project that is on several servers on one row with a chip per server, with a server selector and, beside the search, a `+` for Scratch, Open folder and New project.
  Picking one leaves you on the new session's empty chat, where one card says the machine, which you can change, the worktree and the branch it starts from, and the branches are a sheet over it with the search at the bottom.
  A server that wants a token says so in the list, not that it is not answering.
  The first message turns that same screen into the session's chat, a tap on its title changes the project, and the box takes attachments.

### Fixed

- When git takes more than 5 seconds to say where a project comes from, the log says so, and not only that the repository is not a project.
- Antigravity sessions no longer ask permission for agy's own bookkeeping: looking at or ending its background tasks, timers, and the messages between its subagents, which used to expire after a minute and lose the subagent's report.
- Antigravity sessions no longer hang: a permission agy gave up on closes its card, an answer agy begins on its own (a background command ended) ends, and a turn with no sign of life for 15 minutes is stopped and says so.
- A session closed while it waited for a permission no longer stays waiting for ever, on any agent, and those already stuck are freed when the sessions service starts.
- Antigravity says when a turn failed because the quota ran out or the connection dropped, shows the lines an edit changed, uses Carrier's tools by their name, and reopens a session whose model no longer exists.
- Unsent New session drafts keep their model, effort and access when resumed, and their project when left before the folder was read. On the iPhone they are also saved when the app goes to the background, and again until the server has them. A slow server no longer reports a failure for a session it did create.
- The iPhone app deletes the kept transcripts of deleted sessions and removed servers, as the Mac does. The first launch of this version drops the ones kept before, which are read again when opened.

## [0.40.0] - 2026-12-23

The conversation on the Mac has a new list, and permissions, plans and questions are one card that floats over it, on the Mac and on the iPhone.
Drafts sync between Mac and iPhone, every session can be told your own instructions, and the sheet that chooses where to work is redesigned.

### Added

- Session drafts and New session drafts are now stored on each host's sessions service and synced across Mac and iPhone.
  Unfocused sessions with unsent text or attachments show a Draft badge and one-line preview in the sidebar, and unsent New session drafts appear in a top Drafts group where they can be resumed or discarded with Undo.
- Settings › Sessions has Your instructions: your own text, up to 2,000 characters, that every session of this Mac is told after what Carrier tells it, whatever the project. It applies the next time a session's agent starts.
- An agent can create a session without being woken with its answer (`wake: false` in `session_create`), for a subject you move there.

### Changed

- The conversation on the Mac has a new list: a session opens at its end or where you left it at once, the text you are reading stays still while older messages load or an answer is written, and the screen is never blank while you scroll.
  A message shows the moment you send it, older messages are read before you reach the top, and a button takes you back to the end and says how many answers came meanwhile.
- The last 8 sessions you opened reopen as you left them, with what you had unfolded.
- Agents are told that you may be reading from another Mac or an iPhone, not at the machine they run on.
- The Sessions row of the sidebar has one button for sort and filter instead of two, and the Sessions page's Filter opens the same menu: the sort, then what to show by status, agent and server, each with its icon and how many sessions it has.
  What is filtered shows as quiet chips with a × that clears them all, and the sidebar's button turns to the accent color with a dot.
- The message box and what sits over it no longer move the conversation, on the Mac and on the iPhone.
  - A permission, a plan and the agent's questions are one card, with no on the left and yes on the right.
    It floats over the conversation, minimizes to one line, keeps what you had half answered when you leave the session, and takes no answer in its first 0.6 seconds.
    On the Mac its choices are ⌃1 to ⌃9 instead of ⌥1 to ⌥9.
  - A queued message is a bar over the box, one line on the Mac and up to two on the iPhone, and Up on an empty box edits it.
  - A sleeping session, a deleted folder, a refused option, a refused send, a failed dictation and a refused folder are said over the box; the last two close with a ×.
  - One button stops, queues, interrupts or sends, and while an approval waits your message is queued.
- On the Mac, the `/` and `@` lists float over the message box, with a tab for each kind (⇥ and ⇧⇥), the letters you typed highlighted and the names you took last first.
  ⇥ no longer takes a row: Return or a click does.
- On the Mac, Esc goes back one step at a time and leaves background work running; a turn with no answer yet gives you its message back.
- On the Mac, the message box has a + button to attach, its attachments in one row that scrolls sideways and its controls in one size, and Queue or Interrupt grows out of the send button as a drop of glass.
- On the iPhone, the attachments and pasted text of a sent message look as they do on the Mac.
- The sheet that chooses where to work (and Settings' Add project) is redesigned: it starts at a large search field with the host beside it, nothing moves while it loads, Scratch, Open a folder… and New project… sit under the search, its screens slide in and back out, Cancel and the main button are larger and follow your theme, the current folder is marked, the repositories show the four last pushed with "Show all", a project's row no longer says what it takes on disk (its page and the Projects list do), and what cannot be read (a host, GitHub) says so in its place with a button to try again.
- Open folder is a tree that opens in place, with a filter, shortcuts to Home and to where your projects are, and a button that names the folder it takes.

### Fixed

- Your own devices are no longer refused at times as if they needed a token when they connect over Tailscale: the server asks Tailscale again when its command hangs, and tells the app to try later instead of answering that the token is wrong.
  The server's Mac needs this version for it.
- A remote host comes back within moments after the Mac wakes, the network changes or the iPhone app is opened again, and one slow answer no longer drops a connection that works or shows the host as not answering.
- The sheets New session opens (where to work, the branch) no longer draw their rows and titles dimmed.
- A Codex session no longer stays under Working after its subagent reports back to it, or after a message to a subagent that had already finished.
- Usage counts the Antigravity conversations it was leaving out, and the sessions service's log no longer fills with `an Antigravity database could not be read`.
- Interrupting with a new message, and Send now, no longer stop the subagents and background processes of an agent that can keep them: only Stop does.
- A file that failed to upload on the Mac can be sent again from its chip.
- Queuing a second message no longer replaces the first: it goes under it, and a `/command`, which has to go alone, stays in the box and says why. A queued message whose project folder is deleted comes back to the box.
- On the Mac, with ⌘↩ as the send key, a message you typed no longer answers the question card, a box with only files no longer shows Stop during a turn, and ⌘. stops an agent that only has subagents at work.
- VoiceOver reads the command or the question of a minimized approval card.
- On the iPhone, a sent file with a long name no longer goes off the screen at the largest text sizes.
- A Codex command you approved that keeps running after its turn shows in the background and can be stopped.
- On the iPhone, a tap on the status bar reaches the top of the conversation while older messages load.
- The terminal's contrast and the token counts keep the decimal mark of your language, whatever was drawn before.

## [0.39.0] - 2026-12-22

Carrier for iPhone grows into a full app: first run, Remote Hosts with their pages and usage, a chat with the Mac's cards, steps and message line, Settings, themes, and a New session flow.
On the Mac, the line under each message is one shared component with its own settings, the Usage page has the new cards and records, and Settings › Server lists the devices that use this Mac with Block and Allow.

### Added

- The iPhone app's Settings has the Mac's own pages that apply to it: Appearance (theme, light or dark, accent, icons, the font of code), Chat (line and message spacing, show reasoning, queue or interrupt while the agent works), Sessions list (what each row shows: project icon, branch, pull request, lines changed, providers, age), General (how times are written, ask before deleting a session) and About, with a search over their rows. The text size is the iPhone's own.
  A choice (color scheme, icons, font, spacing, time format) opens its own screen with a tick on the one in force, and a sample of what it changes.
  About has the version, what's new, the documentation, where to report a problem, the source and the introduction again.
- Settings › Server lists the devices that use this Mac and the ones seen in the last seven days, with Block, Allow and a Regenerate for the access token.
  A blocked device's app, on the Mac and on the iPhone, says it was blocked instead of asking for a token.
- A network map in Settings › Server shows who uses this Mac and which servers this Mac uses, with a line for each direction of access.
- `carrier server status` lists the devices that use the server of this Mac and the ones seen in the last seven days, `carrier server block <device>` and `allow <device>` keep one out or let it back, and `carrier server new-token` replaces the access token.

### Changed

- Carrier for iPhone: a search in Projects, and in the New session project picker, that finds nothing says so with a No results screen and what was typed, in place of a grey line.
- Carrier for iPhone, a host's Usage page is the Mac's consumption: the range from 24h to 90d, the Cost / Tokens switch and the Provider and Source filters, the eight cards, where the tokens go, the daily chart stacked by provider (tap a day to see its breakdown), the records, and By model and By workspace with Local and Unpriced told.
  Search and pricing a model stay on the Mac.
- Carrier for iPhone, chat: the `…` is what is done with the session in the list (Pin, Snooze, Send to sleep, Copy, Archive, Delete).
  The title's card is what the session is: its name is a field you edit where it is, with a sparkle that writes a new one, then where it runs, the context on the Usage page's bar and New session on its branch. The card has a ✕ in place of Done.
- Carrier for iPhone: the message box goes to two rows before the text wraps, so the words no longer split in two lines for a moment; with two rows the words are 16 pt from the box's edge at the left, the right and the top, and the round buttons 11 pt from its edge. The line under an answer has room above and below.
- Carrier for iPhone: the line under an answer is the Mac's: Copy, the time, the model and the numbers of the turn.
- Carrier for iPhone: the opening animation is the mark alone, with no name under it.
- Carrier for iPhone: a theme colors the whole app, not only its accent: the pages, the rows, the chat and the message box.
  Carrier keeps the system's colors, and a light theme with a white window takes its sidebar color for the page so the rows stand out.
- The line under each message (Copy, Reply, Fork, the time, the model and the numbers of the turn) is one component, so it looks and moves the same in your messages, in the answers and in the line a turn leaves, and the pointer going over a message no longer redraws the message.
- Settings › Chat has a group "Under an answer": when the line shows (on hover, last answer and hover, always), which numbers it says (context and out, what was read, none), whether it says how long the turn took, and whether it has the time of the message (on or off: the line shows or hides as one, the time never by itself; it used to be Never / On hover / Always).
- A count of tokens is written the same everywhere in the app: `234.7K` and `1.8M`, with the decimal mark of your language (it was `234.7k` under an answer).
- The Usage page shows eight cards in the style of Dictation's statistics, and opens on Tokens: Cost and Tokens each have their own eight (cache hit rate, cost per turn, top model and more). "Active Epics / Chats" and "Local Compute" are gone.
- The Usage page has a bar of where the tokens go (fresh input, cache read, cache write, output) and records (busiest and costliest day, costliest workspace, longest run), in the order: cards, bar, daily chart, records, tables.
- The Usage button of the sidebar is a toggle: a second click goes back to where the window was. If the window went anywhere else in between, the next click opens Usage again.
- Settings › Server follows the order of use: the QR code for a phone and the steps for SSH are screens of their own, so the page is shorter.
- Carrier for iPhone, Add Remote Host: the first run's connect screen (Tailscale, the steps for the desktop app or a terminal, scan or type the address) instead of a bare address form.
  Also, the round button no longer flashes a black screen, and on Remote Hosts it opens the screen at once.
- Carrier for iPhone, New session: it opens at two thirds of the screen with Scratch session, your three recent projects and All projects (drag up or search for the rest), with the projects already there instead of filling in while the sheet rises.
  No project is listed twice, the host name shows only with more than one host, and search is a button at the top like on the tabs.
- A remote host added with no name over Tailscale is called by its machine's name (`build-box`), not the whole `.ts.net` address, on the Mac and the iPhone.
- Carrier for iPhone: Remote Hosts, a host's pages and Settings have the same background and rows as Sessions and Projects, the row lines start under the names, and a host's icon no longer pushes the Projects list down.
- Carrier for iPhone: a host's and a project's page keep the name in the top bar once you scroll, a project's New session is a round button, Settings has the title and search of the other tabs, and Edit host shows the chosen icon and color on their row.
- Carrier for iPhone, first run: welcome, connect your host and connected, with a splash where the Carrier mark flies in when the app starts from closed.
  Connect says whether Tailscale is on and has the steps for the desktop app and for a terminal (any Linux box); the scanner has a frame and a moving line; a token that is asked and a host that does not answer have their own screens; Connected shows what the host has.
  The steps "Before connecting" and Face ID are gone (Face ID stays in Settings), and the main buttons are 50 points high.
- Carrier for iPhone: "Servers" are now "Remote Hosts", as on the Mac, and the list puts the hosts that need something in a group on top; pull to look at them all again, or swipe one to reconnect it.
- Carrier for iPhone, a host's page: what it is doing now, each account's limits, its sessions and projects, its usage of the last 7 and 30 days and its network details, with a New session button that starts on that host.
  Editing moved to an Edit host sheet with Save and Cancel, where the address and the token can be changed too.
- Carrier for iPhone, chat: tapping a card of the agent's work (or of a delegation) opens its steps in a sheet, half height or full, instead of unfolding in the conversation, so what you read does not move.
  A step opens its whole output in the sheet and a subagent its own steps; the sheet fills in while the agent works.
- Carrier for iPhone, chat: a compaction or a clear is one line in its capsule (`Context compacted · −94%`) with the sizes quiet under it and no long paragraph, and the cards of the agent's work (Worked, Explored, Thought) have rounder corners.
- Carrier for iPhone, Sessions: the title "Sessions" is large at the left of the same row as the search and the filter, with no line under it unless a filter or a search is on.
  Snoozed and Archive are two plain rows at the end of the list, scrolling with it, and no longer a card that floated at the bottom (which also jumped when the keyboard rose).
- Carrier for iPhone: the tab bar is the system's, so it has the size and the glass lens that follows your finger as in other apps, with the round `+` apart from the four tabs.
  Scratch session (no project) is the first row of the new session's project picker.
- Carrier for iPhone, Projects: the tab has the look of Sessions (the title large on the same row as the search and filter pill, one rounded group for each server with its projects, a 38 pt tile and "n sessions" with a chevron at the end, no orange count) and a filter button with Sort by (Recent activity, Name, Most sessions), Show (All, With sessions, Without sessions) and Server.
  A tap opens the project's page, the Mac's in grouped lists and read only: a compact New session button at the top right, Location (the folder, GitHub), the project's sessions, what a new session starts with, and Worktrees and disk with the server's measure and Check again.

### Fixed

- Carrier for iPhone: on iOS 27.2 and earlier, closing the search of Sessions, Projects or Settings with its X left it open and the keyboard came back in a loop; there the search is the plain search bar, and the folded magnifier stays from iOS 27.3.
- Carrier for iPhone: the first run showed `carrier server install --listen tailscale`, which fails on Linux; it now shows `carrier server --listen tailscale`, and a host that needs an update is told `brew upgrade carrier`.
- Carrier for iPhone, chat: reading above the end, the feed no longer jumps when a row under the bar or the home indicator is measured.
- Carrier for iPhone, chat: pulling past the end bounces back as in any iPhone list, where it used to jump back at once.
- Carrier for iPhone, a step's whole output: new lines of a running command no longer cut your scroll or its bounce; the end is followed once you let go there.

### Fixed

- The ‹ › buttons of the Settings window no longer sit flush against the sidebar's edge.

## [0.38.0] - 2026-12-20

Carrier no longer needs Node.js: the app and the Homebrew formula run the engine as one executable compiled with Bun, which starts faster and uses less memory.
The remote connection of this Mac (the one other devices connect to) is brought up to the installed version when the app opens with no session working, and when the Server page's Start follows a Stop; before, it could stay on an old version for days.

### Changed

- Carrier no longer needs Node.js: the app and the Homebrew formula run the engine as one executable compiled with Bun, which starts in a fraction of the time and holds about a third of the memory.
  The first run no longer asks for Node.js, and a remote connection kept running at login is moved to the new engine when the app updates; with the formula, run `carrier server install` once after `brew upgrade` if it ran at login.
  Agents you installed with npm still use your own Node.js; the npm package `@ashulab/carrier` is unchanged.
- Carrier for iPhone, chat: the subagents, provider runs, sessions it created and background processes of a chat show as one glass capsule in the bar, a segment for each kind that exists, with the arc of light round it while something runs and the icon alone, grey, when only ended ones are left.
  Each segment opens its own page with what runs (Stop and Stop all) and what ended (Clear), and a subagent opens read only over the conversation, as on the Mac.
  The Sessions row shows the Mac's still mark of the background processes.
- Carrier for iPhone, Sessions: one list in the Mac's order (Pinned, Needs you, Unread, Idle, Asleep and Working last, newest first), and a row that says its state in a pill at the right (Needs you, Working with how long, Done while unread) and nothing on the avatar.
  Search and the filter share a glass pill at the top (one button for sort and filter, see below), search remembers the last five searches, and Snoozed and Archive are a card at the foot of the list that open pages with their own search, grouped by the day a session comes back and by when it was archived.
  The filter button is the Mac's: a native menu with Sort by (state, workspace, age and, with two or more servers, server), Show, Agent and Server where several can be ticked, a count on the button and Clear filters.
- Carrier for iPhone, chat: the message box is one row (field, the agent as a round button, send) and two once the text wraps, and Stop is an outlined circle.
  The `...` menu of the chat has the Mac's session actions that apply on a phone (pin, snooze, sleep, rename, regenerate the title, new session on the branch, copy, archive, delete), and the title opens a card with the session's state, server, project, branch and context.
  The agent sheet is "Next message": providers and models scroll sideways, and "Options" lists what the agent offers for the chosen model, with native menus and switches.
  The `+` of the box attaches a photo, a picture or a video from the library, a screenshot or any file from the Files app (up to 25 MiB, as on the Mac), with thumbnails and file tiles above the field.
- Carrier for iPhone, the app's shell: a Liquid Glass tab bar with four tabs (Sessions, Projects, Servers, Settings) and, apart from it, a round button that is New session and, on Servers, Add server.
  Servers is a tab and not a sheet, with a line that counts them and a dot on the tab's icon when a server does not answer or needs a token or an update; Security moved to Settings.
  Projects lists the projects of every server by server, with their sessions and how many need you.
  The bar hides while a chat or another page is open.

### Fixed

- The "Preparing the session" card no longer keeps saying "Waiting for the agent" while the agent is already working: it folds as soon as the agent starts.

## [0.37.0] - 2026-12-19

Carrier for iPhone follows and answers the sessions of your servers; you build it from `ios/`.
Scratch sessions work in a new empty folder of their own, with no project.
Agents can start sessions in a project you name, wait for them and get their answers back, and the conversation shows each hand-over and what came back from it.
Select words in an agent's answer to reply to them.
Pins, snoozes and what you have read are kept by the server, so update the app and every server it connects to together: an app and a server on different sides of this change do not connect.

### Added

- The engine can be built as one executable with Bun 1.5.0 (AOT, `pnpm build:aot`) that needs no Node: a short command takes about 20 ms and 25 MB instead of 600 ms or more and 205 MB, and the engine idles in 48 MB instead of 197 MB.
  It is experimental and opt in: the app, the formula and the npm package are unchanged, and a dev build of the app embeds it with `CARRIER_ENGINE_AOT=1`.
- Carrier for iPhone (iOS 27): an app that follows and answers the sessions of your servers over Tailscale, and is never a server itself.
  You add a server by scanning its code or typing its address, see the sessions of every server in one list, start a new one, and read and answer a chat with the agent's work, its steps and their whole output or diff.
  Permissions, questions, plans and the approvals of provider runs are answered from the phone.
  Face ID locks the app when you come back after a minute, or the time you choose.
  It is not in the App Store: you build it from `ios/`.
- The server code: `carrier server status` prints a QR that a phone scans to add the server, and Settings › Server shows the same one.
  It has no token unless you ask for it, with `--with-token` or the Include the token switch.
- Scratch sessions: a session that works in a new empty folder of its own, which is no project.
  Start one from New session by choosing Scratch, from the pencil in the sidebar's Sessions row or the Sessions page's header, from the + of the Scratch group, or with ⌥⌘N, the File menu, the Dock menu and the menu bar item (⌘N still starts a session in a project).
  They show only for a host that has scratch sessions, Settings › Sessions included.
  Reply's ⋯ in a scratch session asks in a new scratch session.
  A scratch session has a dashed tile with a pencil in the sidebar, the Sessions page and the Archive.
  It is archived and deleted on its own clock, a few days after you stop, and is never kept for unsaved work.
  Archiving or deleting one never asks, one by one or with Clear sessions.
  Settings › Sessions has its two ages, Archive after and Delete after, in a Scratch sessions group (3 and 7 days).
- An agent can list the projects registered on the host with `project_list` and start a session in a named project with `session_create`'s new `project`, and is told to pass it only when you name a project.
  A name that matches no project, one that two projects share, or a project whose folder is gone is refused, and the agent tells you.
  The card of a created session says which project it works in.
- Reply: a selection in the agent's text floats a pill with Reply, Copy and ⋯, and a message's footer has a Reply button beside Copy and Fork.
  The quote is one line in the message box, goes at the start of the message as Markdown quote lines and is drawn inside the bubble.
  ⋯ opens a new session in the same project with the words quoted and a tag of the session, or asks another agent about them.
  A click on the quote in a sent message glides to where the words were said and points them out.
  Sending a message takes the chat to its end, wherever you were reading.
- An agent that created sessions waits for them with `session_wait` instead of `sleep`, and is told to.
- When a session an agent created ends its first task, the agent that created it gets one turn with the answer, and is never woken again by that session.
  A creator closed for being idle is reopened for it.
  One that is working or switching its agent gets it when it is idle, with every session that ended meanwhile in that one turn.
  One waiting for that session with `session_wait` gets the answer there and no turn.
  An archived one gets a notice.
  A wake pending when the host stops is delivered when it starts again.
- When a provider run ends, well or not, the chat that started it gets one turn with the answer, under the same rules as a created session: once, reopening a closed chat, waiting for a busy one, and no turn when it was waiting for that run with `provider_run_wait`.
- The window header shows what the open chat handed to other sessions while any of it works or needs you: a Provider runs segment for the runs it started and a Sessions segment for the sessions it created, each with a list whose rows open that session.
  Both go when everything finished; the finished ones stay in the conversation.
- The link of a hand-over card opens what it handed over.
  A created session opens as any conversation.
  A provider run opens with its whole transcript, no message box, "This run is read-only." and a ‹ Back to chat button that returns to the session that started it; an approval the run waits for is answered there.
- What comes back from a session a chat created or a provider run it started is a row in the conversation, at the moment it happens: "Answered" or "Failed" when its first task ends, and "Needs you" each time it starts waiting for an approval (once for approvals that wait together).
  The row shows the answer, the failure or what it asks, and a button, "Open session" or "View run", that opens it; two that answer in reverse order show in that order, and VoiceOver announces a new row.
- The answer row says whether the chat has the answer: "Read in this chat" once its agent got it, from the wake or from a wait, and "This chat is waiting for it" while a wait still holds it.
  When nobody told the agent (the chat was archived when the session ended, or the wake failed) the row offers "Read it in this chat", which sends the answer as a message of the person and starts a turn, and then reads "Sent to this chat".

### Changed

- The headless server's tarball (`carrier-server-X.Y.Z-<platform>-<arch>.tar.gz`) is one executable and needs no Node.js.
  It is built with Bun 1.5.0 (AOT) on a machine of each platform and checked unpacked; on a Mac it is signed ad hoc and not notarized, so download it with `curl` or `gh`.
- Pins, snoozes and what you have read are kept by the server of each session, so every Mac and iPhone connected to it shows the same.
  The ones kept on the Mac until now are not carried over.
  The app and the servers it connects to have to be updated together: one on the other side of this change shows as a different version.
- Every call an agent makes on another session (a read, a message, a stop and the list of sessions) is a step of its tool group, with the session's title as a link that opens it and a chevron that opens what was read, sent or listed.
  The lines "Message sent to …" and "Stopped …" and the card of the sessions that are working are gone, and a lone read is a group of one.
  The live line says "Sending to …", "Stopping …" or "Listing sessions", the summary counts them, and a call that failed counts in the group's "N failed".
- Each session a chat creates and each task it hands to another account is one card that never changes: "New session" or "Run on", the first line of the task, a link to where it runs and a chevron that opens the task, what it runs on, where it works and its permissions.
  A card shows the provider and model only when the agent is not the chat's own, never an account name.
  A refused call draws the card with the refusal, and the answer is not in the card but in its own row.
  Several calls are several cards: the "delegated together" summary is gone.
- A session an agent creates starts at the higher of the creating session's permission level and your default for the new session's account, so a session in plan mode no longer makes one that has to be raised by hand.
- The tools of the sessions MCP are renamed: `delegate_start`, `delegate_wait`, `delegate_list` and `delegate_cancel` are `provider_run_start`, `provider_run_wait`, `provider_run_list` and `provider_run_stop`; `agents` is `account_list`; `sessions` is `session_list`.
  `provider_run_start` takes `account` where it took `agent`, and a run is named by `runId` and its `account`.
  An agent that has them in its own notes or skills has to use the new names.
- The answer of a session or run that ends is given to the agent between `<answer>` and `</answer>`, and the title in the message has no quotes or line breaks, so what the other agent wrote cannot pass for words of the message.
  A created session that fails tells its creator why it stopped, as a run does.
  A creator that stops a session it created with `session_stop` is not woken for it.
  A `session_wait` cut off by the end of its turn leaves the answers it had not returned as wakes, and the answer row no longer says they were read in that chat.
- What the sessions service refuses about a provider run says "provider run", in English and Spanish, and no longer "child session" or "children".
- The avatars of a group (the kinds of step in a tool group) open on hover with a short spring, one after the other, and what sits beside them moves with them instead of jumping.
- The cards of the conversation that fold (a tool group, a hand-over, what came back from it, the preparation of a session and a session's result) are drawn by one component, so they open and close the same way: the card and its rows move together, and the chevron, the time and the marks are in the same places.
  A call that failed counts as "N failed" in red text with no icon, a CI verdict that did not pass is red and not orange, and VoiceOver says Opened or Folded where it said Shows or Hides.
  The note of a refused hand-over is under the card's line, folded or not.

## [0.36.0] - 2026-12-17

The preparation of a new session is a quiet group of the conversation's log instead of a large card, and it stays there, folded, after the agent answers.
The glows, lights and bars that loop while an agent works are drawn by Core Animation, so the app uses less CPU.
The agents of a chat are told how to delegate to another agent.

### Changed

- The agents of a chat are told how to delegate: their own subagent for a helper of their agent, `delegate_wait` instead of polling, a new `delegate_start` for each new check, and to say so when the agent you named is missing. A delegated agent does the task itself.
- The glow round a working card, the light over a status text, the loading bars and the spark of thinking are drawn by Core Animation instead of SwiftUI redrawing them thirty times a second, so the app uses less CPU while an agent works.
- The preparation of a session is a quiet group of the conversation's log (the same rows as the agent's calls) instead of a large card above it. It stands right under your first message, at the top of a fork's conversation, and for a cleaned worktree that comes back right after the message that brought it back, with only the restore's steps. A row appears as each step starts, a clone shows git's percentage and an action the last line it wrote, the time and the notice of a slow answer show in the group, and Cancel is in its header while it runs (a fork's deletes the session).
- When a step of the preparation fails, the group says it where it happened: the row of that step shows a red cross and opens by itself to the reason, the header reads "Could not prepare the session" (no Cancel), and Try again sits under the list with your message still in place. So does a first message the agent answers with an error. A restore of a worktree that stopped or that you cancelled stays open the same way, without Try again: opening the session again goes on from where it stopped.
- When the agent answers, the preparation stays in the conversation as a folded line, "Prepared the session" with how long the last attempt took, which opens to the same rows; sessions prepared before show it too, and so do a fork and a restore of a cleaned worktree where they happened.

## [0.35.1] - 2026-12-16

A task handed to another agent is now a card that says how it stands, pasting into a code block no longer crashes the app, and a few details of the project's page, Settings › Server and the Copy button are fixed.

### Fixed

- A task handed to another agent is a card that says who has it and how it stands (working, needs you, done or failed), opening to the task and the answer; several delegated together are one card. The waits for them no longer fill the conversation with raw JSON.
- A project's category with no worktrees or branches, and a search there that finds none, show an empty state instead of a lone line of text.
- Settings › Server says how long the server you stop and start has been up. It showed the remote connection's time, which a restart or an update does not reset, and "since" now says the day when that is not today.
- On a project's page, the words of the Add tag chip no longer move when the field takes the keyboard.
- On a project's page, the round button of a tag chip (remove or add) sits at the end of the chip, with the same space around it on the right as above and below.
- The Copy button of a code block or a diagram is the same as the one that enlarges a diagram beside it: same size, colour and highlight under the pointer.
- Pasting multi-line or long text into an opened ` ``` ` code block in the message box no longer crashes when the block header scrolls out of view, keeps long pastes inside the block as plain text, and widens the block's fences when the pasted text contains backtick fences.

## [0.35.0] - 2026-12-16

A project's page shows everything its repository holds, worktrees and branches, local and on origin, and cleans it up.
A folded run of the agent's work shows what kind of steps it took, badges and avatars are each one piece now, and the sessions list moves more cleanly.
Update the app and the sessions service together: an older service refuses the app's new request.

### Added

- A project's page shows everything its repository holds, in Sessions, Epics and Other: worktrees, local branches and branches only on origin, each with what it holds and whether it is safe to remove. Each category has its own screen with a search, pages of 20, Check again and a button to show a folder in Finder.
- Any of them can be removed, branches on origin included, one by one or several at once from a bar that stays at the foot of the window. The question says what is deleted, lost and kept, and what is removed cannot be restored. Nothing of a running epic can be removed.
- While a removal runs, its row says what is happening and the total drops as each folder goes.

### Changed

- A folded run of the agent's work shows one icon for each kind of step, stacked, and how many steps it took; under the pointer the icons spread and each says its count.
  A skill, a web lookup and an image have an icon of their own.
- Every badge of the app is one piece now, with one set of tones and a word that keeps its contrast in light and dark and over any accent (before, a blue or green word on its own tinted fill was hard to read). Counts, tags, host and process marks, filters and the tool-call chips are the same piece. The Components window has its page.
- The pictures of who or what a thing is (projects, bots, accounts, providers, servers, a session's profile) are one avatar, round or rounded square, plain, tinted or glass, with its corner mark; the providers a session worked with are a group that spreads under the pointer. Codex's mark is now centred.
- The sessions service says when `engine.json` changes, and the app reads what Settings shows when it opens and keeps it up to date from those notices.
  An older service refuses the new request, so update the app and the sessions service together.
- Clean up also deletes merged branches with no worktree, and takes only what the host has just checked as safe. Session branches are kept and nothing on origin is deleted.
- The sessions list in the sidebar moves in a cleaner way: when a session changes state, you change the sort, or one is archived or comes in, every row travels to its place with a soft spring instead of the lines growing and closing in height, group titles fade in a moment later, and the row that changed travels over the others on a card that fades once it lands. The pointer lights no row while the list moves, the title keeps one weight in every state and the "Needs you" / "Done" label travels with its row.

### Fixed

- The commands, reads and edits of Antigravity are counted as such in a run of tools, not as "other tools".
- A Skill call and a web search of Claude show the skill's name and the query, not their raw JSON (calls made from now on).
- An Antigravity chat no longer asks you to approve `update_steps`, the list of steps agy keeps for itself.
- Temporary folders created by tests, scripts, ephemeral terminal stores, and fixture dictation are cleaned up instead of accumulating in the system temporary folder.
- Roles, Behavior, Watching and Identities open with their values at once instead of blank until the server answers; a server that stops answering is said at once, and found again when it is back.
- A worktree on a branch other than its session's could not be removed.

## [0.34.0] - 2026-12-15

Sessions open and run faster: the app keeps a cache of the sessions you open, draws the newest events first and reads older ones as you scroll up.
Settings is rewritten in plainer words, in both languages, page by page, and its rows, notices and buttons are drawn by shared pieces.
The protocol number is now 2, so update the app and the sessions service together.

### Added

- Dictation's statistics have a 24 hours range, with a chart by the hour.
- The app keeps a cache of the sessions you open, on this Mac in its caches folder (one file of events per session, readable by you alone and left out of backups): a session you saw before opens from it without waiting for the service, and the service is asked only for what came after. Sessions that are working keep filling their cache while their view is closed (up to 49 per host), a session that is deleted or no longer listed loses its file, and a host removed in Settings takes its folder with it. Spec: `docs/specs/sessions-that-open-fast.md`; decisions in ADRs 0094 to 0096.
- The sessions service answers any stretch of a transcript: from the end, before an id, between two times and by kinds, cut at a size as well as in events, saying whether there is more before and which database it is. The sessions MCP `session_read` reads from the end, before a position and between two times with the same filters.
- With Reduce Motion on, the conversation opens without the fade and its scrolls (to the end, the timeline's, a new row) are not animated.

### Changed

- Sessions open and run faster. A long conversation is no longer read from its first event: the app draws the newest events first and reads older ones as you scroll up. The feed of a conversation is rebuilt only for its newest part and off the main thread (the feed's share of the main thread for one new event in a session of 5,000 is about 0.01 ms, it was 8 ms; the markdown of the message being written still costs about 1 ms per update), the markdown of a finished message is parsed once, a streamed update wakes only the row that draws it, and the conversation model is made once. The service sends only the new end of the message being written, and the session's summary only when it changed. The figures and how to repeat them: `docs/research/sessions-opening-and-use.md`.
- The protocol number is now 2, the forward-only `events` read and its reply are replaced, and the cache and its format are new: an app and a service of different versions refuse each other, so update both together.
- Dictating in any app: once the text is pasted into the field you were in, the floating widget flashes its check for a moment and fades away instead of staying about a second and a half. A text that could not be pasted stays in the widget with its buttons until you press Copy (which closes it, since the text is then on the clipboard) or Dismiss.

### Fixed

- Settings › Projects uses the same rows as the other pages: a project is a row with a chevron, its path and last activity under the name, and its chips beside it; a clone that runs or failed is a row with its chip and a Dismiss button; where new projects go is the last row of each host's card ("Projects folder") and no longer a loose line under it; a host that could not be read shows as an alert. The size is left out of a project's line until it is measured, instead of a dash, and a project with many tags no longer breaks its row. "Remove", "Offer this project", the drop of a folder for a session and "# needs you" (now "waits for you") say what they do in plainer words, and Spanish says "este Mac" everywhere. Add tag is one more chip, with a field and a round check where the others have their cross, the buttons in the toolbar of a Settings page (Add project, Check now, Create a bot…, Save) no longer touch the window's right edge, and Add action on the Actions screen has its plus icon and a button of its own instead of a bare word.
- The floating dictation widget now shows the theme you chose (Black, Dark glass, Theme glow, Default): over another app it drew the same grey glass whatever the theme, and only the preview in Settings showed it right. Its shadow and the glow of the listening line are no longer cut in a straight line at the edge of the widget, which showed over a light window.
- Settings › Remote Hosts says each thing in plain words, in both languages: a host that does not answer says "Not answering" and what to check, each field says where its value comes from, and the steps to get a host's address are one visible line under the list.
- A host's row opens its sheet with a chevron, as the rows of Providers do, and the sheet shows what to do in an alert; its token field no longer says "Not set" when a token is saved.
- The ⓘ button beside a row's title is no taller than the title, so the row no longer moves when the button appears.
- Settings › Watching says each thing in plain words, in both languages: "Fleet has not picked it up yet" for a repository Fleet has not loaded, "Fleet’s clone" for its folder, "epics marked ready" where it said issues, and no mention of `engine.json` or Solve's worktree paths; the row that adds a reviewer says how many there are, as on Roles.
- The skill screens of Roles (how a stage fits, writing a skill, creating it) say "Fleet" where they said "Carrier" and "the engine" in the same paragraph, and the link step names the folders it links in plain words.
- Settings › Roles says what it means in plain words, in both languages: the persona rows say what they are for, a missing identity or account names the page where to fix it (Providers) instead of `providers.json` and `profiles`, the switch of failover says what it does, and the row that adds a reviewer says how many there are instead of repeating its button.
- Settings › Identities says each thing in plain words, in both languages, and "Fleet reads GitHub as" is back on the page (it had no place in the window since the Engine page was split, so the identity Fleet reads GitHub as could not be chosen from the app). Create a bot… and Open on GitHub are buttons of the toolbar, as on Watching, instead of rows that repeated their own title.
- Settings › Behavior says what each value does in plain words, in both languages: each row explains itself instead of repeating its unit, the epic "waits for you" instead of naming a label, and the GitHub call timeout says it applies the next time Fleet starts.
- Settings › Server says each thing in plain words, in both languages: what each switch does, how another device connects and what is missing for Fleet to start.
- A missing Node.js is no longer reported as a missing engine, a failure of "Keep the server running" is said at its own row, and with `carrier` missing the switch that lets other devices connect says why it is off limits.
- A warning over a Settings page no longer pushes the whole window, sidebar included, off screen.
- The home of Settings › Terminal is drawn as the rest of Settings: one card per family with a row per screen, and one notice for the screens that Classic hides.
- Settings › Terminal says each setting in plainer words, on all its screens, and a setting that would change nothing as things are is dimmed, saying why.
- In Terminal settings, a fallback font that is not installed says so, and the Text preview no longer names it as the one drawing the icons.
- In Terminal › Blocks, the "follow the theme" colours include the ones you picked in Colors.
- Settings › Appearance says each setting in plainer words. Surfaces (glass or flat) is under Layout, beside the drawing that shows it.
- "Line numbers" now rules code blocks too: they were numbered from 5 lines whatever it said.
- Turning Ligatures off now stops fonts such as Fira Code from joining != and >=.
- In Appearance, Ligatures is off with the system font, which has none, and blur, veil and saturation say they need a picture.
- In Dictation's statistics, the dates under the chart by day sit where their bars start, instead of a few days to the right.
- Settings › Dictation says each setting in plainer words, on all its screens.
- In Dictation, "Live text" with the Pill and "Keep the audio" with "Keep the text" off are disabled, saying why, since they changed nothing.
- General, Notifications, Keybindings, Keep awake, Chat, Sidebar, Permissions and About in Settings say each setting in plainer words.
- Keep awake's screen switch moved out of "By hand", since it holds for the agents too, and the page's top row has the menu's button instead of a switch that read off while agents kept the Mac awake.
- Settings › Chat has the text size, spacing and width of the messages in a group of their own, Text and layout.
- "Open the calls that failed" and "Animate the icon" are off, saying why, while they would change nothing.
- Keybindings says how to change a shortcut, and a clash is shown on the row's own line. Quick open, Search and Check now are named for what they do: Open a file, Search the sidebar, Check GitHub for ready issues.
- Settings › Sessions says each setting in plainer words. "Delete after" no longer reads as days spent archived: it counts from the last activity, like "Archive after".
- Settings › Sessions shows what the ages do as the footer of Archive and delete, and a save that fails under the group that made it.
- In an account's color picker (Settings › Providers), "no color" is drawn with the same clear symbol as a terminal tab's close, centered, instead of an off-center ring.
- In a session's header, no line is drawn beside the Terminal, Files or counts button while what it opens is open.
- The buttons across the app are drawn by one style, so they match in height, type and states, and Terminal's, Files' and ‹ ›'s capsules in the header are one kind of group.
- Every "nothing here" and loading state is drawn the same way, on a page, a card, a popover and the sidebar: the title is larger than the line under it in the small ones too, both follow the app's text size, and Remote Hosts and the Settings search with no results match the rest.
- Lists with no results, or still loading, say so with one line drawn the same way, and the new terminal button reads "New Terminal" everywhere.
- Start Fleet, the arrows of an attachment's preview, a subagent's back and Stop, and the small × of a chip look like the rest of the app's buttons.
- A conversation's dividers (You stopped, Context cleared, Forked, the change of agent) no longer cut their words off while there is room for them.
- The options of the sort and grouping menus, the copy and fork buttons and the folder steps take the same fill under the pointer as the rest.
- Notices, banners and warnings are drawn the same way everywhere: the colour says what it is (grey, blue, orange or red), the buttons move under the text when there is no room, and the notice of a sleeping session is grey instead of indigo.
- An error under a setting lines up with its title, with its icon beside the words, and the field shows only the orange ring.
- In Settings, the text under a group is smaller, and the button on that line (Remote Hosts, "Check again" in Server › Programs) is at the right.
- Settings › Providers says what each thing is for in plainer words: "Text generators" is now "Session titles", "Binary path" is "Program path", "Label" is "Short name", and errors say what to type instead.
- On that page, errors and saved notes are said under the group they belong to, "Add account" is under the accounts, and "Check this Mac again" closes each screen.

## [0.33.0] - 2026-12-12

The app has a file explorer: a panel beside the conversation that lists the session's folder, reads its files, shows what the session changed, finds a file by name or a word in the open file, and attaches lines to the message, for a session of any host.

### Added

- A file explorer inside the window: a Files button opens a panel beside the conversation with the session's folder as a tree, for a session of any host, and the files the conversation names open in it. It draws text with highlighting, Markdown (preview or source), images and folders, with breadcrumbs, and says why a file is not drawn (a probable secret, a file too large, a binary, one outside the folder). It marks what changed since the session began and shows the diff of a changed file in a Changes tab, and it follows the folder as files change. A file is found by name from anywhere in the folder (⇧⌘O or the tree's filter), and a word is found in the open file (⌘F when the preview has the keyboard); the preview copies the file and goes back and forward through what was opened. Click a line number (⇧-click for a range) to attach those lines to the message as a chip, `path:36-38`, and the menu of a file offers Attach, Copy path and, on This Mac, Show in Finder and Open with. The panel is resized, can fill the window, and comes back as it was left. Spec: `docs/specs/file-explorer.md`; the area: `docs/macos/files.md`.

### Changed

- Settings › Server now shows version and compatibility inline in Status (removing the separate Sessions row and Version section), unifies both server startup switches under Startup, moves Fleet's starting and stopping switches to Fleet › Behavior, and moves Programs (with `carrier`, `Node.js`, `git`, `GitHub CLI`, and `PATH` in the Onboarding row style) into a dedicated sub-screen inside Server.

### Fixed

- Onboarding and Settings › Remote Hosts now refer to a remote host as another machine rather than another Mac, since a server can run on Linux too.
- A turn snapshot (the copy of the folder that a fork starts from) no longer runs the repository's own code: a clean or smudge filter, a hook or `core.fsmonitor` of the repository could run when a turn ended, and now it is taken with the same guard as the starting state. A turn snapshot holds the bytes on disk, not what a filter would give.

## [0.32.0] - 2026-12-12

The app is a front end of a server: it connects to Carrier servers on other machines (over Tailscale or with a token) and shows the sessions of every host at once. It ships as a signed and notarized disk image with the engine inside it, so it needs neither Homebrew nor Node.js, and the headless server ships as a tarball. Fleet, the epic automation, is set up from the app with no terminal.

### Added

- Fleet setup: a Mac with no `~/.carrier/engine.json` no longer needs a terminal to set the epic automation up. The Fleet home in the app, and each Fleet page of Settings through its Set up Fleet button, show a wizard that makes the file: who Fleet acts as on GitHub (Me, under your `gh` login, or Bots, as Agent Forge bots so a review can approve, with a card to create them), the AI account that runs each role, an optional Lead reviewer and the repositories to watch, in four steps for Me and five for Bots, with "Skip the rest" from the second step. It gives each role the model and effort `carrier init` starts it on, never replaces a file that is there, and leaves Fleet stopped until you start it ([ADR 0088](docs/adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)). Against a sessions service older than the app it says to restart it and writes nothing.
- The sessions service answers `getEngineSetup` (the host's `gh` login and its Agent Forge bots, `{ login?, forge: { installed, registry, agents } }`) and `createEngineConfig { author, reviewer, leadReviewer?, repos }`, which makes `engine.json` once and is refused with `alreadySetUp` when it is there; `carrier init` and the setup share the rule for the model each role starts on. `--fixture-no-engine-config` starts the app's fixture with no `engine.json`.
- Carrier.app and its disk image are signed with Carrier's Developer ID and notarized by Apple, so the app opens with no Gatekeeper warning and macOS keeps its Accessibility permission across updates (the first notarized release asks for it once more, since the signature changes from ad hoc): `macos/sign-app.sh` signs the app inside out with the hardened runtime and one entitlement, the microphone, `macos/notarize.sh` notarizes and staples the disk image before the update signature is made, and `macos/release-local.sh <version>` does the whole chain on one Mac; a release run without the Apple secrets still signs ad hoc and says so.
- Carrier.app ships as a `.dmg` (open it and drag Carrier to the Applications folder) with the engine inside it: the app no longer needs Homebrew to run its engine, and needs Node.js 22 or newer, which the first run checks. The same engine, without Node, is the headless server: `carrier-server-X.Y.Z-<platform>-<arch>.tar.gz` for macOS and Linux, arm64 and x64, on each release, with its checksum ([ADR 0086](docs/adr/app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)).
- A host that is the same server as This Mac, or as a host you added before it (This Mac added by its Tailscale address, or one server added twice under two names), is shown once: its sessions, projects, group in the sidebar, host choices, notifications and badge are not counted a second time, and the host that stays is This Mac, then the first one you added. Settings › Remote Hosts still lists it, with "Same server as This Mac" (or "Same server as <name>") at the start of its row, so you can remove it. `hostInfo` of the sessions service now also says the server's id (`serverId`, null while `carrier server` never ran there).
- A file dropped on a message is uploaded to the host of its session, whichever host that is, This Mac's included: the chip shows "Uploading · 40%" while it goes, says in words why when the host refuses or cannot be reached, and Send waits for it; taking the chip out removes the copy from the host. The sessions service takes four requests for it, `beginAttachment`, `putAttachmentChunk`, `finishAttachment` and `discardAttachment`, checks the name, the order of the chunks and the size (25 MiB a file, 1 GiB waiting in all) and drops an upload whose connection closes. A folder can still be attached only to a session on This Mac.
- The sessions service answers three reads that a client no longer needs a disk for: `getEngineConfig` (the engine's config as the engine loads it, with a revision), `listForgeAgents` (the Agent Forge bots, by name, label and app id), and `providers` now also says each account's editor fields (`autoCompact`, `launchArgs`, `idleCompaction`, `model`, `provider`), who uses it, and whether `providers.json` exists. The app still reads the files until its Settings pages are moved over.
- Settings › Server has "Start this Mac's server when the app opens", on by default: turned off, the app starts the server of this Mac only when you start a session on it or press Start.
- A server's `sessions.json` has a `newSession` object (provider, model, reasoning, access and where a session works), and a session started without naming a provider (`carrier chat --workspace` with no `--agent`, a plan with none) opens with it; `carrier config` and the new `getSessionsSettings` request edit and read it.
- A new session starts on the host of what you selected: a session gives its host, and the + of a sidebar group or a project's New session here gives that project's host. With nothing selected it starts on the last host you started a session on, and if that host does not answer, on This Mac, or on the first connected host when This Mac does not answer either; with no host answering, the New session view says so and cannot send. The sheet that chooses where to work changes the host of that draft only, and the draft starts over for the new host.
- The + of a host group in the sidebar shows for any host that answers and starts the new session on it.
- A host's notifications can be muted, a switch apart from hiding it: "Mute notifications" in the host header's ⋯ menu in the sidebar and "Notify me about this host" in Settings › Remote Hosts › View (This Mac cannot be muted). A muted host posts no banner or reminder, counts in no Dock badge or menu bar dot and is left out of the status menu's "Sessions · N need you", while its sessions stay in the sidebar and the menu's list and its header shows a small crossed bell; turning it back on says nothing about what it held meanwhile. Hiding a host in the sidebar still does not mute it. [ADR 0078](docs/adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md).
- The menu bar icon's orange dot also lights when a session needs you on any host that answers and is not muted, not only for an epic or a problem; the count and the bar stay the epics'.
- A session that needs you on any host notifies, counts in the Dock badge and is reminded, not only on one host: each host is remembered apart, a host that does not answer counts toward nothing and, when it answers again, only what changed while it was away notifies, and more than three sessions of one host in one go are a single banner that names the host ("4 sessions on Mac Studio need attention"). A host you remove, or give a new address, stops counting in the Dock badge and the reminders at once. With more than one host, the banner of a single session (Needs attention, Done and the reminder) says which host it is on ("It waits for an approval on Mac Studio"), and a click on a banner whose host you removed, or whose session is gone, brings Carrier forward and selects nothing. [ADR 0078](docs/adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md).
- In the sheet that chooses where to work, a host whose projects cannot be read has a card under its heading instead of a long orange line: one state for a host that runs a different Carrier version (Try again), "Can't reach host" for one that does not answer (Reconnect, the same as the sidebar's) and "Couldn't read projects" with the host's own words for any other refusal (Try again), each saying in one sentence what to do and naming the host.
- The models of Antigravity that a role names (the full id with the level in it, such as `gemini-4-argon-low`, which the chat lists as a family and a level apart) are listed by the host that has it and not by the app: the sessions service answers `harnessModels { harness: 'agy' }` by running `agy models` itself, with the account's own program and the host's environment (20 s at most, a typed refusal when it fails or hangs, kept for the revision of its offers), and the app keeps them for each host next to the other offers, so a remote host's Antigravity families are its own and the app runs no program to learn anything about a host; `carrier config` on this Mac no longer stands in for a remote host. [ADR 0079](docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md), [ADR 0084](docs/adr/server/0084-the-models-of-antigravity-that-a-role-names-come-from-the-host-even-now-that-the-chat-serves-antigravity.md).
- A session of another host shows the account of that host: each host says its own agents and accounts (`offers`, with a revision of its content, and `subscribe { offers: true }` for the `changed` notice of topic `offers`), and the app keeps them and what each agent offers for each host, so two hosts with an agent of the same name show their own icon, color and label and their own models, and changing one host's accounts drops only that host's offers. [ADR 0079](docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md).
- The sidebar shows the sessions of every host at once: with more than one host, `By host` (first in the sort menu, and the order until you choose another) makes a section per host with its workspace groups, a host's header is a title with its icon, name and status (no counts) that folds, with a small orange dot while it is folded and something waits for you, or is hidden from the sidebar ("1 host hidden · Show"); ⋯ › Change Icon & Color… gives a host one of 15 named colors (kept by this app; with its no-color cell, two full rows of eight) and one of 23 icons, three full rows of eight with the Carrier mark as Auto (the icon is the one Settings › Remote Hosts edits, and This Mac keeps the Carrier mark), and Settings › Sidebar › Host color can tint just the header or the whole host, the pinned sessions of all hosts are one group on top, the other orders mix hosts with a pill on each remote host's rows, a host that does not answer keeps its last rows dimmed and its "Needs you" is not counted, the Sessions row has a Filter button (status, agent and host) shared with the Sessions home, and search matches the host's name; the Sessions home, Snoozed, Archive, the status menu and the command palette list every host's sessions. With one host nothing changes. [ADR 0078](docs/adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md).
- The sessions service tells a connection when something changed instead of being polled for it: `subscribe { sessions?, sessionIds? }` replaces the connection's subscriptions to the list and up to 50 sessions and answers the list's revision and each session's event cursor, and the service then sends a one-line `changed` notice (no data, at most one per 100 ms for each topic, the last change always followed by one) that the client answers by reading `list` or `events`; a subscribed session is not closed for being idle, a closed connection drops its subscriptions, and notices cross the remote gateway as one frame each. [ADR 0076](docs/adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md).
- Settings › Remote Hosts is only the connection flow: a list of the hosts you added with one line of their state (connected, cannot reach it, did not accept this Mac, a different Carrier version, sessions service not running) and a View button that opens the host to edit its address, name, token and icon, check it again or remove it; an empty state with a globe explains how to add one, and Add Remote Host… sits below the list.
- `carrier server`: the server's remote connection, for a client on another machine. One WebSocket port (`--listen host:port`, loopback or Tailscale addresses only, default `127.0.0.1:47770`), a token in `<folder>/server.token` sent as `Authorization: Bearer`, and a stable server id in `<folder>/server.id`. `/chat` and `/engine` join the client to that service's own protocol, one message per frame, and `GET /info` says which server it is and which services are up. It starts neither service, and a client on the same machine keeps using the Unix sockets, which do not change.
- Add Remote Host no longer asks for a token when the other Mac is on your Tailscale account, and the Server page, once sharing is on, shows Tailscale (one row, with a link to get the app and an account when there is none), SSH and the token, in that order.
- Settings › Server has a Startup switch ("Keep the server running"), says for how long the server has been up, and an ⓘ opens its details; the Connection row is gone.
- `carrier server logs [-n lines] [-f]` shows the server's log; `carrier server status` now says in words how long it has been up, whether the login job keeps the process, and where the token, Tailscale and log are; `install` run again keeps where it listens, and `start --listen` says so instead of ignoring `--listen` when the login job is installed.
- Settings › Server's SSH group now says whether Remote Login is on (with a button to Sharing), offers the Mac's name or address for the tunnel, uses port 47771 on the other device, and gives the address to add and a command that tests the tunnel.
- `carrier server install` makes the server start when you log in and again if it crashes (a launchd job, no administrator needed), `uninstall` undoes it, and `--listen tailscale` listens on this Mac's Tailscale address, waiting for Tailscale to be up at login.
- `carrier server` lets in a device of your own Tailscale account with no token: Tailscale itself says whose device it is (`tailscale whois`), and it must be yours and have no tags. The token still works, and is the only way over an SSH tunnel.
- `carrier server start`, `stop` and `status [--json]` run the server's remote connection detached, end it and say whether it runs, where, the token file and what Tailscale says of this machine (its addresses and `.ts.net` name). The server also starts the sessions service when a client asks for it and it is not running, so a remote client no longer gets a 503 for a service that left after its last client.
- Settings has a Servers page: add the `carrier server` of another Mac (its Tailscale address and token; the token is kept in the Keychain), edit it or remove it.
- The sessions service answers `watchProject { repo }`, `unwatchProject { repo }` and `listWatchedRepos` (the engine's `repos` list, `null` for a host with no `engine.json`, and whether the engine runs; `watchProject` and `unwatchProject` change one repository at a time), `getProjectIconImage { path }` and `setProjectIconImage { path, mime, data }` (a PNG or JPEG of at most 32 KiB, kept in `<folder>/sessions/project-icons/` and named by the project's `icon.image`), `previewProjectCleanup { folder }` and `deleteProjectFolder { path }`, which deletes the folder of a project Carrier cloned or created with its session worktrees and its entry, and answers `{ deleted: false, blockers }` instead when there is unsaved work or an open session.
  `listProjectWorktrees` takes `folders` (up to 100) and `listProjectDisk` takes at most 500; `carrier config` runs the new writes too, and `cleanProjectWorktrees` and `deleteProjectFolder` only through a running service (`project.needsService`).
- A project's icon image, Also delete from disk and the Carrier switch work on any host, not only on this Mac: the image is made small enough (at most 32 KiB) and kept by the project's host, the delete of a project's folder on a server asks it (it says what holds unsaved work and touches nothing, or deletes the folder), and the switch of Carrier asks the host's engine what it watches. Locate… on a project of a server browses that server's disk.
- A worktree's row says one verdict (In use, Unsaved work, In review, Safe to remove, PR closed or Pushed) with the facts under its name, in place of the activity and the integration chips.
- A project's page in Settings › Projects is redesigned: a header with the project's icon (a click changes it, an image on any host), its name as a field, the host it is on with its repository and its tags; then Location (the folder, with Reveal in Finder on this Mac and Copy path on another host, and GitHub), New sessions (Offer this project, Start with, Work in, Base branch and Actions as the last row), Worktrees and disk, Watching and Remove. Pin and a New session here button are in the toolbar; New session here is off, and says why, for a project of a server that is not the one in use.
- A project of another host opens on that host's own connection, and a host that does not answer shows what it last said, dimmed, under a notice with View host; a project whose folder is gone shows a notice with Locate… on its host.
- Settings › Server's Remote Login row keeps its Open Sharing settings button while Remote Login is on, and with Tailscale running says it is not needed and can be turned off there.
- The first time Carrier opens, a guide takes the window in five steps: how Carrier looks (color scheme, accent and theme, changed live), which agents (Claude Code, Codex, Antigravity) and programs (git, the GitHub CLI) are installed and signed in, with the command that fixes what is missing and Open in Terminal to run it, the system permissions, and how the pieces fit together; none of it blocks you, and Skip for now ends it. Finishing it the first time takes you to New session. Someone who already used Carrier is not shown it, and Welcome to Carrier… in the Carrier menu and the row "Get Started with Carrier" in Settings › About open it again. `--onboarding` shows it on any launch.
- Settings › Permissions has a group "For your agents, not Carrier" with Full Disk Access and Screen & System Audio Recording, each with what macOS says about Carrier and a button to its pane of System Settings. An agent has them only when the app that started it does, so a chip says what Carrier has and not a promise about every agent; neither counts toward the Permissions badge.
- Drafts: ⌘S in the message box puts what you wrote (with its pasted texts and files) aside and empties the box. With the box empty, the same button brings one back, in any session, even after reopening the app.
- Type `@` in the message box to name an agent or another session: the agent can then read that session, or hand the work to that account with the model and reasoning you pick on its tag.
- The chat MCP tool `history` is now `session_read`, next to the other tools that reach sessions.
- Settings > Providers sets the model and reasoning an account starts with.
- An account in `providers.json` can set a default `effort`, and the chat now starts on the account's default `model` and `effort` when the chat agent names none.
- An agent of the chat can list your other sessions, and read the ones you name in a message.
- An agent can create a session for you, send a message to one you named and stop what it is doing; it never has more permission than the session that asked, and approving and deleting stay yours.
- An agent that delegates can choose the reasoning effort of the agent it starts, list the ones it started and cut one off.

### Changed

- The epic automation is called Fleet on screen (the sidebar section and its shortcut, the menu, Start and Stop Fleet, notifications, the Settings group and the words of its pages); Carrier stays the product, the app and the CLI, and nothing is renamed in `engine.json`, the sockets, `carrier start` or the config keys ([ADR 0088](docs/adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)).
- Settings' Automation group is Fleet (Watching, Roles, Identities, Behavior) and the Engine page is gone: Starting and Programs are on the Server page, "Fleet reads GitHub as" is the last group of Identities and Files (Carrier folder, Logs, Start log) is the last group of Behavior. Nothing was dropped.
- The app is published as `Carrier-X.Y.Z.dmg` and `Carrier-X.Y.Z-intel.dmg`, no longer as zips: the update feed, the Homebrew cask and the checksums point at the disk images ([ADR 0086](docs/adr/app/0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)).
- The Settings pages of This Mac's server (Behavior, Watching, Roles, Identities, Providers, Engine) now ask the sessions service for what they show, instead of reading `engine.json`, `providers.json` and the Agent Forge registry from disk. A page shows "The sessions service is not answering" (with Start Server) or the engine's own words for a config it would not load, never old values. A change made by hand in the file shows the next time you open the page, come back to the app or save. Start Carrier knows the server has an `engine.json` from the server.
- The sessions service's hello no longer lists capabilities, and the app and `carrier` no longer check a request against a list before asking: every host runs the same version as the app, so there is no path for a host that lacks live updates, offers, models or project notices, and a host that answers with another protocol or Carrier version is one state, "a different Carrier version". The engine's hello still lists its requests. Nothing is migrated.
- The app no longer polls the projects of a host that says when they change: This Mac's list (every 3 seconds) and the remote hosts' lists (every 15 seconds) are read when the host sends a notice that its projects changed, when the connection comes back, and on a 60 second safety read, so an idle host costs one read a minute and a project added, renamed, moved or removed shows at once. There is no periodic read for a host that does not say it (every host runs the same version as the app), and the Projects page and the New session sheet still read when they open.
- Add project (Settings › Projects and Watching) works only on This Mac: the sheet has no host select and never talks to another host. In New session the same sheet keeps its host select and acts on the host you choose.
- New session here on a project of another host starts the session on that host, and is off only while the host does not answer or the folder is gone; "Switch to {host} first" and the "in use" words are gone from Projects, and so is the order of its sections by the host in use.
- The command palette starts a session on the host of the project you pick, its project rows are per host, and the sidebar group titles, project tiles, the session menu and the model pickers use the projects and models of the session's or project's own host.
- The context button of a session shows the usage of that session's account on that session's own host, not This Mac's: each host keeps its own usage, so the same account name on two hosts shows two sets of numbers.
  A host that does not answer says "The limits of {host} could not be read.", and one with nothing for that account says "{host} has no limits to show for this account."; a session of another host has no Open Usage button.
  The Usage page is still This Mac's.
- The page of a project of another host is read-only: it still lists the project, shows its worktrees, disk and what the host watches and starts a New session there, and says "This project is on {host}. Change it on that host." where Pin, the name, the icon, the tags, the new-session choices, Actions, the Carrier switch, Remove and a worktree's Remove and Clean up would write; a project of This Mac is edited as before.
  Locate… and deleting the folder on another host are gone with it.
- A draft of a remote host takes the documented default for Start from (Remote) and no longer reads This Mac's `sessions.json`.
- An old `servers.json` that still has `active` loads as before and the key is dropped at the next write.
- Settings configure the server of This Mac and no other, and the app no longer has a "server in use" for them: Providers, Roles, Watching, Behavior, the Engine page's GitHub identity, and the Sessions ages read and write through This Mac's connection whichever host you are looking at, so with a remote host chosen they no longer show This Mac's values while writing the other machine's, and a change is never sent to a remote host. The Roles and Watching model pickers list This Mac's providers, the Watching page lists This Mac's projects and checks their folders on this Mac, and the first `providers.json` is written at launch whether or not a remote host is chosen. Each host owns its own configuration; edit a remote host's on that host.
- The app starts, replaces and stops This Mac's sessions service for This Mac whether or not a remote host is the one being looked at, so it no longer stays down at launch when a remote host was chosen.
- An epic's account marks and facts, and a session's peek card, look the account up in the right host's list (This Mac's for an epic, the session's own host for a session) and not in a host chosen for the whole app (the app has no such choice any more).
- The search of Settings › Projects is the glass capsule of Providers (one shared piece, `GlassSearchField`).
- Settings › Projects lists each host's projects in its own section (This Mac and each server you added) as rows, not a table: name and tags, repository and path, last activity and size; the Carrier column, the Watched chip and filter, the Group choice and the row of filter chips are gone, rows are ordered by name, and the page is as wide as the other Settings pages. Each host loads on its own, with skeleton rows the first time and an Updating note when it is read again, and a host with no projects, a search with no match or a server that does not answer has an empty state with an icon. Under each host it says where its new clones go.
- Settings › Remote Hosts no longer lists This Mac or has Show sessions, and does not mark a host as the one being used: editing or removing a host only touches its own connection.
- A repository cloned from New session is no longer made watched automatically: the "Let Carrier watch this repo" switch is gone from the sheet, and so is the small teal eye on a project's row.
- Open a folder… and Choose… in the Add project / Choose where to work sheet browse the disk of the server you are connected to with the app's own folder browser, so they work the same for the server of this Mac and for a remote one; a folder dropped from Finder is only accepted when the server is this Mac.
- The project sheet of Choose where to work has a host select: All hosts, each server and Add Remote Host…; with All hosts it lists the projects of every host, each group under its host's name, and choosing a project of another host starts the draft on that host. Remote Hosts has no "in use" mark and no Show sessions button.
- Settings' first row is now the Server: the server of this Mac, with the Carrier mark on a tile a little bigger than the others, its state under the name ("Running · 0.26.0") and a page of its own with whether it runs, Start and Stop (Stop asks first), the version it reports and whether that is the app's, and how many sessions it holds.
  The Servers page is now called Remote Hosts: a list of This Mac and the servers you added, each with whether it answers, its address and its version, a trash icon to remove one, Add Remote Host… in a compact sheet (address, name, token and an icon; it checks the server before keeping it and says what is wrong in words), an icon you can change later with the secondary click, and three rows that say how to use the server of another Mac.
- The chat host is now the sessions service, under that name everywhere: its folder is `<folder>/sessions/` (with `sessions.db`, `sessions.sock` and `sessions.json`, where it was `chat/`, `chat.db`, `chat.sock` and `chat.json`), its process is `carrier-sessions-host` and the MCP its agents see is `carrier-sessions`.
  Nothing is migrated: sessions made before this change stay under `<folder>/chat/` and are not shown, and the settings of the old `chat.json` are not read.
- The buttons of a session's header (Subagents, Processes and the terminal) have room between them instead of touching.
- The filter of Settings > Providers is a glass capsule like the search of the sidebar, resting on the panel instead of inside a card.
- The close button of a terminal tab is the system's `xmark.circle.fill`, larger, instead of a small cross.
- Settings > Dictation: the radio of the speech models has more weight and contrast, and the Download button no longer repeats the size, which has its own column.
- The two buttons of Settings > Watching (Check now and Watch a project…) have room between them instead of touching.
- The project requests of the sessions service are renamed: `projectWorktrees` is `listProjectWorktrees`, `projectDisk` is `listProjectDisk`, `projectClones` is `listProjectClones`, and `editProject { path, key, value }` is `updateProject { path, name?, pinned?, hidden? }`; `editProjectIcon`, `editProjectDefaults` and `editProjectTags` become `updateProjectIcon`, `updateProjectDefaults` and `updateProjectTags`, and `setProjectActions` is `updateProjectActions`.
  `updateProjectIcon` no longer takes an image name: `changes.image` is only `null`, and an image is set with `setProjectIconImage`.
  `cleanProjectWorktrees { folder, run }` is two requests, `previewProjectCleanup { folder }` and `cleanProjectWorktrees { folder }`. Nothing keeps the old names.
- Settings are organized by who owns what they set: above a divider, the server's side (the Server tile first and alone, Remote Hosts under it, Work with Providers, Sessions and Projects, Automation with Watching, Roles, Identities, Behavior and Engine); below it, this app's (General, Appearance, Notifications, Keybindings, Dictation and Keep awake, then Workspace with Chat, Sidebar and Terminal, then System with Permissions and About). A search also finds a page by the name of its heading. "Start Carrier when the app opens", "Ask before stopping Carrier" and the Programs (`carrier`, `node`, the `PATH` and Look for the tools again) moved from Engine to the end of the Server page, and "Ask before deleting a session" moved from Sessions to Chat.
- Model panel: the provider tabs have no box, a line marks the one chosen and every tab shows its name. The chosen Reasoning and Access words always read, whatever accent you pick (a light yellow or green no longer leaves white words on it).
- Sessions grouped by status now list what needs you first, then unread, idle and asleep, and Working last. The command palette and the status filter follow the same order.

### Removed

- Health, all of it ([ADR 0085](docs/adr/app/0085-carrier-no-longer-checks-the-health-of-the-machine-after-the-first-run.md)): the Settings page of 0.30.0 with its sidebar row and badge and the "Ready for Carrier" and "Can sign in" checks, the fix buttons of New session and its "signed out" and "missing" notes on agents, the `health` request of the sessions service (an older host still answers it; the app does not ask) and the `state` the MCP tools `agents` and `capabilities` gave each agent. The first-run onboarding is the one place that checks git, `gh` and the agents, and an agent that cannot start fails with its own error. `carrier doctor` in the terminal stays.
- The app preferences `chat.newSession.agent`, `model`, `effort`, `access` and `workIn`: Settings › Sessions "Starts with" and "Work in" are now the server's own (`newSession` in its `sessions.json`), so a new session on another host starts with that host's, not This Mac's. The old values are not carried over: choose them again.
- The app's "server in use": New session, Add project, the sidebar's + and the pickers name their own host, and `ServerRegistry.active`, `HostConnections.inUse` and the default address of `SessionsClient` are gone.
- The `cloneRepo` and `createProject` requests of the sessions service and their capabilities: a clone is `cloneProject` and a new project is `newProject`.

### Fixed

- A host that goes away is shown as not answering at once even when a request on its connection failed first: the app closed that connection itself, and the loop that waits for the host's notices was not told, so it slept up to the safety read (20 seconds) on a dead connection.
- The dev build's Dock icon keeps its "DEV" label: the first change to the app's settings used to clear it, and now it is shown whenever nothing needs you (the count replaces it while something does).
- The Subagents list of a session's header stays open when its button is clicked; it closed again a moment after opening.
- With another host looked at, a Behavior, Watching, Roles, Identities or Engine identity save that the host cannot take is refused ("The sessions service is not answering") and never written to This Mac's `engine.json` through `carrier config`; the Roles page lists and creates skills on This Mac and not on another host; and the app no longer creates a remote host's accounts at launch because This Mac has no `providers.json`.
- Keep awake counts only the sessions working on this Mac, whichever host you are looking at: a session working on another host no longer keeps this Mac awake, and this Mac's own sessions count while another host is selected. The Keep awake page says it is for this Mac.

## [0.31.0] - 2026-12-11

Files the agent names are links, Mermaid diagrams are drawn in the conversation, and the message box takes blocks of code. Terminals and failed sessions can notify you, the notifications are clearer and all on by default, and the model panel is much smaller. The Home page is gone.

### Added

- A file or folder the agent names in its messages (in code or among the words, in tables too) is a link when it exists on this Mac: a click shows it in Finder and ⌘-click opens it. Apps and scripts are only shown, never opened.
- Three backticks on a line open a block of code in the message box, on its own block with the name of its language and its file icon at the top (click it to pick another, with a search), a × to cancel it (the code stays as text), colours for what the code says, and Return for a new line while you are inside it. The three-backtick lines cannot be edited, so the block never breaks. Your sent message shows the block the way the agent's code is shown.
- Usage has a 24-hour range beside 7d, 14d, 30d and 90d: the chart shows the last 24 hours one bar an hour.
- A notification when a program in a terminal asks for one (OSC 9 or OSC 777: a finished build, a tool that waits for you), in any terminal, session or epic pane. A click opens that pane. Switch: From programs, in Settings › Notifications. The bell alone is not told.
- A notification when a chat session fails: it could not start, or its turn ended in an error (switch: Failed, in Settings › Notifications). Before, such a session was told as done, or not at all. A session started by another session that begins to wait for an approval is told too.
- Mermaid diagrams are drawn in the conversation, natively: switch between the diagram and its code, or expand it to zoom. One that cannot be drawn stays as code.
- The agents of the chat are told that it draws Mermaid and what Carrier's own tools are for, so in a new conversation they draw a diagram without being asked.

### Changed

- The branches of a folder you work in (no worktree) are listed in the Remote and Local tabs, as the picker of a new worktree has them, instead of two sections.
- A long text pasted into the message box stays where you pasted it, between the words before and after it, instead of piling up over the text, and the message you sent shows them in that same order. A click on the card opens it to read and edit, and its × takes it out.
- In Settings › Dictation › Sounds, each row reads sound, play button, switch, with the play button next to the sound it plays. Moving the Volume plays the Start sound at the new level, so it can be heard as it changes.
- The Home page, which had nothing in it, is gone: no row in the sidebar, no Home in the View menu or the command palette, and ⌘1 is free. The window opens on a new session, and so does anywhere it did not know where to go.
- The conversation timeline's ticks sit a little further from the edge (4 pt), better balanced with the card that opens beside them.
- The words of the notifications are clearer and speak to you: "needs your attention", what is waiting for you and what to do next (for example "Open Carrier to start it again"). Same ones in Spanish.
- Every kind of notification is on by default, including A problem and a session that is Done; each still has its own switch in Settings › Notifications. The map of what the app notifies is in `docs/macos/notifications.md`.
- The Dock badge counts everything that waits for you: epics that need a person, epics ready for test, sessions that wait for an approval and the sessions they started that wait.
- A Claude or Antigravity session is titled with the title its provider gives it in the first turn, instead of the first line of your message, with no text generator to set up. The order is now your Rename, the provider's title, the text generator's and, last, the first line. Codex gives none, so its sessions keep using the generator. Regenerate title still writes over it.
- Text drawings (boxes, file trees) in a code block no longer wrap their lines; they scroll sideways.
- Claude sessions of the chat run on Claude Code's own system prompt, as in the terminal; until now only a session that had switched agents did.
- The panel that chooses a model is much smaller: one line per model, and the reasoning and the access are buttons you click instead of sliders. It is the same in the message box, Settings > Sessions, Settings > Roles, and a repo's and a project's settings. The model search shows only for long lists; where you could type a model's name, "Other model…" opens it.

### Fixed

- Antigravity's pools in Usage list the 5h window before the Weekly one, as every other list does.
- Code between backticks shows as code in the message box and in the message you sent: on its rounded box, in the code font and colour of the agent's answers (in the sent bubble without the backticks).
- A turn that stops on a limit or an error before using any token no longer leaves "sonnet 5.5 · 0 in · 0 out" under the error; a count of zero is not written any more.
- The time under a message reads "2m ago" with the relative Time format, so it is not mistaken for how long the turn took.
- New session keeps what you chose (repository or folder, branch, worktree) when you go to another page, such as Usage, a terminal or a notification, and come back. Pressing New session while the draft is open, or opening it from a project's +, still starts that part over.

## [0.30.0] - 2026-12-10

A chat session can run on Antigravity, next to Claude and Codex. Codex sessions can edit files with Carrier's default permissions and show their subagents and background processes. Files wear many more icons, with four sets to choose from, and ⌘W in a terminal closes the terminal instead of the window.

### Added

- Antigravity is a provider of the chat: a session can run on an `agy` account, choosing its model (each family with its levels of reasoning), its permission mode and its commands and skills from the message box, with approvals, Stop, resume, usage and the chat MCP, as Claude and Codex do. The host speaks to `agy acp` (the Agent Client Protocol); the session uses your own Antigravity login, and what it asks for follows your `toolPermission` setting. Its subagents show as rows with the calls they make and what they reported (starting one and its report to the main agent run without asking), and a command it leaves running in the background is listed as a process until it ends or you stop it (which ends all of them: agy has no way to end one). It cannot fork a conversation or delegate yet.
- Codex sessions can edit files with Carrier's default permissions: a file change is asked about (Allow, Deny, for the session) and shown as an edit with its diff, where it used to be refused and invisible. The agent's questions, its requests for more permissions, an MCP server's approvals, web searches, images, plans and compactions are shown as well.
- A Codex agent is woken when a subagent or a background command it started ends after its turn did, with the result as the input of a turn, as Claude's is.
- Codex sessions show their running subagents and background processes in the window header, as Claude's do: a subagent's work is drawn inside its run line, a command that outlives its turn is listed under Processes, and Stop ends either one. The host asks Codex for its experimental API to read them, and expects Codex 0.175.0.
- Settings > Appearance > File icons: files wear the icons of Material Icon Theme, Catppuccin, Symbols or Charmed. The row for the app's own icons is now called Interface icons.
- A folder a conversation writes as code (`src/`) has its folder icon before it.

### Changed

- Files wear many more icons: all of Material Icon Theme's (5.41.0) instead of 19, matched by its own rules, so configuration files, tests and most languages have one of their own, with the light variant on a light theme.

### Fixed

- ⌘W with a terminal focused closes that terminal (its pane in a split, else its tab) and no longer the whole window; with nothing of the terminal focused it still closes the window.

## [0.29.0] - 2026-12-09

A session can be forked from the end of a turn. The conversation draws much more of the markdown agents write, shows each file with the icon of its type and marks what happened to it (a stop, a failure, a fork) with cuts across it. There are twelve more themes, and Settings > Terminal no longer freezes with Glass on.

### Added

- A session can be forked from the end of a turn: the chat host (capability `fork`) makes a new session titled `Fork: <title>` with the conversation up to that turn and, in a git repository, a worktree of its own holding the files as they were then; where the conversation cannot be forked natively it goes on by handoff and says so. The app shows a Fork button in the footer of the last answer of each forkable turn of an idle session and opens the new session while it is made; Claude and Codex both fork natively at the turn.
- Twelve more themes, for 32: Kanagawa, Flexoki, Vitesse, Synthwave '84, Cobalt2, Zenburn, Vesper, Shades of Purple and four of Carrier's own, Crimson, Obsidian, Matrix and Cyberpunk.

### Changed

- A fork starts with a cut across the conversation that names its source and turn, and what it lacks is in orange cards, instead of grey lines.
- A file named in a conversation has the icon of its type before it, in the text and in inline code; copying it gives only the words.
- Markdown in the conversation draws much more of what agents write: headings of three sizes, boxes for task lists, bullets that wrap under their text, GitHub's alerts, `<details>`, `<kbd>` and `<br>`, footnotes, formulas (written with Unicode signs, the ones on their own lines on a blackboard), emoji by name, images as a link to open, and inline code and links on boxes with round corners. Code blocks inside code blocks, `~~~`, `+` lists, tables without outer pipes and lists or code inside quotes no longer show as raw text.
- A stopped turn, a failed turn and a lost conversation are cuts across the conversation, like a compaction: Continue and Try again are inside the capsule and turn into a spinner while a light runs out along the lines, a failed turn's error opens from an arrow in the capsule, in a code block with its Copy, and every cut that happens while you watch comes in the way a change of agent does.
- The host's notices (Carrier's tools unavailable, a worktree started from an older copy, a project not added, project actions that did not run) are orange cards with the whole text instead of a line cut at two.
- The theme gallery (Settings > Appearance and Terminal) reaches the edges of its card, so themes are cut there instead of short of it, and its arrows are larger glass circles.
- Hiding the sidebar no longer slides it out of the window: it stays in place, fades, shrinks and blurs while the content grows over it, and comes back the same way (Reduce Motion: at once).
- Settings' back and forward are the same glass capsule as the main window's: a round fill under the pointer that stays inside it, and the line between the two fades while the pointer is over either.

### Fixed

- A link whose words look like an address opens its own address, not the words'.
- Usage no longer counts twice what a forked Codex thread copies from the one it was forked from.
- A session's row draws the mark of the account it works on (its icon and color), not the one of its tool's default account.
- After a change of agent, what is above keeps the agent it happened with: a failed turn no longer says the new one could not continue, and earlier answers no longer wear its mark.
- Settings > Terminal no longer freezes with Glass on: opening a screen with a preview (Style and theme, where the theme is chosen, and the others) grew the preview without end until the app had to be killed.

## [0.28.0] - 2026-12-08

The main window has its own layout: cards on one background, a header and sidebar drawn by the app, glass or flat for the whole UI and a background picture with twelve presets of our own, all chosen in Settings > Appearance. A session's header has a Subagents and a Processes button, each with its own list of what runs and what ended, and you can message the agent while a subagent runs in the background.

### Added

- Settings > Appearance > Background has twelve backgrounds of our own to try before picking a picture: Presets, a grid of thumbnails of the six for the appearance in use, dark (Dusk, Midnight, Lagoon, Moss, Ember, Graphite) or light (Mist, Lavender, Mint, Sand, Rose, Dawn), after a "No background" box, the chosen one with the accent's ring. A preset is copied like a picture you choose, so Blur, Veil and Saturation work on it; choosing a picture of your own unmarks it, and Remove is only for a picture of your own.

### Changed

- A background preset follows the window's light or dark: when the scheme changes (you pick another Color scheme, or the Mac switches while it is System), a dark preset becomes its light counterpart and the other way round (Dusk and Rose, Midnight and Lavender, Lagoon and Mist, Moss and Mint, Ember and Dawn, Graphite and Sand), so the grid always shows the one in use; a picture of your own and "No background" stay as they are, and so do Blur, Veil and Saturation.
- The Subagents and Processes buttons of the header have no background tint while something runs (only their icon turns to the accent), and the capsule grows in when the first subagent or process shows up, and each button when it does, instead of appearing at once (Reduce Motion only fades).
- The header's Subagents and Processes buttons each open their own list under themselves and say how many are running now and, beside it, how many finished (the button lights up while something runs and goes grey when nothing does): a list shows Running first, with Stop and Stop all, and Finished (or Ended, for processes that stopped or failed, with how long ago) below, with Clear to dismiss them; each view lists only what it launched, so a subagent's view shows its own subagents and processes and not the main agent's.
- You can message the agent while a subagent runs in the background: a message is queued only while the agent itself is answering, and the box says Send, not Stop, while only subagents work.
- The cyan "Waiting on" bar over the message box is gone: the header's Subagents button says it, with its list and its Stop.
- The logo in the sidebar's top row is centred in the sidebar's width instead of sitting against the window's buttons; in a sidebar too narrow for that it keeps clear of them.
- A subagent view's header is one glass capsule: its state (Running with its timer, Finished, Failed, Stopped), the Subagents and Processes counts and, while it runs, Stop, with a hairline between each and the arc turning round all of it, in place of a grey state pill and a separate Stop button. Its Brief is the first card of the flow and scrolls with it instead of being pinned under the header.
- The Search of the headers opens in place: the button grows into the field with an animation instead of being swapped for it, and Search and Filter (Sessions, Archive) have the header's 8 pt between them instead of touching.
- Terminals are always a card, and only the terminal: each pane of the session and epic drawer and of the Terminal page is a rounded card (12 pt, with Cards on or off) set 8 pt from the window's edge and from the tab strip, with no line between split panes (each pane is its own card with the 8 pt gap between them, which still resizes them) and none above the drawer (its handle is the invisible gap above it). The tab strip, the drawer and the Terminal page are not cards: they rest on the window. The card follows Glass: off, the theme's solid background under a hairline; on, the system's glass with the terminal's own color at its opacity over it. The Settings terminal previews wear the same card. With Glass on the terminal sits 2 pt in from the card's edge, so the glass's rim of light shows on all four sides instead of being hidden by the terminal's own tone, and on the Terminal page the card starts 8 pt lower, so the header's buttons have as much room under them as over them.
- The header's back and forward (and a subagent view's Back) are one glass capsule, like the Subagents and Processes one, with a round fill under the pointer on each button; the sidebar's button and the inspector's are plain icon buttons.
- The main window's header is drawn by the app instead of the system's toolbar: it is 52 pt tall and starts at the same place, with 8 pt around its items, and the content below it (a page that scrolls runs under it and is blurred there, by the system's scroll edge effect, only while content is under the header), whether Cards and Glass are on or off and with the sidebar shown or hidden, so the band's color, the spacing around the cards and the header's items no longer change with them, and a window resize no longer redraws it. The window's three buttons are in line with the header's first item, the sidebar's button sits right after them in the same place with the sidebar shown or hidden (it no longer moves, and the window's buttons no longer seem to multiply while the sidebar slides), and dragging the header or double-clicking it does what the Mac's setting for a title bar says. Settings keeps its own native toolbar, as it was.
- The thin line between buttons that sit side by side (back and forward, Subagents and Processes) fades out while the pointer is over either button, so the hover fill no longer runs into it.
- The Subagents and Processes buttons of a session's header are one glass capsule with a hairline between them, each still its own button with its own list; the arc of a running launch turns around the whole capsule.
- Glass or Flat in Settings > Appearance now turns the whole app flat, not only the conversation: with Flat the toolbar's pills, the update pill, the Subagents and Processes buttons, the message box's drop veil, the command palette, the terminal drawer and the other glass or blurred surfaces become a quiet solid fill with a fine edge.
- The main window's sidebar is no longer the system's: the sidebar and the page are two columns of the app's own, with a draggable divider (the gap between them, with nothing drawn in it; VoiceOver can adjust it) and the sidebar the full height of the window, its top row holding the window's buttons, the sidebar's button and the logo. The sidebar has no surface of its own, so it is the same color as the rest of the window, with no seam at its edge, and showing and hiding it is one smooth slide of the sidebar and the page. Its width is kept between launches as before and gives way to the page in a narrow window. Settings keeps its own sidebar. The line above Settings and Usage at the sidebar's foot is gone.
- Translucent windows now makes the whole main window see-through, not only the sidebar: the sidebar, the header and the gaps between the cards show the desktop blurred, in one color with the theme's, and the cards sit on top as calm as with it off. A background picture takes precedence over it, and Reduce Transparency makes the window solid.
- The window has one background and the panels are cards on it: the sidebar rests directly on the window, and the page and an epic's inspector are rounded cards (the system's glass with Glass on, a thin lift of the window's color with Flat), with an optional border, set apart from the sidebar and from each other by a fixed gap. Settings > Appearance has a Layout group (a live miniature of the window, Cards and Border; the corner of a card is a fixed 12 pt, the window's own corner), a Glass group with Surfaces (Glass or Flat now applies to the whole app and no longer lives in Settings > Chat; the Surfaces row of Chat is gone, and the choice made there is reset to Glass) and a Background group: choose a picture for the window, with Blur, Veil and Saturation. The veil and the blur never go below what keeps the text readable over that picture (the row says the minimum), and the picture is not drawn while Reduce Transparency is on in the system. With Cards off, the content rests directly on the window with the same spacing.

### Fixed

- With Cards off the header keeps the window's own color in every state (also after hiding and showing the sidebar, and when the window loses focus), and the content's corners follow the window's.

## [0.27.1] - 2026-12-06

A round of polish on the buttons of headers, Settings and terminal tabs, and a fix for the Subagents list closing as it opened.

### Changed

- The buttons of a session's header (Subagents, Processes and the terminal) have room between them instead of touching.
- The filter of Settings > Providers is a glass capsule like the search of the sidebar, resting on the panel instead of inside a card.
- The close button of a terminal tab is the system's `xmark.circle.fill`, larger, instead of a small cross.
- Settings > Dictation: the radio of the speech models has more weight and contrast, and the Download button no longer repeats the size, which has its own column.
- The two buttons of Settings > Watching (Check now and Watch a project…) have room between them instead of touching.

### Fixed

- The Subagents list of a session's header stays open when its button is clicked; it closed again a moment after opening.

## [0.27.0] - 2026-12-05

A command palette (`⌘P`) to go anywhere and run actions from the keyboard, and Settings that works the same with the engine stopped; plus a round of polish on sliders, buttons, toolbars and themes.

### Added

- `⌘P` (View > Command Palette, a shortcut you can move in Settings > Keybindings) opens a box over the window to go to places and run actions from the keyboard.
  Type to narrow the list, Return runs the row; with nothing typed it shows what you used last and a few suggested actions.
  It goes to a view, a Settings page, a project's page, or any open session or terminal by name, and runs the actions of the open session or terminal, the Carrier controls and the app's actions.
  New terminal (asking the group only when groups exist) and New session (choosing the project) are in it too: type the first message and Return starts the session, or the box says why it cannot start; `⌘↵` on a project goes straight to that step.
  `→` on Sessions or Terminal lists them inside the same box, grouped as the sidebar does, and `←` or esc steps back.
- Settings works the same with the engine stopped as with it running: Watching, Behavior, Roles (extra reviewers included) and Skills save from the app, and the Skills group keeps its picker, its dots and "Write a skill", so a new machine can be configured before the first `carrier start`. The chat host now owns `engine.json` and writes it, and asks a running engine to reload afterwards.
- Opening Settings runs the doctor once and marks the Health row of the sidebar when a check fails, without a dialog and without blocking a page.
- Settings shows the restart notice when the chat host left running is older than the app, and a request that host does not know is refused with the words that say to restart it.
- What needs a running engine in Settings (a change applying to the epics that start from now on, the running epics) says that the engine is off, in the same place as the control.

### Changed

- The number fields with − and + (History size in Terminal's command line, and the others) grow with what is typed, so a long number such as 10000 fits on one line, level with the two buttons.
- Every slider in Settings shows its value at the right (no longer in the line under its title) and marks its track: a mark per value when it moves by steps with from 2 to 20 values (text size, icon weight, code size, message text size, the small sizes of the terminal), and three (first, middle, last) for the sliders with more values or that move smoothly.
- The folded group of extra rows in Settings › Terminal is called "Advanced" ("Avanzado") instead of "Fine tuning".
- Settings › Watching's two toolbar buttons (Check now, Watch a project…) are separate glass pills instead of one group.
- The composer's model menu has smaller sliders and switch (an 18 pt thumb on an 8 pt track, a 30 × 18 switch): the fill is a gradient (green, orange, red for Access) with soft stripes running inside it, quicker while you drag and still with Reduce motion.
- Terminal's screens no longer end with a "Restore section" footer: the ⋯ menu of the window has the Reset of the screen and the Reset of the whole page, each named for what it resets ("Reset “Colors” to defaults…"), and says the same in the question it asks before it does.
- A setting that differs from its default shows its restore button as a round icon, and only while the pointer is over its row.
- Settings > Projects has its Add project button in the window's toolbar, at the right and as a glass pill, which leaves the search field and the Group choice the whole row.
- The choices of a few words in Settings and elsewhere (Large / Small, Snappy / Natural / Off, a download's source) mark the chosen one with a single piece of glass that swells under the pointer, follows it while pressed and settles on the nearest choice, in place of the tinted capsule.
- The buttons of Settings' pages are all the same: one height, no border, words without an icon, and red words when what they do removes or deletes something.
- The colored icons before the pages' names in Settings' sidebar are drawn like the system's: brighter colors lit from above with a soft gradient and a fine edge.
- The Pin, Snooze and Archive buttons that appear on a session's row in the sidebar are a little larger, with larger icons, so they are easier to see and to hit.
- The Subagents, Processes and Terminal buttons of a session's toolbar are as tall as the sidebar's and the back and forward buttons, with a larger icon, so they no longer get lost beside them.
- A session's toolbar no longer shows the branch or "In the folder" at the right (the subtitle already names the worktree's folder); its menu to reveal the folder in Finder and copy its path or branch name goes with it.
- The back and forward buttons of the main window and of Settings are one capsule with a thin line between them.
- The themes of Settings › Appearance and Terminal are drawn as a tile of the theme in the version the window shows (light or dark): "Aa" with a selected letter, a prompt with the terminal's cursor in the accent, the accent as a hexagon and, under them, the terminal's sixteen colours as a honeycomb of two rows, instead of a small light and a small dark window.
- The message box stays under the conversation's text when the Mac shows scroll bars all the time (a mouse, or Show scroll bars: Always): the scroll bar narrows the conversation and the box now leaves the same room.
- The chat host starts when `engine.json` is missing, is not JSON or does not pass its schema, and reports it as a problem; the engine still refuses to start on it.

### Removed

- The plain text field of a skill, the Skills group without its picker and the read-only extra reviewers of Settings are gone: the app no longer falls back to them when the engine does not answer.
- The engine's control socket no longer answers the requests that moved to the chat host (`setWatchedRepos`, `editBehavior`, the role and extra-reviewer edits, `editSkills`, `listSkills`, `createSkill`), and `carrier config` sends them to the chat host or writes them in-process.

## [0.26.0] - 2026-12-03

Carrier's own terminal replaces Ghostty in the app, with blocks, a native command line and a Settings › Terminal you can tune to the pixel; skills are picked from what the harness finds, and you can create your own from the app.

### Added

- The terminal of the app is now Carrier's own, in two styles chosen in Settings › Terminal › Style and theme › Style: `Carrier`, where each command you type is a block and you type in a native command line at the bottom with context chips and history, and `Classic`, the shell's own prompt in a plain grid; blocks and the command line work in zsh, bash and fish, and a pane that runs a command (Continue in Terminal, `pnpm dev`) stays classic.
- Settings › Terminal has a Shell row to run a program other than your login shell in new terminals.
- Settings › Terminal has Blocks (spacing, dividers, status bars, hover, tinted failures, the duration and the pinned command) and Command line (the context chips and their order, history size, autosuggestions and Tab completion).
- Settings › Terminal has a Fallback fonts list, a cursor blink interval and Bell and safety settings (the bell's sound or flash, confirming an unsafe paste, a program writing to the clipboard, Secure Keyboard Entry).
- Hovering a command's block in the `Carrier` style shows a bar with Copy Output, Run Again and More, the pinned command has a button that folds it, and a right click on a block opens a menu with Copy Command, Copy Output, Select Output and Run Again.
- A Stop button sits in the command line while a command runs and sends it Ctrl+C.
- Settings › Terminal turns the block bar, each of the four block actions and the Stop button on or off.
- `⌘+` (also `⌘=`), `⌘-` and `⌘0` in the Terminal menu make the text of the terminal pane that has the keyboard bigger, smaller or back to Settings › Terminal › Text › Font › Size, for that pane only and until it closes.
- Settings › Terminal can change every colour of the theme in use (foreground, background, cursor, cursor text, bold text, selection, selected text, the two search matches and the 16 ANSI colours), and has the terminal's opacity, a Bold as bright switch, a line height, a scroll speed, the word separators of a double click and a switch to keep the mouse from programs that ask for it.
- Settings › Terminal has a Start folder for new terminals, extra and removed environment variables for their shell (a name Carrier manages itself is refused) and a Shell integration switch, where off gives a classic terminal with no blocks or command line.
- About sixty values of how the terminal looks are sliders in Settings › Terminal (spacing, opacities, thicknesses, the header and pinned command, the hover, the search highlight, the bell flash, the chips, the history and completion list, the find bar and the command line's height), and the limits of the history and completion lists are settings.
- Thicken font in Settings › Terminal › Text › Font now thickens the text of the terminal; it did nothing before.
- On the Sessions home a session with background processes shows the still mark the sidebar has, naming them ("pnpm dev, tsc +2 more"), and VoiceOver reads how many; the row's hover has Snooze (and Bring back for a snoozed row) beside Pin and Archive.
- Up and Down in the message box walk back through the messages you sent in the session, as a terminal does: Up brings the one before and Down the next, past the newest Down (or Escape) puts back what you were writing, and with some text typed Up finds only the messages that begin with it, capitals ignored. A message comes back with its pasted texts and files, and a column of ticks at the left of the box shows how far back you are, with a word that fades out. The new session page walks the last 50 first messages you sent from it.
- The Skills group of Settings, Roles asks the harness which skills a role's account can run (Claude Code and Codex answer; Antigravity is read from its folders and the list says it is approximate) and lets you pick from them: skills are grouped by where they come from, each with its description, the ones that are off are greyed, and you can filter as you type or still use a name that is not on the list. The foot of the picker says whose list it is, how many skills it holds and when it was read, with a Refresh button.
- Each stage of a role has an info button that opens a screen of its own on what Carrier gives the agent in that stage and what it expects back, and from it three steps create a skill of your own, from a template (which keeps what the engine needs and leaves a [bracketed] placeholder for what is yours) or from nothing: Carrier writes it once in `~/.agents/skills`, links it into every Claude Code account it knows and into Antigravity's folder when a role uses it, and chooses it for the stage when the account's list shows it. `carrier config` can create one too.

### Changed

- The Skills group shows a dot beside each skill (found, cannot tell or checking) instead of a sentence under it, a sentence above the group only when a name you typed is missing from a list that is not approximate, and a one-line footer.
- A skill that lives only inside one repo is no longer found, and an epic that names one now stops with `skill_missing`: skills are global, so Carrier asks the harness for those of the account and never looks in a repo's folders. The stop now names the skill, its role and the harness.
- The icon picker (Terminal list and project page) draws its colours and the cells of the marks in brighter hues, and its menu line says Change Icon & Color… (Change Icon… for a terminal in a group, which has no colour of its own).
- The window's section shortcuts follow the sidebar: ⌘1 Home, ⌘2 Sessions, ⌘3 Terminal (it had none), ⌘4 Carrier and ⌘5 Archive; they were ⌘3 Carrier and ⌘4 Archive. The View menu and the row tooltips say the new keys.
- The context menus and the ⋯ and + buttons of the Terminal list, the tabs and the split header are drawn like the Sessions' menu, with grey icons and not the accent's blue.
- Switching provider in an open session shows it at once: your message appears in the conversation when you press Enter, and the divider between the two providers shows a spinner in place of its arrow until the switch is done, then turns into the arrow.
- On the Sessions home a session whose turn runs says "Working" in violet, as its icon does, with the subagent it waits for beside it in cyan, instead of a cyan "Waiting on ..." line next to a violet icon; the line under the title takes up to two lines of what the agent last wrote.
- Settings › Terminal shows a restore icon next to any setting that differs from its default, and every screen ends with a "Restore section" footer, a line about what it does and its button; the page draws no hover effects or tooltips; Opacity no longer has a "Follow windows" button, since its icon takes it back.
- Settings › Terminal opens on a home of nine cards in three families (Appearance, Blocks and command line, Behavior), one full-width row each so its description reads whole, each opening a screen with the rows it had; Blocks and Command line say so, with a button that turns it on, while the style is Classic or Shell integration is off, and Sidebar list moved to Settings › Sidebar, where it keeps only the list size.
- Settings › Terminal › Style and theme has four subsections (Theme with Group color, Style, Window and margins, Legibility), with a preview in a terminal pane's own container after Style that redraws as you change a setting and, like a pane, is the theme's colour over glass at the Opacity you set; every preview is as wide as the screen's cards.
- Settings › Terminal › Colors has five subsections (Text and background, Cursor, Selection, Search, ANSI palette) with a preview at the bottom that shows the colours and redraws as you change one; the sixteen ANSI colours are one 8 by 2 grid with one ↺, a marker on each changed swatch and a popover to change or restore a single colour, a colour row shows no words about the theme and has a ↺ once picked, and the two search tuning sliders are behind "Fine tuning", which a search for them opens.
- Settings › Terminal › Text has three subsections (Font, Line height and styles, Fallback fonts) and Cursor two (Shape, Blinking), each with a preview that redraws as you change a setting (Text's between Font and Line height and styles, Cursor's at the bottom); the faint text and the thickness of lines and of the cursor are behind "Fine tuning", and the cursor preview shows the unfocused outline while you change that setting.
- Settings › Terminal › Blocks has seven subsections (Spacing and dividers, Block header, Status bars, Failed block, Pointer over a block, Pinned and folded command, Bar and actions) with a preview of four blocks at the bottom that redraws as you change a setting; the finer rows are behind "Fine tuning", and the preview shows the hover and the bar while you change a hover setting, the bar or an action.
- Settings › Terminal › Command line has six subsections (Content, Size, Chips, Suggestions and busy line, History and completion lists, Find bar (⌘F)) with a preview at the bottom that redraws as you change a setting and shows what the setting you last changed edits (the line, the history or completion list, a running command, an empty list, or the find bar); the finer rows are behind "Fine tuning", the find bar's subsection has the material and a "Colors of matches" row that opens Colors; while the style is Classic or Shell integration is off, the find bar's subsection stays under the notice with a Search-only preview, and the search still finds its rows.
- Settings › Terminal › Input and panes (Keyboard and mouse, Memory, Panes), Alerts and safety (Bell, Safety) and Shell and new terminals (Shell, When a terminal opens, On closing) are screens of titled subsections with no preview, Shell integration is a row of Shell, and the bell's least interval is behind a "Fine tuning" that a search for it opens.
- Settings › Terminal keeps every setting, default and range it had: reorganising it by type only moves and presents them, and a setting you changed before is still changed.

### Fixed

- The check before a stage no longer guesses where Claude Code finds a skill: it used to count `~/.agents/skills` and the plugins that are off, which Claude Code does not read, and to miss the skills synced from claude.ai or bundled that are in no folder.
- The session hover card stays open while the pointer is on it: it used to close as soon as the pointer left the row, and every move over it logged an "unrecognized selector" error.
- Choosing another provider in the panel of an open session lists that provider's models, reasoning and access at once, with what you choose there applied when the session switches. The list used to stay empty until a message was sent, and for good if the switch failed.
- A project whose `origin` is an ssh alias of GitHub (`git@github.com-work:owner/repo.git`) is now recognised as that repository on the Projects page, so its "Let Carrier watch this project" switch is no longer disabled with "No GitHub origin". Carrier asks `ssh -G` once for each host, in the background, as the chat already did.
- Watching a repository whose project is cloned through an ssh alias now works: the engine finds that project as the clone, `carrier init` offers it as the repository to watch, and cloning a repository into a folder already cloned through the alias fetches it instead of refusing it.
- Add, Locate… and choosing a folder in a new session wait up to six seconds for `ssh` to say where an alias goes, so a second clone through another alias of a repository that is already a project is that project and not a second one. A host `ssh` cannot say is asked again after a minute; a change in your ssh config is read when the app or the engine restarts.

### Removed

- The Ghostty-based terminal, and the setting "Pin zsh prompt to bottom": the native command line of the `Carrier` style stays at the bottom, and a value stored for the old setting is ignored.


## [0.25.0] - 2026-12-01

One project per repository on one clone shared with the engine, and a simpler Terminal list: its rows show what runs in each terminal by its icon, with groups tinted in their own colour.

### Added

- A repository is one project on one clone, matched by its origin: pasting an address (`https`, `ssh` or `owner/name`, in any case) of a repository that already is a project answers "Already a project" with its folder and clones nothing, and every folder you use in Carrier, in Settings or in a new session, becomes a project.
- The sheet that chooses where to work lists Projects and Your repositories one line each, with a small eye for what Carrier watches and an orange chip only for a folder that is gone or work not pushed; a pasted address or path answers with a result card that shows where the clone will be saved, with one accent button and Change… for that clone only.
- The project's page lists every worktree of its clone, each with its kind and size; the worktrees an epic and its reviewer use say that the engine removes them when the epic ends.

### Changed

- The engine takes the clone of a watched repository from its project, never from `engine/repos`, and cuts each epic's own worktree from that clone, `engine/worktrees/epic-<n>/<repo>`, and removes it when the epic ends; your project's folder is only fetched, so its branch, index and files are never touched (an epic whose branch is checked out there stops and says so).
- Watching a repository needs a project: `carrier start`, a reload and `carrier config` refuse a repository in `repos` that no project has as its origin, the doctor reports it, and the Repos page offers only projects, with Add project… to make one; its Status card shows and reveals the project's folder as the clone.
- New clones and new projects go to `~/.carrier/projects` by default; `projectsFolder` in `chat.json` still wins.
- A fetch or a worktree prune of a project's clone that meets a `.lock` held by another git process (the chat, the engine or you) is tried once more after a second, and says why in words when it fails again; a folder inside a repository, with no repository of its own, no longer takes that repository's origin.
- The sheet that chooses where to work shows a repository's destination line (`Change…`, the watch switch) when the pointer is over its row, reads the chip and the size aloud with the row, and shows a small spinner while your repositories load and while GitHub is checked for a pasted one.
- The Terminal list is simpler: a row says its name and its folder, and what runs in it is its icon. The status line, the dot and the green lap on the icon, the git branch and changes, the port pill, the ssh host pill and the pin mark are gone, and so are the pills of a group; the hover card on a row lists the folder, the program, the last command, the host and the panes.
- The icon of a terminal is what runs in it: Claude, Codex, Antigravity and Ollama show their own mark, Node, Python, Swift, Go, Rust, Docker and the databases the icon of their language, and package managers, other command-line agents, make, git, editors, ssh and logs a symbol.
- A group of terminals is as tall as a terminal's row, tinted in its colour with a name and tile in a step of it that reads over the tint in every theme, and its chevron is in its icon while the pointer is on it, as a terminal's with splits is. Settings › Terminal › Group color tints the header only or the whole group.
- The chosen terminal of a group is filled with a darker tone of the group's colour instead of the app's colour, whether it is shown in the group or under Pinned, its folder line stays readable on it, and the group's colour ends where its last row does. A group's box is cut to its rounded corners, and with the group open its header rounds only the top ones.
- A group folded and unfolded from the keyboard on the Terminal home: the arrow keys reach its header, Return and Space fold it.
- The icon of a terminal is read from the program as it was started, so Claude installed by its own installer, the system's Python, npm and the other tools that run under Node show their own icon, and a terminal that has not been opened yet keeps the icon of its launch command.
- Hovering a terminal or a group shows Pin or Unpin and a ⋯ that opens its menu, and a group also shows a `+` that adds a terminal to it.
- The card that opens on a terminal's row starts with the icon of what runs in it, cuts a long title in the middle and lists the panes with their icons.
- The icon picker of a terminal, a group and a project is brighter, its cells take the chosen colour and it offers 24 marks instead of 8.
- Folding and unfolding a group, and the terminals, tabs and splits that come and go in the Terminal list and on the Terminal home, move in one animation: the rows close over their own height and what is under them follows, with no gap, no overlap and no seams in the group's colour.

### Removed

- The "Needs you" of a Claude Code waiting at a prompt, the Mark as Unread item, and the git and listening-port readings of the Terminal list.

## [0.24.0] - 2026-12-01

A new Terminal sidebar: two row sizes, rows that say what each terminal is doing, groups, pins, icons and templates, and a row for every tab and split.

### Added

- The Terminal list in the sidebar and on the Terminal home has two sizes, Large and Small, chosen in Settings › Terminal, and each row says what the terminal is doing: Needs you (for a Claude Code waiting at a prompt, or a bell on a pane you are not looking at), the exit code of a failed command, Done when a command ends while you are elsewhere, Running with how long, the git branch with its changes and commits to push, a `:3000` pill for a port it serves and a purple host pill for a shell on another machine.
- Terminals can be put in named, coloured groups that fold, pinned to a Pinned section, renamed in place, given an icon or an uploaded image, dragged to organise, duplicated, and kept as templates that start a group of terminals again in one step.
- A terminal with several tabs shows each tab, and each split, as a row of its own, and hovering a row shows its full path, process, status, git state, last command, ports and host.

### Fixed

- The "pin prompt to bottom" option of the terminal no longer stops the shell from reporting when a command ends.

## [0.23.0] - 2026-11-30

Name the skill of each stage of each role from `carrier init` and from Settings, a Roles screen that shows the skill each stage really runs, a Permissions page in Settings, and Parallel reviewers as a group of their own.

### Added

- You can name the skill of each stage of each role (the author's `ship` and `fix`, the reviewer's and the extra reviewers' and the lead's `review` and `publish`) without opening `engine.json`: `carrier init` asks one question about skills and has `--author-ship-skill`, `--reviewer-review-skill` and the other skill flags, and the Author, Reviewer, Extra reviewer and Lead screens of Settings edit them, all through a new `editSkills` request of the engine that `carrier config` also runs.
- The Roles screen shows the skill each stage really runs and where it comes from, and says whether the role's account finds a skill you named installed (found, not found or cannot tell, for the global install); `carrier doctor --json` now carries the `role` and `skill` of each skill check.
- [Writing a skill](docs/writing-a-skill.md) says what a skill of each stage has to leave for the engine.

### Changed

- Settings has a Permissions page, between Health and About, with the microphone, Accessibility and notifications: what macOS says about each, Open System Settings, Reset for Accessibility and Allow for notifications. Its sidebar badge counts what is in the way of something you turned on. Dictation and Notifications no longer repeat the permission: they show a row that opens Permissions while one is in the way, and Send a test moved to Delivery.
- Settings › Roles: Add a reviewer is a group of its own, Parallel reviewers, under How an epic runs, with a bar for each of the four reviewers that can run, instead of the last row of the epic's card.
- Settings › Roles: the screen of a new reviewer shows every group (Who, Persona, Skills and When it runs out of tokens), and the reviewer is saved with Add in the toolbar, with what you filled in, instead of by itself as soon as it had a model.
- Settings › Appearance puts Color scheme, Accent color, Tint and Translucent windows in the Theme group, under the themes, and splits the rest of Look into Interface, Icons and Accessibility. No option was removed or changed.

### Fixed

- Dictation › Statistics: the day labels under the Words per day chart are centered under their bars instead of sitting to the left of them.


## [0.22.0] - 2026-11-29

Snooze for sessions, Restore in the Archive, a terminal panel that resumes an epic and folds the closed ones, a Processes button in the window header, and a Subagents list that says what each subagent did.

### Added

- The terminal panel (`carrier watch` and the foreground one) resumes a stopped epic with `r`: it asks once more (a second `r` confirms) and starts it again from ship on the same agents, as the Resume button of the Mac app does.
- The merged and cancelled epics are one `CLOSED` section in the terminal panel, folded until you open it with `enter`, `→` or `f`, and `d` on one of them hides it for good, also in the Mac app, through a new `dismissEpic` request of the control socket.
- A running agent that has written nothing for 5 minutes is marked `▲` in yellow on its card in the terminal panel, and in red after 15.
- Snooze: the clock button on a session's row, and Snooze in its menu, put the session off until this evening, in 1 hour, in 3 hours, tomorrow at 9:00, next Monday at 9:00 or a day and an hour you pick.
  The session leaves the list, waits in a new Snoozed section at the foot of the sidebar and comes back by itself at its time, or at once with Bring back.
  A session that is working or waiting for you cannot be snoozed, and one that starts to work or to wait while it is snoozed comes back.
  Snoozes are kept on this Mac.
- A session in the Archive has Restore when the pointer is on its row, which puts it back in the list.

### Changed

- The terminal panel fits the height of the terminal and scrolls to keep the selected epic in view; a running epic takes two lines until you select it, a line under the header counts the running, queued, stopped and ready epics, and a status bar under a rule says what a key did.
- In the terminal panel `c` checks GitHub now (it was `r`), and the rounds of an epic are drawn as `● ● ○ ○ ○`.
- The terminal panel paints nothing when `NO_COLOR` is set to a non-empty value, and is drawn again at once when the terminal changes size.
- A session's background processes are a button in the window header, beside Subagents, with a list of them under it (name, how long it has run, Stop and Stop all), instead of a card over the message box.
- The header's terminal button is a square with a prompt, so it is not taken for the Processes button.
- The sidebar's foot is two icon buttons, Settings at the left and Usage at the right, instead of two rows with words; their names show as tooltips.
- The Archive is only in the sidebar while something is archived, and pressing its row opens and folds its list: the chevron is gone.
- An archived session shrinks to its icon where it was and flies to the Archive, whose row takes the hit as it lands, and the rows under it close the gap once it has left.
- The Subagents button and the subagent chips show a robot instead of two people.
- In the Subagents list each row says what the subagent did as an icon and a count per kind of call (reads, searches, edits, shell commands) in place of "N steps", and only a subagent that is running, failed or stopped says a word after its title.
  Each launch has a line with its age and count in place of the time bar, which said little, and the list is 600 pt wide, up from 520, so the counts fit beside a title.

### Fixed

- Leaving a session no longer loses what you left in its box: the dropped files and pasted texts stay as chips and cards, and a message held while the agent was answering is still held when you come back.
- New session keeps what you wrote (the text, pasted texts and dropped files) until you send it, instead of starting blank every time it opens.
- The line under a session's title (the folder or the branch) no longer drifts over the title while the rows move, when a session is archived or changes group.

## [0.21.0] - 2026-11-27

Roles and Identities in Settings with extra reviewers you name, a Subagents button in the window header, eleven more themes, Send to sleep, and sessions that stop counting background processes as work.

### Added

- Settings shows every role that runs on an epic, globally and for each repo: Roles lists the Author, the Reviewer, each extra reviewer by the name you gave it and the Lead reviewer, on a rail that draws the reviewers as one step in parallel.
  You add, change and remove extra reviewers from Roles without editing `engine.json`: a new one has a name, a type, an identity, an account and a model and is saved whole once they are set, and Remove asks first.
  The Lead reviewer's screen shows its skills and its failover steps (the Reviewer's while it has none), and Behavior has Lead rounds beside Review rounds.
  A role's screen lists the other roles that work as the same account, and warns when the Lead reviewer works as the Author's account, since GitHub will not let it approve its own pull request.
  In Watching a repo's screen has More reviewers here: the roles of the app, an own list of reviewers or none.
- Identities is a page of its own in Settings: every bot and your `gh` login with the roles (the extra reviewers too) that sign as it and whether it can sign in each watched repo.
- The engine adds, changes and removes an extra reviewer and sets a repo's own list of them (`addExtraReviewer`, `removeExtraReviewer`, `setRepoExtraReviewers`, and `editRole`, `editPersona` and `editFailover` with `{ "extraReviewer": "<key>" }`), announced with the capability `extraReviewers`, so the app can edit them without touching the file by hand.
  `carrier config` accepts the same requests.
- `carrier init` takes extra reviewers by flags that name them: `--extra-reviewer "<name>=<harness>:<model>"`, repeatable, and `--extra-reviewer-profile`, `-provider`, `-effort`, `-type`, `-persona-name`, `-persona-prompt` and `-failover`, each as `"<name>=<value>"`.
- `carrier restart` takes `--extra-reviewer-option "<key>=<option>"`, repeatable, to choose the option of an extra reviewer by its key.
- Eleven more themes in Settings, Appearance: Solarized, Nord, Gruvbox, Dracula, Tokyo Night, Catppuccin, One Dark, Monokai, Rosé Pine, Everforest and Ayu, each with a light and a dark version that the colour scheme picks, twenty themes in all.
  The terminal can use any of them too, each with its own 16-colour palette built from the theme's published terminal colours and nudged only where the contrast test needs it.
  Monokai has no official light version, so its light one is Carrier's own, inspired by the original.
- Send to sleep, in the context menu of a session, closes its agent right away (freeing its memory) and leaves the session asleep: a message wakes it where it left off.
  It is offered while the agent is idle; one that works or waits ends with Stop.

### Changed

- Chat subagents live in a round Subagents button in the session header instead of rows inside the conversation or inside another subagent's view.
  While any subagent runs, a turning arc surrounds the button and its badge counts the subagents of the launches still running; when nothing runs, it counts every subagent of the session with a red dot if any failed.
  Tapping it opens a list grouped by launch under timeline bars, with nested subagents indented under their launcher, and choosing a row opens its view while keeping the button in the header to jump between subagents.
  Each subagent view now pins its brief in a collapsible Brief card at the top and shows what a completed or failed subagent returned in a Result block after its work.
  The conversation keeps one run line per launch, and the sidebar row keeps its cyan ring while a subagent runs.
- Settings' Agents page is called Roles, in its title, its search, its copy and its folders.
- The theme gallery shows three rows and scrolls sideways, with half a column cut at the right edge while there are more themes, an arrow at each side, and the arrow keys moving the choice, so it keeps the same height with twenty themes as with nine.
- The terminal chooses its theme in that same gallery instead of a pop-up, and its first cell, "Same as app", follows the app's theme until another one is picked.
- `carrier init` asks the AI accounts first, then the orchestrator's GitHub profile, then one closed block for each role (the Author, the Reviewer, each extra reviewer and the Lead reviewer), and the repos last.
  A role block asks its profile and account, shows the model and effort it would use and asks only whether to change them, asks one "customise the persona?" and then its failover, which is asked only with two or more accounts.
  After the Reviewer it offers up to three extra reviewers, each with a name and a type, written to `agents.extraReviewers`.
- Esc goes back one question in `init` and keeps the earlier answers, Ctrl+C leaves, and the recap's "Change an answer" is a menu that jumps to one block instead of asking everything again.
  Ctrl+C at "Start Carrier now?" counts as no and prints what to run.
- Every `init` question has a flag, built from the same table of roles (`--<role>`, `--<role>-profile`, `--<role>-provider`, `--<role>-effort`, `--<role>-persona-name`, `--<role>-persona-prompt`, repeatable `--<role>-failover`, plus `--orchestrator-profile`), and a mistake in a flag is reported naming it before the wizard looks at the machine or GitHub.
  `--yes` prints what it chose and now always needs `--repo`.
- `agents.extraReviewers` is a map from a key to a reviewer with a `name` and a `type`, at most three, in the order of the file, global or a repo's, and a file that still has a list is refused when it loads with a message that names the map.
  The key is derived from the name and is the identity of the reviewer everywhere: its stored executions, rounds, blockers, checkout folder, the epic's status, the doctor's checks and `carrier restart`.
  `reviewer-2` to `reviewer-4` do not exist any more, nothing migrates, and an epic saved with extra reviewers before the names cannot be resumed.
  A reviewer with no persona signs with its name, and the `resumeEpic` request takes `extraReviewers`, a map from a key to the option.
- A session is working only while the model acts or has agent work (a subagent, a workflow, a teammate or a remote agent) running.
  A dev server, a watcher or any other background process left running no longer keeps it as working: the session reads Done or idle, its stopwatch stops, and it can be archived.
  The row carries a small grey mark with the number of processes (also while the model works), the hover card names them, and VoiceOver says "N background processes".
  In the chat they are one grey card over the message box with their names, Stop all, and a chevron that opens a row for each with how long it has run and its own Stop.
  Archiving or deleting a session that has only processes asks first, saying which ones it stops, and stops them; a session with agent work is still refused.

### Fixed

- A session's branch in the sidebar and on the Sessions page reads as the branch name again, instead of `ModifiedContent<Text, ScaledFont…>`.
- A session no longer shows the pull request of an older branch that had the same name: one merged or closed before the session started is not its own.
- The week chart of the Dictation statistics puts each day's name centred under its bar and spells it out (Fri, Sat), instead of a single letter to the left of the bar that was the same for Saturday and Sunday.
- The four figures of Overview and of Records in the Dictation statistics sit on the panel's own background, no longer inside a second card.
- The Settings window no longer shrinks below its smallest size (it could be dragged down to about 400 px wide, where its pages broke): it stops at 950 px wide, and opens at 1000.
- `carrier init` no longer takes anything away: it adds the agent CLIs it finds to the accounts in `providers.json` instead of replacing them, an edit keeps the keys it does not ask (`limits`, `labels`, `skills`, `behavior`, per-repo overrides), an existing config that does not validate is reported with its first error before the file is touched, and `--config` is refused with a line that says `init` writes with `--out`.
- An epic whose slices build for more than 10 minutes no longer ends its `ship` with "no result file was written" and starts again from the top.
  Claude's headless mode stopped the subagents still running 10 minutes after the agent's last turn and exited; the engine now turns that limit off (a `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` you exported is kept), pins Antigravity's print mode to no time limit, and tells the author, whatever its harness, not to end its turn while its subagents or background tasks are running.

## [0.20.0] - 2026-11-25

The Mac app in Spanish and organized by area, `carrier config`, named engine and chat host processes, worktree chips that say where the work stands, and glass terminals.

### Added

- The engine and the chat host have their own process names, `carrier-engine` and `carrier-chat-host`, in `ps` and Activity Monitor instead of `node`, so they can be told from any other node process.
  `pgrep -fl carrier` still finds both; `ps` no longer shows their arguments, such as `--config`.
- `carrier config` changes a setting of the Carrier folder from a script or the Mac app: it reads one request as a line of JSON on standard input (`{"cmd":"editChatSettings","changes":{"idleCloseMinutes":30}}`), hands it to the chat host when one answers and otherwise writes `chat.json` itself with the same code, and prints the reply as one line of JSON.
  It exits 0 when it saved, 1 when it refused (the value is left as it was) and 2 when standard input is not a request.
  The Sessions page of Settings saves the two ages, "Start from" and "Sleep after" through it.
- The Mac app is in Spanish when macOS is in Spanish, and in English otherwise (it has no language setting of its own).
  Every text of the app, from the menus and the window titles to the Settings pages, the notifications and the refusals of the chat host and the engine, has English and Spanish words, and a refusal reaches the app as a text code with its parameters, so the app words it in the person's language.
  Dates, times and relative times follow the person's region.
  The app's code is now organized by area in three targets (`CarrierCore`, `CarrierUI` and `Carrier`), with its look, its words and its preferences generated from one neutral source (`pnpm design`), and a structure check in CI (`macos/scripts/check-structure.sh`).

### Changed

- A worktree on a project's page shows two chips instead of one: what is happening now (Session open or Uncommitted changes, only when it applies) and where its work stands (Merged · #N, In main, Not pushed, PR open · #N, PR closed · #N or Pushed), with the pull request number as a link.
  In main is read from git, so a worktree already in the remote default branch says it even with no pull request, and the page refreshes the pull request state when it opens, so a merged pull request of an archived session says Merged.
  Clean up is now "Finished worktrees" and takes every worktree with a session that is Merged or In main and has nothing open or uncommitted, and Remove is a trash icon.
- The terminals are drawn as glass: each pane is a rounded card with a margin and a gap between panes, and the tabs are a flat group as wide as they are, which scrolls and fades at the end that has more, with only the selected tab in glass and the add and hide buttons beside it, bigger.
  The line that resizes the split panes and the drawer is drawn only under the pointer.
  The terminal's surface is glass with every theme when Translucent windows is on (it was only with Carrier), and opaque when it is off or macOS reduces transparency.

### Fixed

- The time a session shows while it works counts the turn that runs now, not the ones before it: it used to carry on from an earlier turn when the session's row was not on screen as that turn ended, or when the agent was still waiting for something it had started in the background and a new message began a new turn.

## [0.19.0] - 2026-11-24

Several reviewers and a lead reviewer, the skill of each stage named in `engine.json`, `carrier recover` and `carrier restart --from`, automatic resume after a usage limit, a Watching page for the repos Carrier takes epics from, and the Mac app for Intel Macs.

### Added

- Settings > Carrier > Repos is now Watching: a list of rows, as Projects', of the repos Carrier takes epics from, each with the project's tile, the project's name and its last check, and what it has in flight (the ones GitHub refused first), Check now and Watch a project… in the toolbar (the old GitHub picker is gone). A row opens the repo's own screen, with its status, its project, whether Carrier can work in it, and Stop watching…; Open on GitHub and Check again are in the toolbar. Who works there is the rail of Agents, with a chip saying whether the repo has its own settings for each role, and a role opens its own screen, with its identity, model and persona saved as they change. When the engine refuses the saved settings and keeps the old ones, the page says so in words, with what is wrong and a button to Agents, instead of a cut line.
- A session's menu in the sidebar and on the home has Mark as unread (Mark as read), New session on its branch (the draft opens with a worktree cut from it), Project settings… and Delete… for any session that is not working, not only an archived one.
- `carrier doctor` shows, for each role of each repo, whether each skill the role invokes is present, absent or cannot be told for the account the role runs on, with a failure for a named skill that is absent and a warning for a default that is absent and for any it cannot tell.
  Claude Code, Codex and Antigravity (`agy`) are each read where they look for skills (see Troubleshooting); an answer is absent only when every place was read, and cannot tell when one could not be.
- `carrier recover <repo>#<issue>` continues a running epic whose agent is gone from its real state, and refuses with a reason when the epic is not running or an agent of it is really alive.
  It also refuses while Carrier is recovering its epics at start, or when there is nothing a recovery would move.
  Each use that continued the epic leaves a `recovered` event in the epic's history.
- `carrier restart <repo>#<issue> --from review|fix` resumes a stopped epic at that stage and keeps its round, pull request, worktree and blockers.
  It refuses when the pull request is not open or its head is not the one Carrier stored.
  `--from ship`, or no `--from`, behaves as before.
  Every restart leaves a `resumed` event in the epic's history.
- An epic that stopped on the review limit and is resumed from `review` or `fix` gets more rounds counted from the current one, by default as many as `maxReviews`.
  `--extra-rounds K` changes the number, and is refused when the epic did not stop on the review limit.
- `limits.autoResume` (off by default) wakes up an epic that stopped on `usage_limit` by itself.
  When the provider says when the exhausted window comes back, the epic keeps that time (`resumeAt`), shown in the panel and in `carrier status`.
  At the first poll after it, Carrier asks for the quota again and resumes the epic from the stage where it stopped, only if the window is below 100 %.
  It does nothing when the wait is longer than `limits.autoResumeMaxHours` (12 by default) or when no reset time is known, and it resumes an epic at most three times in a row.
- `limits.idleMinutes` (off by default) kills an agent process that writes nothing for that long and retries it with its session, as a technical failure.
- A new kind of stop, `engine_error`, for an unexpected error on one epic's path (`labels.reasons.engine_error` names its label).
  Only that epic stops, with the error as one redacted line, and the other epics go on; resuming it starts a new attempt.
- A review is tied to the commit its checkout was made at: the prompt tells the reviewer that commit, and a result that reports another head is invalid and retried.
  The checkout is clean before each round.
- When the pull request's head moves while a review runs, Carrier stores the new head and reviews it again without counting a round, at most twice in a row; a third move stops the epic in needs-human with `pr_invalid`.
  Each repeat is an event with the old and the new head, and the result of a review of a superseded head is kept but never read.
- `carrier restart <repo>#<issue> --from review` on an epic whose head moved adopts the new head and says so in its `resumed` event; `--from fix` still refuses.
- An epic that goes to ready for test with observations nobody answered says how many and why, in `carrier status` and its snapshot.
- An `api_error` is retried after 30 seconds, then 2 minutes, then 10 minutes.
  The due time is saved with the epic, so a retry that comes due while Carrier is down starts at the first poll after it starts, and the panel and `carrier status` show it.
- A repo that GitHub answers badly (a timeout, a 5xx or a network error) is skipped for that cycle and shown with its reason, and the other repos go on.
- `skills` in `engine.json`, globally, per repo and per role (`agents.author.skills`, `agents.reviewer.skills`), names the skill of each stage (`ship`, `review` with `publish`, `fix`).
  The defaults are Solve's (`ship`, `code-review` with `code-post`, `code-resolve`), a name is checked when the config loads, and the resolved skills are saved with an epic when it starts.
- The prompts of ship, review and fix invoke the skills an epic was saved with, spelled `/name` (`$name` for Codex).
  A review whose `publish` is `null` no longer tells the agent to publish with a second skill, and the sentences about Solve's `solve.md` and the design artifacts on the remote are said only with Solve's `ship`.
  With the defaults the prompts are unchanged.
- A new kind of stop, `skill_missing` (`labels.reasons.skill_missing` names its label): an epic stops in needs-human, with no agent run spent and no retry, when a skill you named is absent for the harness and account of the role that invokes it, checked before it starts, resumes or changes the option of a role.
  A skill that is Solve's default, or an answer of cannot tell, never stops an epic.
- Several reviewers and a lead: `agents.extraReviewers` (zero to three more reviewers) and `agents.leadReviewer` in `engine.json`, with `skills.lead` and `limits.maxLeadRounds` (3 by default).
  Every review round runs the reviewers in parallel, each in its own checkout, and is decided by their verdicts: one verdict is enough, a reviewer with no verdict does not stop the round, and no verdict at all stops the epic with the new kind `reviewers_failed`.
  Each reviewer keeps its own option, failover, retries and recovery, and an authentication stop covers the profile of every role.
  The reviewers' open blockers, contradictions between them and each one's own blockers are carried into the fix and review prompts.
- The lead reviewer runs once after the reviewers agree and completes the epic, which then goes to ready for test with the head it approved (`approvedSha`).
  When it asks for changes the author fixes only its blockers and the lead looks again, up to `limits.maxLeadRounds`, then the epic stops with the new kind `lead_limit`; a resume at `review` or `fix` starts that exchange over.
  Its failures (`needs_human`, retries, quota with a wake-up, `skill_missing`) are its own and name the lead.
- `carrier restart` takes `--reviewer-2`, `--reviewer-3`, `--reviewer-4` and `--lead` to choose the option of each of those roles, keeping the others, and the control socket advertises it with the capability `resumeReviewerOptions`.
- `carrier status`, `carrier watch`, the panel, the snapshot and the epic replies show a round of several reviewers (how many agreed, the reasons) and the lead, with an optional `reviewers` list and a `lead` stage, and a `round_decided` event.
- The Mac app also ships for Intel Macs on macOS 26: `brew install --cask ashulab/tap/carrier` installs the zip of the Mac's own architecture, and the Intel app updates itself from its own feed (`appcast-intel.xml`).
  It is an x86_64-only build (`CARRIER_ARCH=x86_64 macos/build-app.sh`), not a universal one, and the release builds both on the same runner.
  The app runs the Homebrew of its own architecture's folder (`/usr/local` on Intel).
  Dictation on Intel has not been tried on a real Intel Mac.

### Fixed

- The window's title bar no longer shows a flat grey band over the page's colour on Home and on the empty Sessions, Archive and Terminal pages: the empty state is now in a scroll view with nothing to scroll, as the pages that have content, and the system lets the page's colour through to the top of the window.
- Moving a role to the provider and model its first failover step names (for example from one account to the other one that was its fallback) no longer leaves a config the engine refuses: that step is dropped, since falling back to the account that ran out is no fallback.
- The switches and sliders of Settings take the accent the person picks, also after the window was opened; they kept the one it was opened with.
- A long command in an approval, or many options in a question, no longer push the message box out of a short window: they scroll inside the card, which takes at most a third of the window.
- A session started from the new session screen keeps the model, reasoning and permissions chosen for it, so it wakes with them after it sleeps instead of on its agent's defaults.
  A session made before this fix kept none of them and wakes on its agent's defaults until they are chosen again.

### Changed

- A `/clear` shows a cut in the conversation, under your own `/clear`: a glass capsule "Context cleared" with the tokens it freed and a line that says the messages above stay to read but the agent no longer sees them, in place of an empty line of statistics. The context shown in the message box is none after it.
- A `/compact`, and the agent's own auto-compact, show a cut in the conversation: a glass capsule "Context compacted" with the context before and after ("142.3k → 18.4k tokens") and how much it freed, and a line that the agent goes on from a summary while the messages above stay to read. A failed compaction is the same cut in red and says why. The context in the message box is what the summary left. Claude only: the chat host now reports the provider's compact boundary as a `compact` event.
- With flat surfaces (Settings > Chat > Surfaces), the fill of every surface of the chat (bubbles, code blocks, cards, notices, the message box) shows over the window's color: it was drawn behind it and never seen, so flat looked flat. The message box is also a notch darker than the window in the dark scheme.
- A dictation of the History is a row with one quiet line of data under its text (outcome, destination, words and length) in place of five chips, and its detail has no box and no longer repeats the text, the destination or the length.
- In Statistics, the Overview's cards sit with no container behind them, and the Records are four cards in a row (two by two when narrow) in place of a list of rows.
- On the Keep awake page, the "Keep awake" button of the Now row is a switch, like the other on/off settings, and the On, Off or Paused chip is gone: the switch and the sentence already say it.
- The filters with a few fixed values (the speech models, the dictation history and the visibility of the repositories) are segmented choices, and the chips that remain (the tags of the projects) take the same look: the person's accent, a fine edge.
- The segmented choices of Settings and Usage mark the chosen one with the person's accent, in pieces of the same width that slide from one choice to the next.
- "Regenerate title" shows the title waiting in the sidebar (it goes quiet and shimmers for at least two seconds, longer if the model takes longer) and then rolls the new title in; the sidebar title rolls whenever it changes.
- A change of agent shows in the conversation as a divider with the two agents (their mark, label and color as set in `providers.json`, and their models) in a glass capsule and what carried over under it, not as a plain line of text.
- Picking another agent in a session's panel no longer changes the session on the spot: it changes with the next message you send, with the handoff going out with it.
- A session that changed agent shows every provider it ran on in the sidebar, not only the current one.
- A card of the conversation (a run of tools, a table) covers the text next to it while it opens or folds, instead of showing it through the glass.
- The new session screen no longer has a ✕ beside the workspace; click the workspace to choose another.
- A role that runs as your own `gh` login (Settings > Agents) shows your GitHub picture, not a gray person.
- A worktree session names its folder in the header, under the title ("AshuLab/carrier · plagued-marine-hatchery"), and the toolbar pill is the branch alone.
  The card on the sidebar row says whose worktree it is, the branch it was cut from, and the folder by its name with the whole path under it.
- A worktree session shows the branch checked out in it now (in the toolbar, the sidebar and Copy branch name), not the `carrier/...` branch it was created with, which an agent may have moved off.
- A project's "New sessions here" has "Starts with", the same panel as Settings > Sessions: provider, model, reasoning and access, where it only had the provider.
  A project left on "Same as everywhere" follows Settings > Sessions.
- The labels Carrier writes default to `carrier:status:running`, `carrier:status:ready-for-test` and `carrier:status:needs-human`, because Carrier writes them and not Solve; `solve:epic` and `solve:epic:ready` stay as Solve writes them.
  An issue that already has `solve:epic:running`, `solve:epic:ready-for-test` or `solve:epic:needs-human` keeps it, since Carrier only removes the labels it names now and nothing cleans the old names.
  Set them in `labels` to keep the old ones.
  The app's epic header also hides labels that start with `carrier:`.
- The poll recovers a running epic that has no live agent and nothing scheduled, at most three times in a row, and each recovery is an event; the next failure stops the epic in `engine_error`.
  It also moves an epic whose last execution timed out and was parked.
- A resumed epic starts a new attempt: only the executions since its current start count for its retries and for the failover's memory, and its retries are back to the maximum.
- One failing item (a finished execution or a retry) no longer stops the poll for the other epics and repos.
- An epic whose issue answers 404 or 410 while its repo answers normally is cancelled with the reason that the issue no longer exists, so the engine starts and the rest of its repo goes on.
  A repo that does not answer normally, a 404 for the whole repo included, is shown as refused with its reason and tried again at the next check, and none of its epics is cancelled.
- A process is never waited on past its exit, and its whole process group is killed after the grace period and once more after the exit.
- A chat session's worktree folder is removed once its pull request is merged, or once the session is archived and untouched for 14 days.
  The whole folder goes, including every file git ignores: build output and dependencies, but also a local `.env` or config kept inside the worktree, which does not come back.
  Its branch stays, and the folder comes back when you resume the session, without its dependencies until something installs them.
  A folder is kept when it has uncommitted or untracked files, files git is told not to show, an initialised submodule, a detached HEAD, or a commit that only the worktree's own reflog holds.
  A project's `newWorktree` actions run again each time the folder comes back, so one that copies a file from the project (`cp "$CARRIER_PROJECT/.env" .`) puts it in again.
  Set `worktreeCleanup` in `chat.json` to change it, or `"afterPrMerged": false` and `"afterInactiveDays": "never"` to keep every folder.
- An agent run's raw output log is capped at 50 MB per stream; the newest part is kept, in `stdout.log` and the `.1` file beside it.
- The app download is smaller: the release binary ships without its debug symbols, which are kept as a dSYM on each GitHub Release.
  On one measured build the binary is 29 MB smaller on disk (68.3 MB to 39.1 MB) and the zip 4 MB smaller (26.2 MB to 22.0 MB, 16 %).
- Dictation's history, the speech models' disk use and the microphone's permission are read after the window is drawn, so opening the app no longer slows down as the dictation history grows (101 ms at 10,000 entries on a debug build).
  The History screen and the last transcripts in the menu fill in a moment after launch.
- Deleting a chat session now also removes what the app saved for it in its settings (the options, commands and agent it last showed), so those no longer grow with every deleted session.
  Archiving keeps them, since an archived session can be restored.
- A review never gets the blockers of an earlier round once a later review completed.
- One authentication signal of a profile is a technical failure of that execution, retried like any other, and the profile's other epics go on; a second signal of the same profile stops every epic of the profile as before.
  On `agy` the plain text `Authentication required` counts only on stderr, and the real message of the error is kept as the epic's stop reason.
- The Codex message `usage_not_included` is a usage limit, and an exit 0 with an error the tool printed and no valid result is a failure.
- Queued epics start in the order they entered, and a resumed one starts after those already waiting when slots are scarce.
- An epic cancelled before it started goes back to the queue when `ready` comes back; one cancelled with `pr_closed` or `issue_gone`, or one that already ran, stays cancelled.
- A rate limit in any read of the poll ends it, and Carrier waits what GitHub asked for instead of going on.
- `ready` is removed from the issue of an epic in every status except queued, so a failed write cannot restart a stopped epic by itself.
  Only the labels the issue has are removed, one listing per repo and cycle serves the poll, and no label is written for a repo that left the config.
  An issue with `ready` but without the epic label is no longer queued.
- Stop messages say what happened: the limit that ended a timeout, the kind and message of the last failure behind `retries_exhausted`, and that a provider answered with a server error and not that the epic ran out of usage.
- A cleanup that kept a worktree or a branch still marks the epic as cleaned, and what it kept shows in the events of the epic's last execution.
- `ship` and `fix` find their worktree, and the head `ship` reports comes from `gh pr view`.

## [0.18.0] - 2026-11-22

A Projects page, session titles written by a local model, settings for the chat's text and the dictation widget, and a chat that asks much less of the Mac in long conversations.

### Added

- `labels` in `engine.json` names the five labels Carrier reads and writes on an epic (`epic`, `ready`, `running`, `readyForTest`, `needsHuman`), the same in every repo and by default the `solve:epic…` ones. `labels.stages` (ship, review, fix) and `labels.reasons` (one per kind of stop) can add a label for the stage an epic runs in and for why it stopped; both are off until named. No two roles, stages or kinds of stop may share a label. A reload applies them to the next check; `carrier doctor` checks the repos have the ones Carrier reads, and the snapshot carries them for the panel and the app. Settings does not edit them yet.
- Sessions get titles written by a local text generator after their first reply instead of keeping the first line of the first message. Choose an LM Studio or Ollama model in Settings > Providers > Text generators (`textGenerators` and `textGenerator` in `providers.json`), run "Titles of earlier sessions" there to title active and archived sessions that still have a first-line title, or use Regenerate title in a session's menu; renamed titles are kept.
- Settings > Chat > Conversation has Message text size (11 to 20 pt), Line spacing (Tight, Normal, Loose) and Message spacing (Compact, Comfortable, Spacious), for the text of the messages and the room between them, apart from the app's Text size and Density.
- The dictation widget has a theme, chosen in Settings > Dictation > Widget: Default (the app's accent as glass, as it was), Black, Dark glass, Clear glass (the system's glass with no tint) and Theme glow (the colours of the dictation line's glow as a gradient from one side to the other, over glass). The preview under the rows shows the one chosen.
- Settings > Dictation > Widget > Live text turns the words off: the widget keeps its box, with the time and the keys, and shows no words; an error or a copied text still show theirs.
- The dictation widget can be dragged anywhere on the screen, and it opens there the next time. The Position row reads Custom while it holds a dragged place, and choosing Top or Bottom there puts it back.
- Settings > Workspace has a Projects page: every project in one list, with a search, tag chips, grouping and order, and a page for each one with its name, icon (a colour and mark, or an image), tags, the defaults of its new sessions (agent, work in, base branch), whether it shows when starting a session, its worktrees and what they take on disk, and a switch for Carrier to watch it. Projects are added one folder at a time with Add project, by a pasted GitHub address, a search or a path; the clones you already have are not imported.
- A project can have actions that run when a new worktree or a clone is prepared and when a cleaned worktree comes back, a worktree can be removed and the merged ones cleaned up from the project's page (only the folder goes, the branch and the session stay), and a project can be removed from Carrier, with Also delete from disk (to the Trash) for the ones Carrier cloned or created.
- New Session chooses where to work with the same sheet as Add project, and a project made by a new session's first message is added to the list by itself.

### Fixed

- The dictation shortcut in the draft of a new session, before it starts, dictates into its message box as it does in an open session; it used to open the widget.
- The two rings beside the microphone are centered on each other: they sat half a pixel off, so the inner one looked pushed to a side.
- A session's pull request whose checks are still running says "CI running" in its row, and not just three dots that read as something lost.

### Changed

- Long conversations use far less CPU while the agent writes: the chat's rows are no longer drawn again at each update, only the ones that changed.
  With a conversation of 2,100 events and the agent writing, the app went from 66 % of a core to 20 % (one measured run against the fixture host), and 5,000 events from 98 % to 27 %.
- The sidebar's title bar shows only the logo's mark, centred, and no longer the name beside it: it reads less crowded.
- The menu and the window share one read of the engine's state: with the window open the engine now builds and sends one snapshot at each pace and not two (80 snapshots in 10 s became 42 in a run of two readers at a quarter-second pace against the fixture engine, measured; about 0.9 ms of the engine's time each, for 60 epics, so the change is small in time and larger in how many connections and decodes the app makes). The window opens on a read of the moment and not on the last one of the menu.
- When a session's turn ends, its row reads again only what the turn can have changed. A turn that only talked reads nothing. One that ran commands reads the lines it changed, and asks GitHub only after a `git push`, a new branch, `gh pr create` or `gh pr merge`, and only for what they move: the pull request of the branch, or the state of the one the session has. Before, every turn end asked GitHub, even after a plain answer.
- A child that an agent starts with `delegate_start` runs at its parent's permission level when its own agent sets no permission, and not at the one that asks before almost every command: under a parent in `auto` the child no longer stops for an approval to read. An agent configured with a permission keeps it as the most its child gets.
- `delegate_wait` says what a child that needs an approval is waiting for: the tool and the command, or the question it asks, for up to four things, and how many more there are.
- The app's Text size (Appearance) no longer sizes the text of the messages: it is Settings > Chat > Message text size now (13 pt by default, the size at 100 %). Someone who raised the app's Text size to read the chat sets Message text size once.
- Density in Appearance now sets only the sidebar rows: the space between the messages is Settings > Chat > Message spacing (Comfortable, the same 12 pt as before, by default).
- The app keeps one connection to the chat host for what it reads again and again, instead of opening one for each read, and the sidebar, the notifications and the menu share one read of the sessions. With a session open and the window in front the app opened about 1.4 connections a second (4.8 while a turn ran) and now opens none after the first, and asks the host for the list once every 2 seconds and not twice (measured against the fixture host). A host that does not answer is told once, and the sidebar keeps its rows meanwhile.
- An open session no longer asks the chat host for the whole list of sessions at each read: the reply of its events already says whether it runs and what it waits for. With 100 sessions that is 74 KB less to build and parse at each read (about 19 ms of the host), four times a second while the agent works, and one request less per read (two for an archived session).
- The engine's snapshot is read from the reply once and not three times: 3.6 ms instead of 6.3 ms for a snapshot of 90 epics (205 KB), on every poll of the menu and the window.

## [0.17.0] - 2026-11-21

A new app icon and logo, a grouped menu bar menu, a message box that changes the session's agent, notices that read better, and a Mac that works less while Carrier is idle.

### Added

- A ring beside the microphone in an open session shows how full the conversation's context is (the outer ring) and how much of the account's 5h limit is used (the inner one), in the Usage page's colors: the theme's accent, orange from 90 %. A click opens the detail: the context in tokens, the account's `5h`, `Weekly` and `Monthly` meters with when they reset and whether they are stale, and a button to the Usage page. Settings > Chat > Message box > Context and limits turns it off. Claude and Codex now report the size of the model's window with the turn's context so the app can say how full it is.

### Changed

- Carrier has a new app icon, and the dev build ("Carrier Dev") has its own with a pink mark, so it is easy to tell from the installed one in the Dock and the app switcher.
- The sidebar's title bar has the Carrier logo: the mark and the name beside it, or the mark alone, centred, when an update shows and the sidebar is narrow.
- The sidebar can no longer be dragged narrower than 280 points: its minimum was 140 in practice, whatever the code asked for.
- An open conversation asks the chat host less often when nothing is happening: every 2 seconds instead of four times a second while idle with the app in front, every 5 seconds behind another app, and almost never with the window hidden or the Mac asleep. It still reads every quarter of a second while the agent works, and at once after you send.
- The working animations (the glow on a card's edge, the sweep over "Thinking…", the spark) and the running clocks stop while the window is minimized, covered or the Mac asleep, and run at most 30 frames a second otherwise: a session that works no longer keeps the app at tens of percent of a core with its window minimized.
- The glow around the message box while you dictate is drawn 30 times a second instead of 60, so it asks less of the Mac while it listens.
- The little bar that bounces in the menu bar icon stops in Low Power Mode and while the screens or the Mac are asleep; it cost the system about four percent of a core.
- With the window hidden or the Mac asleep, the app stops reading the epic you had open and reads the sidebar's session list about every 30 seconds instead of every 5; the list is up to date as the window shows and the epic within a few seconds. Notifications keep their pace (every 10 seconds in Low Power Mode).
- In Low Power Mode the app asks the engine and the chat host less often (every 10 seconds) while nobody is in the app.
- Chat sessions you are not looking at now close their agent ten minutes after you leave them, even with the app open, so idle agents and their MCP servers stop holding memory; sending a message wakes them as before. The one on screen, and any that works or waits for you, stay open. A terminal chat left at its prompt keeps its session open by asking after it every 20 seconds (an older `carrier chat` left at its prompt for ten minutes will say "This session is closed" when you send).
- Settings › Sessions has "Sleep after", to choose how long a session you do not open keeps its agent running before it is put to sleep: 10 minutes (the default), 30 minutes or 1 hour. It is the new `idleCloseMinutes` of `chat.json`, and the search finds it.
- The engine asks GitHub half as often about each live epic that has a pull request (two calls per poll instead of four, using what the same poll just read), parses each line an agent prints once, and an engine whose output is not a terminal (a detached one writes to `start.log`) builds its panel every ten seconds instead of every second.
- The chat host does less work while you leave sessions alone: the sessions list builds each preview from the start of the last message instead of the whole of it (a list of 30 sessions takes 8 ms instead of 34, one of 200 archived 60 ms instead of 233), the diff of an idle session is read every ten minutes and its pull request looked for every thirty (180 git commands in ten minutes for 30 idle sessions, not 2160), and the app reads the archived list every minute instead of every five seconds. A session that works or waits (or whose delegated children do) keeps its minute, an archive or a restore shows at once, even one the host makes after days, and a change made by hand in an idle session shows up to ten minutes late; a session deleted from outside the app leaves the archived list within a minute.
- The engine no longer stops for a few hundred milliseconds each time the app asks for the files of an epic or the diff of one file: it reads git without holding anything else back, at most four at a time, and remembers an epic's lanes and merged slices for five seconds and what git says about commits (the numbers of a slice or a fix round, a lane's fork point) for as long as the commits are the same, so the files of an epic take about a third of the time (50 ms against 160 ms on a busy one). On a Mac, Carrier starts the real `git` of the Xcode or Command Line Tools folder instead of `/usr/bin/git`, a shim that looks it up on every start (about 6 ms for each git process); another `git` first on the PATH is used as before. The app asks for the files until it has the tab's count, then every ten seconds only while the Files tab is open and the epic runs. A lane whose repository configures a filter with an `=` in its name is not shown, since git cannot be told not to run it.
- The Usage page reads fewer logs: it skips those not written since the range began and drops lines it does not count before parsing them, and an account filter no longer makes each refresh read every other log again.
- A restarted chat host no longer reads every Claude and Codex log again for the Usage page: it keeps what it read in `chat.db` (the session ids, folders, models and token counts of each log, never a line's text) and reads only what was added since. `chat.db` grows by about 1% of the logs it indexes (15 MB for 1.4 GB of logs).
- Opening the app no longer starts every chat agent to list its models when it already knows them: it asks only for the agents it has nothing kept for, one at a time, and the new-session draft and the model picker refresh the list when they open.
- The app no longer runs the installed `carrier --version` at every launch while the Homebrew `carrier` is the same file.
- What the host refuses, a session that cannot be read, a failed dictation and the notes of New Session (no provider ready, an older chat host, a refused send, a name or a folder that cannot be used) are notices like the others instead of plain red or orange lines.
- In a session, the button of the message box lists every agent (not only the session's) and changes the session to another one: the transcript stays and the new agent goes on from a selection of what was said, with the rest readable through `history`.
- The menu bar item's menu is grouped: Sessions (what waits for you first, at most four), Terminals, and Dictation (Dictate now, Copy last transcript and the last five transcripts), then a Sleep row and the Carrier group: its state, its controls (Pause, Check, Stop) and its latest three epics.
- The notices above the message box (a queued message, an archived or asleep session, a failed turn) read better: their buttons take the colour of the notice instead of the accent, and their text is brighter.
- The selected row of the sidebar is your accent in a deeper shade on dark appearance, so the white words keep their contrast.
- A session's pull request and changed lines in the sidebar share one quiet capsule: the state is a dot, the words are grey, and the capsule is a lighter patch on the selected row so it reads on any accent. Draft, Merged and Closed start with a capital.
- Every "Check again" and "Check now" button (Usage, Carrier, Providers, Health, Repos) works the same: it shows "Checking…" while it runs, then "Up to date" with a green mark (or "Check failed" in red) for three seconds.

### Fixed

- The logs and agent sessions of an epic in ready-for-test are no longer deleted after 30 days while it waits for its merge; the 30 days count from the merge or the close.
- `carrier start` and the app see the engine as soon as it starts, instead of after it has recovered every running epic: with several running epics the socket used to answer seconds late (the app said "Carrier stopped", and `carrier start` could give up at 15 seconds with the engine still starting). Until the first check is armed the panel says `starting`.
- After a crash, the chat host ends the agents it left running in parallel, so its socket opens within one grace period instead of one per agent.
- A chat host that crashes now ends its agents before it exits, instead of leaving them running until the next host starts.
- The Usage page no longer leaves out the epics' usage when it reads while the engine is writing. Both databases now keep a `-wal` and a `-shm` file beside them while Carrier runs: they are part of the database, so do not delete them or copy the `.db` alone.
- "Carrier could not be updated" no longer shows above the sessions, in the sidebar or on the Sessions home; it is in Settings › About, where it can be tried again.
- Dictation in any app: when macOS drops Carrier's Accessibility permission after an update (the switch still reads on and the text is only copied), the widget and Settings › Dictation offer "Reset permission", which removes it and asks again.
- The live line of a run that is only thinking said "Thinking" twice (the chip and the words beside it); it says it once.
- Dragging the thumbnail of a macOS screenshot onto the message box attaches the picture; before, the box refused it. A picture dragged from a web page or another app that offers only its image data attaches too.

## [0.16.0] - 2026-11-20

A new worktree starts from the remote branch, with a Remote and Local choice in the branch picker.

### Added

- The window's toolbar has ‹ and › after the sidebar's button: they go back and forward through the places you chose in the sidebar (Home, a session, a terminal, an epic…), as a browser's do, with ⌘[ and ⌘] (what the back and forward buttons of a mouse send), in the View menu and in Settings › Keybindings. Next and previous session, which had ⌘] and ⌘[, are now ⌥⌘↓ and ⌥⌘↑; one you had changed stays as you set it. A session you archived or deleted is left out of the way back.
- Settings › Sessions › New sessions has a "Start from" choice: a new worktree starts from the remote branch (the latest, the default) or from your local one.
- The branch picker of a new session has Remote and Local tabs, shows how many commits a local branch is behind its remote copy or has not pushed, and says where the worktree will start.
- Choosing a project in a new session brings its branches up to date in the background, and the picker says when the remote could not be reached.

### Changed

- A new worktree is cut from the remote branch (`origin/main`) and no longer from a local `main` that may be far behind; if the remote cannot be reached it starts from the local branch and the session says so.
- The sidebar no longer counts what landed on the remote branch as the session's work: a session in which nothing was done shows +0 −0.

## [0.15.0] - 2026-11-20

Less memory and CPU in the app, `carrier init` asks who Carrier reads GitHub as, and a calmer Settings › Behavior.

### Added

- A session in any mode can delegate to other agents, including Claude's auto, dontAsk and plan modes and a Codex thread that never asks: saying "launch these agents" is the request, so it asks you nothing, and each child runs at your session's permission level, never above it.
- `carrier init` asks who Carrier reads GitHub as (the orchestrator's identity) before the author and the reviewer, and no longer writes the author's name into it without asking. An unattended init still uses the author's identity.

### Changed

- Settings › Behavior no longer shows a "Saved" note after each change: it saves as you type, and the window only says something when it could not.
- The app drops the separate agent output window and its watcher, which nothing opened since an epic's output moved to its Agent output tab; the tab reads the same lines through the monitor, so nothing you see changes.

### Fixed

- When "Carrier can read it" fails with a 404 on a repo, the fix also says Carrier can read as another identity (`orchestratorProfile`, Settings > Engine > GitHub identity), and not only to install the App.
- Carrier no longer grows in memory while it sits open: about 1 MB a minute went to what the connection to the engine left behind, and it is freed on every poll now.
- An open conversation uses less CPU: the app reads and decodes each answer of the chat host once, where it went over a long answer again at every read and took it apart twice.
- The chat host sends a session's options and slash commands only when they change, not again at every poll of an open conversation: they were most of what it sent.
- The role summary in Settings is built without the `Text +` that macOS 26 deprecates; it looks the same.
- A session's pull request shows in the sidebar when its agent moved the worktree to another branch: it is looked for on the branch checked out now, not the one the worktree was cut with.

## [0.14.1] - 2026-11-19

Fixes after 0.14.0: the Settings window's first size, selects, buttons and badges that did not look like the rest, a bar for Codex's free plan, archiving the session on screen, and an update check every hour.

### Changed

- Settings › Dictation › History shows the first 100 dictations and a Show 100 more button, so it opens at once with thousands of them.
- Carrier looks for an update every hour, not once a day. An installed Carrier keeps the daily check until it updates to this version.

### Fixed

- Archiving (or deleting) the session on screen goes to a new session, so the next task starts there, and the conversation no longer stays on screen.
- The Settings window opens at a readable size the first time, not as a strip with only the window buttons, and centered over the main window.
- Hovering a link in a message no longer leaves dark rectangles over the rest of the text.
- The provider's mark on the corner of an avatar (a role's, a session's) is on an opaque disc, so it is seen over a picture.
- Usage and the Providers page of Settings show a bar for Codex on the free plan, whose only limit is 30 days (it showed none because the page only knew the 5h and weekly windows).
- Cancel in the sheets of a new session (workspace, where it works, branches) and Change… under the workspaces are the grey capsule of the other secondary buttons.
- In the workspace and branch sheets the Open and Select tags and the chevron of a row have contrast on a light accent, and the filter icon is the size and color of the search's.
- The "Let Carrier watch" switch of the workspace sheet is the size of the ones in Settings.
- The New session and New Terminal buttons of the empty sidebar are the glass pills of the title bar.
- The controls of "Work in … on … from …" in a new session (workspace, where it works, branches) look like the selects of Settings, with a box under the pointer, and their icons and heights are aligned.
- Selects outside a form (Usage's filters, the cards of Settings) look like the ones in Settings' forms, and Usage's search box is wider.

## [0.14.0] - 2026-11-19

Settings in a window of its own with search, Keep awake, a redrawn Providers, Dictation and Agents, a choice of icon sets, and a lighter app while it sits open.

### Added

- Settings is a window of its own and not a sheet: it does not stop you using the main window, it comes back where you left it, and it has a sidebar, a toolbar with the page's name, and ‹ › (⌘[ and ⌘]) to go back and forward through the pages you visited.
- Settings has a search field at the top of the sidebar (⌘F): it finds a page, a group or a row by what it says, lists the results under their pages and, when you choose one, opens the page and shows the row.
- Keep awake: stop the Mac from sleeping from the menu bar (30 min to 5 hours, or until you turn it off), with a small cup on the icon while it holds.
  It can also stay on while agents work and for a few minutes after, pauses on a low battery and tells you when it stops by itself.
  Set it on the new Keep awake page of Settings, with an optional shortcut for any app.
- The app keeps the system's reports on hangs and CPU use in `app/logs/metrics/` of the Carrier folder, to attach to a bug report; nothing leaves the Mac.

### Changed

- Carrier.app wakes the Mac less while it sits open: no hidden animation while an update waits, no tenth-of-a-second timer while the window is open, and no settings write at every read of an open session.
- Settings › Providers is a form of three screens (the providers, one provider, one account), with ‹ › to move between them, a filter, and the accounts that are signed out or near their 5h limit first. Each account shows its own 5h and Weekly usage, with when it resets; the editor of an account is a screen with Save in the toolbar, and its icon and color open from a button. The search finds the providers and accounts of this Mac.
- Settings › Dictation is a form of seven screens: a first one with whether dictation works now (microphone, Accessibility and the speech model, with what to fix) and the switch, and Speech recognition, Global dictation, Cleanup, Sounds, History and Statistics one click away, each with ‹ ›. The Statistics screen has everything it had, one group under another; Reset is on the first screen.
- Settings › Agents is a first screen and one screen for each role, with ‹ › between them: whether the roles are set up (and what to fix), the three roles of an epic joined by a rail that says what passes from one to the next, and for each role its picture, who it works as, its model, persona, the skill each stage runs and what happens when its tokens run out. A bot of Agent Forge shows the logo of its GitHub App, with the mark of its account on the corner, and its initials when it has none. The skills are shown and cannot be changed yet.
- Settings has four groups: App (with Providers), Workspace (Chat, Sessions, Sidebar and Terminal), Carrier (Agents, Repos and Behavior) and System (Engine, Health and About).
- The font of code and output is back under Settings › Appearance (and its Reset), and the Terminal page says "Same as Appearance". Notifications has four groups instead of eight.
- The app draws its own icons in the set you choose in Settings › Appearance › Icon set (Tabler, the default, Lucide or SF Symbols), with Icon weight to make the strokes thinner or thicker (1.5 by default). The window's toolbar, the menus and the menu bar icon, and the selects keep the Mac's.
- Every select in Settings is the Mac's own pop-up as a form draws it (the chosen word at the right with up and down chevrons in a small circle, and the system menu with its check), the model picker's button included.
- Settings pages that are rows (General, Appearance, Notifications, Keybindings, Keep awake, Chat, Sessions, Sidebar, Terminal, Agents, Behavior, Engine and About) are native grouped forms with the same rows, selects and switches, in one column of the same width, with shorter lines and the longer words under the group; Providers, Repos and Health keep their own layout.
- Reset is in the ⋯ menu of Settings' toolbar ("Reset this page…") and asks first, on every page that has one (the menu is not drawn on the pages that have none); Sessions and Behavior no longer have a Reset card.
- What Carrier is missing shows as a banner on the Engine and Health pages and as a badge on their rows, not over every page.

### Fixed

- A message could show twice in a conversation when it arrived while the app was already reading the session.
- Opening Carrier before the chat host was up emptied the sessions list for a moment and lost which sessions were unread.
- Dictating in another app with the shortcut no longer stops when Carrier's window is hidden, covered, minimized or closed.

## [0.13.1] - 2026-11-18

Fixes after 0.13.0: starting from the app with a late PATH, pull requests of SSH-alias remotes, the draft's reasoning levels and choosing a repository to clone.

### Fixed

- Carrier no longer fails to start from the app for a folder you added to your shell's PATH after the app first read it (pnpm's, where `agent-forge` lives): when a start ends with `spawn agent-forge ENOENT`, the app reads the PATH from your shell again and starts once more, and if the tool is still not there the alert says so.
- A session whose `origin` is an SSH alias of GitHub (`git@github.com-work:owner/repo.git`) shows its pull request and its changed lines again, and the worktrees you make from it go under its `owner/repo`, like any GitHub repository.
- In a new session, the Reasoning slider lists the levels of the model you chose and not those of the agent's default one, and the reasoning set in Settings is kept when that model takes it (a draft on GPT-6.1 Terra showed only Low and dropped High).
- Choosing a GitHub repository to clone no longer fails when only your GitHub login could not be read, a `gh` that is too slow to answer is no longer reported as signed out, a folder that cannot be made is no longer called "already there", and a cancelled clone leaves no empty owner folder behind.

## [0.13.0] - 2026-11-18

Settings gets a page of its own for About, with the update delay, and the app's rough edges after 0.12.0 are smoothed: subagent views, account marks, the dictation widget and the timeline's cards.

### Added

- Settings › About, kept at the foot of the rail, replaces Updates: the app's icon and version, links to the release notes, the documentation and GitHub, a Star Carrier on GitHub row, and the updates with the engine's own.
- Settings › About › Update delay (None, 1, 3, 7, 14 or 30 days): Carrier waits that long after a release before it offers it by itself; Check now and a critical update ignore it.

### Changed

- Settings: Dictation is in the App group, after Keybindings, since it is global; the Legacy group is gone and Health is the last page of Carrier.
- Settings › Dictation › Cleanup: the switch turns the whole group on and off (the server, model, prompt and test are dimmed while it is off), and you choose the server after turning it on. The test is a Try it box: a sample dictation with fillers in English under Dictated, a button, and what the model gave back under Cleaned, with a shimmer while it works and an orange box with the cause when it fails.
- The sliders of Settings › Dictation › Sounds and Settings › Terminal have no tick marks under them.
- "Use a worktree", in the notice about uncommitted files, is in the color of the text and not the accent, so it reads over the orange.
- The card of a turn in the conversation's timeline has larger text, more contrast and more room.
- The line that closes a turn says the context it ended with ("181.2k context") and not the sum of what each model call read; a turn stored without it says "N in".

### Fixed

- A subagent's view replaces the conversation instead of showing it through, and its state, Stop and the terminal button sit at the right of the window's header.
- The model menu, the message box and the session's card show an account's own mark in its color and not a letter ("C Lu"), also for an account named by you.
- The dictation widget no longer grows as tall as the screen when it holds a text that was only copied or a failure, and the reasons over a copied text no longer squeeze it.

## [0.12.0] - 2026-11-18

A new layout for the Carrier folder, and what it holds stops growing without end: the configs sit at the top as `engine.json` and `chat.json`, the logs rotate, a message's files go with their session, and the folders of finished epics and of idle sessions' worktrees are cleaned up.
Old paths are not read: move `config.json` to `engine.json` and `chat/chat.json` to `chat.json`.

### Added

- When an epic is merged or cancelled, the engine removes its reviewer checkout, its worktrees (not one with uncommitted files or commits on no branch) and its local branches already on the remote, also for epics that ended earlier.
- `worktreeCleanup` in `chat.json` (off by default) removes the folder of a session's worktree once its pull request is merged or it is archived and has had no activity for `afterInactiveDays`, keeping the branch; the next message brings the folder back.

### Changed

- The Carrier folder has a new layout ([ADR 0034](docs/adr/config/0034-the-carrier-folder-keeps-edited-files-at-the-top-and-splits-each-process-folder-by-lifecycle.md)): the engine's config is `engine.json` (was `config.json`) and the chat's is `chat.json` at the top (was `chat/chat.json`), next to `providers.json`; the app keeps its terminals and dictation history in `app/state/`, its speech models and terminal shim in `app/cache/`. Old paths are not read: move or recreate the files.
- What the Carrier folder holds no longer grows without end: `orchestrator.log` and `chat-host.log` rotate at 10 MB and keep 10 files; a file dropped in a message waits in `chat/pending/` and moves into `chat/sessions/<id>/attachments/` when the message is sent, so deleting the session deletes it, and one left in the box for more than a day is swept, and is copied again from where you dropped it when you send (if the original is gone too, the send waits and its chip says so); the execution results in `engine/state/results/` go with the execution logs 30 days after the epic ends; and the app's `cache/` is kept out of Time Machine.

## [0.11.0] - 2026-11-18

Dictation that is live and fast: the microphone starts at the press, the words that will not change are drawn as normal text, and the speech model can stay loaded in the background so the first dictation does not wait for it.

### Added

- Settings › Dictation: Keep the speech model ready (on by default) loads the model you chose in the background when Carrier opens, when you turn Dictation on and when you change the model or language, so the first dictation does not wait for it; Release the model after (5, 15, 30 or 60 minutes without dictating, or Never; 15 by default) frees the memory of a model nobody is using, and the next dictation loads it again.
  Both are dimmed with Dictation off.
- Each dictation writes one line to `dictation.log`, with no text, saying where its time went: from the press to the microphone running, to the first audio, to the model ready and to the first word, and from the stop to the final text.

### Changed

- Dictation: the microphone starts at the press even when the speech model is not ready.
  The box and the widget show the listening line and the clock with "Getting the model ready…", the words you say meanwhile are kept and appear once the model is ready, and the start sound plays when the first audio arrives.
  A model that is not ready after 30 seconds fails as a dictation that could not start.
- Dictation: only the words still forming are drawn as partial text (dotted underline, accent colour); the words that will not change are normal text, so the text no longer reads as a guess from the first word to the last.
- Dictation: "Transcribing…" shows only when the final text takes more than a quarter of a second after the stop.
- Dictation: Apple's recognizer no longer trades accuracy for speed, Whisper skips word timestamps when it gives its text at the end and cuts a recording longer than 30 seconds at its pauses, and Parakeet TDT v3 and Ultra warm up when they load, so the first dictation does not pay for the first pass.

## [0.10.0] - 2026-11-17

Switch a session to another agent and hand work to child sessions, and see what the agent waits on: the conversation shows its subagents, its background tasks and what each call is doing, and the sidebar's cards show pull requests and lines changed.

### Added

- In `carrier chat`, `/agent <name>` switches an idle session to another configured agent: the new agent starts a fresh conversation and can read the old one through the `history` tool, so you go on where you were when a quota runs out or you want a second opinion.
- When Claude or Codex hits a usage limit, the chat host reports it as its own error that names the agent and its reset time, so a client can offer another agent.
- A session's agent can start child sessions on other agents or models with `delegate_start`, wait for them with `delegate_wait` and read their results, and each delegation asks you first, saying what will be sent; a child takes no messages, and a parent and its children are archived, deleted and aged as one.
- The live line of a conversation says what the agent is waiting on with a chip (Thinking, Read, Search, Edit, Shell, the MCP server's name, N subagents, Needs you), its timer counts the running call and not the whole turn, and a Shell or MCP call that runs past 30 seconds turns it amber; an MCP call reads as its tool and server, not as raw JSON, and a finished run counts MCP calls and subagents apart.
- Each subagent a session starts is a row of the conversation (its type, title, current step, count of steps and timer, with a tick, a red mark or a square when it ends), and its calls, thoughts and messages no longer land in the main agent's message.
- In an epic's Agent output tab, a slice card shows the step its subagent is on now.
- A session stays working while its subagents run, even after the main agent's turn ended: the sidebar and the header show it working, Archive is off, and Stop in the message box stops the running subagents as well as the turn; a subagent that never ended in a session that is no longer working shows as stopped.
- Stop a running subagent from its own view: a Stop button next to its state in the window's header ends only that subagent, not the main agent, and the row and the view show Stopped once it has; a chat host from before this change does not offer it.
- Tap a subagent's row in a conversation to open its own view: its brief from the main agent, then its calls, thoughts and messages as the main agent's are drawn, with ‹ Back in the window's header (title, "Explore · Subagent of <session>" and its state in place of the worktree pill) and a read-only note where the message box is.
- In an epic's Agent output tab, tapping a slice card opens the same subagent view (its calls, thoughts and messages, all its runs in one view) with ‹ Back in the window's header, the slice's title, "Builder · <epic>" and its state, instead of unfolding the card in place.
- A session in the sidebar that has a pull request, or lines it changed, shows them on a third line: the pull request's number and how it stands (draft, open with its checks, merged, closed), the lines the session changed and the providers (either of the first two alone when it has only that). A click on the chip opens it on GitHub. The pull request is found once by the session's branch with your own `gh` login and then only its state is asked again.
- While the agent waits for something it started, the conversation has a line over the message box that names the tasks one after another, shows how long the oldest has run, opens to the list of them and has Stop, for all of them or, in the list, for each one.
- Settings › Sidebar › Session rows has switches for the pull request and for the lines changed, both on.
- The card that opens on a session's row says its state in the row's colours, its pull request and the lines it changed, and what the agent waits for in the background.
- A session whose turn ended while the agent waits for a build, a monitor or a subagent shows as working (a cyan ring and its clock) and not as idle or "Done"; it can be stopped and cannot be archived until the tasks end. The turn the agent starts on its own when one of those tasks ends shows as working too, and not as idle.

### Changed

- The cards that open when the pointer rests on a session or an epic in the sidebar are tidier: a long folder or branch is one line cut in the middle (the whole of it in its tooltip) instead of breaking over several lines, the branch has its own line, the agent shows its account's mark and name, and a session's state has the color of its row and says Done, as the row does, for a turn you have not opened.
- Usage: where an account has a header of its own (several accounts of a tool, or one that needs a look), it wears its icon and color before its name, as it does everywhere else in the app.
- The banner of a turn that failed or was refused ("Lu couldn't continue") names the account by its label or display name, and wears its icon and color when it has them, so two accounts of one tool are told apart there too.
- An account with no label is called by its display name, and not by its key, in the provider tabs of the message box and in the sidebar's tooltip.
- Settings › Providers: each account shows its mark large, as an avatar at the left of its row, and saving, removing or adding an account closes its editor at once instead of waiting for Carrier to confirm; if Carrier refuses what was saved, the page says so afterwards.
- Settings › Providers › Edit an account: every field, pop-up and picker is one width, so the form reads as a column; the icon and the color pickers are the same grid, and there are 11 more icons and 5 more colors to tell accounts apart. The new ones need an up-to-date `carrier`; with an older one the editor keeps offering the earlier set.
- The rows of the sidebar have more room around their lines, and the branch is in monospace.
- "Done" in a row of the sidebar and of the Sessions list has how long ago the turn ended beside it, in the place where the time was.
- The notices over the message box (errors, uncommitted files, a held message, a question) have no edge: the colour of their glass and their badge say what they are.
- The rows of the Sessions list say what the sidebar's do: the state at the right (Needs you, the clock, Done), a cyan ring while the agent waits for something it started, what it waits for, the branch in monospace, and the pull request with the lines changed.

### Fixed

- The first click on a session in the sidebar, or on its Archive button, works while the card that opens on hover is showing: that card used to swallow the click that closed it, and a second click was needed.
- The sidebar no longer shuffles the sessions that work: with two of them at work their rows swapped places with every event of their agents. A session that works keeps the place it had when its turn began and takes its place once, when it stops.

## [0.9.0] - 2026-11-16

Dictate in any app: a global shortcut opens a widget over whatever you are in and pastes what you say, with optional cleanup by a local model, a history of your dictations with their audio and statistics on how much you dictate.

### Added

- Dictate in any app: ⌥⇧ Space opens a small widget over the app you are in, without taking its focus, and shows what you say; the same keys again paste it once at the cursor and put your clipboard back, and Esc cancels. Settings › Dictation › Global dictation has the Dictate in any app switch, which follows the Dictation switch.
- When a dictation cannot be pasted (no text field has the cursor, the field is secure, or Accessibility is off), the text stays in the widget, complete and scrollable, and on the clipboard, with Copy, Dismiss and, for Accessibility, Open System Settings; the first time you turn on Dictate in any app the page explains what Accessibility is for before macOS asks.
- Settings › Dictation › Sounds: the global dictation plays a start sound when it begins to listen and an end sound when you stop it, each on or off and chosen among three of macOS's sounds, at one volume (60 by default); Esc plays no end sound.
- Settings › Dictation › Cleanup: choose LM Studio or Ollama running on this Mac, one of its models and a prompt (it starts by removing filler words and fixing punctuation in the language you spoke), and try it with Test with a sample. It is off until a server and a model are chosen, and the message boxes use it.
- Dictate in any app: with Carrier in front on a session, ⌥⇧ Space focuses the message box and dictates into it, with no widget, and the same keys end it; in Settings or an epic it opens the widget as everywhere else.
- Settings › Dictation has two segments, General and History. History keeps every dictation (the widget's and the message boxes') with its text, speech model, how long it took to transcribe, where it went and how it ended (pasted, copied, cancelled or failed), grouped by day with a search and an outcome filter; a row opens to its detail, copies its text or deletes it. Keep the text of my dictations turns it off, and the text is kept in plain text on your Mac until you delete it.
- Cleanup in the message boxes: with it on, a dictation ends with the box saying Cleaning… and then holding the cleaned text in place of what you dictated, with the rest of the box as it was; Esc or a click on the microphone skips it and keeps the raw text, and if the server is down, the model is missing or it times out, the raw text stays, the cause shows under the box and goes to `dictation.log`.
- Settings › Dictation › Global dictation: record your own shortcut (it starts at ⌥⇧ Space and needs ⌃, ⌥ or ⌘ with the key) and choose Toggle or Hold; in Hold you speak while the keys are down and releasing them pastes, and Esc while they are down cancels.
- Settings › Dictation › History: Keep the audio (off by default) saves the audio of each dictation next to its text, an entry with audio plays and pauses it from its detail, Delete audio older than (7, 30 or 90 days, or Never; 30 by default) deletes the old audio when Carrier starts and once a day, Audio on disk shows how much there is, and Delete all audio removes it and keeps the transcripts; deleting an entry deletes its audio.
- Settings › Dictation › Global dictation: choose the widget's style (Pill, Small, Medium or Large; Medium by default) and its position (Top under the menu bar or Bottom above the Dock; Bottom by default), with a preview that follows your choice. The Small, Medium and Large boxes hold 2, 3 and 4 lines of text; the Pill is a badge with a microphone that turns into a spinner, a check when pasted and an x when cancelled, and opens as the Small box when a text or a button is needed.
- Settings › Dictation › Statistics: how much you dictate, from counters of their own that hold no text and that deleting history or turning it off never changes. Pick 7 days, 30 days, 90 days or All time to see the dictations, words, speaking time and time saved with the change against the period before, and a chart of words or dictations by day; at the bottom, set your typing speed (40 words a minute by default) and Reset statistics, which asks first and leaves the history alone.
- Settings › Dictation › Statistics also shows the hours of the day you dictate in (with the hour you dictate most), a weekly summary that compares the last 7 days with the 7 before (words, dictations, change in percent, busiest day and time saved, with a small chart by day) and your records: most dictations and most words in a day, the longest dictation and the longest streak of days in a row.
- The dictation widget is glass in your accent colour and, while it listens, draws the same glowing line as the message box around it, following your voice. Its text starts at the top and, once it fills the box, scrolls so the newest words are on the last line while the older lines fade out at the top.
- Cleanup in the dictation widget: with it on, ending a dictation in any app makes the widget shimmer over what you said (a sparkle in the Pill) while the model cleans it, and the cleaned text is what gets pasted. Esc skips the cleanup and pastes the raw text; if the server is down, the model is missing or it times out, the raw text is pasted anyway, the widget shows a warning that it was not cleaned and why (a warning in the Pill), and the cause goes to `dictation.log`. The history keeps both texts, the cleanup model and its time.
- Settings › Dictation › Global dictation shows whether Accessibility is allowed, with a button to open System Settings. A text that was only copied can be reached from the keyboard (Return copies it, Esc dismisses it), a failed dictation no longer shows a clock, deleting one dictation from the History asks first, and Copy there says Copied.

### Changed

- Add account and the account editor say, in a quiet line, when another account of the same tool already uses the config folder you typed, since it is the same login and not a new one.

### Fixed

- Settings > Updates no longer leaves Check now dimmed once an update is found: the row says which version is available and has the same Update, Restart or Retry button as the sidebar's pill, with the percent while it downloads.

## [0.8.0] - 2026-11-16

The app tells the accounts of one tool apart with a label, an icon and a color, the sidebar shows when a session is Done and gets Pin and Archive on hover, archiving is immediate, and the message box and Settings get a round of fixes.

### Added

- An account of `providers.json` can have a label, an icon and a color (Settings › Providers, Edit an account), so two logins of one tool are told apart where the app names them: the message box's button and its provider tabs, a session's row in the sidebar, the footer of an answer, the account rows of Settings and the corner of an epic session's avatar. All three are optional; with none, the app looks as it did. They need an up-to-date `carrier` (the editor says so and writes nothing while it is older), because an older one refuses a `providers.json` that has them.
- Pin and Archive appear on a session's row in the sidebar when the pointer is on it, in place of the age.
- A session whose turn ended says "Done" in green in the place of its time until you open it, and the icon's glow turns green and goes round once, fast, as the turn ends. It is not "Needs you", which stays orange for a permission or a question.

### Changed

- Archiving a session is immediate: its row goes as soon as you ask, the chat host no longer waits for the agent to end, and the lists are read again at once. A refusal brings the row back with the reason.
- Archive is off for a session that is working or waiting for an answer (the button on its row, the one on the Sessions home and the menu item), with a tooltip that says to stop it first.
- The sidebar stacks Home, Sessions, Terminal and Carrier in that order, and the open section takes all the room left: Terminal no longer sits under the list of Sessions, the sections above the open one are folded at the top, the ones under it at the foot, and Archive closes the Sessions panel. The open section's row stays at the top while its list scrolls, with a soft fade under it once rows slide beneath.
- The sidebar opens at 360 points wide, can be 260 to 800, and the width you drag it to is remembered.
- Settings > Sidebar previews three sessions (idle, Done and Needs you) so each switch is seen against them, says on Age that those states and the hover buttons take its place, and Reset also takes the sidebar back to 360 points wide on the next launch.

### Fixed

- In the message box, ⌘↓ takes the caret to the end of the text (the window's shortcut for Jump to the Latest Message took it before the text saw it; with the caret already at the end, or the box empty, it still jumps), and Home and End go to the start and the end of the text instead of only scrolling.
- The notices over the message box (errors, uncommitted files, a held message, a question) are glass filled with their own colour, like the one of a session that is asleep, and not dark grey with an edge.
- The block under the message box that says what sending does follows Settings > Chat > Surfaces: it stayed glass when Flat was chosen.
- The note that the folder's branch will change when the message is sent is now a step of the block under the message box that says what sending does, with an icon and a title, and not a line under the sentence.
- Settings now follows the Text size: the titles, details, notes and fields of every page grew and shrank only for the parts that set a size by hand, and now all of them do.

## [0.7.0] - 2026-11-16

The chat gets a flat look as an option, files attached to a message that open in a preview, a wider message width and a handful of fixes to code blocks, accent colors, updates and usage-limit errors.

### Added

- Settings › Chat › Surfaces: Glass or Flat. Flat draws the conversation's cards, your bubble, code blocks, attachments, notices and the message box as a quiet solid fill instead of glass.
- Message width has a fifth choice, Widest (1280 pt).
- A file attached to a message can be looked at in the app: a click on its chip opens a Quick Look preview (images, PDFs, text) with arrows, ← and → to go through all the files of the message, and Show in Finder.
- A file dropped on the message box is copied into Carrier's own folder (`chat/attachments`), so the conversation keeps it when the original is moved or deleted; taking its chip out before sending removes the copy.

### Fixed

- Code blocks wrap long lines when Wrap long lines is on (a command in a tool call no longer runs off the card): a block that wraps has no horizontal scroll, which offered the text no width to break at.
- Choosing an accent color no longer changes the tint of the windows: with Tint the windows on, the backgrounds keep the theme's own color and the accent only colors the elements.
- The agent's work card lines up: the icon of its line sits over the steps' nodes and the first line of a thought is level with its icon; thoughts read a little larger and looser.
- An update whose restart was held up (the app did not close) no longer leaves the pill stuck on Restarting…: clicking it asks Carrier to quit again.
- What you type in a session's message box and have not sent is kept when you go to another session, the terminal or another view, and is there when you come back.
- A Claude turn that fails on a usage limit (the 5-hour session or the weekly one) or another API error now says why in the chat ("You've hit your session limit · resets 12:40pm"), no longer "The turn failed", and its footer names the model that ran, not `<synthetic>`.
- The line of the agent's work in the chat no longer grows past the message width when a command or a summary is long: it fades out at the edge.

### Changed

- The toolbar of a session shows only the terminal icon where it said Show Terminal / Hide Terminal.
- The Message width preview in Settings › Chat draws a short conversation (your message, the agent's work and its answer) with the feed's own rows, centered.
- Message width and the Code and output settings (font, size, line height, ligatures, wrapping, line numbers) moved from Appearance to Chat, with their Reset; the Terminal page now says "Same as Chat".
- Settings › Appearance › Accent color: a line separates the theme's own accent from the seven colors, and a multicolor disc at the end opens the Mac's color panel for a color of your own.
- The message box's send button is tinted glass like the New session pill, no longer the loud solid accent.
- Settings stops growing at 1300 pt wide on a large window; its height still follows the window.
- The provider menu of the message box names each provider under its mark, as the Settings picker does, and scrolls sideways when there are many.

## [0.6.0] - 2026-11-15

Carrier gets embedded terminals with their own Settings page, a redesigned epic view, and an update pill in the sidebar in place of Sparkle's window.

### Added

- Embedded Ghostty terminals in the sidebar, overview, and session drawer with bottom tabs, split panes, middle-click close, menu commands, and **Settings › Terminal** options (including opt-in bottom-anchored Zsh prompts).

### Changed

- Epic "Continue in Terminal" now opens an integrated Ghostty drawer inside the epic view (keeping non-zero exit errors open until Return is pressed) and matches the app's light and dark themes.
- Unified terminal empty states, workspace headers, and toolbar controls with the app's glass styling.
- An epic's Agent output reads like the chat: one centred column, each agent a centred row with the account it acted as, the agent's work as the chat's tool cards, and the stop and Resume as a notice at the end.
- An epic's slices and a review's findings are cards: a slice per subagent in the order it happened, and one card for a review with its findings, the reviewer's verification as its foot, and the whole row a link to the discussion.
- Updating the app no longer opens a window: a glass pill at the top of the sidebar, after the window's buttons, shows the new version; clicking it downloads the update right there, with its percent, and then it says Restart, which installs it and relaunches the app. A failed download leaves Retry. Check now in Settings and Check for Updates… show what they find in the same pill, and say so in an alert when there is nothing new.

## [0.5.0] - 2026-11-13

Settings gain an Engine page and a Sessions page, the chat's agent can reach back into Carrier, and Usage shows Claude's limits on a Mac with a clearer layout and a bigger price table.

### Added

- Usage shows Claude on a Mac: when an account has no `.credentials.json`, the probe reads the login Claude Code keeps in the macOS Keychain (read only, never refreshed, never logged; macOS asks once to allow it), so the 5h and weekly windows appear. The price table is now LiteLLM's (MIT, copied into the engine; `pnpm prices:update` refreshes it), so far fewer models show `Unpriced · Map`.
- The Usage page is easier to read: it uses the whole width, with its title and a smaller Check again in the toolbar; provider rows only open their drawer and the provider is a filter beside the others (with 90 days, and the search at the right); quota bars are bigger and show the percent; the drawer has a panel per heading and the marks of LM Studio and Ollama; the chart has a column for every day (days with no use are marked and weekends tinted); the tables have the provider's logo, a total, and the top 10 workspaces by tokens; thousands are separated.

- Engine in Settings: the Engine page of the Mac app moves from the Legacy group to the Carrier group, after Behavior, and holds everything a person sets about running Carrier on this Mac, with no note about saving (each control is written as it is changed); its line under the title reads "How the app runs Carrier". Starting has "Start Carrier when the app opens" and "Ask before stopping Carrier", which leaves General (a person who had it off still has it off; General's Reset no longer touches that switch). Programs shows the `carrier`, the `node` and the `PATH` the app runs Carrier with, each with its path and version ("Not found" when the app does not find one); "Use another…" on `carrier` opens a file picker, in place of the advanced field "Use this carrier" (and "Use the Homebrew one" goes back); and "Look for the tools again" has a Detect button, in place of "Detect again"; the banner that says something is missing points to them. GitHub identity has "Carrier acts on GitHub as", which chooses which of the profiles in `config.json` the engine uses to read issues and PRs and change labels: choosing a profile writes `orchestratorProfile`, the default (the author's identity) takes the key out of the file, a profile the file names but does not declare shows in orange and is kept until another is picked, and the engine is asked to reload after the write so the choice applies without a restart. Files has "Carrier folder", "Logs" and "Start log", each with its path (`~` for the home folder): Reveal shows the folder in Finder and Open opens the start log, and a row whose folder or file does not exist yet has its button disabled and says "Not created yet". The page the stopped-Carrier view opens is still Engine.
- Settings > Sessions moves from the Legacy group to the Chat group, after Sidebar, with the line "How sessions start and age out", and holds everything about how a session starts, ages and is deleted: "Starts with" and "Ask before deleting a session" move there from the Chat page, which keeps the message box and the conversation, with the choices a person made kept, next to "Archive after" and "Delete after". The page has its own Reset ("Restore the defaults"), which puts back those two preferences and the ages to 15 and 30 days in `chat.json`; the Reset of Chat no longer touches them.
- Settings > Sessions has a "With these ages" group under Archive and delete that says, in dates, when a session left alone from today is archived and deleted ("Is archived on Nov 28 and deleted on Dec 13. Both ages count from its last activity", with the year only when it is not this one): with "Archive after" at Never it says the session is never archived or deleted, with "Delete after" at Never that it is archived and never deleted, and while an age is refused the line is not shown. It also says, always, that a session that is working, waiting for you or open is looked at again later. The README of the app and the glossary's Legacy group now agree with Sessions being in the Chat group.
- Settings > Sessions has a "Work in" row in the New sessions group, with the choices "The base folder" (the default, so a new session opens as before) and "A new worktree": a new session whose folder is a git repository with a working folder and a branch opens in a new worktree, with the name and branch it suggests as always, and any other folder opens on the base folder. What you choose in the new session screen stays what that session gets, and the Reset of Sessions puts it back to the base folder.
- The agent of a chat session can reach back into Carrier: the chat host serves an MCP of its own (`carrier-chat`, loopback only, on by default) to the Claude and Codex agents of its sessions, each with a token that stops working when the session closes, and its first tool, `capabilities`, tells the agent which session it is in, which agents are configured and ready, and whether `git` and `gh` work. The agents of an epic never see it.

### Changed

- The toolbar's buttons (Search, Filter, New session, Check again, Check now, Pause, Stop) are smaller glass capsules, Archive is laid out like Sessions (its title and count in the toolbar, rows with the project's tile), Settings' list shows only the pages' names, and Start Carrier is a glass button.

### Fixed

- A long pasted text is sent when it is all there is in the message box (the card stayed and nothing went), and saving a setting with an older Carrier running no longer says that it will read the file when it starts.

## [0.4.0] - 2026-11-13

Settings apply without a restart, the message box dictates, and a role's model is chosen in the chat's own panel; new sessions start with the provider, model, reasoning and access set in Settings > Chat, and the chat offers every account of `providers.json`.

### Added

- Usage and limits: `Carrier.app` has a Usage page below Settings, and `carrier usage` prints the same in the terminal. It shows the live quota of each Claude, Codex and Antigravity account (5h and weekly windows, resets, extra credits where the tool exposes them) and the local servers, and the consumption of epics, chats and outside sessions by day, model and workspace, as tokens or as an estimated API cost. A model with no known price shows `Unpriced · Map` and can be priced locally. Epic runs now record their tokens and cost. The chat host collects it all (`usage` and `usageOverride` on `chat.sock`), and a Claude login is only read from its `.credentials.json`, never refreshed (a login kept only in the macOS Keychain is not read yet).
- Settings > Chat has a New sessions group that chooses the provider, model and reasoning a new session opens with, in the same panel as the message box; with none chosen it takes the first provider that can work and that provider's own model and level. It also chooses what the agent may do (its access), as far as the provider lists it. The message box still changes all of it for one session.
- Dictation: a microphone icon in the message box listens and writes what you say at the caret, in a lighter colour while it is still a guess, with a line round the box that moves with your voice; a typed key or Enter stops it and keeps the text, Escape cancels it and keeps what was already on the screen, Tab leaves the box for the microphone, a partial is underlined as well as tinted, minimizing the window stops it, and VoiceOver announces each state. Settings > Dictation chooses the model (Apple's recognizer, which needs no download; Parakeet, Nemotron and the other FluidAudio models; Whisper through WhisperKit) and the language, and downloads, cancels and deletes the models, which live under `~/.carrier/app/models` and are never bundled with the app (the licences of what is linked do ship, in the app's `Resources/Licenses`). The only permission it asks for is the microphone's. Parakeet TDT v3 shows words while you speak; the models that cannot keep up say "When you stop" and show the text at the end.
- Settings > Agents chooses a role's model in a panel, as the chat's message box does, and nobody types a model name any more: the providers that can work as tabs (a signed-out one is left out unless the role already uses it), a search over their models (a name the list lacks can be used as typed), the reasoning slider, and a note that a role has full access because epics run on their own. The steps of "When it runs out of tokens" use the same panel, with "Default model" as the first choice and, for the second step, "No second step". A role's list on the left shows the provider's mark, the model and the reasoning.
- A step of a role's failover can name its own `effort` (`{ "provider": "codex", "model": "gpt-5", "effort": "low" }`); without it the step keeps the effort the role was running with, as before. Settings > Agents sets it from the same panel as the model.
- The dialog that adds repos from GitHub has filters (all, private, public; one owner; hide the ones already watched) and a search with a magnifying glass.
- `docs/macos-ui.md` is the guide to how the Mac app is drawn: the buttons, the line between rows, fields, selects, rows that open a form, lists, menus and empty states, with the mistakes already made. `AGENTS.md` points to it.
- `carrier reload` (and a `reload` request on the control socket) makes a running Carrier read `config.json` and `providers.json` again and run on them without a restart; it prints "Reloaded", or the problem with the key named and exit 1 when a file is wrong, and then changes nothing. Running work keeps what it started with; a repo removed from the config parks its epics and stops its runs, and adding it back resumes them ([configuration](docs/configuration.md#changing-the-config-while-carrier-runs)).
- The Mac app asks a running Carrier to reload after every save of `config.json` or `providers.json`, and shows what Carrier answers where the page shows a failure to save; with Carrier stopped it says nothing, and with one too old to reload it says quietly that Carrier will read it when it starts.

### Changed

- Settings rail: Providers moves up to the first group, with General, because the engine and the chat both use its accounts; Chat, Sidebar and Dictation get a Chat group of their own; Carrier keeps Repos, Agents and Behavior.
- Settings pages share one design. Selects are the Mac's own pop-up in the neutral colour and not the violet menu; text fields have a quiet fill and the theme's accent as their ring; the line between two rows is lighter; buttons that do something have an icon (Save, Cancel, Remove, Add, Reset, Check again, Open on GitHub, Send a test and the others); a row that opens an editor shows a chevron and opens when clicked anywhere on it (Providers' accounts, Repos' roles). Settings closes with an ✕ at the top right, or Esc: the Done button and the foot are gone.
- Providers: empty states for a tool that is not installed or a server that is not running; the editor of an account has more room between its fields, and Auto-compact after is a choice (Use default, auto, 100,000 to 1,000,000 tokens) in place of a text.
- Repos: a role shows the mark of its provider and its settings with a label on each (Identity, Account, Model, Effort); Defaults is an item of its own under the roles; Add repo is the last row of the list; the cards of Ready for Carrier turn a spinner each while the doctor runs, and the note under them is gone; the form of a role chooses its provider, model and reasoning from the same panel as Agents ("Same as everywhere" is its first choice), and it, the search and the dialog that adds repos use the new fields and rows; the menu of a repo and the buttons over its page have icons.
- Settings > Agents shows Author, Reviewer and Lead reviewer side by side as cards, with a double arrow between the author and the reviewer, in place of the list at the left; Antigravity's models, which the chat host does not list, are read from `agy models` and listed by family, and the reasoning slider picks the level of the family (it is part of the model's id).
- A value that is not valid (a binary path, a number of Behavior) says so in orange, with a warning mark in its line and in its field, and no longer turns the whole row red; Settings' Behavior and Sessions pages use the same pop-ups, number field, buttons with icons and problem mark as the other pages.
- Keybindings shows each shortcut as a key cap, with the theme's accent and "Press the keys…" while it waits; Updates shows the state of the engine with a mark (a check, a cross or a spinner); a Persona prompt in Agents is a text area the width of the card.
- Settings' Behavior page moves from the Legacy group to the Carrier group, after Agents, and its line under the title reads "How Carrier runs epics"; Legacy keeps Engine, Sessions and Health.
- Settings' Behavior page regroups its eight values by the question each answers: Pace, When something goes wrong and Housekeeping, with new titles and descriptions; the values, their rules and what is written to `config.json` do not change.
- Settings' Behavior page ends with a Reset group, a card "Restore the defaults" with a Reset button that puts the eight values back to the engine's defaults, in place of the "Reset to defaults" button of its footer; the page's header says "Saved" beside the title when a value is written, and a failed save or an unreadable file shows its message there, in orange; the standing note "Saved as you change them · Carrier reads these when it starts" is gone.
- Settings notes say whether a change is applied now, waits for the next start (Carrier stopped or too old to reload) or was refused, and the last answer stays on the page when you leave it and come back.

### Fixed

- The chat offers every account of `providers.json` but Antigravity's as a provider, so a second Claude login is there to start a session on; before, only `claude` and `codex` were, unless `chat.json` listed more. An `agents` key in `chat.json` still says exactly which.
- Antigravity's Reasoning slider runs from Low to High, left to right; it followed the order `agy models` printed the levels in, which put High first.
- A repo that GitHub refuses (a mistyped name, no access) no longer stops Carrier from polling the other repos; its error shows in its own check.
- A long message in the header of a Settings page goes under the title when it does not fit, and VoiceOver reads it.
- Settings > Providers opens with the tools already listed, since the Mac is looked at when the app opens and not when the page does.
- The row "Tool output" in Settings > Chat was missing its line, and the pop-ups of a row switched off (Quiet hours, From and Until) did not look off.
- A chat session whose Claude conversation is gone from Claude Code's own folder (so it answered "Claude could not resume that conversation" on every try) now opens a new conversation in the same folder, with a plain line in the history saying that the agent does not remember what came before (the banner of a failed turn is for failures).
- Carrier no longer asks GitHub about the labels of every repo it watches before it answers on its socket: a repo's `solve:epic:running`, `solve:epic:ready-for-test` and `solve:epic:needs-human` are created when an epic is first labelled in that repo, no longer at start, so starting takes the same with six repos or a hundred.
- The release waits about 8 minutes (it waited 1) for npm to serve a version it has just been given before it takes the formula's checksum, so it no longer stops at that step while npm is still validating.

## [0.3.0] - 2026-11-12

The Mac app has an Updates page and its sidebar tells a session's state at a glance; Settings' Providers, Repos and Agents pages share one design.

### Added

- Settings has an Updates page: the version, when Carrier last looked for a newer one, a Check now button, and the two choices (look by itself, install by itself). The Carrier menu has Check for Updates… under About Carrier. The page also says where the update of Carrier's engine stands (updating, up to date, or why it failed) and, when it failed, has a Try again button.

### Changed

- The Mac app builds with no compiler warnings: the models store, the chat host starter and the joined texts of a lane and of a new session no longer use what Swift 6 will refuse; nothing looks or works differently.
- The place pill in a session's toolbar ("In the folder", "Worktree") has room on its right, so it lines up with the window's corner.
- A project's icon in the sidebar shows up to three letters (the first letters of its first three words), so projects that share their first two words are easier to tell apart.
- A session's row in the sidebar opens a card when the pointer rests on it, like an epic's: the whole title, what the agent last wrote, where it works, the agent and model, the turns and when it last moved.
- A session that is working shows how long its turn has run ("42s", "12m 05s", "2h 03m") in place of the time of its last activity, in the sidebar's row. A session that waits for a permission or an answer says "Needs you", in orange, in that place too, and its second line goes back to where it works.
- The icon of a project whose agent is working has a violet arc that goes round its edge (the one on a run's card in the chat) in place of the blue pulse, and the stopwatch next to it is violet too.
- The models, reasoning and access each provider offers are read when the app opens and kept (in memory and in the app's cache folder), so a new session's provider menu lists them at once instead of reading them each time; they are read again in the background, and dropped when the accounts change.
- The sidebar's foot is tidier: Archive shows only while Sessions (or Archive itself) is open, and Carrier is a row under it at the foot until you open it, when it moves up under Sessions with its epics. Opening Archive leaves the sessions above it in place, and its row has a chevron to open and fold its list. The lists of Sessions, Carrier and Archive slide open and shut, and a menu to group it by workspace or by age. The buttons of the Sessions, Archive and Carrier rows fade in while the pointer is over the row.
- Sessions grouped by state, in the sidebar and on the Sessions page, are told apart in five: Needs you (it asked for a permission or an answer), Working, Unread (it answered and you have not opened it since), Idle and Asleep (its agent was closed by the host; it wakes where it left off when you write). The Sessions filter offers the same five.
- On the Providers page, Update and Check again are text on the line of the chosen tool's name, on the right, and a pill shows behind each while the pointer is over it; the explanatory lines are gone. An account shows its state with a dot and, when it asks for an action (Signed out), in orange; what it is (its folder or login) is a line of its own under who uses it; the tool's version is quieter, the list has labels for the AI tools and the local servers, and the spacing is two distances instead of four. The account editor is titled with the account's name as the page shows it, refuses to open a blank form for an account providers.json does not have, takes any text for the config folder (one that is not absolute is written from the home folder) and no longer shows the system's writing-tools button on the arguments box.
- The Agents page of Settings follows the Providers and Repos pages: the roles are a card of rounded rows with a neutral selection, the chosen role's name is a title, its choices are the system's pop-up buttons and fields of one width (the pop-ups no longer take the theme's accent), a role with nothing chosen says "Choose…" instead of showing the first option, and the standing sentence at the foot is gone.
- The Repos page of Settings follows the Providers page: the list is a card of light rounded rows (the logo with the repo's health, the name, and a small orange count when something needs you) with a neutral selection, and what the rows used to say (the last check or the error, the epics) is on the page, the epics as colored chips with readable words, the chosen repo's name is a title with Open on GitHub, Reveal clone and Check again as text on its line, Status is a label and a value per line, the checks and the roles are more compact with small buttons, and the standing sentence at the foot and the "Saved" after a change are gone (it only says when it could not save). The small uppercase titles of the groups of Settings are a notch brighter, so they read on the dark window. Repos shows each repo's project icon, the letters of the sidebar, in its list and on its title, and the paths, the URL, the errors and the fixes of the page have a copy button that appears while the pointer is over them (Providers has it on a tool's path). The form that changes a role of a repo is a grid with the same edges all the way down, in three blocks (identity; provider, model and effort; persona), with the system's pop-up buttons and fields, neutral and not in the theme's accent. The main button of a form (Save, Add) has a darker fill so its white label reads on every theme.
- The buttons of Settings that are not the main one (Check again, Update, Sign in, Edit, Add account, Cancel...) are quiet neutral capsules, so Done and Save are the only ones in the accent.
- Settings groups Providers with Repos and Agents under the Carrier heading, in place of leaving it alone between the App pages and Carrier with a gap of its own.
- A session that changes group in the sidebar (working to needs you, an answer to unread) or moves up as it gets newer slides to its place instead of jumping.
- The app asks the chat host and the engine how things are every 2 seconds while you are looking at its window and every 5 otherwise, where it was every second, so it uses less of the Mac.
- `carrier init` opens by saying what it will ask, names the accounts "accounts" like the rest of Carrier, and ends with the label to put on an epic. Pressing Enter no longer adds another account, a lead reviewer or a failover: the optional extras answer No. At the recap you can choose "Change an answer" to go back and ask again from the same answers, and an existing failover is kept only if you say so. It says how many accounts it added for you, explains what a GitHub identity is before asking for one, and shows a spinner while it waits for the machine or for GitHub.
- A config may have no repos yet: `carrier init` offers "None for now" when it asks for the repos, `repos` may be `[]` in the file, and in the Mac app's Repos page the last repo can be removed. Carrier then runs and watches nothing until one is added.

### Fixed

- Opening an archived session no longer lays the window out taller than the screen, which pushed the sidebar's Home and Settings and the notice at the bottom of the conversation out of view.
- The macOS app check on a pull request no longer hangs now and then in its tests (two tests asked AppKit for the system colours from different threads at once and deadlocked); if a test run ever hangs again it stops after 7 minutes and prints where it is stuck, and the job gives up after 15 minutes instead of 40.

## [0.2.0] - 2026-11-11

Carrier's Mac app now updates itself, and Settings grows pages for Providers, Agents and Repos.

### Added

- The macOS app updates itself: it checks for updates with Sparkle, asks before it installs (or installs by itself if you choose), and relaunches. After an update it upgrades `carrier` with Homebrew and replaces the chat host and the engine when they are free to replace. See [releasing](docs/releasing.md).
- Settings in the macOS app has three new pages under Carrier. Providers: the tools found on this Mac with their state, version and path, and each tool's accounts (add, edit, remove, sign in, update). Agents: the three roles of every epic (Author, Reviewer, Lead reviewer) with their identity, provider, model, effort, persona and what to do when tokens run out. Repos: each repo's status, four checks (Carrier can read it, the Author and the Reviewer can sign in, Solve is set up) and who works there.
- The effort of an agent can be chosen, a role can fail over from one account to the next in steps, and `carrier init` asks for the effort.
- The release signs the app's zip with an update key and attaches an `appcast.xml` to the GitHub Release, which is published last so the feed never points at a version the tap does not have yet.

### Changed

- The accounts of the agent CLIs moved out of `config.json` into `providers.json` in the Carrier folder, which the engine and the chat host read and the app writes ([ADR 0020](docs/adr/agents/0020-accounts-live-in-a-file-both-processes-read.md)).
- An epic starts at once on its three roles, with no wait at the start ([ADR 0021](docs/adr/agents/0021-an-epic-starts-on-its-three-roles-and-a-roles-failover-chain-names-a-provider-and-a-model.md)).
- The chat in the macOS app looks better: even spacing in the model pill, a copy button that stays usable, and a run's steps that fold and open smoothly.
- The Homebrew cask declares `auto_updates true`, and `brew uninstall --zap` also removes the app's cache folder.
- An app that is older than the installed `carrier` tells you to update it instead of only refusing to talk to it.

## [0.1.4] - 2026-11-11

The chat in the Mac app got friendlier: the agent can now ask you things and you can answer.

### Added

- Chat in the macOS app: a card for the agent's questions (`AskUserQuestion`) so you can answer them instead of only allowing or denying, one card for each run of reasoning and tool calls, a notice card, and markdown tables.

### Changed

- About in the macOS app is the system's About window, with the real app icon.

## [0.1.3] - 2026-11-10

Settings and the chat in the Mac app got a big polish, and the app builds again with the macOS 26 SDK.

### Added

- Settings in the macOS app has an App group (General, Notifications, Appearance, Sidebar, Chat, Keybindings) next to the existing pages, with themes, previews and quiet hours.
- Session list, session header and chat polish in the macOS app, and dropping files into a chat.

### Fixed

- The macOS app builds again with the macOS 26 SDK (the session menu used an API that only the macOS 27 SDK has).

## [0.1.2] - 2026-11-08

A quick fix so the Mac app opens and stays open.

### Fixed

- The macOS app no longer quits at launch when it draws its first provider or file icon (it could not find its resource bundle in the app built by the release workflow).

## [0.1.1] - 2026-11-06

Housekeeping after the first release: Homebrew 7 syntax and npm publishing without a token.

### Fixed

- The Homebrew cask uses Homebrew 7's syntax for the macOS minimum and the quarantine step.

### Changed

- npm publishes through trusted publishing, with no token.
- The docs say the app is installed with the cask.

## [0.1.0] - 2026-11-05

First release. Carrier picks up your ready epics, builds them with one agent, reviews them with another, and never merges the last pull request for you.

### Added

- The engine: it polls the GitHub repos you list for `solve:epic:ready` epics, runs an author agent and a reviewer agent with another identity, and leaves each epic `ready-for-test` or `needs-human`. It never merges the final pull request.
- Agent runners for Claude Code, Codex and Antigravity, with a choice of agent option per role and switching when one runs out of credits.
- A command line: `init`, `doctor`, `schema`, `start`, `status`, `watch`, `stop`, `pause`, `resume`, `check` and `restart`, with a terminal panel.
- A chat host and `carrier chat` to talk to an agent, with sessions that can work in their own worktree.
- The macOS app: epics with their stages, slices and agent output, a stopped epic can be resumed, Settings, and sessions with an agent.
- Everything lives in one Carrier folder (`~/.carrier`, or `CARRIER_HOME`).
- Installation with Homebrew (`brew install ashulab/tap/carrier` for the command, `brew install --cask ashulab/tap/carrier` for the app) and from npm as `@ashulab/carrier`.

[Unreleased]: https://github.com/AshuLab/carrier/compare/v0.11.0...HEAD
[0.11.0]: https://github.com/AshuLab/carrier/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/AshuLab/carrier/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/AshuLab/carrier/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/AshuLab/carrier/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/AshuLab/carrier/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/AshuLab/carrier/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/AshuLab/carrier/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/AshuLab/carrier/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/AshuLab/carrier/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/AshuLab/carrier/compare/v0.1.4...v0.2.0
[0.1.4]: https://github.com/AshuLab/carrier/compare/v0.1.3...v0.1.4
[0.1.3]: https://github.com/AshuLab/carrier/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/AshuLab/carrier/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/AshuLab/carrier/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/AshuLab/carrier/releases/tag/v0.1.0

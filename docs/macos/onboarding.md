# First-run onboarding

How the app shows a new person what Carrier needs: the agents, the programs and the permissions.
It is five steps that take the whole window, shown on a clean install and again whenever the person asks.
How it is drawn is in [ui](../ui.md#the-first-run-flow); why it is a full-window flow that skipping marks as done is [0083](../adr/app/0083-the-first-run-is-a-full-window-onboarding-that-marks-itself-done-on-skip.md).

## When it shows

Two preferences keep what happened: `onboarding.completed` and `onboarding.started`, both off by default (`design/preferences.json`, no Settings page).
`onboardingLaunch` (`CarrierCore/Onboarding/OnboardingGate.swift`) decides at launch, and `OnboardingPresenter.atLaunch` reads what it needs before anything else saves:

- **A clean install** shows it.
  The presenter writes `onboarding.started` as soon as it shows.
- **A person who finished it or skipped it** sees nothing: both mark `onboarding.completed`.
- **An install that was used before the flow existed** sees nothing and is marked completed at launch, with a line in the app's stderr.
  It is told apart by the setup the app saves on its first launch (`SetupStore.load`, the `shellSetup` default): when it is there, Carrier ran on this Mac before.
  That has to be read before this launch's own first-launch detection saves it, or every clean install would look like a used one, so `WindowController` makes the presenter when it is created.
- **A clean install that quits mid-flow** sees it again, because `onboarding.started` is set and the saved setup alone would now read as an existing install.
  An install that was used before and never started the flow is the only one marked seen without seeing it.
- **`--onboarding`** shows it whatever the defaults say ([the flag](#the---onboarding-flag)).
- **A scripted run** (`--fixture`, `--selftest`, `--smoke-window`) never shows it unless `--onboarding` is given, and writes nothing about it, so the checks that script the window open on the window as before.

Closing it, by Start using Carrier on the last step or Skip for now on the first, marks `onboarding.completed` (`OnboardingPresenter.finish`).
The two are the same to the app: both mean the person has seen it.

## How it takes the window

`WindowRootView` (`Carrier/App/`) is the window's content: `OnboardingView` while `OnboardingPresenter.isShowing`, else `PanelView`, the sidebar and the page.
They are never both in the tree, so the flow takes the keyboard and VoiceOver whole and what is behind it neither acts nor is read.
The swap is a 0.35 s fade, and none with Reduce Motion.

While it shows, what acts on the sidebar or the selection does nothing, and does not reach the menu either (`WindowController.onboardingShows`):

- the window's key monitor swallows the commands of the shortcut table that have an action (⌘1 to ⌘5, ⌘F, ⌘P and the like), and lets the others go to the menu;
- the menu's commands that would select something (New Session, Search, the Conversation menu, Usage, the sidebar and inspector toggles, global dictation into the message box) only bring the window forward.

The shell's selection and history stay as they were, since `WindowShell` lives in the model and not in the view.
The panel's own view state (a scroll position, a search that was open) is rebuilt when it comes back, as the view is made again.

## The five steps

One step is on screen at a time, in a column 600 points wide.
Return presses the main button of the step that is on screen.
VoiceOver is told "Step N of 5" at each move, and the step that is leaving is hidden from it.
Back is on steps 2 to 4, Continue on 1 to 4 and Start using Carrier on the last; no step blocks the way forward.

### 1. Welcome

The app's icon, a title and a line, Continue, and Skip for now, which is only here.

### 2. Look

The color scheme (Auto, Light, Dark), the accent and the theme (a row of tiles that scrolls sideways), the same pieces as Settings › Appearance over the same preferences (`appearance.colorScheme`, `appearance.theme`, `appearance.accent`).
Each choice is written as it is made, so the whole window restyles live and nothing waits for Continue.
There is no separate "applied" state: what the person sees here is what Settings › Appearance shows afterwards.

### 3. Agents and programs

Six rows, three agents and three programs (Node.js, git and `gh`; `OnboardingToolRow`, `onboardingToolRows`), each with a state, a line of detail and, when something is missing, the command that fixes it.
`OnboardingTools` (`Carrier/Features/Onboarding/`) answers each row as its probe comes back, so Node.js and git can be ready while the agents are still being looked at.
It starts when the flow is on screen in an open window, not when the person reaches this step, so the rows are usually answered by then.

**The agents** (Claude Code, Codex, Antigravity; one is enough) are This Mac's server's to say: the app asks it for the same `providers` request as Settings › Providers, and a row is read as that page reads it (`providersPage`).

| State | Means |
| --- | --- |
| Ready | one of its accounts is ready, or its CLI is there and nobody could read the login, or no account has it yet: it is not in the way of starting a session |
| Not signed in | it is found and an account is signed out, with none ready |
| Not installed | no account found its CLI |
| Server not answering | the server could not be asked (`serverUnavailable`) |

A program has the same words, and Node.js adds one: **Too old** (orange) for a `node` that is there and older than Carrier runs on.

`serverUnavailable` is not "not installed": it says the answer is missing, not the tool.
It is what a row says when the server could not be started or did not answer, when its answer was an error, and when `providers.json` does not match its schema (the reply has a problem and no accounts to read).
A row in that state has no command.

The server is started in the background when it does not run, by the same check the app makes when it opens (`SessionsHostStarter.checkAtOpen`):
- it starts only while "Start this Mac's server when the app opens" is on (`server.startOnOpen`, [Server page](settings-server.md)); with it off, a server that is not running reads as unavailable;
- it is `checkWithoutAlerts`, the same start with no alert over the flow: a missing `carrier` or `node`, or a start that fails (a `node` or `carrier` that is there and broken), only makes the row say the server is not answering;
- a missing tool is said in Settings, and a failed start is in the log (`carrier: the sessions service did not start: …`).

**The programs** are run here, off the main thread, with the `PATH` the engine and the sessions service use (`enginePath`), so they find what an agent would (`ProgramProbe`):
- **Node.js** (runs the engine; the app brings none, so the person's own has to be 22 or newer, the engine's `engines`): the node the app found (`SetupController.settings.node`, what `zsh -ilc` printed), else the first `node` on that `PATH` while no detection has ended, then `node --version` (5 seconds).
  `parseNodeVersion` reads the number and `NodeVersion.isSupported` compares the major with `nodeMinimumMajor` (22): `v22.0.0` and `v26.12.0` are Ready with the path and the version as the detail, `v21.9.0` is Too old and its row says the version it found, and a `node` that cannot run is Not installed (`onboardingNodeAnswer`).
  A `node` that runs and prints something else is Ready with no version.
- **git** (needed for worktrees): the first `git` on that `PATH`, then `git --version` (5 seconds), whose number is the detail.
  The `/usr/bin/git` of macOS is a shim that asks to install the developer tools when they are missing, so it is not run until `xcode-select -p` says they are there (the xcode-select guard); without them the row says Not installed.
- **`gh`, the GitHub CLI** (optional, for pull requests): the first `gh` on the `PATH`, then `gh auth status` (10 seconds, prompts and the update notice off).
  Exit 0 is signed in and any other exit is Not signed in.
  When the command ran out of time or says it could not connect, nobody can tell: the row is Ready with no word about the sign-in.
  Only the exit code is read: nothing of the account (its name, host or token) is read or shown.

The detail line is the version for an agent (its path, when it has no version), and the path and the version for a program (`/usr/bin/git · 2.50.1`), then "· signed in" when that is known.

**The commands** are fixed lines (`onboardingToolCommand`), never a value a probe returned:

| Tool | Not installed | Not signed in |
| --- | --- | --- |
| Claude Code | `npm install -g @anthropic-ai/claude-code` | `claude auth login` |
| Codex | `npm install -g @openai/codex` | `codex login` |
| Antigravity | none | none |
| Node.js | `brew install node` (also when it is Too old) | |
| git | `xcode-select --install` | |
| `gh` | `brew install gh && gh auth login` | `gh auth login` |

Each command is in a field with Copy (to the clipboard) and Open in Terminal.
Node.js has a button before the field, Download Node.js, that opens <https://nodejs.org> (`onboardingToolLink`, a fixed address like the commands): it is the main way in, since Homebrew is not assumed to be there, and the command is for who has it.
Its detail also says "With nvm: nvm install 22" for who manages Node.js that way, which Open in Terminal runs in the person's own login shell too.
Carrier installs and signs in to nothing itself.
Open in Terminal writes a one-use `.command` file in the temporary folder (mode 0700, an unpredictable name, created exclusively) and opens it with Terminal, so the person sees what it does and types a password there when it asks for one (`onboardingInTerminal`, `openScript` of Continue in Terminal).
The script removes itself first, then runs the command in an interactive login shell, so it has the person's own `PATH`.
There is no AppleScript, so no Automation permission is asked.
When Terminal cannot be opened the row says so.

The person installs and signs in somewhere else, so the step looks again in two ways:
- **Check again**, under the programs, asks every probe.
- Each time Carrier comes to the front (`NSApplication.didBecomeActiveNotification`) it does the same.

A look in progress is replaced by a newer one, whose answers are the only ones kept, and the rows keep their last answer meanwhile, so nothing flickers when Carrier comes forward.
The watch runs only while the flow is on screen in an open window (`OnboardingPresenter.windowDidOpen`, `windowDidClose`): finishing or skipping stops it, and so does closing the window; showing the flow again or opening the window on it starts it again, with one look and one watch.

### 4. System permissions

Five permissions in two groups, all optional: the step says they can be changed later in Settings.
`PermissionsStatus` reads them when the step opens, after a button (at once and again after 1.5 seconds, since macOS takes a moment) and each time Carrier comes to the front.

**For Carrier** does what Settings › Permissions does (`onboardingOffer`):
- **Microphone**: Allowed, Allow (macOS shows its own question the first time) or Open System Settings once it was denied.
- **Accessibility**: Allowed or Open System Settings; macOS has no "not asked yet" for it.
- **Notifications**: a spinner until macOS has answered, then Allowed, Allow (it sends the first notification, which is what asks) or Open System Settings; a build that is not an app has nothing to offer.

**For your agents, not Carrier** are Full Disk Access and Screen & System Audio Recording.
They are for what an agent does on the Mac (reading a protected folder, taking a screenshot), and nothing in Carrier stops working without them, so they never count as attention in Settings' sidebar (`permissionsNeedingAttention` does not know them).
Neither is asked for: no prompt shows and nothing is requested, the row only opens its pane of System Settings.
macOS has no API that grants either from here.

- **Screen Recording** is `CGPreflightScreenCaptureAccess`: true or false, with no prompt, and no "not asked yet" (it is false until allowed).
  macOS can keep the old answer until the app is opened again, since it reads the permission when the process starts.
- **Full Disk Access** has no API to ask, so it is a probe (`AgentPermissionProbes.fullDiskAccess`): the app opens read-only something macOS keeps behind it that a Mac has, Safari's folder (`~/Library/Safari`) and then the system's TCC database.
  An open that is refused (`EPERM`, `EACCES`) is not allowed, and an open that works is allowed; a file that is not there or any other failure says nothing and the next file is tried.
  With none that answers (Safari never opened and the database moved) the answer is unknown, never a guess.

The answer is `allowed`, `notAllowed` or `unknown` (`AgentPermission`).
Here `allowed` shows the green Allowed, and the other two show Open System Settings.

**What these two answers are worth is limited.**
Both are about `Carrier.app`, the process that asks.
An agent has them only when the app that is responsible for its process has them, which depends on who started it: an agent started from Terminal is Terminal's, whatever Carrier has.
So a green chip here says what Carrier itself has and is the best this app can tell, not a promise about every agent.
This has not been tried with a real build, so a person whose agent still cannot read a folder has to look at which app started it.

### 5. All set

The title and the line follow what steps 3 found (`onboardingMissing`): Node.js (22 or newer), git and at least one agent ready is **You're all set**, with "Here is how it fits together."
Otherwise it is **Almost there**, and the line names what to install ("Install git and an agent to start a session", the names joined by the language's own list, `onboardingDoneLead`) and says the guide can be reopened from the menu.
Starting a session is what needs all three; the `gh` row never counts.
`gh` is optional and is never asked, and a server that did not answer counts as no agent ready.

Both come with the same content: a diagram of the Carrier app, the server on this Mac, an optional server on another Mac and the agents on each, and two lines: sessions outlive the app (close it and the server keeps them going), and more servers can be added later in Settings › Remote Hosts.
Start using Carrier is always enabled, so a person who is missing something goes on.

## Where it lands

- **The first run** (the flow opened by itself, or by `--onboarding`): finishing selects New session, as ⌘N does, and before the panel is drawn again, so the draft takes its host from the place the window was at.
- **A reopening**: finishing leaves the selection exactly where it was.
  That includes the reopening in the same launch as a first run: only the flow that opened by itself lands on New session.

## Reopening it

- **Welcome to Carrier…** in the Carrier menu, after Check for Updates….
- **Settings › About**, the row "Get Started with Carrier" (the id `welcome`, found by Settings' search) with Open.

Both call `WindowController.showOnboarding()`, which opens the window when it is closed and shows the flow over whatever it was on.
Asking while it is already on screen changes nothing.
It is the same view, with the same preferences and probes; after the flow ended it shows from step 1 again.

### Closing the window mid-flow

The red button closes the window and nothing else: the flow is still the window's content, `onboarding.started` stays on, and nothing is marked completed or skipped.
The window's view is kept for the life of the app, so opening the window again (the Dock, the menu bar, a notification) shows the flow at the step it was left on, with the choices made in Look kept.
That step is not rebuilt, and the probes stop at the close and start again at the opening.
Quitting from there is the same as quitting mid-flow: the next launch shows it again from step 1.

## Motion between steps

A move slides the new step in from the side it came from while the old one fades out (`OnboardingStepMotion`):
- the one that leaves fades, blurs and shifts 28 points toward the side it exits in 0.16 s;
- the one that comes in starts 0.12 s later, slides 56 points in and sharpens in 0.42 s;
- the blocks of a step rise one after another, 45 ms apart (`onboardingRise`);
- the step the flow opens on is just there, with no motion;
- with Reduce Motion it is a crossfade, with no shift, no blur and no rise.

One move is taken at a time: a press while the last move is still sliding (280 ms) does nothing.

## The --onboarding flag

`--onboarding` shows the flow when the window opens, whatever the defaults say, and combines with `--fixture` and `--selftest` ([macos README](../../macos/README.md)).
Without it those two and `--smoke-window` treat the flow as seen.
In a scripted run nothing is written, including by finishing it; in a real run with `--onboarding`, finishing marks it completed like any other.
`--selftest` has three steps for it: `onboarding at launch` (shown only with the flag), `show onboarding` (what the menu does) and `skip onboarding` (what Skip for now does), each answering `onboarding shown` or `onboarding hidden`.

## Where it lives in the code

The views are `Carrier/Features/Onboarding/` (one file per step, `OnboardingView` for the column and the moves, `OnboardingMotion`, and the three pieces only the flow draws: `OnboardingSchemeCards`, `OnboardingThemeStrip` and the diagram), `Carrier/App/OnboardingPresenter.swift` and `WindowRootView.swift`.
What is decided is in `CarrierCore/Onboarding/` and takes no machine: the launch rule and the permission offers, the rows and their words (`OnboardingToolWords`, in both languages), the commands, the parsers of what Node.js, git and `gh` print, the script of Open in Terminal.
`Carrier/Platform/ProgramProbe.swift` and `AgentPermissionProbes.swift` are what touch the machine.

The seams for tests:
- `onboardingLaunch(completed:started:usedBefore:forced:scripted:)` is pure (reached through `OnboardingPresenterTests`), and `OnboardingPresenter` takes its preferences, `persists` and a log (`OnboardingPresenterTests`, on a throwaway defaults domain).
- `OnboardingToolProbes` is what `OnboardingTools` asks of the machine (start the server, the providers, Node.js, git, `gh`); `SystemOnboardingToolProbes` is the app's and tests give fakes (`CarrierTests/Features/Onboarding/OnboardingToolsTests`, which checks that the programs answer before the server, a newer look replacing an older one and the watch on Carrier coming forward).
- `onboardingToolRows` takes facts and returns rows, so every state is tested without a process (`CarrierCoreTests/Onboarding`).
- `ProgramProbe` takes the environment, `AgentPermissionProbes` takes the preflight and the list of files, and `fullDiskAccess(openErrno:)` is pure (`AgentPermissionProbesTests`).
- `onboardingInTerminal` takes the `TerminalOpener` and the folder (`OnboardingTerminalTests`).

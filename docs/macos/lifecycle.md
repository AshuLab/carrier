# Starting Carrier and the sessions service

How the app starts the engine and the sessions service, and replaces them when `carrier` is newer.
How the app finds `carrier`, the `PATH` and, for a script, `node` is on the [Server page](settings-server.md#what-the-app-chooses).

## Which `carrier` runs, and under which `node`

`carrierPath` looks in this order and takes the first that is there: the "use this carrier" value the person chose, **the engine inside the app**, then Homebrew's.
The engine inside the app is one executable, `Contents/Resources/engine/carrier` (`embeddedCarrierPath`, given `Bundle.main.resourceURL` by `SetupController.bundledCarrier`, and nil when the file is not there, so a dev build made without it falls through to Homebrew's).
`build-app.sh` puts it there for every release build, and for a dev build only with `CARRIER_EMBED_ENGINE=1`; `scripts/build-engine-aot.sh` compiles it with Bun and it brings its own runtime.
`carrierProgram` runs it as it is, with no `node` to find, check or pass on (only a `.ts` or `.js` carrier, `carrierNeedsNode`, gets one), so the person needs no Node.js for Carrier: the first-run flow does not ask for it, and Settings › Server › Programs does not list it.
Node.js is only what runs a `carrier` the person chose that is a `.ts` or `.js` file ("Use another…", the developer's own checkout): then every start runs it as `node <carrier> …` with the `node` the app found (`carrierNeedsNode`, `carrierProgram`): the engine, the sessions service, `carrier config` and `carrier server` all do.
The same `node`, first on the `PATH` the engine gets (`enginePath`), also serves an agent the person installed with npm.
Homebrew's `carrier` is a script whose shebang finds its `node` on that `PATH` (the formula depends on it), so the app passes none to it.
`CarrierSource` says which of the three it is (`carrierSource`, `SetupController.source`): `own`, `embedded` or `homebrew`.

The engine inside the app is the app's own version, so it is never upgraded by itself:
- the `brew upgrade` of an older Homebrew `carrier` (`replaceIfOlder`, `homebrews`) runs only when Homebrew's is the one in use; with the engine inside the app the About page's Engine row says it comes with the app and updates with it (`EngineUpdateState.inApp`);
- the comparison of the host's and the engine's version with the one `carrier --version` prints stays for all three, which is what restarts a host or an engine that is still the old app's after the app updated (below).

A `carrier` that is a script needs Node.js 22 or newer (`nodeMinimumMajor`, the engine's `engines`).
Before it spawns, `CarrierLauncher` runs `node --version` of the node the app found (`StartCommand.node`, set only for a `.ts` or `.js` carrier: nil for the engine inside the app and for Homebrew's, both executables) and, when it is older, does not start the engine or the sessions service: the alert says "Carrier needs Node.js 22 or newer, and the node the app found is 20.11.1 (/path/to/node)", and the log has the same line.
A `node` that does not answer or prints something else is left to the start, which says what went wrong.
Settings › Server › Programs shows a `node` row only for such a script, and it says "Carrier needs Node.js 22 or newer" under a version that is older.

## Start Carrier

### The engine

Start Carrier (the menu item, and a button in the window while Carrier is stopped) runs `carrier` (`node <carrier>` for a `.ts` or `.js` script, the developer's "Use another…") with that `PATH` and `CARRIER_HOME=<folder>` (the engine finds its config, state and logs from the folder, so there is no config path to pass), in its own session (`posix_spawn` with `POSIX_SPAWN_SETSID`, so quitting the app leaves Carrier running), stdin from `/dev/null` and stdout and stderr in `<folder>/engine/logs/app-start.log`, which it creates (with mode 0700) when missing.
It is never started on its own when the app opens, unless the person turned on "Start Carrier when the app opens" under Starting and stopping on the Server page (user default `engine.startOnOpen`, off by default): then, at the first state the engine link delivers after launch, the app starts Carrier once when that state is stopped and Start Carrier is enabled (so never while the engine is not configured), never under `--fixture` nor when an [address](fleet-activity.md#its-addresses) launched the app (`shouldStartOnOpen`; the wiring in `AppDelegate` has no automated test, as it would start the real Carrier).
Whether Carrier is set up is the server's word, not a file the app looks at: `StartController` asks This Mac's sessions service for `getEngineConfig` and takes `exists` (`EngineConfigStore.configExists`).
It asks before a start, when the app opens, when it comes forward and after every save of Settings, and the menu and the window use the last answer; there is no poll of the disk.
While the sessions service does not answer, the app keeps the last answer for this one fact, so Start Carrier is not turned off by a service that is only starting.
A server with no `engine.json` leaves Start Carrier (Start Fleet on screen) off and the pages say Fleet is not set up there, with its [setup](fleet.md#the-setup-wizard) one click away; the setup makes the file and starts nothing.
When the control socket answers within 15 seconds the state becomes running (the next connect attempt shows it, within 3 seconds; the socket answers while the engine still recovers the epics that were running, and the panel says `starting` until then); when the process exits first, or 15 seconds pass without the socket, an alert shows the end of `app-start.log`.
When the process exits with `spawn <tool> ENOENT` in that log (a folder added to the shell's PATH after the app saved it), the app reads the PATH from the shell once more and starts again if it changed; if the tool is still not found, or the shell does not answer, the alert says so after its first line.
The sessions service is not retried: it does not exit for a missing tool.
A second press while it starts does nothing.
The self-test only checks the start (what it would run), as it does for Stop.

### The sessions service

The sessions service does not need the engine, so the app starts it on its own terms.
Every time the app opens, once the settings are known (and again when the Settings window closes), it looks at the host's socket, `<folder>/sessions/state/sessions.sock`, and starts the host when nothing answers, not only when a session is created: the host runs no agent until a session exists, and the sessions in the sidebar are what it holds.
That start at open is the preference "Start this Mac's server when the app opens" (`server.startOnOpen`, on by default, Starting and stopping on the Server page; `sessionsHostAtOpen(startAllowed:)`): when it is off, the app only looks, and the host starts when a session is started on This Mac or Start on the Server page is pressed (`ensureRunning`, `startThisMac`).
It is not "Start Carrier when the app opens" (`engine.startOnOpen`, the engine, off by default): they are two switches about two programs.
The [first-run flow](onboarding.md#2-agent) makes the same check when it opens (`checkWithoutAlerts`, so the same switch and no alert at all, whether a tool is missing or the start fails) to ask the server which agents are installed, and reads the server as unavailable when it does not answer.
`<folder>` is the Carrier folder: `CARRIER_HOME` from the app's own environment, else `~/.carrier`.
The host needs `carrier`, found as above (and a `node` of 22 or newer whenever it is a script, which the engine inside the app is not), and nothing else: no config path, no engine config.
It runs `carrier sessions-host` (`node <carrier> sessions-host` for a script) with the same `PATH` and `CARRIER_HOME=<folder>`, in its own session, stdin from `/dev/null`, output in `<folder>/sessions/logs/app-start.log` (the `sessions/` folder with mode 0700), waits 15 seconds for the socket and shows an alert with the end of the log when the process exits first or the socket does not come; a `sessions.json` the host refuses (see [configuration](../configuration.md#sessions-configuration)) is shown that way, with the host's message naming the key.
A second request while it starts does nothing, and under `--fixture` it never starts (the fake host answers).
Because the folder comes from the app's environment, a build run from a terminal with `CARRIER_HOME=/tmp/scratch` starts its host in the scratch folder and never touches the real sessions in `~/.carrier` (the guide is in the [README](../../CONTRIBUTING.md#developing-against-a-throwaway-folder)).

When `carrier` is missing (an app with no engine inside, as a dev build is, and no Homebrew one), or `node` is (only a chosen script needs it), the app opens with no alert.
The Sessions section of the sidebar and the Sessions home say what is missing ("The sessions service cannot start", "The app did not find carrier. This app has no engine inside and Homebrew has none either: run brew install ashulab/tap/carrier in Terminal." or "The app did not find node. Install Node.js 22 or newer from nodejs.org, then press Detect on the Server page in Settings.") until the app finds it; coming back from Terminal (the app becoming active) looks for `carrier` on the disk again and starts the host, with no restart.
Creating a session while it is missing keeps the alert, which says the same as the notice, because there the person asked for something that cannot happen.

### Version checks and replacement

When a host answers, the app asks the `carrier` in use for its version (`carrier --version`) once per launch, and not again while the Homebrew `carrier` file is the same one (`programStamp`: its path through the links, modification date and size, kept in the app's defaults with the version it printed), and compares it with the version in the host's hello (`CarrierCore/Lifecycle/HostReplacement.swift`, `hostReplacement`).
If the host is older, no session is working or waiting for an approval and the sessions could be listed, the app stops it, waits up to 15 seconds for its socket to go and starts the installed one.
If a session is working or waiting, it leaves the host running and the Sessions section, the Sessions home and every page of Settings say "The sessions service is older than Carrier", to restart it when the session finishes, because stopping a host closes its agents' processes and the work in them.
A version that cannot be read on either side leaves the host alone and writes why to the app's stderr.
A build under development keeps the same version, so there the host is restarted by hand (`carrier chat --stop`).

The engine gets the same comparison (`engineReplacement`, and the sequence `replaceEngine` in `CarrierCore/Lifecycle/EngineReplacement.swift`), right after the host, with the version read after any Homebrew upgrade.
It is replaced only if it was running: a stopped engine stays stopped.
With no execution in flight (the snapshot's `sessions`) the app stops it, waits for its socket to go and starts the installed `carrier` with the Start Carrier path (a failed start keeps its alert).
An engine that is stopping when its agents finish is neither paused nor replaced: the app waits, and once it exits it stays stopped.
With executions in flight the app pauses intake, reads the snapshot every 5 seconds without blocking, and replaces the engine when the last one ends; intake the person had paused is paused again on the new engine, intake the person resumes during the wait is left resumed, and an engine that stops answering ends the wait.
Known edges: an execution that starts between the last read and the stop is closed with the engine, and an app that quits during the wait leaves intake paused (the next launch reads that as the person's).

## The Fleet home while the engine starts, stops and is off

The [block of controls](../ui.md) is the first thing on the Fleet home in every state (`fleetControl`, `CarrierCore/Fleet/FleetControl.swift`, `FleetControlTests`): Running, Idle, Paused, Starting, Stopping, Stopped, Problem, and a start that failed.
Paused has only Stop and Resume.
Stop does what the menu's Stop does.

### Stop when the agents finish

With agents working, every Stop asks ([ui](../ui.md)): When they finish (the default), Stop now or Cancel.
An engine that does not say which agents are working asks while an epic is running, with no number.
When they finish sends `stopWhenFinished`: each agent ends the step it is in, not the whole epic, and then the engine stops, whether the app is open or not.
With nobody working it stops at once, as it does with "Ask before stopping Fleet" off, and an engine without the `stopWhenFinished` capability is asked the old Stop question.
While the snapshot says `stopping` the block, the sidebar's badge and the menu bar say so and offer Keep running (`keepRunning`) and Stop now.
In the block Keep running is the primary one, and the sidebar's row has no play or pause.
Nothing that starts work is offered or promised meanwhile: no Check now, Pause or Resume, no Resume on an epic, and the free slot, the queue and each epic's current step say that nothing new starts.
The answer box stays; an engine that is stopping refuses the answer, so the box keeps the draft and says why.
The stop that ends the wait raises no "Fleet stopped" notification, and the Fleet home shows the kept snapshot.
The engine does not say why it went away, so a crash during the wait is silent too.
A Keep running that is refused, or whose reply is lost, shows an alert, and a stop that follows it is notified.
The queue is headed "Waits until you start" meanwhile.
Tested in `StoppingTests` and `MainMenuShortcutsTests`.
The setup page and the page of a file that does not load keep the block while the engine still runs.
While no engine answers, the home's subtitle counts the repositories of `engine.json`.

A start is from the spawn until the socket answers.
Under the block are the steps the app can see (`fleetStartSteps`): programs, Fleet opening, what was left halfway and looking for new work.
The first says only that the app found what it runs: it does not check the accounts before a start.
The sidebar's badge says Starting or Could not start, as the block does.
Cancel ends the process that start spawned, and only that one.
A second press does nothing from the first one on.
A start that fails marks its step with the last line of `app-start.log` and offers Retry, with the end of the log under the steps when it has more than that line.
With something missing, a failed start shows what is missing and the way to Settings.
A running engine that is heard, however it was started, clears the failure.
A start from the block says it there; one from the menu, or at open, still shows the alert.

The app keeps the engine's last snapshot in `<folder>/app/state/fleet-snapshot.json` (`SnapshotKeeper`, `KeptSnapshotTests`), readable by this account only and replaced in one step.
It holds only what is drawn while the engine is off: no session, no engine or repository facts, no error or blocker text, and no last activity of a running epic.
It is written when something in it changes, and once a minute when only the clock moved.
It is not shown when it cannot be decoded, is of another format or was written for another Carrier folder.
While the engine is stopped the window draws it: the sidebar's rows dimmed and still, "Left halfway" with the epics that were running or waiting for their quota, what needs the person and what is ready, and each epic's timeline with its current step halfway and its agent "cut".
Nothing of an epic left halfway has an age or a step time: not its sidebar row, its card or its timeline.
Before the app has heard from the engine it draws neither, so a launch over a running engine never reads as stopped.
Nothing drawn from it offers Resume, Check now, Pause or Stop, and a live snapshot always replaces it.
An epic that needs the person says to start Fleet to answer or resume it.
The finished steps of an epic's timeline come from the `sessions` and `epic` replies, which are not kept: after the app opens again it has the current step and what is to come.

## The buttons of Your turn

An epic of the Fleet home's Your turn that asks something has one button that opens it there: Answer for a question, Decide for a disagreement (for these two the box takes the keyboard) and Choose for its quota.
A row opens its epic, so any other stop and one ready for test have no button; neither has a stopped epic with an engine that does not list `resumeWithAnswer`, or while Fleet is stopped (`CarrierCore/Epics/YourTurn.swift`, `YourTurnTests`).
The issue and the pull request stay on the epic's page.

## Where it lives in the code

Where `carrier` is, which one it is and the engine inside the app are `CarrierCore/Lifecycle/SetupDetection.swift` (`carrierPath`, `embeddedCarrierPath`, `carrierSource`; `SetupDetectionTests`, pure, the embedded path is given), and the Node.js version a script needs is `NodeVersion.swift` (`parseNodeVersion`, `NodeVersionTests`: `v22.0.0`, `v21.9.0`, `v26.12.0` and what is not a version); the refusal of an old node is `CarrierLauncher` (`CarrierLauncherTests`).
The decision and command line are in `CarrierCore/Lifecycle/StartCarrier.swift`; the sessions service's, with its notice, in `StartSessionsHost.swift`. The start itself (one at a time, the `configExists` the caller gives it, the wait for the socket or the exit, the retry when a tool is not found, the log's tail) is `CarrierStart` and `CarrierLauncher` (`CarrierLauncherTests`, fake `ProcessRunner` and `HostSocket`); `Carrier/Platform/SystemProcessRunner.swift` does the spawn, and the alert stays in `StartController`. `Carrier/Features/Lifecycle/SessionsHostStarter.swift` reuses the launcher and shows its alert. Tested on a real socket with a scripted engine (`EngineReplacementTests`).
`CarrierCore/Connection/EngineLink.swift` reads the engine ([how](app-shell.md#how-the-app-reads-the-engine); `EngineLinkTests`).

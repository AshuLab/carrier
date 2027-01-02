# Fleet

What the app shows of Fleet, the epic automation (the engine), and how it sets Fleet up when there is no `engine.json`: the words, the states and the setup wizard.
The name and the decision to make the file through the host are [ADR 0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md); nothing in code is renamed, so the sockets, `engine.json` and `carrier start` keep saying engine.
Where the pages are: [Settings](settings.md) (the Fleet group: Watching, Roles, Identities, Behavior; [settings-carrier](settings-carrier.md)); its epics and their agents' sessions are in [epics](epics.md); starting it is in [lifecycle](lifecycle.md#start-carrier).

## Where it stands

`FleetState` (`CarrierCore/Fleet/FleetState.swift`, `FleetStateTests`) is the one answer for the sidebar row, the Fleet home and the Start Fleet item, from what the app knows of `engine.json` (`getEngineConfig`) and of the engine:

- Not set up: the host answered that there is no file. The detail pane is the setup wizard.
- Invalid: a file the engine would not load. Fleet keeps the last good settings and the page says why.
- Stopped, with something in the way (no GitHub identity, no repository, `carrier` missing, or the `node` a script `carrier` needs) or ready to start.
- Running: the engine answers with no problem.
- Attention: the engine answers with a problem, or the app cannot read what it says.

Only a ready, stopped Fleet can be started (`canStart`).
While the host does not answer, the app keeps what it knew about the file (`configExisted`), so a host that is only starting does not turn into "not set up".
The sidebar's row says one word, the [Fleet badge](../glossary/orchestration.md); a host with no file says Stopped.

## Not set up

With no `engine.json`:

- The Fleet home is the setup wizard.
- Each page of the Fleet group of Settings (Watching, Roles, Identities, Behavior) says "Fleet isn't set up. Set it up to change these settings." with the button "Set up Fleet", which opens the wizard. What the rows show meanwhile (the engine's defaults the host sent) is as [Settings](settings.md#what-the-pages-read) says.
- Start Fleet is off, as before.

When the host does not answer, the pages say the sessions service is not answering, as every page of Settings does, and not that Fleet is not set up.

## The setup wizard

Fleet setup makes `engine.json` and starts nothing.
It reads what the host has to offer (`FleetFacts`: the `gh` login and the Agent Forge bots from `getEngineSetup`, the ready accounts from `providers`, the projects with a GitHub origin from `listProjects`, whether the file is there from `getEngineConfig`) and sends one `createEngineConfig` at the end.
Its steps (`FleetSetupFlow`, `FleetSetupFlowTests`) follow the first-run flow's shape, with "Step 2 of 5" under each:

1. **Identity on GitHub**: Me (posts under your `gh` login; says "Needs a gh login first" when there is none) or Bots (posts as bots, so reviews can approve). It opens on Bots when the registry has a bot, else on Me. The choice is only a way of filling the next steps: the file holds an identity per role, not a mode.
2. **Identity per role** (Bots only): the Author's and the Reviewer's identity among the registry's bots and the person's login, and the card "Create your bots" (whether `agent-forge` is installed, how many bots were found, Create in Terminal, the GitHub App guide and Refresh). One bot is enough, for the Reviewer. With one identity for both roles the Reviewer can only comment, and the step says so.
3. **Provider per role**: the account of `providers.json` that runs each role, among the ready ones; with one, every role has it; with none, the step says so and offers Open Providers, and Finish is off. The Lead reviewer is an optional switch, off by default, with its own provider and, in Bots mode, its own identity; in Me mode it signs as the Author and can only comment.
4. **Repositories**: the projects of the host with a GitHub origin, with a search, none chosen by default, at most 500.
5. **Summary**: the choices in four rows (identity, providers, the Lead reviewer when there is one, repositories) and what is still missing for Fleet to start.

Identities, accounts and the default of each step are one rule (`FleetDraft.defaults`, `apple/Tests/Fixtures/fleet-defaults.json`, the same fixture the host's tests read): each role takes the first account it is offered that the role before it did not take, so two roles differ when they can.
The models and the effort are not asked: the host starts each role as `carrier init` does.
Me mode has four steps and Bots five, so choosing Bots on the first step adds the second, and the mode can only be changed on the first step.

From the second step, "Skip the rest" saves the choices made and the defaults for the steps left; on the last, Finish does the same.
Both are off while a role has no ready account (`canFinish`): the host would refuse the file.
A missing identity or repository does not stop the file: it is made, and the summary and the Fleet home say what is still to do (`FleetMissing`).

## After Finish

`createFleetConfig` (`CarrierCore/Fleet/FleetCreate.swift`, `FleetCreateTests`) turns the host's answer into one of five outcomes:

- Created: the file is there and Fleet is stopped. Starting it is the person's switch. The request still asks a running engine to reload, as every write does.
- Already set up: `config.problem` with path `(file)` and problem `alreadySetUp`. Someone made the file (`carrier init`, another app, by hand) while the wizard was open; the host did not touch it, and the wizard gives way to the pages, which read the file as it is. Nothing is written twice and nothing is lost.
- Refused: the host names a key path and a kind (`repos[0]`/`notAProject`, `agents.author.provider`/`invalid`, `agents.author.model`/`empty`), nothing was written, and the wizard says it in words.
- Older host: `request.invalid`. A sessions service older than the app, which a working session keeps alive ([lifecycle](lifecycle.md#version-checks-and-replacement)), does not know the request. The wizard shows the restart notice of Settings (`sessionsHostRestartNotice`: the sessions service is older than Carrier, restart it when the session finishes) and keeps the choices; it does not write the file itself.
- Failed: the host did not answer or took too long, in words, with the choices kept to try again. Anything else goes to the log.

When This Mac's host does not answer, the request goes through `carrier config`, as every write of a config file does ([settings](settings.md)).
A host that is not This Mac's is never set up from here: the Fleet pages are This Mac's server's ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).

## Where it stands, stopped

A stopped Fleet with a file shows the [block of controls](lifecycle.md#the-fleet-home-while-the-engine-starts-stops-and-is-off) with Start, and under it what the kept snapshot left halfway and what waits for the person.
While something is missing (a program, a GitHub identity, a repository) the block says what, its button opens the Settings page that fixes it and Start is off.
A file the engine cannot load says "Fleet can't read its settings" and that it keeps the last good ones.
An engine with a problem says it in the block.

## The Fleet activity

On macOS 27.3 or later the step of this Mac's epic under way shows as a Live Activity, in the Dynamic Island or in the menu bar of a Mac without one, while Carrier is behind other windows ([spec](../specs/fleet-live-activity.md)).
With several it is one: first an epic that needs the person, then one that failed, then whichever changed last (its step, its round or its slices, stopped on its quota or became ready).
The engine does not say which changed last, so the app compares each of its news with the one before; of the first news it is the epic that entered its step last.
Two that change in the same news go by the time the engine gives their step, and with the same time by their name, so the answer is steady.
A break with the engine changes nothing of this, and slices that an engine just started has not read yet are no change.

What it shows, in the words of the epic's timeline:

| Moment | Closed, beside the mark | Beside another app's activity | Open |
| --- | --- | --- | --- |
| Triage, Refine | the step | the mark and the step's symbol | what is being done |
| Build | the step, with the slices when there are ("Build 3/5") | the slices alone ("3/5"), or the mark and the symbol | the same |
| Review, a fix, the final review | the step, with the review's number ("Review 2") | the mark and the step's symbol | the same |
| An agent asks | Needs you, amber | the mark and a triangle | the question in the place of the title, and who asks it |
| The reviewer and the builder disagree, or a quota stop that waits for the person's choice | Needs you, amber | the mark and a triangle | what happened |
| Stopped on an error | Failed, red | the mark and an octagon | the cause and how to fix it, as the epic's page says them |
| Ready for test | Ready, green | the mark and a seal | the pull request that waits for the test |
| No quota, and it goes on by itself | the time it goes on, or its date when that is a day away or more, or "No quota" once that time has passed or while Fleet is paused; grey | the mark and an hourglass | no quota, and when it goes on |

Open, it also has the repository and the epic's title, which is cut when it is too long for the system; closed it names neither.
With several, closed has their count beside the mark ("3", then the step of the one that leads), and the narrow form is the one of that epic, with no count.
The count is of every epic the activity could show: the ones that run, wait or are ready, and the ones that need the person or failed while their hour lasts.
Open, they are a list in the same order: the count in the place of the repository, then a row for each with its title, cut when long, and its step, whole; three at most, and "… and 2 more".
When the one that leads has a button, its words and the button take the place of the list: the first row names its repository instead of the count, as with one epic, since a question does not say whose it is, its step is beside the camera, and the others are only counted, "… and 2 more" under its words.
Each state has a symbol of its own, so the colour is never the only clue, whatever "Tell states apart by shape" says.
A retry that Fleet makes by itself is still the step it retries.

Open, one epic that runs has its steps in a bar under its words, with no names, since the first row says the one it is in:

- The done ones are green, the current one is wider and purple, and the ones to come are grey. In Build the current one is cut in its slices, the done ones full.
- They are the steps of the epic's timeline, as far as the engine's news say: Triage and Refine only while the epic is in them, each review it had, one more after a fix that answers changes while the limit allows it, the final review only with a lead reviewer, and Ready for test at the end.
- A single issue has no slices, and more slices than can be told apart are one piece, filled as far as they are done.
- With "Tell states apart by shape", or the system's "Differentiate without colour", the steps to come and the slices that are not done are outlines.
- The time in the step is at the end of the title's row, under the name of the step. macOS counts it from the moment the engine gives for the step, so the app sends nothing for it; a retry that begins the step again begins its time too.

An epic that has a button or waits for its quota, and a list, have no bar and no time.

VoiceOver says the epic, its step and how much is done ("One-step checkout, Review 1, 1 of 3 steps done"), in the open view, in each row of the list and in the closed and narrow forms; on the screen these two still name no epic.
Of an epic that asks it says the epic's own title and its step, and the question only in the open view.

Open, an epic that needs the person, failed or is ready has a button under its words, in its colour:

| Moment | Button | Opens |
| --- | --- | --- |
| An agent or the triage asks | Answer in Carrier | the epic |
| Any other Needs you, and Failed | Open in Carrier | the epic |
| Ready for test | Open the pull request | the pull request, in the browser |
| Ready for test, with no pull request | Open in Carrier | the epic |

With the button the words take three lines at most, a question two of them and how many more there are the last one, so the view stays under the 160 points that macOS gives.
A click anywhere else in the activity opens the epic it shows, or Fleet's home when more than one epic is in it.
The window comes back closed, minimized, hidden or on another page.
Nothing is answered, resumed or cancelled from the activity.

When an epic comes to need the person or fails, macOS opens the activity by itself for some seconds, once for each stop: not for a stop from before the app opened, nor again after a break with the engine or for other news of the same stop.
It opens on the epic that is shown first, so a stop that comes behind another only updates it, and opens it if it comes to be the first.
macOS opens it only with an alert, and plays its own tone with it, besides the sound of the notification: a silent one is not possible ([what was tried](../research/mac-live-activity-spike.md#also-seen)).

When it is there:

- It starts with the first epic under way, is told of a change only when what it shows differs, and ends after the last. A queue with nothing running shows nothing.
- An epic that needs the person or failed leaves an hour after it stopped, also when it had stopped before the app opened, and one that is ready after five minutes; the next one under way takes its place.
  The hour of a quota stop that waited by itself and then needs the person counts from the moment the app hears of that change, which is a stop of its own; if the app was not open, from the first stop.
  The change counts once it has held for 45 seconds, and until then the epic is still shown as waiting: one resumed by hand loses its time at once too, and runs up to half a minute later.
  None of this needs news from the engine or a window, and an hour that passed while the Mac slept ends when it wakes.
- macOS lets it start only while a window of Carrier is on screen, covered by others or not. With the window closed or minimized, Carrier hidden or the screen locked, it starts when a window is next on screen; that is not an error and nothing is tried on a timer. macOS learns of a window a moment after the app opens it, so each change of the windows is looked at twice, the second time a second later. Once started it needs no window.
- Quitting Carrier ends it at once, and so does stopping Fleet from the app, now or when its agents finish. While that stop waits for an agent at work, a silence of the engine is a break like any other.
- When the engine falls silent for any other reason (a lost connection, `carrier restart`, an update of the app), it stays as it was for 60 seconds from the first silence, and ends only if no news came by then. An engine that is back with an epic under way goes on with the same activity, which matters with the window closed: macOS would refuse another.
- One left by a Carrier that died is ended by the next launch, and macOS marks it old, which draws it grey, four hours after the last change.
- One the system ends (it gives an activity eight hours) is replaced by the same rule; one the person takes away stays away until the engine says that nothing is under way, also across a silence.
- The switch "Live Activity" of Settings › Notifications (`notify.fleetActivity`, on by default) turns it off, which ends it at once; on again, it starts by the same rule as any other, also after the person took it away. Before macOS 27.3 there is no such row, on the page or in the search.
- When the person does not allow Carrier's activities in the system's settings, the log says it once and nothing is tried until macOS says that they do; then it starts by the same rule.

### Its addresses

The button and the click open an address that the app answers to:

- `<scheme>://epic/<owner>/<repository>/<issue>`: that epic.
- `<scheme>://pull/<owner>/<repository>/<issue>`: the pull request of that epic, in the browser.
- `<scheme>://fleet`: Fleet's home.

The scheme is the app's bundle id (`dev.ashulab.carrier`, and `dev.ashulab.carrier.dev` for Carrier Dev), so one never opens the other's; the server code an iPhone scans is a `carrier:` link, which the Mac app does not take.
Any web page or app can open an address, so what comes in one is not trusted: it is read whole or not at all, and it can only choose what is on screen.
One that is malformed, or names an epic the app does not list, only opens the window.
The web address of a pull request is made of the repository and the number the engine said, never of the address, and is GitHub's.
An address that opens the app waits for the first news of the engine, which says which epics there are.
An address never starts Fleet: when one launches the app, a valid one or not, "Start Fleet when the app opens" does nothing in that launch, and the person can still start it by hand (`shouldStartOnOpen`).
The rest of what the app does when it opens goes on as in any launch, since the address has no say in it: it starts the sessions service, asks an agent nothing is kept of for its models, looks for updates and brings an older Homebrew `carrier` up to date.
Nothing remembers an address: each time one is opened, its page comes back to the front, also when the same one is repeated.

## Where it lives in the code

- `CarrierCore/Fleet/`: `FleetState` (the sidebar row, the Start item), `FleetSetupFlow` (steps), `FleetDraft` (choices, defaults, the request), `FleetFacts` (what `getEngineSetup` says), `FleetSetupText` (the words each step shows), `FleetCreate` (what Finish came to). Pure values, tested in `apple/Tests/CarrierCoreTests/Fleet/`.
- `Carrier/Features/Fleet/`: `FleetSetupView` holds the flow and the draft; `FleetModel` reads the facts; one view per step (`Fleet*Step`), `FleetSetupParts` and `FleetNotices` the shared pieces, from the Onboarding's.
- The sidebar row is `CarrierRow`, the detail pane `PanelView` and `FleetHomeView`, the Start item `MenuControls`; the Settings empty state is in `SettingsPages`.
- The Fleet activity: `FleetActivity` says what shows from a snapshot, a time and what was heard before (`FleetActivityPast`), `FleetActivityKeeper` starts, updates and ends it over the port `CarrierCore/Platform/FleetActivitySystem.swift` (`FleetActivityTests`, `FleetActivityKeeperTests` with a fake). `SystemFleetActivity` is the port over ActivityKit and `FleetActivityKeeper+App` follows the windows and the switch, both in `Carrier/Platform/`; the views are `CarrierUI/Epics/FleetActivityViews.swift`, put in place by the extension (`macos/Sources/FleetActivity`). `FleetAddress` is the addresses and `fleetDestination` where each leads (`FleetAddressTests`, most of it what is refused); `FleetAddressOpener` in `Carrier/App/` goes there, and `build-app.sh` declares the scheme. `AppDelegate` feeds it the engine's states.
- The host side: `createEngineConfig` and `getEngineSetup` in `src/sessions/engine-requests.ts`, the file in `src/config/engine-create.ts` ([ADR 0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)).

## Testing it

`--fixture-live-activity` (with `--fixture`) starts the real Fleet activity over a made-up epic that goes through its steps and its stops, or over several with `--fixture-several-epics` ([README](../../macos/README.md#fixture-mode)); no other fixture starts one.
Over it, `open -g 'dev.ashulab.carrier.dev://epic/acme/tienda-web/128'` opens its epic as a click on the activity does; look first that Carrier Dev is running with `--fixture`, or macOS opens it on the real Carrier folder.
`--fixture-no-engine-config` (with `--fixture`) starts a fixture with no `engine.json` ([README](../../macos/README.md)): the setup answers the login `diegog` and two bots, and `createEngineConfig` makes the file in the scratch home and refuses with `alreadySetUp` when it is there.
`FleetFixtureTests` runs the wizard's requests against it; the views have no unit tests, and the smoke check covers them.

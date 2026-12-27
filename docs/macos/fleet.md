# Fleet

What the app shows of Fleet, the epic automation (the engine), and how it sets Fleet up when there is no `engine.json`: the words, the states and the setup wizard.
The name and the decision to make the file through the host are [ADR 0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md); nothing in code is renamed, so the sockets, `engine.json` and `carrier start` keep saying engine.
Where the pages are: [Settings](settings.md) (the Fleet group: Watching, Roles, Identities, Behavior; [settings-carrier](settings-carrier.md)); its epics and Agent output are in [epics](epics.md); starting it is in [lifecycle](lifecycle.md#start-carrier).

## Where it stands

`FleetState` (`CarrierCore/Fleet/FleetState.swift`, `FleetStateTests`) is the one answer for the sidebar row, the Fleet home and the Start Fleet item, from what the app knows of `engine.json` (`getEngineConfig`) and of the engine:

- Not set up: the host answered that there is no file. The detail pane is the setup wizard.
- Invalid: a file the engine would not load. Fleet keeps the last good settings and the page says why.
- Stopped, with something in the way (no GitHub identity, no repository, `carrier` missing, or the `node` a script `carrier` needs) or ready to start.
- Running: the engine answers with no problem.
- Attention: the engine answers with a problem, or the app cannot read what it says.

Only a ready, stopped Fleet can be started (`canStart`).
While the host does not answer, the app keeps what it knew about the file (`configExisted`), so a host that is only starting does not turn into "not set up".
The capsule says one word, the same as the Carrier card's: Running, Idle or Paused, Stopped, Problem, or Connecting in grey before the engine has answered; a host with no file says Stopped.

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

A stopped Fleet with a file shows "Ready to start" (and how many issues are marked ready) or "Can't start yet" with "Before you start": no GitHub identity yet (Open Identities), no repository to watch yet (Choose repositories…), or what `carrier` lacks (and `node`, for a script); a row of the repositories and one of the identity ("Both sign as…" or "Author … · Reviewer …"); the Start button; and the line "Identities, roles and pace: Settings › Fleet."
A file the engine cannot load says "Fleet can't read its settings" and that it keeps the last good ones.
An engine with a problem says what GitHub refused (the Reviewer's identity, with Open Identities) or that review rounds ran out.

## Where it lives in the code

- `CarrierCore/Fleet/`: `FleetState` (the sidebar row, the Start item), `FleetSetupFlow` (steps), `FleetDraft` (choices, defaults, the request), `FleetFacts` (what `getEngineSetup` says), `FleetSetupText` (the words each step shows), `FleetCreate` (what Finish came to). Pure values, tested in `apple/Tests/CarrierCoreTests/Fleet/`.
- `Carrier/Features/Fleet/`: `FleetSetupView` holds the flow and the draft; `FleetModel` reads the facts; one view per step (`Fleet*Step`), `FleetSetupParts` and `FleetNotices` the shared pieces, from the Onboarding's.
- The sidebar row is `CarrierRow`, the detail pane `PanelView` and `FleetHomeView`, the Start item `MenuControls`; the Settings empty state is in `SettingsPages`.
- The host side: `createEngineConfig` and `getEngineSetup` in `src/sessions/engine-requests.ts`, the file in `src/config/engine-create.ts` ([ADR 0088](../adr/app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md)).

## Testing it

`--fixture-no-engine-config` (with `--fixture`) starts a fixture with no `engine.json` ([README](../../macos/README.md)): the setup answers the login `diegog` and two bots, and `createEngineConfig` makes the file in the scratch home and refuses with `alreadySetUp` when it is there.
`FleetFixtureTests` runs the wizard's requests against it; the views have no unit tests, and the smoke check covers them.

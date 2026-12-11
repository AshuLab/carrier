# 0088 - The epic automation is called Fleet, and the app creates `engine.json` through the host

- Status: accepted; amends [0067](../config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md) (the host also makes `engine.json`), [0074](../server/0074-project-requests-follow-one-naming-convention-and-the-server-owns-what-a-project-holds.md) (a host with no `engine.json` is one the app can set up)
- Date: 2026-12-11

## Context

The part of Carrier that polls GitHub for `solve:epic:ready` epics and runs an Author and a Reviewer as child processes has no name a person can say.
The app calls it "the engine" or "the Carrier switch", and the product is also called Carrier.

Only `carrier init`, in a terminal, ever made `engine.json`.
[0067](../config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md) made the host the owner of every config file and had it edit them, never make this one: a host with no file was "a host Carrier is not set up on", and [0074](../server/0074-project-requests-follow-one-naming-convention-and-the-server-owns-what-a-project-holds.md) said the app never makes that file.
So the app could show a Carrier switch that cannot be turned on, and a person who installed the app from the disk image ([0086](0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)) had to open a terminal to use half of it.

## Decision

**What a person sees is called Fleet.**
The product stays Carrier.
Fleet is the user-visible name of the epic automation: the pages, the setup, the words in `design/copy`.
Nothing in code is renamed: the `engine` of the sockets, `engine.json`, `carrier start`, the capability names and the wire stay as they are, so no host and no app has to move in step.

**The app's Fleet setup creates `engine.json`, by asking the host.**
Two requests of the sessions service ([the spec](../../specs/sessions-service.md#the-code-behind-the-requests)):

- `getEngineSetup` reads what the host has to offer a wizard: its `gh` login and the Agent Forge bots.
  The accounts are `providers`, the projects `listProjects` and whether the file is there `getEngineConfig`; none is said twice.
- `createEngineConfig { author, reviewer, leadReviewer?, repos }` takes, per role, a GitHub profile (the `gh` login or an Agent Forge bot) and an account of `providers.json`, and writes the file.
  The model and the effort are the ones `carrier init` starts a role on, from one module both share (`harnesses/starting-model.ts`); the Orchestrator signs as the Author; there are no extra reviewers, failover, skills or personas, which Settings adds later.

The host owns every config file, this one included: the app encodes the request and the host builds, checks and writes, with the engine's own schema and the projects of `projects.json`, so a front-end never builds a file.

**It never overwrites.**
The temporary file is linked into place, which fails when the name is taken, so a file that is there, or one that appears between the check and the write, is refused with `alreadySetUp` and stays byte for byte as it was.
A person who wants another file edits it in Settings, or deletes it by hand.

**Finish and Skip leave Fleet stopped.**
Writing the file starts nothing: the setup says it is ready, and starting is the person's switch.
The request still asks a running engine to reload, as every write does, and answers what it did.

## Alternatives considered

Keep `carrier init` as the only way.
It needs Node and a terminal, which [0086](0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md) just said the app does not ask of a person.

Have the app write the file.
It is the duplicate [0053](../config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md) and 0067 removed: a second copy of the schema, and a file that is wrong against a host the app does not know.

Let the request replace a file that is there.
A person's hand-edited file (failover, personas, limits) would be lost to a wizard; refusing costs one deletion.

Rename `engine` in code and on the wire.
Every host and app would have to change together for no gain a person sees.

## Consequences

A Mac with the app and no terminal can set Fleet up and start it.
`carrier init` and the app make the same file for the same choices, with one rule for the starting model and the account each role is offered first, which a fixture (`macos/Tests/Fixtures/fleet-defaults.json`) lets the app assert.

A host that predates the requests refuses them with `request.invalid`.

"The Carrier switch" and "the engine" in the older records and docs are what a person now reads as Fleet.

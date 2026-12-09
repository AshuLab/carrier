# 0079 - A host says its own models and accounts

- Status: proposed
- Date: 2026-12-07

## Context

[0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md) made the app hold a connection to every host, [0077](0077-a-session-is-named-by-its-host-and-its-id.md) named a session by its host and its id, and [0078](0078-the-sidebar-shows-the-sessions-of-every-host.md) put the sessions of every host in one sidebar.
What a session is drawn with still came from this Mac: the account behind an agent, its icon, color and label, the short name of an account and the models an agent offers were read from `providers.json` and `sessions.json` of this Mac's own Carrier folder, and the offers of the agents were kept by agent name alone.
A session of another host showed the identity of an account of this Mac that happens to have its agent's name, and two hosts that both have an agent `claude` on different accounts shared one answer.
The app must not read a file of another machine, so the host has to say it.

## Decision

A host says what it offers, and the app keeps it for each host.

The sessions service answers `offers {}` (capability `offers`) with `{ rev, agents, accounts }`: the chat agents as `agents` answers them, the accounts of its `providers.json` with the name each has, its harness, whether the host found its program, and its display name, label, icon and color, and nothing it runs them with.
It launches no agent and runs no probe, so asking is cheap and the app asks whenever a host connects.
`rev` is a short digest of what decides the answer: the chat agents with whether each binary is found, the accounts of `providers.json` whole with whether each binary is found (the command, folder and arguments an agent is launched with decide the models it lists) and, when the file is wrong, why.
It is a digest of content and not a counter, so it is the same after the host restarts when nothing changed, and an offer the app kept may outlive the app's own restarts.
A host whose `providers.json` is wrong refuses `offers` as it refuses `agents`.

The request `subscribe` takes `offers: true` (capability `offers`, [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)): like the other fields it is off when left out, and the notice `{ "event": "changed", "topic": "offers", "rev": "..." }` carries the revision and no data.
The host says it after an account is edited through it (`editAccount`, `providers`), coalesced as the other notices; a client that holds that revision reads nothing.
A file edited by hand says nothing: the app asks again on its slow safety read, the same one that backs up the sessions' notices.
The golden is `macos/Tests/Fixtures/chat-offers.json`, read by the Node and the Swift test, and the capabilities golden lists `offers`.

The app keeps one `HostOffers` for each host, in that host's `HostConnection`, and never one for the server in use.
A session is drawn with the offers of its own host (`key.host`): its account, tool, icon, color, label and short name.
`AgentOfferStore` keeps what each agent offers (models, reasoning, the commands to invoke) by host and agent, with the revision it was kept under; when a host says another revision only that host's offers are dropped, and one that leaves the registry is forgotten.
Only a host that says a revision is written to the app's cache and warmed in the background: the revision is what makes the answers last.
The host's own service keys its cache of those answers on the revision too, so an edit of an account is never answered with the models of the account before it.
A caller that is not drawing a session (the New session draft, the model picker, Settings) passes the server in use as the host, explicitly.
After step 2 of [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) it passes its own host instead: the draft's host, the project's host, This Mac for Settings (`ModelCatalog.catalog(forHost:)`).

An older host without `offers` is known by its agents alone: no revision, no accounts, so no account identity, and the agent's name as its short name.
Its offers are kept in memory for the run, read again when a draft opens, never written and never warmed.

## Models of a harness with no chat adapter

A harness that no chat serves, which today is Antigravity (`agy`: `chatAgentsOf` leaves its accounts out, and it is a harness of Roles and failover steps), has no agent to start and ask `agentOptions`, so the app used to run its own CLI (`agy models`) in the app's process, with the path the Providers page had read.
That was the one place where the app launched a program to learn something about a host, and it knew only This Mac.
The host says them like everything else, and the app runs nothing to learn anything about a host.

The sessions service answers `harnessModels { harness: 'agy' }` (capability `harnessModels`) with `{ harness, models: [{ id, label }] }`: the lines `agy models` prints as `id<TAB>label` after its `Fetching available models...` line, parsed by the host (`src/sessions/harness-models.ts`).
It is a request of its own and not a case of `agentOptions`: that one names a chat agent and starts it in a folder of nobody's, and an Antigravity account is not one; a second field on it would make two requests of different cost and cause out of one name.
The harness is an enum of one value, so a request that names `claude` is refused as invalid (a chat serves it), and a later harness with no adapter adds a value and a parser.
The families and levels of the picker (`gemini-4-argon` at `low`, `medium`, `high`) are still drawn by the app from the model ids, since the level is part of the id the role writes and the order of the slider is the app's.

The host runs the CLI of the first account of that harness in `providers.json` whose program it found, with the account's own `command` (else the `agy` the host's `PATH` finds, never a wrapper) and the environment it runs chats with; `agy` has no variable for a config folder, so there is none to add.
It runs `models` with no shell and no stdin, in a process group of its own, and gives it twenty seconds: one that does not finish is killed with what it started and the request is refused at once, even when a child it left holds the pipe, and one that exits with an error, prints more than a list of models or lists none is refused too.
The golden is `macos/Tests/Fixtures/chat-harness-models.json` (the request, the reply and the three refusals), read by the Node and the Swift test, and the capabilities golden lists `harnessModels`.
A refusal is typed, never a hang: `models.noAccount` (no account of the harness has its program), `models.failed` and `models.timedOut`, each with `harness`, and a failure is not kept.

The host keeps an answer for the revision of the offers it was asked under, as `agentOptions` does, and for ten minutes at most (the revision does not change when a program is updated), so asking twice is one run and an edit of an account is never answered with the models of the account before it.
For that the `offers` accounts say whether the host found each one's program (`found`), and it is part of the revision: installing `agy` changes it.

The app keeps the models by host and harness in the same `AgentOfferStore` as the agents' offers, under the same revision: a host that says another one drops only its own, a host that leaves the registry is forgotten, and they are written to the cache only for a host that says a revision.
A host's connection asks once when its offers show an account of that harness found and nothing is kept (`warm`, after the agents); one that fails is not asked again by the warm-up under the same revision, and the picker asks again when a person opens it, showing what is kept meanwhile.
The picker lists those of the host it is for: the server in use for Roles and the other pickers of Settings, which is the only place an Antigravity model is chosen (since 0080, This Mac's host for the pickers of Settings, the draft's host for the draft's, the project's host for a project's).
A host without `harnessModels` has no Antigravity families for the picker, which is not an error, and keeps nothing.

`macos/Sources/CarrierCore/Chat/AgyModels.swift` and the path through `AppHealth.providers` are gone.
The same step stops `carrier config`, which the app runs for a save when the host lacks `config`, from standing in for a remote host: it writes this Mac's files, so it applies to the service of This Mac alone and a remote host that cannot take the request is refused.

## Alternatives considered

Reading `providers.json` of the host through the existing `providers` request.
It carries the full file and runs the probe of each account, which is heavy, and it carries what the app has no business holding.

Adding the account's identity to the `agents` array.
It changes the shape of a reply older apps read, and still leaves the app without a revision to drop what it kept.

A counter that the host increases on each edit.
It restarts at zero with the host, so the app would have to drop everything at every restart of every host.

Watching `providers.json` on the host.
Editing through the host is covered by its own notice, and a watcher is a second thing that can fail for the one case it adds, a hand edit, which the safety read finds.

Folding the models into `agentOptions`, or into `offers`.
The first needs an agent to start, and the second would run a program at each connection of each host, where the point of `offers` is that asking is free.

Letting the app run the CLI of a remote host's account with the path the host says.
It is a path on another machine, and the app has no business running programs for a host.

## Consequences

Two hosts with an agent of the same name show their own accounts and keep their own offers, and an edit of one host's accounts costs the others nothing.
A hand edit of `providers.json` shows up in the app after at most one safety interval.
An older host shows its sessions without the account's icon, color and label until it is updated.
The New session draft, the model pickers, the Settings pages (Providers, Roles, Chat preview, Usage), the cards of the epics and the health of the server stay on the server in use; they move with the per-host Settings step, and the draft with the New session rework, which comes last.
Superseded by [0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md): Settings, the health and the epics are This Mac's (step 1), and the draft and its pickers take the draft's host (step 2); Usage still reads This Mac's host.
Done: notifications, the Dock badge and the reminders for every host, each host with its own memory and banners grouped when a host says more than three at once; the banner of a single session (Needs attention, Done and the reminder) names its host in its body when there is more than one host; a click on a banner whose host is gone, or whose session is no longer listed, opens the window and selects nothing (`sessionToSelect`); a mute for each host, a switch apart from hiding it (in the host header's menu and in Remote Hosts; This Mac cannot be muted: a muted host posts no banner or reminder, adds nothing to the Dock badge or the menu-bar icon and still updates its memory, so unmuting never banners its backlog); a dot on the menu-bar icon (the existing orange one) when an unmuted host that answers has a session that needs you; the dev build's "DEV" Dock label kept at a count of zero; keep-awake fed only by This Mac's work; and the guards against writing the wrong host. Next, in order: settings for each host, the health of each host, attachments uploaded to the host, and a `+` in each host's header with the New session rework, which the person deferred on purpose, after which the server in use goes. Detail and what is not checked: [the hand-off](../../specs/server-front-door.md#what-is-left-in-order).
The models of the `agy` harness are listed by the host that has it ([Models of a harness with no chat adapter](#models-of-a-harness-with-no-chat-adapter)).
It extends [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md), [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) and [0077](0077-a-session-is-named-by-its-host-and-its-id.md), which are not edited.

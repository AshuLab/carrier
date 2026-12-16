# 0097 - A host says when its engine config changes, and the app reads the Settings data when it opens

- Status: accepted
- Date: 2026-12-16

## Context

The Settings pages of This Mac's server ([0080](0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)) drew from stores of what the host last said (`EngineConfigStore`, `ForgeAgentsStore`, `ProvidersStore`), but each page asked the host again when it opened, when the app came forward and after each save.
Behavior, Identities and Watching drew from the store at once, but Roles kept its own copy of the page that began empty each time the page was created, and built it only after three requests in a row (`getEngineConfig`, `listForgeAgents`, `providers`): the page was blank until the last one answered, though the store already held the data.
The host already says when its projects and its offers change ([0081](0081-a-host-says-when-its-projects-change.md), [0079](0079-a-host-says-its-own-models-and-accounts.md)), but not when `engine.json` does, and `getEngineConfig` already answers a `rev` that is a digest of what it says.

## Decision

The host says when `engine.json` changes, as it says its projects: the topic `engineConfig`.
`subscribe` takes `engineConfig: true`; the reply of a subscribe that names it carries `engineConfigRev`, the revision `getEngineConfig` answers now; the notice `{ "event": "changed", "topic": "engineConfig", "rev": "..." }` carries the revision and no data.
The change hub keeps, for each connection, the revision it last told that connection and sends a notice only when it is another one, so a write that changes nothing the app reads says nothing.
Every request that writes `engine.json` (the watched repos, Behavior, the roles, their skills, the extra reviewers, the first setup) tells the hub once the file is written, and so does a write of `providers.json` or `projects.json`, because what `getEngineConfig` says is checked against the accounts and the projects (a role that names an account that was not there is a problem until the account is).
A file the engine would not load has the revision of what is wrong with it (`engineConfigRev`, which never throws), so mending it moves it.

The app reads everything the Settings pages draw when it opens, and keeps it up to date, in one place: `ServerSettingsFollower`, started once the sessions service has been checked.
It reads `engine.json`, the registry of Agent Forge and the accounts together; then it reads `engine.json` again when a notice names a revision the store does not hold, reads the accounts when the host says its offers changed (`offers` covers the accounts' names, icons, colors and labels, which is what the pages draw; the Providers page still reads when it opens for the fields only it shows), and reads everything every 60 seconds and when the app comes forward.
When the connection closes, the stream of `engineConfig` notices ends, so the pages say in words that the host is not answering at once and not after a safety interval, and a host that does not push (it did not answer, or the connection dropped) is asked again every 3 seconds, which is how the follower finds it again and subscribes again.
The pages ask nothing: they draw from the stores, take each new answer, and a page that has a draft of its own (Behavior, Watching) takes it only when the person has changed nothing.
Before the first answer a page shows a spinner and not a blank page.

The registry of Agent Forge is written by its own CLI, so the host cannot say when it changes: it is read on the safety read and when the app comes forward, which is when a bot made in Terminal shows.
A hand edit of `engine.json` says nothing either and shows after at most one safety interval, as it does for the projects.

## Alternatives considered

Push the config, or a diff of it, in the notice.
`engine.json` is a few kilobytes and a client that holds the revision needs nothing; a diff needs a cursor for each client and a way to repair a gap, which [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) already ruled out.

Make the Roles page draw from the store as the others do and keep the requests it makes when it opens.
It removes the blank page but keeps three requests each time a page opens and a read per page that opens, which a host far away pays for.

Watch `engine.json` and the registry on the host.
The writes through the host are covered by the notice, and a watcher is a second thing that can fail for the one case it adds, a hand edit, which the safety read finds; the registry is another tool's file.

Reuse the `offers` topic for the config.
It is another revision and a client may want one without the other.

## Consequences

A page of Settings opens with what the app already holds, and an idle host costs a read of each of the three sources every 60 seconds and nothing else; a change made through the host shows at once.
A notice is at most once: one lost to a connection that drops is covered by the subscribe's `engineConfigRev` and the safety read.
The host keeps one revision for each connection subscribed to the engine config and reads the file to compute it when it writes and for each of those connections when a notice goes out.
It extends [0076](0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) and [0081](0081-a-host-says-when-its-projects-change.md), which are not edited.

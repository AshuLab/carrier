# web/src/core

The state and the rules of [the page](../../AGENTS.md), with no React and no browser API, a folder for each part of the app.
What the calls of phones use too is in [`src/client`](../../../src/client/AGENTS.md), in folders of the same names.
`message/`, `chat/` and `fleet/` have guides of their own ([message](message/AGENTS.md), [chat](chat/AGENTS.md), [fleet](fleet/AGENTS.md)).

- `base/`: what the rest is made of; `memory.ts` is the browser's storage, and `remember` keeps there what can be lost.
  `store.ts` is a value with listeners, and reads that run one at a time.
  `resource.ts` is anything a service answers whole, read again each time it changes: a screen that only shows a reply needs nothing else.
  `saver.ts` is how a change is saved: each has a key, so the row that made it shows that it is being saved or why it was refused.
  `link.ts` is a connection to a service that connects again by itself, and `fake.ts` the service the tests play.
- `app/`: what puts the rest together. `hosts.ts` has every host the client uses, this machine first, each with a connection, a sessions list and stores of its own; which one a new session starts on; and which is the same server twice.
  `from-session.ts` begins a new session from another: on its branch, or to ask about something it said.
  `all-sessions.ts` is the sessions of every host as one list, `host-choices.ts` the hosts that are muted, folded or hidden and the color of each, `person-sidebar.ts` the sidebar as the person left it, `server-switch.ts` whether a connection starts the sessions service (as last asked in the page, or as chosen in Settings) and what stops it, `navigation.ts` where the person is and was, and `settings-place.ts` which page of Settings is open over it.
  `commands.ts` is what a shortcut and the palette run, for the actions that need no screen.
  `command-bus.ts` hands them to what is outside of the page: the menus of the desktop app.
- `host/`: `host.ts` is the connection to a host's sessions service.
  The service answers a connection one request at a time, so only what it answers at once goes on the one that is kept (`quick`); any other request has a connection of its own while it lasts, as in the Mac app, with at most `MOST_APART` at once.
  Requests on connections of their own can arrive in another order, so the ones that need it wait for each other in their store (a model chosen before a message, a stop after it: `inTurn` in `chat/conversation.ts`).
  A store follows a topic (a list, a session, a session's files) through it and is told when to read; it says the subscriptions.
  `catalog.ts` is what a host has to start a session with: its agents, its settings, its projects.
- `sessions/`: a host's sessions. `sessions.ts` has the lists as the host says them, with what the person just did on top until the host says it too; `activity.ts` says what one is doing and what it still has to do, `actions.ts` is what can be done to one, and `owed.ts` what the host is told with nobody asking (what was seen, a snooze that ended early).
  `rows.ts` is what a session is for the person (its status, its project, its place), `groups.ts` and `filter.ts` how rows are ordered and found, and `lists.ts` the four lists made with them: the sidebar, the Sessions page, the Archive and the snoozed.
  `menu.ts` is what can be done with one now, and why something cannot.
  `snooze.ts` and `archive.ts` have when a session can be put off or away.
- `new-session/`: the session being written, the rules of [the Mac app's](../../../docs/macos/new-session.md). Nothing exists on the host until `send`, which sends one plan.
  `new-session.ts` is what a screen uses, made of `state.ts`, `place.ts`, `worktree-name.ts`, `agent.ts` and `draft.ts`; `place-options.ts` is what there is to choose from besides the projects, `send-steps.ts` what sending does before the agent starts, and `prompts.ts` the first messages of the ones before.
- `files/`: the folder of a session, the rules of [the Mac app's](../../../docs/macos/files.md). `readings.ts` is what the host answers and `explorer.ts` the tree with the file that is shown, kept by session (`kept.ts`); its panel starts it.
  `tree.ts` has the rows and the keys, `visits.ts` the way back, `search.ts` the files found by name, `lines.ts` the lines picked and the words found in a file, `diff-pairs.ts` a change as two columns, `mentions.ts` the names in what an agent wrote that can be files, and `links.ts` which of them the host has.
- `palette/`: the command palette, the rules of [the Mac app's](../../../docs/macos/palette.md). `entries.ts` is what it lists, `match.ts` how what is typed finds it and `recent.ts` what an empty box shows.
- `projects/`: `icon-images.ts` has their pictures and `tile.ts` the letters and the color of one with no picture, the same as in the apps; `projects.ts` adds, clones, creates, changes and deletes projects, and has the space they take; `workspace.ts` has the rules of branches and worktrees.
  `project-refs.ts` has the branches and worktrees of one, and removes them. A removal carries what the person saw, so the host refuses it if that changed.
  `ref-questions.ts` says what is lost before one or several go.
- `settings/`: `settings.ts` is what a host's settings hold and the one way to change them, `roles.ts` who does each part of Fleet's work and what is missing, and `shared-folder.ts` which accounts have one sign-in.
- `usage/`: what was used and what is left. `usage.ts` reads it with its filter, `quotas.ts` puts the limits of the accounts together, `figures.ts` has the numbers of what was used, `price.ts` checks the price that is given to a model and `limits.ts` tells when a quota ran out.
- `machine/`: what `carrier web` does on its machine ([`src/machine`](../../../src/machine/AGENTS.md)): `sharing.ts` lets other devices use it, `network-map.ts` says who connects to whom and where each one is drawn, `checks.ts` says what it lacks for a session to start.
- `preferences/`: what this client keeps for itself, apart from the Mac app's: `preferences.ts` over the keys and defaults of `design/preferences.json` (generated by `pnpm design`), `shortcuts.ts`, the actions and their keys, and `time.ts`, how a time is written.
  `themes.ts` turns the look into the variables of `index.css`, `background.ts` has the rules of the picture behind the window (the least blur and veil the text needs) and `background-store.ts` the picture itself.
  `capabilities.ts` is what the place it runs in can do and the Settings pages that shows. A page that only Electron can use is written like the others and names what it needs.
- `onboarding/`: the first run, the rules of [the Mac app's](../../../docs/macos/onboarding.md): its steps, the agents to choose from, the choices it saves for new sessions, what the system lets the client do and that it was seen.
- `floating/`: what is seen over the other apps, a call or a dictation, for Electron only. Its window is opened and drawn by `features/floating`, and the app only places it.
- `keep-awake/`: the rules of [the Mac app's](../../../docs/macos/keep-awake.md), for Electron only. `rules.ts` decides, `keep-awake.ts` keeps what was asked for by hand and the time left, and `work.ts` says whether something works on this machine.
- `tray/`: `menu.ts` is the menu of the tray, or of the Mac's menu bar, as items with what each does, with its groups in `calls.ts`, `sessions.ts`, `dictation.ts` and `fleet.ts`; `icon.ts` is what the icon shows, and `facts.ts` what both are drawn from.
- `app-menu/`: the menu bar of the desktop app and the menu of its Dock icon, whose items run the commands of `app/commands.ts`.
- `dictation/`: the rules of [the Mac app's](../../../docs/macos/dictation.md). `session.ts` is one dictation, from the press to its text in the box, over a `Listen`, which hears and gives text; `tentative-text.ts` is how that text is written among what the person writes.
  `sounds.ts` is when the one in any app sounds, and `recording.ts` sends the audio the person keeps and plays it.
  `dictation.ts` puts it together with the cleanup and what is kept, `history.ts` finds in it and `statistics.ts` has its figures.
  `listen.ts` is its `Listen` over the audio core, and when its model is kept in memory.
- `audio/`: what reaches [the audio core](../../../src/audio/AGENTS.md).
  `device-list.ts` is which microphone and speaker there are and which is used for what, `device-test.ts` tries them, and `tones.ts` makes the short sounds.
  `client.ts` is its connection, which lasts only while something holds it, `models.ts` its models for Settings and which one each use takes, `lease.ts` how long they stay loaded, `devices.ts` what it needs of the microphone and the speaker, `resample.ts` and `pcm.ts` the sound, and `choices.ts` the devices the person picked, shared or one for dictation and one for calls.
- `call/`: the voice call, the rules of [the Mac app's](../../../docs/macos/calls.md). `call.ts` begins and ends one, `live.ts` is one while it lasts, `voice.ts` what it says and what was cut, `operator.ts` the session it is held with, `log.ts` the history of calls, `sample.ts` a phrase in a voice to choose it, `words.ts` how what was heard is read and `spoken-text.ts` how an answer is cut into sentences.
  `engine.ts` is what it needs of the machine, ears and a voice, and `audio-engine.ts` gives them over the audio core.
  The session of a call is in `calls` of `sessions.ts` and in no other list.
- `copy/`: the words of `design/copy`, in English and Spanish, as functions (generated by `pnpm design`); `coded.ts` finds the words of what the services say with a code, and `Refused` already carries them.
- `notifications/`: what the person is told, the rules of [the Mac app's](../../../docs/macos/notifications.md). `sessions-source.ts` and `fleet-source.ts` compare what they see with what they saw, `hub.ts` decides what is said, counted and said again, and `notifications.ts` puts them together.

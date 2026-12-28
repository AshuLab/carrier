# web

The page `carrier web` serves: a client of the services like the macOS and iPhone apps, with no authority of its own.
How it is served and who gets in is in [`src/connection`](../src/connection/AGENTS.md#web).

`pnpm build:web` writes `web/dist`, which `carrier web` reads when it starts; the package ships it.
`pnpm typecheck` and `pnpm test` at the top cover it.

## Tree

A dependency only points down.

- `test/`: all of it against the real sessions service with a fake agent (`carrier.fixture.ts`), but for Fleet, whose service is played by hand in the tests of `core`.
- `src/features/<area>/`: the screens, in React. They read a store of `core` and draw it. `shell/` is the page around them, with its keys, the palette and the quick open.
  `App.tsx` is the sidebar and, beside it, the page `navigation.ts` says; every page begins with a `PageHeader`.
  The screens have the parts of the Mac app's, in the same places; what they share is in `src/components/`.
  A `*-words.ts` turns what `core` says into words, and has the tests of the area.
  `fleet/` is its home, with `setup/` for the first setup and `epic/` for the page of one epic.
  `message/MessageFrame.tsx` is the one box a message is written in, for a session and for a new one, with its drafts and its microphone; `AgentMenu.tsx` is the button of its account and options.
- `src/components/`: Carrier's own pieces, which every screen is made of ([COMPONENTS.md](COMPONENTS.md)).
- `src/components/ui/`: what they are made of, written by shadcn over Base UI and ours to change. `Providers.tsx` is what they need around them.
  `src/lib` and `src/hooks` are what they use, and `src/index.css` has the colors and the sizes.
- `src/gallery/`: every component on one page, for development only: `pnpm --filter ./web dev` and open `/components.html`. The build leaves it out.
- The backgrounds, the file icons and the palettes of the themes come from `apple/Sources/CarrierCore/Resources` when the page is built, so both apps have the same ones.
- `src/platform/`: what the browser gives and Electron gives another way (notifications, files and copies of the chats that outlive the page, what is dropped and pasted), and the microphone and the speaker. `main.tsx` puts it together with `core`, and `desktop.ts` does it for what only the desktop app has.
  `desktop-bridge.ts` has the types of what the page can ask of [the desktop app](../desktop/AGENTS.md), and `desktop.ts` asks it.
- `src/core/`: state and rules, with no React and no browser API, so its tests need neither. They use the fixtures the Swift tests use (`apple/Tests/Fixtures`).
- [`../src/client/`](../src/client/AGENTS.md): the part of `core` and of `connection` that a service of Carrier uses too, so a file named below can be there.
  A folder of the same name in both is one part of the app.
- `src/connection/`: `transport.ts` is what carries messages, `browser.ts` the one for a page (the code, the token, the WebSocket), `service.ts` the hello, the requests and the replies over any of them. Another way in, Electron say, is another transport.
  The audio core is a service too, at `/audio` of this machine.
  `ask` takes any request of a service, with the fields and the reply Carrier gives it; `machine.ts` is the same for what is asked of the machine and not of a service.

What `core` has, a folder for each part of the app:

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
- `message/`: what a message is made of and what a box does with it, for the chat and for a new session: the words (`composing.ts`: `/`, `@`, quotes and what the button does), the files and folders (`attachments.ts`; `sent.ts` reads the ones of a message that was sent), the long texts pasted in it (`pasted.ts`), where a quote came from (`quote-source.ts`), what the menu of an agent shows (`agent-menu.ts`), the messages sent before (`recall.ts`) and the ones put aside (`aside.ts`), the models and reasoning (`agent-options.ts`) and what turns them into a draft (`drafts.ts`).
- `new-session/`: the session being written, the rules of [the Mac app's](../docs/macos/new-session.md). Nothing exists on the host until `send`, which sends one plan.
  `new-session.ts` is what a screen uses, made of `state.ts`, `place.ts`, `worktree-name.ts`, `agent.ts` and `draft.ts`; `place-options.ts` is what there is to choose from besides the projects, `send-steps.ts` what sending does before the agent starts, and `prompts.ts` the first messages of the ones before.
- `chat/`: `conversation.ts` is one session's transcript, its approvals and options, and what the person does (answer, stop, fork, change its agent, go on with a preparation or cancel it); `message-box.ts` is where the next message is written, queued, steered and sent from, with `box-draft.ts` (the copy the host keeps until it is sent) and `next-agent.ts` (who gets it and with what options).
  `json-message.ts` reads a message that is one JSON object as a report, `text-parts.ts` cuts the text at its `<details>`, and `turn-markers.ts` is a long conversation as its turns.
  `pages.ts` reads the HTML pages an agent shows and says which of their links may be asked about.
  `look.ts` is what the Chat page of Settings changes of what is shown.
  `conversations.ts` has the ones in use: one that leaves the screen is followed until what waits in its box is sent and what is written is saved.
  `background.ts` is what a conversation left going: subagents, processes, runs and the sessions it created.
- `chat/feed/`: a transcript as the rows a chat shows, the same as the apps'. Rows (`rows.ts`) say what happened and never words.
  `feed.ts` makes them, with the calls and subagents (`calls.ts`) and what was handed to other sessions (`handed.ts`); `launched.ts` has the subagents at every depth and the work of one; `preparations.ts` and `around.ts` are what is shown around them.
- `files/`: the folder of a session, the rules of [the Mac app's](../docs/macos/files.md). `readings.ts` is what the host answers and `explorer.ts` the tree with the file that is shown, kept by session (`kept.ts`); its panel starts it.
  `tree.ts` has the rows and the keys, `visits.ts` the way back, `search.ts` the files found by name, `lines.ts` the lines picked and the words found in a file, `diff-pairs.ts` a change as two columns, `mentions.ts` the names in what an agent wrote that can be files, and `links.ts` which of them the host has.
- `palette/`: the command palette, the rules of [the Mac app's](../docs/macos/palette.md). `entries.ts` is what it lists, `match.ts` how what is typed finds it and `recent.ts` what an empty box shows.
- `projects/`: `icon-images.ts` has their pictures and `tile.ts` the letters and the color of one with no picture, the same as in the apps; `projects.ts` adds, clones, creates, changes and deletes projects, and has the space they take; `workspace.ts` has the rules of branches and worktrees.
  `project-refs.ts` has the branches and worktrees of one, and removes them. A removal carries what the person saw, so the host refuses it if that changed.
  `ref-questions.ts` says what is lost before one or several go.
- `settings/`: `settings.ts` is what a host's settings hold and the one way to change them, `roles.ts` who does each part of Fleet's work and what is missing, and `shared-folder.ts` which accounts have one sign-in.
- `usage/`: what was used and what is left. `usage.ts` reads it with its filter, `quotas.ts` puts the limits of the accounts together, `figures.ts` has the numbers of what was used, `price.ts` checks the price that is given to a model and `limits.ts` tells when a quota ran out.
- `machine/`: what `carrier web` does on its machine ([`src/machine`](../src/machine/AGENTS.md)): `sharing.ts` lets other devices use it, `network-map.ts` says who connects to whom and where each one is drawn, `checks.ts` says what it lacks for a session to start.
- `preferences/`: what this client keeps for itself, apart from the Mac app's: `preferences.ts` over the keys and defaults of `design/preferences.json` (generated by `pnpm design`), `shortcuts.ts`, the actions and their keys, and `time.ts`, how a time is written.
  `themes.ts` turns the look into the variables of `index.css`, `background.ts` has the rules of the picture behind the window (the least blur and veil the text needs) and `background-store.ts` the picture itself.
  `capabilities.ts` is what the place it runs in can do and the Settings pages that shows. A page that only Electron can use is written like the others and names what it needs.
- `onboarding/`: the first run, the rules of [the Mac app's](../docs/macos/onboarding.md): its steps, what the system lets the client do and that it was seen.
- `floating/`: what is seen over the other apps, a call or a dictation, for Electron only. Its window is opened and drawn by `features/floating`, and the app only places it.
- `keep-awake/`: the rules of [the Mac app's](../docs/macos/keep-awake.md), for Electron only. `rules.ts` decides, `keep-awake.ts` keeps what was asked for by hand and the time left, and `work.ts` says whether something works on this machine.
- `tray/`: `menu.ts` is the menu of the tray, or of the Mac's menu bar, as items with what each does, with its groups in `calls.ts`, `sessions.ts`, `dictation.ts` and `fleet.ts`; `icon.ts` is what the icon shows, and `facts.ts` what both are drawn from.
- `app-menu/`: the menu bar of the desktop app and the menu of its Dock icon, whose items run the commands of `app/commands.ts`.
- `dictation/`: the rules of [the Mac app's](../docs/macos/dictation.md). `session.ts` is one dictation, from the press to its text in the box, over a `Listen`, which hears and gives text; `tentative-text.ts` is how that text is written among what the person writes.
  `sounds.ts` is when the one in any app sounds, and `recording.ts` sends the audio the person keeps and plays it.
  `dictation.ts` puts it together with the cleanup and what is kept, `history.ts` finds in it and `statistics.ts` has its figures.
  `listen.ts` is its `Listen` over the audio core, and when its model is kept in memory.
- `audio/`: what reaches [the audio core](../src/audio/AGENTS.md).
  `device-list.ts` is which microphone and speaker there are and which is used for what, `device-test.ts` tries them, and `tones.ts` makes the short sounds.
  `client.ts` is its connection, which lasts only while something holds it, `models.ts` its models for Settings and which one each use takes, `lease.ts` how long they stay loaded, `devices.ts` what it needs of the microphone and the speaker, `resample.ts` and `pcm.ts` the sound, and `choices.ts` the devices the person picked, shared or one for dictation and one for calls.
- `call/`: the voice call, the rules of [the Mac app's](../docs/macos/calls.md). `call.ts` begins and ends one, `live.ts` is one while it lasts, `voice.ts` what it says and what was cut, `operator.ts` the session it is held with, `log.ts` the history of calls, `sample.ts` a phrase in a voice to choose it, `words.ts` how what was heard is read and `spoken-text.ts` how an answer is cut into sentences.
  `engine.ts` is what it needs of the machine, ears and a voice, and `audio-engine.ts` gives them over the audio core.
  The session of a call is in `calls` of `sessions.ts` and in no other list.
- `copy/`: the words of `design/copy`, in English and Spanish, as functions (generated by `pnpm design`); `coded.ts` finds the words of what the services say with a code, and `Refused` already carries them.
- `notifications/`: what the person is told, the rules of [the Mac app's](../docs/macos/notifications.md). `sessions-source.ts` and `fleet-source.ts` compare what they see with what they saw, `hub.ts` decides what is said, counted and said again, and `notifications.ts` puts them together.
- `fleet/`: Fleet. `fleet.ts` is its connection, which is polled since it does not say what changes, and its start; `kept.ts` keeps what it said last, to show its epics while it does not run; `standing.ts` is where it stands and whether it can start, and `start-on-open.ts` starts it when the app opens.
  What the Mac checks of the `carrier` program before a start has no place here: the page is served by it.
- `fleet/setup/`: the first setup, the rules of [the Mac app's](../docs/macos/fleet.md): `facts.ts` is what the machine has, `draft.ts` the choices and what they start as, and `setup.ts` the steps and what the host answered.
- `fleet/epics/`: the epics, the rules of [the Mac app's](../docs/macos/epics.md). `rows.ts` is where each one is, `groups.ts` how they are ordered and found, `actions.ts` what is done to them and `readings.ts` what is read of the one on screen.
  `words.ts` has what is said of one wherever it is shown, `quota.ts` the ways on for one out of quota, and `answers.ts` what the person writes to the ones that ask, with the draft of each stop.
  Of the one on screen, `history.ts` says which step each run belongs to and which runs are one session, `findings.ts` what a review found, `identity.ts` who a run acted as and `output.ts` what an agent did.

## Components

`web/components.json` is what shadcn reads. From `web/`, `pnpm dlx shadcn@latest add <name>` adds one, and `--diff` shows what changed in one that is here.

- Every component is over Base UI. One that brings another base is not added: `command` brings Radix, so the palette is Base UI's `Autocomplete` with the parts of `combobox`, and the notices use `toast` and not `sonner`.
- Carrier's own pieces (empty states, notices, folding cards, rows, marks) are in [COMPONENTS.md](COMPONENTS.md): look there before drawing one, and add a new one to it.
- Those pieces only put shadcn's together: nothing shadcn has is drawn again (`web/src/structure.test.ts` checks it).
- A new component is shown in `src/gallery/`.
- A confirmation asks with `useAsk` (`components/Ask.tsx`) and never with `window.confirm`.
- The page's policy refuses a `<style>` put in it by a script, so `Providers` tells Base UI to put none and `index.css` has those rules.
- `sidebar` keeps no cookie: a cookie of 127.0.0.1 reaches every server of the machine.

## Rules

- A folder of `core/` never depends on one that depends on it, not even through others (`web/src/structure.test.ts` checks it).
- A file has one job and at most 400 lines, but for the components shadcn writes (`web/src/structure.test.ts` checks it). Past that, it is split by responsibility into its folder.
- Only one tab tells the notices (`platform/notifications.ts`), and only `main.tsx` and `desktop.ts` give a screen something of `platform/`.
- `connection/protocol.ts` is the only file that imports from Carrier's `src/`, and only types.
- The types of Node are visible here because those files need them; nothing of Node exists in the page.
- No text of an agent is ever put in the page as HTML: whoever runs a script here can drive the machine.

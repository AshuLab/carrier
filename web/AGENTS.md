# web

The page `carrier web` serves: a client of the services like the macOS and iPhone apps, with no authority of its own.
How it is served and who gets in is in [`src/connection`](../src/connection/AGENTS.md#web).

`pnpm build:web` writes `web/dist`, which `carrier web` reads when it starts; the package ships it.
`pnpm typecheck` and `pnpm test` at the top cover it.

## Tree

A dependency only points down.

- `src/features/<area>/`: the screens, in React. They read a store of `core` and draw it.
- `src/core/`: state and rules, with no React and no browser API, so its tests need neither. They use the fixtures the Swift tests use (`apple/Tests/Fixtures`).
- `src/connection/`: `transport.ts` is what carries messages, `browser.ts` the one for a page (the code, the token, the WebSocket), `service.ts` the hello, the requests and the replies over any of them. Another way in, Electron say, is another transport.
  `ask` takes any request of either service, with the fields and the reply Carrier gives it.

What `core` has:

- `link.ts`: a connection to a service that connects again by itself.
- `host.ts`: the one to a host's sessions service. A store follows a topic (a list, a session, a session's files) through it and is told when to read; it says the subscriptions.
- `resource.ts`: anything a service answers whole, read again each time it changes. A screen that only shows a reply needs nothing else: `resource((read) => host.follow('engineConfig', read), () => host.ask('getEngineConfig', {}))`.
- `sessions.ts`: the sessions list and the drafts of new sessions kept on the host.
- `catalog.ts`: what a host has to start a session with: its agents, its settings, its projects.
- `new-session.ts`: the session being written, the rules of [the Mac app's](../docs/macos/new-session.md). Nothing exists on the host until `send`, which sends one plan.
  `workspace.ts` has its rules of branches and worktrees, `agent-options.ts` the ones of models and reasoning, `drafts.ts` turns a plan into a draft.
- `places.ts`: what there is to choose from besides the projects: GitHub's repositories, the host's folders, a new project's name.
- `attachments.ts`: copies the files of a message box to the host. Any message box can use it.
- `conversation.ts`: one session's transcript, the message being written, its approvals and options, and what the person does (send, answer, stop, fork, change its agent, go on with a preparation or cancel it). `activityOf` says what the session is doing.
- `feed.ts`: a transcript as the rows a chat shows, the same as the apps', with the subagents, the processes and the preparations. Rows say what happened and never words.
- `composing.ts`: the rules of the words of a message: `/`, `@`, quotes, and what the button does.
- `message-box.ts`: where the next message is written, queued, steered and sent from. What is not sent is kept on the host, the queued message too.
- `conversations.ts`: the ones in use. One that leaves the screen is followed until what waits in its box is sent.
- `files.ts`: the folder of a session, its files, changes and diffs.
- `fleet.ts`: Fleet, which is polled since it does not say what changes, its epics, the output of an execution, and its start.
- `settings.ts`: what a host's settings hold and the one way to change them. Each change has a key, so the row that made it shows that it is being saved or why it was refused.
  `roles.ts` says who does each part of Fleet's work, for every repository or for one, and what is missing.
- `usage.ts`: what was used and what is left, with its filter and the prices of the models.
- `projects.ts`: adding, cloning, creating, changing and deleting projects, and the space they take.
  `project-refs.ts` has the branches and worktrees of one, and removes them. A removal carries what the person saw, so the host refuses it if that changed.
- `store.ts`: a value with listeners, and reads that run one at a time. `fake.ts` is the service the tests play.

`src/connection/web/client.test.ts` runs all of it against the real sessions service with a fake agent.

## Rules

- `connection/protocol.ts` is the only file that imports from Carrier's `src/`, and only types.
- The types of Node are visible here because those files need them; nothing of Node exists in the page.
- No text of an agent is ever put in the page as HTML: whoever runs a script here can drive the machine.

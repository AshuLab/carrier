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
  `requests.ts` lists every request of both services as `used` or `pending`: one that Carrier adds stops the page from compiling until it is there, and `ask` takes only the used ones.

What `core` has:

- `host.ts`: the one connection to a host's sessions service. A store follows the list or a session through it and is told when to read; it says the subscriptions and connects again.
- `sessions.ts`: the sessions list and the drafts of new sessions kept on the host.
- `catalog.ts`: what a host has to start a session with: its agents, its settings, its projects.
- `new-session.ts`: the session being written, the rules of [the Mac app's](../docs/macos/new-session.md). Nothing exists on the host until `send`, which sends one plan.
  `workspace.ts` has its rules of branches and worktrees, `agent-options.ts` the ones of models and reasoning, `drafts.ts` turns a plan into a draft.
- `places.ts`: what there is to choose from besides the projects: GitHub's repositories, the host's folders, a new project's name.
- `attachments.ts`: copies the files of a message box to the host. Any message box can use it.
- `conversation.ts`: one session's transcript, the message being written, its approvals and options, and what the person does (send, answer, interrupt, go on with a preparation or cancel it). `activityOf` says what the session is doing.
- `store.ts`: a value with listeners, and reads that run one at a time. `fake.ts` is the service the tests play.

`src/connection/web/client.test.ts` runs all of it against the real sessions service with a fake agent.

## Using one more request

1. Mark it `used` in `connection/requests.ts`.
2. Name it in `SessionsReplies` (`src/sessions/replies.ts`), which takes its type from the code that answers.

## Rules

- `connection/protocol.ts` is the only file that imports from Carrier's `src/`, and only types.
- The types of Node are visible here because those files need them; nothing of Node exists in the page.
- No text of an agent is ever put in the page as HTML: whoever runs a script here can drive the machine.

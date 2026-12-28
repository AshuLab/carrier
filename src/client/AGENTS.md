# client

What more than one TypeScript client of the services uses: the web page (`web/`) and the calls of phones (`src/call`).
State and rules, with no React and no browser API, as [`web/src/core`](../../web/AGENTS.md), which keeps what only the page uses and describes each folder.

- `connection/`: the hello, the requests and the replies of a service, over any transport.
- `audio/` and `call/`: the voice call over the audio core.
  The microphone and the speaker are ports: the browser's in the page, a phone's in `src/call`.
- `host/`, `sessions/`, `chat/`, `message/`: a host with its sessions and conversations, as far as a call needs them.
- `preferences/` and `copy/`: with what `pnpm design` generates.
- `base/`: what the rest is made of.

A file comes here from `web/src/core` when something outside of the page needs it, with its tests, and takes nothing from `web/`: `web/src/structure.test.ts` checks it.
The `fake.ts` files are for tests and are left out of the build.

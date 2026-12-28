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

What each folder of `core` has is in [its guide](src/core/AGENTS.md).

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

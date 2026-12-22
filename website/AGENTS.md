# website/

The public site of Carrier, made with [VitePress](https://vitepress.dev). It is a curated description of what the app does, for people who use it.
It is separate from `docs/`: that folder is how we develop (ADRs, specs, research, the solve flow) and is never published here.

- One page is one `.md` file. A new page also goes in the `sidebar` of `.vitepress/config.mts`.
- The sidebar has one group per area of the app: Get started, Sessions, The conversation, The message box, Files, Terminal, Projects, Dictation, Usage, Fleet, Server and machines, Carrier for iPhone, Agents and accounts, Your Mac, Settings and Reference. A page goes in the group of the area where the person does the thing; the folder of a group is a short kebab-case name (`conversation/`, `server/`, `agents/`). The folder of Carrier for iPhone is `iphone/`: it describes the app in `ios/`, a client of the servers, and what runs on a server stays in `server/`. Its subfolders follow the app's tabs, and its pages use the app's words: "Remote Hosts" and "host", not "server". `features.md` is the one-page tour, not a doc.
- A subsection is a folder: when a group has subgroups (today Sessions, The conversation, Fleet, Server and machines, Carrier for iPhone), each subgroup is a subfolder named like it (`sessions/organize/`, `fleet/roles/`) and each page is one file in it. The group's `Overview` (`index.md`) stays at the top of the group folder. The sidebar subgroups and the folders must match, so a page's URL tells where it lives. Groups with few pages stay flat; split one when it passes about eight pages that fall into clear steps.
- A page answers one question and its title is the action ("Fork a session"). A group with a concept has an `index.md` Overview that explains it and links to the actions.
- A page marked `> Draft. To add (0.37.0): ...` already exists and needs that fact written in; the marker names the release that brought it, or `unreleased` while it is only on `main`. Remove the line when it is written.
- Commands and configuration keys live only in `reference/`; other pages link there, they do not copy.
- A page not written yet starts with `> Draft. This page answers: ...`. `grep -rl "> Draft" . --exclude-dir=node_modules` lists what is left; remove the line when the page is written.
- Keep a page short and plain, with no internal names (ADR numbers, slice or epic ids of our own work).
- Pictures go in `public/` and are linked as `/name.png`. Copy them; do not link into `docs/`.
- English only, like the rest of the repo.
- A change a person can see in the app updates its page here in the same change. The facts come from `README.md`, `docs/macos/` and the code: check them, do not invent.
- `pnpm install && pnpm build` in this folder must pass (it fails on a dead link). `pnpm dev` serves it.

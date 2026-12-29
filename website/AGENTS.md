# website/

The public site of Carrier, made with [VitePress](https://vitepress.dev). It is a curated description of what the app does, for people who use it.
It is separate from `docs/`: that folder is how we develop (ADRs, specs, research, the solve flow) and is never published here.

- One page is one `.md` file. A new page also goes in the `sidebar` of `.vitepress/config.mts`.
- The site has five sections, each a folder with a tab in the top bar and a sidebar of its own. A page goes where the thing runs or where the person does it:
  - `mac/`: the macOS app, one group per area of its window.
  - `iphone/`: Carrier for iPhone and iPad, the app in `ios/`. Its subfolders follow the app's tabs, and its pages use the app's words: "Remote Hosts" and "host", not "server".
  - `web/`: Carrier in the browser (`carrier web`) and the desktop app, which are one page. It says only what is different from the Mac app, and links to `mac/` for the rest.
  - `server/`: what runs on the machine that has the agents, whichever app looks at it: running and opening it, devices, agents and accounts, the terminal commands and `reference/`.
  - `fleet/`: the loop that ships epics on a server.
  `what-is-carrier.md` sits above the five.
- A group is a folder with a short kebab-case name, and a subgroup is a subfolder named like it (`mac/sessions/organize/`, `fleet/roles/`). A group's `Overview` (`index.md`) stays at the top of its folder. The sidebar and the folders must match, so a page's URL tells where it lives. Groups with few pages stay flat; split one when it passes about eight pages that fall into clear steps.
- A page answers one question and its title is the action ("Fork a session"). A group with a concept has an `index.md` Overview that explains it and links to the actions.
- A page marked `> Draft. To add (0.37.0): ...` already exists and needs that fact written in; the marker names the release that brought it, or `unreleased` while it is only on `main`. Remove the line when it is written.
- Commands and configuration keys live only in `server/reference/`; other pages link there, they do not copy.
- A page not written yet starts with `> Draft. This page answers: ...`. `grep -rl "> Draft" . --exclude-dir=node_modules` lists what is left; remove the line when the page is written.
- Keep a page short and plain, with no internal names (ADR numbers, slice or epic ids of our own work).
- The Home is a landing page: its headline is in `index.md`, its sections and their words in `.vitepress/theme/Landing.vue`, the Mac captures under the headline in `HomeTour.vue`, the apps to choose from and their downloads in `HomeApps.vue`, the iPhone, iPad and Duo ones in `HomeShot.vue`. Every capture (`public/home-*.webp`) is the real app with one made-up shop in it: a new one tells the same story. The line "New in X.Y" of `Landing.vue` is written by hand: change it with each release that brings something to show. Say only what a release already does. The build does not check the links of those components.
- Pictures go in `public/` and are linked as `/name.png`. Copy them; do not link into `docs/`.
- English only, like the rest of the repo.
- A change a person can see in the app updates its page here in the same change. The facts come from `README.md`, `docs/macos/` and the code: check them, do not invent.
- `pnpm install && pnpm build` in this folder must pass (it fails on a dead link). `pnpm dev` serves it.

# desktop

The desktop app: an Electron window on the page of [`web/`](../web/AGENTS.md), served by a `carrier web` of its own ([ADR 0116](../docs/adr/server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md)).
It has no screen and no rule of Carrier: a thing the browser can do too belongs in `web/`.
What other Electron apps ran into, and what waits for the next stages, is in [the notes](../docs/research/desktop-app.md).

`pnpm desktop` builds the page and the app and opens it; set `CARRIER_HOME` to a scratch folder first.
It runs the Carrier of this clone with the `node` of the PATH.
The Linux installers are made but not published ([ADR 0119](../docs/adr/release/0119-the-desktop-app-for-linux-ships-as-an-appimage-and-a-deb-and-takes-only-updates-signed-with-the-update-key.md)).

## Tree

- `start.ts`: opens the app from this clone, on a Mac from a copy of Electron with the name Carrier Dev Electron, which tells it from the Mac app's Carrier Dev, and its icon.
- `src/main.ts`: the only file that puts the rest together, and the life of the app: one copy for each Carrier folder, what quitting waits for, what is asked when something fails.
- `src/carrier/`: the `carrier web` it runs.
  `run.ts` is one run (`carrier web --attached`), `keep.ts` starts another when it ends by itself, `port.ts` has the port of the page, `program.ts` which Carrier it is (an installed app runs a copy of the one inside it) and `environment.ts` the PATH it gets.
- `src/window/`: `main-window.ts` is the window and how its page comes back, `floating.ts` the one over the other apps, which the page opens empty and draws (`place.ts` is where it goes), `guard.ts` what the page may do and `links.ts` where an address opens.
- `src/bridge/`: what the page can ask of the app.
  The types are the page's (`web/src/platform/desktop-bridge.ts`), `messages.ts` checks each message, `preload.ts` is all the page sees of Electron and `bridge.ts` hears only the page of the window.
- `src/system/`: what is done with it: the tray (`tray.ts`; `symbols.ts` has the drawing and colour of each line, `tray-icon.ts` the pictures of the Mac's icon, `bitmap.ts` how they are coloured, and `tray-host.ts` whether there is a tray), holding the machine awake, the keys that work in any app (`global-keys.ts`; `key-up.ts` says when the held ones are let go), opening at login and what macOS lets the app do (`permissions.ts`).
  `paste.ts` puts what was dictated where the cursor is in another app. It and `key-up.ts` use what macOS has and Electron does not give, with a script of `osascript` (`mac-script.ts`), which acts with the app's own permission.
  `system.ts` puts them together.
- `src/update/`: how an installed app replaces itself.
  `updates.ts` has the steps and nothing of Electron, `feed.ts` finds and downloads a release, `signature.ts` says whether it is ours, `install.ts` puts it in place and opens it again, and `this-app.ts` picks them for this copy.
  On a Mac it only says there is one, and downloads it in the browser (`release-page.ts`).
  When to look and what to offer is in `web/src/core/updates`.
- `electron-builder.ts`: the installers.
- `assets/`: the icon of the app, `icon.png` and `icon-dev.png` for one run from a clone (`src/icon.ts` picks it for the window, `start.ts` for the Mac's Dock): to change it, replace the file.
  They come from the Mac app's (`macos/Resources/Compiled`).
  Besides, the icon of the tray, drawn from `carrier-mark.svg`: `tray.png`, and for the Mac its body and the two stripes of its trail apart (`tray-*.png`, two pixels to the point), which blink while epics run.
- `src/menu.ts`: the menu bar and the menu of the Dock icon, as the page says them (`web/src/core/app-menu`), in its language and with the person's keys.
  A key goes to the page first, and to the menu only when the page leaves it.
- `src/attempts.ts`: how many times something is tried again before the person is asked.
- `test/`: the real app over a throwaway Carrier folder.

## Rules

- The page runs in the sandbox, with no Node, and shows no other address.
  It opens no other window but the floating one, which is empty and by its name.
  What it needs of the machine it asks of `src/machine` over HTTP, like in the browser; only what belongs to the window or to the app goes through Electron.
- A new thing for the page to ask is a type in `desktop-bridge.ts`, a line in `messages.ts` and its place in `system.ts`; the rule of when to ask it is in `web/src/core`.
- What an item of the tray does is told by a name and not by its place: a menu can be open while it changes.
- What was dictated goes to a script over its input and never on a command line, which every program can read.
- The window has no bar of its own: the page draws it (`window-bar` in `web/src/index.css`, the top of the sidebar and `PageHeader`), and leaves room for the system's buttons.
- On a Mac the window is born see-through and only its vibrancy changes: one made see-through later leaves on screen what the page moved.
- Closing the window hides it where something can bring it back (the Dock, or a tray), and quits where nothing can.
- Before it quits, the app asks the page to keep what is written and waits for it, five seconds at most: Chromium ends a page that closes after half a second, and one that was busy lost its draft.
- When the page goes, what it held goes with it: the machine is let go.
- The port is chosen once and kept: the browser keeps the preferences by address, so another port would lose them.
- The token is given to Carrier over its input, never on its command line, and is the same for every run of it, so the page reconnects without loading again.
- Carrier ends when its input does. That is what leaves none behind when the app is killed: never hand that pipe to another process.
- The name of the floating window is the one thing of `web/` that is not a type.
- Only `src/config`, and the types of `src/connection/web/attached.ts`, are imported from Carrier's `src/`.
- Files that import `electron` have no unit test: what can be decided without it is in a file apart (`links.ts`, `attempts.ts`).

## Tests

`pnpm test` runs the unit tests.
The real app: `pnpm build:web && pnpm --filter ./desktop build && CARRIER_IT_DESKTOP=1 pnpm exec vitest run --config vitest.integration.config.ts desktop`.
It opens no window (`CARRIER_DESKTOP_HIDDEN=1`) and plays no sound.

## Installers

For a Mac, on a Mac, with the engine that `macos/build-app.sh` left inside the native app or one of `build-engine-aot.sh` ([ADR 0120](../docs/adr/release/0120-the-desktop-app-for-the-mac-ships-as-a-disk-image-beside-the-native-one-and-says-when-there-is-a-new-version.md)):

```bash
scripts/build-desktop-mac.sh --engine /tmp/carrier-engine --arch arm64 --out /tmp/Carrier-Desktop.dmg   # or x86_64
scripts/check-desktop-mac.sh
```

The release makes it too; what it may ask of macOS is in `mac.entitlements`.

On a Linux machine, for its own architecture:

```bash
scripts/build-engine-aot.sh --out /tmp/carrier-engine
scripts/build-desktop.sh --engine /tmp/carrier-engine --arch arm64   # or x64
scripts/check-desktop.sh
```

The last one installs the `.deb`, runs the tests above on both installers and removes it.
The workflow `desktop-linux.yml`, run by hand, does the same on both architectures and signs what it made; it publishes nothing.

A Mac cannot run them, and the app packed for the Mac tries all that is not of Linux.

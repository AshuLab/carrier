# The desktop app: what other Electron apps ran into

Read on 2026-12-26 from the source of [T3 Code](https://github.com/pingdotgg/t3code) and [Orca](https://github.com/stablyai/orca), both MIT, for ideas only: no code of theirs is here.
Both run agents and keep the work in a process apart from the window, like Carrier.

## Used already

| Problem | What is done here |
| --- | --- |
| A process left behind when the app is killed (T3 Code stops its children by hand on each way out) | Carrier ends when its input does |
| Quitting before the background process has stopped | The windows close, then Carrier ends, then the app; after 3 seconds it is killed |
| A page that crashes stays blank (T3 Code loads it again, at most 3 times a minute) | The same limit, for the page and for Carrier, and then the person is asked |
| A link written by an agent opens a file or another app | Only `http` and `https`, and only in the person's browser |
| A Linux desktop can have no tray, and a hidden window could not be brought back | The app asks the desktop, and closing the window there quits |
| A click on a notification with the window hidden | The page asks for the window first |
| Electron does not open an app at login on Linux | A file in the person's autostart folder |
| A page is not told where a dropped folder is | The bridge says it, only for what the person gave the page (`pathOf`) |
| A file dropped outside the message box opens in the place of the page | The page refuses it, in the browser too |
| Checks that take the focus of the person's screen (Orca forbids them) | `CARRIER_DESKTOP_HIDDEN=1` |

## Waiting for a later stage

| Stage | What to expect |
| --- | --- |
| Installer | Electron cannot tell whether macOS lets the app notify, so the first run offers the system's settings and does not say it is allowed. Without a signed app macOS may show no notification |
| Installer | An app opened from the Finder or a launcher does not get the PATH of the shell, so `claude`, `codex`, `git` and `gh` are not found: the Mac app already solves it (`ShellDetector.swift`), and T3 Code asks the login shell with a time limit |
| Installer | In an AppImage the program's files go away when the app ends, so a sessions service started from inside it would break: Carrier has to run from a copy outside |
| Installer | Orca holds its native modules to glibc 2.31 (Ubuntu 20.04), or they fail at the start on older systems |
| Installer | A graphics driver that keeps failing can end the whole app on Linux; T3 Code turns that limit off once Chromium draws without it |
| Updates | The updater quits the app its own way, and a quit that waits for something can break it |

## Not taken

- T3 Code serves its page from an address of its own; [ADR 0116](../adr/server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md) says why this app does not.
- Both have a large bridge between the page and Electron. Here the page asks `carrier web` for what it needs, and the bridge has only what belongs to the window and the app.
- Both remember the window's place with code of their own. Electron 45 does it (`windowStatePersistence`, still marked experimental).

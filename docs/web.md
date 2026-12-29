# Carrier in the browser and the desktop app

`carrier web` opens Carrier in the browser of the machine it runs on, a Mac or Linux.
The desktop app, Carrier Desktop, is the same page in a window of its own, with what a browser cannot do.
Both are clients of the same services as the Mac app, over the same Carrier folder, so they show the same sessions and can be open at the same time.
Their screens follow the Mac app's, so [its docs](README.md#the-macos-app-by-area) say how each area works; this page says what is different.

## Opening it

- **In the browser**: run `carrier web` and keep it running; Ctrl+C ends it.
  Run again, it opens another tab of the one that runs, and `--port` chooses another port than 47780 ([the command](cli.md)).
- **The desktop app**: a disk image for the Mac, from macOS 13 ([install](install.md)).
  It runs a `carrier web` of its own, on a port from 47781 to 47799 that it keeps.
  Its Linux installers are made but not published ([releasing](releasing.md#the-desktop-app-for-linux-not-released-yet)).

The sessions service and the audio core start when the page needs them, and Fleet only when the person starts it.

## Who gets in

It listens on 127.0.0.1 alone, so no other machine reaches it.
There is no login screen: each run makes a token, and the link it opens gives it to the page once, within two minutes.
Another page of the browser has neither the token nor the same origin, and is refused.
Why: [ADR 0117](adr/server/0117-the-web-client-is-served-on-this-machine-behind-a-token-and-its-server-does-what-a-page-cannot.md) and [ADR 0116](adr/server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md).

## What each one has

| | Mac app | Desktop app | Browser |
| --- | --- | --- | --- |
| Sessions, files, usage, projects, Fleet | Yes | Yes | Yes |
| Terminals | Yes | No | No |
| Dictation and calls | Yes | Yes | Yes |
| Shortcuts that work in any app | Yes | Yes | No |
| Menu bar or tray, keep awake | Yes | Yes | No |
| Notifications | Yes | Yes | While the tab is open |
| Updates | By itself | On a Mac it says when there is one | With the `carrier` command |

`web/src/core/preferences/capabilities.ts` is the list the page itself goes by.

Dictation and calls use the models of the [audio core](glossary/audio.md) of this machine, which are downloaded when the person asks for them and need no Apple chip.

## Other hosts

They are added in Settings › Remote Hosts, and the list is this client's own, apart from the Mac app's.
The page asks for a host by its id, and `carrier web` opens the connection: the page never has the token of another host.
A message can name one with `@`, as in the Mac app: the page asks the person, and `carrier web` gives the session's server the address and the token (`allowHost` of [`src/machine`](../src/machine/AGENTS.md)).
The rules are in [the spec](specs/sessions-across-hosts.md).
The speech models are always those of the machine of the page.

## Where it keeps things

- `<folder>/web/`: `web.json` (the port and the key of the one that runs), `hosts.json` (the other hosts, with their tokens), `logs/`, and what was dictated (`dictations.jsonl`, `dictation-statistics.json`, `dictation-audio/`).
- `<folder>/desktop/`: the desktop app's browser, with its preferences, its port, its log and the copies of the Carrier it brings.
- The browser keeps the preferences, the lists and the end of each conversation, to open fast and to read with no connection.
  Settings › General says how much they take, limits them and clears them.

How it is made is in [`web/AGENTS.md`](../web/AGENTS.md) and [`desktop/AGENTS.md`](../desktop/AGENTS.md).

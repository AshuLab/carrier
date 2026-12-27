# What a web client needs to do everything the macOS app does

Read on 2026-12-25 from the sources, the docs of each area (`docs/macos/`) and the requests of both services, for a client in the browser (`carrier web`) that Electron wraps later.
It is about the base, not the interface: for each thing the app does, who does it today and what a web client lacks to do it.
It was read, not run, except where it says so.

## The three kinds

- **Ready**: a service does it and a client only asks. The web client has to write its side, nothing in Carrier changes.
- **Base missing**: the macOS app does it by itself, in Swift, so no other client can. Something has to be built outside the app first.
- **Of the client**: each client has its own, by nature.

## Ready

The sessions service answers 106 requests and the engine 16, and the bridge of `carrier web` passes any of them through.
The page can ask any of them, with the types Carrier gives each reply.

| Area | Requests |
|---|---|
| Sessions: list, state, archive, rename, pin, snooze, seen, titles | `list`, `subscribe`, `archive`, `delete`, `rename`, `pin`, `snooze`, `seen`, `regenerateTitle` |
| Conversation and streaming | `subscribe { sessionIds }`, `events` |
| Acting on the agent | `send`, `answer`, `interrupt`, `stopTask`, `setOption`, `switchAgent`, `fork`, `resume` |
| New session, its preparation and the drafts of the message boxes | `open`, `retryPreparation`, `cancelPreparation`, `setDraft`, `saveNewDraft` |
| Attachments | `beginAttachment`, `putAttachmentChunk`, `finishAttachment` |
| Files and diffs of a session | `sessionRoot`, `sessionFolder`, `sessionFile`, `sessionSearch`, `sessionChanges`, `sessionDiff` |
| Projects, clones, branches, worktrees, icons, actions | `listProjects` and the project requests, `listDirectory` for the folder chooser |
| Accounts, models, usage and quotas | `providers`, `offers`, the account requests, `usage` |
| Settings of the server: sessions, roles, identities, behavior, watching, skills, creating `engine.json` | the config requests; the service is the one that writes the files |
| Fleet: epics, events, files, resume, recover, pause, stop | the engine's socket. It sends no change notices, so a client polls, as the app does |

## Base missing

| What | Who does it today | What has to exist |
|---|---|---|
| **Terminals**: standalone, tabs and splits, the drawers of a session and of an epic, Continue in Terminal | The app runs each shell in its own process (`macos/terminal`) | A terminal service that owns the shells: open, write, resize, read again after a reconnection, close. [The glossary](../glossary/server.md) already names a terminal host as a later service |
| **Signing in to and updating an agent** (Providers) | The app opens a terminal with the command (`ProviderTerminal.swift`) | The terminal service, with the command built by Carrier from its closed list |
| **Dictation in the message box** | The app: microphone, three recognizers for Apple systems (SpeechAnalyzer, FluidAudio, WhisperKit), models | The speech models run in the audio core (`src/audio`). The page has the microphone, the dictation over it and its models (`web/src/core/dictation`, `web/src/core/audio`); the button, its widget and the Settings page come with the design |
| **Dictation history, statistics, audio and cleanup** | The app, in files of `<folder>/app/state`, and HTTP to LM Studio or Ollama | Nothing: `src/machine` keeps the web's own files, apart from the app's, with the audio of each dictation while the person keeps it, and asks the model servers |
| **Voice calls** (0.42.0) | The app: microphone with echo cancellation, Parakeet, Kokoro or Qwen3-TTS, a floating control and shortcuts in any app | The design. The call, its ears and voice over the audio core (`web/src/core/call`) and, in Electron, the menu, the shortcuts in any app and the control over the other apps (`web/src/core/floating`) are written; nothing was tried with a real microphone and speaker |
| **Starting the sessions service** | The app runs `carrier sessions-host` | Nothing: `carrier web` does it (run and seen working) |
| **Starting Fleet** | The app runs `carrier start` | Nothing: `carrier web` does it (`startFleet` of `src/machine`, run and seen working) |
| **Sharing this machine** (`carrier server`: on, off, at login, devices, new token) | The app runs the commands | Nothing: `src/machine` answers it with the same commands. Starting at login is not the page's: it is said and not changed, and Electron does it as the app. Only read on a real machine, never turned on from the page yet |
| **Onboarding checks** (programs and versions, `gh` login) | The app looks by itself (`ProgramProbe`, `BrewRunner`) | Nothing: `programs` of `src/machine`, and the agents from the sessions service |
| **Remote hosts** | The app connects to each one with a token from the Keychain | Nothing: `carrier web` connects to them for the page, with the list and the tokens in `web/hosts.json` (tested against a real `carrier server` on the same machine, not on another one) |
| **Keep awake** | The app (IOKit) | Nothing: Electron holds the machine and the page has the rules; the browser does not offer it. Its shortcut in any app works; the page that records it comes with the design |
| **The page in every install** | | Nothing: the npm package and the Bun executable (Homebrew, the app, the server tarball) carry it, and `scripts/check-engine-aot.sh` asks the executable for it |

## Of the client

| What | In the browser | In Electron |
|---|---|---|
| Preferences of look, chat and keys | Kept by the page (`web/src/core/preferences`); the schema and defaults are in `design/preferences.json` | The same |
| Copy and colours | The copy is generated from `design/`; the colours are emitted and tested, and are written with the design | The same |
| Messages put aside, recents, the last host, how the files were left | The browser's storage (IndexedDB for the files of a message) | The same |
| Cache of the conversations | Not kept: the page is on the same machine as its service, and what an agent wrote would stay on disk under the page's origin, with a limit and a way to delete it to be built | To be decided |
| Attaching files | The button, dropping and pasting; each is copied to the host, as on the Mac. One of a message that was sent is read again from the host (`sessionFile` with `attachment`), also when the host is another machine, which the Mac app does not do | The same |
| Attaching a folder by its path | No: a page is not told where a folder is, and it says so. It could be chosen from the host's own listing (`listDirectory`) | Dropped or pasted, for a session of this machine. The button takes only files, and Carrier's own folder is not refused as on the Mac |
| Notifications | With a tab open and permission given (`web/src/core/notifications`); the count goes in the tab's title | The system's |
| Shortcuts in the window | Yes, except the ones the browser keeps | All |
| Menu bar or tray, badge, opening at login | No | Yes; the menu has no terminals yet |
| First run | The same steps, with the permission to notify | The same, with the Mac's permissions for the agents; the accent and opening a command in a terminal are missing |
| Updating itself | No | To be built (the lock is the iPhone app's, not the Mac's) |
| Global shortcuts | Not possible | Yes, for keep awake, calls and dictation (`globalKeys`); dictation only toggles, and Linux under Wayland can refuse them |
| A window over the other apps, for a call and for dictation in any app | Not possible | Yes. Linux under Wayland places it where it wants, and may not keep it on top |
| The microphone and the speaker | Chosen and tested, by the names the browser gives once the microphone is allowed; Firefox and Safari may not let the speaker be chosen | The same |
| The sounds of dictation in any app | Not possible | Yes, made by the page: the Mac's own are Apple's |
| Global dictation (paste in any app) | Not possible | The text is copied and not pasted |
| Showing a file in the Finder | Through a request (`showFile`), on the same machine; on Linux, the folder it is in | The same |
| Opening a file with its app | ⌘ or Ctrl and a click on a file an agent named, through a request (`openFile`): only a folder or a file that cannot run, by what it is and not by its name; anything else is shown where it is, as on the Mac | The same |
| The menu of a session, times, and what the Chat page of Settings changes (send key, tools, reasoning, footer) | The rules are written and tested (`sessions/menu.ts`, `preferences/time.ts`, `chat/look.ts` of `web/src/core`); no page uses them yet | The same |
| Starting the sessions service when the page opens | Yes, unless the person turned it off (`server.startOnOpen`); then a button does it | The same |
| Starting Fleet when the app opens | No: a tab is not an app that opens | Yes |
| Pages of Projects and of most of Settings (accounts, sessions, roles, repositories, behavior) | What they do is written and tested against the real service (`web/src/core/projects`, `web/src/core/settings`); no page draws it yet | The same |

One interface serves both: what only Electron can do is written in the same code, its Settings pages included, and is not visible in the browser.
For that, the client asks its platform what it can do (`keepAwake`, `startAtLogin`, `globalDictation` and so on) and never asks whether it is Electron.

## Older systems

The app needs macOS 26.
[Bun](https://bun.com/docs/installation.md), which the engine's executable is made with, asks for macOS 13, and Electron 45, the one [`desktop/`](../../desktop/AGENTS.md) uses, asks for macOS 13.0.
Neither was tried on an old Mac.

## What the base is made of

1. A typed client of both services, with the types of the requests and replies from Carrier's source.
2. A terminal service, beside the engine and the sessions service, so a remote host's terminals come with it.
3. A place for what belongs to the machine and not to sessions or epics: start Fleet, share, checks, keep awake, remote hosts.
4. A speech service, or a part of 3, for dictation.

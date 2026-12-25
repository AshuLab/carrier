# macos

The code map of `Carrier.app`: where each area lives in the code and what is tested.
How to build, test and run it is in [README.md](README.md); what each area does for the person is in `docs/macos/` ([the list](README.md#what-the-app-does)); how it looks is in [ui](../docs/ui.md).

## Packages and the tree

A SwiftPM package for macOS 26+: `Carrier` (AppKit shell) and `CarrierTests` (Swift Testing), on top of `CarrierCore` (library) and `CarrierUI` (library, the pieces), which live in the package [`../apple`](../apple/AGENTS.md) with `CarrierCoreTests` and `CarrierUITests`.
A dependency points down only ([ADR 0052](../docs/adr/design/0052-the-macos-app-is-split-into-three-targets-by-layer-and-each-target-by-area.md)); the areas are Lifecycle, Sessions, Chat, Epics, Fleet, Projects, Terminal, Dictation, Usage, KeepAwake, Updates and Settings.

- `apple/Sources/CarrierCore/<Area>/`: clients, rules, what a view shows, with no SwiftUI or AppKit; `Platform/` has the protocols for what only the machine does, `Connection/` the sockets, `Server/` the transports and the connection to a service of a server ([ADR 0069](../docs/adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md); nothing outside it opens a socket for a new request), and `Projects/` asks the host a project is on and never reads this Mac's disk ([ADR 0071](../docs/adr/server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md)), `Theme/`, `Copy/` and `Settings/` the generated tokens, words and preference keys (`pnpm design`), `Support/` and `Fixtures/` what is shared.
- `Carrier/App/`: the composition root (`AppDelegate`, `MainMenu`, `PanelModel`, the window), where the controllers are built.
- `Carrier/Features/<Area>/`: thin views and the models only they use.
- `Carrier/Platform/`: the implementations of `CarrierCore/Platform/` and every framework import.
- `apple/Sources/CarrierUI/`: the pieces of [ui](../docs/ui.md); a piece cannot name a type of `Carrier/`, the compiler refuses it ([detail](../apple/AGENTS.md#carrierui)).
- `terminal/`: Carrier's own terminal, a separate Swift package on libghostty-vt (not committed: `terminal/fetch-vt.sh` downloads it); only `Carrier/Platform` imports it. Its own `AGENTS.md`, build and CI steps: [detail](terminal/AGENTS.md); decision: [ADR 0064](../docs/adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md).

Where a file goes: a Settings page that changes one area lives in that area, one about Carrier's config or the app as a whole in `Features/Settings/`; a file that needs a platform framework and also draws is split in two; a test goes to the folder of what it tests.
No view starts a process, reads or writes a file or opens a socket: it asks a model.
What each area does is in its doc under `docs/macos/` ([the list](README.md#what-the-app-does)), and the code map and tests of lifecycle, epics, fleet, dictation, terminal and keep awake are in its "Where it lives in the code" section (keep awake: "Code and tests"):
[lifecycle](../docs/macos/lifecycle.md) (Lifecycle), [app-shell](../docs/macos/app-shell.md) (App), [sessions](../docs/macos/sessions.md), [chat](../docs/macos/chat.md), [new-session](../docs/macos/new-session.md), [epics](../docs/macos/epics.md), [files](../docs/macos/files.md), [fleet](../docs/macos/fleet.md), [projects](../docs/macos/projects.md), [terminal](../docs/macos/terminal.md), [dictation](../docs/macos/dictation.md), [usage](../docs/macos/usage.md), [keep-awake](../docs/macos/keep-awake.md), [notifications](../docs/macos/notifications.md), [palette](../docs/macos/palette.md), [settings](../docs/macos/settings.md) with [Server](../docs/macos/settings-server.md) and [Remote Hosts](../docs/macos/settings-servers.md).

## First-run onboarding

What it does, where it lives in the code and its test seams: [onboarding](../docs/macos/onboarding.md#where-it-lives-in-the-code).
The flow starts the server with `SessionsHostStarter.checkWithoutAlerts`, never `checkAtOpen`, so nothing pops over it.
While it shows, `WindowController` leaves the selection, the sidebar and the window's shortcuts alone (`onboardingShows`).

## Tests

The gated recognizer tests (`{Apple,FluidAudio,WhisperKit}RecognizerTests`) run only with `CARRIER_IT_DICTATION` naming a folder laid out as the app keeps its models ([layout](../docs/macos/dictation.md#speech-models)).
The tests of calls with the real models run only with `CARRIER_IT_CALL` naming a folder for the pictures and recordings they make, and the ones that call also need `CARRIER_HOME` in `/tmp/carrier.*` with its sessions service running.
The live shell test (`CarrierTerminalStoreTests`) spawns a real shell in a `CarrierTerminal` session offscreen, only with `CARRIER_IT_TERMINAL=1`.
A test finds the fixtures (`apple/Tests/Fixtures`, shared with the engine's tests), its package's `Sources` (and `apple/Sources`) and the repository root with `testPaths()` (`TestPaths.swift` of each test target), never by climbing from `#filePath`, so a file can move to any depth.
A test that scans the sources reads every subfolder and fails when it scans fewer files than a minimum (`swiftFiles(under:minimum:)`), and finds a source file by its name, not its path.
Every test deletes its temporary files, even on failure; once a task is committed and pushed, delete your own worktree's `.build`.

## Dev build and release build

`build-app.sh` with no version makes the dev build, with a version the release build ([CONTRIBUTING](../CONTRIBUTING.md#developing-against-a-throwaway-folder)).
`CarrierChannel` in the plist is `dev` or `release`; `isDevBuild` (`Carrier/App/AppDelegate.swift`) reads it, and a dev build has no `SUFeedURL`, so `AppUpdater.start` does not start the updater.
A release embeds the engine (`Contents/Resources/engine`, no Node.js), a dev build only with `CARRIER_EMBED_ENGINE=1`; `carrierPath` finds it before Homebrew's ([lifecycle](../docs/macos/lifecycle.md#which-carrier-runs-and-under-which-node)).
`scripts/check-app.sh` asserts id, channel, feed and engine for both; a new difference goes into `build-app.sh` and that script; signing is `sign-app.sh`.

## Icons

What the person sees: [the app shell](../docs/macos/app-shell.md#file-icons).

File icons: a folder of `CarrierCore/Resources` per set (`SOURCE.txt`, `scripts/update-file-icons.mjs`); `build-app.sh` fails when the app lacks an icon or a licence.
Interface icons: `AppIcon` in three sets (`IconSets.swift`, `IconsTests`), drawn by `Glyph`.

## Settings

The window is `SettingsWindow.swift`, a page's pieces `CarrierUI/` ([settings](../docs/macos/settings.md)); `SettingsIndexDriftTests` keeps the search's `settingsIndex` in step with them.
The Components window of the development build (`Carrier/Features/Components/`) is looked at, not tested ([ui](../docs/ui.md#the-components-window)).
Where each page lives in the code and what is tested (Providers, Projects, Roles, Sessions): [settings](../docs/macos/settings.md#where-the-pages-live-in-the-code).
Writes of Watching, Behavior, Roles, skills and extra reviewers go to the sessions service, engine stopped or running (`EngineConfigSender`); a host older than the app is refused in words that say to restart it.

### Preferences

The keys, their types and defaults are `design/preferences.json`, generated into `CarrierCore/Settings/Preferences.generated.swift` (`pnpm design`).
Views read and write a preference with `@AppStorage(Preference.<name>)`, the initializers of `CarrierUI/Modifiers/PreferenceStorage.swift` (`PreferenceStorageTests`); code that is not a view uses `AppPreferences`.
`CarrierCore/Settings/` is the only place that touches user defaults: `scripts/check-structure.sh` fails on `UserDefaults.standard` or a literal `forKey:` anywhere else, and lists the state it leaves out (the per-session `chat.*.<id>` keys).
`PreferenceKey` is named `CarrierCore.PreferenceKey` in a file that imports SwiftUI, which has a protocol of that name.

## New session

What the person sees: [new session](../docs/macos/new-session.md).

The logic is `NewSessionModel` (`choose(_:)`, `choose(repo:)`, `choose(folder:)`, `choose(newProject:)`, `watch`), which the shared `AddProjectSheet.swift` drives in `ProjectSheetMode.newSession` (`NewSessionTests`); `AppDelegate`'s wiring is untested.
The worktree choice is `CarrierCore/Projects/WorktreeChoice.swift` (pure values over the `workspace` reply; `WorktreeChoiceTests`, golden files).

Scratch (ADR 0105) is entered through `NewSessionModel+Scratch.swift` and `PanelModel.scratchStart`, made where a page is made.
The Scratch group's + is `SessionsRows.scratchAdd`; its Settings group shows only when `HostConnections.thisMacOffersScratch`.

## Conversation

What the person sees: [sessions](../docs/macos/chat.md#conversation).

Finder and pasteboard are untested.
`CarrierCore/Connection/SessionsLink.swift` reads the sessions service ([how](../docs/macos/sessions.md#how-the-app-reads-the-sessions-service); `SessionsLinkTests`).

## Platform adapters

Each thing only macOS can do is a protocol of `CarrierCore/Platform/` implemented in `Carrier/Platform/`, and `scripts/check-structure.sh` fails when a file outside `Carrier/Platform/` imports a framework only macOS has or calls a symbol with one of their prefixes (the lists are in the script).
`KeepAwakeAssertion` (`SystemKeepAwakeAssertion`, IOKit), `GlobalShortcut` (`SystemGlobalShortcut`, Carbon), `Clipboard` (`SystemClipboard`), `Updater` (`AppUpdater`, Sparkle), `NotificationCentre` and `NotificationPermissionReader` (`SystemNotificationCentre`): the models over them take the protocol (`KeepAwakeControllerTests` and `GlobalDictationControllerTests` use a fake; the real assertion has `SystemKeepAwakeAssertionTests`).
Controllers are built where used; views take the protocol from `SettingsWindow` and `PanelView`.

## Calls

A prototype, listed only by a development build (`SettingsPage.listed`, `isDevBuild`).
`CallController` holds the call and `CallController+Connect` opens the operator's session; `CallModels` loads the ears (`CallListener`) and the voice (`CallVoices`) and lets them go after five minutes with no use; `CallAudio` is the microphone and the speaker; the rules of a turn are in `CarrierCore/Call/`.
Nothing is downloaded without a click: the pointer over Call only loads what is on disk.

## Embedded terminal

Where it lives in the code and what is tested, Settings › Terminal included: [terminal](../docs/macos/terminal.md#where-it-lives-in-the-code) ([what the page does](../docs/macos/terminal.md#settings--terminal)).

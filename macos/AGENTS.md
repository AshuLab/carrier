# macos

The code map of `Carrier.app`: where each area lives in the code and what is tested.
How to build, test and run it is in [README.md](README.md); what each area does for the person is in `docs/macos/` ([the list](README.md#what-the-app-does)); how it looks is in [ui](../docs/ui.md).

## Packages and the tree

A SwiftPM package for macOS 26+: `CarrierCore` (library), `CarrierUI` (library, the pieces), `Carrier` (AppKit shell), `CarrierCoreTests` and `CarrierTests` (Swift Testing).
A dependency points down only ([ADR 0052](../docs/adr/design/0052-the-macos-app-is-split-into-three-targets-by-layer-and-each-target-by-area.md)); the areas are Lifecycle, Sessions, Chat, Epics, Projects, Terminal, Dictation, Usage, KeepAwake, Updates, Health (the New session's: what is missing and its fix buttons) and Settings.

- `CarrierCore/<Area>/`: clients, rules, what a view shows, with no SwiftUI or AppKit; `Platform/` has the protocols for what only the machine does, `Connection/` the sockets, `Server/` the transports and the connection to a service of a server ([ADR 0069](../docs/adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md): `UnixTransport` for the local connection, `WebSocketTransport` for the remote one, `ServiceConnection` over either; nothing outside it opens a socket for a new request, and `ControlClient` goes when the last call site has moved; projects, folders and GitHub state are the server's too, so `Projects/` asks the host a project is on and never reads this Mac's disk, [ADR 0071](../docs/adr/server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md)), `Theme/`, `Copy/` and `Settings/` the generated tokens, words and preference keys (`pnpm design`), `Support/` and `Fixtures/` what is shared.
- `Carrier/App/`: the composition root (`AppDelegate`, `MainMenu`, `PanelModel`, the window), where the controllers are built.
- `Carrier/Features/<Area>/`: thin views and the models only they use.
- `Carrier/Platform/`: the implementations of `CarrierCore/Platform/` and every framework import.
- `CarrierUI/` (its own target, depends on `CarrierCore` only): the pieces of [ui](../docs/ui.md), which cannot name a type of `Carrier/Features/`, `Carrier/App/` or `Carrier/Platform/`: the compiler refuses it. A piece is `public` (its type, its initializer and what the app calls); the words it says come from `CarrierCore` through `Copy`, so it ships no resource bundle of its own.
  Text size and accent reach every view through the environment, never a static: `.scaledFont(...)` for a size, `.tint` or `pieceTheme.accent` for the accent, set by `.themed()` at each window's root; `Font.scaled` and the static accent are gone.
- `terminal/`: Carrier's own terminal, a separate Swift package on libghostty-vt (not committed: `terminal/fetch-vt.sh` downloads it); only `Carrier/Platform` imports it. Its own `AGENTS.md`, build and CI steps: [detail](terminal/AGENTS.md); decision: [ADR 0064](../docs/adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md).

Where a file goes: a Settings page that changes one area lives in that area, one about Carrier's config or the app as a whole in `Features/Settings/`; a file that needs a platform framework and also draws is split in two; a test goes to the folder of what it tests.
No view starts a process, reads or writes a file or opens a socket: it asks a model.
What each area does is in its doc under `docs/macos/` ([the list](README.md#what-the-app-does)), and the code map and tests of lifecycle, epics, dictation, terminal and keep awake are in the section of their doc called "Where it lives in the code" (keep awake: "Code and tests"):
[lifecycle](../docs/macos/lifecycle.md) (Lifecycle), [app-shell](../docs/macos/app-shell.md) (App), [sessions](../docs/macos/sessions.md), [chat](../docs/macos/chat.md), [new-session](../docs/macos/new-session.md), [epics](../docs/macos/epics.md), [projects](../docs/macos/projects.md), [terminal](../docs/macos/terminal.md), [dictation](../docs/macos/dictation.md), [usage](../docs/macos/usage.md), [keep-awake](../docs/macos/keep-awake.md), [palette](../docs/macos/palette.md), [settings](../docs/macos/settings.md) with [Server](../docs/macos/settings-server.md) and [Remote Hosts](../docs/macos/settings-servers.md).

## First-run onboarding

What it does is in [onboarding](../docs/macos/onboarding.md).
The window shows the five-step flow in place of the sidebar and the page (`Carrier/Features/Onboarding/`, its words and probes `CarrierCore/Onboarding/`).
`WindowRootView` (`Carrier/App/`) swaps `OnboardingView` and `PanelView` on `OnboardingPresenter.isShowing`; the presenter (`OnboardingPresenter.swift`, `OnboardingPresenterTests`) is made by `WindowController` before the first launch's setup detection saves anything, and `finish(_:)` marks `onboarding.completed` and, on the first run, selects New session.
The presenter also owns the step 3 probes' watch: `WindowController` tells it when the window opens and closes (`windowDidOpen`, `windowDidClose`), and the watch runs only while the flow is on screen in an open window, so the view starts nothing itself.
The flow starts the server with `SessionsHostStarter.checkWithoutAlerts`, never `checkAtOpen`, so nothing pops over it.
The launch rule is the pure `onboardingLaunch(completed:started:usedBefore:forced:scripted:)` (`CarrierCore/Onboarding/OnboardingGate.swift`, `OnboardingGateTests`): a saved `SetupStore` at launch means Carrier ran before, and `onboarding.started` is what makes a clean install that quit mid-flow see it again.
While it shows, `WindowController` leaves the selection, the sidebar and the window's shortcuts alone (`onboardingShows`), and Welcome to Carrier… in the Carrier menu and the About row call `showOnboarding()`.

## Tests

The gated recognizer tests (`{Apple,FluidAudio,WhisperKit}RecognizerTests`) run only with `CARRIER_IT_DICTATION` naming a folder laid out as the app keeps its models ([layout](../docs/macos/dictation.md#speech-models)).
The live shell test (`CarrierTerminalStoreTests`) spawns a real shell in a `CarrierTerminal` session offscreen, only with `CARRIER_IT_TERMINAL=1`.
A test finds `Tests/Fixtures`, `Sources` and the repository root with `testPaths()` (`Tests/CarrierCoreTests/TestPaths.swift` and `Tests/CarrierTests/TestPaths.swift`), never by climbing from `#filePath`, so a file can move to any depth.
A test that scans the sources reads every subfolder and fails when it scans fewer files than a minimum (`swiftFiles(under:minimum:)`), and finds a source file by its name, not its path.

## Dev build and release build

`build-app.sh` with no version makes the dev build, with a version the release build ([CONTRIBUTING](../CONTRIBUTING.md#developing-against-a-throwaway-folder)).
`CarrierChannel` in the plist is `dev` or `release`; `isDevBuild` (`Carrier/App/AppDelegate.swift`) reads it, and a dev build has no `SUFeedURL`, so `AppUpdater.start` does not start the updater.
`scripts/check-app.sh` asserts id, channel and missing feed for both; a new difference goes into `build-app.sh` and that script.

## Icons

What the person sees: [the app shell](../docs/macos/app-shell.md#file-icons).

File icons: a folder of `CarrierCore/Resources` per set (`SOURCE.txt`, `scripts/update-file-icons.mjs`); `build-app.sh` fails when the app lacks an icon or a licence.
Interface icons: `AppIcon` in three sets (`IconSets.swift`, `IconsTests`), drawn by `Glyph`.

## Settings

The window is `SettingsWindow.swift`, a page's pieces `CarrierUI/` ([settings](../docs/macos/settings.md)); `SettingsIndexDriftTests` keeps the search's `settingsIndex` in step with them.
The Pieces gallery under `--fixture` (`Carrier/Features/Settings/PiecesGalleryView.swift` and its siblings, its data `CarrierCore/Fixtures/PiecesGalleryData.swift`) is looked at, not tested; `scripts/check-structure.sh` fails for a piece with no `GalleryEntry` ([ui](../docs/ui.md#the-gallery)).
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
The health fix list, script and opener are tested in `HealthFixTests` (hostile values run nothing); the button not.
The worktree choice is `CarrierCore/Projects/WorktreeChoice.swift` (pure values over the `workspace` reply; `WorktreeChoiceTests`, golden files).

## Conversation

What the person sees: [sessions](../docs/macos/chat.md#conversation).

The words are tested; the Finder and pasteboard calls not.
`CarrierCore/Connection/SessionsLink.swift` reads the sessions service ([how](../docs/macos/sessions.md#how-the-app-reads-the-sessions-service); `SessionsLinkTests`).
A subagent is `Subagent` (`Subagent.swift`), built by `chatFeed` from `task` events and listed by `subagentsList` (`SubagentsListTests`, `SubagentsListViewTests`, `SubagentViewTests`).

## Platform adapters

Each thing only macOS can do is a protocol of `CarrierCore/Platform/` implemented in `Carrier/Platform/`, and `scripts/check-structure.sh` fails when a file outside `Carrier/Platform/` imports CarrierTerminal, FluidAudio, WhisperKit, Speech, AVFoundation, IOKit, Carbon, ApplicationServices, UserNotifications, Sparkle, MetricKit or ServiceManagement, or calls a symbol with the prefix `AX`, `SPU`, `AVAudio`, `IOPM`, `UN`, `MX` or `CGEvent`.
`KeepAwakeAssertion` (`SystemKeepAwakeAssertion`, IOKit), `GlobalShortcut` (`SystemGlobalShortcut`, Carbon), `Clipboard` (`SystemClipboard`), `Updater` (`AppUpdater`, Sparkle), `NotificationCentre` and `NotificationPermissionReader` (`SystemNotificationCentre`): the models over them take the protocol (`KeepAwakeControllerTests` and `GlobalDictationControllerTests` with a fake; one test of the real assertion, `SystemKeepAwakeAssertionTests`).
The app's controllers are built where they are used: `KeepAwakeController.shared` in `KeepAwakeController+App.swift`, `GlobalDictationController.shared`, and the views take the protocol from `SettingsWindow` and `PanelView`.

## Embedded terminal

Where it lives in the code and what is tested: [terminal](../docs/macos/terminal.md#where-it-lives-in-the-code).

Settings › Terminal is a home of nine `SectionCard`s and nine `SectionScreen`s (`Carrier/Features/Terminal/TerminalTabView.swift`, one `Terminal*Group` file per group of subsections); its shape is pure and tested in `CarrierCore/Terminal/` (`TerminalSettingsScreens`, `TerminalSettingsTable`, `TerminalScreenVisibility`, `TerminalRestore`) and the search entries are `SettingsIndex+Terminal.swift`. Its previews are the package's (`terminal/Sources/CarrierTerminal/Preview/`), drawn inline by `Carrier/Platform/TerminalScenePreview.swift` in a pane's own container: [what the page does](../docs/macos/terminal.md#settings--terminal) and [how the previews are wired](../docs/macos/terminal.md#where-it-lives-in-the-code).

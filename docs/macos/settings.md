# Settings

Settings in its own window, its sidebar, its search and where each page is described.

Settings is a window of its own (`Carrier/Features/Settings/SettingsWindow.swift`: an `NSWindow` hosting a `NavigationSplitView`; the main window's columns are its own layout, see [the app shell](app-shell.md#sidebar-and-window-shortcuts)), not a sheet: it does not stop the main window being used, it keeps its place, size and last page (`CarrierSettingsWindow` autosave, `SettingsNavigator`), and ⌘W closes it.
The sidebar lists its pages in groups, each page a colored tile with its symbol (`SettingsPage`, `SettingsSidebar`), and a divider splits it in two: the server's side above it and this app's below ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).
Above the divider, top to bottom: the Server (alone, a bigger tile with the Carrier mark and its state under the name: [settings-server](settings-server.md)); Remote Hosts (alone, with no heading, right under the Server tile: the list of the other hosts the app can use is the app's own, but it is where the server's other hosts are, [settings-servers](settings-servers.md)); Work (Providers, Sessions, Projects); and Fleet (Watching, Roles, Identities, Behavior; the epic automation, called the engine in code, [fleet](fleet.md)).
Work and Fleet are the pages of This Mac's server: what its sessions service and its engine read from their files, whichever host the app is looking at.
Below the divider, this app's own: with no heading General, Appearance, Notifications and Keybindings; Workspace (Chat, Sidebar, Terminal); Voice (Dictation, [Calls](calls.md) and Audio, the devices of both); and System (Keep awake, Permissions, About, last).
A page's group is `SettingsPage.Group` (`server`, `hosts`, `work`, `fleet`, `app`, `workspace`, `voice`, `system`; `isServerSide` is whether it is above the divider), the order of the pages is the order of the cases of `SettingsPage`, and the five headings are `settingsGroupWork`, `settingsGroupFleet`, `settingsGroupWorkspace`, `settingsGroupVoice` and `settingsGroupSystem`; a group with no heading has none drawn.
The divider is a `Divider` row at the start of the first group of the app's side, which the selection and the arrow keys skip; a search also finds a page's rows by the name of its heading ("fleet" finds Watching, Roles, Identities and Behavior).
The chosen page is on the right under the window's toolbar: the page's name as its title and its line as its subtitle, ‹ › (in the same capsule as the main window's, `CarrierButtonGroup`) to go back and forward through the pages visited (⌘[ and ⌘], `SettingsHistory`), the page's note (why Behavior cannot save, with Ask Carrier again) and, on a page that has a Reset, a ⋯ menu with "Reset “<page>” to defaults…" (on a page with screens, Terminal's, also the Reset of the open screen, named for it), each asking first with the same name.
The menu's Settings…, ⌘, and the sidebar's Settings icon button open it on the page it was left on (`WindowController.showSettings`; it opens the main window too when it was closed, since the pages read what Carrier answers to it), or on the page a caller asks for (the Open Settings button of the stopped-Carrier view asks for Server).

## Search

The field at the top of the sidebar (⌘F) finds a page, a group or a row by the words of its title, its group, its page or its description, all of them, in any order, ignoring case and accents (`settingsResults`); the results are listed in the sidebar under their pages, the words found marked, and choosing one opens its page, scrolls to the row and shows it for a moment.
What can be found is `settingsIndex` (`CarrierCore/Settings/SettingsIndex.swift`, `SettingsIndexTests`): a row finds its place from its page, its group and its title (`settingsAnchor`), so a new row is added to the index and nothing else.
The words of an entry are copy keys, the same a page reads for the row (a row's detail and its keywords get a `settingsIndex…` key of their own when the page has none), so the search works in English and in Spanish: `buildSettingsIndex(bundle:locale:)` builds the index in a language and `settingsResults(_:in:bundle:locale:)` searches it; the identifiers, the anchors and the order are the same in both, and an entry lists the keys it read (`copyKeys`) for `SettingsIndexDriftTests` to check that each is in `design/copy/en.json` and `es.json`. The titles of the shortcuts of Keybindings are the enums' own words until the app shell gets its keys.
`SettingsIndexDriftTests` reads the views as text and fails when a title a page draws is not in the index, or one in the index is no longer written in the sources (a title that is only a value, such as an account's, is listed in the test as not searched).

## Reset

A page with many controls gives its Reset to the window (`SettingsPageBody(reset:)`), and the ⋯ menu of the toolbar asks "Reset <page>?" before it runs (an alert: Cancel, or Reset in red).
The ⋯ menu is only there on a page that has a Reset: Providers, Roles, Identities, Watching and About have nothing to reset and show no menu.
The Dictation page has its Reset on its first screen only ([dictation](dictation.md#the-dictation-page)); on its screens the ⋯ menu is not drawn.
Behavior and Sessions keep what a Reset did before (the engine's eight values back to `EngineConfig()`, the preferences and the two ages of `sessions.json`), now from the same menu; the Reset of Chat also puts back "Ask before deleting a session" and the Reset of Sessions does not.

## Where something that needs fixing shows

What Carrier is missing (`carrier`, or the `node` a script `carrier` needs, not found, or being looked for) shows as a banner on the Server page only (Programs, where it is fixed, is on that page), and as a badge on the Server tile in the sidebar; it no longer sits over every page.

A sessions service older than the app that a working session keeps alive (`SessionsHostStarter.restartAdvised`, [lifecycle](lifecycle.md#version-checks-and-replacement)) is said at the top of every page of Settings, in the same orange notice the Sessions section shows (`sessionsHostRestartNotice`: "The sessions service is older than Carrier", and to restart it when the session finishes); it is there while `restartAdvised` holds and not otherwise (`settingsRestartNotice`, `SessionsHostNoticeTests`), and a host that is idle is replaced as before.
## What the pages read

The pages of This Mac's server read from it, never from a file of their own ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md#what-changed-after-step-4)).
Each read is one request, kept by one store, and the page draws from the store:

- Behavior, Watching, Roles, Identities and the Sessions rows of a session ask `getEngineConfig`, kept by `EngineConfigStore` (`CarrierCore/Settings/Engine/ServerRead.swift`, one entry for each host, This Mac's for Settings).
  Its `config` is typed (`EngineSettings`): the pages are built from it and never from the file's text.
- Roles, Watching and Identities ask `listForgeAgents` for the Agent Forge bots, kept by `ForgeAgentsStore`.
- Providers, and the account pickers of Roles and Watching, ask `providers`, which also says each account's fields (for the editor) and who uses it, and whether the host has a `providers.json` at all (`fileExists`).
- Start Fleet, the menu, the Server page and the Fleet home know whether Fleet is set up from `exists` of `getEngineConfig`.

No page asks: `ServerSettingsFollower` (`CarrierCore/Settings/Engine/ServerSettingsFollower.swift`, started when the app opens and the sessions service has been checked) reads the three sources together, then reads `engine.json` again when the host's `engineConfig` notice names a revision the store does not hold and the accounts when its `offers` notice says they changed ([ADR 0097](../adr/server/0097-a-host-says-when-its-engine-config-changes-and-the-app-reads-the-settings-when-it-opens.md)).
It reads everything again every 60 seconds and when the app comes forward, which is what shows a bot made in Terminal (the registry of Agent Forge is its own CLI's file, so the host cannot say it changed) and a file changed by hand on the host.
When the connection to the host closes the pages say it is not answering at once, and a host that does not push is asked again every 3 seconds, which is how a service that was down is found and subscribed again.
After every save the app sends the sender still reads back what the host now has (`EngineConfigSender.afterSave`).
A page opens with what the stores hold; before the first answer Roles shows a spinner, and a page with a draft of its own (Behavior, Watching) takes a new answer only while the person has changed nothing.
`EngineConfigStore.configExists` is the one thing kept while the host does not answer, so that Start Carrier still knows the file was there.

### How the stores stay up to date

| What | Where it is read | What makes the app read it again |
| --- | --- | --- |
| `engine.json` | `EngineConfigStore` (`getEngineConfig`) | the host's `engineConfig` notice, when its revision is not the held one; a write the app sends (read-back); the safety read; the app coming forward |
| The accounts | `ProvidersStore` (`providers`) | the host's `offers` notice; the safety read; the app coming forward; the Providers page when it opens |
| The Agent Forge bots | `ForgeAgentsStore` (`listForgeAgents`) | the safety read and the app coming forward only: the registry is written by `agent-forge`, which the host does not watch |

The host also tells the `engineConfig` subscribers when `providers.json` or `projects.json` is written, since what `engine.json` says is checked against them.
A file edited by hand says nothing, so it shows at the next safety read (60 seconds) or when the app comes forward.

```mermaid
sequenceDiagram
    participant App as ServerSettingsFollower
    participant Host as Sessions service
    App->>Host: getEngineConfig, listForgeAgents, providers (together)
    App->>Host: subscribe { engineConfig, offers }
    Host-->>App: engineConfigRev (nothing to read when it is the held one)
    Note over App,Host: pages draw from the stores and ask nothing
    Host-->>App: changed { engineConfig, rev }
    App->>Host: getEngineConfig (only when rev is not the held one)
    Host--xApp: connection closes
    Note over App: the stores say the host is not answering; asks every 3 s
    App->>Host: subscribe again once it answers
```

A host that does not answer is a state in words on the page, "The sessions service is not answering" with Start Server when This Mac's service is the one that is down (`ServerReadNotice`), and a file the engine would not load is the `config.problem` text with the key named.
The page never shows a value of an earlier read in their place.
With no `engine.json` on the host (`exists: false`) the pages say Fleet is not set up there (with a button that opens [Fleet's setup](fleet.md#the-setup-wizard), which makes the file), and show the engine's own defaults the host sent for the values.

What stays on disk on purpose: the server's token (`ServerShareModel`), `carrier server status --json` and `launchctl` of the Server page, and the sign-in, which opens Terminal.
Behavior's Files rows (Carrier folder, Logs and Start log) are paths of this Mac and stay local.

A save asks the host and nothing else: no request is checked against a list the host announces, and `carrier config` writes in its place only when no host answers and the host is This Mac's. A host that refuses a save says why in its own words, shown where the save's answer is shown; the page stays as it is.
Settings are This Mac's server's and the app has no server in use ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)): Providers, Roles, Watching, Behavior, the identity Fleet reads GitHub as (on Identities) and the Sessions ages read and write through This Mac's host connection (`EngineConfigSender.app` is `HostConnections.thisMacConfigSender`, `ThisMacStores` is built on `thisMac.client`), whichever host the app is looking at, and nothing a page sends goes to a remote host (`ThisMacSettingsTests`). When This Mac's sessions service does not answer, the save goes to `carrier config` on This Mac when the app has a `carrier` to run and is refused in words when it has none; a sender for a remote address that does not answer is refused in "The sessions service is not answering" (`app.sessionsService.notAnswering`, also in Spanish) and never writes This Mac's `engine.json` (`EngineConfigRequestsTests`).
A Behavior change still waiting when the app quits follows the same rule: it is sent to the host that answers, and `carrier config` runs for it only when no host answers and the host is This Mac's; a remote host that does not answer leaves it unsaved, with a line in the log (`EngineConfigSender.commandBeforeQuit`).

## The pages

- Server: [settings-server](settings-server.md) (the server of this Mac, first of the sidebar, alone; Status shows version and compatibility inline, Startup unifies the server's two start switches, and Programs opens as a sub-screen inside Server).
- Remote Hosts: [settings-servers](settings-servers.md), alone under the Server tile.
- Work: [settings-app](settings-app.md#providers) (Providers, first, since both the engine and the sessions service read its accounts), [Sessions](#sessions-page) below (the area is [sessions](sessions.md)), [Projects](projects.md#projects-page).
- Fleet: [settings-carrier](settings-carrier.md) (Watching, Roles, Identities, Behavior); the setup that makes `engine.json` is in [fleet](fleet.md).
- Below the divider, with no heading: [settings-app](settings-app.md) (General, Appearance, Notifications, Keybindings).
- Workspace: [Chat](#chat-text) below (the area is [chat](chat.md)), Sidebar and [Terminal](settings-app.md#terminal) (the area is [terminal](terminal.md)).
- Voice: [dictation](dictation.md#the-dictation-page) (Dictation), [calls](calls.md) (Calls, and Audio, the microphone and the speaker of both).
- System: [keep-awake](keep-awake.md) (Keep awake), [Permissions](#permissions-page) below and About, last.
- About (`Carrier/Features/Settings/AboutTab.swift`, last of the sidebar): the app's icon, name and version with the links of the About panel (`aboutLinks`: Release notes, Documentation, GitHub) a row Star Carrier on GitHub with its button (it opens the repository, `repositoryURL`) and a row "Get Started with Carrier" with Open, which shows the [first-run flow](onboarding.md#reopening-it) again (`WindowController.showOnboarding()`; the row's id is `welcome`, so Settings' search finds it); Updates (Check now or the step of an update found, Check by itself, Install by itself and Update delay: None, 1, 3, 7, 14 or 30 days, `updates.delayDays`, `updateDelayChoices`); and the engine's own update with Try again.
<a id="permissions-page"></a>
- Permissions (`Carrier/Features/Settings/PermissionsTab.swift`, in System, before About): the three things macOS has to allow for Carrier in one place, each a row with what macOS says now and the way to change it. Every row answers in the same chip (`PermissionAnswer`, one line, never wrapped): Allowed in green, Not allowed in orange or Not asked yet in grey, and has Open System Settings last, where each row ends. Microphone has nothing else; Accessibility (`AXIsProcessTrusted()`) has Reset while it is not allowed, which removes it and asks again, since macOS drops it when Carrier updates; Notifications (`UNNotificationSettings`) has Allow while it has not been asked, which sends the first notification, and, while they are allowed, a line under the row with how macOS shows them ("Banners · sound on", `deliveryText`), in orange when they are set to None, so nothing shows. `PermissionsStatus` reads them again each time Carrier comes to the front, since they are changed in System Settings.
  Its sidebar badge counts the permissions that are in the way of something the person turned on (`permissionsNeedingAttention`): the microphone when it is blocked and Dictation is on, Accessibility when it is off and Dictate in any app is on, and notifications when macOS denied them; one not asked yet is not counted, since the first dictation or the first notification asks.
  A second group, "For your agents, not Carrier", has Full Disk Access and Screen & System Audio Recording: what an agent does on the Mac (reading a protected folder, taking a screenshot), not what Carrier does, with the same rows and Open System Settings (`PermissionsStatus.fullDiskAccess` and `screenRecording`, from `AgentPermissionProbes`). Each is asked about `Carrier.app`, so an agent has it only when the app responsible for its process does, which depends on who started it ([onboarding](onboarding.md#5-system-permissions)). The chip is Allowed or Not allowed; when the probe cannot tell (`AgentPermission.unknown`, as with Full Disk Access when none of the files it reads is there) there is no chip, and the row only has the button. Nothing is requested from here: no prompt shows. They are not in `permissionsNeedingAttention`, so they never move the sidebar badge, whatever they say.
  Dictation and Notifications do not repeat the permission: while one is in the way they show a warning with what it costs and Open Permissions (`PermissionNotice`), and nothing otherwise (the notice for Live Activities opens System Settings, since this page does not have them); the test notification stays on Notifications, under All notifications.
The delay holds back, for that many days after its date in the appcast, a release that Sparkle finds on its own (`UpdateDelay`, the updater's delegate, ending that check as "no update" and not as a failure, so the pill shows nothing); Check now and a critical update ignore it, and a release with no date is offered.

## Chat text

The Chat page's Text and layout group has Message text size (11 to 20 pt, 13 by default), Line spacing (Tight, Normal, Loose) and Message spacing (Compact, Comfortable, Spacious: 8, 12 and 20 pt between messages) and Message width, the first three apart from the app's Text size and Density (user defaults `chat.textSize`, `chat.lineSpacing` and `chat.messageSpacing`).
Text size and Density in Appearance no longer reach the messages' text or the gap between them; the rest of a conversation (tool rows, times, notices, the fields of a structured report) still follows the app's Text size, and the command pills of the bubble keep their fixed size.
The agent's answer (`MarkdownView`, its tables at 12.5/13 of the size, and its link hit areas, laid out again when a setting changes), the person's bubble and a subagent's brief read them through `.chatText()` (`ScaledFont.swift`); the two bubbles add no room between their lines at Normal, as before, and only what Loose has over it; the preview under the group follows each change, and Reset on the page restores them.
The page's Sessions group has one row, "Ask before deleting a session" (`chat.confirmDelete`, on by default; the row and the question say that its worktree goes with it), which was on the Sessions page; it is the app's question, and Reset on Chat puts it back.

## Sessions page

Settings has a Sessions page (`Carrier/Features/Sessions/SessionsTab.swift`, `SettingsPage.sessions`, in the Work group after Providers, "New sessions, sleep and cleanup") with everything a person sets about how a session starts and ages; the Chat page keeps the message box, the conversation and whether deleting a session asks first.
Its groups are Your instructions (after New sessions, below), New sessions ("Starts with", the provider, model, reasoning and access a new session opens with, picked from This Mac's models (`ModelCatalog.catalog(forHost:)`), "Work in", the base folder or a new worktree, and "Start from", where a new worktree is cut), Idle sessions, Archive and delete, Scratch sessions, and Reset.
Everything on this page is the server of This Mac's, in its `<carrier folder>/sessions.json`, and none of it is an app preference (ADR 0080, step 4): a session started without the app (`carrier chat`, a web client, another machine) starts with the same choices.
"Starts with" and "Work in" are the file's `newSession` object (`agent`, `model`, `effort`, `access`, `workIn`); "Start from" is `worktreeStart`: Remote branch (latest), which is what the row shows when the file does not say, or Local branch.
The page reads all of it back from the host (`getSessionsSettings`, `SessionsHost.sessionsSettings()`, decoded as `SessionsSettingsRead`) each time it opens, and its rows are off, with "Could not read this Mac's session settings" in a warning at the top, while that fails.
A save that fails is said under the group that made the change.
Your instructions is the file's `instructions` (`SessionsInstructionsGroup`): the person's own text for every session, saved after a pause in typing and when the field loses the focus, with a counter against the 2,000 characters; over them nothing is saved.
A save that fails keeps the text in the field, and Reset leaves it: it is not a setting with a default.
A host with no such setting has no group.
A change is saved as it is made (the `editSessionsSettings` request: Carrier's own code keeps the file's other keys, leaves a value equal to its default out of the file and never overwrites a file that is not a JSON object), and the values the host answers are what the rows show (a value that is not valid is the built-in default there).
The row is off, with the words "Only for a new worktree", while "Work in" is the base folder (`worktreeStartOffReason`), and on again when it is a new worktree; it stays in the search while it is off.
The row's own line says that Remote fetches the branch first and uses the local one if it cannot.
Idle sessions has "Sleep after", the sessions service's `idleCloseMinutes` in `sessions.json`: 10 minutes (what the row shows when the file does not say), 30 minutes or 1 hour (`IdleClose` in `CarrierCore/Connection/IdleClose.swift`).
It is how long a session nobody opens keeps its agent running before the host closes it; the session stays in the list as asleep and a message wakes it, and the one you have open is read all the time and stays.
A change is saved as it is made (the `editSessionsSettings` request, as the start is: the file's other keys are kept, 10 minutes is left out of the file, a file that is not a JSON object is never overwritten), and `idleClose(chatJSON:)` reads it back (10 minutes when the key is missing or is not one of the three values the host accepts); the host reads the file every few seconds, so nothing is restarted.
The row is in the search by what a person would type for it (sleep, idle, memory, asleep, close, agent, timeout, inactive, minutes, hour).
Archive and delete has the session clock's two ages, `archiveAfterDays` and `deleteAfterDays` of the sessions service's `<folder>/sessions.json`: each a number of days or Never, shown with the values the file has (15 and 30 when it has none).
"Ask before deleting a session" is the app's own question (`chat.confirmDelete`, read by `SessionActions.confirmDelete`, on by default), so it is on the Chat page, in its Sessions group, and no longer here.
A change of an age is saved as it is made (the `editSessionsSettings` request, as the start is: the file's other keys are kept, an age equal to its default is left out, a file that is not a JSON object is never overwritten); the host reads the file each pass, so nothing is restarted.
Delete is off, with the reason, while archive is Never, and an age that breaks the host's rule (a number under 1, or delete not greater than archive) is not saved and the field says why (`sessionAgeProblems`, `deleteAgeOffReason`).
The footer of Archive and delete says in dates what the ages do to a session left alone from today (`sessionAgesLine` in `CarrierCore/Sessions/SessionAges.swift`, given the date of the day: "A session you stop using today is archived on Nov 28 and deleted on Dec 13.", with the year only for a date that is not in this year; never archived or deleted with Archive at Never; archived and never deleted with Delete at Never; left out while an age is refused) and then, unless Archive is Never, that a session that is working, waiting for you or open is skipped, and that one with uncommitted changes or unpushed commits is not deleted.
Scratch sessions is the same pair for a scratch session ([ADR 0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)): `scratchArchiveAfterDays` and `scratchDeleteAfterDays`, 3 and 7 days when the file has none, edited by the same rows (`row(…, scratch: true)`), saved through the same `editSessionsSettings` request (`SessionsSettingChanges.scratchAges`) and applied with no restart.
The two pairs do not judge each other: each has its own rule, and a refusal of the host (`scratchDeleteAfterDays: must be greater than scratchArchiveAfterDays`) is shown on its own group.
Its footer says in dates what the pair does to a scratch session left alone from today, then that deleting one removes its folder with everything in it, unsaved work included.
Reset (the toolbar's, with its question) puts back "Starts with" and "Work in" (the `newSession` object leaves `sessions.json`), "Start from" (to Remote, in `sessions.json`), "Sleep after" (to 10 minutes, in `sessions.json`) and the two ages to 15 and 30 days and the scratch pair to 3 and 7 days in `sessions.json`; the Reset of Chat does not touch them, and the delete question is Chat's.
The app keeps no copy: the New session draft and the command palette read the same values from each host (`SessionsDefaultsStore`), so a draft on another host starts with that host's.

## Projects page

The Projects page is described in [projects](projects.md#projects-page).

## Changes apply without a restart

Nothing here restarts Carrier: every writer of `engine.json` or `providers.json` (the Behavior and Watching tabs, the Roles page and the repos' role screens, the identity Fleet reads GitHub as on Identities, and the Providers page) sends its change to the engine (`EngineConfigChange`; it writes the file and runs on it in the same request, and `carrier config` writes it when none answers and the host is This Mac's) and shows what the engine answered like a reload, off the main thread and off the cooperative pool (the ask goes to `ReloadStatus.shared` in `CarrierCore/Settings/Engine/EngineReload.swift`; the Providers store uses `ReloadStatus.answer`, which keeps the answer in the same place and gives it back for their own line).
The answer is a `ReloadOutcome` (applied, nobody to ask, an engine that does not list `reload`, refused with the engine's words, or no answer); `ReloadStatus` keeps the last one for every page, drops the answer of an older ask when a newer one was made and forgets it when Carrier stops or starts (`PanelView`), `reloadWords` says what a page shows (`ReloadNote` in Repos and Roles, with Ask Carrier again for a problem, which is said to VoiceOver every time it comes, as are the refusals of a repo's role form (`ProblemLine`); the Behavior header, which has Ask Carrier again too; the Providers lines, whose Add button waits while `ProvidersStore.busy` (Save, Remove and Add account close at once and the answer comes after), and where an older engine is a grey `editNote` and not an `editProblem`); an older engine's "reads it when it starts" is a quiet note, not a problem, and the Watching page's note follows the engine's `reload` capability and that outcome (`CarrierCore/Settings/SettingsNote.swift`, tested in `SettingsNoteTests` and `ReloadStatusTests`).

## Where the pages live in the code

The code map of the pages above, with what is tested; the sources are under `macos/Sources` and the tests under `macos/Tests`.

### Providers

What the person sees: [settings-app](settings-app.md#providers).
The rows are `providersPage(_:)` (the reply of `providers`, whose accounts carry the editor's fields and `uses`) and `providersDirectory` (`ProvidersPage.swift`, `ProvidersDirectory.swift`; `Providers{Page,Directory}Tests`); views untested; what the page asks of `providers.json` (`ProvidersRequests.swift`, the five requests) is in `ProvidersFileTests`, `ProvidersRequestsTests` and `FixtureServerTests`.

### The projects file

`projects.json` is read and checked by `CarrierCore/Projects/ProjectsFile.swift` (`ProjectsFileTests`, `ProjectsListTests`) and written by Node: `ProjectsModel` sends each change as a request of `CarrierCore/Connection/ProjectsRequests.swift` (`ProjectsRequestsTests`) and waits for the answer; the same rules as `src/config/projects.ts` are run over `apple/Tests/Fixtures/projects.json` by `ContractTests`.

The app writes no config file: `ContractTests` lists the requests of the sessions service that change one (`apple/Tests/Fixtures/config-requests.json`, written by `src/sessions/config-requests.test.ts`) and checks that each one the app builds is encoded as its golden says. Only `FixtureServer` writes the scratch Carrier folder of `--fixture` (`FixtureServer+Projects`, `+Providers`, `+EngineConfig`), answering the requests like the real ones.

### Projects

What the person sees: [projects](projects.md#projects-page).
The pure rules live in `CarrierCore` (`ProjectsList`, `ProjectSheet`, `ProjectIcon`, `ProjectIconImages`, `ProjectIconEncoding`, `ProjectActions`, `ProjectDeletion`, `ProjectWatch`, `ProjectWorktrees`, `ProjectDisk`, `WorkspaceSources`, `ProjectsFile`), each with a `*Tests` of its name; `ProjectsModel` follows the file (another process's write, a file that does not match, refused folders) and `ProjectsModel.shared` is the app's one reading of it.
Gotchas:
- An edit changes only its own key: `setDefault` writes `defaults` (the `updateProjectDefaults` request, read by `NewSessionModel.projectDefaults`), `setHidden` `hidden`, `locate` only `path`, `remove` only the entry (the host deletes the image it keeps).
- The Carrier switch asks the project's host (`watchProject` and `unwatchProject`, and `listWatchedRepos` to read; `ProjectsModel.setWatching`, `refreshWatched`), so it works on any host; the Watching page keeps `setWatchedRepos` and `saveEngineConfig`.
- Deleting what Carrier made goes to the Trash (`moveProjectToTrash`, tried by hand) after `projectDeletionCheck`.
- `projectFolderRefusal` shares `apple/Tests/Fixtures/project-folder.json` with `src/sessions/folder.ts`.
- `projectIdentity`/`projectTile` (`CarrierCore/Projects/ProjectIcon.swift`) give the tile and title wherever a project shows; `retitled(_:projects:)` (`SessionRows.swift`) does it for the sidebar.
- The host requests (`SessionsHost.swift`, `SessionsHostTests`); the fixture host answers with the `chat-new-project.json` and `chat-project-*.json` goldens, and `--fixture` writes its projects in `FixtureServer.writeProjects`.
- The sheet's New session mode (`ProjectSheetMode.newSession`) only fills the plan (`NewSessionModel.choose(_:)`).
- Views (`ProjectsTab.swift`, `AddProjectSheet.swift`) are untested, only drawn by `--selftest`.

### Roles

What the person sees: [settings-carrier](settings-carrier.md#roles).
`rolesPage` (the extra reviewers are the entries of the `agents.extraReviewers` map, in its order by `jsonKeys`, `Support/OrderedJSONKeys.swift`), `rolesSearchEntries`, `rolesReadiness`, `AgentRole.stages`, `RoleRow.resolvedStages`, `skillAnswer` (the answer from the account's skill list for a role and skill) and `RoleRow.guides` (the sheet of each stage, its three boxes by kind) (`CarrierCore/Settings/Roles/RolesPage.swift`, `RolesReadiness.swift`, `RoleSkills.swift`, `SkillAnswers.swift`, `SkillGuide.swift`; `RolesPageTests`, `RolesReadinessTests`, `SkillAnswersTests`, `SkillGuideTests`, `SettingsIndexTests`); what a role's screen sends, for an extra reviewer by its key (a skill field sends only its stage, `RoleSlot.skill`, and the Skills group edits whenever the role is in the file, `RoleRow.editsSkills`; `RoleSkillsEditTests` runs it against the fixture host), and what Add a reviewer offers (`ExtraReviewerOffer`, `RoleEdits.swift`, `RoleEditsTests`); the draft of Add a reviewer (`Epics/NewExtraReviewer.swift`, `NewExtraReviewerTests`); a repo's own list of extra reviewers on Watching, what each choice and each edit sends and what waits as a draft (`Settings/Roles/RepoOwnList.swift`, `RepoRolesTests`; the group is `Features/Settings/Watching/WatchingMoreReviewers.swift`, untested); Antigravity's models are `AgyModels` (`AgyModelsTests`); views untested.

### Identities

What the person sees: [settings-carrier](settings-carrier.md#identities).
`identitiesPage` (`CarrierCore/Settings/Identities/IdentitiesPage.swift`; `IdentitiesPageTests`); views untested.

### Sessions

What the person sees: [settings](settings.md#sessions-page).
Tested: `SessionAgesTests`, `IdleCloseTests`; the view not.

### Server

What the person sees: [settings-server](settings-server.md).
The socket and the installed version are read by `HostProbe` (`HostProbeTests`); view untested.

import AppKit
import CarrierCore
import CarrierUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    private let header = StatusHeaderView()
    var fixtureServer: FixtureServer?
    /// The other hosts of `--fixture-hosts`, stopped at quit.
    var fixtureHosts: FixtureHosts?
    /// Start on open looks once, at the first state the engine link delivers (main thread).
    private var triedStartOnOpen = false
    /// The combinations the main menu was built with (MainMenu.swift).
    var shortcutsInMenu: [KeyCombo?] = []
    private var isConfirmingTermination = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launching = Signposts.launch.beginInterval("didFinishLaunching")
        defer { Signposts.launch.endInterval("didFinishLaunching", launching) }
        // once, the first time the main run loop is about to sleep: after Core Animation's commit observer (order 2_000_000), so close to the
        // first frame handed to the window server; compares the work deferred with main.async against it
        let firstCommit = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max) { _, _ in
            Signposts.launch.emitEvent("first commit")
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), firstCommit, .commonModes)
        // before the menu, whose "Check for Updates…" item is the updater controller's
        let updating = Signposts.launch.beginInterval("updater")
        AppUpdater.shared.start()
        Signposts.launch.endInterval("updater", updating)
        installMainMenu()
        followColorScheme()
        BackgroundPresetFollower.shared.start()
        // before anything reads the socket path: the fake engine's home becomes CARRIER_HOME
        if let fixtures = Self.fixturesPath() { startFixtureMode(fixtures) } else {
            // before the models and the terminal shim are written in it
            prepareAppCache(CarrierPlaces())
            // before any client asks where the sessions service is: the servers the person added, and the one in use
            if Self.selfTestPath() == nil {
                ServerRegistry.shared.use(file: StateFile(fileURL: URL(fileURLWithPath: CarrierPlaces().servers), label: "servers"), tokens: KeychainTokenStore())
            }
            // Apple's recognizer, which the box's microphone needs: it appears once the system has said which languages it supports; FluidAudio's and Whisper's follow
            Task {
                Signposts.launch.emitEvent("recognizers task")
                if let apple = await AppleRecognizer.make() { RecognizerRegistry.shared.register(apple) }
                RecognizerRegistry.shared.register(FluidAudioRecognizer(modelsRoot: dictationModelsRoot()))
                RecognizerRegistry.shared.register(WhisperKitRecognizer(modelsRoot: dictationModelsRoot()))
                RecognizerRegistry.shared.register(CarrierRecognizer(connect: connectAudioCore))
                // the chosen model loads in the background once the window is drawn, so the first dictation does not wait for it; a self-test or a smoke run loads nothing
                if Self.selfTestPath() == nil, CommandLine.arguments.contains("--smoke-window") == false {
                    LaunchPhases.shared.afterFirstFrame { DictationController.shared.warmUp() }
                }
            }
        }
        // the sessions lists of the last run show until each host answers (ADR 0094)
        if let root = SessionCache.appRoot { HostConnections.shared.keepLists(in: root) }
        // after the servers the person added are known: every host is read from now on, each through its own connection (docs/adr/server/0075); a self-test reads none
        if Self.selfTestPath() == nil { HostConnections.shared.start() }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        IconController.install(on: item)
        // a self-test or a smoke run keeps nothing awake and takes no key of the Mac
        if Self.selfTestPath() == nil, CommandLine.arguments.contains("--smoke-window") == false {
            KeepAwakeController.shared.onChange = { IconController.shared?.setAwake($0.holds) }
            KeepAwakeController.shared.start()
            CallShortcuts.shared.start()
            CallWidget.shared.start()
        }
        if isDevBuild { NSApp.dockTile.badgeLabel = dockBadgeLabel(count: 0, devBuild: true) }

        let menu = NSMenu()
        menu.delegate = EpicMenuSection.shared
        // the groups (Sessions, Terminals, Dictation: StatusMenuGroups) go before the Sleep row
        KeepAwakeMenu.shared.install(in: menu)
        menu.addItem(.separator())
        // the Carrier group: its title like the other groups', the state (a view of its own, not a title: a line with no action is drawn grey),
        // its controls and its latest epics, which EpicMenuSection puts before the separator that ends the group
        menu.addItem(.sectionHeader(title: Copy.appName()))
        let stateLine = menu.addItem(withTitle: ConnectionState.stopped.menuLine(), action: nil, keyEquivalent: "")
        stateLine.view = header
        header.show(ConnectionState.stopped.menuStatus())
        MenuControls.shared.install(in: menu)
        let groupEnd = NSMenuItem.separator()
        groupEnd.tag = EpicMenuSection.anchorTag
        menu.addItem(groupEnd)
        // the first touch of the window controller builds the panel's model, the epic store and the agent offers
        let windowController = Signposts.launch.beginInterval("window controller")
        WindowController.shared.addMenuItem(to: menu)
        Signposts.launch.endInterval("window controller", windowController)
        WindowController.shared.addSettingsItem(to: menu)
        WindowController.shared.addAboutItem(to: menu)
        let quit = menu.addItem(withTitle: Copy.menuItem(which: .quitCarrier), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        showIcon("power", on: quit)
        item.menu = menu
        statusItem = item
        watchCarrier(stateLine)
        FleetActivityKeeper.shared?.followSwitch()
        FleetActivityKeeper.shared?.followWindows()
        SystemNotificationCentre.shared.attachDelegate()
        // what macOS says about the microphone, and then, for a real run, the shortcut of the global dictation and the audio sweep (which also reads the
        // history): none of it is the first frame's. A self-test or a smoke run takes no key of the Mac
        let takesKeys = Self.selfTestPath() == nil && CommandLine.arguments.contains("--smoke-window") == false
        LaunchPhases.shared.afterFirstFrame {
            let dictation = Signposts.launch.beginInterval("dictation")
            DictationController.shared.refreshMicrophone()
            if takesKeys {
                GlobalDictationController.shared.start()
                // the old one is the installed app's: a throwaway Carrier folder never takes it
                if ProcessInfo.processInfo.environment["CARRIER_HOME"] == nil { do { try shareOldEars() } catch { callLog("the old recognizer could not be moved: \(error)") } }
                DictationController.shared.startAudioSweep()
            }
            Signposts.launch.endInterval("dictation", dictation)
        }
        // the Notifications page writes user defaults: the badge follows its switch at once
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            // every write to user defaults lands here: the events count them
            Signposts.render.emitEvent("defaults changed")
            AppNotifications.refreshSessions()
            // the Keybindings page writes user defaults: the menu carries the new keys at once
            self?.rebuildMainMenuIfShortcutsChanged()
        }
        // back from Terminal or an editor, where `engine.json` or the registry of Agent Forge may have changed: nothing says it, so it is read
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                guard ThisMacStores.follower.isFollowing else { return }
                await ThisMacStores.follower.readAll()
            }
        }
        // the host starts when the app opens, once the settings are known; the self-test only checks what would run
        let underSelfTest = CommandLine.arguments.contains("--selftest")
        SetupController.shared.detectIfFirstLaunch {
            guard underSelfTest == false else { return }
            SessionsHostStarter.shared.checkAtOpen { answers in
                WindowController.shared.sessionsHostChecked()
                // what each provider offers is read and kept by each host's own connection when the host connects (HostConnection.offers), so the first draft lists it at once
                Task { @MainActor in
                    await ThisMacStores.providers.createFileIfMissing()
                    // the Settings pages draw from the stores: everything is read now (the Providers page opens with its tools already listed), and the host says what changes after
                    ThisMacStores.follower.start()
                }
            }
        }

        if CommandLine.arguments.contains("--smoke-window") {
            WindowController.shared.open()
            // with a Carrier to ask (a fixture, say) an epic's view is shown, so it is in the report
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { WindowController.shared.selectFirstEpic() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                print(WindowController.shared.structure)
                WindowController.shared.selectFirstSession()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
                Task { @MainActor in
                    print(await WindowController.shared.chatStructure())
                    print(await WindowController.shared.newSessionStructure())
                    WindowController.shared.selectArchive()
                }
            }
            // the Archive page on screen: its line and the layout again
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) {
                print(WindowController.shared.archiveStructure)
                Task { @MainActor in
                    print(await WindowController.shared.minimumSizeReport())
                    exit(0)
                }
            }
        }
        if let path = Self.selfTestPath() {
            selfTest(logPath: path)
        } else if CommandLine.arguments.contains("--smoke-window") == false {
            // an app opens on its window
            let opening = Signposts.launch.beginInterval("open window")
            WindowController.shared.open()
            Signposts.launch.endInterval("open window", opening)
        }
        // Fleet's states that need no click: the engine goes off under the app, and a start under way or failed with nothing started
        let stopsEngine = fixtureServer != nil && CommandLine.arguments.contains("--fixture-stop-engine")
        if stopsEngine {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.fixtureServer?.stopEngine() }
        }
        // after the stop: a running engine clears a failed start
        if fixtureServer != nil, let state = Self.argument("--fixture-start") {
            DispatchQueue.main.asyncAfter(deadline: .now() + (stopsEngine ? 10 : 0)) { StartController.shared.showForFixture(state) }
        }
        if fixtureServer != nil, CommandLine.arguments.contains("--fixture-stop-choice") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { MenuControls.shared.stopCarrier() }
        }
        if fixtureServer != nil, CommandLine.arguments.contains("--fixture-live-activity") { moveFleetActivityFixture() }
        // to measure a session's opening with nobody to click: once the list is there, the first conversation is selected
        if CommandLine.arguments.contains("--fixture-open-session") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { WindowController.shared.selectFirstConversation(titled: Self.argument("--fixture-open-session")) }
        }
        if fixtureServer != nil, CommandLine.arguments.contains("--fixture-fleet") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { WindowController.shared.selectFleet() }
        }
        // to look at a state of the epic timeline with nobody to click: the epic of `timeline-epics.json` with this issue is selected
        if let issue = Self.argument("--fixture-epic").flatMap(Int.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { WindowController.shared.selectEpic(repo: "acme/web", issue: issue) }
            // and then, over it, the session of one of its agents
            if let agent = Self.argument("--fixture-agent") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { WindowController.shared.selectAgent(FixtureServer.timelineExecutionId(agent), repo: "acme/web", issue: issue) }
            }
        }
        // the reports belong to the real app: a fixture, a self-test and a smoke run leave none
        if Self.fixturesPath() == nil, Self.selfTestPath() == nil, CommandLine.arguments.contains("--smoke-window") == false {
            let metrics = Signposts.launch.beginInterval("metrics")
            MetricsSink.shared.start()
            Signposts.launch.endInterval("metrics", metrics)
        }
        // a launch that opens no window (a self-test) has no first frame to wait for
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { LaunchPhases.shared.fire() }
    }

    /// A click on the Dock icon with no window open opens it.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag == false { WindowController.shared.open() }
        return true
    }

    /// An address of ours, from the Fleet activity or from any other app.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.last else { return }
        MainActor.assumeIsolated { FleetAddressOpener.shared.open(url) }
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { dockMenu() }

    /// Keeps the menu line current from the engine link, which reads the state once for the menu and the window; the title is set on the main actor, whose queue also runs while the menu is open.
    private func watchCarrier(_ line: NSMenuItem) {
        let states = EngineLink.shared.states()
        // the main actor runs the loop: each state is applied on the main queue, which also runs while the menu is open
        Task { @MainActor in
            for await state in states {
                FleetModel.shared.hear(state)
                FleetAddressOpener.shared.hear(state)
                StartController.shared.heard(state)
                IconController.shared?.show(state)
                KeepAwakeController.shared.epics(working: IconState(state).working)
                FleetActivityKeeper.shared?.hear(state)
                line.title = state.menuLine()
                self.header.show(state.menuStatus())
                MenuControls.shared.react(to: state)
                EpicMenuSection.shared.react(to: state)
                AppNotifications.react(to: state)
                self.startOnOpen(firstState: state)
            }
        }
        watchSessions()
        // a project's name and icon show in the sidebar and its cards, so This Mac's file is followed for the life of the app: on the host's notices and a slow safety read, or every 3 seconds for a service that does not say when its projects change
        Task { @MainActor in
            WindowController.shared.followProjects()
            WindowController.shared.followHosts()
            await ProjectsModel.thisMac.follow(every: .seconds(3))
        }
        // the remote hosts' lists, which the sidebar's tiles and the palette draw from: read on each host's notices, or every 15 seconds for a host that does not say them
        Task { @MainActor in await ProjectsHostsModel.shared.followRemotes() }
        // the app lives on with its window closed, so a timer here is enough for the reminders
        let reminders = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in AppNotifications.hub.remind() }
        // a reminder is not due to the second: the system may fold this wake-up into others
        reminders.tolerance = 10
        // the pace of the asks follows whether someone is looking: the app active with its window on screen
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { WindowController.shared.refreshPace() }
            }
        }
        // and whether the Mac is asleep, or in Low Power Mode, which asks even less often
        let workspace = NSWorkspace.shared.notificationCenter
        let sleeps: [(Notification.Name, Notification.Name, String)] = [
            (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "screens"),
            (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "system"),
            (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session"),
        ]
        for (start, end, reason) in sleeps {
            workspace.addObserver(forName: start, object: nil, queue: .main) { _ in MainActor.assumeIsolated { WindowController.shared.sleeping(reason, true) } }
            workspace.addObserver(forName: end, object: nil, queue: .main) { _ in MainActor.assumeIsolated { WindowController.shared.sleeping(reason, false) } }
        }
        // a sleep can leave a remote host's socket dead with nothing to say so
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { HostConnections.shared.recover() } }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { WindowController.shared.refreshPace() }
        }
    }

    /// The chat sessions notify with the window closed, so they are read for the life of the app, beside the engine's monitor. The menu, the notifications, the Dock badge and the reminders take the sessions of every host (docs/adr/server/0078),
    /// each host on its own memory in the watcher; the list of a host that does not answer is not an event: its last list is kept, counts toward nothing, and the next answer is compared to it. A host removed or given a new address
    /// is told by `AllSessions` at once, and the watcher forgets it then. What each change does is `SessionsPipeline` (tested with fakes); this only connects the real pieces.
    /// The Mac's keep-awake is fed by This Mac's sessions alone, (`keepAwakeWorking`): a session working on another host never holds this Mac awake.
    private func watchSessions() {
        Task { @MainActor in
            let pipeline = SessionsPipeline(
                snapshot: { SessionsPipeline.Snapshot(rows: AllSessions.shared.active, labels: AllSessions.shared.labels) },
                // the status menu follows every host, a host that does not answer keeping its last rows (flagged, so they do not count as waiting)
                menu: { StatusMenuGroups.shared.react(toSessions: $0, hosts: $1) },
                keepAwake: { KeepAwakeController.shared.sessions(working: $0) },
                // every host notifies, counts in the Dock badge and is reminded, each on its own memory; a host that does not answer, is gone or has a new address is told to the watcher too
                attention: { AppNotifications.react(toSessions: $0, hosts: $1) }
            )
            await pipeline.run(AllSessions.shared.updates())
        }
    }

    /// The person's standing choice: start Carrier once when the app opens and finds it stopped.
    private func startOnOpen(firstState state: ConnectionState) {
        let tried = triedStartOnOpen
        triedStartOnOpen = true
        Task { @MainActor in
            // whether the server has an `engine.json` is its answer, asked now
            let exists = await StartController.shared.refreshConfig()
            guard shouldStartOnOpen(
                enabled: AppPreferences().value(Preference.engineStartOnOpen), firstState: state,
                startReady: StartController.shared.missing.isEmpty && exists, fixture: fixtureServer != nil, alreadyTried: tried,
                askedByAddress: FleetAddressOpener.shared.wasAsked
            ) else { return }
            StartController.shared.start()
        }
    }

    /// Coming back from Terminal, where the person may have just installed `carrier`, asks again. `carrier` is looked for on
    /// the disk each time, so a host that could not start for lack of it starts now, without a restart.
    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in
            await StartController.shared.refreshConfig()
            // the `gh` login and the bots may have changed while the app was behind: Fleet's row and setup read them
            await FleetModel.shared.refresh()
        }
        if SessionsHostStarter.shared.missing.isEmpty == false { SessionsHostStarter.shared.checkAtOpen() }
    }

    // A menu bar app keeps running with no windows.
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard fixtureServer == nil, Self.selfTestPath() == nil else { return .terminateNow }
        return MainActor.assumeIsolated {
            guard isConfirmingTermination == false else { return .terminateCancel }
            guard let store = CarrierTerminalStore.sharedIfInitialized, store.hasLiveSurfaces else {
                return .terminateNow
            }
            isConfirmingTermination = true
            Task { @MainActor [weak self] in
                defer { self?.isConfirmingTermination = false }
                let question = await store.pendingConfirmation(for: .all)
                let shouldTerminate = question.map(ask) ?? true
                sender.reply(toApplicationShouldTerminate: shouldTerminate)
            }
            return .terminateLater
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            FleetActivityKeeper.shared?.quit()
            HostConnections.shared.stop()
            CarrierTerminalStore.sharedIfInitialized?.teardownAll()
        }
        fixtureServer?.stop()
        fixtureHosts?.stop()
    }
}

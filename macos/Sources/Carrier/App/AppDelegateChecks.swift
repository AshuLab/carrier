import AppKit
import CarrierCore
import CarrierUI

/// The app's two ways to run without a person: `--fixture` (the fake engine and the golden files) and `--selftest` (the menu's actions fired from code).
extension AppDelegate {
    /// `--fixture [folder]`: the folder of golden files, by default the ones inside the app bundle. nil without the flag.
    static func fixturesPath() -> String? {
        let args = CommandLine.arguments
        guard let flag = args.firstIndex(of: "--fixture") else { return nil }
        if args.indices.contains(flag + 1), args[flag + 1].hasPrefix("--") == false { return args[flag + 1] }
        return (Bundle.main.resourcePath ?? ".") + "/Fixtures"
    }

    /// How the fixture's recognizer behaves: `--fixture-dictation-at-the-end` gives its text only when the person stops, and
    /// `--fixture-dictation-fails` fails to start with a cause, so every state of the box can be seen.
    private static var fixtureDictationMode: FixtureRecognizer.Mode {
        let args = CommandLine.arguments
        if args.contains("--fixture-dictation-at-the-end") { return .atTheEnd }
        if args.contains("--fixture-dictation-fails") { return .failsToStart }
        return .live
    }

    /// Starts the fake engine and points the app at it; with no fixtures to serve the app exits rather than show a stopped Carrier.
    func startFixtureMode(_ fixtures: String) {
        do {
            // `--fixture-hosts` (or `-host-down`, `-host-reading`, which imply it) adds Mac Studio and build-box and gives This Mac sessions of its own to put beside theirs
            let several = ["--fixture-hosts", "--fixture-host-down", "--fixture-host-reading"].contains { CommandLine.arguments.contains($0) }
            let plan = several ? try FixtureHosts.Plan(fixtures: fixtures) : nil
            let server = try FixtureServer(fixtures: fixtures, longTranscript: CommandLine.arguments.contains("--fixture-long-transcript"), longChatRounds: Self.argument("--fixture-long-chat-rounds").flatMap(Int.init) ?? 500, longChatGrows: CommandLine.arguments.contains("--fixture-long-chat-grows"), longChatStreams: CommandLine.arguments.contains("--fixture-long-chat-streams"), engineRunning: CommandLine.arguments.contains("--fixture-engine-off") == false, noEngineConfig: CommandLine.arguments.contains("--fixture-no-engine-config"), thisMacSessions: plan?.thisMac ?? [], timeline: Self.argument("--fixture-epic") != nil && CommandLine.arguments.contains("--fixture-old-engine") == false, stopping: CommandLine.arguments.contains("--fixture-old-engine") ? nil : CommandLine.arguments.contains("--fixture-stopping"), oldEngine: CommandLine.arguments.contains("--fixture-old-engine"))
            setenv("CARRIER_HOME", server.home, 1)
            // the Roles page lists the bots of this registry: names and GitHub App ids, never a key (no picture is fetched under --fixture)
            setenv("AGENT_FORGE_CONFIG", server.home + "/agent-forge.json", 1)
            fixtureServer = server
            if let plan {
                let hosts = try FixtureHosts(plan: plan, registry: .shared, down: CommandLine.arguments.contains("--fixture-host-down"), reading: CommandLine.arguments.contains("--fixture-host-reading"))
                fixtureHosts = hosts
                SidebarStore().hostColors = hosts.colors
            }
            // no terminal exists under --fixture: the list starts empty, so none is ever read from the real Carrier folder
            MainActor.assumeIsolated {
                CarrierTerminalStore.shared.registry = TerminalRegistry()
                CarrierTerminalStore.shared.sidebar = TerminalSidebarLayout()
            }
            let recognizer = FixtureRecognizer(mode: Self.fixtureDictationMode)
            MainActor.assumeIsolated { RecognizerRegistry.shared.register(recognizer) }
        } catch {
            FileHandle.standardError.write(Data("carrier: --fixture failed: \(error)\n".utf8))
            exit(1)
        }
    }

    /// `--fixture-live-activity [seconds]`: the real Fleet activity over the fixture, whose one epic goes to its next step every so many seconds (10 when none is given) and begins again after the last; with `--fixture-several-epics`, over its moments with several.
    func moveFleetActivityFixture() {
        guard let server = fixtureServer, let fixtures = Self.fixturesPath() else { return }
        do {
            let snapshots = try FixtureServer.fleetActivitySnapshots(fixtures, several: CommandLine.arguments.contains("--fixture-several-epics"))
            var step = 0
            func show() {
                server.show(snapshot: snapshots[step % snapshots.count])
                step += 1
            }
            show()
            Timer.scheduledTimer(withTimeInterval: Self.argument("--fixture-live-activity").flatMap(TimeInterval.init) ?? 10, repeats: true) { _ in show() }
        } catch {
            FileHandle.standardError.write(Data("carrier: --fixture-live-activity failed: \(error)\n".utf8))
            exit(1)
        }
    }

    /// The value after a flag, if there is one.
    static func argument(_ flag: String) -> String? {
        let args = CommandLine.arguments
        guard let at = args.firstIndex(of: flag), args.indices.contains(at + 1) else { return nil }
        return args[at + 1]
    }

    /// The value after `--selftest`, if there is one.
    static func selfTestPath() -> String? {
        let args = CommandLine.arguments
        guard let flag = args.firstIndex(of: "--selftest") else { return nil }
        guard args.indices.contains(flag + 1) else {
            FileHandle.standardError.write(Data("carrier: --selftest needs a file path\n".utf8))
            return nil
        }
        return args[flag + 1]
    }

    /// Chooses "About Carrier" in the menu as a click would, and reports whether the About panel came up.
    private func chooseAbout() -> String {
        guard let menu = statusItem?.menu, let index = menu.items.firstIndex(where: { $0.title == Copy.menuItem(which: .aboutCarrier) }) else { return "no About item" }
        menu.performActionForItem(at: index)
        return "about panel \(NSApp.windows.contains { $0.className.contains("About") && $0.isVisible } ? "shown" : "hidden")"
    }

    /// Runs the menu's actions from code, one a second, and logs each step. Quit is only checked, never fired: it would end
    /// the process, and the last line has to say the process was still alive.
    func selfTest(logPath: String) {
        try? FileManager.default.removeItem(atPath: logPath)
        let log = StepLog(path: logPath)
        func write(_ step: String) {
            do { try log.append(step) } catch {
                FileHandle.standardError.write(Data("carrier: selftest log failed: \(error)\n".utf8))
            }
        }
        var steps: [(String, () -> String)] = [
            ("icon state", { IconController.shared?.summary ?? "no icon" }),
            ("icon hit test passes clicks", { "\(IconController.shared.map { $0.host.hitTest(NSPoint(x: 2, y: 2)) == nil } ?? false)" }),
            ("status item present", { "\(self.statusItem != nil)" }),
            ("menu titles", { (self.statusItem?.menu?.items.map(\.title) ?? []).joined(separator: ", ") }),
            ("epics in the menu", {
                guard let menu = self.statusItem?.menu else { return "no menu" }
                // what the delegate does when the menu opens
                EpicMenuSection.shared.menuNeedsUpdate(menu)
                return menu.items.filter { $0.tag == EpicMenuSection.tag }.map { $0.title.replacingOccurrences(of: "\n", with: " / ") }.joined(separator: ", ")
            }),
            ("icon animation", {
                guard let icon = IconController.shared else { return "no icon" }
                // what the General page does: write the preference, the icon follows with no relaunch
                let store = AppPreferences(), saved = store.animates
                defer { store.animates = saved; icon.reloadSettings() }
                return [true, false].map { animates in
                    store.animates = animates
                    icon.reloadSettings()
                    return icon.summary
                }.joined(separator: " | ")
            }),
            ("pause intake", { MenuControls.shared.selfTest(.pause) }),
            ("resume intake", { MenuControls.shared.selfTest(.resume) }),
            ("check GitHub now", { MenuControls.shared.selfTest(.checkNow) }),
            ("stop Carrier", { MenuControls.shared.selfTest(.stop) }),
            ("activation policy accessory", { "\(NSApp.activationPolicy() == .accessory)" }),
            ("setup", { SetupController.shared.summary }),
            // `--onboarding` opens on the flow; any other scripted run is treated as having seen it
            ("onboarding at launch", { WindowController.shared.onboardingStatus }),
            ("open settings", { WindowController.shared.showSettings(); return WindowController.shared.settingsStatus }),
            ("close settings", { WindowController.shared.closeSettings(); return WindowController.shared.settingsStatus }),
            ("app windows open", { "\(NSApp.windows.filter { $0.isVisible && $0.level != .statusBar }.count)" }),
            ("quit enabled", {
                guard let menu = self.statusItem?.menu else { return "false" }
                menu.update()
                return "\(menu.items.first { $0.action == #selector(NSApplication.terminate(_:)) }?.isEnabled == true)"
            }),
            ("open window", { WindowController.shared.open(); return WindowController.shared.status }),
            ("close window", { WindowController.shared.close(); return WindowController.shared.status }),
            ("reopen window", { WindowController.shared.open(); return WindowController.shared.status }),
            // the menu's Welcome to Carrier… and the Skip for now that ends it, as a click would
            ("show onboarding", { WindowController.shared.showOnboarding(); return WindowController.shared.onboardingStatus }),
            ("skip onboarding", { WindowController.shared.skipOnboarding(); return WindowController.shared.onboardingStatus }),
            ("rings, window open", { MainActor.assumeIsolated { RingHostView.summary } }),
            ("rings, window closed", { WindowController.shared.close(); return MainActor.assumeIsolated { RingHostView.summary } }),
            ("choose About Carrier", { self.chooseAbout() }),
            ("notifications", { SystemNotificationCentre.selfTestSummary }),
        ]
        // every page of Settings is drawn, a second each: a page that cannot be drawn (a missing environment object) ends the process here
        if let opened = steps.firstIndex(where: { $0.0 == "open settings" }) {
            let pages: [(String, () -> String)] = SettingsPage.allCases.map { page in
                ("settings page \(page.title(bundle: Copy.bundle("en")))", { WindowController.shared.showSettings(page); return WindowController.shared.settingsStatus })
            }
            // and every screen of the Dictation page, which is a place of its own
            let screens: [(String, () -> String)] = DictationScreen.allCases.map { screen in
                ("settings dictation \(screen.rawValue)", {
                    WindowController.shared.showSettings(place: SettingsPlace(.dictation, path: [screen.rawValue])); return WindowController.shared.settingsStatus
                })
            }
            // and every screen of the Terminal page, in the style the fixture has
            let terminal: [(String, () -> String)] = TerminalScreen.allCases.map { screen in
                ("settings terminal \(screen.rawValue)", {
                    WindowController.shared.showSettings(place: SettingsPlace(.terminal, path: screen.path)); return WindowController.shared.settingsStatus
                })
            }
            // and the screen of each role of the Roles page, the extra reviewers of the file included (a fixture has two)
            let extraKeys = ((try? EngineSettings(json: Data(fixtureConfig.utf8))).map { rolesSearchEntries(config: $0) } ?? []).map(\.rowID)
            let roles: [(String, () -> String)] = (AgentRole.allCases.map(\.rawValue) + extraKeys).map { name in
                ("settings roles \(name)", {
                    WindowController.shared.showSettings(place: SettingsPlace(.roles, path: [name])); return WindowController.shared.settingsStatus
                })
            }
            // and the screen of the first project, its actions and its worktrees, when the host lists one (a fixture does): the step reads the list when it runs, a few seconds in, after the host has answered
            func firstProject(_ place: @escaping (String) -> SettingsPlace) -> () -> String {
                {
                    guard let project = MainActor.assumeIsolated({ ProjectsModel.thisMac.rows.first }) else { return "no project listed" }
                    WindowController.shared.showSettings(place: place(project.path)); return WindowController.shared.settingsStatus
                }
            }
            let projects: [(String, () -> String)] = [
                ("settings projects screen", firstProject { SettingsPlace.project($0) }),
                ("settings projects actions", firstProject { SettingsPlace.project($0, actions: true) }),
                ("settings projects worktrees", firstProject { SettingsPlace.project($0, refs: .sessions) }),
                ("settings projects epics", firstProject { SettingsPlace.project($0, refs: .epics) }),
                ("settings projects other", firstProject { SettingsPlace.project($0, refs: .other) }),
            ]
            steps.insert(contentsOf: pages + screens + terminal + roles + projects, at: opened + 1)
        }
        write("start")
        for (index, step) in steps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(index)) {
                write("\(step.0): \(step.1())")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(steps.count) + 2) {
            write("end: process still alive 2 s after the last step")
        }
    }
}

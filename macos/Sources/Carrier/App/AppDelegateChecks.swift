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
            let server = try FixtureServer(fixtures: fixtures, longTranscript: CommandLine.arguments.contains("--fixture-long-transcript"), announcesSkills: CommandLine.arguments.contains("--fixture-older-host") == false, announcesSkillList: CommandLine.arguments.contains("--fixture-older-host") == false, announcesConfig: CommandLine.arguments.contains("--fixture-older-host") == false, announcesLiveUpdates: CommandLine.arguments.contains("--fixture-older-host") == false, announcesOffers: CommandLine.arguments.contains("--fixture-older-host") == false, engineRunning: CommandLine.arguments.contains("--fixture-engine-off") == false, thisMacSessions: plan?.thisMac ?? [])
            setenv("CARRIER_HOME", server.home, 1)
            // the Roles page lists the bots of this registry: names and GitHub App ids, never a key (no picture is fetched under --fixture)
            setenv("AGENT_FORGE_CONFIG", server.home + "/agent-forge.json", 1)
            fixtureServer = server
            if CommandLine.arguments.contains("--fixture-older-host") { SessionsHostStarter.shared.adviseRestartForFixture() }
            // what the person has seen and pinned is the app's own: the sessions the list marks start unread (never seen) and pinned
            var seen = SessionSeen.stored()
            seen.markUnread(server.unreadSessionIds.map { SessionKey(thisMac: $0) })
            seen.store()
            var pinned = Set(server.pinnedSessionIds.map { SessionKey(thisMac: $0) })
            var snoozed = Dictionary(uniqueKeysWithValues: server.snoozedSessionIds.map { (SessionKey(thisMac: $0), Date(timeIntervalSinceNow: 7200)) })
            if let plan {
                let hosts = try FixtureHosts(plan: plan, registry: .shared, down: CommandLine.arguments.contains("--fixture-host-down"), reading: CommandLine.arguments.contains("--fixture-host-reading"))
                fixtureHosts = hosts
                seen.markUnread(hosts.unread)
                seen.store()
                pinned.formUnion(hosts.pinned)
                SidebarStore().hostColors = hosts.colors
                for key in hosts.snoozed { snoozed[key] = Date(timeIntervalSinceNow: 7200) }
            }
            SidebarStore().pinned = pinned
            if snoozed.isEmpty == false { SidebarStore().snoozed = snoozed }
            // the standalone terminals live in the fixture's own folder, so none is ever read from or written to the real Carrier folder
            MainActor.assumeIsolated {
                let terminals = fixtureTerminals(home: server.home)
                CarrierTerminalStore.shared.registry = terminals.registry
                CarrierTerminalStore.shared.sidebar = terminals.layout
                CarrierTerminalStore.shared.status.seed(lastCommands: terminals.lastCommands)
                CarrierTerminalStore.shared.process = fixtureTerminalProcess(terminals.processes)
            }
            let recognizer = FixtureRecognizer(mode: Self.fixtureDictationMode)
            MainActor.assumeIsolated { RecognizerRegistry.shared.register(recognizer) }
        } catch {
            FileHandle.standardError.write(Data("carrier: --fixture failed: \(error)\n".utf8))
            exit(1)
        }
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
            ("icon styles", {
                guard let icon = IconController.shared else { return "no icon" }
                // what the Menu bar tab does: write the preference, the icon follows with no relaunch
                let store = AppPreferences(), saved = store.style
                defer { store.style = saved; icon.reloadSettings() }
                return IconStyle.allCases.map { style in
                    store.style = style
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
            ("open settings", { WindowController.shared.showSettings(); return WindowController.shared.settingsStatus }),
            // the doctor that opening the window asked for has answered a second later: its failed checks are the Health row's mark
            ("settings health mark", { MainActor.assumeIsolated {
                let state = AppHealth.doctor.state
                // the fixture's doctor says acme/api is not a project, with the fixture's engine as stopped as any: the doctor is a process of its own, and the row is marked
                if CommandLine.arguments.contains("--fixture") {
                    let marked = state.healthBadge(missing: 0) > 0, found: Bool
                    if case .checks(let checks) = state { found = checks.contains { $0.name == "acme/api is a project" && $0.status == .fail } } else { found = false }
                    if marked == false || found == false {
                        FileHandle.standardError.write(Data("carrier: selftest: the Health row is not marked for acme/api, which is not a project (\(state))\n".utf8))
                        exit(1)
                    }
                }
                return "failed=\(state.failedCount) badge=\(state.healthBadge(missing: 0))"
            } }),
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
            let extraKeys = (currentConfig().map { rolesSearchEntries(config: $0) } ?? []).map(\.rowID)
            let roles: [(String, () -> String)] = (AgentRole.allCases.map(\.rawValue) + extraKeys).map { name in
                ("settings roles \(name)", {
                    WindowController.shared.showSettings(place: SettingsPlace(.roles, path: [name])); return WindowController.shared.settingsStatus
                })
            }
            // and the screen of the first project and its actions, when the host lists one (a fixture does): the step reads the list when it runs, a few seconds in, after the host has answered
            func firstProject(_ place: @escaping (String) -> SettingsPlace) -> () -> String {
                {
                    guard let project = MainActor.assumeIsolated({ ProjectsModel.shared.rows.first }) else { return "no project listed" }
                    WindowController.shared.showSettings(place: place(project.path)); return WindowController.shared.settingsStatus
                }
            }
            let projects: [(String, () -> String)] = [
                ("settings projects screen", firstProject { SettingsPlace.project($0) }),
                ("settings projects actions", firstProject { SettingsPlace.project($0, actions: true) }),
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

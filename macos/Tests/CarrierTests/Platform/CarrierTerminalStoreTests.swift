import AppKit
import Foundation
import GhosttyTerminal
import SwiftUI
import Testing
@testable import Carrier
@testable import CarrierCore

private let english = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))

@MainActor
private final class FakeProcessInspector: TerminalProcessInspecting {
    var runningByStateId: [ObjectIdentifier: [String]] = [:]
    var inspectionError: String?
    var delayNanoseconds: UInt64 = 0

    func inspectActiveCommands(in panes: [TerminalPaneInspectionInput]) async -> TerminalProcessInspectionResult {
        if delayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: delayNanoseconds)
        }
        if let inspectionError {
            return TerminalProcessInspectionResult(inspectionError: inspectionError)
        }
        var mapped: [UUID: [String]] = [:]
        for pane in panes {
            if let cmds = runningByStateId[ObjectIdentifier(pane.state)], cmds.isEmpty == false {
                mapped[pane.paneId] = cmds
            }
        }
        return TerminalProcessInspectionResult(commandsByPane: mapped)
    }
}

@MainActor
private func waitUntil(timeoutSeconds: TimeInterval = 1.0, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeoutSeconds)
    while condition() == false {
        if Date() >= deadline { return false }
        await Task.yield()
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return true
}

@MainActor
struct CarrierTerminalStoreTests {
    private func makeIsolatedPreferences() -> (preferences: AppPreferences, cleanup: () -> Void) {
        let suite = "carrier.store.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    @Test func preservesPaneKeyedSurfaceCacheAcrossTabReorderAndPaneMoves() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark
        )

        let session = TerminalOwner.session("s-cache")
        let t1 = store.openTab(for: session, workingDirectory: "/tmp")
        let p1 = t1.activePaneId
        let p2 = store.splitPane(p1, edge: .trailing)!.id
        let t2 = store.openTab(for: session, workingDirectory: "/tmp")
        let p3 = t2.activePaneId

        let s1 = store.state(for: p1)!
        let s2 = store.state(for: p2)!
        let s3 = store.state(for: p3)!
        let v1 = s1.makePlatformView!()
        let v2 = s2.makePlatformView!()

        store.setVisible(false, paneId: p2)
        #expect(s2.isSurfaceVisible == false)
        store.setVisible(true, paneId: p2)
        #expect(s2.isSurfaceVisible == true)

        // Overlapping mount/unmount from SwiftUI transitions keeps the surface visible until the last mount leaves.
        let mountA = store.beginVisibilityMount(for: p2)
        let mountB = store.beginVisibilityMount(for: p2)
        store.endVisibilityMount(mountA, for: p2)
        #expect(s2.isSurfaceVisible == true)
        store.endVisibilityMount(mountB, for: p2)
        #expect(s2.isSurfaceVisible == false)

        #expect(store.moveTab(t2.id, toIndex: 0))
        #expect(store.state(for: p1) === s1)
        #expect(store.state(for: p2) === s2)
        #expect(store.state(for: p3) === s3)
        #expect(store.platformView(for: p1) === v1)
        #expect(store.platformView(for: p2) === v2)

        #expect(store.movePane(p2, toTarget: p3, edge: .bottom))
        #expect(store.state(for: p2) === s2)
        #expect(store.platformView(for: p2) === v2)

        #expect(store.swapPanes(p1, p3))
        #expect(store.state(for: p1) === s1)
        #expect(store.state(for: p3) === s3)
    }

    @Test func closesTearDownPlatformViewsAndSaveWorkspaceToTempFile() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-store-persist-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = terminalWorkspaceURL(carrierFolder: tempDir.path)

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL),
            preferences: prefs,
            scheme: .dark,
            fallbackDirectory: "/tmp"
        )

        let keepSession = TerminalOwner.session("session-keep")
        let dropSession = TerminalOwner.session("session-drop")
        let tab = store.openTab(for: keepSession, workingDirectory: "/tmp", title: "Main")
        let leftId = tab.activePaneId
        let right = store.splitPane(leftId, edge: .trailing, ratio: 0.4)!
        store.renamePane(right.id, customTitle: "Runner")
        _ = store.openTab(for: dropSession, workingDirectory: "/tmp")

        let state = store.state(for: leftId)!
        state.isSurfaceVisible = true
        let view = state.makePlatformView!()
        view.controller = store.controller
        #expect(state.onClose != nil)
        #expect(state.onOpenURL != nil)
        #expect(state.makePlatformView != nil)
        #expect(view.controller != nil)

        // Quit teardown must flush workspace to disk AND detach live state/callbacks/platform views.
        store.teardownAll()
        #expect(store.state(for: leftId) == nil)
        #expect(store.platformView(for: leftId) == nil)
        #expect(state.onClose == nil)
        #expect(state.onOpenURL == nil)
        #expect(state.makePlatformView == nil)
        #expect(state.isSurfaceVisible == false)
        #expect(view.controller == nil)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))

        // Reloading with knownSessionIds prunes removed sessions and keeps remaining split layout.
        let reloaded = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL),
            preferences: prefs,
            scheme: .dark,
            knownSessionIds: ["session-keep"],
            fallbackDirectory: "/tmp"
        )
        #expect(reloaded.tabs(for: dropSession).isEmpty)
        let restoredTabs = reloaded.tabs(for: keepSession)
        #expect(restoredTabs.count == 1)
        #expect(restoredTabs[0].paneCount == 2)
        #expect(reloaded.pane(id: right.id)?.customTitle == "Runner")
    }

    @Test func gatesCloseAndQuitOnRunningProcessConfirmationWithForceAndPrefOverrides() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let inspector = FakeProcessInspector()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-store-close-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = terminalWorkspaceURL(carrierFolder: tempDir.path)

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL),
            preferences: prefs,
            scheme: .dark,
            processInspector: inspector,
            fallbackDirectory: "/tmp"
        )

        let session = TerminalOwner.session("busy-session")
        let tab = store.openTab(for: session, workingDirectory: "/tmp")
        let idlePane = tab.activePaneId
        let busyPane = store.splitPane(idlePane, edge: .trailing, customTitle: "Dev server")!.id

        let idleState = store.state(for: idlePane)!
        let busyState = store.state(for: busyPane)!
        let busyView = busyState.makePlatformView!()
        busyView.controller = store.controller
        inspector.runningByStateId[ObjectIdentifier(busyState)] = ["vite", "vitest"]

        // Idle pane closes cleanly without confirmation.
        #expect(await store.pendingConfirmation(for: .pane(idlePane), bundle: english.bundle, locale: english.locale) == nil)
        #expect(await store.closePane(id: idlePane, force: false))
        #expect(store.pane(id: idlePane) == nil)
        #expect(store.state(for: idlePane) == nil)
        #expect(idleState.onClose == nil)

        // Busy pane, tab, owner, delete context, and app quit all produce consistent confirmations and refuse non-forced closes.
        let paneQuestion = await store.pendingConfirmation(for: .pane(busyPane), bundle: english.bundle, locale: english.locale)
        #expect(paneQuestion?.title == "Close \u{201C}Dev server\u{201D}?")
        #expect(paneQuestion?.message.contains("vite") == true)
        #expect(paneQuestion?.message.contains("vitest") == true)

        let tabQuestion = await store.pendingConfirmation(for: .tab(tab.id), bundle: english.bundle, locale: english.locale)
        #expect(tabQuestion?.title == "Close tab \u{201C}Dev server\u{201D}?")
        #expect(tabQuestion?.message.contains("Closing this tab will terminate them.") == true)

        let deleteQuestion = await store.pendingConfirmation(for: .owners([session]), removalKind: .delete, bundle: english.bundle, locale: english.locale)
        #expect(deleteQuestion?.title.contains("Delete session") == true)
        #expect(deleteQuestion?.message.contains("Deleting this session") == true)

        let clearQuestion = await store.pendingConfirmation(for: .owners([session, .terminal(UUID())]), removalKind: .clear, bundle: english.bundle, locale: english.locale)
        #expect(clearQuestion?.title == "Delete archived sessions with a running terminal?")
        #expect(clearQuestion?.confirm == "Delete all")

        #expect(await store.pendingConfirmation(for: .owner(session), bundle: english.bundle, locale: english.locale) != nil)
        #expect(await store.pendingConfirmation(for: .all, bundle: english.bundle, locale: english.locale)?.confirm == "Quit")

        #expect(await store.closePane(id: busyPane, force: false) == false)
        #expect(await store.closeTab(id: tab.id, force: false) == false)
        #expect(await store.closeAll(for: session, force: false) == false)
        #expect(store.pane(id: busyPane) != nil)
        #expect(busyView.controller != nil)

        // Switching confirmation off allows closing even with running command reported.
        var settings = prefs.terminal
        settings.confirmCloseRunningProcess = false
        prefs.terminal = settings
        #expect(await store.pendingConfirmation(for: .pane(busyPane), bundle: english.bundle, locale: english.locale) == nil)

        // Inspector failure fails safe conservatively without leaking raw process error details into user copy.
        settings.confirmCloseRunningProcess = true
        prefs.terminal = settings
        inspector.runningByStateId = [:]
        inspector.inspectionError = "ps failed"
        let errorQuestion = await store.pendingConfirmation(for: .pane(busyPane), bundle: english.bundle, locale: english.locale)
        #expect(errorQuestion?.message.contains("Could not verify running commands") == true)
        #expect(errorQuestion?.message.contains("ps failed") == false)
        let quitErrorQuestion = await store.pendingConfirmation(for: .all, bundle: english.bundle, locale: english.locale)
        #expect(quitErrorQuestion?.title == "Quit Carrier?")
        let archiveErrorQuestion = await store.pendingConfirmation(for: .owners([session]), removalKind: .archive, bundle: english.bundle, locale: english.locale)
        #expect(archiveErrorQuestion?.title == "Archive session?")

        // Many running commands summarize to at most 3 and use the singular/plural pronoun consistently.
        inspector.inspectionError = nil
        inspector.runningByStateId[ObjectIdentifier(busyState)] = ["cmd-a", "cmd-b", "cmd-c", "cmd-d", "cmd-e"]
        let manyCommandsQuestion = await store.pendingConfirmation(for: .owners([session]), removalKind: .archive, bundle: english.bundle, locale: english.locale)
        #expect(manyCommandsQuestion?.title.hasPrefix("Archive session with running terminal") == true)
        #expect(manyCommandsQuestion?.confirm == "Archive")
        #expect(manyCommandsQuestion?.message.contains("and 2 more") == true)
        #expect(manyCommandsQuestion?.message.contains("terminate them.") == true)

        // Single running command uses singular pronoun cleanly and clips overlong titles.
        let longTitle = String(repeating: "A", count: 80)
        let longCopy = terminalConfirmationQuestion(
            for: .tab(tab.id),
            running: [TerminalActiveProcess(paneId: busyPane, paneTitle: longTitle, commands: ["vite"])],
            targetTitle: longTitle,
            bundle: english.bundle,
            locale: english.locale
        )
        #expect(longCopy.title.count < 70)
        #expect(longCopy.title.contains("\u{2026}") == true)
        #expect(longCopy.message.contains("terminate it.") == true)

        // Non-forced closePane / closeTab / closeAll honor onCloseConfirmationNeeded approval/denial.
        var promptedTargets: [TerminalCloseTarget] = []
        store.onCloseConfirmationNeeded = { target, _ in
            promptedTargets.append(target)
            return false
        }
        #expect(await store.closePane(id: busyPane, force: false) == false)
        #expect(await store.closeTab(id: tab.id, force: false) == false)
        #expect(await store.closeAll(for: session, force: false) == false)
        #expect(promptedTargets == [.pane(busyPane), .tab(tab.id), .owner(session)])

        // Forced close tears down state, callbacks, and view synchronously.
        #expect(await store.closeAll(for: session, force: true))
        #expect(store.tabs(for: session).isEmpty)
        #expect(store.state(for: busyPane) == nil)
        #expect(store.platformView(for: busyPane) == nil)
        #expect(busyState.onClose == nil)
        #expect(busyView.controller == nil)
    }

    @Test func syncsTerminalSettingsAndThemesIntoGhosttyController() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark
        )

        // Every theme follows Translucent windows: glass when it is on, an opaque surface when it is off.
        prefs.setTranslucent(true)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(store.appearanceProfile.theme == .carrier)
        #expect(store.appearanceProfile.isSurfaceTranslucent == true)
        #expect(store.controller.renderedConfig.contains("background-opacity = 0"))

        prefs.theme = .ocean
        prefs.accent = .orange
        prefs.tint = .strong
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(store.appearanceProfile.theme == .ocean)
        #expect(store.appearanceProfile.accent == .orange)
        #expect(store.appearanceProfile.tint == .strong)
        #expect(store.appearanceProfile.isSurfaceTranslucent == true)
        #expect(store.controller.renderedConfig.contains("background-opacity = 0"))

        prefs.setTranslucent(false)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(store.appearanceProfile.isSurfaceTranslucent == false)
        #expect(store.controller.renderedConfig.contains("background-opacity = 1"))
        prefs.setTranslucent(true)
        store.syncAppearance(preferences: prefs, scheme: .dark)

        var terminal = prefs.terminal
        terminal.themeOverride = .forest
        terminal.cursorStyle = .bar
        terminal.cursorBlink = false
        terminal.paddingX = 14
        terminal.paddingY = 12
        terminal.minimumContrast = 4.5
        terminal.fontFamilyOverride = "Menlo"
        terminal.fontSizeOverride = 15
        terminal.fontLigaturesOverride = false
        terminal.fontThicken = true
        terminal.dimInactivePanes = true
        terminal.focusFollowsMouse = true
        terminal.optionAsAlt = .left
        terminal.copyOnSelect = true
        terminal.scrollbackLimit = .mb50
        prefs.terminal = terminal

        store.syncAppearance(preferences: prefs, scheme: .light)
        let rendered = store.controller.renderedConfig
        #expect(store.controller.lastConfigurationIssue == nil)
        #expect(store.appearanceProfile.theme == .forest)
        #expect(store.appearanceProfile.scheme == .light)
        #expect(store.appearanceProfile.dimInactivePanes == true)
        #expect(store.appearanceProfile.focusFollowsMouse == true)
        #expect(rendered.contains("cursor-style = bar"))
        #expect(rendered.contains("cursor-style-blink = false"))
        #expect(rendered.contains("window-padding-x = 14"))
        #expect(rendered.contains("window-padding-y = 12"))
        #expect(rendered.contains("minimum-contrast = 4.5"))
        #expect(rendered.contains("font-family = Menlo"))
        #expect(rendered.contains("font-size = 15"))
        #expect(rendered.contains("font-thicken = true"))
        #expect(rendered.contains("macos-option-as-alt = left"))
        #expect(rendered.contains("copy-on-select = clipboard"))
        #expect(rendered.contains("scrollback-limit = 50000000"))
        #expect(rendered.contains("bold-color = #"))
        #expect(rendered.contains("cursor-text = #"))
        #expect(rendered.contains("palette = 0=#"))
        #expect(rendered.contains("palette = 15=#"))
        #expect(rendered.contains("background-opacity = 0"))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_IT_TERMINAL"] != nil))
    func liveGhosttySurfaceSupportsSearchInterruptAndProcessDetection() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark
        )

        let ptyOwner = TerminalOwner.terminal(UUID())
        let tab = store.openTab(for: ptyOwner, workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let state = store.state(for: paneId)!

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 360),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = NSHostingView(rootView: CarrierTerminalView(store: store, paneId: paneId, autoFocus: true))
        window.orderBack(nil)
        defer {
            _ = store.forceCloseAll(for: ptyOwner)
            window.orderOut(nil)
        }

        // Wait up to 3s for Ghostty surface & PTY initialization.
        let surfaceReady = await waitUntil(timeoutSeconds: 3.0) {
            state.surface != nil && state.attachedPlatformView?.ttyName != nil
        }
        #expect(surfaceReady)

        // Wait for user shell startup (.zshrc prompt hooks) to reach an idle prompt.
        var reachedIdle = false
        for _ in 0..<25 {
            if await store.pendingConfirmation(for: .pane(paneId)) == nil {
                reachedIdle = true
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect(reachedIdle)

        // Paste command + Enter and wait on scrollback output instead of a blind sleep.
        #expect(store.paste("echo CARRIER_SEARCH_NEEDLE_42", paneId: paneId))
        #expect(state.sendKey(.enter))
        var needleVisible = false
        for _ in 0..<25 {
            _ = state.performBindingAction("select_all")
            if store.selectedText(paneId: paneId)?.contains("CARRIER_SEARCH_NEEDLE_42") == true {
                needleVisible = true
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect(needleVisible)

        _ = store.startSearch(paneId: paneId)
        #expect(store.search("CARRIER_SEARCH_NEEDLE_42", paneId: paneId))
        #expect(store.navigateSearch(next: true, paneId: paneId))
        _ = store.endSearch(paneId: paneId)

        // Spawn a foreground sleep child process and confirm detection catches it cleanly.
        #expect(store.paste("sleep 3", paneId: paneId))
        #expect(state.sendKey(.enter))
        var detected = false
        for _ in 0..<25 {
            if let question = await store.pendingConfirmation(for: .pane(paneId)),
               question.message.contains("sleep") {
                detected = true
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect(detected)

        // Send Ctrl+C to terminate sleep and verify clearScrollback dispatches cleanly.
        #expect(store.sendInterrupt(paneId: paneId))
        #expect(store.clearScrollback(paneId: paneId))

        // Start a child process, capture its PID, force-close the workspace, and confirm child process exits.
        #expect(store.paste("sleep 30", paneId: paneId))
        #expect(state.sendKey(.enter))
        var runningChildPid: pid_t?
        if let tty = store.platformView(for: paneId)?.ttyName, tty.isEmpty == false {
            for _ in 0..<25 {
                if let pid = Self.findChildPID(named: "sleep", tty: tty) {
                    runningChildPid = pid
                    break
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        let capturedPid = try #require(runningChildPid)
        #expect(await store.closeAll(for: ptyOwner, force: true))
        let exited = await waitUntil(timeoutSeconds: 3.0) {
            Darwin.kill(capturedPid, 0) != 0 && errno == ESRCH
        }
        #expect(exited)
    }

    /// With "pin prompt to bottom" on, our `ZDOTDIR` is the shell's and Ghostty's own is not: the shim has to chain the integration, or Ghostty never hears a command end.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_IT_TERMINAL"] != nil))
    func liveShellWithThePinOnStillTellsTheRowWhenACommandEnded() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        let shim = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-live-shim-\(UUID().uuidString)", isDirectory: true)
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: shim)
        }
        var terminal = prefs.terminal
        terminal.pinPromptToBottom = true
        prefs.terminal = terminal

        let store = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark, zshShimDirectory: shim)
        let owner = TerminalOwner.terminal(UUID())
        let tab = store.openTab(for: owner, workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let state = store.state(for: paneId)!
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: CarrierTerminalView(store: store, paneId: paneId, autoFocus: true))
        window.orderBack(nil)
        defer {
            _ = store.forceCloseAll(for: owner)
            window.orderOut(nil)
        }
        #expect(await waitUntil(timeoutSeconds: 3.0) { state.surface != nil && state.attachedPlatformView?.ttyName != nil })
        // the first prompt is when the shell has read the shim and, through it, Ghostty's integration
        var reachedIdle = false
        for _ in 0..<40 where reachedIdle == false {
            reachedIdle = await store.pendingConfirmation(for: .pane(paneId)) == nil
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect(reachedIdle)

        #expect(store.paste("false", paneId: paneId))
        #expect(state.sendKey(.enter))
        let told = await waitUntil(timeoutSeconds: 5.0) { store.status.lastCommands[paneId]?.exitCode == 1 }
        #expect(told, "no command-finished mark reached the row: the shim did not chain Ghostty's integration")
    }

    private static func findChildPID(named command: String, tty: String) -> pid_t? {
        let shortTTY = tty.hasPrefix("/dev/") ? String(tty.dropFirst(5)) : tty
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-o", "pid=", "-o", "comm=", "-t", shortTTY]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let output = String(data: data, encoding: .utf8) else { return nil }
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let pid = Int32(parts[0]) else { continue }
            let name = URL(fileURLWithPath: String(parts[1])).lastPathComponent
            if name == command {
                return pid
            }
        }
        return nil
    }

    @Test func theInspectorAsksTheSamplerForTheProgramsOnEachPanesTTYAndLogsAFailure() async {
        struct Sampler: ProcessSampler {
            var fails = false
            func sample(ttys: [String]) throws -> [String: TTYProcesses] {
                if fails { throw CocoaError(.fileReadUnknown) }
                let now = Date()
                return [
                    "ttys001": TTYProcesses(processes: [
                        SampledProcess(name: "zsh", startedAt: now, foreground: false), SampledProcess(name: "vite", startedAt: now, foreground: true),
                        SampledProcess(name: "node", startedAt: now, foreground: true), SampledProcess(name: "node", startedAt: now, foreground: true),
                    ]),
                    "ttys002": TTYProcesses(processes: [SampledProcess(name: "zsh", startedAt: now, foreground: true)]),
                ].filter { ttys.contains($0.key) }
            }
        }
        final class Logs: @unchecked Sendable {
            private let lock = NSLock()
            private var items: [String] = []
            func append(_ message: String) { lock.lock(); items.append(message); lock.unlock() }
            var count: Int { lock.lock(); defer { lock.unlock() }; return items.count }
        }
        let (idle, busy, bare) = (UUID(), UUID(), UUID())
        let controller = TerminalController(configSource: .none)
        func input(_ id: UUID) -> TerminalPaneInspectionInput {
            TerminalPaneInspectionInput(paneId: id, state: TerminalViewState(controller: controller), platformView: nil)
        }
        let ttys = [busy: "ttys001", idle: "ttys002"]
        #expect(shortTTYName("/dev/ttys001") == "ttys001" && shortTTYName(" ttys001\n") == "ttys001" && shortTTYName("") == nil)
        #expect(shortTTYName(of: input(bare)) == nil)

        let logs = Logs()
        let inspector = SamplerProcessInspector(sampler: Sampler(), tty: { ttys[$0.paneId] }, log: { logs.append($0) })
        // the programs that are not a shell, each once; an idle prompt and a pane with no shell say nothing and are no error
        let result = await inspector.inspectActiveCommands(in: [input(busy), input(idle), input(bare)])
        #expect(result == TerminalProcessInspectionResult(commandsByPane: [busy: ["vite", "node"]]))
        #expect(logs.count == 0)
        // a machine that cannot list processes is an error, which the confirmation takes for "could not verify", and it is logged
        let failing = SamplerProcessInspector(sampler: Sampler(fails: true), tty: { ttys[$0.paneId] }, log: { logs.append($0) })
        #expect(await failing.inspectActiveCommands(in: [input(busy)]).inspectionError != nil)
        #expect(logs.count == 1)
    }

    @Test func handlesSurfaceCloseCallbackAndPrunesOrPreservesUnknownSchema() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-store-lifecycle-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = terminalWorkspaceURL(carrierFolder: tempDir.path)

        // Future schema on disk must remain untouched even when the downgraded run opens tabs and tears down.
        let futureJSON = Data(#"{"schemaVersion":999,"workspaces":[]}"#.utf8)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try futureJSON.write(to: fileURL)

        let futureStore = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL, log: { _ in }),
            preferences: prefs,
            scheme: .dark,
            fallbackDirectory: "/tmp"
        )
        _ = futureStore.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        futureStore.teardownAll()
        #expect(try Data(contentsOf: fileURL) == futureJSON)

        // Corrupt JSON is backed up before recovering persistence for new tabs.
        let corruptJSON = Data("{not-json".utf8)
        try corruptJSON.write(to: fileURL)
        let recoveredStore = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL, log: { _ in }),
            preferences: prefs,
            scheme: .dark,
            fallbackDirectory: "/tmp"
        )
        let healedTab = recoveredStore.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        recoveredStore.teardownAll()
        let dirItems = try FileManager.default.contentsOfDirectory(atPath: fileURL.deletingLastPathComponent().path)
        let backupFile = try #require(dirItems.first { $0.hasPrefix("terminals.json.bak.") })
        #expect(try Data(contentsOf: fileURL.deletingLastPathComponent().appendingPathComponent(backupFile)) == corruptJSON)
        let healedLoaded = TerminalWorkspaceFileStore(fileURL: fileURL, log: { _ in }).load()
        #expect(healedLoaded?.workspaces.first?.tabs.first?.id == healedTab.id)

        // Store with live sessions handles state.onClose(processAlive: true/false) and pruneSessions.
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            observesSystemAppearance: true
        )
        let keepSession = TerminalOwner.session("s-keep")
        let dropSession = TerminalOwner.session("s-drop")
        let t1 = store.openTab(for: keepSession, workingDirectory: "/tmp")
        let t2 = store.openTab(for: dropSession, workingDirectory: "/tmp")
        let p1 = t1.activePaneId
        let p2 = t2.activePaneId

        let s1 = store.state(for: p1)!
        let s2 = store.state(for: p2)!
        let v2 = s2.makePlatformView!()
        v2.controller = store.controller

        var confirmPrompts: [Question] = []
        var approveClose = false
        store.onCloseConfirmationNeeded = { _, question in
            confirmPrompts.append(question)
            return approveClose
        }

        // processAlive == true without ps match still prompts fallback instead of silently force-closing.
        s1.onClose?(true)
        #expect(await waitUntil { confirmPrompts.count == 1 })
        #expect(store.pane(id: p1) != nil)

        approveClose = true
        s1.onClose?(true)
        #expect(await waitUntil { store.pane(id: p1) == nil })
        #expect(store.state(for: p1) == nil)
        #expect(s1.onClose == nil)

        // Repeated onClose callback for an already-closed pane does not re-prompt.
        let promptsAfterFirstClose = confirmPrompts.count
        s1.onClose?(true)
        await Task.yield()
        #expect(confirmPrompts.count == promptsAfterFirstClose)

        // processAlive == false closes immediately without prompting.
        let t3 = store.openTab(for: keepSession, workingDirectory: "/tmp")
        let s3 = store.state(for: t3.activePaneId)!
        let beforePrompts = confirmPrompts.count
        s3.onClose?(false)
        #expect(await waitUntil { store.pane(id: t3.activePaneId) == nil })
        #expect(confirmPrompts.count == beforePrompts)

        // pruneSessions tears down unlisted sessions synchronously.
        store.pruneSessions(keeping: ["s-keep"])
        #expect(store.tabs(for: dropSession).isEmpty)
        #expect(store.state(for: p2) == nil)
        #expect(store.platformView(for: p2) == nil)
        #expect(s2.onClose == nil)
        #expect(v2.controller == nil)

        store.teardownAll()
    }

    @Test func reconcileKnownSessionsRequiresTwoConsecutiveMissesAndProtectsLocalTabs() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark
        )
        let s1 = TerminalOwner.session("s-one")
        let s2 = TerminalOwner.session("s-two")
        _ = store.openTab(for: s1, workingDirectory: "/tmp")
        _ = store.openTab(for: s2, workingDirectory: "/tmp")

        // First poll missing s2 (stale snapshot or concurrent session creation race) keeps s2 alive.
        store.reconcileKnownSessions(["s-one"])
        #expect(store.tabs(for: s1).count == 1)
        #expect(store.tabs(for: s2).count == 1)

        // When s2 appears in the next poll, its strike resets cleanly.
        store.reconcileKnownSessions(["s-one", "s-two"])
        store.reconcileKnownSessions(["s-one"])
        #expect(store.tabs(for: s2).count == 1)

        // A second consecutive authoritative miss prunes s2 while preserving s1 and quick tabs.
        store.reconcileKnownSessions(["s-one"])
        #expect(store.tabs(for: s1).count == 1)
        #expect(store.tabs(for: s2).isEmpty)
    }

    @Test func concurrentOnCloseCallbacksCoalesceIntoSingleConfirmationPrompt() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let inspector = FakeProcessInspector()
        inspector.delayNanoseconds = 60_000_000
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processInspector: inspector
        )
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let state = store.state(for: paneId)!
        inspector.runningByStateId[ObjectIdentifier(state)] = ["node"]

        var prompts: [Question] = []
        store.onCloseConfirmationNeeded = { _, question in
            prompts.append(question)
            return false
        }

        // Overlapping close triggers on the same pane while inspection is in flight must produce only one prompt.
        state.onClose?(true)
        state.onClose?(true)
        // The first prompt comes after the inspection (60 ms here). The wait is wide because the real terminal can keep the main actor busy for seconds on a CI runner (this test took 9-28 s there), and a 1 s window failed on it.
        #expect(await waitUntil(timeoutSeconds: 10) { prompts.count >= 1 })
        try? await Task.sleep(nanoseconds: 120_000_000)
        #expect(prompts.count == 1)
        #expect(store.pane(id: paneId) != nil)

        store.teardownAll()
    }

    @Test func renameTabAndCloseOtherTabsKeepTargetSelected() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector()
        )
        let owner = TerminalOwner.terminal(UUID())
        let first = store.openTab(for: owner, workingDirectory: "/tmp")
        let second = store.openTab(for: owner, workingDirectory: "/tmp")
        let third = store.openTab(for: owner, workingDirectory: "/tmp")

        store.renameTab(second.id, customTitle: "Server")
        #expect(store.tab(id: second.id)?.title(bundle: english.bundle, locale: english.locale) == "Server")

        let closed = await store.closeOtherTabs(except: second.id, for: owner)
        #expect(closed == true)
        #expect(store.tabs(for: owner).map(\.id) == [second.id])
        #expect(store.activeTabId(for: owner) == second.id)
        #expect(store.tab(id: first.id) == nil)
        #expect(store.tab(id: third.id) == nil)

        store.teardownAll()
    }

    @Test func standaloneTerminalsHaveIndependentTabs() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector()
        )

        let firstTerminal = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let secondTerminal = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let addedTab = store.openTab(for: .terminal(secondTerminal), workingDirectory: "/tmp")
        #expect(store.standaloneTerminals().count == 2)
        #expect(store.tabs(for: .terminal(firstTerminal)).count == 1)
        #expect(store.tabs(for: .terminal(secondTerminal)).count == 2)
        #expect(store.activeTabId(for: .terminal(secondTerminal)) == addedTab.id)

        // Closing the only tab of the first terminal removes that terminal cleanly without affecting the second.
        if let firstTabId = store.tabs(for: .terminal(firstTerminal)).first?.id {
            let closedFirst = await store.closeTab(id: firstTabId)
            #expect(closedFirst == true)
        }
        #expect(store.standaloneTerminals().map(\.id) == [secondTerminal])
        #expect(store.tabs(for: .terminal(secondTerminal)).count == 2)

        store.teardownAll()
    }

    @Test func injectsBottomPromptZshShimWithoutMutatingPersistedPaneEnv() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-store-shim-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let shimDir = tempRoot.appendingPathComponent("shim", isDirectory: true)
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector(),
            zshShimDirectory: shimDir,
            processEnvironment: ["SHELL": "/bin/zsh"]
        )

        // Opted out by default so user dotfiles and ZDOTDIR stay untouched.
        let shimOwner = TerminalOwner.terminal(UUID())
        let defaultTab = store.openTab(for: shimOwner, workingDirectory: "/tmp", envVars: ["FOO": "default"])
        #expect(store.state(for: defaultTab.activePaneId)?.configuration.envVars == ["FOO": "default"])

        var enabledTerminal = prefs.terminal
        enabledTerminal.pinPromptToBottom = true
        prefs.terminal = enabledTerminal

        let tab = store.openTab(
            for: shimOwner,
            workingDirectory: "/tmp",
            envVars: ["FOO": "bar"]
        )
        let state = store.state(for: tab.activePaneId)
        #expect(state?.configuration.envVars["ZDOTDIR"] == shimDir.path)
        #expect(state?.configuration.envVars["FOO"] == "bar")
        #expect(store.registry.pane(id: tab.activePaneId)?.envVars == ["FOO": "bar"])
        #expect(FileManager.default.fileExists(atPath: shimDir.appendingPathComponent(".zshrc").path))

        // Explicit commands skip the interactive prompt shim.
        let cmdTab = store.openTab(
            for: shimOwner,
            workingDirectory: "/tmp",
            envVars: ["FOO": "baz"],
            command: "/bin/echo ok"
        )
        let cmdState = store.state(for: cmdTab.activePaneId)
        #expect(cmdState?.configuration.envVars == ["FOO": "baz"])

        // Disabling the preference disables shim injection on newly created panes.
        var terminal = prefs.terminal
        terminal.pinPromptToBottom = false
        prefs.terminal = terminal
        let optOutTab = store.openTab(for: shimOwner, workingDirectory: "/tmp")
        let optOutState = store.state(for: optOutTab.activePaneId)
        #expect(optOutState?.configuration.envVars["ZDOTDIR"] == nil)

        store.teardownAll()
    }

    @Test func cmdKKeyMonitorPassesThroughOutsideFocusedTerminalAndHonorsClearScrollbackToggle() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        var enabledTerminal = prefs.terminal
        enabledTerminal.pinPromptToBottom = true
        prefs.terminal = enabledTerminal

        let inspector = FakeProcessInspector()
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processInspector: inspector
        )
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        // Realize the cached TerminalViewState just as MountedTerminalSurface does on appear.
        let state = try #require(store.state(for: paneId))
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "k",
            charactersIgnoringModifiers: "k",
            isARepeat: false,
            keyCode: 40
        ))

        // Outside a focused terminal view, Cmd+K passes through untouched.
        #expect(store.focusedPaneId(for: NSTextView()) == nil)
        #expect(store.handleKeyDownEvent(event) === event)

        var clearScreenCalls = 0
        var ctrlLCalls = 0
        store.performClearScreenForTests = { id in
            clearScreenCalls += 1
            return id == paneId
        }
        store.sendControlLForTests = { id in
            if id == paneId { ctrlLCalls += 1 }
            return true
        }
        store.focusedPaneResolverForTests = { paneId }

        // Focused terminal view consumes Cmd+K and sends clear_screen + Ctrl+L when idle.
        #expect(store.handleKeyDownEvent(event) == nil)
        let idleCompleted = await waitUntil { clearScreenCalls == 1 && ctrlLCalls == 1 }
        #expect(idleCompleted)

        // When a foreground command is running, clear_screen still runs but Ctrl+L is suppressed.
        inspector.runningByStateId = [ObjectIdentifier(state): ["vim"]]
        #expect(store.handleKeyDownEvent(event) == nil)
        let busyCompleted = await waitUntil { clearScreenCalls == 2 }
        #expect(busyCompleted)
        #expect(ctrlLCalls == 1)

        // When process inspection fails, fail safely and suppress Ctrl+L so running TUIs never receive stray input.
        inspector.runningByStateId = [:]
        inspector.inspectionError = "ps timed out"
        #expect(store.handleKeyDownEvent(event) == nil)
        let errorCompleted = await waitUntil { clearScreenCalls == 3 }
        #expect(errorCompleted)
        #expect(ctrlLCalls == 1)

        var terminal = prefs.terminal
        terminal.pinPromptToBottom = false
        prefs.terminal = terminal
        #expect(store.handleKeyDownEvent(event) === event)
        #expect(store.clearScrollback(paneId: paneId) == false)

        store.teardownAll()
    }

    @Test func zshShimDefaultsUnderCarrierAppFolderAndSelectPaneSkipsNoopWrites() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        var enabledTerminal = prefs.terminal
        enabledTerminal.pinPromptToBottom = true
        prefs.terminal = enabledTerminal

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-shim-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let workspaceFile = terminalWorkspaceURL(carrierFolder: tempRoot.path)
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: workspaceFile),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector(),
            processEnvironment: ["SHELL": "/bin/zsh"]
        )
        let firstTab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let firstPaneId = firstTab.activePaneId
        let realized = try #require(store.state(for: firstPaneId))
        #expect(realized.configuration.envVars["ZDOTDIR"] == tempRoot.appendingPathComponent("app/cache/zsh-bottom-prompt").path)

        // Selecting an already-active pane must not trigger redundant synchronous writes.
        try? FileManager.default.removeItem(at: workspaceFile)
        store.selectPane(firstPaneId)
        #expect(FileManager.default.fileExists(atPath: workspaceFile.path) == false)

        store.teardownAll()
    }

    @Test func epicContinueInTerminalSkipsPersistenceAndAutoClosesOnProcessExit() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-epic-terminal-\(UUID().uuidString)", isDirectory: true)
        let engineDir = tempRoot.appendingPathComponent("engine", isDirectory: true)
        let cloneDir = engineDir.appendingPathComponent("clone", isDirectory: true)
        let configDir = tempRoot.appendingPathComponent("config", isDirectory: true)
        let terminalsFile = tempRoot.appendingPathComponent("terminals.json")
        try FileManager.default.createDirectory(at: cloneDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let resume = try validateResume(
            ResumeDescriptor(
                harness: "claude",
                sessionId: "91d4be02-6a35-4c1e-9b7f-3e5a7c9d1f20",
                cwd: cloneDir.path,
                configDir: configDir.path
            ),
            engine: engineDir.path
        ).get()
        let launch = embeddedResumeLaunch(resume)
        let owner = TerminalOwner.epic(repo: "AshuLab/carrier", issue: 42)

        let fileStore = TerminalWorkspaceFileStore(fileURL: terminalsFile)
        let store = CarrierTerminalStore(
            fileStore: fileStore,
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector()
        )
        let tab = store.openTab(
            for: owner,
            workingDirectory: launch.workingDirectory,
            command: launch.command,
            title: "Claude · Author"
        )
        let state = try #require(store.state(for: tab.activePaneId) as TerminalViewState?)
        #expect(state.configuration.workingDirectory == launch.workingDirectory)
        #expect(state.configuration.command == launch.command)
        #expect(state.configuration.envVars.isEmpty)

        // Epic resume tabs remain ephemeral in terminals.json even when saved synchronously.
        store.saveWorkspaceNow()
        let saved = fileStore.load()
        #expect(saved?.workspaces.contains { $0.owner == owner } != true)

        // When the resumed CLI exits cleanly, Ghostty invokes onClose(false) and the tab closes automatically.
        state.onClose?(false)
        let autoClosed = await waitUntil { store.tabs(for: owner).isEmpty }
        #expect(autoClosed)

        store.teardownAll()
    }

    @Test func ghosttyBaseConfigurationUnbindsMenuShortcutsCleanly() {
        let suite = "ghostty-unbinds-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = AppPreferences(defaults: defaults)
        let profile = TerminalAppearanceMapper.makeProfile(
            theme: .carrier,
            scheme: .dark,
            preferences: prefs,
            translucent: true
        )
        let config = TerminalAppearanceMapper.ghosttyBaseConfiguration(for: profile)
        let rendered = config.rendered
        #expect(rendered.contains("keybind = super+t=unbind"))
        #expect(rendered.contains("keybind = super+d=unbind"))
        #expect(rendered.contains("keybind = super+shift+d=unbind"))
        #expect(rendered.contains("keybind = super+shift+enter=unbind"))
        #expect(rendered.contains("keybind = super+shift+w=unbind"))
        #expect(rendered.contains("keybind = super+shift+left_bracket=unbind"))
        #expect(rendered.contains("keybind = super+shift+right_bracket=unbind"))
        #expect(rendered.contains("keybind = super+alt+left_bracket=unbind"))
        #expect(rendered.contains("keybind = super+alt+right_bracket=unbind"))

        let controller = TerminalController(configuration: config)
        #expect(controller.lastConfigurationIssue == nil)
    }

    @Test func ephemeralStoreIsolatesShimInTempDirectoryAndLiveObserversReloadDefaults() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            observesSystemAppearance: true
        )
        defer { store.teardownAll() }

        let tempPrefix = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        #expect(store.zshShimDirectory.resolvingSymlinksInPath().path.hasPrefix(tempPrefix))

        let initialTheme = store.appearanceProfile.theme
        let nextTheme: Theme = initialTheme == .ocean ? .forest : .ocean
        var settings = prefs.terminal
        settings.themeOverride = nextTheme
        prefs.terminal = settings

        let updated = await waitUntil {
            store.appearanceProfile.theme == nextTheme
        }
        #expect(updated)
    }
}

// The terminal list's groups, through the store, with no real shell.
extension CarrierTerminalStoreTests {
    private func makeStore(_ prefs: AppPreferences, folder: URL? = nil) -> CarrierTerminalStore {
        CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: folder.map { terminalWorkspaceURL(carrierFolder: $0.path) }, log: { _ in }),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector(),
            fallbackDirectory: "/tmp"
        )
    }

    private func makeTempFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("carrier-store-sidebar-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func theTerminalHomeAndTheSelectionAfterAClosePutTheGroupsInTheListOrderNotTheRegistryOrder() async {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let first = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let second = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let third = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let group = store.createGroup()
        store.move(terminals: [first], toGroup: group)
        // the registry keeps the order of creation; every list reads the sections
        #expect(store.standaloneTerminals().map(\.id) == [first, second, third])
        #expect(store.displayedTerminals().map(\.id) == [second, third, first])
        #expect(store.sidebarSections().map { $0.group?.id } == [nil, group])
        #expect(store.groupMembers(group) == [first])

        // closing the one in the middle of the list selects the next one in that order, which is the grouped first terminal
        let order = store.displayedTerminals().map(\.id)
        _ = await store.closeAll(for: .terminal(third), force: true)
        let remaining = Set(store.displayedTerminals().map(\.id))
        #expect(terminalAfterClosing(third, in: order, remaining: remaining) == first)
        // and the registry's first, which is what the old fallback took, is a different one from the first listed
        #expect(store.standaloneTerminals().first?.id == first)
        #expect(store.displayedTerminals().first?.id == second)
    }

    @Test func aCommandGhosttyReportsFinishedIsReadPerPaneAndMarksTheTerminalNobodyIsLookingAtUnread() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let open = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let other = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let openPane = try #require(store.standaloneTerminal(id: open)?.activeTab.activePaneId)
        let otherPane = try #require(store.standaloneTerminal(id: other)?.activeTab.activePaneId)
        store.status.view(open)

        // what the surface does when the shell's integration marks the end of a command: its title is the command, then the end mark
        let openState = try #require(store.state(for: openPane))
        let otherState = try #require(store.state(for: otherPane))
        for state in [openState, otherState] { state.terminalDidChangeTitle("swift build") }
        #expect(await waitUntil { openState.title == "swift build" && otherState.title == "swift build" })
        openState.terminalDidFinishCommand(exitCode: 0, durationNanos: 3_000_000_000)
        otherState.terminalDidFinishCommand(exitCode: 2, durationNanos: 9_000_000_000)
        #expect(await waitUntil { store.status.lastCommands.count == 2 })

        let opened = try #require(store.status.lastCommands[openPane])
        #expect(opened.exitCode == 0 && opened.durationNanos == 3_000_000_000 && opened.command == "swift build")
        let elsewhere = try #require(store.status.lastCommands[otherPane])
        #expect(elsewhere.exitCode == 2 && elsewhere.durationNanos == 9_000_000_000 && elsewhere.failed)
        // the open terminal is seen as it moves; the other is unread until it is opened, and a terminal says it in its row's words
        #expect(store.status.isUnread(open) == false && store.status.isUnread(other))
        let summary = try #require(store.standaloneTerminal(id: other))
        #expect(store.status.status(of: summary, now: Date(), time: TimeFormat(style: .relative, locale: english.locale), bundle: english.bundle)?.text == "✗ exit 2 · now")
        store.status.view(other)
        #expect(store.status.isUnread(other) == false)
    }

    @Test func theRowOfATabOrASplitIsTheOpenOneAndFollowsAClickOnItsRow() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let id = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let owner = TerminalOwner.terminal(id)
        let firstTab = try #require(store.tabs(for: owner).first)
        let split = try #require(store.splitPane(firstTab.activePaneId, edge: .trailing, activate: false))
        let secondTab = store.openTab(for: owner, workingDirectory: "/tmp")
        let open = { try #require(store.standaloneTerminal(id: id)).activeTab }
        // the newest tab is the open one, with its own active split
        #expect(try open().id == secondTab.id && open().activePaneId == secondTab.activePaneId)

        // a click on a tab's row opens that tab, and on a split's row that split in its tab
        store.selectTab(firstTab.id, for: owner)
        #expect(try open().id == firstTab.id && open().activePaneId == firstTab.activePaneId)
        store.selectPane(split.id)
        #expect(try open().id == firstTab.id && open().activePaneId == split.id)
        // the active split of a tab that is not the open one is opened with its tab, which is what a click on its row does
        store.selectTab(secondTab.id, for: owner)
        #expect(try open().id == secondTab.id)
        store.selectPane(split.id)
        #expect(try open().id == firstTab.id && open().activePaneId == split.id)
    }

    @Test func renamingATabOrASplitFromItsRowChangesTheNameTheTabStripAndThePaneHeaderShow() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let id = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let tab = try #require(store.tabs(for: .terminal(id)).first)
        let split = try #require(store.splitPane(tab.activePaneId, edge: .trailing, activate: false))
        store.renameTab(tab.id, customTitle: TerminalSidebarLayout.cleaned("  server  "))
        store.renamePane(split.id, customTitle: TerminalSidebarLayout.cleaned(String(repeating: "x", count: 200)))
        #expect(store.tab(id: tab.id)?.title() == "server")
        #expect(store.pane(id: split.id)?.displayTitle() == String(repeating: "x", count: TerminalSidebarLayout.nameLimit))
        // empty goes back to the name it had
        store.renameTab(tab.id, customTitle: TerminalSidebarLayout.cleaned("   "))
        store.renamePane(split.id, customTitle: TerminalSidebarLayout.cleaned(""))
        #expect(store.tab(id: tab.id)?.title() == "tmp" && store.pane(id: split.id)?.displayTitle() == "tmp")
    }

    @Test func duplicatingATerminalOpensTheCopyRightUnderItInItsGroupWithoutItsPinAndASplitBesideItself() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let folder = makeTempFolder()
        for path in ["a/logs", "b"] { try FileManager.default.createDirectory(at: folder.appendingPathComponent(path), withIntermediateDirectories: true) }
        defer { try? FileManager.default.removeItem(at: folder) }
        let (a, logs, b) = (folder.appendingPathComponent("a").path, folder.appendingPathComponent("a/logs").path, folder.appendingPathComponent("b").path)
        let first = store.createStandaloneTerminal(workingDirectory: a)
        let second = store.createStandaloneTerminal(workingDirectory: b)
        let group = store.createGroup()
        store.move(terminals: [first, second], toGroup: group)
        store.setPinned([first], true)
        store.renameTerminal(first, to: "api")
        let tab = try #require(store.tabs(for: .terminal(first)).first)
        _ = store.splitPane(tab.activePaneId, edge: .trailing, workingDirectory: logs, command: "tail -f log", activate: false)

        let copy = try #require(store.duplicateTerminal(first))
        // in the group, right under the original, the pin stays with the original; the copy has the tabs and splits of it with their own ids
        #expect(store.groupMembers(group) == [first, copy, second])
        #expect(store.sidebar.isPinned(first) && store.sidebar.isPinned(copy) == false)
        #expect(store.sidebar.name(of: copy) == "api")
        let copied = try #require(store.standaloneTerminal(id: copy))
        #expect(copied.panes.map(\.workingDirectory) == [a, logs] && copied.panes.map(\.command) == [nil, "tail -f log"])
        #expect(Set(copied.panes.map(\.id)).isDisjoint(with: store.standaloneTerminal(id: first)?.panes.map(\.id) ?? []))
        #expect(store.displayedTerminals().map(\.id) == [first, copy, second])

        // a split duplicated sits right after the one it copies, in its tab, and is the open one
        let original = try #require(store.tabs(for: .terminal(first)).first?.orderedPaneIds.first)
        let made = try #require(store.duplicatePane(original))
        let order = try #require(store.tabs(for: .terminal(first)).first?.orderedPaneIds)
        #expect(order.count == 3 && order[0] == original && order[1] == made.id)
        #expect(store.standaloneTerminal(id: first)?.activeTab.activePaneId == made.id)
        #expect(store.duplicateTerminal(UUID()) == nil)
    }

    @Test func aPaneWithACommandOfItsOwnOrOutsideTheTerminalListSaysNothingAboutAFinishedCommand() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        // a command pane has no shell integration, so Ghostty says nothing; were it to, the row still does not pretend
        let terminal = TerminalOwner.terminal(UUID())
        let commandTab = store.openTab(for: terminal, workingDirectory: "/tmp", command: "claude")
        let session = store.openTab(for: .session("s-status"), workingDirectory: "/tmp")
        let commandState = try #require(store.state(for: commandTab.activePaneId))
        let sessionState = try #require(store.state(for: session.activePaneId))
        commandState.terminalDidFinishCommand(exitCode: 1, durationNanos: 1)
        sessionState.terminalDidFinishCommand(exitCode: 1, durationNanos: 1)
        #expect(await waitUntil { commandState.lastCommandDurationNanos != nil && sessionState.lastCommandDurationNanos != nil })
        #expect(store.status.lastCommands.isEmpty)
        guard case .terminal(let id) = terminal else { return }
        #expect(store.status.isUnread(id) == false)
    }

    @Test func aSearchListsEachTerminalOnceAndOnlyTheGroupsThatHaveAMatch() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let root = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["api", "web"] {
            try? FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        let api = store.createStandaloneTerminal(workingDirectory: root.path + "/api")
        _ = store.createStandaloneTerminal(workingDirectory: root.path + "/web")
        let group = store.createGroup()
        store.move(terminals: [api], toGroup: group)
        _ = store.createGroup()
        #expect(store.sidebarSections().map { $0.group?.id }.count == 3)
        let found = store.sidebarSections(query: "api")
        #expect(found.map { $0.group?.id } == [group])
        #expect(found.displayedTerminals.map(\.id) == [api])
    }

    @Test func groupsTheirMembersAndTheFoldSurviveARelaunchAndATerminalThatIsGoneLeavesNothing() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let store = makeStore(prefs, folder: folder)
        let kept = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let leaving = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let group = store.createGroup()
        store.move(terminals: [kept], toGroup: group)
        store.renameGroup(group, to: "  Servers  ")
        store.setGroupCollapsed(group, true)
        store.move(terminals: [leaving], toGroup: group)
        let empty = store.createGroup()
        store.teardownAll()

        let sidebarURL = folder.appendingPathComponent("app/state/terminal-sidebar.json")
        let permissions = try FileManager.default.attributesOfItem(atPath: sidebarURL.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o600)

        let relaunched = makeStore(prefs, folder: folder)
        defer { relaunched.teardownAll() }
        #expect(relaunched.sidebar.groups.map(\.name) == ["Servers", Copy.terminalGroupNewName()])
        #expect(relaunched.sidebar.groups.map(\.collapsed) == [true, false])
        #expect(relaunched.sidebar.groups[1].id == empty)
        #expect(relaunched.groupMembers(group) == [kept, leaving])

        _ = await relaunched.closeAll(for: .terminal(leaving), force: true)
        #expect(relaunched.groupMembers(group) == [kept])
        #expect(try String(contentsOf: sidebarURL, encoding: .utf8).contains(leaving.uuidString) == false)
        // a group left with no terminal stays
        _ = await relaunched.closeAll(for: .terminal(kept), force: true)
        #expect(relaunched.sidebar.groups.count == 2)
        #expect(relaunched.sidebar.terminals.isEmpty)
    }

    @Test func nothingIsWrittenToTheSidebarFileWhileTerminalsJsonIsBlockedOrTheFileIsNewer() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        // a run that saved a group with a terminal in it
        let first = makeStore(prefs, folder: folder)
        let terminal = first.createStandaloneTerminal(workingDirectory: "/tmp")
        first.move(terminals: [terminal], toGroup: first.createGroup())
        first.teardownAll()
        let sidebarURL = folder.appendingPathComponent("app/state/terminal-sidebar.json")
        let saved = try Data(contentsOf: sidebarURL)

        // terminals.json of a newer schema: the registry starts empty on purpose, so the pruned layout must not be written back
        let workspaceURL = terminalWorkspaceURL(carrierFolder: folder.path)
        let savedWorkspace = try Data(contentsOf: workspaceURL)
        try Data(#"{"schemaVersion":999,"workspaces":[]}"#.utf8).write(to: workspaceURL)
        let blocked = makeStore(prefs, folder: folder)
        #expect(blocked.persistenceWriteBlocked)
        _ = blocked.createGroup()
        blocked.saveSidebarNow()
        blocked.teardownAll()
        #expect(try Data(contentsOf: sidebarURL) == saved)

        // a sidebar file of a newer schema is left as it is and every terminal shows, ungrouped
        try savedWorkspace.write(to: workspaceURL)
        let newer = Data(#"{"schemaVersion":2,"groups":[],"terminals":[],"future":true}"#.utf8)
        try newer.write(to: sidebarURL)
        let downgraded = makeStore(prefs, folder: folder)
        #expect(downgraded.sidebarSections().map { $0.group?.id } == [nil])
        #expect(downgraded.displayedTerminals().map(\.id) == [terminal])
        let id = downgraded.createStandaloneTerminal(workingDirectory: "/tmp")
        downgraded.move(terminals: [id], toGroup: downgraded.createGroup())
        downgraded.teardownAll()
        #expect(try Data(contentsOf: sidebarURL) == newer)
    }

    @Test func aCorruptSidebarFileIsMovedAsideAndEveryTerminalShowsUngrouped() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = makeStore(prefs, folder: folder)
        let terminal = first.createStandaloneTerminal(workingDirectory: "/tmp")
        first.teardownAll()
        let sidebarURL = folder.appendingPathComponent("app/state/terminal-sidebar.json")
        try FileManager.default.createDirectory(at: sidebarURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: sidebarURL)

        let second = makeStore(prefs, folder: folder)
        defer { second.teardownAll() }
        #expect(FileManager.default.fileExists(atPath: sidebarURL.path) == false)
        #expect(second.sidebarSections().map { $0.group?.id } == [nil])
        #expect(second.displayedTerminals().map(\.id) == [terminal])
    }
}

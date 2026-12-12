import AppKit
import CarrierTerminal
import Foundation
import SwiftUI
import Testing
@testable import Carrier
@testable import CarrierCore

private let english = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))

/// Says what runs in a pane by the id of its session, in place of the sampler.
@MainActor
private final class FakeProcessInspector: TerminalProcessInspecting {
    var runningBySessionId: [UUID: [String]] = [:]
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
            if let cmds = runningBySessionId[pane.session.id], cmds.isEmpty == false {
                mapped[pane.paneId] = cmds
            }
        }
        return TerminalProcessInspectionResult(commandsByPane: mapped)
    }
}

/// Polls on the main actor until `condition` holds. The limit counts polls that ran, not the clock: the events a session's exit comes in on are served by the
/// main queue, and while another test keeps the main thread busy for seconds none of them is, so a deadline on the clock would pass with the event still in
/// the queue. A wall-clock cap far above the limit is only there so that a hang still ends.
@MainActor
private func waitUntil(timeoutSeconds: TimeInterval = 10.0, _ condition: @MainActor () -> Bool) async -> Bool {
    let pollSeconds = 0.005
    let hardDeadline = Date().addingTimeInterval(timeoutSeconds * 12)
    var polls = 0
    while condition() == false {
        polls += 1
        if Double(polls) * pollSeconds > timeoutSeconds || Date() >= hardDeadline { return false }
        await Task.yield()
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return true
}

private func keyEvent(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command, keyCode: UInt16 = 40) throws -> NSEvent {
    try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
        characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode
    ))
}

@MainActor
struct CarrierTerminalStoreTests {
    private func makeIsolatedPreferences() -> (preferences: AppPreferences, cleanup: () -> Void) {
        let suite = "carrier.store.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    /// A store whose command panes run through `/bin/sh`, so a test needs neither the person's shell nor its hooks.
    private func makeCommandStore(_ prefs: AppPreferences, inspector: FakeProcessInspector? = nil) -> CarrierTerminalStore {
        CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark,
            processInspector: inspector ?? FakeProcessInspector(), processEnvironment: ["SHELL": "/bin/sh"]
        )
    }

    /// Opens a command pane in a standalone terminal and starts its real session.
    private func startCommandPane(
        _ store: CarrierTerminalStore, _ command: String, waitAfterCommand: Bool = false, owner: TerminalOwner = .terminal(UUID())
    ) throws -> (paneId: UUID, session: TerminalSession) {
        let tab = store.openTab(for: owner, workingDirectory: "/tmp", command: command, waitAfterCommand: waitAfterCommand)
        let session = try #require(store.session(for: tab.activePaneId))
        try session.start()
        return (tab.activePaneId, session)
    }

    @Test func oneSessionPerPaneIsKeptAcrossTabReorderAndPaneMoves() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark
        )
        defer { store.teardownAll() }

        let session = TerminalOwner.session(SessionKey(thisMac: "s-cache"))
        let t1 = store.openTab(for: session, workingDirectory: "/tmp")
        let p1 = t1.activePaneId
        let p2 = store.splitPane(p1, edge: .trailing)!.id
        let t2 = store.openTab(for: session, workingDirectory: "/tmp")
        let p3 = t2.activePaneId

        let s1 = store.session(for: p1)!
        let s2 = store.session(for: p2)!
        let s3 = store.session(for: p3)!
        #expect(Set([s1.id, s2.id, s3.id]).count == 3)

        #expect(store.moveTab(t2.id, toIndex: 0))
        #expect(store.session(for: p1) === s1)
        #expect(store.session(for: p2) === s2)
        #expect(store.session(for: p3) === s3)

        #expect(store.movePane(p2, toTarget: p3, edge: .bottom))
        #expect(store.session(for: p2) === s2)

        #expect(store.swapPanes(p1, p3))
        #expect(store.session(for: p1) === s1)
        #expect(store.session(for: p3) === s3)
    }

    @Test func closesTearDownSessionsAndSaveWorkspaceToTempFile() throws {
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

        let keepSession = TerminalOwner.session(SessionKey(thisMac: "session-keep"))
        let dropSession = TerminalOwner.session(SessionKey(thisMac: "session-drop"))
        let tab = store.openTab(for: keepSession, workingDirectory: "/tmp", title: "Main")
        let leftId = tab.activePaneId
        let right = store.splitPane(leftId, edge: .trailing, ratio: 0.4)!
        store.renamePane(right.id, customTitle: "Runner")
        _ = store.openTab(for: dropSession, workingDirectory: "/tmp")

        let session = store.session(for: leftId)!
        #expect(store.hasLiveSurfaces)

        // Quit teardown must flush workspace to disk and hang up the live shells.
        store.teardownAll()
        #expect(store.session(for: leftId) == nil)
        #expect(store.hasLiveSurfaces == false)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        _ = session

        // Reloading with the known sessions prunes removed sessions and keeps remaining split layout.
        let reloaded = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: fileURL),
            preferences: prefs,
            scheme: .dark,
            known: KnownSessions(ids: ["session-keep"]),
            fallbackDirectory: "/tmp"
        )
        #expect(reloaded.tabs(for: dropSession).isEmpty)
        let restoredTabs = reloaded.tabs(for: keepSession)
        #expect(restoredTabs.count == 1)
        #expect(restoredTabs[0].paneCount == 2)
        #expect(reloaded.pane(id: right.id)?.customTitle == "Runner")
    }

    @Test func closingAPaneHangsItsShellUp() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }

        let (paneId, session) = try startCommandPane(store, #"/bin/sh -c "sleep 60""#, owner: .session(SessionKey(thisMac: "s-hangup")))
        let pid = try #require(session.shellProcessID)
        #expect(Darwin.kill(pid, 0) == 0)

        #expect(await store.closePane(id: paneId, force: true))
        // the exit status says so at once, and the process is gone once it was collected
        #expect(session.exitStatus == 129)
        #expect(store.session(for: paneId) == nil)
        #expect(await waitUntil { Darwin.kill(pid, 0) != 0 })
    }

    @Test func aCommandPaneClosesOnExitZeroHoldsAFailureUntilReturnAndExits127ForAMissingProgram() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }

        // exit 0 closes the pane, and with it the tab and the terminal
        let ok = try startCommandPane(store, #"/bin/sh -c "exit 0""#, waitAfterCommand: true)
        #expect(await waitUntil { store.pane(id: ok.paneId) == nil })
        #expect(store.held.isEmpty)

        // a failure holds the pane, with its status, until Return
        let failed = try startCommandPane(store, #"/bin/sh -c "exit 3""#, waitAfterCommand: true)
        #expect(await waitUntil { store.held[failed.paneId] == 3 })
        #expect(store.pane(id: failed.paneId) != nil)
        store.focusedPaneResolverForTests = { failed.paneId }
        let other = try keyEvent("a", [])
        #expect(store.handleKeyDownEvent(other) === other)
        #expect(store.pane(id: failed.paneId) != nil)
        #expect(store.handleKeyDownEvent(try keyEvent("\r", [], keyCode: 36)) == nil)
        #expect(store.pane(id: failed.paneId) == nil)
        #expect(store.held.isEmpty)

        // a program that was not found is 127, and holds the same way
        let missing = try startCommandPane(store, "/carrier-tests/no-such-program", waitAfterCommand: true)
        #expect(await waitUntil { store.held[missing.paneId] == 127 })
        #expect(missing.session.exitStatus == 127)

        // a command that holds itself (Continue in Terminal's script waits for Return) is closed when it ends, whatever its status
        let selfHolding = try startCommandPane(store, #"/bin/sh -c "exit 3""#, waitAfterCommand: false)
        #expect(await waitUntil { store.pane(id: selfHolding.paneId) == nil })
    }

    @Test func aShellThatEndsClosesItsPane() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        // a pane with no command is the person's shell: here `/bin/sh` reading the end of its input, so no hooks are needed
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let session = try #require(store.session(for: paneId))
        try session.start()
        session.send("exit 4\n")
        #expect(await waitUntil { store.pane(id: paneId) == nil })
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

        let session = TerminalOwner.session(SessionKey(thisMac: "busy-session"))
        let tab = store.openTab(for: session, workingDirectory: "/tmp")
        let idlePane = tab.activePaneId
        let busyPane = store.splitPane(idlePane, edge: .trailing, customTitle: "Dev server")!.id

        let idleSession = store.session(for: idlePane)!
        let busySession = store.session(for: busyPane)!
        inspector.runningBySessionId[busySession.id] = ["vite", "vitest"]

        // Idle pane closes cleanly without confirmation.
        #expect(await store.pendingConfirmation(for: .pane(idlePane), bundle: english.bundle, locale: english.locale) == nil)
        #expect(await store.closePane(id: idlePane, force: false))
        #expect(store.pane(id: idlePane) == nil)
        #expect(store.session(for: idlePane) == nil)
        _ = idleSession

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
        #expect(store.session(for: busyPane) === busySession)

        // Switching confirmation off allows closing even with running command reported.
        var settings = prefs.terminal
        settings.confirmCloseRunningProcess = false
        prefs.terminal = settings
        #expect(await store.pendingConfirmation(for: .pane(busyPane), bundle: english.bundle, locale: english.locale) == nil)

        // Inspector failure fails safe conservatively without leaking raw process error details into user copy.
        settings.confirmCloseRunningProcess = true
        prefs.terminal = settings
        inspector.runningBySessionId = [:]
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
        inspector.runningBySessionId[busySession.id] = ["cmd-a", "cmd-b", "cmd-c", "cmd-d", "cmd-e"]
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

        // Forced close tears down sessions synchronously.
        #expect(await store.closeAll(for: session, force: true))
        #expect(store.tabs(for: session).isEmpty)
        #expect(store.session(for: busyPane) == nil)
    }

    @Test func aPaneAsksBeforeClosingExactlyWhileSomethingRunsInIt() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        // the fake sampler names nothing: what the session says is enough
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }

        let running = try startCommandPane(store, #"/bin/sh -c "sleep 60""#)
        let question = await store.pendingConfirmation(for: .pane(running.paneId), bundle: english.bundle, locale: english.locale)
        #expect(question?.message.contains("sleep 60") == true)
        #expect(await store.pendingConfirmation(for: .all, bundle: english.bundle, locale: english.locale) != nil)

        // a pane whose program ended asks nothing, and so does one with the setting off
        let done = try startCommandPane(store, #"/bin/sh -c "exit 0""#, waitAfterCommand: true)
        #expect(await waitUntil { done.session.exitStatus != nil })
        #expect(await store.pendingConfirmation(for: .pane(done.paneId)) == nil)
        var settings = prefs.terminal
        settings.confirmCloseRunningProcess = false
        prefs.terminal = settings
        #expect(await store.pendingConfirmation(for: .pane(running.paneId)) == nil)
    }

    @Test func theConfigurationOfAPaneHasItsShellItsHooksAndTheClaudeScrub() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-config-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: terminalWorkspaceURL(carrierFolder: root.path)),
            preferences: prefs, scheme: .dark,
            processEnvironment: ["SHELL": "/bin/bash", "CLAUDE_CONFIG_DIR": "/mine/claude", "CODEX_HOME": "/mine/codex", "CLAUDECODE": "1"]
        )
        defer { store.teardownAll() }

        // a standalone shell: the person's login shell, the hooks under the Carrier folder, the Claude variables of another session out, the accounts' folders given back
        let shellTab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", envVars: ["FOO": "bar", "CODEX_HOME": "/pane/codex"])
        let shell = try #require(store.session(for: shellTab.activePaneId)).shell
        #expect(shell.path == "/bin/bash" && shell.arguments == nil && shell.workingDirectory == "/tmp")
        #expect(shell.integrationDirectory == root.appendingPathComponent("app/cache/terminal-shell").path)
        #expect(shell.unsetEnvironment == ["CLAUDECODE", "CLAUDE_*"])
        #expect(shell.environment == ["FOO": "bar", "CLAUDE_CONFIG_DIR": "/mine/claude", "CODEX_HOME": "/pane/codex"])
        #expect(store.registry.pane(id: shellTab.activePaneId)?.envVars == ["FOO": "bar", "CODEX_HOME": "/pane/codex"])

        // a pane with a command is a classic terminal: no hooks, the command through the login shell
        let commandTab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "pnpm dev")
        let command = try #require(store.session(for: commandTab.activePaneId)).shell
        #expect(command.arguments == ["-lc", "pnpm dev"] && command.integrationDirectory == nil)
        #expect(command.unsetEnvironment == ["CLAUDECODE", "CLAUDE_*"])

        // the person's shell is only taken when it is a path, else the system's
        let relative = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark, processEnvironment: ["SHELL": "zsh"])
        let tab = relative.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        #expect(try #require(relative.session(for: tab.activePaneId)).shell.path == "/bin/zsh")
        relative.teardownAll()
    }

    @Test func theEnvironmentOfSettingsNeverReplacesWhatCarrierManagesOrSets() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        var settings = prefs.terminal
        // the stored text as a hand-edit could leave it: managed names, a control character and a prefix that would remove a managed name
        settings.shell.environment = "FOO=bar\nTERM=dumb\nLANG=C\nTERM_PROGRAM=x\nCOLORTERM=no\nZDOTDIR=/z\nXDG_DATA_DIRS=/x\nCARRIER_TERM_TOKEN=t\nBAD=a\u{0}b\nCODEX_HOME=/theirs\nCLAUDE_CONFIG_DIR=/theirs"
        settings.shell.unsetEnvironment = "AWS_*\nTERM*\nCARRIER_TERM_*\nLANG\nCODEX_HOME"
        prefs.terminal = settings

        // no CODEX_HOME or CLAUDE_CONFIG_DIR in the app's own environment: the person's passes through
        let bare = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark, processEnvironment: ["SHELL": "/bin/bash"])
        defer { bare.teardownAll() }
        let freePane = try #require(bare.openTab(for: .terminal(UUID()), workingDirectory: "/tmp").activePane)
        let free = bare.sessionConfiguration(for: freePane).shell
        #expect(free.environment == ["FOO": "bar", "CODEX_HOME": "/theirs", "CLAUDE_CONFIG_DIR": "/theirs"])
        #expect(free.unsetEnvironment == ["CLAUDECODE", "CLAUDE_*", "AWS_*", "CODEX_HOME"])

        // the app's own win, and the person cannot remove them
        let own = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark,
            processEnvironment: ["SHELL": "/bin/bash", "CODEX_HOME": "/mine/codex", "CLAUDE_CONFIG_DIR": "/mine/claude"]
        )
        defer { own.teardownAll() }
        let tab = own.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", envVars: ["CLAUDE_CONFIG_DIR": "/pane/claude"])
        let shell = own.sessionConfiguration(for: try #require(tab.activePane)).shell
        #expect(shell.environment == ["FOO": "bar", "CODEX_HOME": "/mine/codex", "CLAUDE_CONFIG_DIR": "/pane/claude"])
    }

    @Test func aNewTerminalOfTheDrawerStartsInTheStartFolderWhileItExists() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark, processEnvironment: ["SHELL": "/bin/bash"])
        defer { store.teardownAll() }
        #expect(store.startFolder == NSHomeDirectory())

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("start-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var settings = prefs.terminal
        settings.shell.startFolder = folder.path
        prefs.terminal = settings
        #expect(store.startFolder == folder.path, "read when the drawer opens a terminal, not when the store was made")

        settings.shell.startFolder = "relative/folder"
        prefs.terminal = settings
        #expect(store.startFolder == NSHomeDirectory(), "a stored relative path is ignored")
        try FileManager.default.removeItem(at: folder)
        settings.shell.startFolder = folder.path
        prefs.terminal = settings
        #expect(store.startFolder == NSHomeDirectory(), "a folder that is gone")
    }

    @Test func syncsTerminalSettingsAndThemesIntoOpenPanesWithoutRestart() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))

        // Every theme follows Translucent windows: glass when it is on, an opaque surface when it is off.
        prefs.setTranslucent(true)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(store.appearanceProfile.theme == .carrier)
        #expect(session.configuration.appearance.backgroundOpacity == 0)

        prefs.theme = .ocean
        prefs.accent = .orange
        prefs.tint = .strong
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(store.appearanceProfile.theme == .ocean)
        #expect(store.appearanceProfile.accent == .orange)
        #expect(store.appearanceProfile.tint == .strong)
        #expect(session.configuration.appearance.backgroundOpacity == 0)

        prefs.setTranslucent(false)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.backgroundOpacity == 1)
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
        terminal.dimInactivePanes = true
        terminal.focusFollowsMouse = true
        terminal.optionAsAlt = .left
        terminal.copyOnSelect = true
        terminal.scrollbackLimit = .mb50
        prefs.terminal = terminal

        store.syncAppearance(preferences: prefs, scheme: .light)
        let look = session.configuration
        #expect(store.appearanceProfile.theme == .forest)
        #expect(store.appearanceProfile.scheme == .light)
        #expect(store.appearanceProfile.dimInactivePanes == true)
        #expect(store.appearanceProfile.focusFollowsMouse == true)
        #expect(look.appearance.cursorShape == .bar && look.appearance.cursorBlink == false)
        #expect(look.appearance.horizontalPadding == 14 && look.appearance.verticalPadding == 12)
        #expect(look.appearance.minimumContrast == 4.5)
        #expect(look.appearance.fontName == "Menlo" && look.appearance.fontSize == 15 && look.appearance.ligatures == false)
        #expect(look.behavior.optionAsAlt == .left && look.behavior.copyOnSelect && look.behavior.scrollbackBytes == 50_000_000)
        #expect(look.appearance.theme.palette.count == 16)
        #expect(look.appearance.backgroundOpacity == 0)
        // the shell is the pane's own: a change of look does not reach it
        #expect(look.shell.arguments == ["-lc", "true"] && session.shell.arguments == ["-lc", "true"])
    }

    @Test func theMapperGivesEveryThemeInBothSchemesItsColoursAndTheSettingsOfThePage() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.cursorStyle = .underline
        terminal.cursorBlink = false
        terminal.paddingX = 3
        terminal.paddingY = 5
        terminal.minimumContrast = 7
        terminal.fontFamilyOverride = "Menlo"
        terminal.fontSizeOverride = 17
        terminal.fontLigaturesOverride = false
        terminal.optionAsAlt = .both
        terminal.copyOnSelect = true
        terminal.scrollbackLimit = .mb100
        prefs.terminal = terminal

        #expect(Theme.allCases.count == 32)
        for theme in Theme.allCases {
            for scheme in [ThemeScheme.light, .dark] {
                for translucent in [true, false] {
                    let profile = TerminalAppearanceMapper.makeProfile(theme: theme, scheme: scheme, preferences: prefs, translucent: translucent)
                    let config = TerminalAppearanceMapper.configuration(for: profile)
                    let name = "\(theme) \(scheme) translucent \(translucent)"
                    let colours = config.appearance.theme
                    #expect(colours.foreground == RGB(profile.foreground) && colours.background == RGB(profile.background), Comment(rawValue: name))
                    #expect(colours.cursor == RGB(profile.cursorColor) && colours.cursorText == RGB(profile.cursorText), Comment(rawValue: name))
                    #expect(colours.bold == RGB(profile.boldColor) && colours.selection == RGB(profile.selectionBackground), Comment(rawValue: name))
                    #expect(colours.palette == profile.palette.map(RGB.init) && colours.palette.count == 16, Comment(rawValue: name))
                    #expect(config.appearance.backgroundOpacity == (translucent ? 0 : 1), Comment(rawValue: name))
                    #expect(config.appearance.cursorShape == .underline && config.appearance.cursorBlink == false)
                    #expect(config.appearance.fontName == "Menlo" && config.appearance.fontSize == 17 && config.appearance.ligatures == false)
                    #expect(config.appearance.horizontalPadding == 3 && config.appearance.verticalPadding == 5)
                    #expect(config.appearance.minimumContrast == 7)
                    #expect(config.behavior.optionAsAlt == .both && config.behavior.copyOnSelect && config.behavior.scrollbackBytes == 100_000_000)
                }
            }
        }
        // Reduce Transparency, when the person never chose: the surface is opaque
        let reduced = TerminalAppearanceProfile(theme: .carrier, scheme: .dark, translucent: prefs.translucent(systemReducesTransparency: true))
        #expect(TerminalAppearanceMapper.configuration(for: reduced).appearance.backgroundOpacity == 1)
    }

    @Test func theKeysOfTheFocusedPaneAreCommandKFindAndTheMatchesAndOtherwisePassThrough() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let (paneId, session) = try startCommandPane(store, #"/bin/sh -c "echo hello-clear; sleep 30""#)
        #expect(await waitUntil { session.engine.snapshot().lines.joined().contains("hello-clear") })

        // outside a focused terminal the keys pass through untouched
        let clear = try keyEvent("k")
        #expect(store.handleKeyDownEvent(clear) === clear)

        store.focusedPaneResolverForTests = { paneId }
        // ⌘P is the window's, whatever holds the keyboard: the palette opens over a pane
        let palette = try keyEvent("p")
        #expect(store.handleKeyDownEvent(palette) === palette)
        // nothing to clear over a program that owns the terminal; the key is the pane's all the same
        #expect(store.handleKeyDownEvent(clear) == nil)
        #expect(store.clearScrollback(paneId: paneId))

        #expect(session.isFindOpen == false)
        #expect(store.handleKeyDownEvent(try keyEvent("f", .command, keyCode: 3)) == nil)
        #expect(session.isFindOpen)
        // ⌘G and ⇧⌘G are the pane's once there is a search, and the menu's before
        let next = try keyEvent("g", .command, keyCode: 5)
        #expect(store.handleKeyDownEvent(next) === next)
        #expect(store.search("hello", paneId: paneId))
        #expect(store.handleKeyDownEvent(next) == nil)
        #expect(store.handleKeyDownEvent(try keyEvent("g", [.command, .shift], keyCode: 5)) == nil)
        #expect(store.endSearch(paneId: paneId))
        #expect(session.isFindOpen == false)
    }

    @Test func commandWClosesTheFocusedPaneAndNotTheWindow() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        var settings = prefs.terminal
        settings.confirmCloseRunningProcess = false
        prefs.terminal = settings
        let (paneId, _) = try startCommandPane(store, #"/bin/sh -c "sleep 30""#)

        // with no terminal focused ⌘W is the menu's: it closes the window
        let close = try keyEvent("w", .command, keyCode: 13)
        #expect(store.handleKeyDownEvent(close) === close)
        #expect(store.pane(id: paneId) != nil)

        // with a pane focused it is the pane's, and the only pane of a tab takes the tab with it
        store.focusedPaneResolverForTests = { paneId }
        #expect(store.handleKeyDownEvent(close) == nil)
        #expect(await waitUntil { store.pane(id: paneId) == nil })
    }

    /// With the person's own shell (zsh, hooks written under a throwaway folder): a typed command is a block and the row hears how it ended.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_IT_TERMINAL"] != nil))
    func liveShellReportsABlockAndTellsTheRowWhenACommandEnded() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-live-\(UUID().uuidString)", isDirectory: true)
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: root)
        }
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: terminalWorkspaceURL(carrierFolder: root.path)), preferences: prefs, scheme: .dark,
            processEnvironment: ["SHELL": "/bin/zsh"]
        )
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let session = try #require(store.session(for: paneId))
        try session.start()
        #expect(await waitUntil { session.isNativeInputActive })
        #expect(store.ttyName(of: paneId)?.hasPrefix("ttys") == true)

        session.inputText = "false"
        session.submit()
        #expect(await waitUntil { store.status.lastCommands[paneId]?.exitCode == 1 })
        #expect(session.blocks.last?.command == "false")
    }

    /// The pane as the window shows it, with the person's own shell (zsh, its hooks under a throwaway folder): the `carrier` style, a typed command as a block, ↑ recalls it and the grid follows the window.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_IT_TERMINAL"] != nil))
    func livePaneInAWindowShowsTheCommandLineBlocksAndFollowsTheSize() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-live-view-\(UUID().uuidString)", isDirectory: true)
        defer {
            cleanup()
            try? FileManager.default.removeItem(at: root)
        }
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: terminalWorkspaceURL(carrierFolder: root.path)), preferences: prefs, scheme: .dark,
            processEnvironment: ["SHELL": "/bin/zsh"]
        )
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let paneId = tab.activePaneId
        let session = try #require(store.session(for: paneId))
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: CarrierTerminalView(store: store, paneId: paneId, autoFocus: true))
        window.orderBack(nil)
        defer {
            store.teardownAll()
            window.orderOut(nil)
        }
        #expect(await waitUntil { session.isStarted && session.showsInputPanel && session.isNativeInputActive })

        let narrow = session.engine.size
        window.setContentSize(NSSize(width: 1000, height: 500))
        #expect(await waitUntil { session.engine.size.cols > narrow.cols && session.engine.size.rows > narrow.rows })

        session.inputText = "echo carrier-block"
        session.submit()
        #expect(await waitUntil { session.blocks.last?.command == "echo carrier-block" && session.blocks.last?.finishedAt != nil })
        #expect(await waitUntil { session.isNativeInputActive })
        #expect(session.showOlderCommand())
        #expect(session.inputText == "echo carrier-block")
    }

    @Test func theInspectorAsksTheSamplerForTheProgramsOnEachPanesTTYAndLogsAFailure() async throws {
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
        func input(_ id: UUID) throws -> TerminalPaneInspectionInput {
            TerminalPaneInspectionInput(paneId: id, session: try TerminalSession())
        }
        let ttys = [busy: "ttys001", idle: "ttys002"]
        #expect(shortTTYName("/dev/ttys001") == "ttys001" && shortTTYName(" ttys001\n") == "ttys001" && shortTTYName("") == nil)
        // a session whose shell did not start has no tty
        #expect(shortTTYName(of: try input(bare)) == nil)

        let logs = Logs()
        let inspector = SamplerProcessInspector(sampler: Sampler(), tty: { ttys[$0.paneId] }, log: { logs.append($0) })
        // the programs that are not a shell, each once; an idle prompt and a pane with no shell say nothing and are no error
        let result = await inspector.inspectActiveCommands(in: [try input(busy), try input(idle), try input(bare)])
        #expect(result == TerminalProcessInspectionResult(commandsByPane: [busy: ["vite", "node"]]))
        #expect(logs.count == 0)
        // a machine that cannot list processes is an error, which the confirmation takes for "could not verify", and it is logged
        let failing = SamplerProcessInspector(sampler: Sampler(fails: true), tty: { ttys[$0.paneId] }, log: { logs.append($0) })
        #expect(await failing.inspectActiveCommands(in: [try input(busy)]).inspectionError != nil)
        #expect(logs.count == 1)
    }

    @Test func theSamplerIsGivenTheShortNameOfTheTTYOfTheSession() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: #"/bin/sh -c "sleep 30""#)
        #expect(store.ttyName(of: tab.activePaneId) == nil)
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(store.ttyName(of: tab.activePaneId) == nil)
        try session.start()
        let tty = try #require(store.ttyName(of: tab.activePaneId))
        #expect(tty.hasPrefix("ttys") && tty.contains("/") == false)
        #expect(session.ttyName == "/dev/" + tty)
    }

    @Test func pruneSessionsTearsDownTheSessionsOfOwnersThatAreGone() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: prefs,
            scheme: .dark,
            observesSystemAppearance: true
        )
        let keepSession = TerminalOwner.session(SessionKey(thisMac: "s-keep"))
        let dropSession = TerminalOwner.session(SessionKey(thisMac: "s-drop"))
        let t1 = store.openTab(for: keepSession, workingDirectory: "/tmp")
        let t2 = store.openTab(for: dropSession, workingDirectory: "/tmp")
        let p1 = t1.activePaneId
        let p2 = t2.activePaneId
        _ = store.session(for: p1)
        _ = store.session(for: p2)

        // pruneSessions tears down unlisted sessions synchronously.
        store.pruneSessions(keeping: [SessionKey(thisMac: "s-keep")])
        #expect(store.tabs(for: dropSession).isEmpty)
        #expect(store.session(for: p2) == nil)
        #expect(store.session(for: p1) != nil)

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
        let s1 = TerminalOwner.session(SessionKey(thisMac: "s-one"))
        let s2 = TerminalOwner.session(SessionKey(thisMac: "s-two"))
        _ = store.openTab(for: s1, workingDirectory: "/tmp")
        _ = store.openTab(for: s2, workingDirectory: "/tmp")

        // First poll missing s2 (stale snapshot or concurrent session creation race) keeps s2 alive.
        store.reconcileKnownSessions(["s-one"], host: ServerChoice.thisMacID)
        #expect(store.tabs(for: s1).count == 1)
        #expect(store.tabs(for: s2).count == 1)

        // When s2 appears in the next poll, its strike resets cleanly.
        store.reconcileKnownSessions(["s-one", "s-two"], host: ServerChoice.thisMacID)
        store.reconcileKnownSessions(["s-one"], host: ServerChoice.thisMacID)
        #expect(store.tabs(for: s2).count == 1)

        // A second consecutive authoritative miss prunes s2 while preserving s1 and quick tabs.
        store.reconcileKnownSessions(["s-one"], host: ServerChoice.thisMacID)
        #expect(store.tabs(for: s1).count == 1)
        #expect(store.tabs(for: s2).isEmpty)
    }

    @Test func aHostsListOnlyPrunesTheTerminalsOfThatHostsSessionsWhateverTheOtherHostHas() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark)
        // the same session id on two hosts is two sessions, and `casa` never lists anything in this test: it is not answering
        let mine = TerminalOwner.session(SessionKey(thisMac: "s"))
        let theirs = TerminalOwner.session(SessionKey(host: "casa", id: "s"))
        let lonely = TerminalOwner.session(SessionKey(host: "casa", id: "t"))
        for owner in [mine, theirs, lonely] { _ = store.openTab(for: owner, workingDirectory: "/tmp") }

        // This Mac lists nothing, twice: its own terminals go, the other host's stay
        store.reconcileKnownSessions([], host: ServerChoice.thisMacID)
        store.reconcileKnownSessions([], host: ServerChoice.thisMacID)
        #expect(store.tabs(for: mine).isEmpty)
        #expect(store.tabs(for: theirs).count == 1 && store.tabs(for: lonely).count == 1)

        // the other host lists its own `s` only: `t` goes after the second list, `s` stays
        store.reconcileKnownSessions(["s"], host: "casa")
        store.reconcileKnownSessions(["s"], host: "casa")
        #expect(store.tabs(for: theirs).count == 1 && store.tabs(for: lonely).isEmpty)
    }

    @Test func aListThatIsStaleOrWasNotReadInFullPrunesNothingAndAListReadInFullDoes() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let store = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark)
        let owner = TerminalOwner.session(SessionKey(host: "casa", id: "s"))
        _ = store.openTab(for: owner, workingDirectory: "/tmp")
        // the host did not answer (its last rows are kept, stale), or the read was not in full, or it never answered: it lists nothing, however many times it is told
        let stale = HostSessions(host: "casa", reach: .unreachable, read: true, stale: true, authoritative: false)
        let partial = HostSessions(host: "casa", reach: .connected(version: nil), read: true, stale: false, authoritative: false)
        let unread = HostSessions(host: "casa", reach: .unreachable, read: false, stale: true, authoritative: false)
        for list in [stale, partial, unread, stale, partial, unread] { store.reconcileKnownSessions(list) }
        #expect(store.tabs(for: owner).count == 1)
        // read in full, twice, and the session is not in it: gone
        let full = HostSessions(host: "casa", reach: .connected(version: nil), read: true, stale: false, authoritative: true)
        store.reconcileKnownSessions(full)
        #expect(store.tabs(for: owner).count == 1)
        store.reconcileKnownSessions(full)
        #expect(store.tabs(for: owner).isEmpty)
    }

    @Test func concurrentClosesOfTheSamePaneCoalesceIntoSingleConfirmationPrompt() async {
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
        let session = store.session(for: paneId)!
        inspector.runningBySessionId[session.id] = ["node"]

        var prompts: [Question] = []
        store.onCloseConfirmationNeeded = { _, question in
            prompts.append(question)
            return false
        }

        // Overlapping closes of the same pane while inspection is in flight must produce only one prompt.
        async let first = store.closePane(id: paneId)
        async let second = store.closePane(id: paneId)
        #expect(await [first, second].filter { $0 }.isEmpty)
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

    @Test func selectPaneSkipsNoopWrites() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("carrier-shim-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let workspaceFile = terminalWorkspaceURL(carrierFolder: tempRoot.path)
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: workspaceFile),
            preferences: prefs,
            scheme: .dark,
            processInspector: FakeProcessInspector()
        )
        let firstTab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        #expect(store.integrationDirectory.path == tempRoot.appendingPathComponent("app/cache/terminal-shell").path)

        // Selecting an already-active pane must not trigger redundant synchronous writes.
        try? FileManager.default.removeItem(at: workspaceFile)
        store.selectPane(firstTab.activePaneId)
        #expect(FileManager.default.fileExists(atPath: workspaceFile.path) == false)

        store.teardownAll()
    }

    @Test func continuingASessionThatAlreadyRunsInTheDrawerFocusesItsTabAndPaneInsteadOfOpeningASecondOne() {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = CarrierTerminalStore(
            preferences: prefs, scheme: .dark, processInspector: FakeProcessInspector(), processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }
        let owner = TerminalOwner.epic(repo: "AshuLab/carrier", issue: 42)
        let resumed = store.openTab(for: owner, workingDirectory: "/tmp", command: "claude --resume a")
        let other = store.openTab(for: owner, workingDirectory: "/tmp", command: "claude --resume b")
        #expect(store.activeTab(for: owner)?.id == other.id)

        #expect(store.focusPane(running: "claude --resume a", for: owner))
        #expect(store.tabs(for: owner).count == 2)
        #expect(store.activeTab(for: owner)?.id == resumed.id)
        #expect(store.activeTab(for: owner)?.activePaneId == resumed.activePaneId)

        #expect(store.focusPane(running: "claude --resume c", for: owner) == false)
        #expect(store.tabs(for: owner).count == 2)
    }

    @Test func epicContinueInTerminalSkipsPersistenceAndClosesOnAProcessExit() async throws {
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
            processInspector: FakeProcessInspector(),
            processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }
        let tab = store.openTab(
            for: owner,
            workingDirectory: launch.workingDirectory,
            command: launch.command,
            title: "Claude · Author"
        )
        let shell = try #require(store.session(for: tab.activePaneId)).shell
        #expect(shell.workingDirectory == launch.workingDirectory)
        #expect(shell.arguments == ["-lc", launch.command])
        #expect(shell.environment.isEmpty)

        // Epic resume tabs remain ephemeral in terminals.json even when saved synchronously.
        store.saveWorkspaceNow()
        let saved = fileStore.load()
        #expect(saved?.workspaces.contains { $0.owner == owner } != true)

        // The pane that was never started is closed the way the person closes it, and the drawer has no tab left.
        #expect(await store.closeTab(id: tab.id, force: true))
        #expect(store.tabs(for: owner).isEmpty)

        // A resumed CLI that exits cleanly closes its pane and the drawer is left with no tab; one that fails ends its pane too, because the script holds for Return itself.
        let clean = try startCommandPane(store, #"/bin/sh -c "exit 0""#, owner: owner)
        #expect(await waitUntil { store.tabs(for: owner).isEmpty && store.pane(id: clean.paneId) == nil })
        let failing = try startCommandPane(store, #"/bin/sh -c "exit 3""#, owner: owner)
        #expect(await waitUntil { store.tabs(for: owner).isEmpty && store.pane(id: failing.paneId) == nil })
    }

    @Test func ephemeralStoreIsolatesHooksInTempDirectoryAndLiveObserversReloadDefaults() async {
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
        #expect(store.integrationDirectory.resolvingSymlinksInPath().path.hasPrefix(tempPrefix))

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

    @Test func aCommandTheSessionReportsFinishedIsReadPerPane() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        let open = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let other = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let openPane = try #require(store.standaloneTerminal(id: open)?.activeTab.activePaneId)
        let otherPane = try #require(store.standaloneTerminal(id: other)?.activeTab.activePaneId)

        // what the session's blocks say when the shell's hooks mark the end of a command
        store.commandFinished(paneId: openPane, block: .init(id: 0, command: "swift build", exitCode: 0, duration: 3))
        store.commandFinished(paneId: otherPane, block: .init(id: 0, command: "  ", exitCode: 2, duration: 9))
        #expect(store.status.lastCommands.count == 2)

        let opened = try #require(store.status.lastCommands[openPane])
        #expect(opened.exitCode == 0 && opened.durationNanos == 3_000_000_000 && opened.command == "swift build")
        let elsewhere = try #require(store.status.lastCommands[otherPane])
        #expect(elsewhere.exitCode == 2 && elsewhere.durationNanos == 9_000_000_000 && elsewhere.command == nil)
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

    @Test func withDimAndFocusFollowsMouseOnTheOtherPaneBecomesTheActiveOneAndTheFirstIsTheDimmedOne() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        var terminal = prefs.terminal
        terminal.dimInactivePanes = true
        terminal.focusFollowsMouse = true
        prefs.terminal = terminal
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }

        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let left = tab.activePaneId
        let right = try #require(store.splitPane(left, edge: .trailing)).id
        #expect(store.appearanceProfile.dimInactivePanes && store.appearanceProfile.focusFollowsMouse)
        // the host view dims a split pane that is not its tab's active one, and the pointer entering a pane selects it, which focuses its session
        store.selectPane(right)
        let location = try #require(store.registry.location(ofPaneId: right))
        #expect(store.registry.tab(id: location.tabId)?.activePaneId == right)
        #expect(store.session(for: left) != nil && store.session(for: right) != nil)
    }

    @Test func aBellAndANotificationOfAProgramReachTheStatusModelPerPaneAndAreForgottenWithIt() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        var told: [TerminalNoticeInput] = []
        store.onNotice = { told.append($0) }

        // a real program rings the bell and asks for a desktop notification (OSC 9), then stays
        let ringing = try startCommandPane(store, #"/bin/sh -c "printf '\a\033]9;Build done\007'; sleep 60""#)
        let quiet = try startCommandPane(store, #"/bin/sh -c "sleep 60""#)
        #expect(await waitUntil { store.status.lastBells[ringing.paneId] != nil && store.status.lastNotices[ringing.paneId] != nil })
        #expect(store.status.lastNotices[ringing.paneId]?.body == "Build done")
        // and the app is told, once, where it came from
        #expect(told.map(\.pane) == [ringing.paneId] && told.map(\.notice.body) == ["Build done"])
        #expect(told.first.map { store.registry.location(ofPaneId: $0.pane)?.owner == $0.owner } == true)
        #expect(store.status.lastBells[quiet.paneId] == nil && store.status.lastNotices[quiet.paneId] == nil)

        // closing the pane takes them away
        #expect(await store.closePane(id: ringing.paneId, force: true))
        #expect(store.status.lastBells[ringing.paneId] == nil && store.status.lastNotices[ringing.paneId] == nil)
    }

    @Test func aPaneWithACommandOfItsOwnOrOutsideTheTerminalListSaysNothingAboutAFinishedCommand() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }

        // a command pane has no shell hooks, so its session says nothing; were it to, the row still does not pretend
        let terminal = TerminalOwner.terminal(UUID())
        let commandTab = store.openTab(for: terminal, workingDirectory: "/tmp", command: "claude")
        let session = store.openTab(for: .session(SessionKey(thisMac: "s-status")), workingDirectory: "/tmp")
        let block = PaneObservation.Finished(id: 0, command: "x", exitCode: 1, duration: 1)
        store.commandFinished(paneId: commandTab.activePaneId, block: block)
        store.commandFinished(paneId: session.activePaneId, block: block)
        #expect(store.status.lastCommands.isEmpty)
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

// The style and the shell of Settings › Terminal, through the store.
extension CarrierTerminalStoreTests {
    @Test func theStyleOfSettingsReachesTheOpenPanesAtOnce() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(session.configuration.style == .carrier)

        var terminal = prefs.terminal
        terminal.style = .classic
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.style == .classic)

        terminal.style = .carrier
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.style == .carrier)
    }

    @Test func theShellOfSettingsIsTheOneOfNewPanesAndOpenOnesKeepTheirs() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let first = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        let open = try #require(store.session(for: first.activePaneId))
        #expect(open.shell.path == "/bin/sh")

        var terminal = prefs.terminal
        terminal.shellPath = "/bin/bash"
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(open.shell.path == "/bin/sh")
        let second = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        #expect(try #require(store.session(for: second.activePaneId)).shell.path == "/bin/bash")

        // a command goes through the login shell whatever Settings names: it is run with `-lc`
        let command = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        #expect(try #require(store.session(for: command.activePaneId)).shell.path == "/bin/sh")

        // a program that is gone since it was chosen falls back to the login shell
        terminal.shellPath = "/nowhere/fish"
        prefs.terminal = terminal
        let third = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp")
        #expect(try #require(store.session(for: third.activePaneId)).shell.path == "/bin/sh")
    }
}

// The blocks group of Settings › Terminal, through the store.
extension CarrierTerminalStoreTests {
    @Test func theBlocksOfSettingsReachTheOpenPanesAtOnce() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(session.configuration.blocks == TerminalConfiguration().blocks)

        var terminal = prefs.terminal
        terminal.blocks.spacing = 0
        terminal.blocks.showDividers = false
        terminal.blocks.statusBarSucceeded = true
        terminal.blocks.failedColor = RGBA(hex: 0xff00ff)
        terminal.blocks.hoverColor = RGBA(hex: 0x102030)
        terminal.blocks.hoverMargin = 4
        terminal.blocks.pinCommand = false
        terminal.blocks.showBar = false
        terminal.blocks.copyCommand = false
        terminal.blocks.runAgain = false
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        let blocks = session.configuration.blocks
        #expect(blocks.spacing == 0 && blocks.showDividers == false && blocks.statusBars.succeeded && blocks.pinCommand == false)
        #expect(blocks.colors?.failed == RGB(0xff, 0x00, 0xff))
        #expect(blocks.hover.color == RGB(0x10, 0x20, 0x30) && blocks.hover.margin == 4)
        #expect(blocks.showBar == false && blocks.actions == [.copyOutput, .selectOutput])

        // back to following the theme: the package is given nothing, not the theme's colours
        terminal.blocks.failedColor = nil
        terminal.blocks.hoverColor = nil
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.blocks.colors == nil && session.configuration.blocks.hover.color == nil)
    }
}

// The command line group of Settings › Terminal, through the store.
extension CarrierTerminalStoreTests {
    @Test func theCommandLineOfSettingsReachesTheOpenPanesAtOnce() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(session.configuration.input == TerminalConfiguration().input)

        var terminal = prefs.terminal
        terminal.input.chips = [.time, .directory]
        terminal.input.historySize = 0
        terminal.input.autosuggestions = false
        terminal.input.completions = false
        terminal.input.showStop = false
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.input.chips == [.time, .directory])
        #expect(session.configuration.input.historySize == 0 && session.configuration.input.autosuggestions == false && session.configuration.input.completions == false)
        #expect(session.configuration.input.showStop == false)

        // no chip at all is an empty list in the pane, not the package's default
        terminal.input.chips = []
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.input.chips.isEmpty)
    }
}

// The bell, safety, fallback font and blink interval rows of Settings › Terminal, through the store.
extension CarrierTerminalStoreTests {
    @Test func theBellTheSafetyRowsTheFallbackFontsAndTheBlinkIntervalReachTheOpenPanesAtOnce() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(session.configuration.behavior == TerminalConfiguration().behavior)
        #expect(session.configuration.appearance.fallbackFonts == TerminalConfiguration().appearance.fallbackFonts)

        var terminal = prefs.terminal
        terminal.behavior = TerminalBehaviorSettings(bell: .both, confirmUnsafePaste: false, clipboardWrite: .deny, secureKeyboardEntry: .always)
        terminal.fallbackFonts = ["Menlo"]
        terminal.cursorBlinkInterval = 1.5
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        let applied = session.configuration
        #expect(applied.behavior.bell == .both && applied.behavior.confirmUnsafePaste == false)
        #expect(applied.behavior.clipboardWrite == .deny && applied.behavior.secureKeyboardEntry == .always)
        #expect(applied.appearance.fallbackFonts == ["Menlo"] && applied.appearance.cursorBlinkInterval == 1.5)

        // no fallback font is an empty list in the pane, not the package's default
        terminal.fallbackFonts = []
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.fallbackFonts.isEmpty)
    }
}

// The colors of Settings › Terminal, through the store.
extension CarrierTerminalStoreTests {
    @Test func aPickedColourReachesTheOpenPanesAtOnceAndFollowingTheThemeTakesItBack() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        let own = session.configuration.appearance.theme
        #expect(own.searchMatch == nil && own.searchCurrent == nil)

        let picked = RGBA(hex: 0x123456)
        var terminal = prefs.terminal
        terminal.colors.foreground = picked
        terminal.colors.palette[4] = picked
        terminal.colors.searchMatch = picked
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        let applied = session.configuration.appearance.theme
        #expect(applied.foreground == RGB(picked) && applied.palette[4] == RGB(picked) && applied.searchMatch == RGB(picked))
        #expect(applied.background == own.background && applied.palette[5] == own.palette[5] && applied.searchCurrent == nil, "only the picked colours changed")
        #expect(store.appearanceProfile.foreground == picked, "the card and the preview that read the profile follow it too")

        // the chosen theme changes, and the picked colours stay while the rest follows the new theme
        terminal.themeOverride = .dracula
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        let dracula = session.configuration.appearance.theme
        #expect(dracula.foreground == RGB(picked) && dracula.palette[4] == RGB(picked) && dracula.background != own.background)

        // each colour goes back to following the theme
        terminal.colors = TerminalColorsSettings()
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        let followed = session.configuration.appearance.theme
        #expect(followed.foreground != RGB(picked) && followed.searchMatch == nil && followed.palette[4] != RGB(picked))
    }
}

// The opacity and the rows of Settings › Terminal › Shell and new terminals (When a terminal opens), through the store.
extension CarrierTerminalStoreTests {
    @Test func theOpacityOfSettingsReachesTheOpenPanesAtOnceAndGoingBackToTranslucentWindowsTakesItBack() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        prefs.setTranslucent(true)
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true")
        let session = try #require(store.session(for: tab.activePaneId))
        #expect(session.configuration.appearance.backgroundOpacity == 0, "glass until the person sets one")

        var terminal = prefs.terminal
        terminal.opacity = 0.6
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.backgroundOpacity == 0.6, "an open pane, at once, with Translucent windows on")
        #expect(store.appearanceProfile.backgroundOpacity == 0.6)

        prefs.setTranslucent(false)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.backgroundOpacity == 0.6, "a set opacity is used as it is, whatever Translucent windows says")

        terminal.opacity = nil
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.backgroundOpacity == 1, "following again: solid with Translucent windows off")
        prefs.setTranslucent(true)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(session.configuration.appearance.backgroundOpacity == 0, "and glass with it on")
    }

    @Test func withTheShellIntegrationOffANewPaneIsClassicWithNoHooksAndOpenPanesKeepTheirs() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let first = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp").activePaneId))
        #expect(first.shell.integrationDirectory == store.integrationDirectory.path && first.configuration.style == .carrier)

        var terminal = prefs.terminal
        terminal.shell.integration = false
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(first.shell.integrationDirectory != nil && first.configuration.style == .carrier, "an open pane keeps its hooks")

        let off = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp").activePaneId))
        #expect(off.shell.integrationDirectory == nil && off.shell.arguments == nil, "the person's shell, with no hooks")
        #expect(off.configuration.style == .classic, "classic, with the Settings style on carrier")

        // the style row and every other change of the look reach it, and it stays classic
        terminal.style = .classic
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        terminal.style = .carrier
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(off.configuration.style == .classic && first.configuration.style == .carrier)

        // a command pane has no hooks either way and keeps the style the package ignores for it
        let command = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId))
        #expect(command.shell.integrationDirectory == nil && command.configuration.style == .carrier)

        terminal.shell.integration = true
        prefs.terminal = terminal
        let on = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp").activePaneId))
        #expect(on.shell.integrationDirectory == store.integrationDirectory.path && on.configuration.style == .carrier)
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(off.configuration.style == .classic, "the pane that started without hooks cannot get them back")
    }

    @Test func theVariablesOfSettingsReachNewPanesUnderTheAppsOwnAndOpenPanesKeepTheirs() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark,
            processEnvironment: ["SHELL": "/bin/sh", "CLAUDE_CONFIG_DIR": "/mine/claude"]
        )
        defer { store.teardownAll() }
        let open = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp").activePaneId))
        #expect(open.shell.environment == ["CLAUDE_CONFIG_DIR": "/mine/claude"] && open.shell.unsetEnvironment == ["CLAUDECODE", "CLAUDE_*"])

        var terminal = prefs.terminal
        terminal.shell.environment = "FOO=person\nCLAUDE_CONFIG_DIR=/theirs\nCODEX_HOME=/theirs-codex\nBAR=1\nFOO=again"
        terminal.shell.unsetEnvironment = "AWS_*\nCLAUDECODE\nNODE_ENV"
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(open.shell.environment == ["CLAUDE_CONFIG_DIR": "/mine/claude"], "an open pane keeps the environment it started with")

        let shell = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", envVars: ["BAR": "pane"]).activePaneId)).shell
        #expect(shell.environment == [
            "FOO": "again", "BAR": "pane", "CLAUDE_CONFIG_DIR": "/mine/claude", "CODEX_HOME": "/theirs-codex",
        ], "the last of a repeated name wins, the pane's and the account's win over the person's, the rest stays")
        #expect(shell.unsetEnvironment == ["CLAUDECODE", "CLAUDE_*", "AWS_*", "NODE_ENV"], "the app's own removed first, the person's added")

        // a command pane is started by the same rule
        let command = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId)).shell
        #expect(command.environment["FOO"] == "again" && command.environment["CLAUDE_CONFIG_DIR"] == "/mine/claude")
        #expect(command.unsetEnvironment == shell.unsetEnvironment && command.arguments == ["-lc", "true"])
    }

    /// The real child of a command pane, so the environment is read where a program reads it: the person's variable is there, the one they removed is not, and the app's own wins.
    @Test func aRealPaneSeesThePersonsVariablesTheirRemovedOnesGoneAndTheAppsOwnOverThem() async throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        setenv("S1716_GONE", "inherited", 1)
        defer { unsetenv("S1716_GONE") }
        var terminal = prefs.terminal
        terminal.shell.environment = "S1716_HELLO=hello world\nCODEX_HOME=/theirs"
        terminal.shell.unsetEnvironment = "S1716_GONE"
        prefs.terminal = terminal
        let check = #"[ "$S1716_HELLO" = "hello world" ] && [ -z "${S1716_GONE+x}" ] && [ "$CODEX_HOME" = /accounts/codex ] || exit 3"#
        let tab = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", envVars: ["CODEX_HOME": "/accounts/codex"], command: check, waitAfterCommand: true)
        let session = try #require(store.session(for: tab.activePaneId))
        try session.start()
        #expect(await waitUntil { store.pane(id: tab.activePaneId) == nil }, "exit 0 closes the pane; a wrong environment would hold it with status 3")
        #expect(store.held.isEmpty)
    }

    @Test func aNewTerminalStartsInTheStartFolderOnlyWhenItHasNoFolderToInherit() throws {
        let (prefs, cleanup) = makeIsolatedPreferences()
        defer { cleanup() }
        let store = makeCommandStore(prefs)
        defer { store.teardownAll() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("start-folder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func folderOfNewTerminal() throws -> String {
            let id = store.createStandaloneTerminal(workingDirectory: nil)
            return try #require(store.activeTab(for: .terminal(id))).workingDirectory
        }

        #expect(try folderOfNewTerminal() == NSHomeDirectory(), "nothing set: the home folder")
        var terminal = prefs.terminal
        terminal.shell.startFolder = folder.path
        prefs.terminal = terminal
        #expect(try folderOfNewTerminal() == folder.path)

        // a folder that is given, or inherited, wins
        let owner = TerminalOwner.terminal(UUID())
        #expect(store.openTab(for: owner, workingDirectory: "/tmp").workingDirectory == "/tmp")
        let target = try #require(store.activePane(for: owner))
        let inherited = try #require(store.splitPane(target.id, edge: .trailing))
        #expect(inherited.workingDirectory == "/tmp")
        #expect(store.activeTab(for: .terminal(store.createStandaloneTerminal(workingDirectory: "/tmp")))?.workingDirectory == "/tmp")

        // a folder that is gone since it was chosen is the home folder, not a pane that starts nowhere
        try FileManager.default.removeItem(at: folder)
        #expect(try folderOfNewTerminal() == NSHomeDirectory())
    }
}

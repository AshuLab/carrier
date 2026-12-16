import AppKit
import CarrierCore
import Foundation

/// The store's close confirmation, process inspection and teardown.
extension CarrierTerminalStore {
    func activeProcesses(for target: TerminalCloseTarget) async -> [TerminalActiveProcess] {
        await inspectProcesses(for: target).running
    }

    func pendingConfirmation(
        for target: TerminalCloseTarget,
        removalKind: SessionRemovalKind? = nil,
        bundle: Bundle? = nil,
        locale: Locale = .current
    ) async -> Question? {
        guard preferences.terminal.confirmCloseRunningProcess else { return nil }
        let inspection = await inspectProcesses(for: target)
        guard inspection.running.isEmpty == false || inspection.error != nil else { return nil }

        let targetTitle: String? = switch target {
        case .pane(let id): registry.pane(id: id)?.displayTitle(bundle: bundle, locale: locale)
        case .tab(let id): registry.tab(id: id)?.title(bundle: bundle, locale: locale)
        case .owner, .owners, .all: nil
        }

        return terminalConfirmationQuestion(
            for: target,
            running: inspection.running,
            targetTitle: targetTitle,
            removalKind: removalKind,
            inspectionError: inspection.error,
            bundle: bundle,
            locale: locale
        )
    }

    @discardableResult
    func closePane(id paneId: UUID, force: Bool = false) async -> Bool {
        if force == false {
            return await confirmAndCloseIfNeeded(
                target: .pane(paneId),
                stillExists: { registry.pane(id: paneId) != nil },
                forceClose: { forceClosePane(id: paneId) }
            )
        }
        return forceClosePane(id: paneId)
    }

    /// What closing a pane means to the person: the pane of a split, and the whole tab when it is the tab's only one.
    func closePaneOrTab(paneId: UUID) async {
        guard let target = paneTarget(paneId) else { return }
        if target.tab.panes.count > 1 {
            await closePane(id: paneId)
        } else {
            await closeTab(id: target.tab.id)
        }
    }

    @discardableResult
    func forceClosePane(id paneId: UUID) -> Bool {
        guard registry.closePane(id: paneId) != nil else { return false }
        return persistMutation {
            tearDown(paneId: paneId)
            return true
        }
    }

    @discardableResult
    func closeTab(id tabId: UUID, force: Bool = false) async -> Bool {
        if force == false {
            return await confirmAndCloseIfNeeded(
                target: .tab(tabId),
                stillExists: { registry.tab(id: tabId) != nil },
                forceClose: { forceCloseTab(id: tabId) }
            )
        }
        return forceCloseTab(id: tabId)
    }

    @discardableResult
    func forceCloseTab(id tabId: UUID) -> Bool {
        guard let tab = registry.tab(id: tabId) else { return false }
        return persistMutation {
            let paneIds = tab.orderedPaneIds
            _ = registry.closeTab(id: tabId)
            for paneId in paneIds {
                tearDown(paneId: paneId)
            }
            return true
        }
    }

    @discardableResult
    func closeOtherTabs(except keepingTabId: UUID, for owner: TerminalOwner, force: Bool = false) async -> Bool {
        selectTab(keepingTabId, for: owner)
        let otherIds = registry.tabs(for: owner).map(\.id).filter { $0 != keepingTabId }
        for otherId in otherIds {
            guard await closeTab(id: otherId, force: force) else { return false }
        }
        return true
    }

    @discardableResult
    func closeAll(for owner: TerminalOwner, force: Bool = false) async -> Bool {
        guard registry.allPaneIds(for: owner).isEmpty == false else { return true }
        if force == false {
            return await confirmAndCloseIfNeeded(
                target: .owner(owner),
                stillExists: { registry.allPaneIds(for: owner).isEmpty == false },
                forceClose: { forceCloseAll(for: owner) }
            )
        }
        return forceCloseAll(for: owner)
    }

    @discardableResult
    func forceCloseAll(for owner: TerminalOwner) -> Bool {
        let paneIds = registry.allPaneIds(for: owner)
        guard paneIds.isEmpty == false else { return true }
        return persistMutation {
            _ = registry.closeAll(for: owner)
            for paneId in paneIds {
                tearDown(paneId: paneId)
            }
            return true
        }
    }

    private func confirmAndCloseIfNeeded(
        target: TerminalCloseTarget,
        stillExists: () -> Bool,
        forceClose: () -> Bool
    ) async -> Bool {
        guard stillExists() else { return false }
        guard pendingCloseTargets.insert(target).inserted else { return false }
        defer { pendingCloseTargets.remove(target) }
        if let question = await pendingConfirmation(for: target) {
            guard isTornDown == false, stillExists() else { return false }
            guard onCloseConfirmationNeeded?(target, question) == true else {
                return false
            }
        }
        guard isTornDown == false, stillExists() else { return false }
        return forceClose()
    }

    /// What would be stopped by closing `target`: a pane asks when a program runs in it, which is its session's foreground job, or the command a command pane is
    /// (the sampler by tty names what runs; a pane the sampler could not name is named by the session or by its command). A pane whose shell ended asks nothing.
    private func inspectProcesses(for target: TerminalCloseTarget) async -> (running: [TerminalActiveProcess], error: String?) {
        let inputs = targetPaneIds(for: target).compactMap { paneId -> TerminalPaneInspectionInput? in
            guard let session = sessions[paneId], session.exitStatus == nil else { return nil }
            return TerminalPaneInspectionInput(paneId: paneId, session: session)
        }
        guard inputs.isEmpty == false else { return ([], nil) }

        let result = await processInspector.inspectActiveCommands(in: inputs)
        var running: [TerminalActiveProcess] = []
        for input in inputs {
            var commands = result.commandsByPane[input.paneId] ?? []
            if commands.isEmpty, result.inspectionError == nil {
                if input.session.hasForegroundJob {
                    commands = [input.session.foregroundProcess ?? registry.pane(id: input.paneId)?.displayTitle() ?? Copy.terminalDefaultTitle()]
                } else if let command = registry.pane(id: input.paneId)?.command {
                    commands = [command]
                }
            }
            guard commands.isEmpty == false else { continue }
            let title = registry.pane(id: input.paneId)?.displayTitle() ?? Copy.terminalDefaultTitle()
            running.append(TerminalActiveProcess(paneId: input.paneId, paneTitle: title, commands: commands))
        }
        return (running, result.inspectionError)
    }

    /// Persists current workspace layout if initialized with data, then hangs up every live shell on quit.
    func teardownAll() {
        isTornDown = true
        persistTask?.cancel()
        persistTask = nil
        if hasLoadedOrMutatedPersistence {
            saveWorkspaceNow()
        }
        removeAppearanceObservers()
        removeKeyMonitor()

        let livePaneIds = Array(sessions.keys)
        for paneId in livePaneIds {
            tearDown(paneId: paneId)
        }
        cleanupEphemeralIntegrationDirectory()
    }

    nonisolated func cleanupEphemeralIntegrationDirectory() {
        if let ephemeralIntegrationRoot {
            try? FileManager.default.removeItem(at: ephemeralIntegrationRoot)
        }
    }

    func saveWorkspaceNow() {
        persistTask?.cancel()
        persistTask = nil
        guard persistenceWriteBlocked == false else { return }
        _ = fileStore.save(registry.exportPersistedWorkspace())
        saveSidebarNow()
    }
}

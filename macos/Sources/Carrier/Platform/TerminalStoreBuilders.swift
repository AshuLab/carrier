import AppKit
import CarrierCore
import CarrierTerminal
import Foundation
import Observation

/// The store's mirror of its sessions, their teardown, its observers and its persistence.
extension CarrierTerminalStore {
    /// Mirrors a session into the registry and the status model whenever what the store reads of it changes, until the pane's session is gone.
    func observe(_ session: TerminalSession, paneId: UUID) {
        withObservationTracking {
            _ = PaneObservation(session)
        } onChange: { [weak self, weak session] in
            Task { @MainActor [weak self, weak session] in
                guard let self, let session, self.isTornDown == false, self.sessions[paneId] === session else { return }
                self.apply(PaneObservation(session), session: session, paneId: paneId)
                self.observe(session, paneId: paneId)
            }
        }
    }

    func apply(_ now: PaneObservation, session: TerminalSession, paneId: UUID) {
        let before = observed[paneId]
        observed[paneId] = now
        guard registry.pane(id: paneId) != nil else { return }
        if now.title != before?.title {
            registry.updatePaneTitle(now.title, forPane: paneId)
        }
        if let directory = now.workingDirectory, directory != before?.workingDirectory {
            persistMutation(immediate: false) { registry.updatePaneWorkingDirectory(directory, forPane: paneId) }
        }
        if let finished = now.lastFinished, finished != before?.lastFinished {
            commandFinished(paneId: paneId, block: finished)
        }
        if let bell = now.bellAt, bell != before?.bellAt {
            status.bell(pane: paneId, at: bell)
        }
        if let notice = now.notice, notice != before?.notice {
            status.notice(pane: paneId, notice)
            if let pane = registry.pane(id: paneId), let owner = registry.location(ofPaneId: paneId)?.owner {
                onNotice?(TerminalNoticeInput(owner: owner, pane: paneId, name: pane.displayTitle(), notice: notice))
            }
        }
        if let status = now.exitStatus, before?.exitStatus == nil {
            sessionEnded(paneId: paneId, status: status)
        }
    }

    /// What the session said of a command that ended in a pane, told to `status` for a standalone terminal's pane that runs a shell with the hooks.
    /// A pane with a command of its own has no hooks and the session says nothing about it.
    func commandFinished(paneId: UUID, block: PaneObservation.Finished) {
        guard let pane = registry.pane(id: paneId), pane.command == nil,
              case .terminal? = registry.location(ofPaneId: paneId)?.owner
        else { return }
        let command = block.command.trimmingCharacters(in: .whitespacesAndNewlines)
        status.commandFinished(
            pane: paneId, exitCode: block.exitCode.map(Int.init), durationNanos: UInt64(max(block.duration, 0) * 1_000_000_000),
            command: command.isEmpty ? nil : command)
    }

    /// A shell that ends closes its pane. A pane that runs a command closes on a clean exit; on a failure it stays as it ended until Return when it was
    /// opened to wait (a template's), and closes when the command holds itself (Continue in Terminal's own script waits for Return).
    func sessionEnded(paneId: UUID, status: Int32) {
        guard let pane = registry.pane(id: paneId) else { return }
        guard pane.command != nil, status != 0, pane.waitAfterCommand else {
            forceClosePane(id: paneId)
            return
        }
        held[paneId] = status
        focus(paneId: paneId)
    }

    func tearDown(paneId: UUID) {
        status.forget(pane: paneId)
        held.removeValue(forKey: paneId)
        fontSizeOverrides.removeValue(forKey: paneId)
        observed.removeValue(forKey: paneId)
        // dropping the session hangs its shell up
        if let session = sessions.removeValue(forKey: paneId) { session.hangUp() }
    }

    func installAppearanceObservers() {
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncAppearance()
            }
        }
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncAppearance()
            }
        }
        appearanceObserver = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.syncAppearance()
                }
            }
        }
    }

    func removeAppearanceObservers() {
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
            self.defaultsObserver = nil
        }
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
            self.accessibilityObserver = nil
        }
        appearanceObserver?.invalidate()
        appearanceObserver = nil
    }

    @discardableResult
    func persistMutation<T>(immediate: Bool = true, _ body: () -> T) -> T {
        let result = body()
        hasLoadedOrMutatedPersistence = true
        if immediate {
            saveWorkspaceNow()
        } else {
            schedulePersist()
        }
        return result
    }

    private func schedulePersist() {
        guard fileStore.fileURL != nil, persistenceWriteBlocked == false else { return }
        persistTask?.cancel()
        let debounce = persistDebounceNanoseconds
        persistTask = Task { @MainActor [weak self] in
            if debounce > 0 {
                try? await Task.sleep(nanoseconds: debounce)
            }
            guard Task.isCancelled == false else { return }
            self?.saveWorkspaceNow()
        }
    }

    func targetPaneIds(for target: TerminalCloseTarget) -> [UUID] {
        switch target {
        case .pane(let id):
            registry.pane(id: id) != nil ? [id] : []
        case .tab(let id):
            registry.tab(id: id)?.orderedPaneIds ?? []
        case .owner(let owner):
            registry.allPaneIds(for: owner)
        case .owners(let owners):
            owners.flatMap { registry.allPaneIds(for: $0) }
        case .all:
            registry.allPaneIds
        }
    }
}

/// What the store reads of a session: when any of it changes the store looks at what is new.
struct PaneObservation: Equatable {
    struct Finished: Equatable {
        let id: Int
        let command: String
        let exitCode: Int32?
        let duration: TimeInterval
    }

    let title: String
    let workingDirectory: String?
    let exitStatus: Int32?
    let lastFinished: Finished?
    let bellAt: Date?
    let notice: TerminalNotice?

    @MainActor
    init(_ session: TerminalSession) {
        title = session.title
        workingDirectory = session.workingDirectory
        exitStatus = session.exitStatus
        lastFinished = session.blocks.last { $0.finishedAt != nil }.map {
            Finished(id: $0.id, command: $0.command, exitCode: $0.exitCode, duration: $0.duration ?? 0)
        }
        bellAt = session.signals.bellAt
        notice = session.signals.notification.map { TerminalNotice(title: $0.title, body: $0.body, at: $0.at) }
    }
}

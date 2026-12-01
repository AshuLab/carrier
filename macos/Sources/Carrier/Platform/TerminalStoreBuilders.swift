import AppKit
import CarrierCore
import Combine
import Foundation
import GhosttyTerminal

/// The store's builders of a pane's Ghostty state, its teardown, its observers and its persistence.
extension CarrierTerminalStore {
    private func resolvedEnvVars(for pane: TerminalPane) -> [String: String] {
        guard preferences.terminal.pinPromptToBottom, pane.command == nil else {
            return pane.envVars
        }
        do {
            try TerminalZshBottomPromptShim.prepareDirectory(zshShimDirectory)
        } catch {
            NSLog(
                "Carrier: failed to prepare Zsh bottom-prompt shim at %@: %@",
                zshShimDirectory.path,
                String(describing: error)
            )
            return pane.envVars
        }
        return TerminalZshBottomPromptShim.mergedEnvironment(
            baseEnvVars: pane.envVars,
            processEnvironment: processEnvironment,
            shimDirectory: zshShimDirectory,
            pinPromptToBottom: true,
            command: pane.command
        )
    }

    func buildState(for pane: TerminalPane) -> TerminalViewState {
        let paneId = pane.id
        let state = TerminalViewState(controller: controller)
        state.configuration = TerminalSurfaceOptions(
            backend: .exec,
            workingDirectory: pane.workingDirectory,
            envVars: resolvedEnvVars(for: pane),
            command: pane.command,
            waitAfterCommand: pane.waitAfterCommand
        )
        state.makePlatformView = { [weak self] in
            if let existing = self?.platformViews[paneId] { return existing }
            let view = TerminalView()
            self?.platformViews[paneId] = view
            return view
        }
        state.onOpenURL = { url, _ in
            guard isAllowedTerminalURL(url), let parsed = URL(string: url) else { return false }
            return NSWorkspace.shared.open(parsed)
        }
        state.onClose = { [weak self] processAlive in
            Task { @MainActor [weak self] in
                guard let self, self.isTornDown == false, self.registry.pane(id: paneId) != nil else { return }
                guard processAlive, self.preferences.terminal.confirmCloseRunningProcess else {
                    _ = self.forceClosePane(id: paneId)
                    return
                }
                let target = TerminalCloseTarget.pane(paneId)
                guard self.pendingCloseTargets.insert(target).inserted else { return }
                defer { self.pendingCloseTargets.remove(target) }
                let question = await self.pendingConfirmation(for: target) ?? terminalConfirmationQuestion(
                    for: target,
                    running: [],
                    targetTitle: self.registry.pane(id: paneId)?.displayTitle()
                )
                guard self.isTornDown == false, self.registry.pane(id: paneId) != nil else { return }
                let approved = self.onCloseConfirmationNeeded?(target, question) ?? false
                if approved {
                    _ = self.forceClosePane(id: paneId)
                }
            }
        }

        var bag: Set<AnyCancellable> = []
        state.$title
            .dropFirst()
            .sink { [weak self] title in
                self?.registry.updatePaneTitle(title, forPane: paneId)
            }
            .store(in: &bag)

        state.$workingDirectory
            .compactMap { $0 }
            .removeDuplicates()
            .sink { [weak self] cwd in
                self?.persistMutation(immediate: false) {
                    self?.registry.updatePaneWorkingDirectory(cwd, forPane: paneId)
                }
            }
            .store(in: &bag)

        // a command that ends is told to the row (its exit code and time), and it may have committed, switched branch or edited files: the folder's git state is read again
        // (Ghostty sets the exit code before the duration, so this reads both at the second)
        state.$lastCommandDurationNanos
            .dropFirst()
            .compactMap { $0 }
            .sink { [weak self, weak state] duration in
                guard let self, let state, let folder = self.registry.pane(id: paneId)?.workingDirectory else { return }
                self.commandFinished(paneId: paneId, exitCode: state.lastCommandExitCode, durationNanos: duration, title: state.title)
                Task { await self.git.refresh(folder, force: true) }
            }
            .store(in: &bag)

        // a program that is not a Claude Code has one signal, a bell or a desktop notification, and it counts while its pane is not focused
        let asksForAttention: (Date) -> Void = { [weak self, weak state] _ in
            guard let self, let state, self.isTornDown == false, state.isFocused == false, self.registry.pane(id: paneId) != nil else { return }
            self.status.setAttention(true, pane: paneId)
        }
        state.$lastBellAt.dropFirst().compactMap { $0 }.sink(receiveValue: asksForAttention).store(in: &bag)
        state.$lastDesktopNotificationAt.dropFirst().compactMap { $0 }.sink(receiveValue: asksForAttention).store(in: &bag)

        state.$isFocused
            .removeDuplicates()
            .filter { $0 }
            .sink { [weak self] _ in
                guard let self, self.isTornDown == false else { return }
                self.status.setAttention(false, pane: paneId)
                if let location = self.registry.location(ofPaneId: paneId),
                   self.registry.tab(id: location.tabId)?.activePaneId != paneId {
                    self.persistMutation(immediate: false) {
                        self.registry.selectPane(id: paneId)
                    }
                }
            }
            .store(in: &bag)

        cancellables[paneId] = bag
        return state
    }

    /// What Ghostty said of a command that ended in a pane, told to `status` for a standalone terminal's pane that runs a shell. A pane with a command of its
    /// own has no shell integration and Ghostty says nothing about it, so one that would is ignored all the same. `title` is what the shell had set, the command
    /// itself, unless it is already the folder again.
    func commandFinished(paneId: UUID, exitCode: Int?, durationNanos: UInt64, title: String) {
        guard let pane = registry.pane(id: paneId), pane.command == nil,
              case .terminal(let terminal)? = registry.location(ofPaneId: paneId)?.owner
        else { return }
        let command = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let isFolder = command == abbreviatedTerminalPath(pane.workingDirectory) || command == pane.workingDirectory
        status.commandFinished(
            pane: paneId, terminal: terminal, exitCode: exitCode, durationNanos: durationNanos, command: command.isEmpty || isFolder ? nil : command)
    }

    func tearDown(paneId: UUID) {
        status.forget(pane: paneId)
        agents.sawClaude(pid: nil, pane: paneId)
        cancellables.removeValue(forKey: paneId)
        visibleMountsByPane.removeValue(forKey: paneId)
        if let state = viewStates.removeValue(forKey: paneId) {
            state.onClose = nil
            state.onOpenURL = nil
            state.makePlatformView = nil
            state.isSurfaceVisible = false
        }
        if let view = platformViews.removeValue(forKey: paneId) {
            view.controller = nil
        }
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

/// Takes the variables of another Claude session out of the app's own environment, which every shell the app spawns starts from (Ghostty can add to a shell's
/// environment and not remove from it). Nothing changes when the app was not started from a Claude session.
func scrubClaudeSessionVariables(environment: [String: String] = ProcessInfo.processInfo.environment) {
    for name in ClaudeSessionEnvironment.variables(in: environment) { unsetenv(name) }
}

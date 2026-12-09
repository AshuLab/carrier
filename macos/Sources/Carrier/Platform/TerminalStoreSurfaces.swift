import AppKit
import CarrierCore
import CarrierTerminal
import Foundation

/// The store's per-pane sessions, search, input and appearance sync.
extension CarrierTerminalStore {
    /// The session of a pane, made the first time it is asked for and kept under the pane's id until the pane closes.
    /// It starts its shell when its `TerminalPane` is first shown (`start()` does nothing a second time).
    func session(for paneId: UUID) -> TerminalSession? {
        guard isTornDown == false, let pane = registry.pane(id: paneId) else { return nil }
        if let existing = sessions[paneId] { return existing }
        let session: TerminalSession
        do {
            session = try TerminalSession(configuration: sessionConfiguration(for: pane))
        } catch {
            NSLog("Carrier: the terminal of a pane could not be made: %@", String(describing: error))
            return nil
        }
        sessions[paneId] = session
        observed[paneId] = PaneObservation(session)
        observe(session, paneId: paneId)
        return session
    }

    /// What a pane runs: the person's shell (the one Settings names, else the login shell) with the hooks, or the pane's command through it as a classic terminal.
    /// The Claude variables of another session are taken out of this shell's environment only, and the folders of the account a pane resumes stay.
    /// Settings › Terminal › Shell and new terminals (When a terminal opens) adds the person's variables under the app's own and their removed ones to the app's, and with Shell integration off
    /// the person's shell gets no hooks and is classic.
    func sessionConfiguration(for pane: CarrierCore.TerminalPane) -> TerminalConfiguration {
        let settings = preferences.terminal
        var shell = TerminalConfiguration.Shell()
        // the program Settings names is for the person's own shells; a command runs through the login shell, which any `-lc` suits
        shell.path = pane.command == nil
            ? settings.shellProgram(environment: processEnvironment)
            : TerminalSettings().shellProgram(environment: processEnvironment)
        shell.workingDirectory = pane.workingDirectory
        shell.unsetEnvironment = TerminalShellEnvironment.unset(
            app: ["CLAUDECODE", "CLAUDE_*"], person: TerminalShellEnvironment.removed(in: settings.shell.unsetEnvironment)
        )
        var own = pane.envVars
        for name in ["CLAUDE_CONFIG_DIR", "CODEX_HOME"] where own[name] == nil {
            own[name] = processEnvironment[name]
        }
        shell.environment = TerminalShellEnvironment.merged(person: TerminalShellEnvironment.variables(in: settings.shell.environment), app: own)
        if let command = pane.command {
            shell.arguments = ["-lc", command]
        } else if settings.shell.integration {
            shell.integrationDirectory = integrationDirectory.path
        }
        return paneLook(for: pane.id, shell: shell)
    }

    /// The look every pane is given with the pane's own shell and, when it has one, its own text size (⌘+, ⌘- and ⌘0).
    func paneLook(for paneId: UUID, shell: TerminalConfiguration.Shell) -> TerminalConfiguration {
        var result = Self.configuration(configuration, shell: shell)
        if let size = fontSizeOverrides[paneId] { result.appearance.fontSize = CGFloat(size) }
        return result
    }

    /// ⌘+, ⌘- and ⌘0: the pane's text one point bigger or smaller or back at the preference's size; the blocks, the command line and the cursor follow.
    /// The size is the pane's alone and in memory: the preference, the other panes and the next ones are not touched.
    @discardableResult
    func zoomText(_ zoom: TerminalTextZoom, paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        let preference = Double(configuration.appearance.fontSize)
        fontSizeOverrides[paneId] = zoom.size(from: fontSizeOverrides[paneId] ?? preference, preference: preference)
        session.configuration = paneLook(for: paneId, shell: session.shell)
        return true
    }

    /// The look every pane is given, with the shell of this one. The person's own shell with no hooks (Shell integration was off when it started)
    /// has no blocks and no command line, so it is classic whatever the style says; a pane that runs a command keeps the style, which the package ignores for it.
    static func configuration(_ look: TerminalConfiguration, shell: TerminalConfiguration.Shell) -> TerminalConfiguration {
        var configuration = look
        configuration.shell = shell
        if shell.arguments == nil, shell.integrationDirectory == nil { configuration.style = .classic }
        return configuration
    }

    /// Where a terminal with no folder to inherit starts: the one Settings names while it is still a folder, else the home folder.
    var startFolder: String { preferences.terminal.startFolder() }

    func focus(paneId: UUID) {
        guard let session = sessions[paneId] else { return }
        // the view may not be in its window yet when a pane is made and focused in one turn
        Task { @MainActor in session.focus() }
    }

    /// The pane that has the keys in the key window, if any.
    func focusedPaneId() -> UUID? {
        sessions.first { $0.value.hasFocus }?.key
    }

    @discardableResult
    func startSearch(paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.isFindOpen = true
        return true
    }

    @discardableResult
    func search(_ needle: String, paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.search(needle)
        return true
    }

    @discardableResult
    func navigateSearch(next: Bool, paneId: UUID) -> Bool {
        guard let session = sessions[paneId], session.searchState != nil else { return false }
        if next { session.selectNextMatch() } else { session.selectPreviousMatch() }
        return true
    }

    @discardableResult
    func endSearch(paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.isFindOpen = false
        return true
    }

    /// ⌘K: the screen and the history gone, the prompt on top, whatever the other settings say.
    @discardableResult
    func clearScrollback(paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.clearScreen()
        return true
    }

    private struct MainThreadEventBox: @unchecked Sendable {
        let event: NSEvent?
    }

    func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let boxed = MainThreadEventBox(event: event)
            return MainActor.assumeIsolated {
                guard let self else { return boxed }
                return MainThreadEventBox(event: self.handleKeyDownEvent(boxed.event!))
            }.event
        }
    }

    func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    /// The keys of the focused pane that the menu would otherwise take: Return closes a held pane, ⌘W closes the pane (or its tab, when it is the only one) and not the window, ⌘K clears, ⌘F opens find, ⌘G / ⇧⌘G step through the matches
    /// and ⌘= is Bigger Text (the menu has ⌘+, which is ⇧⌘= on most keyboards).
    /// Returns nil when the event is used, else the event.
    func handleKeyDownEvent(_ event: NSEvent) -> NSEvent? {
        guard isTornDown == false,
              event.type == .keyDown,
              let paneId = focusedPaneResolverForTests?() ?? focusedPaneId(),
              let session = sessions[paneId]
        else {
            return event
        }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        switch (modifiers, key) {
        case ([], "\r"), ([], "\u{3}"):
            guard held[paneId] != nil else { return event }
            forceClosePane(id: paneId)
        case (.command, "w"):
            Task { @MainActor in await closePaneOrTab(paneId: paneId) }
        case (.command, "k"):
            session.clearScreen()
        case (.command, "f"):
            session.isFindOpen = true
        case (.command, "="):
            zoomText(.bigger, paneId: paneId)
        case (.command, "g"), ([.command, .shift], "g"):
            guard session.searchState != nil else { return event }
            if modifiers == .command { session.selectNextMatch() } else { session.selectPreviousMatch() }
        default:
            return event
        }
        return nil
    }

    func selectedText(paneId: UUID) -> String? {
        sessions[paneId]?.engine.selectedText
    }

    @discardableResult
    func paste(_ text: String, paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.paste(text)
        return true
    }

    @discardableResult
    func sendInterrupt(paneId: UUID) -> Bool {
        guard let session = sessions[paneId] else { return false }
        session.interrupt()
        return true
    }

    // MARK: - Appearance & Settings Sync

    func syncAppearance(preferences customPreferences: AppPreferences? = nil, scheme: ThemeScheme? = nil) {
        let prefs = customPreferences ?? preferences
        let look = Self.appearanceLook(preferences: prefs, scheme: scheme)
        // most changes to the defaults are not the terminal's: they stop here, before the configuration is built
        guard look.profile != lastAppliedAppearance else { return }
        lastAppliedAppearance = look.profile
        appearanceProfile = look.profile
        configuration = TerminalAppearanceMapper.configuration(for: look.profile)
        // each session keeps its own shell; everything else applies to the panes that are open now
        for (paneId, session) in sessions { session.configuration = paneLook(for: paneId, shell: session.shell) }
    }

    /// The scheme, the profile and whether the terminal is translucent: what decides whether anything changed.
    private static func appearanceLook(
        preferences: AppPreferences,
        scheme: ThemeScheme?
    ) -> (scheme: ThemeScheme, profile: TerminalAppearanceProfile, translucent: Bool) {
        let resolvedScheme = scheme ?? TerminalAppearanceMapper.resolveScheme(preferences.colorScheme)
        let translucent = TerminalAppearanceMapper.resolveTranslucent(preferences)
        let profile = TerminalAppearanceMapper.makeProfile(
            theme: preferences.theme,
            scheme: resolvedScheme,
            preferences: preferences,
            translucent: translucent
        )
        return (resolvedScheme, profile, translucent)
    }

    static func makeAppearanceState(
        preferences: AppPreferences,
        scheme: ThemeScheme?
    ) -> (scheme: ThemeScheme, profile: TerminalAppearanceProfile, configuration: TerminalConfiguration) {
        let look = appearanceLook(preferences: preferences, scheme: scheme)
        return (look.scheme, look.profile, TerminalAppearanceMapper.configuration(for: look.profile))
    }
}

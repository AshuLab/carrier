import AppKit
import CarrierCore

/// The groups of the status menu under the epics: Sessions, then Terminals and Dictation. Each is a section header and its rows, put before the
/// Sleep row (the anchor) and rebuilt each time the menu opens, so a closed menu costs nothing and what it says is never stale. They are fed
/// what the app already keeps alive (the session list `watchSessions` polls, the terminals' store, the dictation history), never fetched.
@MainActor final class StatusMenuGroups: NSObject, NSMenuItemValidation {
    static let shared = StatusMenuGroups()

    /// Marks the Sleep row: the groups go before it.
    static let anchorTag = 0x5354
    /// Marks the items the groups own, so a rebuild removes exactly them.
    private static let tag = 0x5347

    private var sessions: [SessionRow] = []
    private var hosts: [HostLabel] = []
    /// The language of the rows' words: the app's, and a test's own.
    var bundle: Bundle?
    var locale = Locale.current
    /// What the groups are fed from, the app's own state; a test puts its own.
    var terminals: () -> [StandaloneTerminalSummary] = { CarrierTerminalStore.shared.displayedTerminals() }
    var seen: () -> SessionSeen = { SessionSeen.stored() }
    var entries: () -> [DictationEntry] = { DictationController.shared.records.entries }
    var preferences: () -> AppPreferences = { AppPreferences() }
    /// Whether a host has scratch sessions, which the menu's New scratch session needs.
    var offersScratch: () -> Bool = { AppDelegate.offersScratch() }

    /// The latest list of the sessions of every host, from the app's own polls, and how each host stands.
    func react(toSessions rows: [SessionRow], hosts: [HostLabel] = []) {
        sessions = rows
        self.hosts = hosts
    }

    func rebuild(_ menu: NSMenu) {
        for item in menu.items where item.tag == Self.tag { menu.removeItem(item) }
        guard let anchor = menu.items.firstIndex(where: { $0.tag == Self.anchorTag }) else { return }
        let items = sessionItems() + terminalItems() + dictationItems()
        for (offset, item) in items.enumerated() {
            item.tag = Self.tag
            menu.insertItem(item, at: anchor + offset)
        }
    }

    // MARK: sessions

    private func sessionItems() -> [NSMenuItem] {
        // what the window would call unread, worked out here from what the person has seen, without writing it back
        var rows = sessions
        var seen = self.seen()
        _ = seen.apply(to: &rows, viewing: nil)
        // a snoozed session is not listed here either, as it is not in the sidebar
        let snoozed = activeSnoozes(SidebarStore().snoozed, rows: rows, now: Date())
        for index in rows.indices { rows[index].snoozedUntil = snoozed[rows[index].key] }
        // what a host that does not answer last said is no news, and a muted host says nothing: its rows are listed below but not counted
        let waiting = sessionsNeedingYou(rows, hosts: hosts, mutedStored: preferences().mutedHostIds).count
        let (shown, more) = menuSessions(rows)
        var items = [NSMenuItem.sectionHeader(title: Copy.statusSessionsHeader(waiting: waiting, bundle: bundle, locale: locale))]
        items += shown.map(sessionItem)
        if shown.isEmpty { items.append(disabled(Copy.statusNoSessions(bundle: bundle, locale: locale))) }
        if more.isEmpty == false {
            let moreSessions = Copy.statusMoreSessions(bundle: bundle, locale: locale)
            let parent = NSMenuItem(title: moreSessions, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: moreSessions)
            for row in more { submenu.addItem(sessionItem(row)) }
            parent.submenu = submenu
            items.append(parent)
        }
        items.append(plain(Copy.statusNewSession(bundle: bundle, locale: locale), symbol: "plus", action: #selector(newSession)))
        if offersScratch() { items.append(plain(Copy.statusNewScratch(bundle: bundle, locale: locale), symbol: AppIcon.pencil.systemSymbolName, action: #selector(newScratch))) }
        items.append(.separator())
        return items
    }

    private func sessionItem(_ row: SessionRow) -> NSMenuItem {
        let (symbol, color): (String, NSColor?) = switch row.status {
        case .needsYou: ("circle.fill", .systemOrange)
        case .working: ("circle.fill", .systemPurple)
        case .unread: ("circle.fill", .systemGreen)
        case .idle, .asleep: ("circle", nil)
        }
        // a session of another host says it, once there is more than one
        let host = hosts.count > 1 && row.host != ServerChoice.thisMacID ? hosts.first { $0.id == row.host }?.name : nil
        let item = rowItem(row.title, secondary: [row.workspace, host].compactMap { $0 }.joined(separator: " · "), symbol: symbol, color: color, action: #selector(openSession(_:)))
        item.representedObject = row.key.stored
        return item
    }

    @objc private func openSession(_ item: NSMenuItem) {
        if let key = (item.representedObject as? String).flatMap({ SessionKey(stored: $0) }) { WindowController.shared.open(session: key) }
    }

    @objc private func newSession() { WindowController.shared.show(.newSession) }

    @objc private func newScratch() { WindowController.shared.perform(.newScratch) }

    // MARK: terminals

    private func terminalItems() -> [NSMenuItem] {
        // the store is alive while the app is, window or not; it is only started here if nothing has touched it yet
        let terminals = self.terminals()
        var items = [NSMenuItem.sectionHeader(title: Copy.statusTerminalsHeader(count: terminals.count, bundle: bundle, locale: locale))]
        items += terminals.prefix(5).map(terminalItem)
        if terminals.count > 5 {
            let moreTerminals = Copy.statusMoreTerminals(bundle: bundle, locale: locale)
            let parent = NSMenuItem(title: moreTerminals, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: moreTerminals)
            for terminal in terminals.dropFirst(5).prefix(12) { submenu.addItem(terminalItem(terminal)) }
            parent.submenu = submenu
            items.append(parent)
        }
        if terminals.isEmpty { items.append(disabled(Copy.statusNoTerminals(bundle: bundle, locale: locale))) }
        items.append(plain(Copy.statusNewTerminal(bundle: bundle, locale: locale), symbol: "plus", action: #selector(newTerminal)))
        items.append(.separator())
        return items
    }

    private func terminalItem(_ terminal: StandaloneTerminalSummary) -> NSMenuItem {
        let item = rowItem(terminal.title(), secondary: abbreviatedTerminalPath(terminal.workingDirectory), symbol: "terminal", action: #selector(openTerminal(_:)))
        item.representedObject = terminal.id
        return item
    }

    @objc private func openTerminal(_ item: NSMenuItem) {
        if let id = item.representedObject as? UUID { WindowController.shared.show(.terminal(id: id)) }
    }

    @objc private func newTerminal() { WindowController.shared.openNewTerminal() }

    // MARK: dictation

    private func dictationItems() -> [NSMenuItem] {
        let preferences = self.preferences()
        let now = Date()
        var items = [NSMenuItem.sectionHeader(title: Copy.statusDictationHeader(bundle: bundle, locale: locale))]
        let dictate = rowItem(Copy.statusDictateNow(bundle: bundle, locale: locale), secondary: preferences.dictationShortcut.text, symbol: "mic", action: #selector(dictateNow))
        items.append(dictate)

        // what the person said and kept: only what ended in a paste or a copy, the newest first; with the text not kept there is none to offer
        let kept = entries().filter { $0.outcome == .pasted || $0.outcome == .copied }.prefix(5)
        let lastAge: String? = kept.first.map { spokenAge($0.started, now: now, locale: locale) }
        let notKept: String? = preferences.dictationKeepText ? nil : Copy.statusTextNotKept(bundle: bundle, locale: locale)
        let last = rowItem(
            Copy.statusCopyLastTranscript(bundle: bundle, locale: locale), secondary: lastAge ?? notKept,
            symbol: "doc.on.doc", action: #selector(copyTranscript(_:)))
        last.representedObject = kept.first?.shown
        items.append(last)

        let lastTranscripts = Copy.statusLastTranscripts(bundle: bundle, locale: locale)
        let parent = NSMenuItem(title: lastTranscripts, action: nil, keyEquivalent: "")
        showIcon("clock.arrow.circlepath", on: parent)
        let submenu = NSMenu(title: lastTranscripts)
        for entry in kept {
            let item = rowItem(entry.shown, secondary: spokenAge(entry.started, now: now, locale: locale), symbol: "text.quote", action: #selector(copyTranscript(_:)))
            item.representedObject = entry.shown
            submenu.addItem(item)
        }
        if kept.isEmpty == false { submenu.addItem(.separator()) }
        submenu.addItem(plain(Copy.statusOpenHistory(bundle: bundle, locale: locale), symbol: "list.bullet", action: #selector(openHistory)))
        parent.submenu = submenu
        items.append(parent)
        items.append(.separator())
        return items
    }

    @objc private func dictateNow() { GlobalDictationController.shared.dictateFromMenu() }

    @objc private func copyTranscript(_ item: NSMenuItem) {
        guard let text = item.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        AccessibilityNotification.Announcement(Copy.statusCopied(bundle: bundle, locale: locale)).post()
    }

    @objc private func openHistory() {
        WindowController.shared.showSettings(place: SettingsPlace(.dictation, path: [DictationScreen.history.rawValue]))
    }

    /// A menu enables its items by asking their target, so what cannot be done now is said here and not set on the item.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(dictateNow):
            let preferences = self.preferences()
            return globalDictationIsOn(dictation: preferences.dictationEnabled, global: preferences.dictationGlobal)
        case #selector(copyTranscript(_:)): return item.representedObject is String
        default: return true
        }
    }

    // MARK: pieces

    /// A row: the title, and at its right (quieter) what goes with it.
    private func rowItem(_ title: String, secondary: String?, symbol: String, color: NSColor? = nil, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        let text = NSMutableAttributedString(string: Self.clipped(title, to: 40), attributes: [.font: NSFont.menuFont(ofSize: 0), .foregroundColor: NSColor.labelColor])
        if let secondary, secondary.isEmpty == false {
            text.append(NSAttributedString(string: "   " + secondary, attributes: [.font: NSFont.menuFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]))
        }
        item.attributedTitle = text
        showIcon(symbol, on: item, color: color)
        return item
    }

    private func plain(_ title: String, symbol: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        showIcon(symbol, on: item)
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    /// A title cut to `count` characters, ending in an ellipsis; the menu would cut it its own way and lose the words after it.
    private static func clipped(_ text: String, to count: Int) -> String {
        let one = text.replacingOccurrences(of: "\n", with: " ")
        return one.count > count ? String(one.prefix(count - 1)) + "…" : one
    }
}

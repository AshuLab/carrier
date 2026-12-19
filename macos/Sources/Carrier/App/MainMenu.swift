import AppKit
import CarrierCore

// The menu bar of the app: what a Mac app has (its own menu, File, Edit, View, Window, Help), so the keys every text field expects work
// (the Edit menu is what makes ⌘C and ⌘V reach a field) and the window is driven from the top of the screen as well as from its sidebar.
// The menu bar item at the right of the screen (the status item) is another thing and stays as it was.
extension AppDelegate {
    /// Puts the main menu in place, built from the shortcut table; it is built again when a combination changes.
    func installMainMenu() {
        let table = ShortcutTable()
        shortcutsInMenu = table.combos
        let main = makeMainMenu(shortcuts: table)
        NSApp.mainMenu = main
        setSystemMenus(of: main)
    }

    /// Hands macOS the three menus it asks the app for by role (the Services, Window and Help menus): each is found by its identifier, so a
    /// title that is changed or translated does not lose it.
    func setSystemMenus(of main: NSMenu) {
        func menu(_ role: NSUserInterfaceItemIdentifier) -> NSMenu? {
            (main.items + (main.items.first?.submenu?.items ?? [])).first { $0.identifier == role }?.submenu
        }
        NSApp.servicesMenu = menu(.servicesMenu)
        NSApp.windowsMenu = menu(.windowMenu)
        NSApp.helpMenu = menu(.helpMenu)
    }

    /// Builds it again when a combination of the table is not the one the menu carries.
    func rebuildMainMenuIfShortcutsChanged() {
        if ShortcutTable().combos != shortcutsInMenu { installMainMenu() }
    }

    func makeMainMenu(
        shortcuts: ShortcutTable,
        controls: MenuControls = .shared,
        terminalControls: TerminalMenuControls = .shared,
        bundle: Bundle? = nil,
        locale: Locale = .current
    ) -> NSMenu {
        let main = NSMenu()
        func t(_ which: Copy.MenuItem) -> String { Copy.menuItem(which: which, bundle: bundle, locale: locale) }

        // Carrier
        let app = submenu(of: main, title: Copy.appName(bundle: bundle, locale: locale))
        item(app, t(.aboutCarrier), #selector(showAbout), target: self)
        // the update driver validates the item itself; with no updater (a fixture, `swift run`) nothing answers it and it stays dimmed
        item(app, t(.checkForUpdates), #selector(UpdateDriver.checkForUpdates(_:)), target: MainActor.assumeIsolated { AppUpdater.menuTarget })
        // the first-run flow again, over the whole window
        item(app, t(.welcome), #selector(showWelcome), target: self)
        app.addItem(.separator())
        item(app, t(.settings), #selector(openSettings), key: ",", target: self)
        app.addItem(.separator())
        let services = NSMenuItem(title: t(.services), action: nil, keyEquivalent: "")
        services.identifier = .servicesMenu
        services.submenu = NSMenu(title: t(.services))
        app.addItem(services)
        app.addItem(.separator())
        item(app, t(.hideCarrier), #selector(NSApplication.hide(_:)), key: "h")
        item(app, t(.hideOthers), #selector(NSApplication.hideOtherApplications(_:)), key: "h", modifiers: [.command, .option])
        item(app, t(.showAll), #selector(NSApplication.unhideAllApplications(_:)))
        app.addItem(.separator())
        item(app, t(.quitCarrier), #selector(NSApplication.terminate(_:)), key: "q")

        // File
        let file = submenu(of: main, title: t(.file))
        item(file, t(.newSession), #selector(newSession), shortcut: .newSession, in: shortcuts, target: self)
        // only while a host offers scratch sessions: `menuNeedsUpdate` hides it as the menu opens
        item(file, t(.newScratch), #selector(newScratch), shortcut: .newScratch, in: shortcuts, target: self).tag = Self.scratchItemTag
        file.delegate = self
        item(file, t(.nextSession), #selector(nextSession), shortcut: .nextSession, in: shortcuts, target: self)
        item(file, t(.previousSession), #selector(previousSession), shortcut: .previousSession, in: shortcuts, target: self)
        item(file, t(.archiveSession), #selector(archiveSession), shortcut: .archiveSession, in: shortcuts, target: self)
        file.addItem(.separator())
        item(file, t(.closeWindow), #selector(NSWindow.performClose(_:)), key: "w")

        // Edit: the responder chain does the work; without these a text field has no ⌘C, ⌘V, ⌘Z
        let edit = submenu(of: main, title: t(.edit))
        item(edit, t(.undo), Selector(("undo:")), key: "z")
        item(edit, t(.redo), Selector(("redo:")), key: "z", modifiers: [.command, .shift])
        edit.addItem(.separator())
        item(edit, t(.cut), #selector(NSText.cut(_:)), key: "x")
        item(edit, t(.copy), #selector(NSText.copy(_:)), key: "c")
        item(edit, t(.paste), #selector(NSText.paste(_:)), key: "v")
        item(edit, t(.selectAll), #selector(NSText.selectAll(_:)), key: "a")
        edit.addItem(.separator())
        item(edit, t(.find), #selector(findInSection), shortcut: .search, in: shortcuts, target: self)

        // View
        let view = submenu(of: main, title: t(.view))
        item(view, t(.sessions), #selector(showSessions), shortcut: .sessions, in: shortcuts, target: self)
        item(view, Copy.terminalSection(bundle: bundle, locale: locale), #selector(showTerminal), shortcut: .terminal, in: shortcuts, target: self)
        item(view, Copy.appName(bundle: bundle, locale: locale), #selector(showCarrier), shortcut: .carrier, in: shortcuts, target: self)
        item(view, t(.archive), #selector(showArchive), shortcut: .archive, in: shortcuts, target: self)
        view.addItem(.separator())
        item(view, t(.back), #selector(goBack), shortcut: .back, in: shortcuts, target: self)
        item(view, t(.forward), #selector(goForward), shortcut: .forward, in: shortcuts, target: self)
        view.addItem(.separator())
        item(view, t(.commandPalette), #selector(showPalette), shortcut: .palette, in: shortcuts, target: self)
        item(view, t(.quickOpen), #selector(showQuickOpen), shortcut: .quickOpen, in: shortcuts, target: self)
        view.addItem(.separator())
        item(view, t(.toggleSidebar), #selector(toggleSidebar), key: "s", modifiers: [.command, .control], target: self)
        item(view, t(.toggleInspector), #selector(toggleInspector), key: "i", modifiers: [.command, .option], target: self)
        view.addItem(.separator())
        item(view, t(.enterFullScreen), #selector(NSWindow.toggleFullScreen(_:)), key: "f", modifiers: [.command, .control])

        // Conversation
        let conversation = submenu(of: main, title: t(.conversation))
        item(conversation, t(.focusMessageBox), #selector(focusMessageBox), shortcut: .focusBox, in: shortcuts, target: self)
        item(conversation, t(.stopAgent), #selector(stopAgent), shortcut: .stopAgent, in: shortcuts, target: self)
        item(conversation, t(.jumpToLatest), #selector(jumpToLatestMessage), shortcut: .latestMessage, in: shortcuts, target: self)
        item(conversation, t(.foldTools), #selector(toggleToolFolds), shortcut: .foldTools, in: shortcuts, target: self)
        item(conversation, t(.copyAnswer), #selector(copyLastAnswer), shortcut: .copyAnswer, in: shortcuts, target: self)

        // Engine: the controls of the menu bar item, with a shortcut when the person gives one
        let engine = submenu(of: main, title: t(.engine))
        item(engine, ShortcutCommand.startOrStop.title(bundle: bundle, locale: locale), #selector(MenuControls.startOrStop), shortcut: .startOrStop, in: shortcuts, target: controls)
        item(engine, ShortcutCommand.pauseOrResume.title(bundle: bundle, locale: locale), #selector(MenuControls.pauseOrResume), shortcut: .pauseOrResume, in: shortcuts, target: controls)
        item(engine, ShortcutCommand.checkNow.title(bundle: bundle, locale: locale), #selector(MenuControls.checkNow), shortcut: .checkNow, in: shortcuts, target: controls)

        // Terminal: global creation, drawer toggle, tab, split, focus, zoom, equalize, detach, text size and close controls for keyboard-only and VoiceOver access
        let terminal = submenu(of: main, title: Copy.terminalSection(bundle: bundle, locale: locale))
        item(terminal, Copy.terminalNewButton(bundle: bundle, locale: locale), #selector(TerminalMenuControls.newTerminal), key: "t", modifiers: [.command, .option], target: terminalControls)
        item(terminal, Copy.terminalNewTab(bundle: bundle, locale: locale), #selector(TerminalMenuControls.newTab), key: "t", target: terminalControls)
        item(terminal, t(.toggleTerminal), #selector(TerminalMenuControls.toggleTerminalDrawer), key: "t", modifiers: [.command, .control], target: terminalControls)
        item(terminal, Copy.terminalRename(bundle: bundle, locale: locale), #selector(TerminalMenuControls.renameTerminal), key: String(UnicodeScalar(NSF2FunctionKey)!), modifiers: [], target: terminalControls)
        terminal.addItem(.separator())
        item(terminal, Copy.terminalSplitRight(bundle: bundle, locale: locale), #selector(TerminalMenuControls.splitRight), key: "d", target: terminalControls)
        item(terminal, Copy.terminalSplitDown(bundle: bundle, locale: locale), #selector(TerminalMenuControls.splitDown), key: "d", modifiers: [.command, .shift], target: terminalControls)
        item(terminal, Copy.terminalZoomPane(bundle: bundle, locale: locale), #selector(TerminalMenuControls.toggleZoomPane), key: "\r", modifiers: [.command, .shift], target: terminalControls)
        item(terminal, Copy.terminalEqualizeSplits(bundle: bundle, locale: locale), #selector(TerminalMenuControls.equalizeSplits), target: terminalControls)
        item(terminal, Copy.terminalMovePaneToNewTab(bundle: bundle, locale: locale), #selector(TerminalMenuControls.movePaneToNewTab), target: terminalControls)
        item(terminal, t(.focusPreviousPane), #selector(TerminalMenuControls.focusPreviousPane), key: "[", modifiers: [.command, .option], target: terminalControls)
        item(terminal, t(.focusNextPane), #selector(TerminalMenuControls.focusNextPane), key: "]", modifiers: [.command, .option], target: terminalControls)
        terminal.addItem(.separator())
        item(terminal, t(.selectPreviousTab), #selector(TerminalMenuControls.selectPreviousTab), key: "[", modifiers: [.command, .shift], target: terminalControls)
        item(terminal, t(.selectNextTab), #selector(TerminalMenuControls.selectNextTab), key: "]", modifiers: [.command, .shift], target: terminalControls)
        item(terminal, Copy.terminalMoveTabLeft(bundle: bundle, locale: locale), #selector(TerminalMenuControls.moveTabLeft), target: terminalControls)
        item(terminal, Copy.terminalMoveTabRight(bundle: bundle, locale: locale), #selector(TerminalMenuControls.moveTabRight), target: terminalControls)
        terminal.addItem(.separator())
        // ⌘= is the same Bigger Text: the key monitor of the store takes it (`handleKeyDownEvent`), as it does ⌘K
        item(terminal, Copy.terminalBiggerText(bundle: bundle, locale: locale), #selector(TerminalMenuControls.biggerText), key: "+", target: terminalControls)
        item(terminal, Copy.terminalSmallerText(bundle: bundle, locale: locale), #selector(TerminalMenuControls.smallerText), key: "-", target: terminalControls)
        item(terminal, Copy.terminalActualSize(bundle: bundle, locale: locale), #selector(TerminalMenuControls.actualSize), key: "0", target: terminalControls)
        terminal.addItem(.separator())
        item(terminal, Copy.terminalClosePane(bundle: bundle, locale: locale), #selector(TerminalMenuControls.closePane), key: "w", modifiers: [.command, .shift], target: terminalControls)

        // Window
        let window = submenu(of: main, title: t(.window), role: .windowMenu)
        item(window, t(.minimize), #selector(NSWindow.performMiniaturize(_:)), key: "m")
        item(window, t(.zoom), #selector(NSWindow.performZoom(_:)))
        // the development build's catalog of components, not for a person who uses Carrier
        #if !CARRIER_RELEASE
        if isDevBuild { item(window, Copy.componentsTitle(bundle: bundle, locale: locale), #selector(showComponents), target: self) }
        #endif
        window.addItem(.separator())
        item(window, t(.bringAllToFront), #selector(NSApplication.arrangeInFront(_:)))

        // Help
        let help = submenu(of: main, title: t(.help), role: .helpMenu)
        item(help, t(.carrierOnGitHub), #selector(openHelp), target: self)
        return main
    }

    /// The menu of the Dock icon, over the system's own items.
    func dockMenu(bundle: Bundle? = nil, locale: Locale = .current, offersScratch: Bool = AppDelegate.offersScratch()) -> NSMenu {
        let menu = NSMenu()
        item(menu, Copy.menuItem(which: .newSession, bundle: bundle, locale: locale), #selector(newSession), target: self)
        if offersScratch { item(menu, Copy.menuItem(which: .newScratch, bundle: bundle, locale: locale), #selector(newScratch), target: self) }
        item(menu, Copy.menuItem(which: .openWindow, bundle: bundle, locale: locale), #selector(openWindow), target: self)
        return menu
    }

    private func submenu(of main: NSMenu, title: String, role: NSUserInterfaceItemIdentifier? = nil) -> NSMenu {
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.identifier = role
        let menu = NSMenu(title: title)
        holder.submenu = menu
        main.addItem(holder)
        return menu
    }

    @discardableResult
    private func item(
        _ menu: NSMenu, _ title: String, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) -> NSMenuItem {
        let made = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        if key.isEmpty == false { made.keyEquivalentModifierMask = modifiers }
        made.target = target
        return made
    }

    /// An item that carries the table's combination for its action, none when the table has none.
    @discardableResult
    private func item(_ menu: NSMenu, _ title: String, _ action: Selector, shortcut: ShortcutCommand, in table: ShortcutTable, target: AnyObject?) -> NSMenuItem {
        let combo = table.combo(for: shortcut)
        return item(menu, title, action, key: combo?.key ?? "", modifiers: combo?.modifiers.flags ?? .command, target: target)
    }

    @objc func showAbout() { WindowController.shared.showAbout() }
    @objc func showWelcome() { WindowController.shared.showOnboarding() }
    @objc func openSettings() { WindowController.shared.showSettings() }
    #if !CARRIER_RELEASE
    @objc func showComponents() { MainActor.assumeIsolated { ComponentsWindowController.shared.show() } }
    #endif
    @objc func openWindow() { WindowController.shared.open() }
    @objc func newSession() { WindowController.shared.show(.newSession) }
    @objc func newScratch() { WindowController.shared.perform(.newScratch) }

    /// Whether a host answers and has scratch sessions: what the menus that start one are shown for.
    static func offersScratch() -> Bool { MainActor.assumeIsolated { WindowController.shared.model.scratchStart.available } }
    @objc func showSessions() { WindowController.shared.show(.sessions) }
    @objc func showTerminal() { WindowController.shared.show(.terminals) }
    @objc func showCarrier() { WindowController.shared.show(.carrier) }
    @objc func showArchive() { WindowController.shared.show(.archive) }
    @objc func goBack() { WindowController.shared.perform(.back) }
    @objc func goForward() { WindowController.shared.perform(.forward) }
    @objc func showPalette() { WindowController.shared.perform(.palette) }
    @objc func showQuickOpen() { WindowController.shared.perform(.quickOpen) }
    @objc func nextSession() { WindowController.shared.perform(.nextSession) }
    @objc func previousSession() { WindowController.shared.perform(.previousSession) }
    @objc func archiveSession() { WindowController.shared.perform(.archiveSession) }
    @objc func findInSection() { WindowController.shared.search() }
    @objc func focusMessageBox() { WindowController.shared.conversation(.focusBox) }
    @objc func stopAgent() { WindowController.shared.conversation(.stopAgent) }
    @objc func jumpToLatestMessage() { WindowController.shared.conversation(.jumpToLatest) }
    @objc func toggleToolFolds() { WindowController.shared.conversation(.toggleToolFolds) }
    @objc func copyLastAnswer() { WindowController.shared.conversation(.copyLastAnswer) }
    @objc func toggleSidebar() { WindowController.shared.toggleSidebar() }
    @objc func toggleInspector() { WindowController.shared.toggleInspector() }
    @objc func openHelp() { NSWorkspace.shared.open(URL(string: "https://github.com/AshuLab/carrier")!) }
}

extension AppDelegate: NSMenuDelegate {
    static let scratchItemTag = 0x5343

    /// The File menu opens: the scratch item is there only while a host offers scratch sessions (hidden, it has no key either).
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.item(withTag: Self.scratchItemTag)?.isHidden = Self.offersScratch() == false
    }
}

extension NSUserInterfaceItemIdentifier {
    /// The roles of the menus `NSApp` is handed (`setSystemMenus(of:)`).
    static let servicesMenu = NSUserInterfaceItemIdentifier("carrier.menu.services")
    static let windowMenu = NSUserInterfaceItemIdentifier("carrier.menu.window")
    static let helpMenu = NSUserInterfaceItemIdentifier("carrier.menu.help")
}

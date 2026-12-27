import AppKit
@testable import CarrierUI
import Foundation
import Testing
@testable import CarrierCore
@testable import Carrier

private let fixtures = testPaths().fixtures
private let english = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))
private let spanish = (bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR"))

/// The main menu is built from the shortcut table: its items carry the table's keys, and another table gives other keys.
@MainActor @Suite struct MainMenuShortcutsTests {
    private static let items: [(menu: String, title: String, command: ShortcutCommand)] = [
        ("View", "Sessions", .sessions), ("View", "Terminal", .terminal), ("View", "Carrier", .carrier),
        ("File", "New Session", .newSession), ("File", "New Scratch Session", .newScratch), ("Edit", "Find…", .search), ("View", "Archive", .archive),
        ("View", "Back", .back), ("View", "Forward", .forward), ("View", "Command Palette", .palette), ("View", "Quick Open…", .quickOpen),
        ("File", "Next Session", .nextSession), ("File", "Previous Session", .previousSession), ("File", "Archive Session", .archiveSession),
        ("Conversation", "Focus the Message Box", .focusBox), ("Conversation", "Stop the Agent", .stopAgent),
        ("Conversation", "Jump to the Latest Message", .latestMessage),
        ("Conversation", "Fold or Unfold the Tool Calls", .foldTools), ("Conversation", "Copy the Last Answer", .copyAnswer),
    ]

    private func table() -> ShortcutTable {
        let suite = "menu-shortcuts-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return ShortcutTable(defaults: defaults)
    }

    private func item(_ menu: NSMenu, _ menuTitle: String, _ title: String) throws -> NSMenuItem {
        try #require(menu.item(withTitle: menuTitle)?.submenu?.item(withTitle: title))
    }

    /// macOS is handed the Services, Window and Help menus by role: with every title changed (as a translation does) the three are still set.
    @Test func theSystemMenusAreSetWithoutLookingAnyUpByItsTitle() throws {
        let app = AppDelegate()
        let menu = app.makeMainMenu(shortcuts: table(), bundle: english.bundle, locale: english.locale)
        let services = try item(menu, "Carrier", "Services").submenu
        let window = menu.item(withTitle: "Window")?.submenu
        let help = menu.item(withTitle: "Help")?.submenu
        #expect(services != nil && window != nil && help != nil)
        func retitle(_ menu: NSMenu) {
            menu.title = "Otro"
            for item in menu.items {
                item.title = "Otro \(item.title)"
                if let submenu = item.submenu { retitle(submenu) }
            }
        }
        retitle(menu)
        let shared = NSApplication.shared
        shared.servicesMenu = nil
        shared.windowsMenu = nil
        shared.helpMenu = nil
        app.setSystemMenus(of: menu)
        #expect(shared.servicesMenu === services && shared.windowsMenu === window && shared.helpMenu === help)
    }

    /// The terminal actions the palette offers carry the Terminal menu's own keys, so each has an item that runs the same method with the key the palette shows.
    @Test func eachTerminalActionThePaletteOffersHasATerminalMenuItemWithItsKey() throws {
        let menu = AppDelegate().makeMainMenu(shortcuts: table(), bundle: english.bundle, locale: english.locale)
        let terminal = try #require(menu.item(withTitle: "Terminal")?.submenu)
        for action in PaletteTerminalAction.allCases {
            let made = try #require(terminal.items.first { $0.action == action.selector }, "\(action)")
            let symbols = [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            let keys: [String: String] = ["\r": "↵", String(UnicodeScalar(NSF2FunctionKey)!): "F2"]
            let shown = symbols.filter { made.keyEquivalentModifierMask.contains($0.0) }.map(\.1).joined() + (keys[made.keyEquivalent] ?? made.keyEquivalent.uppercased())
            #expect(shown == action.key, "\(action)")
        }
    }

    // The Carrier controls: in the menu with no key until the table gives one, and run from the menu on the engine's controls.

    private func controls(running: Bool, epicsRunning: Bool = false, confirmStop: Bool = true) throws -> (MenuControls, Box) {
        let box = Box()
        let suite = "menu-controls-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let controls = MenuControls(bundle: english.bundle, locale: english.locale)
        controls.preferences = AppPreferences(defaults: defaults)
        controls.preferences.confirmStop = confirmStop
        controls.deliver = { box.sent.append($0) }
        controls.confirm = { _, canWait in box.asked += 1; box.offeredWait = canWait; return box.answer }
        var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
        (snapshot.paused, snapshot.stopping) = (false, nil)
        if epicsRunning == false { (snapshot.epics, snapshot.sessions) = ([], []) }
        controls.react(to: running ? .running(snapshot) : .stopped)
        return (controls, box)
    }

    @MainActor final class Box {
        var sent: [Command] = []
        var asked = 0
        var answer = StopAnswer.now
        var offeredWait = false
    }

    private func run(_ made: NSMenuItem) { _ = NSApplication.shared.sendAction(made.action!, to: made.target, from: made) }

    @Test func theCarrierControlsAreInTheMenuWithoutAKeyAndRunFromIt() throws {
        let (controls, box) = try controls(running: true)
        let menu = AppDelegate().makeMainMenu(shortcuts: table(), controls: controls, bundle: english.bundle, locale: english.locale)
        let pause = try item(menu, "Fleet", "Pause or resume intake")
        let check = try item(menu, "Fleet", "Check GitHub for ready issues")
        let startStop = try item(menu, "Fleet", "Start or stop Fleet")
        #expect([pause, check, startStop].allSatisfy { $0.keyEquivalent == "" && controls.validateMenuItem($0) })
        run(pause)
        run(check)
        run(startStop)
        #expect(box.sent == [.pause, .checkNow, .stop])
    }

    @Test func aCombinationOfThePersonIsOnTheItemAndPauseBecomesResume() throws {
        let (controls, box) = try controls(running: true)
        let table = table()
        table.set(KeyCombo(key: "p", modifiers: [.command, .option]), for: .pauseOrResume)
        let pause = try item(AppDelegate().makeMainMenu(shortcuts: table, controls: controls, bundle: english.bundle, locale: english.locale), "Fleet", "Pause or resume intake")
        #expect(pause.keyEquivalent == "p" && pause.keyEquivalentModifierMask == [.command, .option])
        var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
        (snapshot.paused, snapshot.stopping) = (true, nil)
        controls.react(to: .running(snapshot))
        run(pause)
        #expect(box.sent == [.resume])
    }

    @Test func theControlsAreOffWhileCarrierIsStoppedExceptStartOrStop() throws {
        let (controls, box) = try controls(running: false)
        let menu = AppDelegate().makeMainMenu(shortcuts: table(), controls: controls, bundle: english.bundle, locale: english.locale)
        #expect(controls.validateMenuItem(try item(menu, "Fleet", "Pause or resume intake")) == false)
        #expect(controls.validateMenuItem(try item(menu, "Fleet", "Check GitHub for ready issues")) == false)
        #expect(box.sent.isEmpty)
    }

    @Test func stoppingAsksOnlyWhenThePreferenceIsOnAndEpicsWouldBeInterrupted() throws {
        for (epics, preference, asks) in [(true, true, 1), (true, false, 0), (false, true, 0)] {
            let (controls, box) = try controls(running: true, epicsRunning: epics, confirmStop: preference)
            controls.startOrStop()
            #expect(box.asked == asks && box.sent == [.stop])
        }
        let (controls, box) = try controls(running: true, epicsRunning: true)
        box.answer = .cancel
        controls.startOrStop()
        #expect(box.asked == 1 && box.sent.isEmpty)
    }

    @Test func anEngineThatCanWaitSendsWhatThePersonChoosesAndAnOlderOneIsNotOfferedIt() throws {
        let (controls, box) = try controls(running: true, epicsRunning: true)
        controls.startOrStop()
        #expect(box.offeredWait == false && box.sent == [.stop])
        var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
        (snapshot.stopping, snapshot.canStopWhenFinished) = (nil, true)
        controls.react(to: .running(snapshot))
        box.answer = .whenFinished
        controls.stopCarrier()
        #expect(box.offeredWait && box.sent == [.stop, .stopWhenFinished])
    }

    @Test func whileStoppingNothingStartsWorkAndStopIsStopNowWithNoQuestion() throws {
        let (controls, box) = try controls(running: true, epicsRunning: true)
        let menu = NSMenu()
        controls.install(in: menu)
        var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
        snapshot.stopping = true
        controls.react(to: .running(snapshot))
        #expect(menu.items.filter { $0.isHidden == false }.map(\.title) == ["Keep running", "Stop now"])
        #expect(controls.paletteState == .stopping)
        controls.pauseOrResume()
        controls.checkNow()
        #expect(box.sent.isEmpty)
        controls.keepRunning()
        controls.stopCarrier()
        #expect(box.asked == 0 && box.sent == [.keepRunning, .stop])
    }

    @Test func aStopRightAfterKeepRunningIsNotified() throws {
        let (controls, _) = try controls(running: true)
        var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
        snapshot.stopping = true
        _ = AppNotifications.engine.observe(.running(snapshot))
        controls.keepRunning()
        #expect(AppNotifications.engine.observe(.stopped).events.count == 1)
    }

    @Test func aKeepRunningThatFailsIsShown() async {
        let shown = await withCheckedContinuation { next in
            MenuControls.deliver(.keepRunning, socketPath: "/tmp/cc-nobody.sock") { next.resume(returning: $0) }
        }
        #expect(shown.message?.isEmpty == false)
    }

    @Test func terminalMenuControlsValidateAndDispatchPaneActions() throws {
        let suite = "menu-terminal-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: AppPreferences(defaults: defaults),
            scheme: .dark
        )
        defer { store.teardownAll() }

        let owner = TerminalOwner.terminal(UUID())
        var activeOwner: TerminalOwner? = nil
        var allowFallback = true
        var createdTerminals = 0
        var drawerOpen = false
        var drawerAvailable = false
        var drawerToggles = 0
        let terminalControls = TerminalMenuControls(
            storeProvider: { store },
            preferredOwnerProvider: { activeOwner },
            allowsPreferredFallback: { allowFallback },
            newTerminalAction: { createdTerminals += 1 },
            drawerStateProvider: {
                guard drawerAvailable else { return nil }
                return (isOpen: drawerOpen, toggle: {
                    drawerOpen.toggle()
                    drawerToggles += 1
                })
            },
            bundle: english.bundle, locale: english.locale
        )
        let menu = AppDelegate().makeMainMenu(shortcuts: table(), terminalControls: terminalControls, bundle: english.bundle, locale: english.locale)
        let newTerminalItem = try item(menu, "Terminal", "New Terminal")
        let toggleDrawerItem = try item(menu, "Terminal", "Show or Hide Terminal")
        let newTabItem = try item(menu, "Terminal", "New Tab")
        let splitRightItem = try item(menu, "Terminal", "Split Right")
        let zoomItem = try item(menu, "Terminal", "Zoom Pane")
        let equalizeItem = try item(menu, "Terminal", "Equalize Splits")
        let detachItem = try item(menu, "Terminal", "Move Pane to New Tab")
        let prevPaneItem = try item(menu, "Terminal", "Focus Previous Pane")
        let nextPaneItem = try item(menu, "Terminal", "Focus Next Pane")
        let prevTabItem = try item(menu, "Terminal", "Select Previous Tab")
        let nextTabItem = try item(menu, "Terminal", "Select Next Tab")
        let moveLeftItem = try item(menu, "Terminal", "Move Tab Left")
        let moveRightItem = try item(menu, "Terminal", "Move Tab Right")
        let closeItem = try item(menu, "Terminal", "Close Pane")
        let biggerItem = try item(menu, "Terminal", "Bigger Text")
        let smallerItem = try item(menu, "Terminal", "Smaller Text")
        let actualItem = try item(menu, "Terminal", "Actual Size")
        #expect([biggerItem, smallerItem, actualItem].map(\.keyEquivalent) == ["+", "-", "0"])
        #expect([biggerItem, smallerItem, actualItem].allSatisfy { $0.keyEquivalentModifierMask == .command })

        // New Terminal stays available globally even before any terminal exists.
        #expect(terminalControls.validateMenuItem(newTerminalItem) == true)
        run(newTerminalItem)
        #expect(createdTerminals == 1)

        // Drawer toggle stays disabled until an owner with a drawer is visible.
        #expect(terminalControls.validateMenuItem(toggleDrawerItem) == false)
        #expect(toggleDrawerItem.title == "Show or Hide Terminal")
        drawerAvailable = true
        #expect(terminalControls.validateMenuItem(toggleDrawerItem) == true)
        #expect(toggleDrawerItem.title == "Show Terminal")
        run(toggleDrawerItem)
        #expect(drawerToggles == 1 && drawerOpen == true)
        #expect(terminalControls.validateMenuItem(toggleDrawerItem) == true)
        #expect(toggleDrawerItem.title == "Hide Terminal")

        // No active terminal selected -> Terminal menu pane/tab items stay disabled.
        #expect(terminalControls.validateMenuItem(newTabItem) == false)
        #expect(terminalControls.validateMenuItem(splitRightItem) == false)
        #expect(terminalControls.validateMenuItem(zoomItem) == false)
        #expect([biggerItem, smallerItem, actualItem].allSatisfy { terminalControls.validateMenuItem($0) == false })

        let firstTab = store.openTab(for: owner, workingDirectory: "/tmp")
        activeOwner = owner
        #expect(terminalControls.validateMenuItem(newTabItem) == true)
        #expect(terminalControls.validateMenuItem(splitRightItem) == true)
        #expect(terminalControls.validateMenuItem(zoomItem) == false)
        #expect(terminalControls.validateMenuItem(equalizeItem) == false)
        #expect(terminalControls.validateMenuItem(detachItem) == false)
        #expect(terminalControls.validateMenuItem(prevPaneItem) == false)
        #expect(terminalControls.validateMenuItem(nextPaneItem) == false)
        #expect(terminalControls.validateMenuItem(prevTabItem) == false)
        #expect(terminalControls.validateMenuItem(nextTabItem) == false)
        #expect(terminalControls.validateMenuItem(moveLeftItem) == false)
        #expect(terminalControls.validateMenuItem(moveRightItem) == false)
        #expect(terminalControls.validateMenuItem(closeItem) == true)
        #expect(closeItem.title == "Close Tab")
        let activePane = try #require(store.activeTab(for: owner)?.activePaneId)
        let paneSession = try #require(store.session(for: activePane))
        let preference = paneSession.configuration.appearance.fontSize
        // the text size needs a pane that has the keyboard: the fallback to the active pane does not enable it nor act
        #expect([biggerItem, smallerItem, actualItem].allSatisfy { terminalControls.validateMenuItem($0) == false })
        run(biggerItem)
        #expect(paneSession.configuration.appearance.fontSize == preference)
        store.focusedPaneResolverForTests = { activePane }
        #expect([biggerItem, smallerItem, actualItem].allSatisfy { terminalControls.validateMenuItem($0) == true })
        run(biggerItem)
        #expect(paneSession.configuration.appearance.fontSize == preference + 1)
        run(smallerItem)
        run(smallerItem)
        #expect(paneSession.configuration.appearance.fontSize == preference - 1)
        run(actualItem)
        #expect(paneSession.configuration.appearance.fontSize == preference)
        store.focusedPaneResolverForTests = nil

        // Blocked fallback (e.g. text field / popover / secondary window) refuses preferred-owner actions.
        allowFallback = false
        #expect(terminalControls.validateMenuItem(newTabItem) == false)
        #expect(terminalControls.validateMenuItem(splitRightItem) == false)
        #expect(terminalControls.validateMenuItem(closeItem) == false)
        #expect([biggerItem, smallerItem, actualItem].allSatisfy { terminalControls.validateMenuItem($0) == false })
        run(splitRightItem)
        #expect(store.activeTab(for: owner)?.paneCount == 1)

        allowFallback = true
        run(newTabItem)
        let tabs = store.tabs(for: owner)
        #expect(tabs.count == 2)
        let secondTab = tabs[1]
        #expect(store.activeTabId(for: owner) == secondTab.id)
        #expect(terminalControls.validateMenuItem(prevTabItem) == true)
        #expect(terminalControls.validateMenuItem(nextTabItem) == true)
        #expect(terminalControls.validateMenuItem(moveLeftItem) == true)
        #expect(terminalControls.validateMenuItem(moveRightItem) == false)

        run(moveLeftItem)
        #expect(store.tabs(for: owner).map(\.id) == [secondTab.id, firstTab.id])
        #expect(terminalControls.validateMenuItem(moveLeftItem) == false)
        #expect(terminalControls.validateMenuItem(moveRightItem) == true)

        run(nextTabItem)
        #expect(store.activeTabId(for: owner) == firstTab.id)
        run(prevTabItem)
        #expect(store.activeTabId(for: owner) == secondTab.id)

        run(splitRightItem)
        #expect(store.activeTab(for: owner)?.paneCount == 2)
        #expect(terminalControls.validateMenuItem(zoomItem) == true)
        #expect(terminalControls.validateMenuItem(equalizeItem) == true)
        #expect(terminalControls.validateMenuItem(detachItem) == true)
        #expect(terminalControls.validateMenuItem(prevPaneItem) == true)
        #expect(terminalControls.validateMenuItem(nextPaneItem) == true)
        #expect(terminalControls.validateMenuItem(closeItem) == true)
        #expect(closeItem.title == "Close Pane")

        let secondPaneId = store.activeTab(for: owner)?.activePaneId
        run(prevPaneItem)
        #expect(store.activeTab(for: owner)?.activePaneId != secondPaneId)
        run(nextPaneItem)
        #expect(store.activeTab(for: owner)?.activePaneId == secondPaneId)

        run(zoomItem)
        #expect(store.activeTab(for: owner)?.zoomedPaneId != nil)
        #expect(terminalControls.validateMenuItem(zoomItem) == true)
        #expect(zoomItem.title == "Restore Split View")
    }

    /// The palette closes and gives the keyboard back to a pane whose editor is an NSText and whose `hasFocus` settles a turn later:
    /// with no focused pane and the fallback refused, the pane it names is still the one the action acts on.
    @Test func aPaletteActionActsOnTheNamedPaneWhileTheKeyboardIsInATextAndNothingIsFocusedYet() throws {
        let suite = "menu-palette-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CarrierTerminalStore(fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: AppPreferences(defaults: defaults), scheme: .dark)
        defer { store.teardownAll() }
        let terminal = UUID()
        let owner = TerminalOwner.terminal(terminal)
        let controls = TerminalMenuControls(
            storeProvider: { store }, preferredOwnerProvider: { owner }, allowsPreferredFallback: { false },
            newTerminalAction: {}, drawerStateProvider: { nil }, bundle: english.bundle, locale: english.locale)
        _ = store.openTab(for: owner, workingDirectory: "/tmp")
        let pane = try #require(store.activeTab(for: owner)?.activePaneId)

        // no pane named: the refused fallback leaves every action doing nothing, as the menu does
        controls.run(.splitRight, pane: nil)
        controls.run(.rename, pane: nil)
        #expect(store.activeTab(for: owner)?.paneCount == 1 && store.renamingTerminal == nil)

        controls.run(.rename, pane: pane)
        #expect(store.renamingTerminal == terminal)
        controls.run(.splitRight, pane: pane)
        #expect(store.activeTab(for: owner)?.paneCount == 2)
        controls.run(.zoomPane, pane: pane)
        #expect(store.activeTab(for: owner)?.zoomedPaneId == pane)
        controls.run(.newTab, pane: pane)
        #expect(store.tabs(for: owner).count == 2)
        // the pane is named for that one call only
        controls.run(.splitRight, pane: nil)
        #expect(store.activeTab(for: owner)?.paneCount == 1)
        // a pane that is gone names nothing
        store.renamingTerminal = nil
        controls.run(.rename, pane: UUID())
        #expect(store.renamingTerminal == nil)
    }

    @Test func terminalMenuFallbackStopsForTextRespondersAndOtherWindows() {
        let mainWindow = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let otherWindow = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 300, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let plainResponder = NSView()
        let textView = NSTextView()
        mainWindow.contentView = plainResponder

        #expect(TerminalMenuControls.allowsPreferredFallback(keyWindow: mainWindow, mainWindow: mainWindow) == true)
        #expect(TerminalMenuControls.allowsPreferredFallback(keyWindow: nil, mainWindow: mainWindow) == false)
        #expect(TerminalMenuControls.allowsPreferredFallback(keyWindow: mainWindow, mainWindow: nil) == false)
        #expect(TerminalMenuControls.allowsPreferredFallback(keyWindow: otherWindow, mainWindow: mainWindow) == false)

        mainWindow.contentView = textView
        mainWindow.makeFirstResponder(textView)
        #expect(TerminalMenuControls.allowsPreferredFallback(keyWindow: mainWindow, mainWindow: mainWindow) == false)
    }

    @Test func terminalMenuValidationNeverEagerlyInitializesSharedStore() throws {
        let wasInitializedBefore = CarrierTerminalStore.sharedIfInitialized != nil
        let controls = TerminalMenuControls(bundle: english.bundle, locale: english.locale)
        let menu = AppDelegate().makeMainMenu(shortcuts: table(), terminalControls: controls, bundle: english.bundle, locale: english.locale)
        let newTabItem = try item(menu, "Terminal", "New Tab")
        let toggleDrawerItem = try item(menu, "Terminal", "Show or Hide Terminal")
        let splitRightItem = try item(menu, "Terminal", "Split Right")

        _ = controls.validateMenuItem(newTabItem)
        _ = controls.validateMenuItem(toggleDrawerItem)
        _ = controls.validateMenuItem(splitRightItem)

        #expect((CarrierTerminalStore.sharedIfInitialized != nil) == wasInitializedBefore)
    }
}

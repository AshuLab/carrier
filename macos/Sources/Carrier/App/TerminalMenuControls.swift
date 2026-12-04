import AppKit
import CarrierCore

/// Validates and dispatches Terminal menu pane commands to the focused terminal pane or active owner tab.
final class TerminalMenuControls: NSObject, NSMenuItemValidation {
    static let shared = TerminalMenuControls()

    private let storeProvider: @MainActor () -> CarrierTerminalStore?
    private let preferredOwnerProvider: @MainActor () -> TerminalOwner?
    private let allowsPreferredFallback: @MainActor () -> Bool
    private let bundle: Bundle?
    private let locale: Locale
    private let newTerminalAction: @MainActor () -> Void
    private let drawerStateProvider: @MainActor () -> (isOpen: Bool, toggle: @MainActor () -> Void)?
    /// Set only while `run(_:pane:)` runs.
    private var palettePane: UUID?

    init(
        storeProvider: @escaping @MainActor () -> CarrierTerminalStore? = { CarrierTerminalStore.sharedIfInitialized },
        preferredOwnerProvider: @escaping @MainActor () -> TerminalOwner? = { WindowController.shared.preferredTerminalOwner },
        allowsPreferredFallback: @escaping @MainActor () -> Bool = { TerminalMenuControls.allowsPreferredFallback() },
        newTerminalAction: @escaping @MainActor () -> Void = { WindowController.shared.openNewTerminal() },
        drawerStateProvider: @escaping @MainActor () -> (isOpen: Bool, toggle: @MainActor () -> Void)? = { WindowController.shared.terminalDrawerToggleState() },
        bundle: Bundle? = nil,
        locale: Locale = .current
    ) {
        self.bundle = bundle
        self.locale = locale
        self.storeProvider = storeProvider
        self.preferredOwnerProvider = preferredOwnerProvider
        self.allowsPreferredFallback = allowsPreferredFallback
        self.newTerminalAction = newTerminalAction
        self.drawerStateProvider = drawerStateProvider
    }

    @MainActor
    static func allowsPreferredFallback() -> Bool {
        allowsPreferredFallback(keyWindow: NSApp?.keyWindow, mainWindow: WindowController.shared.mainWindow)
    }

    @MainActor
    static func allowsPreferredFallback(
        keyWindow: NSWindow?,
        mainWindow: NSWindow?
    ) -> Bool {
        guard let keyWindow, let mainWindow else { return false }
        return keyWindow === mainWindow
            && keyWindow.attachedSheet == nil
            && (keyWindow.firstResponder is NSText) == false
    }

    @MainActor
    private func resolveTarget() -> (store: CarrierTerminalStore, tab: TerminalTab, paneId: UUID)? {
        guard NSApp?.keyWindow?.attachedSheet == nil,
              let store = storeProvider()
        else { return nil }
        if let target = paneTarget(in: store) {
            return (store, target.tab, target.paneId)
        }
        if allowsPreferredFallback(),
           let target = store.activePaneTarget(preferredOwner: preferredOwnerProvider()) {
            return (store, target.tab, target.paneId)
        }
        return nil
    }

    /// The pane an action acts on before any fallback: the one the palette gave the keyboard back to, else the one that has it.
    /// A pane's `hasFocus` settles a turn after its editor becomes first responder, so the palette names its pane and does not wait for that.
    @MainActor
    private func paneTarget(in store: CarrierTerminalStore) -> (tab: TerminalTab, paneId: UUID)? {
        palettePane.flatMap(store.paneTarget) ?? store.focusedPaneTarget()
    }

    /// The pane that has the keyboard, and only it: the text size has no active-pane fallback, like `⌘=` in the store's key monitor.
    @MainActor
    private func resolveFocusedTarget() -> (store: CarrierTerminalStore, paneId: UUID)? {
        guard NSApp?.keyWindow?.attachedSheet == nil,
              let store = storeProvider(),
              let focused = store.focusedPaneTarget()
        else { return nil }
        return (store, focused.paneId)
    }

    /// The menu item's own method, for the command palette; each one guards itself as the item does when it is dimmed.
    /// `pane` is the one the palette gave the keyboard back to, when it had one.
    @MainActor func run(_ action: PaletteTerminalAction, pane: UUID?) {
        palettePane = pane
        defer { palettePane = nil }
        _ = perform(action.selector)
    }

    @MainActor @objc func newTerminal() {
        newTerminalAction()
    }

    /// F2: opens the name of the standalone terminal that is shown, in the list.
    @MainActor @objc func renameTerminal() {
        guard let id = renamableTerminal() else { return }
        storeProvider()?.renamingTerminal = id
    }

    @MainActor private func renamableTerminal() -> UUID? {
        guard NSApp?.keyWindow?.attachedSheet == nil else { return nil }
        if let store = storeProvider(), case .terminal(let id)? = paneTarget(in: store)?.tab.owner { return id }
        guard allowsPreferredFallback(), case .terminal(let id)? = preferredOwnerProvider() else { return nil }
        return id
    }

    @MainActor @objc func toggleTerminalDrawer() {
        drawerStateProvider()?.toggle()
    }

    @MainActor @objc func newTab() {
        guard let target = resolveTarget() else { return }
        _ = target.store.openTab(for: target.tab.owner, workingDirectory: target.tab.workingDirectory)
    }

    @MainActor @objc func splitRight() {
        guard let target = resolveTarget() else { return }
        _ = target.store.splitPane(target.paneId, edge: .trailing)
    }

    @MainActor @objc func splitDown() {
        guard let target = resolveTarget() else { return }
        _ = target.store.splitPane(target.paneId, edge: .bottom)
    }

    @MainActor @objc func toggleZoomPane() {
        guard let target = resolveTarget(), target.tab.panes.count > 1 else { return }
        target.store.toggleZoom(paneId: target.paneId)
    }

    @MainActor @objc func equalizeSplits() {
        guard let target = resolveTarget(), target.tab.panes.count > 1 else { return }
        target.store.equalizeSplits(inTab: target.tab.id)
    }

    @MainActor @objc func movePaneToNewTab() {
        guard let target = resolveTarget(), target.tab.panes.count > 1 else { return }
        _ = target.store.detachPaneToNewTab(target.paneId)
    }

    @MainActor @objc func focusPreviousPane() {
        guard let target = resolveTarget(), target.tab.panes.count > 1 else { return }
        _ = target.store.focusAdjacentPane(offset: -1, inTab: target.tab.id)
    }

    @MainActor @objc func focusNextPane() {
        guard let target = resolveTarget(), target.tab.panes.count > 1 else { return }
        _ = target.store.focusAdjacentPane(offset: 1, inTab: target.tab.id)
    }

    @MainActor @objc func selectPreviousTab() {
        guard let target = resolveTarget() else { return }
        _ = target.store.selectAdjacentTab(offset: -1, for: target.tab.owner)
    }

    @MainActor @objc func selectNextTab() {
        guard let target = resolveTarget() else { return }
        _ = target.store.selectAdjacentTab(offset: 1, for: target.tab.owner)
    }

    @MainActor @objc func moveTabLeft() {
        guard let target = resolveTarget() else { return }
        _ = target.store.moveTabRelative(target.tab.id, offset: -1)
    }

    @MainActor @objc func moveTabRight() {
        guard let target = resolveTarget() else { return }
        _ = target.store.moveTabRelative(target.tab.id, offset: 1)
    }

    @MainActor @objc func biggerText() {
        guard let target = resolveFocusedTarget() else { return }
        target.store.zoomText(.bigger, paneId: target.paneId)
    }

    @MainActor @objc func smallerText() {
        guard let target = resolveFocusedTarget() else { return }
        target.store.zoomText(.smaller, paneId: target.paneId)
    }

    @MainActor @objc func actualSize() {
        guard let target = resolveFocusedTarget() else { return }
        target.store.zoomText(.actual, paneId: target.paneId)
    }

    @MainActor @objc func closePane() {
        guard let target = resolveTarget() else { return }
        let isSplit = target.tab.panes.count > 1
        Task { @MainActor in
            if isSplit {
                _ = await target.store.closePane(id: target.paneId)
            } else {
                _ = await target.store.closeTab(id: target.tab.id)
            }
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        MainActor.assumeIsolated {
            switch item.action {
            case #selector(newTerminal):
                return true
            case #selector(renameTerminal):
                return renamableTerminal() != nil
            case #selector(toggleTerminalDrawer):
                guard let drawer = drawerStateProvider() else {
                    item.title = Copy.menuItem(which: .toggleTerminal, bundle: bundle, locale: locale)
                    return false
                }
                item.title = Copy.menuItem(which: drawer.isOpen ? .hideTerminal : .showTerminal, bundle: bundle, locale: locale)
                return true
            case #selector(biggerText), #selector(smallerText), #selector(actualSize):
                return resolveFocusedTarget() != nil
            default:
                break
            }
            guard let target = resolveTarget() else { return false }
            let isSplit = target.tab.panes.count > 1
            let tabCount = target.store.tabs(for: target.tab.owner).count
            switch item.action {
            case #selector(toggleZoomPane):
                item.title = target.tab.zoomedPaneId == target.paneId
                    ? Copy.terminalRestoreSplit(bundle: bundle, locale: locale) : Copy.terminalZoomPane(bundle: bundle, locale: locale)
                return isSplit
            case #selector(equalizeSplits), #selector(movePaneToNewTab), #selector(focusPreviousPane), #selector(focusNextPane):
                return isSplit
            case #selector(selectPreviousTab), #selector(selectNextTab):
                return tabCount > 1
            case #selector(moveTabLeft):
                return target.store.registry.canMoveTab(id: target.tab.id, offset: -1)
            case #selector(moveTabRight):
                return target.store.registry.canMoveTab(id: target.tab.id, offset: 1)
            case #selector(newTab), #selector(splitRight), #selector(splitDown):
                return true
            case #selector(closePane):
                item.title = isSplit ? Copy.terminalClosePane(bundle: bundle, locale: locale) : Copy.terminalCloseTab(bundle: bundle, locale: locale)
                return true
            default:
                return false
            }
        }
    }
}

extension PaletteTerminalAction {
    /// The Terminal menu item's action: what the palette runs, and what the menu test finds the item by.
    var selector: Selector {
        switch self {
        case .rename: #selector(TerminalMenuControls.renameTerminal)
        case .newTab: #selector(TerminalMenuControls.newTab)
        case .splitRight: #selector(TerminalMenuControls.splitRight)
        case .splitDown: #selector(TerminalMenuControls.splitDown)
        case .zoomPane: #selector(TerminalMenuControls.toggleZoomPane)
        case .closePane: #selector(TerminalMenuControls.closePane)
        case .drawer: #selector(TerminalMenuControls.toggleTerminalDrawer)
        }
    }
}

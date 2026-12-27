import AppKit
import CarrierCore

/// What the window says to the terminals: a new one, and which one the menu's terminal items act on.
extension WindowController {
    /// Opens the main window and creates a new standalone terminal rooted at the user's home folder, in `group` when given (opened if it was folded).
    @MainActor
    func openNewTerminal(group: UUID? = nil) {
        open(epic: nil)
        if onboardingShows { return }
        let store = CarrierTerminalStore.shared
        let id = store.createStandaloneTerminal(workingDirectory: nil)
        if let group {
            store.move(terminals: [id], toGroup: group)
            store.setGroupCollapsed(group, false)
        }
        model.shell.selection = .terminal(id: id)
    }

    /// Returns drawer toggle state for the currently visible session or epic, without initializing the terminal store lazily.
    @MainActor
    func terminalDrawerToggleState() -> (isOpen: Bool, toggle: @MainActor () -> Void)? {
        guard window?.isVisible == true, onboardingShows == false else { return nil }
        switch model.shell.selection.page {
        case .session(let key):
            guard let session = model.sessions.rows.first(where: { $0.key == key }), sessionTerminalAvailable(host: session.host) == .available else { return nil }
            let owner = TerminalOwner.session(session.key)
            return (
                isOpen: model.shell.isTerminalDrawerOpen(for: owner),
                toggle: { [weak self] in
                    guard let self else { return }
                    if model.shell.isTerminalDrawerOpen(for: owner) {
                        model.shell.setTerminalDrawerOpen(false, for: owner)
                    } else {
                        if CarrierTerminalStore.shared.tabs(for: owner).isEmpty {
                            _ = CarrierTerminalStore.shared.openTab(for: owner, workingDirectory: session.folder)
                        }
                        model.shell.setTerminalDrawerOpen(true, for: owner)
                    }
                }
            )
        case .epic(let repo, let issue):
            let owner = TerminalOwner.epic(repo: repo, issue: issue)
            guard CarrierTerminalStore.sharedIfInitialized?.tabs(for: owner).isEmpty == false else { return nil }
            return (
                isOpen: model.shell.isTerminalDrawerOpen(for: owner),
                toggle: { [weak self] in
                    self?.model.shell.toggleTerminalDrawer(for: owner)
                }
            )
        default:
            return nil
        }
    }

    /// Active standalone or drawer terminal owner visible in the main window, if any.
    var preferredTerminalOwner: TerminalOwner? {
        guard window?.isVisible == true, onboardingShows == false else { return nil }
        switch model.shell.selection.page {
        case .terminal(let id):
            return .terminal(id)
        case .session(let key):
            let owner = TerminalOwner.session(key)
            return model.shell.isTerminalDrawerOpen(for: owner) ? owner : nil
        case .epic(let repo, let issue):
            let owner = TerminalOwner.epic(repo: repo, issue: issue)
            return model.shell.isTerminalDrawerOpen(for: owner) ? owner : nil
        default:
            return nil
        }
    }
}

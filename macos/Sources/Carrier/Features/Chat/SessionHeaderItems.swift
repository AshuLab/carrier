import CarrierCore
import CarrierUI
import SwiftUI

/// What an open session puts at the right of its window's header, the main one and a call's: the capsule of its counts and, but for a call, its terminal and its files.
struct SessionHeaderItems: View {
    let shell: WindowShell
    let session: SessionRow
    /// Nil for a call, which has no terminal and no files.
    var files: FileExplorerModel? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let owner = TerminalOwner.session(session.key)
        let drawerOpen = shell.isTerminalDrawerOpen(for: owner)
        // the capsule grows in when the first subagent or process shows up, instead of appearing at once
        // read once per redraw: it walks the host's whole list
        let handed = shell.subagentHeader == nil ? SessionHeaderCluster.handedOver(shell) : nil
        let shown = SessionHeaderCluster.shows(shell, subagent: shell.subagentHeader, handed: handed?.lists)
        HStack(spacing: HeaderMetrics.itemGap) {
            Group {
                if let open = shell.subagentHeader {
                    // a subagent view wears the window's header: its title and one capsule: its state, the Subagents and Processes counts and, while it runs, Stop
                    SessionHeaderCluster(shell: shell, subagent: open).transition(SessionHeaderCluster.entrance(reduceMotion: reduceMotion))
                } else if shown {
                    SessionHeaderCluster(shell: shell, handed: handed).transition(SessionHeaderCluster.entrance(reduceMotion: reduceMotion))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: shown)
            if let files {
                let terminal = sessionTerminalAvailable(host: session.host)
                CarrierButtonGroup(size: .regular) {
                    IconButton(icon: .squareTerminal, name: terminalButtonName(terminal, drawerOpen: drawerOpen), pressed: drawerOpen, size: .header) { toggleTerminal(owner) }
                        .disabled(terminal != .available)
                    if session.unprepared == false {
                        IconButton(icon: .folder, name: files.isOpen ? Copy.explorerHide() : Copy.explorerShow(), pressed: files.isOpen, size: .header) {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { files.isOpen.toggle() }
                        }
                    }
                }
            }
        }
    }

    /// What the terminal button says: why it is off, or what it hides or opens.
    private func terminalButtonName(_ terminal: SessionTerminal, drawerOpen: Bool) -> String {
        if case .unavailable(let reason) = terminal { return reason }
        return drawerOpen ? Copy.epicsToolbarHideTerminal() : Copy.epicsToolbarOpenTerminal(path: abbreviatedTerminalPath(session.folder))
    }

    private func toggleTerminal(_ owner: TerminalOwner) {
        guard sessionTerminalAvailable(host: session.host) == .available else { return }
        let store = CarrierTerminalStore.shared
        if shell.isTerminalDrawerOpen(for: owner) == false, store.tabs(for: owner).isEmpty { _ = store.openTab(for: owner, workingDirectory: session.folder) }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { shell.toggleTerminalDrawer(for: owner) }
    }
}

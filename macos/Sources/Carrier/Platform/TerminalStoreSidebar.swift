import CarrierCore
import Foundation

/// The terminal list's groups: what the sidebar, the Terminal home and the menu bar read, and what changes them. A change is saved at once; the file
/// is also saved with the workspace, so a terminal that is gone leaves nothing behind.
extension CarrierTerminalStore {
    /// The sections of the list, the one order everything that shows the terminals reads (the registry's own is only the order of creation).
    func sidebarSections(query: String = "") -> [TerminalSidebarSection] {
        let searching = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let named = standaloneTerminals().map { summary in
            var summary = summary
            summary.customName = sidebar.name(of: summary.id)
            return summary
        }
        return terminalSidebarSections(terminals: filteredStandaloneTerminals(named, query: query), layout: sidebar, searching: searching)
    }

    /// Every terminal in the order of the list.
    func displayedTerminals() -> [StandaloneTerminalSummary] { sidebarSections().displayedTerminals }

    func groupMembers(_ groupId: UUID) -> [UUID] { sidebar.members(of: groupId, in: registry.terminalOrder) }

    /// A new group, with the terminal in it when there is one; returns its id so the list can open its name for typing.
    @discardableResult
    func createGroup(containing terminal: UUID? = nil) -> UUID {
        let id = sidebar.createGroup()
        if let terminal { sidebar.move(terminal, toGroup: id) }
        saveSidebarNow()
        return id
    }

    func renameGroup(_ id: UUID, to name: String) { change { $0.renameGroup(id, to: name) } }
    func setGroupCollapsed(_ id: UUID, _ collapsed: Bool) { change { $0.setCollapsed(id, collapsed) } }
    func move(terminal: UUID, toGroup groupId: UUID?) { change { $0.move(terminal, toGroup: groupId) } }
    /// Moves terminals together, in order, to `index` of the group (its end when nil) or out of their groups with a nil group. One write, at the drop.
    func move(terminals: [UUID], toGroup groupId: UUID?, at index: Int? = nil) {
        change { layout in
            for (offset, terminal) in terminals.enumerated() { layout.move(terminal, toGroup: groupId, at: index.map { $0 + offset }) }
        }
    }
    func moveGroup(_ id: UUID, before other: UUID?) { change { $0.moveGroup(id, before: other) } }
    func renameTerminal(_ id: UUID, to name: String) { change { $0.renameTerminal(id, to: name) } }
    func setPinned(_ ids: [UUID], _ pinned: Bool) { change { $0.setPinned(ids, pinned) } }
    func setGroupPinned(_ id: UUID, _ pinned: Bool) { change { $0.setGroupPinned(id, pinned) } }
    /// Removes the group and keeps its terminals.
    func removeGroup(_ id: UUID) { change { $0.removeGroup(id) } }

    private func change(_ edit: (inout TerminalSidebarLayout) -> Void) {
        edit(&sidebar)
        saveSidebarNow()
    }

    /// Writes the layout, cleared of terminals and groups that are gone. Nothing is written while `terminals.json` is blocked from writing, because the
    /// registry is then empty on purpose and the pruned layout would lose every membership, or while the file is one this app does not understand.
    func saveSidebarNow() {
        guard persistenceWriteBlocked == false, sidebarWriteBlocked == false else { return }
        let pruned = sidebar.reconciled(known: Set(registry.terminalOrder))
        if pruned != sidebar { sidebar = pruned }
        guard pruned != lastSavedSidebar else { return }
        if sidebarFileStore.save(pruned) { lastSavedSidebar = pruned }
    }
}

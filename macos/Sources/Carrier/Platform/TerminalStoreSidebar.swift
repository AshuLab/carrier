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

    /// A new empty group; returns its id so the list can open its name for typing.
    @discardableResult
    func createGroup() -> UUID {
        let id = sidebar.createGroup()
        saveSidebarNow()
        return id
    }

    func renameGroup(_ id: UUID, to name: String) { change { $0.renameGroup(id, to: name) } }
    func setGroupCollapsed(_ id: UUID, _ collapsed: Bool) { change { $0.setCollapsed(id, collapsed) } }
    /// Moves terminals together, in order, to `index` of the group (its end when nil) or out of their groups with a nil group. One write, at the drop.
    func move(terminals: [UUID], toGroup groupId: UUID?, at index: Int? = nil) {
        change { layout in
            for (offset, terminal) in terminals.enumerated() { layout.move(terminal, toGroup: groupId, at: index.map { $0 + offset }) }
        }
    }
    func moveGroup(_ id: UUID, before other: UUID?) { change { $0.moveGroup(id, before: other) } }
    /// Opens another terminal like `id` (its folders, commands, tabs and splits, with new ids), right under it and in its group, without its pin. Returns it, to be selected.
    @discardableResult
    func duplicateTerminal(_ id: UUID) -> UUID? {
        guard let copy = persistMutation({ registry.duplicateTerminal(id) }) else { return nil }
        change { $0.duplicate(id, as: copy) }
        return copy
    }

    func renameTerminal(_ id: UUID, to name: String) { change { $0.renameTerminal(id, to: name) } }
    func setPinned(_ ids: [UUID], _ pinned: Bool) { change { $0.setPinned(ids, pinned) } }
    func setGroupPinned(_ id: UUID, _ pinned: Bool) { change { $0.setGroupPinned(id, pinned) } }
    /// Removes the group and keeps its terminals.
    func removeGroup(_ id: UUID) { change { $0.removeGroup(id) } }

    // MARK: templates

    /// Saves the group as a template, in its name (the same name replaces); false when it has no terminals to save.
    @discardableResult
    func saveTemplate(ofGroup id: UUID) -> Bool {
        guard let template = sidebar.template(ofGroup: id, terminals: standaloneTerminals()) else { return false }
        change { $0.saveTemplate(template) }
        return true
    }

    func deleteTemplate(_ id: UUID) { change { $0.deleteTemplate(id) } }

    /// Starts the template: its group and its terminals, in their folders, with the commands to run; returns the first terminal to show.
    /// A shell starts when its pane is first shown, as any terminal's does, so the first one runs its command now and the others when they are opened.
    @discardableResult
    func startTemplate(_ id: UUID) -> UUID? {
        // the terminals are in the registry before the layout is written, which forgets those that are not
        guard let started = sidebar.start(id) else { return nil }
        persistMutation {
            for tab in started.tabs { registry.insertTab(tab) }
        }
        saveSidebarNow()
        guard case .terminal(let first)? = started.tabs.first?.owner else { return nil }
        return first
    }

    // MARK: icons and colours

    /// The uploaded icons, in the Carrier folder the app runs on (the fixture's own under `--fixture`).
    var iconStore: ProjectIconStore { .terminalIcons(folder: currentCarrierFolder(), svg: AppKitSVGRasteriser()) }

    func look(of terminal: UUID) -> TerminalLook { sidebar.look(of: terminal) }

    func icon(of target: TerminalIconTarget) -> TerminalIconChoice? {
        switch target {
        case .terminal(let id): sidebar.terminals.first { $0.id == id }?.icon
        case .group(let id): sidebar.groups.first { $0.id == id }?.icon
        }
    }

    /// The colour the picker shows chosen: a group's, or a loose terminal's own, which a terminal in a group has none of.
    func color(of target: TerminalIconTarget) -> ProjectColor? {
        switch target {
        case .terminal(let id): sidebar.terminals.first { $0.id == id }?.color.flatMap(ProjectColor.init(rawValue:))
        case .group(let id): sidebar.groups.first { $0.id == id }?.projectColor
        }
    }

    func setIcon(_ icon: TerminalIconChoice?, of target: TerminalIconTarget) {
        switch target {
        case .terminal(let id): change { $0.setIcon(icon, ofTerminal: id) }
        case .group(let id): change { $0.setIcon(icon, ofGroup: id) }
        }
    }

    /// A group always has a colour, so `nil` leaves it as it is.
    func setColor(_ color: ProjectColor?, of target: TerminalIconTarget) {
        switch target {
        case .terminal(let id): change { $0.setColor(color, ofTerminal: id) }
        case .group(let id): if let color { change { $0.setColor(color, ofGroup: id) } }
        }
    }

    /// Stores the image at `url` as the icon of `target`, or throws why it was refused, with nothing stored and nothing changed.
    func uploadIcon(from url: URL, to target: TerminalIconTarget) throws {
        let name = try iconStore.save(from: url)
        setIcon(TerminalIconChoice(image: name), of: target)
        if icon(of: target)?.image != name { iconStore.delete(name) }
    }

    private func change(_ edit: (inout TerminalSidebarLayout) -> Void) {
        let images = sidebar.imageNames
        edit(&sidebar)
        saveSidebarNow()
        deleteImages(images.subtracting(sidebar.imageNames))
    }

    /// An image nothing names any more goes, unless the file that names it was not written (then the file on disk still does).
    private func deleteImages(_ names: Set<String>) {
        guard persistenceWriteBlocked == false, sidebarWriteBlocked == false else { return }
        for name in names { iconStore.delete(name) }
    }

    /// Writes the layout, cleared of terminals and groups that are gone. Nothing is written while `terminals.json` is blocked from writing, because the
    /// registry is then empty on purpose and the pruned layout would lose every membership, or while the file is one this app does not understand.
    func saveSidebarNow() {
        status.keep(terminals: Set(registry.terminalOrder), panes: Set(registry.allPaneIds))
        guard persistenceWriteBlocked == false, sidebarWriteBlocked == false else { return }
        let pruned = sidebar.reconciled(known: Set(registry.terminalOrder))
        if pruned != sidebar {
            let gone = sidebar.imageNames.subtracting(pruned.imageNames)
            sidebar = pruned
            deleteImages(gone)
        }
        guard pruned != lastSavedSidebar else { return }
        if sidebarFileStore.save(pruned) { lastSavedSidebar = pruned }
    }
}

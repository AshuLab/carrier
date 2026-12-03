import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The sections of `terminalMenu`, `terminalGroupMenu` and the others as lines of a native menu (`nativeContextMenu`, `NativeMenuButton`): a divider between sections,
/// a submenu for an item that has children, an item that cannot be used now disabled with its reason, and a template's colour as a dot.
@MainActor func nativeTerminalMenu(_ sections: [[TerminalMenuItem]], perform: @escaping (TerminalMenuAction) -> Void) -> [[NativeMenuItem]] {
    func line(_ item: TerminalMenuItem) -> NativeMenuItem {
        NativeMenuItem(
            title: item.title, image: item.color.map { .dot(NSColor($0.color)) } ?? .symbol(item.icon.systemSymbolName),
            action: item.action.map { action in { perform(action) } }, children: item.children.map(line), destructive: item.destructive,
            disabledReason: item.disabledReason)
    }
    return sections.map { $0.map(line) }
}

/// What the terminal and group menus do, the same in the sidebar and on the Terminal home.
@MainActor struct TerminalListActions {
    let store: CarrierTerminalStore
    let select: (UUID) -> Void
    let closeTerminal: (UUID) -> Void
    let closeGroup: (UUID) -> Void
    /// Opens a group's name for typing.
    let rename: (UUID) -> Void
    /// Opens a terminal's name for typing, in the list that asked: the sidebar's and the Terminal home's are separate, so two fields never open for one rename.
    let renameTerminal: (UUID) -> Void
    /// Opens the Change Icon & Color… picker of a terminal or a group.
    let pickIcon: (TerminalIconTarget) -> Void

    /// A new terminal in the group, which opens if it was folded; the new terminal is the one shown.
    func newTerminal(in group: TerminalGroup) {
        let id = store.createStandaloneTerminal(workingDirectory: NSHomeDirectory())
        store.move(terminals: [id], toGroup: group.id)
        if group.collapsed { store.setGroupCollapsed(group.id, false) }
        select(id)
    }

    /// `among` is the selection the menu was opened on (several terminals), which Move, Remove from Group and Pin act on together.
    func perform(_ action: TerminalMenuAction, on summary: StandaloneTerminalSummary, among selection: [UUID]? = nil) {
        let chosen = selection ?? [summary.id]
        switch action {
        case .open: select(summary.id)
        case .newTab:
            _ = store.openTab(for: .terminal(summary.id), workingDirectory: summary.workingDirectory)
            select(summary.id)
        case .duplicate:
            if let copy = store.duplicateTerminal(summary.id) { select(copy) }
        case .close: closeTerminal(summary.id)
        case .renameTerminal: renameTerminal(summary.id)
        case .pin: store.setPinned(chosen, true)
        case .unpin: store.setPinned(chosen, false)
        case .moveToGroup(let groupId): store.move(terminals: chosen, toGroup: groupId)
        case .moveToNewGroup:
            let group = store.createGroup()
            store.move(terminals: chosen, toGroup: group)
            rename(group)
        case .removeFromGroup: store.move(terminals: chosen, toGroup: nil)
        case .changeIcon: pickIcon(.terminal(summary.id))
        case .renameGroup, .toggleFold, .ungroup, .closeGroup, .saveAsTemplate, .newTerminal, .newGroup, .startTemplate, .deleteTemplate: break
        }
    }

    func perform(_ action: TerminalMenuAction, on group: TerminalGroup) {
        switch action {
        case .renameGroup: rename(group.id)
        case .pin: store.setGroupPinned(group.id, true)
        case .unpin: store.setGroupPinned(group.id, false)
        case .toggleFold: store.setGroupCollapsed(group.id, group.collapsed == false)
        case .ungroup: store.removeGroup(group.id)
        case .closeGroup: closeGroup(group.id)
        case .changeIcon: pickIcon(.group(group.id))
        case .saveAsTemplate: if store.saveTemplate(ofGroup: group.id) { tell(Copy.terminalTemplateSaved(name: group.name)) }
        case .open, .newTab, .duplicate, .close, .renameTerminal, .moveToGroup, .moveToNewGroup, .removeFromGroup,
            .newTerminal, .newGroup, .startTemplate, .deleteTemplate: break
        }
    }
}

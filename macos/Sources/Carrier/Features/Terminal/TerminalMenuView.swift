import CarrierCore
import CarrierUI
import SwiftUI

/// Draws the sections of `terminalMenu` or `terminalGroupMenu` as the buttons of a context menu: a divider between sections, a submenu for an item that
/// has children, an item that cannot be used now disabled with its reason.
struct TerminalMenuContent: View {
    let sections: [[TerminalMenuItem]]
    let perform: (TerminalMenuAction) -> Void

    var body: some View {
        ForEach(Array(sections.enumerated()), id: \.offset) { index, items in
            if index > 0 { Divider() }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                if item.children.isEmpty {
                    line(item)
                } else {
                    Menu {
                        ForEach(Array(item.children.enumerated()), id: \.offset) { _, child in line(child) }
                    } label: {
                        Label(item.title, systemIcon: item.icon).labelStyle(.titleAndIcon)
                    }
                }
            }
        }
    }

    private func line(_ item: TerminalMenuItem) -> some View {
        Button(role: item.destructive ? .destructive : nil) {
            if let action = item.action { perform(action) }
        } label: {
            Label(item.title, systemIcon: item.icon).labelStyle(.titleAndIcon)
        }
        .disabled(item.disabledReason != nil)
        .help(item.disabledReason ?? "")
    }
}

/// What the terminal and group menus do, the same in the sidebar and on the Terminal home.
@MainActor struct TerminalListActions {
    let store: CarrierTerminalStore
    let select: (UUID) -> Void
    let closeTerminal: (UUID) -> Void
    let closeGroup: (UUID) -> Void
    /// Opens a group's name for typing.
    let rename: (UUID) -> Void
    /// Opens the Change Icon… picker of a terminal or a group.
    let pickIcon: (TerminalIconTarget) -> Void

    func perform(_ action: TerminalMenuAction, on summary: StandaloneTerminalSummary) {
        switch action {
        case .open: select(summary.id)
        case .newTab:
            _ = store.openTab(for: .terminal(summary.id), workingDirectory: summary.workingDirectory)
            select(summary.id)
        case .close: closeTerminal(summary.id)
        case .markUnread: store.status.markUnread(summary.id)
        case .moveToGroup(let groupId): store.move(terminal: summary.id, toGroup: groupId)
        case .moveToNewGroup: rename(store.createGroup(containing: summary.id))
        case .removeFromGroup: store.move(terminal: summary.id, toGroup: nil)
        case .changeIcon: pickIcon(.terminal(summary.id))
        case .renameGroup, .toggleFold, .ungroup, .closeGroup: break
        }
    }

    func perform(_ action: TerminalMenuAction, on group: TerminalGroup) {
        switch action {
        case .renameGroup: rename(group.id)
        case .toggleFold: store.setGroupCollapsed(group.id, group.collapsed == false)
        case .ungroup: store.removeGroup(group.id)
        case .closeGroup: closeGroup(group.id)
        case .changeIcon: pickIcon(.group(group.id))
        case .open, .newTab, .close, .markUnread, .moveToGroup, .moveToNewGroup, .removeFromGroup: break
        }
    }
}

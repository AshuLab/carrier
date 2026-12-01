import AppKit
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
            if let color = item.color {
                Label { Text(item.title) } icon: { Image(nsImage: Self.dot(color)) }.labelStyle(.titleAndIcon)
            } else {
                Label(item.title, systemIcon: item.icon).labelStyle(.titleAndIcon)
            }
        }
        .disabled(item.disabledReason != nil)
        .help(item.disabledReason ?? "")
    }

    /// A menu draws a template's colour as a dot that keeps its own colour, which a template image would not.
    private static func dot(_ color: ProjectColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            NSColor(color.color).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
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
    /// Opens a terminal's name for typing, in the list that asked: the sidebar's and the Terminal home's are separate, so two fields never open for one rename.
    let renameTerminal: (UUID) -> Void
    /// Opens the Change Icon… picker of a terminal or a group.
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

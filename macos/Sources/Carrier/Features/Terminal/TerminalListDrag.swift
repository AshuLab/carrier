import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// What is being dragged in the Terminal list: terminals (the selection, or the one row) or a group.
enum TerminalDrag: Equatable {
    case terminals([UUID])
    case group(UUID)
}

/// Where the drag would land, drawn while the pointer hovers. Nothing is written until the drop: `.onDrag` has no end callback, so the state is
/// cleared by `scheduleTerminalDragCleanup` when a drag is cancelled.
enum TerminalDropTarget: Equatable {
    /// Into the group whose header the pointer is on.
    case group(UUID)
    /// Before or after another group, to reorder.
    case groupEdge(UUID, after: Bool)
    /// Before or after a row of a group, which puts the terminals in that group at that place.
    case row(UUID, after: Bool)
    /// Out of its group: onto the loose terminals or the empty space of the list.
    case outside
}

struct TerminalDragState: Equatable {
    var dragging: TerminalDrag?
    var target: TerminalDropTarget?
}

/// The part of the list a drop lands on.
enum TerminalListZone: Equatable {
    case header(group: UUID)
    /// A row of a group (`terminal` is the row, its group is read from the layout when it drops) or a loose one.
    case row(terminal: UUID, grouped: Bool)
    /// A pinned terminal's own row, which takes no drop.
    case pinnedRow
    case list
}

private struct TerminalListDropDelegate: DropDelegate {
    let zone: TerminalListZone
    let height: CGFloat
    @Binding var state: TerminalDragState
    let drop: (TerminalDrag, TerminalDropTarget) -> Void

    private func target(_ info: DropInfo) -> TerminalDropTarget? {
        guard let dragging = state.dragging else { return nil }
        let after = info.location.y > height / 2
        switch (zone, dragging) {
        case (.header(let group), .terminals): return .group(group)
        case (.header(let group), .group(let dragged)): return dragged == group ? nil : .groupEdge(group, after: after)
        case (.row(let terminal, true), .terminals(let ids)): return ids.contains(terminal) ? nil : .row(terminal, after: after)
        case (.row(_, false), .terminals), (.list, .terminals): return .outside
        case (.row, .group), (.pinnedRow, _), (.list, .group): return nil
        }
    }

    func validateDrop(info: DropInfo) -> Bool { target(info) != nil }

    func dropEntered(info: DropInfo) { state.target = target(info) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        state.target = target(info)
        return DropProposal(operation: state.target == nil ? .forbidden : .move)
    }

    func dropExited(info: DropInfo) { state.target = nil }

    func performDrop(info: DropInfo) -> Bool {
        defer { state = TerminalDragState() }
        guard let dragging = state.dragging, let target = target(info) else { return false }
        drop(dragging, target)
        return true
    }
}

private struct TerminalListDrop: ViewModifier {
    let zone: TerminalListZone
    @Binding var state: TerminalDragState
    let drop: (TerminalDrag, TerminalDropTarget) -> Void
    @State private var height: CGFloat = 40

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            .onDrop(of: [UTType.plainText], delegate: TerminalListDropDelegate(zone: zone, height: height, state: $state, drop: drop))
    }
}

private struct TerminalListDragSource: ViewModifier {
    let drag: TerminalDrag
    let enabled: Bool
    @Binding var state: TerminalDragState

    func body(content: Content) -> some View {
        if enabled {
            content.onDrag {
                state.dragging = drag
                scheduleTerminalDragCleanup(isStillDragging: { state.dragging == drag }, clear: { state = TerminalDragState() })
                return NSItemProvider(object: "carrier-terminal-list" as NSString)
            }
        } else {
            content
        }
    }
}

extension View {
    /// A place of the list that takes a drag; `drop` runs once, at the drop.
    func terminalListDrop(
        _ zone: TerminalListZone, state: Binding<TerminalDragState>, drop: @escaping (TerminalDrag, TerminalDropTarget) -> Void
    ) -> some View {
        modifier(TerminalListDrop(zone: zone, state: state, drop: drop))
    }

    /// A row or header that can be dragged, unless its name is being typed.
    func terminalListDrag(_ drag: TerminalDrag, enabled: Bool = true, state: Binding<TerminalDragState>) -> some View {
        modifier(TerminalListDragSource(drag: drag, enabled: enabled, state: state))
    }

    /// The line where a drag would land before or after this row or header.
    func terminalDropLine(_ after: Bool?) -> some View {
        modifier(TerminalDropLine(after: after))
    }
}

private struct TerminalDropLine: ViewModifier {
    let after: Bool?
    @Environment(\.pieceTheme) private var theme

    func body(content: Content) -> some View {
        content.overlay(alignment: after == true ? .bottom : .top) {
            if after != nil { Capsule().fill(theme.accent).frame(height: 2).padding(.horizontal, SidebarMetrics.edge) }
        }
    }
}

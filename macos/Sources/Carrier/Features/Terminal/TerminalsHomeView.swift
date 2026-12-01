import CarrierCore
import CarrierUI
import SwiftUI

/// The centre when the Terminal row is selected: toolbar Search and New Terminal, the empty state when none are open, or the list
/// of standalone terminal instances. Mirrors `SessionsHomeView.swift`.
struct TerminalsHomeView: View {
    let store: CarrierTerminalStore
    let newTerminal: () -> Void
    let select: (UUID) -> Void
    let closeTerminal: (UUID) -> Void
    let closeGroup: (UUID) -> Void

    @State private var query: String?
    /// The group whose name is open for typing.
    @State private var renaming: UUID?
    /// The terminal whose name is open for typing here. It is this view's own: the sidebar beside it has its own, so two fields never open for one rename.
    @State private var renamingTerminal: UUID?
    /// The terminal or group whose Change Icon… picker is open.
    @State private var picking: TerminalIconTarget?
    @FocusState private var searching: Bool
    @FocusState private var listFocused: Bool
    /// The row the keyboard is on: a pinned terminal has two, so it is the row and not the terminal, and a split opened under a row is one of its own.
    @State private var highlighted: HomeRowID?
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @AppStorage(Preference.terminalListSize) private var size
    @AppStorage(Preference.terminalGroupStyle) private var groupStyle

    /// A row the keyboard can be on: a terminal's, or one of the splits opened under it (named by the row it is under, since a pinned terminal shows twice).
    private enum HomeRowID: Hashable {
        case terminal(TerminalRowID)
        case split(under: TerminalRowID, pane: UUID)
    }

    private var terminals: [StandaloneTerminalSummary] { store.standaloneTerminals() }

    var body: some View {
        terminalsContent(sections: store.sidebarSections(query: query ?? ""))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .toolbar { toolbar }
    }

    @ViewBuilder private func terminalsContent(sections: [TerminalSidebarSection]) -> some View {
        let shown = sections.displayedTerminals
        let queried = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        if terminals.isEmpty {
            EmptyStateView(
                state: .noTerminals,
                action: (Copy.terminalNewSession(), newTerminal),
                actionIcon: .plus,
                actionStyle: .accentGlass
            )
            .inPageScroll()
        } else if shown.isEmpty {
            EmptyStateView(
                state: .noResults,
                action: (Copy.terminalClearSearch(), { query = nil })
            )
            .inPageScroll()
        } else {
            // the keyboard walks the rows that are shown, so a folded group is skipped
            let ids: [HomeRowID] = sections.filter { $0.group?.collapsed != true || queried }.flatMap(\.rows).flatMap { row in
                [HomeRowID.terminal(row.id)] + (expanded.contains(row.summary.id) ? row.summary.panes.map { .split(under: row.id, pane: $0.id) } : [])
            }
            let actions = TerminalListActions(
                store: store, select: select, closeTerminal: closeTerminal, closeGroup: closeGroup, rename: { renaming = $0 }, renameTerminal: { renamingTerminal = $0 },
                pickIcon: { picking = $0 }
            )
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        ForEach(sections) { section in
                            if let label = section.label { TerminalSectionLabel(label: label) }
                            TerminalGroupBox(group: section.group, style: groupStyle, open: queried || section.group?.collapsed == false) {
                                if let group = section.group {
                                    TerminalGroupHeader(
                                        group: group, count: section.count, expanded: queried || group.collapsed == false, canFold: queried == false,
                                        editing: renaming == group.id, size: size, style: groupStyle,
                                        toggle: { store.setGroupCollapsed(group.id, group.collapsed == false) },
                                        beginRename: { renaming = group.id },
                                        rename: { store.renameGroup(group.id, to: $0) },
                                        endRename: { renaming = nil },
                                        add: { actions.newTerminal(in: group) },
                                        perform: { actions.perform($0, on: group) }
                                    )
                                    .terminalIconPopover(.group(group.id), picking: $picking, store: store)
                                }
                            } rows: {
                                if section.group == nil || queried || section.group?.collapsed == false {
                                    ForEach(section.rows) { terminalRows($0, actions) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Tokens.Space.s12)
                    .padding(.vertical, Tokens.Space.s8)
                }
                .focusable()
                .focused($listFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { move(1, in: ids, proxy) }
                .onKeyPress(.upArrow) { move(-1, in: ids, proxy) }
                .onAppear { listFocused = true }
                .onKeyPress(.return) {
                    guard let highlighted, ids.contains(highlighted) else { return .ignored }
                    switch highlighted {
                    case .terminal(let row): select(row.terminal)
                    case .split(let row, let pane):
                        store.selectPane(pane)
                        select(row.terminal)
                    }
                    return .handled
                }
                .onKeyPress(keys: [.delete]) { press in
                    guard press.modifiers.contains(.command),
                          case .terminal(let row)? = highlighted, ids.contains(.terminal(row))
                    else { return .ignored }
                    closeTerminal(row.terminal)
                    return .handled
                }
            }
        }
    }

    @ViewBuilder private func terminalRows(_ row: TerminalSidebarRow, _ actions: TerminalListActions) -> some View {
        let summary = row.summary
        let open = expanded.contains(summary.id)
        TerminalHomeRow(
            summary: summary,
            size: size,
            look: store.look(of: summary.id),
            process: store.process,
            status: store.status,
            expanded: open,
            toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
            pinned: store.sidebar.isPinned(summary.id),
            // a pinned terminal is typed in its row under Pinned, so its other row never shows a second field
            editing: renamingTerminal == summary.id && (row.id.place == .pinned) == store.sidebar.isPinned(summary.id),
            rename: { store.renameTerminal(summary.id, to: $0) },
            endRename: { renamingTerminal = nil },
            highlighted: highlighted == .terminal(row.id) && listFocused,
            open: { select(summary.id) },
            menu: terminalMenu(terminal: summary.id, layout: store.sidebar),
            perform: { actions.perform($0, on: summary) },
            close: { closeTerminal(summary.id) }
        )
        .id(HomeRowID.terminal(row.id))
        .terminalIconPopover(.terminal(summary.id), picking: $picking, store: store)
        if open {
            ForEach(summary.panes) { pane in
                let id = HomeRowID.split(under: row.id, pane: pane.id)
                let active = highlighted == id && listFocused
                Button {
                    store.selectPane(pane.id)
                    select(summary.id)
                } label: {
                    TerminalSplitFace(
                        pane: pane, size: size, processes: store.process,
                        tooltip: { TerminalTooltipFacts(pane: pane, status: store.status, process: store.process) })
                        .padding(.leading, TerminalSplitFace.indent(size))
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(active ? Color.primary.opacity(0.07) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .id(id)
            }
        }
    }

    private func move(_ step: Int, in ids: [HomeRowID], _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard ids.isEmpty == false else { return .ignored }
        let current = highlighted.flatMap(ids.firstIndex(of:))
        let next = current.map { min(max($0 + step, 0), ids.count - 1) } ?? (step > 0 ? 0 : ids.count - 1)
        highlighted = ids[next]
        proxy.scrollTo(ids[next])
        return .handled
    }

    /// Search pill when terminals exist, plus New Terminal on the right as the primary accent pill (mirroring `SessionsHomeView`).
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if terminals.isEmpty == false {
            ToolbarItem(placement: .primaryAction) {
                searchItem
                    .glassEffect(.regular, in: .capsule)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        ToolbarItem(placement: .primaryAction) {
            AccentGlassPillButton(title: Copy.terminalNewButton(), icon: .plus, action: newTerminal)
                .padding(.trailing, Tokens.Space.s10)
                .help(Copy.terminalNewHelp())
        }
        .sharedBackgroundVisibility(.hidden)
    }

    @ViewBuilder private var searchItem: some View {
        ToolbarSearchField(query: $query, placeholder: Copy.terminalSearch(), focused: $searching) {
            listFocused = true
        }
    }
}

private struct TerminalHomeRow: View {
    let summary: StandaloneTerminalSummary
    let size: TerminalListSize
    let look: TerminalLook
    let process: TerminalProcessModel
    let status: TerminalStatusModel
    let expanded: Bool
    let toggle: () -> Void
    let pinned: Bool
    let editing: Bool
    let rename: (String) -> Void
    let endRename: () -> Void
    let highlighted: Bool
    let open: () -> Void
    let menu: [[TerminalMenuItem]]
    let perform: (TerminalMenuAction) -> Void
    let close: () -> Void
    @State private var hovered = false

    var body: some View {
        let active = hovered || highlighted
        TerminalRowFace(summary: summary, size: size, look: look, status: status, process: process, expanded: expanded, toggle: toggle, highlighted: highlighted,
                         showsCounts: true, closeName: Copy.terminalCloseNamed(title: summary.title()),
                         pinned: pinned, editing: editing, rename: rename, endRename: endRename, close: close, menu: menu, perform: perform)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(active ? Color.primary.opacity(0.07) : .clear))
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .simultaneousGesture(TapGesture(count: 2).onEnded { perform(.renameTerminal) })
            .onMiddleClick(perform: close)
            .onHover { hovered = $0 }
            .contextMenu { TerminalMenuContent(sections: menu, perform: perform) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Copy.terminalOpen(), open)
            .accessibilityAction(named: Copy.terminalNewTab()) { perform(.newTab) }
    }
}

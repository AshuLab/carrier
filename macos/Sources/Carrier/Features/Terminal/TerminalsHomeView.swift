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
    /// The terminal or group whose Change Icon & Color… picker is open.
    @State private var picking: TerminalIconTarget?
    @FocusState private var searching: Bool
    @FocusState private var listFocused: Bool
    /// The row the keyboard is on: a pinned terminal has two, so it is the row and not the terminal, and a split opened under a row is one of its own.
    @State private var highlighted: HomeRowID?
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @AppStorage(Preference.terminalListSize) private var size
    @AppStorage(Preference.terminalGroupStyle) private var groupStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A row the keyboard can be on: a terminal's, or one of the splits opened under it (named by the row it is under, since a pinned terminal shows twice).
    private enum HomeRowID: Hashable {
        /// A group's header, which Return and Space fold.
        case header(UUID)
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
            let actions = TerminalListActions(
                store: store, select: select, closeTerminal: closeTerminal, closeGroup: closeGroup, rename: { renaming = $0 }, renameTerminal: { renamingTerminal = $0 },
                pickIcon: { picking = $0 }
            )
            // the splits of a terminal are listed under it whatever its tabs, so every tab is open to the list's blocks
            let blocks = terminalListBlocks(
                sections, searching: queried, expanded: expanded, expandedTabs: Set(terminals.flatMap { $0.tabs.map(\.id) }))
            // the keyboard walks the rows that are shown, so a folded group is skipped
            let ids: [HomeRowID] = blocks.flatMap { block -> [HomeRowID] in
                let header = block.group.map { [HomeRowID.header($0.id)] } ?? []
                guard block.open else { return header }
                return header + block.lines.compactMap { line in
                    switch line.content {
                    case .row(let row, _): .terminal(row.id)
                    case .split(let pane, _, _, _, let under): .split(under: under, pane: pane.id)
                    case .tab: nil
                    }
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    // the same blocks and movement as the sidebar's list: a group is one box and folding closes its rows over their own height
                    VStack(alignment: .leading, spacing: Tokens.Space.none) {
                        ForEach(blocks) { block in
                            TerminalBlockBox(block: block, style: groupStyle, reduceMotion: reduceMotion) { group in
                                TerminalGroupHeader(
                                    group: group, count: block.count, expanded: queried || group.collapsed == false, canFold: queried == false,
                                    editing: renaming == group.id, size: size, style: groupStyle,
                                    highlighted: highlighted == .header(group.id) && listFocused,
                                    toggle: { store.setGroupCollapsed(group.id, group.collapsed == false) },
                                    beginRename: { renaming = group.id },
                                    rename: { store.renameGroup(group.id, to: $0) },
                                    endRename: { renaming = nil },
                                    add: { actions.newTerminal(in: group) },
                                    perform: { actions.perform($0, on: group) }
                                )
                                .id(HomeRowID.header(group.id))
                                .terminalIconPopover(.group(group.id), picking: $picking, store: store)
                            } rows: {
                                VStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                                    ForEach(block.lines) { line in
                                        lineView(line, actions: actions).transition(Self.lineTransition(reduceMotion))
                                    }
                                }
                                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: block.lines.map(\.id))
                            }
                            .transition(Self.lineTransition(reduceMotion))
                        }
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: blocks.map(\.id))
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
                    case .header(let group): foldHeader(group, searching: queried)
                    case .terminal(let row): select(row.terminal)
                    case .split(let row, let pane):
                        store.selectPane(pane)
                        select(row.terminal)
                    }
                    return .handled
                }
                .onKeyPress(.space) {
                    guard case .header(let group)? = highlighted, ids.contains(.header(group)) else { return .ignored }
                    foldHeader(group, searching: queried)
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

    /// How a terminal, a split or a block comes in and goes out: the Sessions list's.
    private static func lineTransition(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .reveal, removal: .collapse.combined(with: .opacity.animation(.easeOut(duration: 0.08))))
    }

    @ViewBuilder private func lineView(_ line: TerminalListLine, actions: TerminalListActions) -> some View {
        switch line.content {
        case .row(let row, _): terminalRow(row, actions)
        case .split(let pane, _, let summary, _, let under): splitRow(pane, of: summary, under: under)
        case .tab: EmptyView()
        }
    }

    private func terminalRow(_ row: TerminalSidebarRow, _ actions: TerminalListActions) -> some View {
        let summary = row.summary
        let open = expanded.contains(summary.id)
        return TerminalHomeRow(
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
            menu: { terminalMenu(terminal: summary.id, layout: store.sidebar) },
            perform: { actions.perform($0, on: summary) },
            close: { closeTerminal(summary.id) }
        )
        .id(HomeRowID.terminal(row.id))
        .terminalIconPopover(.terminal(summary.id), picking: $picking, store: store)
    }

    private func splitRow(_ pane: TerminalPane, of summary: StandaloneTerminalSummary, under row: TerminalRowID) -> some View {
        let id = HomeRowID.split(under: row, pane: pane.id)
        let active = highlighted == id && listFocused
        return Button {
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

    /// Return and Space on a header fold or unfold its group (a search has every group open, so there is nothing to fold).
    private func foldHeader(_ id: UUID, searching: Bool) {
        guard searching == false, let group = store.sidebar.groups.first(where: { $0.id == id }) else { return }
        store.setGroupCollapsed(id, group.collapsed == false)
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
    let menu: () -> [[TerminalMenuItem]]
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
            .nativeContextMenu(enabled: editing == false) { nativeTerminalMenu(menu(), perform: perform) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Copy.terminalOpen(), open)
            .accessibilityAction(named: Copy.terminalNewTab()) { perform(.newTab) }
    }
}

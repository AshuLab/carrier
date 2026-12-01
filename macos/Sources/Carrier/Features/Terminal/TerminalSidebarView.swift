import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Terminal section in the sidebar and, while `open`, the standalone terminal instances under it (or its empty block).
/// Mirrors `SessionsRows` in `SessionsSidebarView.swift`. The terminals are listed in `store.sidebarSections`: the ones in no group, then each group.
struct TerminalRows: View {
    let store: CarrierTerminalStore
    @Binding var selection: Selection
    let selected: Bool
    /// Chooses Terminal, which unfolds it.
    let select: () -> Void
    @Binding var open: Bool
    /// Drawn as the section header of the scroll it is in, so its row stays at the top while the list moves under it.
    var pinHeader = false
    /// The last ⌘F: when it asks for Terminal, the search field opens and takes the keyboard.
    let searchRequest: SearchRequest?
    let newTerminal: () -> Void
    let closeTerminal: (UUID) -> Void
    let closeGroup: (UUID) -> Void
    @State private var query: String?
    /// The group whose name is open for typing.
    @State private var renaming: UUID?
    /// The terminal or group whose Change Icon… picker is open.
    @State private var picking: TerminalIconTarget?
    /// The terminals opened on their tabs (or, with one tab, on their splits), and the tabs opened on their splits.
    @State private var expanded: Set<UUID> = []
    @State private var expandedTabs: Set<UUID> = []
    /// The tab or split whose name is open for typing.
    @State private var renamingSub: UUID?
    /// Several terminals chosen with ⌘-click or Shift-click (empty while one is chosen); `anchor` is where a Shift-click extends from.
    @State private var picked: Set<UUID> = []
    @State private var anchor: UUID?
    @State private var drag = TerminalDragState()
    @FocusState private var searching: Bool
    @AppStorage(Preference.terminalListSize) private var size
    @AppStorage(Preference.terminalGroupStyle) private var groupStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var terminalCount: Int { store.standaloneTerminals().count }

    private func openSearch() {
        guard terminalCount > 0 else { return }
        open = true
        if query == nil { query = "" }
        searching = true
    }

    var body: some View {
        if pinHeader {
            // the open section's row stays at the top of the scroll while its list moves under it
            Section { list } header: { header.pinnedSectionHeader() }
        } else {
            header
            list
        }
    }

    @ViewBuilder private var header: some View {
        SidebarSectionRow(
            title: Copy.terminalSection(),
            icon: .terminal,
            selected: selected,
            keepActions: query != nil,
            action: select,
            actions: {
                if terminalCount > 0 {
                    Text("\(terminalCount)")
                        .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Tokens.Space.s6)
                        .padding(.vertical, Tokens.Space.s1)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        .accessibilityLabel(Copy.terminalCount(count: terminalCount))
                }
            },
            hoverActions: {
                IconButton(
                    icon: .search,
                    name: Copy.terminalSearch(),
                    enabled: terminalCount > 0,
                    why: Copy.terminalSearchNone(),
                    shortcut: "⌘F",
                    pressed: query != nil
                ) {
                    if query == nil { openSearch() } else { query = nil }
                }
                addMenu
            }
        )
        .help(Copy.terminalSection())
        .onChange(of: open) { if open == false { query = nil } }
        .onChange(of: searchRequest) { if searchRequest?.section == .terminal { openSearch() } }
        // F2 asks for a name to type: the section opens so the field is there (the list is rebuilt in the open slot, so the ask must survive a mount)
        .onChange(of: store.renamingTerminal) { if store.renamingTerminal != nil { open = true } }
    }

    /// The `+`: a new terminal, a new group (which opens with its name for typing), a group from a template, or a template deleted.
    private var addMenu: some View {
        Menu {
            TerminalMenuContent(sections: terminalAddMenu(templates: store.sidebar.templates), perform: add)
        } label: {
            Glyph(.plus, size: 14).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(HoverFillButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Copy.terminalAddHelp())
        .accessibilityLabel(Copy.terminalAddHelp())
    }

    private func add(_ action: TerminalMenuAction) {
        switch action {
        case .newTerminal: newTerminal()
        case .newGroup:
            renaming = store.createGroup()
            open = true
        case .startTemplate(let id): start(id)
        case .deleteTemplate(let id): store.deleteTemplate(id)
        default: break
        }
    }

    /// Asks once, saying how many terminals open and that their commands run, then starts the template and shows its first terminal; on no nothing is made.
    private func start(_ id: UUID) {
        guard let template = store.sidebar.templates.first(where: { $0.id == id }),
              ask(terminalTemplateStartQuestion(template), destructive: false),
              let first = store.startTemplate(id)
        else { return }
        open = true
        selection = .terminal(id: first)
    }

    @ViewBuilder private var list: some View {
        if open {
            let sections = store.sidebarSections(query: query ?? "")
            let queried = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            let actions = TerminalListActions(
                store: store, select: { selection = .terminal(id: $0) }, closeTerminal: closeTerminal, closeGroup: closeGroup,
                rename: { renaming = $0 }, renameTerminal: { store.renamingTerminal = $0 }, pickIcon: { picking = $0 }
            )
            // the terminals that are shown, once each, which Shift-click and a drag of several walk
            let order = sections.shownTerminals(searching: queried)
            let blocks = terminalListBlocks(sections, searching: queried, expanded: expanded, expandedTabs: expandedTabs)
            LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                if query != nil {
                    SidebarSearchField(
                        placeholder: Copy.terminalSearch(),
                        text: Binding(get: { query ?? "" }, set: { query = $0 }),
                        focus: $searching,
                        close: { query = nil }
                    )
                }
                switch SidebarListState(shown: sections.displayedTerminals.count, of: terminalCount, query: query ?? "") {
                case .empty:
                    let empty = EmptyState.noTerminals
                    SidebarEmptyBlock(icon: empty.icon, title: empty.title(), line: empty.line()) {
                        // the pill of the title bar's New Terminal
                        AccentGlassPillButton(title: Copy.terminalNewButton(), icon: .plus, action: newTerminal)
                            .help(Copy.terminalNewSessionHelp())
                    }
                case .noMatch(let typed):
                    SidebarNoResults(query: typed, clear: { query = "" })
                case .rows:
                    EmptyView()
                }
                // A group is one block: its header and its rows in one box. Folding does not take the rows out, which would leave a ghost of their old
                // size for the blocks under them to slide over: it closes them over their own height (`TerminalRowsFold`), and everything under follows
                // that layout in the same movement. A terminal or a block that comes or goes does so with the transitions of the Sessions list.
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    ForEach(blocks) { block in
                        blockView(block, actions: actions, queried: queried, order: order)
                            .transition(Self.lineTransition(reduceMotion))
                    }
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: blocks.map(\.id))
            }
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.accentColor.opacity(drag.target == .outside ? 0.1 : 0)))
            .terminalListDrop(.list, state: $drag, drop: drop)
            .transition(reduceMotion ? .opacity : .reveal)
        }
    }

    /// How a terminal, a tab, a split or a block comes in and goes out: in, it opens over its own height; out, it is gone at once and gives its height back, so
    /// the ones under it close the gap without passing over it.
    private static func lineTransition(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .reveal, removal: .collapse.combined(with: .opacity.animation(.easeOut(duration: 0.08))))
    }

    @ViewBuilder private func blockView(_ block: TerminalListBlock, actions: TerminalListActions, queried: Bool, order: [UUID]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if let label = block.label { TerminalSectionLabel(label: label) }
            if let group = block.group {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    groupHeader(group, count: block.count, actions: actions, queried: queried)
                    TerminalRowsFold(open: block.open, reduceMotion: reduceMotion) {
                        rows(of: block, actions: actions, order: order)
                            .padding(.bottom, groupStyle == .box ? Tokens.Space.s4 : Tokens.Space.none)
                    }
                }
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(group.projectColor.color.opacity(groupStyle == .box ? 0.16 : 0)))
                // the gap above a group is outside its box
                .padding(.top, SidebarMetrics.groupTop)
            } else {
                rows(of: block, actions: actions, order: order)
            }
        }
        .padding(.bottom, SidebarMetrics.rowGap)
    }

    private func rows(of block: TerminalListBlock, actions: TerminalListActions, order: [UUID]) -> some View {
        VStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
            ForEach(block.lines) { line in
                lineView(line, actions: actions, order: order).transition(Self.lineTransition(reduceMotion))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: block.lines.map(\.id))
    }

    private func groupHeader(_ group: TerminalGroup, count: Int, actions: TerminalListActions, queried: Bool) -> some View {
        let target = drag.target
        return TerminalGroupHeader(
            group: group, count: count, expanded: queried || group.collapsed == false, canFold: queried == false,
            editing: renaming == group.id, size: size, style: groupStyle,
            dropping: target == .group(group.id),
            toggle: { store.setGroupCollapsed(group.id, group.collapsed == false) },
            beginRename: { renaming = group.id },
            rename: { store.renameGroup(group.id, to: $0) },
            endRename: { renaming = nil },
            add: { actions.newTerminal(in: group) },
            perform: { actions.perform($0, on: group) }
        )
        .terminalDropLine(target.flatMap { if case .groupEdge(group.id, let after) = $0 { after } else { nil } })
        .terminalListDrag(.group(group.id), enabled: renaming != group.id, state: $drag)
        .terminalListDrop(.header(group: group.id), state: $drag, drop: drop)
        .terminalIconPopover(.group(group.id), picking: $picking, store: store)
    }

    @ViewBuilder private func lineView(_ line: TerminalListLine, actions: TerminalListActions, order: [UUID]) -> some View {
        switch line.content {
        case .row(let row, let grouped):
            self.row(row, grouped: grouped, actions, order: order)
        case .tab(let tab, let summary):
            tabRow(tab, of: summary)
        case .split(let pane, let tab, let summary, let depth):
            splitRow(pane, of: summary, in: tab, chosen: selection == .terminal(id: summary.id), depth: CGFloat(depth))
        }
    }

    @ViewBuilder private func row(_ row: TerminalSidebarRow, grouped: Bool, _ actions: TerminalListActions, order: [UUID]) -> some View {
        let summary = row.summary
        let open = expanded.contains(summary.id)
        let chosen = selection == .terminal(id: summary.id)
        let ids = picked.contains(summary.id) ? order.filter(picked.contains) : [summary.id]
        // a pinned terminal is typed in its row under Pinned, so its other row never shows a second field
        let editing = store.renamingTerminal == summary.id && (row.id.place == .pinned) == store.sidebar.isPinned(summary.id)
        let line: Bool? = if case .row(summary.id, let after) = drag.target, row.id.place == .body { after } else { nil }
        TerminalRowFace(
            summary: summary, size: size, look: store.look(of: summary.id), status: store.status, process: store.process, expanded: open,
            toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
            pinned: store.sidebar.isPinned(summary.id), editing: editing,
            rename: { store.renameTerminal(summary.id, to: $0) }, endRename: { store.renamingTerminal = nil },
            dragging: drag.dragging != nil,
            close: { closeTerminal(summary.id) },
            menu: terminalMenu(terminal: summary.id, layout: store.sidebar, selection: ids),
            perform: { actions.perform($0, on: summary, among: ids) }
        )
        // an open terminal marks its active split, so it is the split's row that is selected
        .selectableSidebarRow(selected: picked.contains(summary.id) || (picked.isEmpty && chosen && open == false)) {
            click(summary.id, order: order)
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { store.renamingTerminal = summary.id })
        .terminalDropLine(line)
        .terminalListDrag(.terminals(ids), enabled: editing == false, state: $drag)
        .terminalListDrop(
            row.id.place == .pinned ? .pinnedRow : .row(terminal: summary.id, grouped: grouped), state: $drag, drop: drop
        )
        .terminalIconPopover(.terminal(summary.id), picking: $picking, store: store)
        .onMiddleClick {
            closeTerminal(summary.id)
        }
        .contextMenu {
            TerminalMenuContent(sections: terminalMenu(terminal: summary.id, layout: store.sidebar, selection: ids)) {
                actions.perform($0, on: summary, among: ids)
            }
        }
    }

    /// A tab of a terminal that has several; its splits are the lines under it while it is open. The open tab and split are the selected row.
    private func tabRow(_ tab: TerminalTab, of summary: StandaloneTerminalSummary) -> some View {
        let tabOpen = expandedTabs.contains(tab.id)
        let chosen = selection == .terminal(id: summary.id)
        return TerminalTabFace(
            tab: tab, size: size, processes: store.process, expanded: tabOpen,
            toggle: { if tabOpen { expandedTabs.remove(tab.id) } else { expandedTabs.insert(tab.id) } },
            editing: renamingSub == tab.id,
            rename: { store.renameTab(tab.id, customTitle: TerminalSidebarLayout.cleaned($0)) }, endRename: { renamingSub = nil },
            close: { closeTab(tab.id) }
        )
        .selectableSidebarRow(selected: chosen && tab.id == summary.activeTab.id && (tabOpen == false || tab.paneCount == 1)) {
            store.selectTab(tab.id, for: .terminal(summary.id))
            selection = .terminal(id: summary.id)
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { renamingSub = tab.id })
        .onMiddleClick { closeTab(tab.id) }
        .contextMenu {
            TerminalMenuContent(sections: terminalTabMenu()) { action in
                switch action {
                case .renameTerminal: renamingSub = tab.id
                case .close: closeTab(tab.id)
                default: break
                }
            }
        }
        .padding(.leading, TerminalSplitFace.indent(size))
    }

    private func splitRow(_ pane: TerminalPane, of summary: StandaloneTerminalSummary, in tab: TerminalTab, chosen: Bool, depth: CGFloat) -> some View {
        TerminalSplitFace(
            pane: pane, size: size, processes: store.process,
            tooltip: { TerminalTooltipFacts(pane: pane, status: store.status, process: store.process) },
            dragging: drag.dragging != nil, editing: renamingSub == pane.id,
            rename: { store.renamePane(pane.id, customTitle: TerminalSidebarLayout.cleaned($0)) }, endRename: { renamingSub = nil },
            close: { closePane(pane.id) }
        )
        .selectableSidebarRow(selected: chosen && tab.id == summary.activeTab.id && pane.id == tab.activePaneId) {
            store.selectPane(pane.id)
            selection = .terminal(id: summary.id)
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { renamingSub = pane.id })
        .onMiddleClick { closePane(pane.id) }
        .contextMenu {
            TerminalMenuContent(sections: terminalPaneMenu()) { action in
                switch action {
                case .renameTerminal: renamingSub = pane.id
                case .duplicate:
                    if store.duplicatePane(pane.id) != nil { selection = .terminal(id: summary.id) }
                case .close: closePane(pane.id)
                default: break
                }
            }
        }
        .padding(.leading, TerminalSplitFace.indent(size) * depth)
    }

    // closing asks first when a program is running in what closes, like the tab strip and the pane header do
    private func closeTab(_ id: UUID) { Task { _ = await store.closeTab(id: id) } }
    private func closePane(_ id: UUID) { Task { _ = await store.closePane(id: id) } }

    /// A click chooses the terminal; with ⌘ it adds to or leaves the chosen ones, and with Shift it takes the rows between the last one chosen and this.
    private func click(_ id: UUID, order: [UUID]) {
        let flags = NSEvent.modifierFlags
        let current: UUID? = if case .terminal(let chosen) = selection { chosen } else { nil }
        if flags.contains(.shift), let from = anchor ?? current, let a = order.firstIndex(of: from), let b = order.firstIndex(of: id) {
            picked = Set(order[min(a, b)...max(a, b)])
        } else if flags.contains(.command) {
            var next = picked.isEmpty ? Set(current.map { [$0] } ?? []) : picked
            if next.contains(id) { next.remove(id) } else { next.insert(id) }
            picked = next
            anchor = id
        } else {
            picked = []
            anchor = id
            selection = .terminal(id: id)
        }
        if picked.count < 2 { picked = [] }
    }

    /// The one write of a drag, at the drop: into a group (at the row dropped on, if any), out of it, or a group before another.
    private func drop(_ dragged: TerminalDrag, _ target: TerminalDropTarget) {
        switch (dragged, target) {
        case (.terminals(let ids), .group(let group)):
            store.move(terminals: ids, toGroup: group)
            if store.sidebar.groups.first(where: { $0.id == group })?.collapsed == true { store.setGroupCollapsed(group, false) }
        case (.terminals(let ids), .row(let terminal, let after)):
            guard let group = store.sidebar.groupId(of: terminal) else { return }
            let others = store.groupMembers(group).filter { ids.contains($0) == false }
            guard let index = others.firstIndex(of: terminal) else { return }
            store.move(terminals: ids, toGroup: group, at: index + (after ? 1 : 0))
        case (.terminals(let ids), .outside):
            store.move(terminals: ids, toGroup: nil)
        case (.group(let id), .groupEdge(let other, let after)):
            let groups = store.sidebar.groups.map(\.id)
            let following = after ? groups.firstIndex(of: other).flatMap { groups.indices.contains($0 + 1) ? groups[$0 + 1] : nil } : other
            store.moveGroup(id, before: following)
        default:
            break
        }
        picked = []
    }
}

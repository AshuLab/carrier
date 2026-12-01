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
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @FocusState private var searching: Bool
    @AppStorage(Preference.terminalListSize) private var size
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
    }

    /// The `+`: a new terminal or a new group, which opens with its name for typing.
    private var addMenu: some View {
        Menu {
            Button(action: newTerminal) { Label(Copy.terminalNewButton(), systemIcon: .terminal).labelStyle(.titleAndIcon) }
            Button { renaming = store.createGroup(); open = true } label: { Label(Copy.terminalGroupNew(), systemIcon: .folderPlus).labelStyle(.titleAndIcon) }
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

    @ViewBuilder private var list: some View {
        if open {
            let sections = store.sidebarSections(query: query ?? "")
            let queried = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            let actions = TerminalListActions(
                store: store, select: { selection = .terminal(id: $0) }, closeTerminal: closeTerminal, closeGroup: closeGroup,
                rename: { renaming = $0 }, pickIcon: { picking = $0 }
            )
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
                ForEach(sections) { section in
                    if let group = section.group {
                        TerminalGroupHeader(
                            group: group, count: section.count, pills: store.status.pills(of: section.terminals), expanded: queried || group.collapsed == false, canFold: queried == false,
                            editing: renaming == group.id,
                            toggle: { store.setGroupCollapsed(group.id, group.collapsed == false) },
                            beginRename: { renaming = group.id },
                            rename: { store.renameGroup(group.id, to: $0) },
                            endRename: { renaming = nil },
                            perform: { actions.perform($0, on: group) }
                        )
                        .terminalIconPopover(.group(group.id), picking: $picking, store: store)
                    }
                    if section.group == nil || queried || section.group?.collapsed == false {
                        ForEach(section.terminals) { summary in row(summary, actions) }
                    }
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: sections.displayedTerminals.map(\.id))
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: store.sidebar.groups.map(\.collapsed))
            .transition(reduceMotion ? .opacity : .reveal)
        }
    }

    @ViewBuilder private func row(_ summary: StandaloneTerminalSummary, _ actions: TerminalListActions) -> some View {
        let open = expanded.contains(summary.id)
        let chosen = selection == .terminal(id: summary.id)
        TerminalRowFace(
            summary: summary, size: size, look: store.look(of: summary.id), git: store.git, status: store.status, expanded: open,
            toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
            close: { closeTerminal(summary.id) }
        )
        // an open terminal marks its active split, so it is the split's row that is selected
        .selectableSidebarRow(selected: chosen && open == false) {
            selection = .terminal(id: summary.id)
        }
        .terminalIconPopover(.terminal(summary.id), picking: $picking, store: store)
        .onMiddleClick {
            closeTerminal(summary.id)
        }
        .contextMenu {
            TerminalMenuContent(sections: terminalMenu(terminal: summary.id, layout: store.sidebar, marksUnread: store.status.canMarkUnread(summary.id))) { actions.perform($0, on: summary) }
        }
        if open {
            ForEach(summary.panes) { pane in
                TerminalSplitFace(pane: pane, size: size)
                    .selectableSidebarRow(selected: chosen && pane.id == summary.activeTab.activePaneId) {
                        store.selectPane(pane.id)
                        selection = .terminal(id: summary.id)
                    }
                    .padding(.leading, TerminalSplitFace.indent(size))
            }
        }
    }
}

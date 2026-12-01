import CarrierCore
import CarrierUI
import SwiftUI

/// The Terminal section in the sidebar and, while `open`, the standalone terminal instances under it (or its empty block).
/// Mirrors `SessionsRows` in `SessionsSidebarView.swift`.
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
    @State private var query: String?
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @FocusState private var searching: Bool
    @AppStorage(Preference.terminalListSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var terminals: [StandaloneTerminalSummary] { store.standaloneTerminals() }

    private func openSearch() {
        guard terminals.isEmpty == false else { return }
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
                if terminals.isEmpty == false {
                    Text("\(terminals.count)")
                        .sidebarFont(.detail, weight: .semibold).monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Tokens.Space.s6)
                        .padding(.vertical, Tokens.Space.s1)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        .accessibilityLabel(Copy.terminalCount(count: terminals.count))
                }
            },
            hoverActions: {
                IconButton(
                    icon: .search,
                    name: Copy.terminalSearch(),
                    enabled: terminals.isEmpty == false,
                    why: Copy.terminalSearchNone(),
                    shortcut: "⌘F",
                    pressed: query != nil
                ) {
                    if query == nil { openSearch() } else { query = nil }
                }
                IconButton(icon: .plus, name: Copy.terminalNewHelp(), action: newTerminal)
            }
        )
        .help(Copy.terminalSection())
        .onChange(of: open) { if open == false { query = nil } }
        .onChange(of: searchRequest) { if searchRequest?.section == .terminal { openSearch() } }
    }

    @ViewBuilder private var list: some View {
        if open {
            let shownTerminals = filteredStandaloneTerminals(terminals, query: query ?? "")
            LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                if query != nil {
                    SidebarSearchField(
                        placeholder: Copy.terminalSearch(),
                        text: Binding(get: { query ?? "" }, set: { query = $0 }),
                        focus: $searching,
                        close: { query = nil }
                    )
                }
                switch SidebarListState(shown: shownTerminals.count, of: terminals.count, query: query ?? "") {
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
                ForEach(shownTerminals) { summary in
                    let open = expanded.contains(summary.id)
                    let chosen = selection == .terminal(id: summary.id)
                    TerminalRowFace(
                        summary: summary, size: size, git: store.git, expanded: open,
                        toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
                        close: { closeTerminal(summary.id) }
                    )
                    // an open terminal marks its active split, so it is the split's row that is selected
                    .selectableSidebarRow(selected: chosen && open == false) {
                        selection = .terminal(id: summary.id)
                    }
                    .onMiddleClick {
                        closeTerminal(summary.id)
                    }
                    .contextMenu {
                        Button {
                            selection = .terminal(id: summary.id)
                        } label: {
                            Label(Copy.terminalOpen(), systemIcon: .terminal).labelStyle(.titleAndIcon)
                        }
                        Button {
                            _ = store.openTab(for: .terminal(summary.id), workingDirectory: summary.workingDirectory)
                            selection = .terminal(id: summary.id)
                        } label: {
                            Label(Copy.terminalNewTab(), systemIcon: .copyPlus).labelStyle(.titleAndIcon)
                        }
                        Divider()
                        Button(role: .destructive) {
                            closeTerminal(summary.id)
                        } label: {
                            Label(Copy.terminalClose(), systemIcon: .close).labelStyle(.titleAndIcon)
                        }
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
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: shownTerminals.map(\.id))
            .transition(reduceMotion ? .opacity : .reveal)
        }
    }
}

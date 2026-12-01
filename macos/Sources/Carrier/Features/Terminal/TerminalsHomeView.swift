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
    /// The terminal or group whose Change Icon… picker is open.
    @State private var picking: TerminalIconTarget?
    @FocusState private var searching: Bool
    @FocusState private var listFocused: Bool
    @State private var highlighted: UUID?
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @AppStorage(Preference.terminalListSize) private var size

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
            let ids = sections.filter { $0.group == nil || queried || $0.group?.collapsed == false }.flatMap(\.terminals).map(\.id)
            let actions = TerminalListActions(
                store: store, select: select, closeTerminal: closeTerminal, closeGroup: closeGroup, rename: { renaming = $0 },
                pickIcon: { picking = $0 }
            )
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Tokens.Space.s2) {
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
                                ForEach(section.terminals) { summary in terminalRows(summary, actions) }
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
                    select(highlighted)
                    return .handled
                }
                .onKeyPress(keys: [.delete]) { press in
                    guard press.modifiers.contains(.command),
                          let highlighted, ids.contains(highlighted)
                    else { return .ignored }
                    closeTerminal(highlighted)
                    return .handled
                }
            }
        }
    }

    @ViewBuilder private func terminalRows(_ summary: StandaloneTerminalSummary, _ actions: TerminalListActions) -> some View {
        let open = expanded.contains(summary.id)
        TerminalHomeRow(
            summary: summary,
            size: size,
            look: store.look(of: summary.id),
            git: store.git,
            status: store.status,
            expanded: open,
            toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
            highlighted: highlighted == summary.id && listFocused,
            open: { select(summary.id) },
            menu: terminalMenu(terminal: summary.id, layout: store.sidebar, marksUnread: store.status.canMarkUnread(summary.id)),
            perform: { actions.perform($0, on: summary) },
            close: { closeTerminal(summary.id) }
        )
        .id(summary.id)
        .terminalIconPopover(.terminal(summary.id), picking: $picking, store: store)
        if open {
            ForEach(summary.panes) { pane in
                TerminalSplitFace(pane: pane, size: size)
                    .padding(.leading, TerminalSplitFace.indent(size))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        store.selectPane(pane.id)
                        select(summary.id)
                    }
            }
        }
    }

    private func move(_ step: Int, in ids: [UUID], _ proxy: ScrollViewProxy) -> KeyPress.Result {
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
    let git: TerminalGitModel
    let status: TerminalStatusModel
    let expanded: Bool
    let toggle: () -> Void
    let highlighted: Bool
    let open: () -> Void
    let menu: [[TerminalMenuItem]]
    let perform: (TerminalMenuAction) -> Void
    let close: () -> Void
    @State private var hovered = false

    var body: some View {
        let active = hovered || highlighted
        TerminalRowFace(summary: summary, size: size, look: look, git: git, status: status, expanded: expanded, toggle: toggle, highlighted: highlighted,
                         showsCounts: true, closeName: Copy.terminalCloseNamed(title: summary.title()), close: close)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(active ? Color.primary.opacity(0.07) : .clear))
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .onMiddleClick(perform: close)
            .onHover { hovered = $0 }
            .contextMenu { TerminalMenuContent(sections: menu, perform: perform) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Copy.terminalOpen(), open)
            .accessibilityAction(named: Copy.terminalNewTab()) { perform(.newTab) }
    }
}

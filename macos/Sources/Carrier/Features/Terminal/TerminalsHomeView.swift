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

    @State private var query: String?
    @FocusState private var searching: Bool
    @FocusState private var listFocused: Bool
    @State private var highlighted: UUID?
    /// The terminals opened on their splits.
    @State private var expanded: Set<UUID> = []
    @AppStorage(Preference.terminalListSize) private var size

    private var terminals: [StandaloneTerminalSummary] { store.standaloneTerminals() }

    var body: some View {
        let shown = filteredStandaloneTerminals(terminals, query: query ?? "")
        terminalsContent(terminals: shown)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .toolbar { toolbar }
    }

    @ViewBuilder private func terminalsContent(terminals shown: [StandaloneTerminalSummary]) -> some View {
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
            let ids = shown.map(\.id)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        ForEach(shown) { summary in
                            let open = expanded.contains(summary.id)
                            TerminalHomeRow(
                                summary: summary,
                                size: size,
                                git: store.git,
                                expanded: open,
                                toggle: { if open { expanded.remove(summary.id) } else { expanded.insert(summary.id) } },
                                highlighted: highlighted == summary.id && listFocused,
                                open: { select(summary.id) },
                                newTab: {
                                    _ = store.openTab(for: .terminal(summary.id), workingDirectory: summary.workingDirectory)
                                    select(summary.id)
                                },
                                close: { closeTerminal(summary.id) }
                            )
                            .id(summary.id)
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
    let git: TerminalGitModel
    let expanded: Bool
    let toggle: () -> Void
    let highlighted: Bool
    let open: () -> Void
    let newTab: () -> Void
    let close: () -> Void
    @State private var hovered = false

    var body: some View {
        let active = hovered || highlighted
        TerminalRowFace(summary: summary, size: size, git: git, expanded: expanded, toggle: toggle, highlighted: highlighted,
                         showsCounts: true, closeName: Copy.terminalCloseNamed(title: summary.title()), close: close)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(active ? Color.primary.opacity(0.07) : .clear))
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .onMiddleClick(perform: close)
            .onHover { hovered = $0 }
            .contextMenu {
                Button(action: open) {
                    Label(Copy.terminalOpen(), systemIcon: .terminal).labelStyle(.titleAndIcon)
                }
                Button(action: newTab) {
                    Label(Copy.terminalNewTab(), systemIcon: .copyPlus).labelStyle(.titleAndIcon)
                }
                Divider()
                Button(role: .destructive, action: close) {
                    Label(Copy.terminalClose(), systemIcon: .close).labelStyle(.titleAndIcon)
                }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Copy.terminalOpen(), open)
            .accessibilityAction(named: Copy.terminalNewTab(), newTab)
    }
}

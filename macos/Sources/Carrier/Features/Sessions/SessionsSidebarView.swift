import CarrierCore
import CarrierUI
import SwiftUI

/// The Sessions section and, while `open`, the sessions under it in the chosen order (or its empty state). Rows of the sidebar's
/// list: each session draws its own selection and the section is drawn and selected by its own row; the buttons in them do not select. The magnifier opens a search
/// field under the row.
struct SessionsRows: View {
    let sessions: Sessions
    @AppStorage(Preference.sidebarPinned) private var pinnedStored
    /// The order, shared with the Sessions home and remembered by the model.
    @Binding var sort: SessionSort
    @Binding var selection: Selection
    let selected: Bool
    /// Chooses Sessions, which unfolds it.
    let select: () -> Void
    @Binding var open: Bool
    /// Drawn as the section header of the scroll it is in, so its row stays at the top while the list moves under it.
    var pinHeader = false
    /// The last ⌘F: when it asks for Sessions, the search field opens and takes the keyboard.
    let searchRequest: SearchRequest?
    let newSession: () -> Void
    /// The + of a workspace: a new session in that folder.
    let newSessionIn: (String) -> Void
    @State private var sortOpen = false
    /// The search field's text while it is open, nil while it is closed; not remembered between launches.
    @State private var query: String?
    @FocusState private var searching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the pointer is over, by group: the header and each row of it. A group's + shows while the pointer is anywhere in the group; a set
    /// and not a flag, because leaving one row and entering the next arrive in either order.
    @State private var hovering: [String: Set<String>] = [:]
    /// Where each row is, for the one that is archived to fly from there (`SessionFlights`).
    @Environment(SessionFlights.self) private var flights: SessionFlights?

    private func track(_ group: String, _ id: String) -> (Bool) -> Void {
        { inside in
            if inside { hovering[group, default: []].insert(id) } else { hovering[group]?.remove(id) }
        }
    }

    private func openSearch() {
        // nothing to search while there are no open sessions
        guard sessions.open > 0 else { return }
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
        SidebarSectionRow(title: Copy.sidebarSessions(), icon: .messages, selected: selected, keepActions: sortOpen || query != nil, action: select, actions: {
            if sessions.open > 0 {
                Text("\(sessions.open)").sidebarFont(.detail, weight: .semibold).monospacedDigit().foregroundStyle(.secondary)
                    .padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s1)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    .accessibilityLabel(sessions.openLabel())
            }
        }, hoverActions: {
            IconButton(
                icon: .search, name: Copy.sessionsSearch(), enabled: sessions.open > 0, why: Copy.sessionsNoneToSearch(), shortcut: "⌘F",
                pressed: query != nil
            ) {
                if query == nil { openSearch() } else { query = nil }
            }
            IconButton(icon: .dots, name: Copy.sessionsSort()) { sortOpen.toggle() }
                .popover(isPresented: $sortOpen, arrowEdge: .bottom) {
                    ChoiceMenu(
                        title: Copy.sessionsSort(), options: SessionSort.allCases.map { ($0.menuTitle, $0) },
                        selection: $sort, close: { sortOpen = false }
                    )
                }
            IconButton(icon: .plus, name: Copy.sessionsNew(), action: newSession)
        })
        .help(Copy.sidebarSessionsHelp())
        // the field is only drawn while unfolded, so a query must not outlive it: the magnifier would look pressed with no field
        .onChange(of: open) { if open == false { query = nil } }
        .onChange(of: searchRequest) { if searchRequest?.section == .sessions { openSearch() } }
    }

    @ViewBuilder private var list: some View {
        if open {
            let groups = sessionGroups(sessions.rows, by: sort, query: query ?? "", pinned: pinnedKeys(pinnedStored), now: Date(), calendar: .current)
            let items = groups.flatMap { group in [ListItem.header(group)] + group.rows.map { ListItem.row($0, group: group.title) } }
            // one block, so the list slides open and shut (the animation is the sidebar's, on `open`)
            LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                if query != nil {
                    // not `Binding($query)`: its getter force-unwraps, and the field reads it once more after the query is nil
                    SidebarSearchField(
                        placeholder: Copy.sessionsSearch(), text: Binding(get: { query ?? "" }, set: { query = $0 }), focus: $searching,
                        close: { query = nil }
                    )
                }
                if let notice = sessionsHostNotice(missing: SessionsHostStarter.shared.missing) {
                    SidebarEmptyBlock(icon: .warning, title: notice.title, line: notice.line) { EmptyView() }
                }
                if SessionsHostStarter.shared.restartAdvised {
                    SidebarEmptyBlock(icon: .refresh, title: sessionsHostRestartNotice().title, line: sessionsHostRestartNotice().line) { EmptyView() }
                }
                switch SidebarListState(shown: groups.count, of: sessions.open, query: query ?? "") {
                case .empty where SessionsHostStarter.shared.missing.isEmpty:
                    let empty = EmptyState.noSessions
                    SidebarEmptyBlock(icon: empty.icon, title: empty.title(), line: empty.line()) {
                        // the pill of the title bar's New session
                        AccentGlassPillButton(title: Copy.sessionsNew(), icon: .plus, action: newSession).help(Copy.sessionsNew())
                    }
                case .noMatch(let typed): SidebarNoResults(query: typed, clear: { query = "" })
                case .rows, .empty: EmptyView()
                }
                // one flat list, so a session that changes group (working to needs you, an answer to unread) or moves up as it gets newer keeps its
                // identity and slides to its place, where nested lists would take it out of one group and put it into the other
                ForEach(items) { item in
                    switch item {
                    case .header(let group):
                        GroupHeader(
                            title: group.title, over: hovering[group.title]?.isEmpty == false, hover: track(group.title, "header"),
                            add: sort == .workspace && group.title != Copy.sessionGroupPinned() ? group.rows.first.map { row in { newSessionIn(row.base) } } : nil
                        )
                        .transition(reduceMotion ? .opacity : .reveal)
                    case .row(let row, let group):
                        SessionRowView(row: row, showsWorkspace: sort != .workspace, hoverActions: true, roomy: true)
                            .selectableSidebarRow(selected: selection == .session(row.key)) { selection = .session(row.key) }
                            .onHover(perform: track(group, row.key.stored))
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(SidebarSpace.name)) }) {
                                flights?.frames[row.key] = SessionFlights.Placed(frame: $0, showsWorkspace: sort != .workspace)
                            }
                            .onDisappear { flights?.frames[row.key] = nil }
                            // while its copy shrinks over it the row is not drawn
                            .opacity(flights?.flying.contains { $0.id == row.key } == true ? 0 : 1)
                            // a row that leaves (archived, put to sleep, filtered out) is gone at once and gives its height back, so the ones
                            // under it close the gap without passing over it; an archived one is held in the list while its copy shrinks, and
                            // then drawn flying to the Archive (`FlightsLayer`)
                            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .reveal, removal: .collapse.combined(with: .opacity.animation(.easeOut(duration: 0.08)))))
                    }
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: items.map(\.id))
            .transition(reduceMotion ? .opacity : .reveal)
        }
    }
}

/// A line of the sessions list: a group's title or one of its sessions, with an id of its own so each keeps its place in the animation.
private enum ListItem: Identifiable {
    case header(SessionGroup)
    case row(SessionRow, group: String)

    var id: String {
        switch self {
        case .header(let group): "header:\(group.title)"
        case .row(let row, _): "session:\(row.key.stored)"
        }
    }
}

extension SessionSort {
    var menuTitle: String {
        switch self {
        case .workspace: Copy.sessionSortByWorkspace()
        case .age: Copy.sessionSortByAge()
        case .status: Copy.sessionSortByState()
        }
    }
}

/// The title of a group of sessions, the same height in every order: a workspace's also has a + that shows while the pointer is over the
/// group (`over`: its header or any of its sessions) and starts a session in it (`add`; the other orders have none, and the room stays).
private struct GroupHeader: View {
    let title: String
    let over: Bool
    let hover: (Bool) -> Void
    let add: (() -> Void)?

    var body: some View {
        HStack {
            Text(title).sidebarFont(.group).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 0)
            if let add {
                // it hides a moment late: the pointer crossing the gap between two rows, or on its way to the button, does not blink it
                IconButton(icon: .plus, name: Copy.sessionsNewIn(workspace: title), action: add).opacity(over ? 1 : 0)
                    .animation(over ? .easeOut(duration: 0.12) : .easeOut(duration: 0.12).delay(0.15), value: over)
            }
        }
        .frame(height: 22)
        .padding(.horizontal, SidebarMetrics.inset).padding(.top, SidebarMetrics.groupTop)
        .onHover(perform: hover)
    }
}

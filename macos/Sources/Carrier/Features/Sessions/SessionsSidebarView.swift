import CarrierCore
import CarrierUI
import SwiftUI

/// The Sessions section and, while `open`, the sessions under it in the chosen order (or its empty state). Rows of the sidebar's
/// list: each session draws its own selection and the section is drawn and selected by its own row; the buttons in them do not select. The magnifier opens a search
/// field under the row.
struct SessionsRows: View {
    let sessions: Sessions
    /// The hosts folded to their header and the ones hidden from the sidebar, by host id (docs/adr/server/0078).
    @AppStorage(Preference.sidebarFoldedHosts) private var foldedStored
    @AppStorage(Preference.sidebarHiddenHosts) private var hiddenStored
    /// The hosts whose notifications are muted, by host id (a separate switch from hiding).
    @AppStorage(Preference.notifyMutedHosts) private var mutedStored
    /// The color each host was given, by host id.
    @AppStorage(Preference.sidebarHostColors) private var colorsStored
    /// Whether a host's color tints its header or the whole host (Settings › Sidebar).
    @AppStorage(Preference.sidebarHostStyle) private var hostStyle
    /// The order the window uses (`effectiveSessionSort`), shared with the Sessions home; a choice is remembered by the model.
    @Binding var sort: SessionSort
    /// What the Filter shows, shared with the Sessions home.
    @Binding var filter: SessionFilter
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
    let newSessionIn: (String, String) -> Void
    /// The scratch session's button in the row and the Scratch group's +, each only for a host that offers scratch.
    let scratch: ScratchStart
    @State private var sortOpen = false
    @State private var filterOpen = false
    /// The search field's text while it is open, nil while it is closed; not remembered between launches.
    @State private var query: String?
    @FocusState private var searching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the pointer is over, by group: the header and each row of it. A group's + shows while the pointer is anywhere in the group; a set
    /// and not a flag, because leaving one row and entering the next arrive in either order.
    @State private var hovering: [String: Set<String>] = [:]
    /// The rows that travel on a card while the list moves (with how many places each goes), and whether it moves at all (`SessionListMotion`).
    @State private var cards: [SessionKey: Int] = [:]
    @State private var moving = false
    @State private var moves = 0
    /// Where each row is, for the one that is archived to fly from there (`SessionFlights`).
    @Environment(SessionFlights.self) private var flights: SessionFlights?
    @Environment(PanelModel.self) private var panelModel: PanelModel?

    private func track(_ group: String, _ id: String) -> (Bool) -> Void {
        { inside in
            if inside { hovering[group, default: []].insert(id) } else { hovering[group]?.remove(id) }
        }
    }

    /// The list was drawn again: finds the rows that travel on a card and holds the list as moving for as long as it takes. The cards go up a moment after the
    /// first frame of the move, when the row has hardly left its place.
    private func listChanged(from old: ListState, to new: ListState) {
        guard reduceMotion == false, old.marks.map(\.key) != new.marks.map(\.key) else { return }
        moves += 1
        let mine = moves
        cards = SessionCards.carded(before: old.marks, after: new.marks, sorted: old.sort != new.sort)
        moving = true
        Task {
            try? await Task.sleep(for: .seconds(SessionListMotion.hold))
            guard mine == moves else { return }
            cards = [:]
            moving = false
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
        SidebarSectionRow(title: Copy.sidebarSessions(), icon: .messages, selected: selected, keepActions: sortOpen || filterOpen || query != nil, action: select, actions: {
            if sessions.open > 0 {
                Badge("\(sessions.open)", style: .subtle, size: .small)
                    .accessibilityLabel(sessions.openLabel())
            }
        }, hoverActions: {
            IconButton(
                icon: .search, name: Copy.sessionsSearch(), enabled: sessions.open > 0, why: Copy.sessionsNoneToSearch(), shortcut: "⌘F",
                pressed: query != nil
            ) {
                if query == nil { openSearch() } else { query = nil }
            }
            IconButton(icon: .filter, name: Copy.sessionsFilter(), enabled: sessions.open > 0, why: Copy.sessionsNoneToSearch(), pressed: filterOpen) { filterOpen.toggle() }
                .overlay(alignment: .topTrailing) { if filter.count > 0 { filterBadge } }
                .popover(isPresented: $filterOpen, arrowEdge: .bottom) {
                    SessionFilterPopover(filter: $filter, agents: Set(sessions.rows.map(\.agent)).sorted(), hosts: sessions.hosts)
                }
            IconButton(icon: .dots, name: Copy.sessionsSort()) { sortOpen.toggle() }
                .popover(isPresented: $sortOpen, arrowEdge: .bottom) {
                    ChoiceMenu(
                        title: Copy.sessionsSort(), options: offeredSessionSorts(hostCount: sessions.hosts.count).map { ($0.menuTitle, $0) },
                        selection: $sort, close: { sortOpen = false }
                    )
                }
            if scratch.available {
                IconButton(icon: ProjectIcon.scratchMark, name: Copy.sessionsNewScratch(), shortcut: ScratchStart.shortcut) { scratch.start(nil) }
            }
            IconButton(icon: .plus, name: Copy.sessionsNew(), action: newSession)
        })
        .help(Copy.sidebarSessionsHelp())
        // the field is only drawn while unfolded, so a query must not outlive it: the magnifier would look pressed with no field
        .onChange(of: open) { if open == false { query = nil } }
        .onChange(of: searchRequest) { if searchRequest?.section == .sessions { openSearch() } }
    }

    /// The Scratch group's +: on the host of its rows when that host answers and offers scratch, none otherwise.
    private func scratchAdd(_ group: SessionGroup) -> (() -> Void)? {
        guard let host = hostForNewSession(in: group.rows, hosts: sessions.hosts), scratch.offered(host) else { return nil }
        return { scratch.start(host) }
    }

    /// How many filters are on, over the Filter button.
    private var filterBadge: some View {
        Badge("\(filter.count)", tone: .accent, style: .solid, size: .small)
            .offset(x: Tokens.Space.s2, y: -Tokens.Space.s2).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Folds or unfolds a host's section, remembered by host id.
    private func toggleFold(_ id: String) {
        var folded = hostIds(foldedStored)
        if folded.insert(id).inserted == false { folded.remove(id) }
        foldedStored = storedHostIds(folded)
    }

    /// Gives a host a color, or takes it back (nil): a preference of this app, by host id.
    private func setColor(_ color: HostColor?, for id: String) {
        var colors = hostColors(colorsStored)
        colors[id] = color
        colorsStored = storedHostColors(colors)
    }

    private func hide(_ id: String) { hiddenStored = storedHostIds(hostIds(hiddenStored).union([id])) }

    /// Mutes a host's notifications or turns them back on; what is kept is the muted hosts that still exist (`AppPreferences.setMuted`).
    private func toggleMute(_ id: String, muted: Bool) { AppPreferences().setMuted(muted, host: id, among: sessions.hosts) }

    /// Looks at the host again now: what Reconnect asks.
    private func reconnect(_ id: String) {
        Task { await HostConnections.shared.connection(for: id)?.check() }
    }

    /// The host-stored New session drafts, filtered by the sidebar's search query when open.
    private var filteredNewDrafts: [NewSessionDraftRow] {
        let all = AllSessions.shared.newDrafts
        let q = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.isEmpty == false else { return all }
        return all.filter {
            $0.record.text.localizedCaseInsensitiveContains(q)
                || $0.workspaceLabel().localizedCaseInsensitiveContains(q)
                || ($0.branch?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    /// The lines of the list in the order they are drawn: the Pinned group, then each host's header and groups (By host) or the groups of the sort.
    private func items(_ layout: SidebarSessions) -> [ListItem] {
        var items: [ListItem] = []
        func add(_ group: SessionGroup, host: String?) {
            items.append(.header(group, host: host))
            // a session of a host's own section is told by the section; anywhere else a remote host's pill says it
            items += group.rows.map { .row($0, group: "\(host ?? ""):\(group.id)", pill: host == nil ? sessions.pill(for: $0) : nil, showsWorkspace: host == nil && sort != .workspace) }
        }
        if let pinned = layout.pinned { add(pinned, host: nil) }
        for section in layout.hosts {
            items.append(.host(section))
            // a host just added shows the shape of its rows while its first read is on its way
            if section.host.status == .reading && section.groups.isEmpty && section.folded == false { items += [.skeleton(section.id, 0), .skeleton(section.id, 1)] }
            for group in section.groups { add(group, host: section.id) }
        }
        for group in layout.groups { add(group, host: nil) }
        return items
    }

    /// The box each line of a host with a color is in, by line, when the style is Whole host: from the host's header to its last line, the hosts' lines being the end of the list in By host.
    private func boxes(_ items: [ListItem]) -> [String: HostBox] {
        guard hostStyle == .box else { return [:] }
        let colors = hostColors(colorsStored)
        var boxes: [String: HostBox] = [:]
        var color: HostColor?
        for (index, item) in items.enumerated() {
            if case .host(let section) = item { color = colors[section.id] }
            guard let color else { continue }
            let next = index + 1 < items.count ? items[index + 1] : nil
            var first = false, last = next == nil
            if case .host = item { first = true }
            if case .host? = next { last = true }
            boxes[item.id] = HostBox(color: color, first: first, last: last)
        }
        return boxes
    }

    @ViewBuilder private var list: some View {
        if open {
            let layout = sidebarSessions(
                sessions.rows, hosts: sessions.hosts, by: sort, query: query ?? "", filter: filter, folded: hostIds(foldedStored),
                hidden: hostIds(hiddenStored), muted: hostIds(mutedStored), now: Date(), calendar: .current
            )
            let items = items(layout)
            let boxes = boxes(items)
            // one block, so the list slides open and shut (the animation is the sidebar's, on `open`)
            LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                if query != nil {
                    // not `Binding($query)`: its getter force-unwraps, and the field reads it once more after the query is nil
                    SidebarSearchField(
                        placeholder: Copy.sessionsSearch(), text: Binding(get: { query ?? "" }, set: { query = $0 }), focus: $searching,
                        close: { query = nil }
                    )
                }
                if filter.count > 0 {
                    SessionFilterChips(filter: filter, hosts: sessions.hosts, remove: { filter.remove($0) }, clear: { filter = SessionFilter() })
                        .padding(.horizontal, SidebarMetrics.inset).padding(.bottom, Tokens.Space.s4)
                }
                if let notice = sessionsHostNotice(missing: SessionsHostStarter.shared.missing) {
                    EmptyStateView(icon: .warning, title: notice.title, line: notice.line, size: .compact)
                }
                if SessionsHostStarter.shared.restartAdvised {
                    EmptyStateView(icon: .refresh, title: sessionsHostRestartNotice().title, line: sessionsHostRestartNotice().line, size: .compact)
                }
                let matchingDrafts = filteredNewDrafts
                switch SidebarListState(shown: layout.shown, of: sessions.open, query: query ?? "") {
                case .empty where SessionsHostStarter.shared.missing.isEmpty && sessions.open == 0 && matchingDrafts.isEmpty:
                    let empty = EmptyState.noSessions
                    // the pill of the title bar's New session
                    EmptyStateView(state: empty, action: (Copy.sessionsNew(), newSession), actionIcon: .plus, actionStyle: .glass, size: .compact)
                case .empty where sessions.open > 0 && filter.count > 0 && matchingDrafts.isEmpty:
                    // sessions that the filter leaves none of
                    let empty = EmptyState.noSessionsMatch
                    EmptyStateView(state: empty, action: (Copy.sessionsClearFilters(), { filter = SessionFilter() }), size: .compact)
                case .noMatch(let typed) where matchingDrafts.isEmpty: EmptyStateView.noResults(query: typed, clear: { query = "" })
                case .rows, .empty, .noMatch: EmptyView()
                }
                // New session drafts pinned at the top of Sessions regardless of sort order (ADR 0110)
                if matchingDrafts.isEmpty == false {
                    VStack(alignment: .leading, spacing: Tokens.Space.none) {
                        GroupHeader(title: Copy.chatDraftsTitle(), over: false, hover: { _ in }, add: nil)
                        ForEach(matchingDrafts) { draft in
                            let selected = selection == .newSession && panelModel?.newSession.savedDraftId == draft.record.id
                            NewSessionDraftRowView(
                                draft: draft,
                                host: sessions.hosts.count > 1 ? sessions.hosts.first(where: { $0.id == draft.host && $0.isLocal == false }) : nil,
                                delete: { panelModel?.discardNewDraft(draft) }
                            )
                            .selectableSidebarRow(selected: selected) { panelModel?.resumeNewDraft(draft) }
                        }
                    }
                }
                // one flat list, so a session that changes group (working to needs you, an answer to unread) or moves up as it gets newer keeps its
                // identity and slides to its place, where nested lists would take it out of one group and put it into the other
                // the lines carry the gap under them themselves (`hostBox`), so a host's box has none between its lines
                LazyVStack(alignment: .leading, spacing: Tokens.Space.none) {
                    ForEach(items) { item in
                        switch item {
                        case .host(let section):
                            HostHeader(
                                host: section.host, folded: section.folded, attention: section.attention, muted: section.muted, color: hostColors(colorsStored)[section.id], box: boxes[item.id],
                                setColor: { setColor($0, for: section.id) }, toggle: { toggleFold(section.id) }, reconnect: { reconnect(section.id) }, openSettings: { WindowController.shared.showSettings(.servers) },
                                hide: section.host.isLocal ? nil : { hide(section.id) },
                                toggleMute: section.host.isLocal ? nil : { toggleMute(section.id, muted: section.muted == false) }
                            )
                            .transition(reduceMotion ? .opacity : SessionListMotion.header)
                            .hostBox(boxes[item.id])
                            .padding(.top, SidebarMetrics.groupTop)
                        case .skeleton(_, let variant):
                            SkeletonRow(variant: variant).padding(.horizontal, SidebarMetrics.inset).transition(reduceMotion ? .opacity : SessionListMotion.header).hostBox(boxes[item.id])
                        case .header(let group, let host):
                            let key = "\(host ?? ""):\(group.id)"
                            GroupHeader(
                                title: group.title, over: hovering[key]?.isEmpty == false, hover: track(key, "header"),
                                // the + starts a session on the host of the group's rows, when that host answers; the Scratch group's starts a scratch one, on that host when it offers it
                                add: group.scratch ? scratchAdd(group) : (sort == .workspace || host != nil) && group.title != Copy.sessionGroupPinned()
                                    ? group.rows.first.flatMap { row in hostForNewSession(in: group.rows, hosts: sessions.hosts).map { host in { newSessionIn(row.base, host) } } } : nil
                            )
                            .transition(reduceMotion ? .opacity : SessionListMotion.header)
                            .hostBox(boxes[item.id])
                        case .row(let row, let group, let pill, let showsWorkspace):
                            SessionRowView(
                                row: row, showsWorkspace: showsWorkspace, host: pill, hoverActions: true, roomy: true,
                                focused: selection == .session(row.key),
                                onDiscardDraft: { panelModel?.discardSessionDraft(row) }
                            )
                                .selectableSidebarRow(selected: selection == .session(row.key)) { selection = .session(row.key) }
                                .background { RowCard(on: cards[row.key] != nil) }
                                .onHover(perform: track(group, row.key.stored))
                                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(SidebarSpace.name)) }) {
                                    flights?.frames[row.key] = SessionFlights.Placed(frame: $0, showsWorkspace: showsWorkspace, host: pill)
                                }
                                .onDisappear { flights?.frames[row.key] = nil }
                                // while its copy shrinks over it the row is not drawn
                                .opacity(flights?.flying.contains { $0.id == row.key } == true ? 0 : 1)
                                // a row that leaves (archived, put to sleep, filtered out) fades and the ones under it move to the places they will have: nothing
                                // grows or closes in height; an archived one is held in the list while its copy shrinks, and then drawn flying to the
                                // Archive (`FlightsLayer`)
                                .transition(reduceMotion ? .opacity : SessionListMotion.row)
                                .hostBox(boxes[item.id])
                                // the row that travels the most goes over the others
                                .zIndex(Double(cards[row.key] ?? 0))
                        }
                    }
                }
                if layout.hidden.isEmpty == false {
                    AlertView(icon: .eyeOff, line: Copy.hostHiddenCount(count: layout.hidden.count), action: (Copy.hostShowHidden(), { hiddenStored = "" }))
                        .plain()
                        .padding(.horizontal, SidebarMetrics.inset).padding(.top, Tokens.Space.s8)
                }
                // while the sections by host are not there to say it, a host that does not answer is told at the end
                ForEach(layout.notAnswering) { host in
                    AlertView(.warning, line: host.stripText()).plain().padding(.horizontal, SidebarMetrics.inset).padding(.top, Tokens.Space.s8)
                }
            }
            .animation(reduceMotion ? nil : SessionListMotion.move, value: items.map(\.id))
            .environment(\.listMoving, moving)
            .onChange(of: ListState(marks: items.compactMap(\.mark), sort: sort)) { old, new in listChanged(from: old, to: new) }
            .transition(reduceMotion ? .opacity : .reveal)
        }
    }
}

/// The rows of the list, in the order drawn, and the order they are in: what a change of the list is told from.
private struct ListState: Equatable {
    let marks: [SessionListMark]
    let sort: SessionSort
}

/// A line of the sessions list: a host's header, a group's title or one of its sessions, with an id of its own so each keeps its place in the animation.
private enum ListItem: Identifiable {
    case host(HostSection)
    case skeleton(String, Int)
    case header(SessionGroup, host: String?)
    /// `pill` is the host it says after its place, nil for This Mac's and inside a host's section.
    case row(SessionRow, group: String, pill: HostLabel?, showsWorkspace: Bool)

    /// The session of a row line, with what it is for the person.
    var mark: SessionListMark? {
        if case .row(let row, _, _, _) = self { SessionListMark(key: row.key, status: row.status) } else { nil }
    }

    var id: String {
        switch self {
        case .host(let section): "host:\(section.id)"
        case .skeleton(let host, let variant): "skeleton:\(host):\(variant)"
        case .header(let group, let host): "header:\(host ?? ""):\(group.id)"
        case .row(let row, _, _, _): "session:\(row.key.stored)"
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

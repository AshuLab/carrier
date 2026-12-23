import CarrierCore
import CarrierUI
import SwiftUI

/// The Sessions tab: the sessions of every server as one list grouped as the Mac does (`SessionsList.groups`: Pinned, then by state, workspace, age or server), with the title, the search and the one sort and filter button on the top bar's one row, and Snoozed and Archive as plain rows at the end of the list.
/// A swipe pins, snoozes and archives on the session's server, and a long press opens its menu. The shell owns the list (the tab's badge and the Projects tab read it too) and what lives outside the tab: a server's page and a new session.
/// The list is a native `List`, so it reuses its rows while it scrolls however many sessions there are, and nothing here polls: what changes comes from the servers' change notices.
struct SessionsScreen: View {
    let servers: PhoneServers
    @Bindable var list: SessionsList
    @Environment(\.shell) private var shell
    @State private var renaming: SessionRow?
    @State private var newTitle = ""
    @State private var snoozing: SessionRow?
    @State private var resumingDraft: NewSessionDraftRow?
    @State private var draftUndo = DraftUndo()
    @Environment(\.openURL) private var openURL
    /// What the stack shows over the list: the folders and the chat of a session.
    @State private var path = NavigationPath()

    init(servers: PhoneServers, list: SessionsList) {
        self.servers = servers
        self.list = list
    }

    enum Folder: Hashable { case snoozed, archive }

    /// Fixture mode's `--fixture-session <title>`: opens that session's chat once the list has it.
    private func openFixtureSession() async {
        guard servers.fixtureMode, let title = servers.script.session else { return }
        switch servers.script.folder { case "snoozed": path.append(Folder.snoozed); case "archive": path.append(Folder.archive); default: break }
        for _ in 0..<100 where list.rows.contains(where: { $0.title == title }) == false && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let row = list.rows.first(where: { $0.title == title }) else { return }
        path.append(row.key)
        // `--fixture-run <title>` goes on into that provider run of the session, as the tap on it above the message box does
        guard let runTitle = servers.script.run, let connection = servers.connections.connection(for: row.host) else { return }
        for _ in 0..<100 where Task.isCancelled == false {
            if let run = HandedOverLists(of: row.id, in: connection.sessions?.active ?? []).runs.items.first(where: { $0.title == runTitle }) {
                path.append(SessionKey(host: row.host, id: run.id))
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private var searching: Bool { list.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }

    private func openServers(_ id: String? = nil) { shell.openServers(id) }

    var body: some View {
        NavigationStack(path: $path) { screen }
            .opensChats($path)
            .task { await openFixtureSession() }
    }

    private var screen: some View {
        // one timeline for the whole list: the ages are read again each minute, and not at all while nobody looks
        TickingTimeline(every: 60) { context in
            content(now: context.date)
        }
        .screenTitle(Copy.phoneSessionsTitle())
        .safeAreaInset(edge: .top, spacing: 0) { subtitle }
        .searchable(text: $list.query, placement: .toolbar, prompt: Copy.sessionsSearch())
        .searchMinimized()
        .searchSuggestions { recent }
        .onSubmit(of: .search) { list.keepSearch() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SessionsFilterMenu(list: list) }
        }
        .chatDestinations(servers: servers, list: list)
        .navigationDestination(for: Folder.self) { folder in
            Group {
                switch folder {
                case .snoozed: SnoozedView(list: list, showsHosts: list.hosts.severalHosts, open: { path.append($0) })
                case .archive: ArchiveView(list: list, showsHosts: list.hosts.severalHosts, open: { path.append($0) })
                }
            }
            .toolbarVisibility(.hidden, for: .tabBar)
        }
        .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
        .snoozeDialog(for: $snoozing, list: list)
        .sheet(item: $resumingDraft) { draft in
            NewSessionFlow(servers: servers, resumingDraft: draft)
        }
        .overlay(alignment: .bottom) {
            if draftUndo.deleted != nil {
                UndoToast(message: Copy.sessionDraftDeleted(), actionTitle: Copy.sessionDraftUndo()) {
                    draftUndo.undo(actions: list.actions)
                }
                .padding(.bottom, Tokens.Space.s16)
            }
        }
        .onAppear { list.start(following: .shared) }
    }

    /// What a filter keeps, or how many a search found, under the bar; nothing otherwise ("N active" counted the snoozed ones too).
    @ViewBuilder private var subtitle: some View {
        if list.filter.count > 0 || searching {
            Text(list.subtitle).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s4)
        }
    }

    /// The last searches, offered while the field is empty: a tap fills it.
    @ViewBuilder private var recent: some View {
        if list.query.isEmpty, list.recent.isEmpty == false {
            Section {
                ForEach(list.recent, id: \.self) { Label($0, systemImage: "clock.arrow.circlepath").searchCompletion($0) }
            } header: {
                HStack {
                    Text(Copy.phoneSearchRecent())
                    Spacer()
                    Button(Copy.phoneSearchClear()) { list.clearRecent() }.buttonStyle(.borderless)
                }
            }
        }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        ThemedList {
            switch list.place {
            case .reading:
                Section { ForEach(0..<6, id: \.self) { _ in SkeletonRow() } }
                    .accessibilityLabel(Copy.phoneSessionsReading())
            case .everyServerHidden:
                Section { allHidden }.listRowBackground(Color.clear)
            default:
                if searching { results(now: now) } else { browse(now: now) }
            }
            if searching == false, list.place != .reading { Section { footer } }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        // the rows of Snoozed and Archive are 40 pt, under the list's 44 pt minimum
        .environment(\.defaultMinListRowHeight, 40)
        .smoothly(value: list.groups)
        .smoothly(value: list.found)
        .smoothly(value: list.place)
    }

    private var footer: some View {
        SessionsFooter(snoozed: list.snoozedCount, archived: list.archivedCount) { path.append($0) }
    }

    /// Every server was hidden from Sessions: the list says so, and the way back is the Remote Hosts tab.
    private var allHidden: some View {
        EmptyStateView(
            icon: .eyeOff, title: Copy.phoneHiddenTitle(count: list.hosts.count), line: Copy.phoneHiddenLine(count: list.hosts.count),
            action: (Copy.phoneHiddenAction(), { shell.openServers(nil) }), actionStyle: .glass
        )
        .frame(maxWidth: .infinity)
    }

    /// No server answers: the question to ask first (is Tailscale on?) and the two things to do, with what each last said below.
    private var noServerAnswers: some View {
        EmptyStateView(
            icon: .cloudOff, title: Copy.phoneNoServerAnswersTitle(count: list.hosts.count), line: Copy.phoneNoServerAnswersLine(),
            action: (Copy.phoneTryAgain(), { reconnectAll() }), other: (Copy.phoneOpenTailscale(), { Tailscale.open(orElse: openURL) }), actionIcon: .refresh, actionStyle: .glass, size: .compact, tint: Color(Tokens.Status.attention)
        )
        .frame(maxWidth: .infinity)
    }

    /// Looks at every server again, at once.
    private func reconnectAll() {
        for connection in servers.connections.connections { Task { await connection.check() } }
    }

    // MARK: - The groups

    @ViewBuilder private func browse(now: Date) -> some View {
        if list.place == .noServerAnswers {
            Section { noServerAnswers }.listRowBackground(Color.clear)
        }
        if list.place == .noSessions {
            Section { empty(.noSessions, searched: list.filter.count > 0) }
                .listRowBackground(Color.clear)
        }
        // a server that does not answer or wants a token or an update says so at the top, where no header of its own says it (the card does when none answers)
        if list.place != .noServerAnswers {
            ForEach(list.hosts.filter { $0.notAnswering && $0.hidden == false }) { host in
                Section { HostProblemRow(host: host, now: now) { shell.openServers(host.id) } }
            }
        }
        let newDrafts = AllSessions.shared.newDrafts
        if newDrafts.isEmpty == false {
            Section {
                ForEach(newDrafts) { draft in
                    Button { resumingDraft = draft } label: {
                        HStack(alignment: .center, spacing: Tokens.Space.s12) {
                            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                HStack(spacing: Tokens.Space.s8) {
                                    Text(draft.title()).scaledFont(15, weight: .medium).lineLimit(1)
                                    Spacer(minLength: Tokens.Space.s4)
                                    Badge(Copy.sessionDraftBadge(), tone: .warning, icon: .pencil, style: .soft, size: .small).fixedSize()
                                }
                                HStack(spacing: Tokens.Space.s6) {
                                    if let agent = draft.agent { ProviderMark(name: agent, size: 12) }
                                    let workspace = draft.workspaceLabel()
                                    if workspace.isEmpty == false { Text(workspace).lineLimit(1) }
                                    if let branch = draft.branch, draft.scratch == false {
                                        if workspace.isEmpty == false { Text("·") }
                                        Glyph(.gitBranch, size: 11)
                                        Text(branch).lineLimit(1).truncationMode(.middle)
                                    }
                                }
                                .scaledFont(12).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, Tokens.Space.s2)
                        .opacity(draft.stale ? 0.5 : 1)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel([Copy.sessionDraftBadge(), draft.title(), draft.workspaceLabel()].filter { $0.isEmpty == false }.joined(separator: ", "))
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { draftUndo.discardNewDraft(draft, actions: list.actions) } label: {
                            Label(Copy.chatDraftDelete(), systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button(role: .destructive) { draftUndo.discardNewDraft(draft, actions: list.actions) } label: {
                            Label(Copy.chatDraftDelete(), systemImage: "trash")
                        }
                    }
                }
            } header: {
                header(Copy.chatDraftsTitle(), count: newDrafts.count)
            }
        }
        ForEach(list.groups) { group in
            Section {
                rows(group.rows, now: now)
            } header: {
                header(group.title, count: group.rows.count)
            }
        }
        if list.sidebar.hidden.isEmpty == false {
            Section {
                HStack {
                    Text(Copy.hostHiddenCount(count: list.sidebar.hidden.count)).foregroundStyle(.secondary)
                    Spacer()
                    Button(Copy.hostShowHidden()) { list.sidebar.hidden.forEach { list.show(host: $0.id) } }
                        .buttonStyle(.borderless)
                }
                .scaledFont(14)
            }
        }
    }

    private func header(_ title: String, count: Int) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count)").monospacedDigit()
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The rows of a group, each opening its session and with its swipes and its menu.
    private func rows(_ rows: [SessionRow], now: Date, note: ((SessionRow) -> String?)? = nil, tag: Bool = false) -> some View {
        ForEach(rows, id: \.key) { row in
            Button {
                if searching { list.keepSearch() }
                path.append(row.key)
            } label: {
                SessionRowView(row: row, host: list.hosts.severalHosts ? list.hosts.first { $0.id == row.host } : nil, now: now, note: note?(row), tag: tag && row.archived)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button { list.pin(row.key, row.pinned == false) } label: {
                        Label(row.pinned ? Copy.sessionUnpin() : Copy.sessionPin(), systemImage: row.pinned ? "pin.slash" : "pin")
                    }
                    .tint(.gray)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    if row.draft?.isEmpty == false {
                        Button(role: .destructive) { draftUndo.discardSessionDraft(row, actions: list.actions) } label: {
                            Label(Copy.sessionDraftDiscard(), systemImage: "trash")
                        }
                    }
                    Button { list.archive(row) } label: { Label(Copy.sessionArchive(), systemImage: "archivebox") }.tint(.accentColor)
                    Button { snoozing = row } label: { Label(Copy.sessionSnooze(), systemImage: "clock") }.tint(.purple)
                }
                .contextMenu {
                    SessionMenuView(row: row, list: list) { newTitle = row.titled ? row.title : ""; renaming = row }
                }
        }
    }

    // MARK: - Search

    @ViewBuilder private func results(now: Date) -> some View {
        if let empty = list.found.emptyState {
            Section { self.empty(empty, searched: true) }.listRowBackground(Color.clear)
        }
        ForEach(list.found.groups, id: \.title) { group in
            Section {
                rows(group.rows, now: now, tag: true)
            } header: {
                header(group.title, count: group.rows.count)
            }
        }
    }

    private func empty(_ state: EmptyState, searched: Bool) -> some View {
        let shown = searched && state == .noSessions ? EmptyState.noSessionsMatch : state
        return EmptyStateView(
            icon: shown.icon, title: shown.title(), line: shown == .noSessions ? Copy.phoneNoSessionsLine() : shown.line(),
            action: shown == .noSessions ? (Copy.phoneNewSessionTitle(), { shell.newSession() }) : nil, actionStyle: .glass
        ).frame(maxWidth: .infinity)
    }
}

extension View {
    /// What the person is told or asked about their sessions, as alerts: a refusal in words, a question before an archive or a delete, and the title a rename takes.
    func sessionAlerts(list: SessionsList, renaming: Binding<SessionRow?>, title: Binding<String>) -> some View {
        modifier(SessionAlerts(list: list, renaming: renaming, title: title))
    }

    /// The options a Snooze swipe offers, in a dialog with the hour each brings the session back.
    func snoozeDialog(for row: Binding<SessionRow?>, list: SessionsList) -> some View {
        confirmationDialog(Copy.snoozeMenuTitle(), isPresented: Binding(get: { row.wrappedValue != nil }, set: { if $0 == false { row.wrappedValue = nil } }), titleVisibility: .visible, presenting: row.wrappedValue) { held in
            ForEach(snoozeOffers(now: Date()), id: \.option) { offer in
                Button("\(offer.option.title())  \(snoozeMenuTime(offer.date, now: Date()))") { list.snooze(held.key, until: offer.date) }
            }
        }
    }
}

private struct SessionAlerts: ViewModifier {
    let list: SessionsList
    @Binding var renaming: SessionRow?
    @Binding var title: String

    func body(content: Content) -> some View {
        content
            .alert(
                Copy.alertRenameTitle(), isPresented: Binding(get: { renaming != nil }, set: { if $0 == false { renaming = nil } }), presenting: renaming
            ) { row in
                TextField("", text: $title)
                Button(Copy.alertCancel(), role: .cancel) {}
                Button(Copy.alertRenameButton()) { list.rename(row.key, to: title) }
            }
            .alert(
                list.asking?.question.title ?? "", isPresented: Binding(get: { list.asking != nil }, set: { if $0 == false { list.asking = nil } }), presenting: list.asking
            ) { asking in
                Button(Copy.alertCancel(), role: .cancel) {}
                Button(asking.question.confirm, role: asking.destructive ? .destructive : nil, action: asking.confirm)
            } message: { asking in
                Text(asking.question.message)
            }
            .alert(
                list.refusal ?? "", isPresented: Binding(get: { list.refusal != nil }, set: { if $0 == false { list.refusal = nil } })
            ) {
                Button(Copy.phoneRefusalOk(), role: .cancel) {}
            }
    }
}

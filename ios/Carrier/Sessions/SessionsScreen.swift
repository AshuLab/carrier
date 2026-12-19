import CarrierCore
import CarrierUI
import SwiftUI

/// The sessions of every server, by the Mac sidebar's rules (`SessionsList`): By host with two or more servers, the pinned on top, the filter and the sort in a sheet, the search in the bar, and the Snoozed and Archive
/// views at the foot. A swipe pins, snoozes and archives on the session's server, and a long press opens its menu. It is where the app opens with a server added: the root of the sessions' navigation, with the server icon that opens the Servers view.
/// The list is a native `List`, so it reuses its rows while it scrolls however many sessions there are, and nothing here polls: what changes comes from the servers' change notices.
struct SessionsScreen: View {
    let servers: PhoneServers
    @State private var showServers = false
    /// The server whose page the Servers view opens on, from a host's "View server"; nil opens the list of servers.
    @State private var serverToOpen: String?
    @State private var list: SessionsList
    @State private var filtering = false
    @State private var renaming: SessionRow?
    @State private var newTitle = ""
    @State private var snoozing: SessionRow?
    @Environment(\.openURL) private var openURL
    @State private var newSession = false
    @Environment(AppLock.self) private var lock
    /// What the stack shows over the list: the folders and the chat of a session.
    @State private var path = NavigationPath()

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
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

    private func openServers(_ id: String? = nil) {
        serverToOpen = id
        showServers = true
    }

    var body: some View {
        NavigationStack(path: $path) { screen }
            .environment(\.openSession, { path.append($0) })
            .environment(\.openStep, { path.append($0) })
            .task { if servers.fixtureMode, servers.script.open != nil { openServers() } }
            .onChange(of: lock.locked, initial: true) { list.covered = lock.locked }
            .task { await openFixtureSession() }
            .task { if servers.fixtureMode, servers.script.newSession != nil { newSession = true } }
            .sheet(isPresented: $showServers) { ServersView(servers: servers, opening: serverToOpen).themed() }
    }

    private var screen: some View {
        // one timeline for the whole list: the ages are read again each minute, and not at all while nobody looks
        TickingTimeline(every: 60) { context in
            content(now: context.date)
        }
        .navigationTitle(Copy.phoneSessionsTitle())
        .navigationSubtitle(list.subtitle)
        .searchable(text: $list.query, prompt: Copy.sessionsSearch())
        .searchToolbarBehavior(.minimize)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { openServers() } label: { Glyph(.server, size: 18) }
                    .accessibilityLabel(Copy.phoneServersLabel())
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { filtering = true } label: {
                    Image(systemName: list.filter.count > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                }
                .accessibilityLabel(Copy.phoneSortFilterTitle())
                .accessibilityValue(list.filter.count > 0 ? "\(list.filter.count)" : "")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { newSession = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Copy.phoneNewSessionTitle())
            }
        }
        .navigationDestination(for: SessionKey.self) { ChatScreen(key: $0, servers: servers, list: list) }
        .navigationDestination(for: StepRoute.self) { StepDetailScreen(route: $0) }
        .navigationDestination(for: Folder.self) { folder in
            switch folder {
            case .snoozed: SnoozedView(list: list, showsHosts: list.hosts.severalHosts, showServers: { openServers() }, open: { path.append($0) })
            case .archive: ArchiveView(list: list, showsHosts: list.hosts.severalHosts, showServers: { openServers() }, open: { path.append($0) })
            }
        }
        .sheet(isPresented: $filtering) {
            SessionFilterSheet(list: list).themed()
        }
        .sheet(isPresented: $newSession) { NewSessionFlow(servers: servers).themed() }
        .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
        .snoozeDialog(for: $snoozing, list: list)
        .onAppear { list.start(following: .shared) }
    }

    @ViewBuilder private func content(now: Date) -> some View {
        List {
            switch list.place {
            case .reading:
                Section { ForEach(0..<6, id: \.self) { _ in SkeletonRow() } }
                    .accessibilityLabel(Copy.phoneSessionsReading())
            case .everyServerHidden:
                Section { allHidden }.listRowBackground(Color.clear)
            default:
                if searching { results(now: now) } else { browse(now: now) }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .animation(.smooth(duration: 0.25), value: list.sidebar)
        .animation(.smooth(duration: 0.25), value: list.found)
        .animation(.smooth(duration: 0.25), value: list.place)
    }

    /// Every server was hidden from Sessions: the list says so, and the way back is the Servers view.
    private var allHidden: some View {
        EmptyStateView(
            icon: .eyeOff, title: Copy.phoneHiddenTitle(count: list.hosts.count), line: Copy.phoneHiddenLine(count: list.hosts.count),
            action: (Copy.phoneHiddenAction(), { openServers() }), actionStyle: .glass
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

    // MARK: - By host, by workspace, by age, by state

    @ViewBuilder private func browse(now: Date) -> some View {
        let sidebar = list.sidebar
        if list.place == .noServerAnswers {
            Section { noServerAnswers }.listRowBackground(Color.clear)
        }
        if list.place == .noSessions {
            Section { empty(.noSessions, searched: list.filter.count > 0) }
                .listRowBackground(Color.clear)
        }
        if let pinned = sidebar.pinned {
            Section {
                rows(pinned.rows, showsWorkspace: true, showsHost: list.hosts.severalHosts, now: now)
            } header: {
                Label { Text(pinned.title) } icon: { Glyph(.pin, size: 12) }
                    .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
            }
        }
        ForEach(sidebar.hosts) { section in hostSection(section, now: now) }
        ForEach(sidebar.groups, id: \.title) { group in
            Section {
                rows(group.rows, showsWorkspace: list.sort != .workspace, showsHost: list.hosts.severalHosts, now: now)
            } header: {
                Text(group.title).scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
            }
        }
        // the servers that do not answer, where no section says it (the card above says it when none does)
        if list.place != .noServerAnswers {
            ForEach(sidebar.notAnswering) { host in
                Section { HostProblemRow(host: host, now: now) { openServers(host.id) } }
            }
        }
        foot(now: now)
    }

    @ViewBuilder private func hostSection(_ section: HostSection, now: Date) -> some View {
        let header = HostHeaderView(
            section: section, color: servers.hostColors[section.host.id],
            fold: { withAnimation(.smooth(duration: 0.25)) { list.fold(section.id) } },
            reconnect: { Task { await servers.connections.connection(for: section.id)?.check() } },
            viewServer: { openServers(section.id) },
            hide: { list.hide(section.id) })
        if let first = section.groups.first {
            Section {
                rows(first.rows, showsWorkspace: false, showsHost: false, now: now)
            } header: {
                VStack(alignment: .leading, spacing: Tokens.Space.s8) { header; WorkspaceLabel(title: first.title) }
            }
            ForEach(section.groups.dropFirst(), id: \.title) { group in
                Section {
                    rows(group.rows, showsWorkspace: false, showsHost: false, now: now)
                } header: {
                    WorkspaceLabel(title: group.title)
                }
            }
        } else {
            // folded, or nothing to show of it: its header alone
            Section {} header: { header }
        }
    }

    /// The rows of a group, each opening its session and with its swipes and its menu.
    private func rows(_ rows: [SessionRow], showsWorkspace: Bool, showsHost: Bool, now: Date, note: ((SessionRow) -> String?)? = nil) -> some View {
        ForEach(rows, id: \.key) { row in
            Button { path.append(row.key) } label: {
                SessionRowView(row: row, showsWorkspace: showsWorkspace, host: showsHost ? list.hosts.first { $0.id == row.host } : nil, now: now, note: note?(row))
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
                rows(group.rows, showsWorkspace: true, showsHost: list.hosts.severalHosts, now: now)
            } header: {
                Text(group.title).scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
            }
        }
    }

    // MARK: - The foot

    /// Snoozed and Archive, and the servers hidden from the list with the way to bring them back.
    @ViewBuilder private func foot(now: Date) -> some View {
        Section {
            NavigationLink(value: Folder.snoozed) { footLabel(Copy.snoozedTitle(), icon: .clock, count: list.snoozedCount) }
            NavigationLink(value: Folder.archive) { footLabel(Copy.archiveTitle(), icon: .archive, count: list.archivedCount) }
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

    private func footLabel(_ title: String, icon: AppIcon, count: Int) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(icon, size: 16).foregroundStyle(.secondary)
            Text(title).scaledFont(15, weight: .medium)
            Spacer()
            Text("\(count)").scaledFont(14).foregroundStyle(.tertiary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func empty(_ state: EmptyState, searched: Bool) -> some View {
        let shown = searched && state == .noSessions ? EmptyState.noSessionsMatch : state
        return EmptyStateView(
            icon: shown.icon, title: shown.title(), line: shown == .noSessions ? Copy.phoneNoSessionsLine() : shown.line(),
            action: shown == .noSessions ? (Copy.phoneNewSessionTitle(), { newSession = true }) : nil, actionStyle: .glass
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

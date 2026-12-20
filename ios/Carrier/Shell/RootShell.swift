import CarrierCore
import CarrierUI
import SwiftUI

/// What the app shows once a server is added: the four tabs (Sessions, Projects, Servers, Settings), each with its own navigation stack, and the floating bar that picks one (`FloatingTabBar`).
/// The shell owns what more than one tab needs: the one `SessionsList` (the Sessions tab shows it, the bar counts what needs the person from it and Projects counts a project's sessions from it), the New session sheet,
/// the Servers tab's stack and its Add server cover. The screens inside the tabs reach it through `ShellActions`.
struct RootShell: View {
    let servers: PhoneServers
    @State private var list: SessionsList
    @State private var tab: PhoneTab
    @State private var serversPath = NavigationPath()
    @State private var addingServer = false
    /// The New session sheet, with where it starts when the round button was held; nil while it is closed.
    @State private var newSession: NewSessionRequest?
    /// The projects of every server: the Projects tab lists them and holding the round button offers the latest.
    @State private var picker: NewSessionPicker
    @State private var roots = TabBarRoots()
    @Environment(AppLock.self) private var lock

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
        _picker = State(initialValue: NewSessionPicker(connections: servers.connections))
        _tab = State(initialValue: servers.script.tab ?? (servers.script.open == nil ? .sessions : .servers))
    }

    /// What the bar and the gap that keeps it off the content take, under the home indicator.
    private static let inset = FloatingTabBar.height + Tokens.Space.s8 + Tokens.Space.s12 - FloatingTabBar.lowered

    /// The bar shows while the selected tab's root is on screen. The Servers tab's page can also be there from the start (the stack begins with a server's page when Sessions' "View server" opened it first), and a root that never
    /// appeared without it says nothing, so its path says it too.
    private var barShown: Bool { roots.shown.contains(tab) && (tab != .servers || serversPath.isEmpty) }

    private var serverProblem: Bool { serversNeedAttention(servers.connections.connections.map { ServerStanding(of: $0) }) }

    var body: some View {
        TabView(selection: $tab) {
            // the system's bar is not drawn (each tab says so): the floating one is, over the content, which scrolls under it
            Tab(value: PhoneTab.sessions) { SessionsScreen(servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneSessionsTitle()) }
            Tab(value: PhoneTab.projects) { ProjectsScreen(servers: servers, list: list, picker: picker).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneProjectsTitle()) }
            Tab(value: PhoneTab.servers) { ServersView(servers: servers, path: $serversPath, adding: $addingServer).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneServersLabel()) }
            Tab(value: PhoneTab.settings) { SettingsScreen().toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneSettingsTitle()) }
        }
        .safeAreaPadding(.bottom, barShown ? Self.inset : 0)
        .overlay(alignment: .bottom) {
            if barShown {
                let recents = recentProjects(picker.sections)
                FloatingTabBar(
                    selected: $tab, needYou: list.waiting, serverProblem: serverProblem, newSession: { newSession = NewSessionRequest() }, addServer: { addingServer = true },
                    recents: recents, showsServers: picker.hosts.count > 1, scratchHost: picker.scratchHost(preferring: recents.first?.host),
                    startIn: { newSession = NewSessionRequest(project: $0) }, startScratch: { newSession = NewSessionRequest(scratchHost: $0) }
                )
                .lowered()
                    .ignoresSafeArea(.keyboard)
                    .moving(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .smoothly(value: barShown)
        .environment(\.tabBarRoots, roots)
        .environment(\.shell, ShellActions(openServers: openServers, newSession: { newSession = NewSessionRequest() }))
        .sheet(item: $newSession) { request in
            NewSessionFlow(servers: servers, starting: request.project.map { ($0.host, $0.row.path, nil) }, scratchHost: request.scratchHost).themed()
        }
        .onChange(of: lock.locked, initial: true) { list.covered = lock.locked }
        .task { list.start(following: .shared) }
        .task(id: picker.answering) { await picker.refresh() }
        .task { if servers.fixtureMode, servers.script.newSession != nil { newSession = NewSessionRequest() } }
    }

    /// Goes to the Servers tab, on that server's page when an id is given.
    private func openServers(_ id: String?) {
        if let id { serversPath = NavigationPath([id]) }
        tab = .servers
    }
}

/// A New session sheet: the plain one opens on the project picker, one from the held round button on the write screen of a project or of a Scratch session on a server.
private struct NewSessionRequest: Identifiable {
    let id = UUID()
    var project: PickerProject?
    var scratchHost: String?
}

private extension View {
    /// The floating bar sits 16 pt closer to the screen's edge than the safe area puts it, where a home indicator takes room (the gap there is 26 pt, it was 42); a phone with none keeps its 8 pt.
    func lowered() -> some View { modifier(LoweredBar()) }
}

private struct LoweredBar: ViewModifier {
    @State private var inset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(y: inset > 0 ? FloatingTabBar.lowered : 0)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset = $0 }
    }
}

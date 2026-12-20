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
    @State private var newSession = false
    @State private var roots = TabBarRoots()
    @Environment(AppLock.self) private var lock

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
        _tab = State(initialValue: servers.script.tab ?? (servers.script.open == nil ? .sessions : .servers))
    }

    /// What the bar and the gap that keeps it off the content take, under the home indicator.
    private static let inset = FloatingTabBar.height + Tokens.Space.s8 + Tokens.Space.s12

    /// The bar shows while the selected tab's root is on screen. The Servers tab's page can also be there from the start (the stack begins with a server's page when Sessions' "View server" opened it first), and a root that never
    /// appeared without it says nothing, so its path says it too.
    private var barShown: Bool { roots.shown.contains(tab) && (tab != .servers || serversPath.isEmpty) }

    private var serverProblem: Bool { serversNeedAttention(servers.connections.connections.map { ServerStanding(of: $0) }) }

    var body: some View {
        TabView(selection: $tab) {
            // the system's bar is not drawn (each tab says so): the floating one is, over the content, which scrolls under it
            Tab(value: PhoneTab.sessions) { SessionsScreen(servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneSessionsTitle()) }
            Tab(value: PhoneTab.projects) { ProjectsScreen(servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneProjectsTitle()) }
            Tab(value: PhoneTab.servers) { ServersView(servers: servers, path: $serversPath, adding: $addingServer).toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneServersLabel()) }
            Tab(value: PhoneTab.settings) { SettingsScreen().toolbarVisibility(.hidden, for: .tabBar) } label: { Text(Copy.phoneSettingsTitle()) }
        }
        .safeAreaPadding(.bottom, barShown ? Self.inset : 0)
        .overlay(alignment: .bottom) {
            if barShown {
                FloatingTabBar(selected: $tab, needYou: list.waiting, serverProblem: serverProblem, newSession: { newSession = true }, addServer: { addingServer = true })
                    .ignoresSafeArea(.keyboard)
                    .moving(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .smoothly(value: barShown)
        .environment(\.tabBarRoots, roots)
        .environment(\.shell, ShellActions(openServers: openServers, newSession: { newSession = true }))
        .sheet(isPresented: $newSession) { NewSessionFlow(servers: servers).themed() }
        .onChange(of: lock.locked, initial: true) { list.covered = lock.locked }
        .task { list.start(following: .shared) }
        .task { if servers.fixtureMode, servers.script.newSession != nil { newSession = true } }
    }

    /// Goes to the Servers tab, on that server's page when an id is given.
    private func openServers(_ id: String?) {
        if let id { serversPath = NavigationPath([id]) }
        tab = .servers
    }
}

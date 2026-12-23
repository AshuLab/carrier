import CarrierCore
import CarrierUI
import SwiftUI

/// What the app shows once a server is added: the four tabs (Sessions, Projects, Remote Hosts, Settings), each with its own navigation stack, in the system's tab bar, with the round button apart (`Tab(role: .prominent)`): New session, which on the Remote Hosts tab is Add Remote Host.
/// The shell owns what more than one tab needs: the one `SessionsList` (the Sessions tab shows it, the bar counts what needs the person from it and Projects counts a project's sessions from it), the New session sheet,
/// the Remote Hosts tab's stack and its Add Remote Host cover. The screens inside the tabs reach it through `ShellActions`.
struct RootShell: View {
    let servers: PhoneServers
    @State private var list: SessionsList
    @State private var tab: PhoneTab
    @State private var serversPath = NavigationPath()
    @State private var addingServer = false
    @State private var newSession = false
    /// The projects of every server, which the Projects tab lists and New session opens with: read from launch, so the sheet does not fill in while it rises.
    @State private var picker: NewSessionPicker
    @Environment(AppLock.self) private var lock
    @Environment(\.pieceTheme) private var theme

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
        _picker = State(initialValue: NewSessionPicker(connections: servers.connections))
        _tab = State(initialValue: servers.script.tab ?? (servers.script.open == nil ? .sessions : .servers))
        // the count and the mark of the tabs are orange, not the system's red
        let bar = UITabBarAppearance()
        for layout in [bar.stackedLayoutAppearance, bar.inlineLayoutAppearance, bar.compactInlineLayoutAppearance] {
            layout.normal.badgeBackgroundColor = UIColor(Color(Tokens.Status.attention))
            layout.selected.badgeBackgroundColor = UIColor(Color(Tokens.Status.attention))
        }
        UITabBar.appearance().standardAppearance = bar
    }

    private var serverProblem: Bool { serversNeedAttention(servers.connections.connections.map { ServerStanding(of: $0) }) }

    /// What the round button does: it is a tab to the system, but it is never selected (`ActionTabGate`), so the person stays where they were.
    private func act() {
        if tab == .servers { addingServer = true } else { newSession = true }
    }

    private var selection: Binding<PhoneTab> {
        Binding(get: { tab }, set: { picked in
            guard picked == .action else { return tab = picked }
            act()
        })
    }

    var body: some View {
        TabView(selection: selection) {
            Tab(value: PhoneTab.sessions) { SessionsScreen(servers: servers, list: list) } label: { icon(.sessions) }
                .badge(list.waiting)
                .accessibilityLabel(PhoneTab.sessions.label)
            Tab(value: PhoneTab.projects) { ProjectsScreen(servers: servers, list: list, picker: picker) } label: { icon(.projects) }
                .accessibilityLabel(PhoneTab.projects.label)
            Tab(value: PhoneTab.servers) { ServersView(servers: servers, list: list, picker: picker, path: $serversPath, adding: $addingServer) } label: { icon(.servers) }
                .badge(serverProblem ? Text("!") : nil)
                .accessibilityLabel(PhoneTab.servers.label)
            Tab(value: PhoneTab.settings) { SettingsScreen(servers: servers) } label: { icon(.settings) }
                .accessibilityLabel(PhoneTab.settings.label)
            Tab(value: PhoneTab.action, role: .prominent) { Color.clear } label: { actionIcon(adding: tab == .servers) }
                .accessibilityLabel(tab == .servers ? Copy.phoneAddServer() : PhoneTab.action.label)
        }
        .background(ActionTabGate(act: act))
        .environment(\.shell, ShellActions(openServers: openServers, newSession: { newSession = true }))
        .sheet(isPresented: $newSession) { NewSessionFlow(servers: servers, sharing: picker).themed() }
        .onChange(of: lock.locked, initial: true) { list.covered = lock.locked }
        .task {
            // a deleted session's transcript goes at once, without waiting for its server's next list
            list.actions.didDeleteSession = { [keeper = servers.cacheKeeper] key in Task { await keeper?.deleted(key) } }
            list.start(following: .shared)
        }
        .task(id: picker.answering) { await picker.refresh() }
        .task { if servers.fixtureMode, servers.script.newSession != nil { newSession = true } }
    }

    /// An icon of the person's set at the size the system's bar draws its symbols.
    private func icon(_ tab: PhoneTab) -> Image { Image(uiImage: art(tab.icon, side: 26)) }

    /// The round button's icon: a plus, or on the Remote Hosts tab a server with a plus at its corner. The system colors it.
    private func actionIcon(adding: Bool) -> Image {
        guard adding else { return Image(uiImage: art(.plus, side: 26, bold: true)) }
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26)).image { _ in
            art(.server, side: 22).draw(at: .zero)
            art(.plus, side: 12, bold: true).draw(at: CGPoint(x: 14, y: 14))
        }
        return Image(uiImage: drawn.withRenderingMode(.alwaysTemplate))
    }

    private func art(_ icon: AppIcon, side: CGFloat, bold: Bool = false) -> UIImage {
        let source = IconImages.image(icon, set: theme.iconSet, weight: theme.iconWeight, bold: bold, pointSize: side)
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }.withRenderingMode(.alwaysTemplate)
    }

    /// Goes to the Remote Hosts tab, on that host's page when an id is given.
    private func openServers(_ id: String?) {
        if let id { serversPath = NavigationPath([id]) }
        tab = .servers
    }
}

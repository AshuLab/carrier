import CarrierCore
import CarrierUI
import SwiftUI

/// What the app shows once a server is added. On a wide screen (iPad, an open iPhone Duo) the sessions are a sidebar and the rest opens beside them (`split`); anywhere else it is `tabs`: Sessions and Projects, each with its own navigation stack, in the system's tab bar, with the round button apart (`Tab(role: .prominent)`), New session, and a side menu under them with the hosts and Settings (`SideMenu`).
/// The shell owns what more than one tab needs: the one `SessionsList` (the Sessions tab shows it, the bar counts what needs the person from it and Projects counts a project's sessions from it), the New session sheet,
/// each stack (a new session's chat is pushed on the one the person is in), the side menu's pages and the Add Remote Host cover. The screens inside the tabs reach it through `ShellActions`.
struct RootShell: View {
    let servers: PhoneServers
    @State private var list: SessionsList
    @State private var tab: PhoneTab
    @State private var sessionsPath = NavigationPath()
    @State private var fleetPath = NavigationPath()
    /// The host whose epics Fleet keeps.
    @State private var fleetOnly: String?
    @State private var projectsPath = NavigationPath()
    @State private var serversPath = NavigationPath()
    @State private var settingsPath = NavigationPath()
    @State private var fleetSidebarPath = NavigationPath()
    /// Snoozed and Archive in the sidebar of a wide screen.
    @State private var sidebarPath = NavigationPath()
    @State private var columns = NavigationSplitViewVisibility.all
    /// The screen has no room for both, so the sidebar comes over the conversation (an open iPhone Duo held upright).
    @State private var sidebarCovers = false
    /// The session shown last beside the sidebar: it stays marked while a page of it covers its chat.
    @State private var shown: SessionKey?
    /// The new session shown last beside the sidebar.
    @State private var shownDraft: NewChatRoute?
    @State private var conversations = ChatHandover()
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @State private var addingServer = false
    @State private var menuOpen = false
    /// The page of the side menu that is over a tab, and what that tab had: a wide screen puts it back beside the sidebar.
    @State private var over: MenuPage?
    @State private var checks = ServerChecks()
    @State private var removing: ServerRecord?
    @State private var picking: Picking?
    @State private var calling: Calling?
    /// The projects of every server, which the Projects tab lists and New session opens with: read from launch, so the sheet does not fill in while it rises.
    @State private var picker: NewSessionPicker
    @Environment(AppLock.self) private var lock
    @Environment(\.pieceTheme) private var theme
    private var icons: ShellIcons { ShellIcons(theme: theme) }

    private struct Calling: Identifiable {
        let id = UUID()
        let record: ServerRecord?
    }

    private struct MenuPage {
        let id = UUID()
        /// `.servers` or `.settings`: its place on a wide screen.
        let place: PhoneTab
        let tab: PhoneTab
        let kept: NavigationPath
        /// Settings under one of its pages, which had it as its root beside the sidebar.
        var under: NavigationPath?
    }

    /// The sheet that picks where a new session runs, with the picker it lists.
    private struct Picking: Identifiable {
        let id = UUID()
        let picker: NewSessionPicker
        /// The screen of the `+` it opens on (fixture mode).
        var opening: PickerRoute.Start?
    }

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
        _picker = State(initialValue: NewSessionPicker(connections: servers.connections))
        _tab = State(initialValue: servers.script.tab ?? .sessions)
        // the count and the mark of the tabs are yellow, not the system's red
        let bar = UITabBarAppearance()
        for layout in [bar.stackedLayoutAppearance, bar.inlineLayoutAppearance, bar.compactInlineLayoutAppearance] {
            layout.normal.badgeTextAttributes = [.foregroundColor: UIColor(Color.onAttention)]
            layout.selected.badgeTextAttributes = [.foregroundColor: UIColor(Color.onAttention)]
            layout.normal.badgeBackgroundColor = UIColor(Color(Tokens.Status.attention))
            layout.selected.badgeBackgroundColor = UIColor(Color(Tokens.Status.attention))
        }
        UITabBar.appearance().standardAppearance = bar
    }

    private var serverProblem: Bool { serversNeedAttention(servers.connections.connections.map { ServerStanding(of: $0) }) }

    /// What the round button does: it is a tab to the system, but it is never selected (`ActionTabGate`), so the person stays where they were.
    private func act() {
        if wide, tab == .servers { addingServer = true } else { newSession(only: nil) }
    }

    private var selection: Binding<PhoneTab> {
        Binding(get: { narrow }, set: { picked in
            guard picked == .action else { return tab = picked }
            act()
        })
    }

    /// The tab an iPhone's bar shows; the places that are not one of its tabs are over Sessions.
    private var narrow: PhoneTab { [.fleet, .projects].contains(tab) ? tab : .sessions }

    /// The stack of a tab of the iPhone's bar.
    private func stack(_ tab: PhoneTab) -> Binding<NavigationPath> {
        switch tab {
        case .fleet: $fleetPath
        case .projects: $projectsPath
        case .sessions, .servers, .settings, .action: $sessionsPath
        }
    }

    /// A large iPhone on its side is wide but not tall, and keeps its tabs.
    private var wide: Bool { width == .regular && height == .regular }
    private var openKey: SessionKey? { list.viewing ?? (tab == .sessions && sessionsPath.isEmpty == false ? shown : nil) }

    private var openDraft: NewChat? { sessionsPath.isEmpty ? nil : shownDraft?.place.chat }
    /// The sessions that wait for the person besides the one open, for a chat with the sidebar out of sight.
    private var waitingBeside: Int { max(0, list.waiting - (openKey.flatMap { list.row(for: $0) }?.status == .needsYou ? 1 : 0)) }

    var body: some View {
        Group {
            if wide { split } else { tabs }
        }
        .environment(\.wideLayout, wide)
        .environment(\.chatHandover, conversations)
        .onChange(of: list.viewing) { if let now = list.viewing { shown = now } }
        .environment(\.shell, ShellActions(openServers: openServers, openFleet: openFleet, newSession: { newSession(only: $0) }, addProject: addProject, startSession: startSession, newChat: { newChat($0) }, forgetDraft: forgetDraft, forgetSessionDraft: { conversations.discardDraft(of: $0) }, call: { calling = Calling(record: $0) }))
        // held by a view that stays: the page it starts from, and all of `split` and `tabs`, are made again when the phone folds, and that would hang up
        .background {
            Color.clear.fullScreenCover(item: $calling) { calling in
                if let record = calling.record { CallScreen(record).themed() } else { CallShowcase().themed() }
            }
        }
        .background { Color.clear.fullScreenCover(isPresented: $addingServer) { OnboardingView(servers: servers, adding: true) { addingServer = false }.themed() } }
        .removeConfirmation($removing)
        .onChange(of: wide, initial: true) { placePages() }
        .onChange(of: servers.connections.shown.map(\.id), initial: true) { servers.fleet.sync() }
        .onChange(of: tab == .fleet, initial: true) { servers.fleet.watch(tab == .fleet) }
        .sheet(item: $picking) { picking in
            NewSessionFlow(servers: servers, picker: picking.picker, colors: servers.hostColors, opening: picking.opening) { pick($0, on: picking.picker) }.themed()
        }
        .onChange(of: lock.locked, initial: true) { list.covered = lock.locked }
        .task {
            // a deleted session's transcript goes at once, without waiting for its server's next list
            list.actions.didDeleteSession = { [keeper = servers.cacheKeeper] key in Task { await keeper?.deleted(key) } }
            list.start(following: .shared)
        }
        .task(id: picker.answering) { await picker.refresh() }
        .task { await playFixture() }
        .task { openFixtureScreen() }
    }

    /// A wide screen (iPad, an open iPhone Duo): the sessions stay at the left, as the Mac's sidebar, and the rest opens beside them. The tab and the stacks are the narrow screen's own, so folding the phone or narrowing the window keeps the place.
    private var split: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Group {
                if tab == .fleet {
                    FleetScreen(servers: servers, list: list, path: $fleetSidebarPath, pages: pages($fleetSidebarPath), only: $fleetOnly, openBeside: { showEpic($0) })
                } else {
                    SessionsScreen(servers: servers, list: list, path: $sidebarPath, pages: pages($sidebarPath), openKey: openKey, openDraft: openDraft, openBeside: { show($0) })
                }
            }
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    SidebarFoot(tab: $tab, serverProblem: serverProblem, epicsWaiting: servers.fleet.waiting, icon: icons.tab, actionIcon: icons.action(adding: tab == .servers), act: act)
                }
                .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 420)
        } detail: {
            Group { switch tab {
            case .sessions, .action:
                NavigationStack(path: $sessionsPath) {
                    EmptyStateView(icon: .messages, title: Copy.phoneWideEmptyTitle(), line: Copy.phoneWideEmptyLine(), action: (Copy.phoneNewSessionTitle(), { newSession(only: nil) }), actionStyle: .glass)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .themedWindowBackground()
                        .chatDestinations(servers: servers, list: list, besideList: sessionsPath.count <= 1)
                        // a page of the side menu opened over a chat when the screen was narrow
                        .modifier(pages($sessionsPath))
                        // a folder open when the screen was narrow is still under its chat
                        .folderDestinations(servers: servers, list: list, open: { sessionsPath.append($0) })
                }
                .opensChats($sessionsPath)
            case .fleet:
                NavigationStack(path: $fleetPath) {
                    EmptyStateView(icon: .send, title: Copy.phoneFleetEmptyTitle(), line: Copy.phoneFleetEmptyLine())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .themedWindowBackground()
                        .chatDestinations(servers: servers, list: list)
                        .epicDestinations(servers: servers, path: $fleetPath, besideList: fleetPath.count <= 1)
                        .modifier(pages($fleetPath))
                }
                .opensChats($fleetPath)
            case .projects: ProjectsScreen(servers: servers, list: list, picker: picker, path: $projectsPath, checks: checks)
            case .servers: ServersView(servers: servers, list: list, picker: picker, path: $serversPath, checks: checks, removing: $removing)
            case .settings: SettingsScreen(servers: servers, list: list, path: $settingsPath)
            } }
            .environment(\.sidebarSaysNotices, sidebarCovers == false && columns != .detailOnly)
        }
        .navigationSplitViewStyle(.balanced)
        .environment(\.waitingBeside, sidebarCovers || columns == .detailOnly ? WaitingBeside(count: waitingBeside) { columns = .all } : nil)
        .onGeometryChange(for: Bool.self) { $0.size.width < 750 } action: { covers in
            sidebarCovers = covers
            // with nothing open the list is what the person came for
            columns = covers == false || (tab == .sessions && sessionsPath.isEmpty) || (tab == .fleet && fleetPath.isEmpty) ? .all : .detailOnly
        }
        // Fleet is in the sidebar itself, so it stays while it turns into Fleet's list and back
        .onChange(of: tab) { old, new in if sidebarCovers { columns = new == .fleet || (old == .fleet && new == .sessions) ? .all : .detailOnly } }
    }

    /// Opens a session beside the sidebar, in the place of what was there.
    private func show(_ route: some Hashable) {
        still {
            tab = .sessions
            shown = nil
            shownDraft = route as? NewChatRoute
            sessionsPath = NavigationPath([route])
        }
        if sidebarCovers { columns = .detailOnly }
    }

    /// Opens an epic beside Fleet's list, in the place of what was there.
    private func showEpic(_ epic: EpicRef) {
        still { fleetPath = NavigationPath([epic]) }
        if sidebarCovers { columns = .detailOnly }
    }

    private var tabs: some View {
        SideMenu(open: $menuOpen, canOpen: stack(narrow).wrappedValue.isEmpty) {
            HostsMenu(
                servers: servers, list: list, checks: checks, open: menuOpen, removing: $removing,
                openHost: { openPage(.servers, NavigationPath([$0])) }, addHost: { addingServer = true }, openSettings: { openPage(.settings, NavigationPath([SettingsHome()])) })
        } page: {
            TabView(selection: selection) {
                Tab(value: PhoneTab.sessions) { SessionsScreen(servers: servers, list: list, path: $sessionsPath, pages: pages($sessionsPath)) } label: { icons.tab(.sessions) }
                    .badge(list.waiting)
                    .accessibilityLabel(PhoneTab.sessions.label)
                Tab(value: PhoneTab.fleet) { FleetScreen(servers: servers, list: list, path: $fleetPath, pages: pages($fleetPath), only: $fleetOnly) } label: { icons.tab(.fleet) }
                    .badge(servers.fleet.waiting)
                    .accessibilityLabel(PhoneTab.fleet.label)
                Tab(value: PhoneTab.projects) { ProjectsScreen(servers: servers, list: list, picker: picker, path: $projectsPath, checks: checks) } label: { icons.tab(.projects) }
                    .accessibilityLabel(PhoneTab.projects.label)
                Tab(value: PhoneTab.action, role: .prominent) { Color.clear } label: { icons.action(adding: false) }
                    .accessibilityLabel(PhoneTab.action.label)
            }
            .background(ActionTabGate(act: act))
            .environment(\.sideMenu, SideMenuOpener(attention: serverProblem) { menuOpen = true })
        }
        .keptPermissionsAlert()
        .onChange(of: over.map { stack($0.tab).wrappedValue.isEmpty }) { _, left in if left == true { leftPage() } }
    }

    private func pages(_ path: Binding<NavigationPath>) -> MenuPages { MenuPages(servers: servers, list: list, picker: picker, checks: checks, path: path) }

    /// Opens a page of the side menu over the tab the person is in, under the menu that leaves.
    private func openPage(_ place: PhoneTab, _ path: NavigationPath) {
        let on = narrow
        // the page before left a moment ago, and what it was over is still to come back
        let pending = over?.tab == on ? over?.kept ?? NavigationPath() : NavigationPath()
        still {
            over = MenuPage(place: place, tab: on, kept: pending)
            stack(on).wrappedValue = path
        }
        menuOpen = false
    }

    /// The person went back from a page of the side menu: what it was over comes back.
    private func leftPage() {
        guard let page = over else { return }
        let next = page.under ?? page.kept
        guard next.isEmpty == false else { return over = nil }
        Task {
            // a stack drops what it is given while it still goes back
            try? await Task.sleep(for: .milliseconds(600))
            // unfolded meanwhile, or another page opened
            guard over?.id == page.id else { return }
            let back = stack(page.tab)
            over = page.under != nil && back.wrappedValue.isEmpty ? MenuPage(place: page.place, tab: page.tab, kept: page.kept) : nil
            if back.wrappedValue.isEmpty { back.wrappedValue = next }
        }
    }

    /// Remote Hosts and Settings are beside the sidebar on a wide screen and over a tab on a narrow one, so as the screen changes their page moves with what it is showing.
    private func placePages() {
        menuOpen = false
        if wide {
            guard let page = over else { return }
            let path = stack(page.tab).wrappedValue
            still {
                over = nil
                // Settings itself is the root there, and what was over it cannot be told apart from it
                if page.place == .servers { serversPath = path } else { settingsPath = NavigationPath() }
                stack(page.tab).wrappedValue = page.kept
                tab = page.place
            }
        } else if tab == .settings || tab == .servers {
            let place = tab
            let path = place == .servers ? serversPath : settingsPath.isEmpty ? NavigationPath([SettingsHome()]) : settingsPath
            still {
                tab = .sessions
                guard path.isEmpty == false else { return }
                over = MenuPage(place: place, tab: .sessions, kept: sessionsPath, under: place == .settings && settingsPath.isEmpty == false ? NavigationPath([SettingsHome()]) : nil)
                sessionsPath = path
            }
        }
    }

    private func newSession(only: String?, opening: PickerRoute.Start? = nil) {
        picking = Picking(picker: NewSessionPicker(connections: servers.connections, only: only, sharing: picker), opening: opening)
    }

    private func addProject(_ start: PickerRoute.Start) {
        switch start { case .folder(let host), .newProject(let host): newSession(only: host, opening: start) }
    }

    private func startSession(_ start: NewChatStart) {
        if wide, case .draft(let row) = start, openDraft?.holds(row) == true {
            tab = .sessions
            if sidebarCovers { columns = .detailOnly }
        } else {
            push(NewChatRoute(chat: newChat(start)))
        }
    }

    private func forgetDraft(_ row: NewSessionDraftRow) {
        let open = openDraft?.holds(row) == true
        picker.forget(row, open: openDraft)
        if open { still { sessionsPath = NavigationPath() } }
    }

    private func newChat(_ start: NewChatStart) -> NewChat {
        NewChat(picker: NewSessionPicker(connections: servers.connections, sharing: picker), start: start)
    }

    private func still(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// The sheet leaves and the new session's chat is there under it, already pushed.
    private func pick(_ choice: NewChatChoice, on picker: NewSessionPicker) {
        still { push(NewChatRoute(chat: NewChat(picker: picker, start: .chosen(choice)))) }
        picking = nil
    }

    /// Pushes on the stack of the tab on screen (the round button is never the selected one).
    private func push(_ route: some Hashable) {
        if wide { return show(route) }
        switch tab {
        case .sessions, .action, .servers, .settings: sessionsPath.append(route)
        case .fleet: fleetPath.append(route)
        case .projects: projectsPath.append(route)
        }
    }

    /// Fixture mode's `--fixture-new <picker|folder|new-project|write|branch|agent>`: the sheet (or one of its `+` screens), or the chat of a new session in `--fixture-project`, with what is asked written and sent as a person would, so each screen can be looked at with no tapping.
    private func playFixture() async {
        let script = servers.script
        guard servers.fixtureMode, let step = script.newSession else { return }
        if step == "picker" { return newSession(only: nil) }
        if step == "folder" || step == "new-project" {
            for _ in 0..<100 where picker.folderHosts.isEmpty && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
            guard let host = picker.folderHosts.first?.id else { return }
            await picker.projectsModel(for: host)?.refresh()
            return newSession(only: nil, opening: step == "folder" ? .folder(host: host) : .newProject(host: host))
        }
        // the fixture servers connect a moment after launch; the picker reads them as they do
        func find() -> PickerProject? { picker.sections.flatMap(\.projects).first { $0.row.name == (script.project ?? "carrier") } }
        for _ in 0..<100 where find() == nil && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let found = find() else { return }
        let chat = newChat(.chosen(.project(found)))
        push(NewChatRoute(chat: chat))
        guard let draft = chat.draft else { return }
        // the screen loads the draft; what the script does waits for it
        while draft.workspace == nil, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
        if script.worktree { await draft.useWorktree(true) }
        if let text = script.text { draft.text = text }
        if script.send {
            try? await Task.sleep(for: .milliseconds(500))
            await chat.send()
        }
    }

    /// Fleet's list with one host's epics; with a single host there is nothing to leave out.
    private func openFleet(_ id: String) {
        fleetOnly = servers.fleet.rows.count > 1 ? id : nil
        still {
            // the host's page this comes from leaves the tab it was over
            if let page = over {
                over = nil
                stack(page.tab).wrappedValue = page.kept
            }
            servers.fleet.viewing = nil
            fleetPath = NavigationPath()
            tab = .fleet
        }
    }

    /// Goes to that host's page, or to the hosts when none is named.
    private func openServers(_ id: String?) {
        if wide {
            if let id { serversPath = NavigationPath([id]) }
            tab = .servers
            if sidebarCovers { columns = .detailOnly }
        } else if let id {
            push(id)
        } else {
            menuOpen = true
        }
    }

    /// Fixture mode only: the screen `--fixture-open` names, so the Simulator can show it with no taps.
    private func openFixtureScreen() {
        if servers.fixtureMode, wide == false, servers.script.tab == .servers { menuOpen = true }
        guard servers.fixtureMode, let screen = servers.script.open else { return }
        let connection = servers.connections.connections.first { servers.script.openName == nil ? $0.isLocal == false : $0.name == servers.script.openName }
        guard let connection, case .remote(let record) = connection.choice else { return }
        var path = NavigationPath()
        switch screen {
        case .servers, .remove: break
        case .code: path.append(CodeShowcase.Route())
        case .feed: path.append(FeedShowcase.Route())
        case .call: return calling = Calling(record: nil)
        case .add: return addingServer = true
        // the page opens its Edit sheet itself
        case .server, .edit, .icon, .calls: path.append(connection.id)
        case .usage: path.append(connection.id); path.append(ServersView.Route.usage(connection.id))
        case .projects: path.append(connection.id); path.append(ServersView.Route.projects(connection.id))
        case .network: path.append(connection.id); path.append(ServersView.Route.network(connection.id))
        }
        if wide {
            serversPath = path
            tab = .servers
        } else if path.isEmpty {
            menuOpen = true
        } else {
            openPage(.servers, path)
        }
        if screen == .remove { removing = record }
    }
}

import CarrierCore
import CarrierUI
import SwiftUI

/// The Remote Hosts tab: every host with its icon and color, address, state and version, the ones that need something in a group of their own on top, and the app's version at the end.
/// A pull looks at every host again, a swipe from the left reconnects one and a swipe from the right removes it. Nothing is in the top bar: the round button of the tab bar adds a host (`adding`, the onboarding's connect step as a full view).
/// A host opens its page (`ServerPage`), and the stack holds everything that page leads to; the shell owns `path`, so a host's "View host" in Sessions can open one.
struct ServersView: View {
    let servers: PhoneServers
    let list: SessionsList
    let picker: NewSessionPicker
    @Binding var path: NavigationPath
    @Binding var adding: Bool
    @Environment(\.shell) private var shell
    @State private var checks = ServerChecks()
    @State private var removing: ServerRecord?
    /// While the hosts are looked at again, what needed attention before: a row does not jump to the other group just because it is being asked.
    @State private var held: Set<String>?

    /// The screens fixture mode opens on at launch (`--fixture-open`), for a screenshot.
    enum Screen: String { case servers, server, usage, network, edit, icon, add, remove, code, feed, call, calls, projects }

    /// What a host's page pushes, by the host's id.
    enum Route: Hashable { case sessions(String), projects(String), usage(String), network(String) }

    private var needing: Set<String> {
        Set(servers.connections.connections.filter { ServerStanding(of: $0, check: checks.latest[$0.id]).needsAttention }.map(\.id))
    }

    var body: some View {
        NavigationStack(path: $path) { screen }
            .opensChats($path)
            .keptPermissionsAlert()
            .fullScreenCover(isPresented: $adding) { OnboardingView(servers: servers, adding: true) { adding = false }.themed() }
            .removeConfirmation($removing)
            .task { openFixtureScreen() }
    }

    private var screen: some View {
        let attention = held ?? needing
        let hosts = servers.connections.connections
        return ThemedList {
            if attention.isEmpty {
                Section { rows(hosts) }
            } else {
                group(Copy.phoneHostsNeedAttention(), hosts.filter { attention.contains($0.id) })
                group(Copy.phoneServerConnected(), hosts.filter { attention.contains($0.id) == false })
            }
            if servers.fixtureMode {
                Section {
                    NavigationLink("Showcase (fixture mode)") { Showcase().toolbarVisibility(.hidden, for: .tabBar) }
                    NavigationLink("Code and diffs (fixture mode)", value: CodeShowcase.Route())
                    NavigationLink("The feed's work (fixture mode)", value: FeedShowcase.Route())
                    Button("A call (fixture mode)") { shell.call(nil) }
                }
            }
            Section {} footer: {
                Text(AppVersion.line()).scaledFont(12).foregroundStyle(.tertiary).frame(maxWidth: .infinity).padding(.top, Tokens.Space.s8)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .smoothly(value: attention)
        .refreshable { await reconnect(servers.connections.connections) }
        .screenTitle(Copy.phoneServersLabel())
        .navigationDestination(for: String.self) { id in
            if let connection = servers.connections.connection(for: id) {
                ServerPage(connection: connection, servers: servers, list: list, picker: picker, checks: checks, removed: { path = NavigationPath() })
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        .navigationDestination(for: Route.self) { destination($0).toolbarVisibility(.hidden, for: .tabBar) }
        .projectDestinations(servers: servers, list: list, picker: picker)
        .chatDestinations(servers: servers, list: list)
        .navigationDestination(for: CodeShowcase.Route.self) { _ in CodeShowcase().toolbarVisibility(.hidden, for: .tabBar) }
        .navigationDestination(for: FeedShowcase.Route.self) { _ in FeedShowcase().toolbarVisibility(.hidden, for: .tabBar) }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .sessions(let id):
            SessionsByStatePage(title: { Copy.phoneHostAllSessions() }, rows: { list.allRows.filter { $0.host == id && $0.archived == false } })
        case .projects(let id):
            HostProjectsPage(host: id, list: list, picker: picker)
        case .usage(let id):
            if let connection = servers.connections.connection(for: id) { HostUsagePage(connection: connection, servers: servers) }
        case .network(let id):
            if let connection = servers.connections.connection(for: id) { HostNetworkPage(connection: connection, checks: checks) }
        }
    }

    private func group(_ title: String, _ hosts: [HostConnection]) -> some View {
        Section {
            rows(hosts)
        } header: {
            CountHeader(title: title, count: hosts.count)
        }
    }

    private func rows(_ hosts: [HostConnection]) -> some View {
        ForEach(hosts) { connection in
            if case .remote(let record) = connection.choice {
                NavigationLink(value: connection.id) { ServerRow(connection: connection, record: record, check: checks.latest[connection.id]) }
                    .swipeActions(edge: .leading) {
                        Button(Copy.phoneServerReconnect()) { Task { await reconnect([connection]) } }.tint(.accentColor)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(Copy.phoneServerRemoveSwipe(), role: .destructive) { removing = record }
                    }
                    .task(id: connection.reach) { await checks.look(connection) }
            }
        }
    }

    /// Looks at each of `hosts` again, at once.
    private func reconnect(_ hosts: [HostConnection]) async {
        held = needing
        defer { held = nil }
        let looks = hosts.map { connection in
            Task {
                await connection.check()
                await checks.look(connection)
            }
        }
        for look in looks { await look.value }
    }

    /// Fixture mode only: the screen `--fixture-open` names, so the Simulator can show it with no taps.
    private func openFixtureScreen() {
        guard servers.fixtureMode, let screen = servers.script.open else { return }
        let connection = servers.connections.connections.first { servers.script.openName == nil ? $0.isLocal == false : $0.name == servers.script.openName }
        guard let connection, case .remote(let record) = connection.choice else { return }
        switch screen {
        case .servers: break
        case .code: path.append(CodeShowcase.Route())
        case .feed: path.append(FeedShowcase.Route())
        case .call: shell.call(nil)
        // the page opens its Edit sheet itself
        case .server, .edit, .icon, .calls: path.append(connection.id)
        case .usage: path.append(connection.id); path.append(Route.usage(connection.id))
        case .projects: path.append(connection.id); path.append(Route.projects(connection.id))
        case .network: path.append(connection.id); path.append(Route.network(connection.id))
        case .add: adding = true
        case .remove: removing = record
        }
    }
}

/// One server: its tile with the state's dot, its name, and under it the address and version when it answers, or what is wrong, in orange when the person has to act.
private struct ServerRow: View {
    let connection: HostConnection
    let record: ServerRecord
    let check: ServerCheck?

    var body: some View {
        let standing = ServerStanding(of: connection, check: check)
        HStack(spacing: Tokens.Space.s12) {
            ServerTile(icon: record.icon, color: record.color, dot: standing.dot)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(record.name).scaledFont(15, weight: .medium).lineLimit(1)
                detail(standing)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if record.hidden { Glyph(.eyeOff, size: 14).foregroundStyle(.tertiary).accessibilityHidden(true) }
        }
        .padding(.vertical, Tokens.Space.s2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(record.hidden ? Copy.phoneServerHidden() : "")
    }

    @ViewBuilder private func detail(_ standing: ServerStanding) -> some View {
        if case .connected(let version) = standing {
            Text([record.shownAddress, version].compactMap { $0 }.joined(separator: " · ")).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
        } else if standing == .checking {
            Text(record.shownAddress).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
        } else {
            // the state the person has to act on is timed live: "2 min ago" keeps counting while the view is open
            TimelineView(.everyMinute) { context in
                Text(standing.words(now: context.date)).scaledFont(12).foregroundStyle(standing.needsPerson ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).lineLimit(1)
            }
        }
    }
}

/// A server's tile: its icon in its color (grey with none), and the dot of its state at the corner.
struct ServerTile: View {
    let icon: HostIcon
    let color: HostColor?
    var size: AvatarSize = .lg
    var dot: Color?

    var body: some View {
        Avatar(size: size, fill: color.map { .soft($0.swatch, opacity: 0.2) } ?? .neutral, badge: dot.map { AvatarBadge.dot($0) }) { side in
            ServerGlyph(icon: icon, size: side).foregroundStyle(color?.textColor ?? Color.secondary)
        }
        .accessibilityHidden(true)
    }
}

extension ServerStanding {
    /// The dot of a host's state: green when it answers, orange when something needs the person, grey while it is being looked at or does not answer.
    var dot: Color {
        if case .connected = self { .green } else { needsPerson ? .orange : Color(.systemGray3) }
    }
}

extension ServerRecord {
    /// The address as a row says it: the host, and the port only when it is not the one every server uses.
    var shownAddress: String {
        let host = url.host(percentEncoded: false) ?? url.absoluteString
        guard let port = url.port, port != 47770 else { return host }
        return "\(host):\(port)"
    }
}

extension ServerRecord {
    /// The whole address, as the page shows it: the host and its port, with `wss://` when the server is reached over TLS.
    var fullAddress: String {
        let host = url.host(percentEncoded: false) ?? url.absoluteString
        let port = url.port.map { ":\($0)" } ?? ""
        return url.scheme == "wss" ? "wss://" + host + port : host + (url.port == nil ? ":47770" : port)
    }
}

/// What a look at each server's `/info` found, kept while the Remote Hosts view is open: the one thing the connection does not say is a protocol the app does not speak, and its pages read the version, the protocol and how long the answer took from here.
@MainActor @Observable final class ServerChecks {
    private(set) var latest: [String: ServerCheck] = [:]
    /// How long the last `/info` took to be answered, in milliseconds; none for a server that did not.
    private(set) var millis: [String: Int] = [:]

    /// Looks at the server of `connection` and keeps what it found. A look that was cancelled (the row left the screen) is not kept as "no answer".
    func look(_ connection: HostConnection) async {
        guard case .remote(let record) = connection.choice else { return }
        let began = ContinuousClock.now
        let found = await checkServer(record)
        let took = Int((ContinuousClock.now - began) / .milliseconds(1))
        guard Task.isCancelled == false else { return }
        latest[connection.id] = found
        millis[connection.id] = if case .answered = found { took } else { nil }
    }
}

/// "Carrier 1.0 (12) · iOS 27.2", from the app's bundle and the system.
enum AppVersion {
    static func line(bundle: Bundle = .main) -> String {
        Copy.phoneAppVersion(
            version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "", os: UIDevice.current.systemVersion)
    }
}

extension View {
    /// Asks before a server is removed: what goes (the server's entry here and its token), and what does not (the server itself).
    func removeConfirmation(_ record: Binding<ServerRecord?>, then: @escaping () -> Void = {}) -> some View {
        confirmationDialog(
            record.wrappedValue.map { Copy.phoneServerRemoveTitle(name: $0.name) } ?? "", isPresented: Binding(get: { record.wrappedValue != nil }, set: { if $0 == false { record.wrappedValue = nil } }),
            titleVisibility: .visible, presenting: record.wrappedValue
        ) { server in
            Button(Copy.phoneServerRemove(), role: .destructive) {
                HostConnections.shared.remove(server)
                then()
            }
        } message: { _ in
            Text(Copy.phoneServerRemoveDetail())
        }
    }
}

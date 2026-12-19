import CarrierCore
import CarrierUI
import SwiftUI

/// The Servers view: every server with its icon and color, address, state and version, the + that adds one (the onboarding's server step as a full view), a swipe that removes, and the app's version at the end.
/// It opens from the server icon in Sessions. A server opens its page (`ServerPage`).
struct ServersView: View {
    let servers: PhoneServers
    @Environment(\.dismiss) private var dismiss
    @State private var checks = ServerChecks()
    @State private var adding = false
    @State private var removing: ServerRecord?
    @State private var path: NavigationPath

    /// `opening` is the id of a server whose page the view opens on (a host's "View server" in Sessions), or nil for the list.
    init(servers: PhoneServers, opening: String? = nil) {
        self.servers = servers
        _path = State(initialValue: opening.map { NavigationPath([$0]) } ?? NavigationPath())
    }

    /// The solid fill of a row, as the onboarding's cards: rows stay solid, glass is for the controls.
    static let card = Color.primary.opacity(0.06)

    /// The screens fixture mode opens on at launch (`--fixture-open`), for a screenshot.
    enum Screen: String { case servers, server, icon, add, remove, code, feed }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ForEach(servers.connections.connections) { connection in
                        if case .remote(let record) = connection.choice {
                            NavigationLink(value: connection.id) { ServerRow(connection: connection, record: record, check: checks.latest[connection.id]) }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(Copy.phoneServerRemoveSwipe(), role: .destructive) { removing = record }
                                }
                                .task(id: connection.reach) { await checks.look(connection) }
                        }
                    }
                }
                .listRowBackground(Self.card)
                SecurityGroup()
                if servers.fixtureMode {
                    Section {
                        NavigationLink("Showcase (fixture mode)") { Showcase() }
                        NavigationLink("Code and diffs (fixture mode)", value: CodeShowcase.Route())
                        NavigationLink("The feed's work (fixture mode)", value: FeedShowcase.Route())
                    }
                    .listRowBackground(Self.card)
                }
                Section {} footer: {
                    Text(AppVersion.line()).scaledFont(12).foregroundStyle(.tertiary).frame(maxWidth: .infinity).padding(.top, Tokens.Space.s8)
                }
            }
            .scrollContentBackground(.hidden)
            .themedWindowBackground()
            .navigationTitle(Copy.phoneServersLabel())
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in
                if let connection = servers.connections.connection(for: id) { ServerPage(connection: connection, checks: checks) }
            }
            .navigationDestination(for: CodeShowcase.Route.self) { _ in CodeShowcase() }
            .navigationDestination(for: FeedShowcase.Route.self) { _ in FeedShowcase() }
            .navigationDestination(for: ServerIconColorPicker.Route.self) { route in
                if let connection = servers.connections.connection(for: route.id), case .remote(let record) = connection.choice { ServerIconColorPicker(record: record) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Glyph(.close, size: 16) }.accessibilityLabel(Copy.phoneServersClose())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Glyph(.plus, size: 18) }.accessibilityLabel(Copy.phoneAddServer())
                }
            }
        }
        .fullScreenCover(isPresented: $adding) { AddServerView(servers: servers) }
        .removeConfirmation($removing)
        .task { openFixtureScreen() }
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
        case .server: path.append(connection.id)
        case .icon: path.append(connection.id); path.append(ServerIconColorPicker.Route(id: connection.id))
        case .add: adding = true
        case .remove: removing = record
        }
    }
}

/// One server: its tile with the state's dot, its name, and under it the address and version when it answers, or what is wrong in orange.
private struct ServerRow: View {
    let connection: HostConnection
    let record: ServerRecord
    let check: ServerCheck?

    var body: some View {
        let standing = ServerStanding(of: connection, check: check)
        HStack(spacing: Tokens.Space.s12) {
            ServerTile(icon: record.icon, color: record.color, dot: standing.dot)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(record.name).scaledFont(17, weight: .semibold).lineLimit(1)
                detail(standing)
            }
            if record.hidden { Glyph(.eyeOff, size: 14).foregroundStyle(.tertiary).accessibilityHidden(true) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(record.hidden ? Copy.phoneServerHidden() : "")
    }

    @ViewBuilder private func detail(_ standing: ServerStanding) -> some View {
        if case .connected(let version) = standing {
            Text([record.shownAddress, version].compactMap { $0 }.joined(separator: " · ")).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
        } else if standing == .checking {
            Text(record.shownAddress).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
        } else {
            // the state the person has to act on is timed live: "2 min ago" keeps counting while the view is open
            TimelineView(.everyMinute) { context in
                Text(standing.words(now: context.date)).scaledFont(13).foregroundStyle(.orange).lineLimit(1)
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
    /// The dot at a server's tile: green when it answers, orange when something needs the person, grey while it is being looked at.
    var dot: Color {
        switch self {
        case .connected: .green
        case .checking: Color(.systemGray3)
        default: .orange
        }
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

/// What a look at each server's `/info` found, kept while the Servers view is open: the one thing the connection does not say is a protocol the app does not speak, and the page reads the version and protocol from here.
@MainActor @Observable final class ServerChecks {
    private(set) var latest: [String: ServerCheck] = [:]

    /// Looks at the server of `connection` and keeps what it found. A look that was cancelled (the row left the screen) is not kept as "no answer".
    func look(_ connection: HostConnection) async {
        guard case .remote(let record) = connection.choice else { return }
        let found = await checkServer(record)
        guard Task.isCancelled == false else { return }
        latest[connection.id] = found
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
                ServerRegistry.shared.remove(server)
                then()
            }
        } message: { _ in
            Text(Copy.phoneServerRemoveDetail())
        }
    }
}

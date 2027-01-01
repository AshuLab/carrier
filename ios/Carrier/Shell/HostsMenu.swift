import CarrierCore
import CarrierUI
import SwiftUI

/// What the side menu of the iPhone holds: the hosts, with what each is doing or what is wrong with it, Add Remote Host and, at the foot, Settings.
/// A tap opens the page over the tab the person is in; a long press reconnects a host or removes it.
struct HostsMenu: View {
    let servers: PhoneServers
    let list: SessionsList
    let checks: ServerChecks
    let open: Bool
    @Binding var removing: ServerRecord?
    let openHost: (String) -> Void
    let addHost: () -> Void
    let openSettings: () -> Void
    @State private var height: CGFloat = 0

    private var hosts: [HostConnection] { servers.connections.connections }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Carrier").scaledFont(28, weight: .heavy).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Tokens.Space.s12)
                Text(sideMenuHostsLine(hosts.map { ServerStanding(of: $0, check: checks.latest[$0.id]) }))
                    .scaledFont(14).foregroundStyle(.secondary)
                    .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s16)
                ForEach(hosts) { host in
                    if case .remote(let record) = host.choice { row(host, record) }
                }
                Button(action: addHost) { place(.plus, Copy.phoneAddServer()) }.buttonStyle(MenuRowStyle())
                Spacer(minLength: Tokens.Space.s8)
                Divider().padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s8)
                Button(action: openSettings) { place(.settings, Copy.phoneSettingsTitle()) }.buttonStyle(MenuRowStyle())
            }
            .padding(.horizontal, Tokens.Space.s8).padding(.top, Tokens.Space.s16)
            // Settings is at the foot, or after the hosts when they do not fit
            .frame(minHeight: height, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .task(id: open) {
            guard open else { return }
            await look(hosts)
        }
    }

    @ViewBuilder private func row(_ host: HostConnection, _ record: ServerRecord) -> some View {
        let standing = ServerStanding(of: host, check: checks.latest[host.id])
        Button { openHost(host.id) } label: {
            HStack(spacing: Tokens.Space.s12) {
                ServerTile(icon: record.icon, color: record.color, dot: standing.dot)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(record.name).scaledFont(17, weight: .semibold).lineLimit(2)
                    // "2 min ago" keeps counting while the menu is open
                    TimelineView(.everyMinute) { context in
                        Text(sideMenuHostLine(standing, host: host.id, sessions: list.allRows, epics: servers.fleet.host(host.id)?.running ?? 0, now: context.date))
                            .scaledFont(13).foregroundStyle(standing.needsPerson ? AnyShapeStyle(Color.attention) : AnyShapeStyle(.secondary)).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if record.hidden { Glyph(.eyeOff, size: 14).foregroundStyle(.tertiary).accessibilityHidden(true) }
            }
        }
        .buttonStyle(MenuRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(record.hidden ? Copy.phoneServerHidden() : "")
        .contextMenu {
            Button { Task { await look([host]) } } label: { Label { Text(Copy.phoneServerReconnect()) } icon: { Image(systemName: "arrow.clockwise") } }
            Button(role: .destructive) { removing = record } label: { Label { Text(Copy.phoneServerRemove()) } icon: { Image(systemName: "trash") } }
        }
        switch standing {
        case .needsToken: fix(Copy.phoneMenuEnterToken(), prominent: true) { openHost(host.id) }
        case .notAnswering: fix(Copy.phoneTryAgain(), prominent: false) { Task { await look([host]) } }
        default: EmptyView()
        }
    }

    /// The one thing that gets the host going again, under its line.
    @ViewBuilder private func fix(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(title, action: action).font(.subheadline.weight(.semibold)).buttonBorderShape(.capsule).controlSize(.large)
        Group {
            if prominent {
                button.buttonStyle(.borderedProminent).tint(Color(Tokens.Status.attention)).foregroundStyle(Color.onAttention)
            } else {
                button.buttonStyle(.bordered).tint(.primary)
            }
        }
        .padding(.leading, Tokens.Space.s12 + 40 + Tokens.Space.s12).padding(.bottom, Tokens.Space.s8)
    }

    private func place(_ icon: AppIcon, _ title: String) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            Avatar(size: .lg, fill: .neutral) { Glyph(icon, size: $0) }.accessibilityHidden(true)
            Text(title).scaledFont(17, weight: .medium)
            Spacer(minLength: 0)
        }
    }

    private func look(_ hosts: [HostConnection]) async {
        let looks = hosts.map { host in
            Task {
                await host.check()
                await checks.look(host)
            }
        }
        for look in looks { await look.value }
    }
}

private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(.rect)
    }
}

/// What the side menu opens over a tab (a host's page and Settings, with what each leads to), for the root of that tab's stack.
struct MenuPages: ViewModifier {
    let servers: PhoneServers
    let list: SessionsList
    let picker: NewSessionPicker
    let checks: ServerChecks
    @Binding var path: NavigationPath
    /// The Projects tab has a project's pages already.
    var projects = true

    func body(content: Content) -> some View {
        let pages = content
            .hostDestinations(servers: servers, list: list, picker: picker, checks: checks, path: $path)
            .settingsDestinations(servers: servers)
        if projects { pages.projectDestinations(servers: servers, list: list, picker: picker) } else { pages }
    }
}

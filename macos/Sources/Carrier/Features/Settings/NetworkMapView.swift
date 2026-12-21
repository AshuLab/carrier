import CarrierCore
import CarrierUI
import SwiftUI

/// The Network map screen of the Server page: this Mac in the middle, who uses it at the left, what it uses at the right and the machines that do both under it. An arrow goes from who connects to who
/// accepts, in one colour for each direction, since access is one way. A machine opens what is known of it under the map. What goes where is `NetworkMap` and `NetworkMapLayout` (CarrierCore).
struct NetworkMapView: View {
    let go: (SettingsPlace) -> Void
    @Environment(\.pieceTheme) private var theme
    private let share = ServerShareModel.shared
    @AppStorage(Preference.sidebarHostColors) private var colors
    @State private var chosen: String?
    @State private var asking: ServerShareStatus.Device?
    @State private var width: CGFloat = 0
    private static let mac = Host.current().localizedName ?? Copy.serversThisMac()
    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    private var incoming: Color { theme.accent }
    private var outgoing: Color { HostColor.teal.swatch }
    private var bad: Color { ServerTone.bad.color }
    private var attention: Color { ServerTone.attention.color }

    var body: some View {
        let map = Self.map(share.status, colors: hostColors(colors))
        let machine = map.machines.first { $0.id == chosen }
        SettingsGroup(title: "") {
            VStack(spacing: Tokens.Space.s14) {
                drawing(map, NetworkMapLayout(map, width: width), chosen: machine)
                legend
                Text(Copy.serverMapFoot()).scaledFont(11).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity)
        }
        .problem(share.devicesFailure)
        .blockQuestion($asking)
        if let machine { NetworkMachineFacts(machine: machine, mac: Self.mac, asking: $asking, go: go) } else { thisMac }
    }

    /// The machines, read from what the server says of its devices and from the app's own connections to the hosts.
    static func map(_ status: ServerShareStatus?, colors: [String: HostColor]) -> NetworkMap {
        let hosts = HostConnections.shared.shown.compactMap { connection -> NetworkHost? in
            guard case .remote(let record) = connection.choice else { return nil }
            let sessions = AllSessions.shared.host(connection.id)?.active.filter(\.listed) ?? []
            return NetworkHost(
                id: connection.id, name: connection.name, url: record.url, icon: record.icon, color: colors[connection.id] ?? record.color, state: hostState(connection.reach, appVersion: appVersion),
                working: sessions.count { $0.state == .working }, needsYou: sessions.count { $0.state == .waiting })
        }
        // with sharing off nobody is connected, whatever was seen before; the ones kept out still are
        return NetworkMap(devices: status?.running == true ? status?.devices ?? [] : [], blocked: status?.blocked ?? [], hosts: hosts)
    }

    // MARK: - The drawing

    private func drawing(_ map: NetworkMap, _ layout: NetworkMapLayout, chosen: NetworkMachine?) -> some View {
        ZStack(alignment: .topLeading) {
            if width > 0 {
                Canvas { context, _ in
                    orbits(context, layout)
                    for line in layout.lines { draw(line, in: context, dimmed: chosen != nil && chosen?.id != line.machine) }
                }
                .accessibilityHidden(true)
                FlowLines(
                    lines: layout.lines.filter { $0.link.flows && (chosen == nil || chosen?.id == $0.machine) }.map { FlowLine(path: $0.path, color: color($0.link)) },
                    pulse: share.running ? layout.center : nil, pulseColor: incoming)
                heading(Copy.serverMapIn(), over: layout.leftColumn)
                heading(Copy.serverMapOut(), over: layout.rightColumn)
                middle.frame(width: layout.center.width, height: layout.center.height).position(x: layout.center.midX, y: layout.center.midY)
                ForEach(map.machines) { machine in
                    if let box = layout.boxes[machine.id] {
                        NetworkMachineBox(machine: machine, compact: map.compact && box.height < 50, chosen: machine.id == chosen?.id, attention: attention) { self.chosen = machine.id == chosen?.id ? nil : machine.id }
                            .opacity(chosen == nil || chosen?.id == machine.id ? 1 : 0.35)
                            .frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY)
                    }
                }
                if let box = layout.moreLeft { more(map.moreLeft, in: box) { go(SettingsPlace(.server, path: [ServerScreen.devices.rawValue])) } }
                if let box = layout.moreRight { more(map.moreRight, in: box) { go(SettingsPlace(.servers)) } }
                if map.left.isEmpty && map.bottom.isEmpty { nothing(share.running ? Copy.serverMapNobody() : Copy.serverMapClosed(), in: layout.leftColumn) }
                if map.right.isEmpty && map.bottom.isEmpty { nothing(Copy.serverMapNoHosts(), in: layout.rightColumn) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: layout.height)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }

    /// This Mac, with the Carrier mark: the accent while others may connect to it, grey while it only connects to others.
    private var middle: some View {
        Button { chosen = nil } label: {
            VStack(spacing: Tokens.Space.s2) {
                Image(nsImage: BrandLogo.mark).renderingMode(.template).resizable().scaledToFit().frame(width: 46).foregroundStyle(share.running ? AnyShapeStyle(incoming) : AnyShapeStyle(.secondary))
                    .padding(.bottom, Tokens.Space.s4)
                Text(Self.mac).scaledFont(12, weight: .medium).lineLimit(1).truncationMode(.middle)
                Text(share.running ? Copy.serversThisMac() : Copy.serverMapClientOnly()).scaledFont(11).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.Space.s8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.panel, style: .continuous).strokeBorder(chosen == nil ? incoming.opacity(0.6) : Color.primary.opacity(0.12), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func heading(_ text: String, over column: CGRect) -> some View {
        Text(text).sectionLabel().frame(width: column.width).position(x: column.midX, y: 8)
    }

    private func nothing(_ text: String, in column: CGRect) -> some View {
        Text(text).scaledFont(12).foregroundStyle(.secondary).frame(width: column.width).position(x: column.midX, y: column.midY)
    }

    private func more(_ count: Int, in box: CGRect, open: @escaping () -> Void) -> some View {
        Button(action: open) { Text(Copy.serverMapMore(count: count)).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()) }
            .buttonStyle(CarrierButtonStyle(.bare)).frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY)
    }

    private func color(_ link: NetworkLink) -> Color {
        switch link {
        case .incoming: incoming
        case .outgoing: outgoing
        case .down, .seen: .secondary
        case .blocked: bad
        }
    }

    private static func stroke(_ link: NetworkLink) -> StrokeStyle {
        switch link {
        case .incoming, .outgoing: StrokeStyle(lineWidth: 1.5)
        case .down, .blocked: StrokeStyle(lineWidth: 1.5, dash: [4, 4])
        case .seen: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 5])
        }
    }

    private func orbits(_ context: GraphicsContext, _ layout: NetworkMapLayout) {
        for (radius, dash) in [(CGFloat(88), [CGFloat]()), (104, [2, 7])] {
            let circle = Path(ellipseIn: CGRect(x: layout.center.midX - radius, y: layout.center.midY - radius, width: radius * 2, height: radius * 2))
            context.stroke(circle, with: .color(incoming.opacity(0.16)), style: StrokeStyle(lineWidth: 1, dash: dash))
        }
    }

    private func draw(_ line: NetworkLine, in context: GraphicsContext, dimmed: Bool) {
        var context = context
        context.opacity = dimmed ? 0.2 : line.link.flows ? 0.85 : 0.7
        context.stroke(Path(line.path), with: .color(color(line.link)), style: Self.stroke(line.link))
        switch line.link {
        case .blocked:
            let (at, arm) = (line.middle, CGFloat(4))
            var cross = Path()
            cross.move(to: CGPoint(x: at.x - arm, y: at.y - arm))
            cross.addLine(to: CGPoint(x: at.x + arm, y: at.y + arm))
            cross.move(to: CGPoint(x: at.x + arm, y: at.y - arm))
            cross.addLine(to: CGPoint(x: at.x - arm, y: at.y + arm))
            context.stroke(cross, with: .color(bad), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        case .seen: break
        default:
            // the tip, turned the way the line arrives
            let angle = atan2(line.to.y - line.bend2.y, line.to.x - line.bend2.x)
            var tip = Path()
            tip.addLines([CGPoint(x: 1, y: 0), CGPoint(x: -7, y: -4.5), CGPoint(x: -7, y: 4.5)])
            tip.closeSubpath()
            context.fill(tip.applying(CGAffineTransform(translationX: line.to.x, y: line.to.y).rotated(by: angle)), with: .color(color(line.link)))
        }
    }

    // MARK: - Under it

    private var legend: some View {
        FlowLayout(spacing: Tokens.Space.s14) {
            key(.incoming, Copy.serverMapIn())
            key(.outgoing, Copy.serverMapOut())
            key(.down, Copy.serversReachUnreachable())
            key(.blocked, Copy.serverMapBlocked())
            key(.seen, Copy.serverDevicesRecent())
            HStack(spacing: Tokens.Space.s6) {
                RoundedRectangle(cornerRadius: Tokens.Radius.tiny).strokeBorder(attention, lineWidth: 1.5).frame(width: 16, height: 10)
                Text(Copy.serverMapNeedsYouLegend())
            }
        }
        .scaledFont(11).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func key(_ link: NetworkLink, _ text: String) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 5))
                path.addLine(to: CGPoint(x: 22, y: 5))
            }
            .stroke(color(link), style: Self.stroke(link)).frame(width: 22, height: 10).accessibilityHidden(true)
            Text(text)
        }
    }

    /// What is known of this Mac, while no machine is chosen.
    private var thisMac: some View {
        let status = share.status
        return SettingsGroup(title: Self.mac) {
            NetworkFact(title: Copy.serverMapFactOthers(), value: share.running ? Copy.serverMapFactAllowed() : Copy.serverMapFactNotAllowed(), first: true)
            if let address = status.flatMap(serverShareAddress) { NetworkFact(title: Copy.serverMapFactAddress(), value: address) }
        }
    }
}

/// A machine of the map: its icon in its colour, its name and what goes on in it.
private struct NetworkMachineBox: View {
    let machine: NetworkMachine
    let compact: Bool
    let chosen: Bool
    let attention: Color
    let choose: () -> Void
    @Environment(\.pieceTheme) private var theme
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous)
        Button(action: choose) {
            HStack(spacing: Tokens.Space.s8) {
                icon
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(machine.title()).scaledFont(12, weight: .medium).lineLimit(1).truncationMode(.middle)
                    if compact == false { Text(machine.note()).scaledFont(11).foregroundStyle(machine.needsAttention ? AnyShapeStyle(attention) : AnyShapeStyle(.secondary)).lineLimit(1) }
                }
                Spacer(minLength: Tokens.Space.none)
                if compact, machine.needsAttention { Glyph(.warning, size: 12).foregroundStyle(attention).accessibilityHidden(true) }
            }
            .padding(.horizontal, Tokens.Space.s10).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(Color.primary.opacity(hovering ? 0.1 : 0.06)))
            .overlay(shape.strokeBorder(chosen ? theme.accent : needsYou ? attention : .clear, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .opacity(machine.host == nil && machine.incoming == .seen ? 0.6 : 1)
        .onPointerOver { hovering = $0 }
        .tooltip(machine.title() + " · " + machine.note())
        .accessibilityLabel(machine.title() + ", " + machine.note()).accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var needsYou: Bool { machine.host.map { $0.isDown == false && $0.needsYou > 0 } ?? false }

    @ViewBuilder private var icon: some View {
        if let host = machine.host {
            Avatar(size: AvatarSize(compact ? 22 : 28), fill: host.color.map { .soft($0.swatch, opacity: 0.3) } ?? .neutral) { side in
                hostIconImage(host.icon, side: side, theme: theme).foregroundStyle(host.color?.textColor ?? .secondary)
            }
        } else {
            Glyph(machine.blocked == nil ? machine.device?.icon ?? .desktop : .hand, size: compact ? 16 : 18).foregroundStyle(.secondary).frame(width: compact ? 22 : 28)
        }
    }
}

/// What is known of the chosen machine: first who sees and drives whose sessions, then how each gets to the other, and what can be done about it.
private struct NetworkMachineFacts: View {
    let machine: NetworkMachine
    let mac: String
    @Binding var asking: ServerShareStatus.Device?
    let go: (SettingsPlace) -> Void

    var body: some View {
        SettingsGroup(title: machine.title()) {
            Text(machine.sentence(mac: mac)).scaledFont(12).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            if let device = machine.device {
                NetworkFact(title: Copy.serverMapFactIn(), value: (device.isTunnel ? "" : "Tailscale · ") + device.detail())
                if device.isTunnel {
                    SettingsTabRow(title: Copy.serverMapStop(), detail: Copy.serverDeviceTunnelInfo(), wrapsDetail: true) {
                        Button { go(SettingsPlace(.server, path: [ServerScreen.devices.rawValue])) } label: { Text(Copy.serverDevicesTitle()) }.buttonStyle(CarrierButtonStyle())
                    }
                } else {
                    SettingsTabRow(title: Copy.serverMapStop(), detail: "") { ServerBlockButton(device: device, asking: $asking) }
                }
            }
            if let blocked = machine.blocked { SettingsTabRow(title: Copy.serverMapLetIn(), detail: "") { ServerAllowButton(device: blocked) } }
            if let host = machine.host {
                NetworkFact(title: Copy.serverMapFactOut(), value: host.url.absoluteString)
                if host.isDown {
                    SettingsTabRow(title: Copy.serverMapFactState(), detail: "") {
                        HStack(spacing: Tokens.Space.s8) {
                            Text(reason(host)).foregroundStyle(.secondary)
                            Button { go(SettingsPlace(.servers)) } label: { Text(Copy.serverMapOpenHosts()) }.buttonStyle(CarrierButtonStyle())
                        }
                    }
                } else {
                    NetworkFact(title: Copy.serverMapFactSessions(), value: host.note())
                }
            }
        }
    }

    private func reason(_ host: NetworkHost) -> String {
        switch host.state {
        case .refused: Copy.serversReachRefused()
        case .blocked: Copy.serversReachBlocked()
        default: Copy.serversReachUnreachable()
        }
    }
}

/// A thing that is so, with its value at the right.
private struct NetworkFact: View {
    let title: String
    let value: String
    var first = false

    var body: some View {
        SettingsTabRow(title: title, detail: "", first: first) { Text(value).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled) }
    }
}

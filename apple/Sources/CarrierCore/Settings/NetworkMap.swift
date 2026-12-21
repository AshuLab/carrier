import CoreGraphics
import Foundation

// The network map of Settings › Server (docs/macos/settings-server.md): the machines that use this Mac's server and the ones this Mac uses, where each is drawn and which way its lines go.
// Pure; `NetworkMapView` draws it. It says only what this Mac knows: never what other machines do among themselves.

/// A remote host as the map needs it.
public struct NetworkHost: Equatable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let icon: HostIcon
    public let color: HostColor?
    public let state: HostState
    public let working: Int
    public let needsYou: Int

    public init(id: String, name: String, url: URL, icon: HostIcon = .carrier, color: HostColor? = nil, state: HostState = .connected, working: Int = 0, needsYou: Int = 0) {
        (self.id, self.name, self.url, self.icon, self.color, self.state, self.working, self.needsYou) = (id, name, url, icon, color, state, working, needsYou)
    }

    /// This Mac is not getting through to it.
    public var isDown: Bool {
        switch state {
        case .unreachable, .refused, .blocked: true
        case .checking, .connected, .older, .sessionsDown: false
        }
    }
}

/// How a line is drawn. It runs from who connects to who accepts.
public enum NetworkLink: Equatable, Sendable {
    /// Someone uses this Mac now, or this Mac uses someone.
    case incoming, outgoing
    /// This Mac does not get through; a device that was here lately; one the person keeps out.
    case down, seen, blocked

    /// Something can travel along it.
    public var flows: Bool { self == .incoming || self == .outgoing }
}

/// One machine of the map, once, whatever it does with this Mac: it uses it (`device`, or `blocked` when it is kept out), this Mac uses it (`host`), or both.
public struct NetworkMachine: Equatable, Identifiable, Sendable {
    public let device: ServerShareStatus.Device?
    public let blocked: ServerShareStatus.BlockedDevice?
    public let host: NetworkHost?

    public init(device: ServerShareStatus.Device? = nil, blocked: ServerShareStatus.BlockedDevice? = nil, host: NetworkHost? = nil) { (self.device, self.blocked, self.host) = (device, blocked, host) }

    public var id: String { host?.id ?? device?.id ?? blocked?.id ?? "" }
    /// The way it takes into this Mac; nil when it takes none.
    public var incoming: NetworkLink? { blocked != nil ? .blocked : device.map { $0.connectedAt == nil ? .seen : .incoming } }
    /// The way this Mac takes into it.
    public var outgoing: NetworkLink? { host.map { $0.isDown ? .down : .outgoing } }
    /// Something in it waits for the person or does not work: it goes first, and its line is orange.
    public var needsAttention: Bool { blocked != nil || host.map { $0.isDown || $0.needsYou > 0 } ?? false }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String { host?.name ?? device?.title(bundle: bundle, locale: locale) ?? blocked?.name ?? "" }

    /// The line under its name: what goes on in a host, and since when a device is here.
    public func note(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let host { return host.note(bundle: bundle, locale: locale) }
        if blocked != nil { return Copy.serverMapBlocked(bundle: bundle, locale: locale) }
        guard let device else { return "" }
        if let connectedAt = device.connectedAt { return [device.isTunnel ? nil : "Tailscale", ago(connectedAt, now, bundle, locale)].compactMap { $0 }.joined(separator: " · ") }
        return Copy.serverMapSeen(ago: ago(device.lastSeenAt, now, bundle, locale), bundle: bundle, locale: locale)
    }

    /// Who sees and drives whose sessions, in plain words: access is one way, and an arrow alone does not say it.
    public func sentence(mac: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let name = title(bundle: bundle, locale: locale)
        guard host != nil else {
            return switch incoming {
            case .blocked: Copy.serverMapSaysBlocked(name: name, bundle: bundle, locale: locale)
            case .seen: Copy.serverMapSaysSeen(name: name, bundle: bundle, locale: locale)
            default: Copy.serverMapSaysIn(name: name, mac: mac, bundle: bundle, locale: locale)
            }
        }
        return switch incoming {
        case .blocked: Copy.serverMapSaysOutBlocked(mac: mac, name: name, bundle: bundle, locale: locale)
        case nil: Copy.serverMapSaysOut(mac: mac, name: name, bundle: bundle, locale: locale)
        default: Copy.serverMapSaysBoth(name: name, mac: mac, bundle: bundle, locale: locale)
        }
    }
}

extension NetworkHost {
    /// "2 working · 1 needs you", "Idle", or why this Mac does not get through.
    public func note(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch state {
        case .checking: return Copy.serversReachChecking(bundle: bundle, locale: locale)
        case .unreachable, .refused, .blocked: return Copy.serversReachUnreachable(bundle: bundle, locale: locale)
        case .connected, .older, .sessionsDown:
            let parts = [
                working > 0 ? Copy.serverMapWorking(count: working, bundle: bundle, locale: locale) : nil,
                needsYou > 0 ? Copy.serverMapNeedsYou(count: needsYou, bundle: bundle, locale: locale) : nil,
            ].compactMap { $0 }
            return parts.isEmpty ? Copy.serverMapIdle(bundle: bundle, locale: locale) : parts.joined(separator: " · ")
        }
    }
}

/// The machines in the place each is drawn: who uses this Mac at the left, who this Mac uses at the right, and the ones that do both under it, once each.
public struct NetworkMap: Equatable, Sendable {
    public let left: [NetworkMachine]
    public let right: [NetworkMachine]
    public let bottom: [NetworkMachine]
    /// How many did not fit in each column.
    public let moreLeft: Int
    public let moreRight: Int

    /// What a column holds: more than this ends in "+N more".
    static let columnRoom = 8
    /// How many two-way machines fit under this Mac; more than these stay in the right column, with two lines each.
    static let bottomRoom = 3

    /// The columns are long: their machines are one line tall.
    public var compact: Bool { max(left.count + (moreLeft > 0 ? 1 : 0), right.count + (moreRight > 0 ? 1 : 0)) > 5 }
    public var machines: [NetworkMachine] { left + right + bottom }

    public init(devices: [ServerShareStatus.Device], blocked: [ServerShareStatus.BlockedDevice], hosts: [NetworkHost]) {
        var devices = devices.sorted { ($0.connectedAt ?? 0, $0.lastSeenAt) > ($1.connectedAt ?? 0, $1.lastSeenAt) }
        var blocked = blocked
        let known = hosts.map { host in
            let device = devices.firstIndex { networkSame($0, host) }.map { devices.remove(at: $0) }
            let kept = blocked.firstIndex { networkSame($0, host) }.map { blocked.remove(at: $0) }
            return NetworkMachine(device: device, blocked: kept, host: host)
        }
        // what needs the person first; the rest keep the order they came in
        let servers = known.filter(\.needsAttention) + known.filter { $0.needsAttention == false }
        let both = servers.filter { $0.incoming != nil }
        bottom = both.count > Self.bottomRoom ? [] : both
        let under = Set(bottom.map(\.id))
        let clients = blocked.map { NetworkMachine(blocked: $0) } + devices.map { NetworkMachine(device: $0) }
        (left, moreLeft) = Self.fit(clients)
        (right, moreRight) = Self.fit(servers.filter { under.contains($0.id) == false })
    }

    private static func fit(_ machines: [NetworkMachine]) -> ([NetworkMachine], Int) {
        machines.count > columnRoom ? (Array(machines.prefix(columnRoom - 1)), machines.count - columnRoom + 1) : (machines, 0)
    }
}

/// Whether a device is the machine a host's address points at: by its Tailscale name or address, which is all the two share. One that comes through a tunnel is never recognised.
private func networkSame(_ device: ServerShareStatus.Device, _ host: NetworkHost) -> Bool {
    guard let address = host.url.host()?.lowercased(), device.isTunnel == false else { return false }
    return address == device.dnsName?.lowercased() || address == device.address
}

/// A blocked device keeps no Tailscale name in its list, only its machine name, which is the first part of a `.ts.net` one.
private func networkSame(_ device: ServerShareStatus.BlockedDevice, _ host: NetworkHost) -> Bool {
    guard let address = host.url.host()?.lowercased() else { return false }
    return address == device.address || (address.hasSuffix(".ts.net") && address.split(separator: ".").first.map(String.init) == device.name.lowercased())
}

/// A line of the map, as one curve from who connects to who accepts.
public struct NetworkLine: Equatable, Sendable {
    public let machine: String
    public let link: NetworkLink
    public let from: CGPoint
    public let bend1: CGPoint
    public let bend2: CGPoint
    public let to: CGPoint

    public var path: CGPath {
        let path = CGMutablePath()
        path.move(to: from)
        path.addCurve(to: to, control1: bend1, control2: bend2)
        return path
    }

    /// The point halfway, where a line that lets nobody through has its cross.
    public var middle: CGPoint { CGPoint(x: (from.x + 3 * bend1.x + 3 * bend2.x + to.x) / 8, y: (from.y + 3 * bend1.y + 3 * bend2.y + to.y) / 8) }
}

/// Where everything goes in a map `width` points wide.
public struct NetworkMapLayout: Equatable, Sendable {
    public let height: CGFloat
    /// This Mac.
    public let center: CGRect
    public let boxes: [String: CGRect]
    public let moreLeft: CGRect?
    public let moreRight: CGRect?
    public let lines: [NetworkLine]
    /// The columns, for their titles and for what an empty one says.
    public let leftColumn: CGRect
    public let rightColumn: CGRect

    static let centerSize = CGSize(width: 150, height: 92)
    /// The room over the columns for their titles.
    static let top: CGFloat = 26

    public init(_ map: NetworkMap, width: CGFloat) {
        let size = Self.centerSize
        let boxWidth = min(210, max(120, (width - size.width - 120) / 2))
        let (step, boxHeight): (CGFloat, CGFloat) = map.compact ? (44, 36) : (68, 52)
        let leftCount = map.left.count + (map.moreLeft > 0 ? 1 : 0), rightCount = map.right.count + (map.moreRight > 0 ? 1 : 0)
        let columns = max(CGFloat(max(leftCount, rightCount)) * step, 212)
        let middle = Self.top + columns / 2
        let center = CGRect(x: (width - size.width) / 2, y: middle - size.height / 2, width: size.width, height: size.height)
        let leftColumn = CGRect(x: 0, y: Self.top, width: boxWidth, height: columns), rightColumn = CGRect(x: width - boxWidth, y: Self.top, width: boxWidth, height: columns)
        func box(_ index: Int, of count: Int, in column: CGRect) -> CGRect {
            CGRect(x: column.minX, y: middle - CGFloat(count) * step / 2 + CGFloat(index) * step + (step - boxHeight) / 2, width: boxWidth, height: boxHeight)
        }
        /// Where the line of a column's machine meets this Mac: side by side, never past its edge.
        func dock(_ index: Int, of count: Int) -> CGFloat { middle + (CGFloat(index) - CGFloat(count - 1) / 2) * min(12, 60 / CGFloat(count)) }
        func across(_ id: String, _ link: NetworkLink, _ from: CGPoint, _ to: CGPoint) -> NetworkLine {
            let half = (from.x + to.x) / 2
            return NetworkLine(machine: id, link: link, from: from, bend1: CGPoint(x: half, y: from.y), bend2: CGPoint(x: half, y: to.y), to: to)
        }
        func down(_ id: String, _ link: NetworkLink, _ from: CGPoint, _ to: CGPoint) -> NetworkLine {
            let half = (from.y + to.y) / 2
            return NetworkLine(machine: id, link: link, from: from, bend1: CGPoint(x: from.x, y: half), bend2: CGPoint(x: to.x, y: half), to: to)
        }

        let gap: CGFloat = 5
        var boxes: [String: CGRect] = [:]
        var lines: [NetworkLine] = []
        for (index, machine) in map.left.enumerated() {
            let box = box(index, of: leftCount, in: leftColumn)
            boxes[machine.id] = box
            if let link = machine.incoming { lines.append(across(machine.id, link, CGPoint(x: box.maxX + gap, y: box.midY), CGPoint(x: center.minX - gap, y: dock(index, of: leftCount)))) }
        }
        for (index, machine) in map.right.enumerated() {
            let box = box(index, of: rightCount, in: rightColumn), y = dock(index, of: rightCount)
            boxes[machine.id] = box
            // a two-way machine that did not fit under this Mac has both of its lines here, one over the other
            let apart: CGFloat = machine.incoming == nil ? 0 : 5
            if let link = machine.outgoing { lines.append(across(machine.id, link, CGPoint(x: center.maxX + gap, y: y - apart / 2), CGPoint(x: box.minX - gap, y: box.midY - apart))) }
            if let link = machine.incoming { lines.append(across(machine.id, link, CGPoint(x: box.minX - gap, y: box.midY + apart), CGPoint(x: center.maxX + gap, y: y + apart / 2))) }
        }
        let row = Self.top + columns + 44
        let each = map.bottom.isEmpty ? 0 : min(boxWidth, (width - CGFloat(map.bottom.count - 1) * 14) / CGFloat(map.bottom.count))
        for (index, machine) in map.bottom.enumerated() {
            let place = CGFloat(index) - CGFloat(map.bottom.count - 1) / 2
            let box = CGRect(x: width / 2 + place * (each + 14) - each / 2, y: row, width: each, height: 52)
            let docked = width / 2 + place * 46
            boxes[machine.id] = box
            if let link = machine.incoming { lines.append(down(machine.id, link, CGPoint(x: box.midX - 12, y: box.minY - gap), CGPoint(x: docked - 9, y: center.maxY + gap))) }
            if let link = machine.outgoing { lines.append(down(machine.id, link, CGPoint(x: docked + 9, y: center.maxY + gap), CGPoint(x: box.midX + 12, y: box.minY - gap))) }
        }
        (self.center, self.leftColumn, self.rightColumn, self.boxes, self.lines) = (center, leftColumn, rightColumn, boxes, lines)
        moreLeft = map.moreLeft > 0 ? box(map.left.count, of: leftCount, in: leftColumn) : nil
        moreRight = map.moreRight > 0 ? box(map.right.count, of: rightCount, in: rightColumn) : nil
        height = map.bottom.isEmpty ? Self.top + columns + 8 : row + 52 + 8
    }
}

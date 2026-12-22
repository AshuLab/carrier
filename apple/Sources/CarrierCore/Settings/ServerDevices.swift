import Foundation

// What Settings › Server › Devices says of the devices that use this Mac's server (docs/macos/settings-server.md, docs/adr/server/0109). Pure; the commands are `ServerShareModel`'s.

extension ServerShareStatus {
    /// The devices connected now, the last to connect first.
    public var connectedDevices: [Device] { (devices ?? []).filter { $0.connectedAt != nil }.sorted { ($0.connectedAt ?? 0) > ($1.connectedAt ?? 0) } }
    /// The ones that were here in the last days and are not now, the last seen first.
    public var recentDevices: [Device] { (devices ?? []).filter { $0.connectedAt == nil }.sorted { $0.lastSeenAt > $1.lastSeenAt } }
    /// There is something to see or to undo in Devices: other devices may connect, or one is kept out.
    public var showsDevices: Bool { running || blocked?.isEmpty == false }

    /// Why Devices cannot be trusted to say it all, in words; nil when it can.
    public func devicesProblem(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if devices == nil { return Copy.serverDevicesUnknown(bundle: bundle, locale: locale) }
        return blocked == nil ? Copy.serverDevicesUnreadable(bundle: bundle, locale: locale) : nil
    }
}

extension ServerShareStatus.Device {
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String { isTunnel || name.isEmpty ? Copy.serverDeviceTunnel(bundle: bundle, locale: locale) : name }

    /// How it gets in and since when: "Your Tailscale account · connected 5 min ago", "With the token · last seen 2 h ago".
    public func detail(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let how = token ? Copy.serverDeviceToken(bundle: bundle, locale: locale) : Copy.serverDeviceOwn(bundle: bundle, locale: locale)
        if let connectedAt { return Copy.serverDeviceSince(how: how, ago: ago(connectedAt, now, bundle, locale), bundle: bundle, locale: locale) }
        return Copy.serverDeviceSeen(how: how, ago: ago(lastSeenAt, now, bundle, locale), bundle: bundle, locale: locale)
    }

    /// What the question before blocking it says: a device that has the token could come back through a tunnel, and a lost one has to leave Tailscale too.
    public func blockMessage(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        token ? Copy.serverBlockMessageToken(bundle: bundle, locale: locale) : Copy.serverBlockMessage(bundle: bundle, locale: locale)
    }

    public var icon: AppIcon {
        if isTunnel { return .squareTerminal }
        return switch os?.lowercased() {
        case "ios", "android": .phone
        default: .desktop
        }
    }
}

func ago(_ milliseconds: Double, _ now: Date, _ bundle: Bundle?, _ locale: Locale) -> String {
    agoWords(since: Int(milliseconds), now: Int(now.timeIntervalSince1970 * 1000), bundle: bundle, locale: locale)
}

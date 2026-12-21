import Foundation

// What the iPhone's Remote Hosts pages say, as values the views draw: a host's sessions of the moment, its accounts' limits, how it is reached and what its Edit sheet holds.

/// The sessions of `host` a person looks at first: the ones that need them, then the ones working, newest first, `limit` at most. The state is the row's own pill (`sessionPill`), so a stale or a snoozed row is neither.
public func hostNowSessions(_ rows: [SessionRow], host: String, now: Date, limit: Int = 3) -> [SessionRow] {
    let own = rows.filter { $0.host == host }.sorted { $0.sortedAt > $1.sortedAt }.map { (row: $0, pill: sessionPill($0, now: now)) }
    let needs = own.filter { if case .needsYou = $0.pill { true } else { false } }
    let working = own.filter { if case .working = $0.pill { true } else { false } }
    return (needs + working).prefix(limit).map(\.row)
}

/// One account of a host, as its page says its limits.
public struct HostLimit: Equatable, Identifiable {
    /// The account of `providers.json`.
    public var id: String
    public var name: String
    public var plan: String?
    /// `Resets 2h 14m · Thu`, or for an account with no meters its status in words ("Signed out"); nil when there is nothing to say.
    public var summary: String?
    public var meters: [UsageMeter]
    /// The numbers are the last known ones: a later check was refused.
    public var stale: Bool
}

/// The limits of a host's agent accounts from its `usage` quotas (`now` in milliseconds): the Providers page's meters (`accountUsage`) and, in short, when they reset. The local servers are no account and are left out.
public func hostLimits(_ quotas: [UsageQuota], now: Int, calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current) -> [HostLimit] {
    quotas.filter { $0.provider != "local" }.map { quota in
        let usage = accountUsage(quota.account, in: quotas, now: now, bundle: bundle, locale: locale)
        let meters: [UsageMeter] = [(QuotaKind.fiveHour, usage?.five), (.weekly, usage?.weekly), (.monthly, usage?.monthly)].compactMap { kind, shape in shape.map { UsageMeter(kind: kind, shape: $0) } }
        return HostLimit(
            id: quota.account, name: quota.displayName ?? agentName(quota.account), plan: quota.planType.map(capitalizingFirst),
            summary: meters.isEmpty ? statusWords(quota, bundle: bundle, locale: locale, plan: false) : resetSummary(quota, now: now, calendar: calendar, bundle: bundle, locale: locale),
            meters: meters, stale: usage?.stale ?? false)
    }
}

/// When the short window comes back, as how long that is, and the long one, as its day.
private func resetSummary(_ quota: UsageQuota, now: Int, calendar: Calendar, bundle: Bundle?, locale: Locale) -> String? {
    let main = quota.windows.filter { ($0.group == nil || quota.provider == "agy") && $0.group != "model_scoped" }
    func next(_ kind: QuotaKind) -> Int? { main.filter { quotaKind($0) == kind }.compactMap(\.resetsAt).filter { $0 > now }.min() }
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    func day(_ at: Int, _ style: Date.FormatStyle) -> String { Date(timeIntervalSince1970: Double(at) / 1000).formatted(style) }
    let parts = [
        next(.fiveHour).map { formatDuration($0 - now) },
        next(.weekly).map { day($0, style.weekday(.abbreviated)) } ?? next(.monthly).map { day($0, style.month(.abbreviated).day()) },
    ].compactMap { $0 }
    if parts.isEmpty { return main.compactMap(\.resetLabel).first }
    return Copy.phoneLimitsResets(when: parts.joined(separator: " · "), bundle: bundle, locale: locale)
}

/// How the phone reaches a host, from its address (`serverURL` accepts a plain `ws://` only to loopback and to what Tailscale encrypts).
public enum HostNetwork: Equatable, Sendable {
    case tailscale, thisDevice, tls

    public init(_ url: URL) {
        let host = url.host ?? ""
        self = url.scheme == "wss" ? .tls : host == "localhost" || host == "::1" || host.hasPrefix("127.") ? .thisDevice : .tailscale
    }
}

extension ServerRecord {
    /// The address as a person edits it: without the `ws://` and the port that are the defaults, and with `wss://` kept, so saving it as it is reads as the same URL.
    public var editableAddress: String {
        var text = url.absoluteString
        guard text.hasPrefix("ws://") else { return text }
        text.removeFirst("ws://".count)
        if text.hasSuffix(":47770") { text.removeLast(":47770".count) }
        return text
    }
}

/// What the Edit sheet of a Remote Host holds until Save. The token is empty until one is typed, which keeps the saved one.
public struct RemoteHostDraft: Equatable {
    public var name: String
    public var address: String
    public var token = ""
    public var icon: HostIcon
    public var color: HostColor?
    /// Whether its sessions are in the Sessions list (the opposite of `ServerRecord.hidden`).
    public var shown: Bool

    public init(_ record: ServerRecord) {
        (name, address, icon, color, shown) = (record.name, record.editableAddress, record.icon, record.color, record.hidden == false)
    }

    /// Why the address does not read, nil when it does.
    public var addressProblem: ServerProblem? {
        if case .failure(let problem) = serverURL(address) { problem } else { nil }
    }

    public func canSave(over record: ServerRecord) -> Bool { self != RemoteHostDraft(record) && addressProblem == nil }

    /// Writes it as the Mac's sheet does (`ServerRegistry.update`), with the color and whether it shows. Throws what `update` throws, with nothing changed.
    public func save(over record: ServerRecord, registry: ServerRegistry = .shared) throws {
        guard let kept = try registry.update(record, name: name, address: address, token: token, icon: icon) else { return }
        if kept.color != color { registry.setColor(color, for: kept) }
        if kept.hidden == shown { registry.setHidden(shown == false, for: kept) }
    }
}

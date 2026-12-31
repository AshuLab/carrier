import Foundation

// What the iPhone's status capsule says (docs/specs/iphone-connection-notices.md): one notice per screen, from its servers' states and the time.

/// Nothing is said for this long after a server stops answering.
public let connectionNoticeGrace: TimeInterval = 4
/// Past this a server that does not answer reads offline and no longer reconnecting.
public let connectionOfflineAfter: TimeInterval = 15

/// A server as the notice reads it.
public struct ServerTrouble: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let standing: ServerStanding
    /// When it stopped answering, or first failed to; nil while it answers.
    public let downSince: Date?

    public init(id: String, name: String, standing: ServerStanding, downSince: Date?) {
        (self.id, self.name, self.standing, self.downSince) = (id, name, standing, downSince)
    }

    @MainActor public init(_ connection: HostConnection) {
        self.init(id: connection.id, name: connection.name, standing: ServerStanding(of: connection), downSince: connection.downSince)
    }

    public var needsPerson: Bool { standing.needsPerson }

    public var answers: Bool {
        if case .connected = standing { true } else { false }
    }

    /// The state in a few words, for a list of several servers.
    public func words(now: Date, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        needsPerson ? standing.words(now: now, bundle: bundle, locale: locale) : offlineWords(since: downSince, now: now, bundle: bundle, locale: locale)
    }
}

private func offlineWords(since: Date?, now: Date, bundle: Bundle?, locale: Locale) -> String {
    guard let since, now.timeIntervalSince(since) >= 60 else { return Copy.phoneNoticeOffline(bundle: bundle, locale: locale) }
    return Copy.phoneNoticeOfflineSince(
        ago: agoWords(since: Int(since.timeIntervalSince1970 * 1000), now: Int(now.timeIntervalSince1970 * 1000), bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

public struct ConnectionNotice: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case reconnecting
        /// `name` when other servers of the screen answer, so which one is not.
        case offline(since: Date?, name: String?)
        case needsPerson
        case several
        case tailscaleOff
    }

    public let kind: Kind
    /// The servers it is about: what its sheet lists.
    public let servers: [ServerTrouble]

    /// Drawn as a warning: the person has to act.
    public var isWarning: Bool { kind == .tailscaleOff || servers.contains(where: \.needsPerson) }

    public func words(now: Date, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .reconnecting: Copy.phoneNoticeReconnecting(bundle: bundle, locale: locale)
        case .offline(let since, let name):
            if let name { Copy.phoneNoticeHostOffline(name: name, bundle: bundle, locale: locale) } else { offlineWords(since: since, now: now, bundle: bundle, locale: locale) }
        case .needsPerson: servers.first.map { needsWords($0, bundle: bundle, locale: locale) } ?? ""
        case .several: Copy.phoneNoticeSeveral(count: servers.count, bundle: bundle, locale: locale)
        case .tailscaleOff: Copy.phoneNoticeTailscaleOff(bundle: bundle, locale: locale)
        }
    }

    private func needsWords(_ server: ServerTrouble, bundle: Bundle?, locale: Locale) -> String {
        switch server.standing {
        case .needsToken: Copy.phoneNoticeNeedsToken(name: server.name, bundle: bundle, locale: locale)
        case .blocked: Copy.phoneNoticeBlocked(name: server.name, bundle: bundle, locale: locale)
        case .needsUpdate(.appOlder): Copy.phoneNoticeAppUpdate(name: server.name, bundle: bundle, locale: locale)
        default: Copy.phoneNoticeNeedsUpdate(name: server.name, bundle: bundle, locale: locale)
        }
    }
}

/// The notice of a screen about `servers`, those shown in Sessions; `only` narrows it to one, the server of a chat or of a new session.
/// Nil when nothing is to be said.
public func connectionNotice(_ servers: [ServerTrouble], only: String? = nil, tailscaleOn: Bool, now: Date) -> ConnectionNotice? {
    let scope = only.map { id in servers.filter { $0.id == id } } ?? servers
    let troubled = scope.filter { server in
        server.needsPerson || server.downSince.map { now.timeIntervalSince($0) >= connectionNoticeGrace } == true
    }
    guard troubled.isEmpty == false else { return nil }
    let silent = troubled.allSatisfy { $0.needsPerson == false }
    // whether Tailscale is off is a guess, so it is said only when nothing at all got through
    if tailscaleOn == false, silent, servers.allSatisfy({ $0.answers == false && $0.needsPerson == false }) {
        return ConnectionNotice(kind: .tailscaleOff, servers: troubled)
    }
    // one that has just dropped does not take the word from one that has been down a while
    let long = troubled.filter { $0.downSince.map { now.timeIntervalSince($0) >= connectionOfflineAfter } == true }
    if silent, long.isEmpty { return ConnectionNotice(kind: .reconnecting, servers: troubled) }
    let told = silent ? long : troubled
    let latest = told.compactMap(\.downSince).max()
    if silent, told.count == scope.count { return ConnectionNotice(kind: .offline(since: latest, name: nil), servers: told) }
    if told.count > 1 { return ConnectionNotice(kind: .several, servers: told) }
    if told[0].needsPerson { return ConnectionNotice(kind: .needsPerson, servers: told) }
    return ConnectionNotice(kind: .offline(since: latest, name: told[0].name), servers: told)
}

/// What `HostConnection.downSince` becomes on a new reach: a look that is still on its way keeps it.
func downSince(_ held: Date?, reach: HostReach, now: Date) -> Date? {
    switch reach {
    case .connected: nil
    case .reading: held
    case .unreachable, .refused, .blocked, .sessionsDown, .differentVersion: held ?? now
    }
}

/// Whether a failed request says the server cannot be talked to, which the status capsule tells, and not that it refused what was asked.
func isConnectionFailure(_ error: any Error) -> Bool {
    guard let error = error as? ControlError else { return false }
    switch error {
    case .closed, .timeout, .unanswered: return true
    case .badLine: return false
    case .remote(let refusal): return refusal.isConnection
    }
}

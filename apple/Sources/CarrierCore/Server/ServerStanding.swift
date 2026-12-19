import Foundation

/// What the Servers view says of a server: its connection's reach, and what a look at its `/info` found (a protocol the app does not speak is the one thing the connection cannot tell).
public enum ServerStanding: Equatable, Sendable {
    case checking
    /// It answered; `version` is Carrier's on the server, when it said.
    case connected(version: String?)
    /// It does not answer; `since` is when it stopped, if it answered in this run.
    case notAnswering(since: Date?)
    case needsToken
    /// Its Carrier speaks a protocol the app does not (`.carrierOlder`: update the server, `.appOlder`: update the app).
    case needsUpdate(ProtocolMatch)
    /// It is up, but its sessions service is not running.
    case sessionsDown

    /// `since` is read only when the server does not answer, so a row that is connected does not depend on it.
    public init(reach: HostReach, check: ServerCheck?, since: @autoclosure () -> Date?) {
        if case .differentVersion(let match, _)? = check {
            self = .needsUpdate(match)
            return
        }
        switch reach {
        case .reading: self = .checking
        case .connected(let version): self = .connected(version: version)
        case .unreachable: self = .notAnswering(since: since())
        case .refused: self = .needsToken
        case .sessionsDown: self = .sessionsDown
        }
    }

    /// The standing of a connection: its reach, with the look at its `/info` that made the connection refuse to talk to the server (`HostConnection.versionCheck`) before `check`, the one a screen made.
    @MainActor public init(of connection: HostConnection, check: ServerCheck? = nil) {
        self.init(reach: connection.reach, check: connection.versionCheck ?? check, since: connection.answeredAt)
    }

    /// Something the person has to do or wait for: the line is drawn as a warning and not as a fact.
    public var needsAttention: Bool {
        switch self {
        case .checking, .connected: false
        case .notAnswering, .needsToken, .needsUpdate, .sessionsDown: true
        }
    }

    /// The state in words: "Connected", "Not answering · 2 min ago", "Needs a token".
    public func words(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .checking: Copy.phoneServerChecking(bundle: bundle, locale: locale)
        case .connected: Copy.phoneServerConnected(bundle: bundle, locale: locale)
        case .notAnswering(let since?):
            Copy.phoneServerNotAnsweringSince(
                ago: agoWords(since: Int(since.timeIntervalSince1970 * 1000), now: Int(now.timeIntervalSince1970 * 1000), bundle: bundle, locale: locale), bundle: bundle, locale: locale)
        case .notAnswering(nil): Copy.phoneServerNotAnswering(bundle: bundle, locale: locale)
        case .needsToken: Copy.phoneServerNeedsToken(bundle: bundle, locale: locale)
        case .needsUpdate(.appOlder): Copy.phoneServerAppNeedsUpdate(bundle: bundle, locale: locale)
        case .needsUpdate: Copy.phoneServerNeedsUpdate(bundle: bundle, locale: locale)
        case .sessionsDown: Copy.phoneServerSessionsDown(bundle: bundle, locale: locale)
        }
    }
}

/// A look at the server `record` is, with the token the Keychain keeps for it: what the Servers view and a server's page read its protocol and Carrier version from.
public func checkServer(_ record: ServerRecord, registry: ServerRegistry = .shared, timeout: TimeInterval = 5) async -> ServerCheck {
    guard case .webSocket(_, let token) = registry.address(of: record, for: .sessions) else { return .noAnswer }
    return await checkServer(record.url, token: token, timeout: timeout)
}

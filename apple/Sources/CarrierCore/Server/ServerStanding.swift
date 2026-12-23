import Foundation

/// What the Remote Hosts view says of a server: its connection's reach, and what a look at its `/info` found (a protocol the app does not speak is the one thing the connection cannot tell).
public enum ServerStanding: Equatable, Sendable {
    case checking
    /// It answered; `version` is Carrier's on the server, when it said.
    case connected(version: String?)
    /// It does not answer; `since` is when it stopped, if it answered in this run.
    case notAnswering(since: Date?)
    case needsToken
    /// The person blocked this device on the server, so no token lets it in.
    case blocked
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
        case .blocked: self = .blocked
        case .sessionsDown: self = .sessionsDown
        case .differentVersion(let match): self = .needsUpdate(match)
        }
    }

    /// The standing of a connection: its reach (a hello on another protocol is `.needsUpdate` there), and the look a screen made at its `/info`.
    @MainActor public init(of connection: HostConnection, check: ServerCheck? = nil) {
        self.init(reach: connection.reach, check: check, since: connection.answeredAt)
    }

    /// Something the person has to do or wait for: the line is drawn as a warning and not as a fact.
    public var needsAttention: Bool {
        switch self {
        case .checking, .connected: false
        case .notAnswering, .needsToken, .blocked, .needsUpdate, .sessionsDown: true
        }
    }

    /// Only the person can get it going again: a token to give, a block to lift, a version to update. Anything else may come back by itself.
    public var needsPerson: Bool { forThePerson != nil }

    /// The standing when it is something the person can fix (a token, a block, a version), which a list says in place of "not answering"; nil for any other.
    public var forThePerson: ServerStanding? {
        switch self {
        case .needsToken, .blocked, .needsUpdate: self
        case .checking, .connected, .notAnswering, .sessionsDown: nil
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
        case .blocked: Copy.phoneServerBlocked(bundle: bundle, locale: locale)
        case .needsUpdate(.appOlder): Copy.phoneServerAppNeedsUpdate(bundle: bundle, locale: locale)
        case .needsUpdate: Copy.phoneServerNeedsUpdate(bundle: bundle, locale: locale)
        case .sessionsDown: Copy.phoneServerSessionsDown(bundle: bundle, locale: locale)
        }
    }
}

/// A look at the server `record` is, with the token the Keychain keeps for it: what the Remote Hosts view and a server's page read its protocol and Carrier version from.
public func checkServer(_ record: ServerRecord, registry: ServerRegistry = .shared) async -> ServerCheck {
    guard case .webSocket(_, let token) = registry.address(of: record, for: .sessions) else { return .noAnswer }
    return await checkServer(record.url, token: token)
}

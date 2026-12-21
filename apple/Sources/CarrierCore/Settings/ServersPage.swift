import Foundation

/// Whether a server added by the person answers: asked by opening its sessions service and reading its hello, then closing it.
public enum HostReach: Equatable, Sendable {
    case reading
    /// It answered; `version` is what its hello said.
    case connected(version: String?)
    /// It did not answer: asleep, not running, or Tailscale is down on one side.
    case unreachable
    /// It answered and did not accept this Mac: no token, or a wrong one, and this Mac is not an own device of the server's Tailscale account.
    case refused
    /// It answered and refuses this Mac whatever it shows: the person blocked it there (docs/adr/server/0109).
    case blocked
    /// It answered and is up, but its sessions service is not running.
    case sessionsDown
    /// It answered its hello with a protocol the app does not speak, and was asked nothing more: `match` says which side to update.
    case differentVersion(ProtocolMatch)

    /// The host did not answer at all, or answered with a protocol the app does not speak: nothing can be asked of it.
    public var isSilent: Bool {
        switch self {
        case .unreachable, .differentVersion: true
        default: false
        }
    }

    /// The host answered its sessions service: a New session can start on it.
    public var answers: Bool {
        if case .connected = self { true } else { false }
    }
}

/// What a failed look at a server was: it did not accept this Mac (the 401 of its gateway), the person blocked it there (the 403), it is up with no sessions service running (the 503), or it did not answer. What
/// the others say (a missing service) is not something a person can fix on this page, so it reads as not answering.
public func hostReach(failedWith error: any Error) -> HostReach {
    guard case ControlError.remote(let refusal) = error else { return .unreachable }
    if refusal == .serverUnauthorized { return .refused }
    if refusal == .serverBlocked { return .blocked }
    if refusal == .serverServiceDown { return .sessionsDown }
    if refusal == .carrierOlder { return .differentVersion(.carrierOlder) }
    if refusal == .appOlder { return .differentVersion(.appOlder) }
    return .unreachable
}

/// What the Remote Hosts page tells of a server added: `HostReach` with the version read against the app's.
public enum HostState: Equatable, Sendable {
    case checking, connected, older, unreachable, refused, blocked, sessionsDown
}

public func hostState(_ reach: HostReach, appVersion: String = "") -> HostState {
    switch reach {
    case .reading: .checking
    // the Mac's page keeps saying "not answering" for a protocol that differs
    case .unreachable, .differentVersion: .unreachable
    case .refused: .refused
    case .blocked: .blocked
    case .sessionsDown: .sessionsDown
    case .connected(let version): serverCompatibility(hostVersion: version, appVersion: appVersion) == .older ? .older : .connected
    }
}

/// A row of the Remote Hosts page: a server the person added, its state in a word and in a line, and what to do when it is not connected. The words are the
/// model's, so a view draws them and a test asserts them in both languages. This Mac is not here: it is the Server page's.
public struct RemoteHostRow: Equatable, Identifiable, Sendable {
    public let record: ServerRecord
    public let state: HostState
    public let title: String
    /// The state in a word: "Connected", "Cannot reach it", "Did not accept this Mac".
    public let status: String
    /// `status`, then the address as it is used (`ws://100.101.102.103:47770`, `wss://host`), so the scheme can be read, then the version when it said one.
    public let detail: String
    /// The version its hello said, when it connected and said one.
    public let version: String?
    /// The dot at the corner of the row's tile: green connected, red unreachable, orange when it answered and something needs doing.
    public let tone: ServerTone
    /// What to do about it; nothing while it is connected or being looked at.
    public let problem: String?
    /// "Same server as This Mac" (or as the earlier host's name) for a host the app does not show again; nil for the others. Already the first part of `detail`.
    public let sameServer: String?

    public var id: UUID { record.id }
    public var icon: HostIcon { record.icon }
}

/// The rows of the page, one per server added, from what each last said (a server not looked at yet is `reading`) and the app's version. `sameAs` names, for a host that is a server an earlier host
/// already is (`HostConnections.sameServerNames`), that earlier host: its row says so first, so the person can see why the app shows it once and can remove it.
public func remoteHostRows(
    records: [ServerRecord], reach: [UUID: HostReach] = [:], appVersion: String = "", sameAs: [UUID: String] = [:], bundle: Bundle? = nil, locale: Locale = .current
) -> [RemoteHostRow] {
    records.map { record in
        let answer = reach[record.id] ?? .reading
        let state = hostState(answer, appVersion: appVersion)
        let version: String? = if case .connected(let said) = answer { said?.trimmingCharacters(in: .whitespaces).nilIfEmpty } else { nil }
        let status: String
        let tone: ServerTone
        let problem: String?
        switch state {
        case .checking: (status, tone, problem) = (Copy.serversReachChecking(bundle: bundle, locale: locale), .pending, nil)
        case .connected: (status, tone, problem) = (Copy.serversReachConnected(bundle: bundle, locale: locale), .good, nil)
        case .older: (status, tone, problem) = (Copy.serversReachOlder(bundle: bundle, locale: locale), .attention, Copy.serversHelpOlder(bundle: bundle, locale: locale))
        case .unreachable: (status, tone, problem) = (Copy.serversReachUnreachable(bundle: bundle, locale: locale), .bad, Copy.serversHelpUnreachable(bundle: bundle, locale: locale))
        case .refused: (status, tone, problem) = (Copy.serversReachRefused(bundle: bundle, locale: locale), .attention, Copy.serversHelpRefused(bundle: bundle, locale: locale))
        case .blocked: (status, tone, problem) = (Copy.serversReachBlocked(bundle: bundle, locale: locale), .bad, Copy.serversHelpBlocked(bundle: bundle, locale: locale))
        case .sessionsDown: (status, tone, problem) = (Copy.serversReachSessionsDown(bundle: bundle, locale: locale), .attention, Copy.serversHelpSessionsDown(bundle: bundle, locale: locale))
        }
        let same = sameAs[record.id].map { Copy.serversSameServerAs(server: $0, bundle: bundle, locale: locale) }
        let detail = [same, status, record.url.absoluteString, version].compactMap { $0 }.joined(separator: " · ")
        return RemoteHostRow(record: record, state: state, title: record.name, status: status, detail: detail, version: version, tone: tone, problem: problem, sameServer: same)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// A row of the project sheet's host menu: This Mac first, then each server the person added. The words are the model's, so a view
/// draws them and a test asserts them in both languages.
public struct ServerRow: Equatable, Identifiable, Sendable {
    public let choice: ServerChoice
    public let title: String
    /// The state in a word, then what the host is: This Mac says "Local server"; a server says what `RemoteHostRow.detail` says.
    public let detail: String
    /// The dot at the corner of the row's tile; the first word of `detail` says the same.
    public let tone: ServerTone
    /// The mark in the row's tile: the one the person gave the server; This Mac's is the Carrier mark.
    public let icon: HostIcon

    public var id: String { choice.id }

    /// Only a server the person added can be removed; This Mac is always there.
    public var record: ServerRecord? {
        if case .remote(let record) = choice { record } else { nil }
    }
}

/// The rows of the project sheet's host menu, from the registry's choices, where the server of this Mac stands and whether each added server answered
/// (a server not looked at yet is `reading`).
public func serverRows(
    choices: [ServerChoice], thisMac: (status: ServerStatus, version: String?) = (.reading, nil), reach: [UUID: HostReach] = [:],
    bundle: Bundle? = nil, locale: Locale = .current
) -> [ServerRow] {
    func line(_ parts: [String?]) -> String { parts.compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }.joined(separator: " · ") }
    return choices.map { choice in
        switch choice {
        case .thisMac:
            return ServerRow(
                choice: choice, title: Copy.serversThisMac(bundle: bundle, locale: locale),
                detail: line([serverStatusWord(thisMac.status, bundle: bundle, locale: locale), Copy.serversThisMacDetail(bundle: bundle, locale: locale), thisMac.status == .running ? thisMac.version : nil]),
                tone: serverTone(thisMac.status), icon: .carrier)
        case .remote(let record):
            let host = remoteHostRows(records: [record], reach: reach, bundle: bundle, locale: locale)[0]
            return ServerRow(choice: choice, title: host.title, detail: host.detail, tone: host.tone, icon: host.icon)
        }
    }
}

/// What the Add form says when the server it was asked to check did not open: what the server refused, in the app's words (the token, a service it lacks), or, for
/// anything else (it did not answer, the host does not exist), that it cannot be reached, naming the host the person typed.
public func serverCheckProblem(_ error: any Error, host: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    if case ControlError.remote(let refusal) = error { return refusal.shown(bundle: bundle, locale: locale) }
    return Copy.serversCheckUnreachable(host: host, bundle: bundle, locale: locale)
}

/// What the Add form says when adding a server failed: what is wrong with what was typed, in words that name it, or, for anything else (the
/// Keychain refusing the token), that the server was not added. The error itself is logged by the caller, never the token.
public func serverAddProblem(_ error: any Error, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard let problem = error as? ServerProblem else { return Copy.serversProblemKeychain(bundle: bundle, locale: locale) }
    switch problem {
    case .nameTooLong: return Copy.serversProblemNameTooLong(bundle: bundle, locale: locale)
    case .urlInvalid: return Copy.serversProblemUrlInvalid(bundle: bundle, locale: locale)
    case .urlInsecure: return Copy.serversProblemUrlInsecure(bundle: bundle, locale: locale)
    }
}

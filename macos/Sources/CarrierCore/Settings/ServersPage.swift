import Foundation

/// Whether a server added by the person answers: asked by opening its sessions service and reading its hello, then closing it.
public enum HostReach: Equatable, Sendable {
    case reading
    /// It answered; `version` is what its hello said.
    case connected(version: String?)
    case unreachable
}

/// A row of the Remote Hosts page's list: This Mac first, then each server the person added. The words are the model's, so a view
/// draws them and a test asserts them in both languages.
public struct ServerRow: Equatable, Identifiable, Sendable {
    public let choice: ServerChoice
    public let title: String
    /// The state in a word, then what the host is: This Mac says "Local server"; a server says its address as it is used (`ws://100.101.102.103:47770`,
    /// `wss://host`), so the scheme can be read; then the version it reports, when it does.
    public let detail: String
    /// The dot at the corner of the row's tile; the first word of `detail` says the same.
    public let tone: ServerTone
    /// The mark in the row's tile: the one the person gave the server; This Mac's is the Carrier mark.
    public let icon: HostIcon
    /// The server the app talks to now.
    public let isChosen: Bool

    public var id: String { choice.id }

    /// Only a server the person added can be removed; This Mac is always there.
    public var record: ServerRecord? {
        if case .remote(let record) = choice { record } else { nil }
    }
}

/// The rows of the list, from the registry's choices, the one in use, where the server of this Mac stands and whether each added server answered
/// (a server not looked at yet is `reading`).
public func serverRows(
    choices: [ServerChoice], active: ServerChoice, thisMac: (status: ServerStatus, version: String?) = (.reading, nil), reach: [UUID: HostReach] = [:],
    bundle: Bundle? = nil, locale: Locale = .current
) -> [ServerRow] {
    func line(_ parts: [String?]) -> String { parts.compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }.joined(separator: " · ") }
    return choices.map { choice in
        switch choice {
        case .thisMac:
            ServerRow(
                choice: choice, title: Copy.serversThisMac(bundle: bundle, locale: locale),
                detail: line([serverStatusWord(thisMac.status, bundle: bundle, locale: locale), Copy.serversThisMacDetail(bundle: bundle, locale: locale), thisMac.status == .running ? thisMac.version : nil]),
                tone: serverTone(thisMac.status), icon: .carrier, isChosen: choice == active)
        case .remote(let record):
            switch reach[record.id] ?? .reading {
            case .reading:
                ServerRow(
                    choice: choice, title: record.name, detail: line([Copy.serverStatusReading(bundle: bundle, locale: locale), record.url.absoluteString]), tone: .pending, icon: record.icon, isChosen: choice == active)
            case .connected(let version):
                ServerRow(
                    choice: choice, title: record.name, detail: line([Copy.serversReachConnected(bundle: bundle, locale: locale), record.url.absoluteString, version]), tone: .good, icon: record.icon, isChosen: choice == active)
            case .unreachable:
                ServerRow(
                    choice: choice, title: record.name, detail: line([Copy.serversReachUnreachable(bundle: bundle, locale: locale), record.url.absoluteString]), tone: .bad, icon: record.icon, isChosen: choice == active)
            }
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
    case .tokenEmpty: return Copy.serversProblemTokenEmpty(bundle: bundle, locale: locale)
    }
}

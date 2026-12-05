import Foundation

/// A row of the Servers page's "Server in use" group: This Mac first, then each server the person added. The words are the model's, so a view
/// draws them and a test asserts them in both languages.
public struct ServerRow: Equatable, Identifiable, Sendable {
    public let choice: ServerChoice
    public let title: String
    /// This Mac says what it is; a server says its address as it is used (`ws://100.101.102.103:47770`, `wss://host`), so the scheme can be read.
    public let detail: String
    /// The server the app talks to now.
    public let isChosen: Bool

    public var id: String { choice.id }

    /// Only a server the person added can be removed; This Mac is always there.
    public var record: ServerRecord? {
        if case .remote(let record) = choice { record } else { nil }
    }
}

/// The rows of "Server in use", from the registry's choices and the one in use.
public func serverRows(choices: [ServerChoice], active: ServerChoice, bundle: Bundle? = nil, locale: Locale = .current) -> [ServerRow] {
    choices.map { choice in
        switch choice {
        case .thisMac:
            ServerRow(choice: choice, title: Copy.serversThisMac(bundle: bundle, locale: locale), detail: Copy.serversThisMacDetail(bundle: bundle, locale: locale), isChosen: choice == active)
        case .remote(let record):
            ServerRow(choice: choice, title: record.name, detail: record.url.absoluteString, isChosen: choice == active)
        }
    }
}

/// What the Add form says when adding a server failed: what is wrong with what was typed, in words that name it, or, for anything else (the
/// Keychain refusing the token), that the server was not added. The error itself is logged by the caller, never the token.
public func serverAddProblem(_ error: any Error, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard let problem = error as? ServerProblem else { return Copy.serversProblemKeychain(bundle: bundle, locale: locale) }
    switch problem {
    case .nameEmpty: return Copy.serversProblemNameEmpty(bundle: bundle, locale: locale)
    case .urlInvalid: return Copy.serversProblemUrlInvalid(bundle: bundle, locale: locale)
    case .urlInsecure: return Copy.serversProblemUrlInsecure(bundle: bundle, locale: locale)
    case .tokenEmpty: return Copy.serversProblemTokenEmpty(bundle: bundle, locale: locale)
    }
}

import Foundation

public enum SuggestionKind: CaseIterable, Sendable { case skill, command, agent, session }

public enum SuggestionWord: Equatable {
    case command(CommandToken)
    case reference(ReferenceWord)

    public var query: String {
        switch self {
        case .command(let token): token.query
        case .reference(let word): word.query
        }
    }

    public var tabs: [SuggestionKind?] {
        switch self {
        case .command: [nil, .skill, .command]
        case .reference: [nil, .agent, .session]
        }
    }
}

public enum Suggestion: Identifiable, Equatable {
    case command(ChatCommand)
    case agent(ChatAgent)
    case session(SessionChoice)

    public var id: String {
        switch self {
        case .command(let command): "command:\(command.name)"
        case .agent(let agent): "agent:\(agent.name)"
        case .session(let session): "session:\(session.id)"
        }
    }

    public var kind: SuggestionKind {
        switch self {
        case .command(let command): command.kind == .skill ? .skill : .command
        case .agent: .agent
        case .session: .session
        }
    }

    public var prefix: String {
        switch self {
        case .command(let command): "/" + (command.source.map { "\($0):" } ?? "")
        case .agent: "@"
        case .session: ""
        }
    }

    public var name: String {
        switch self {
        case .command(let command): command.shortName
        case .agent(let agent): agent.name
        case .session(let session): session.title
        }
    }
}

public func suggestionRows(_ found: [Suggestion], tab: SuggestionKind?, recent: [String], query: String) -> [Suggestion] {
    let shown = found.filter { tab == nil || $0.kind == tab }
    guard query.isEmpty else { return shown }
    return recent.compactMap { id in shown.first { $0.id == id } } + shown.filter { recent.contains($0.id) == false }
}

public func nextTab(after tab: Int, of count: Int, backwards: Bool) -> Int {
    (tab + (backwards ? count - 1 : 1)) % count
}

public func matchRange(of query: String, in label: String) -> Range<String.Index>? {
    query.isEmpty ? nil : label.range(of: query, options: .caseInsensitive)
}

public struct RecentSuggestions: Sendable {
    public static let key = "chat.recentSuggestions"
    public static let limit = 20
    public static let standard = RecentSuggestions(defaults: .standard)

    nonisolated(unsafe) private let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public var ids: [String] { defaults.stringArray(forKey: Self.key) ?? [] }

    public func remember(_ id: String) {
        defaults.set(Array(([id] + ids.filter { $0 != id }).prefix(Self.limit)), forKey: Self.key)
    }
}

import Foundation

public enum SuggestionKind: CaseIterable, Sendable {
    case skill, command, agent, session

    public func tab(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .skill: ChatCommand.Kind.skill.plural(bundle: bundle, locale: locale)
        case .command: ChatCommand.Kind.command.plural(bundle: bundle, locale: locale)
        case .agent: Copy.chatSuggestionsAgents(bundle: bundle, locale: locale)
        case .session: Copy.chatSuggestionsSessions(bundle: bundle, locale: locale)
        }
    }
}

extension ChatCommand.Kind {
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        self == .skill ? Copy.chatSkill(bundle: bundle, locale: locale) : Copy.chatCommand(bundle: bundle, locale: locale)
    }
    public func plural(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        self == .skill ? Copy.chatSkillPlural(bundle: bundle, locale: locale) : Copy.chatCommandPlural(bundle: bundle, locale: locale)
    }
    public var symbol: AppIcon { self == .skill ? .sparkles : .command }
}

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

/// The word under the caret that opens the list: a `/` in a box with commands, or an `@` in a box that takes references (`picked` not nil) and is not a tag already picked.
public func suggestionWord(in text: String, cursor: Int, commands: [ChatCommand], picked: [MessageReference]?) -> SuggestionWord? {
    if commands.isEmpty == false, let token = commandToken(in: text, cursor: cursor) { return .command(token) }
    guard let picked, let word = referenceWord(in: text, cursor: cursor) else { return nil }
    let taken = referenceSpans(in: text, among: picked).contains { NSIntersectionRange($0.range, word.range).length > 0 }
    return taken ? nil : .reference(word)
}

/// What the list of a tab offers for a word.
@MainActor public func suggestions(for word: SuggestionWord, tab: Int, commands: [ChatCommand], catalog: ReferenceCatalog, sessionId: String?, folder: String?) -> [Suggestion] {
    let found: [Suggestion] = switch word {
    case .command(let token): commandMatches(commands, query: token.query).map(Suggestion.command)
    case .reference(let reference):
        agentChoices(catalog.agents, query: reference.query).map(Suggestion.agent)
            + sessionChoices(catalog.sessions, current: sessionId, folder: folder, query: reference.query).map(Suggestion.session)
    }
    return suggestionRows(found, tab: word.tabs[tab], recent: RecentSuggestions.standard.ids, query: word.query)
}

/// The text with the suggestion in place of the word, and where the caret goes. A session or an agent is added to `picked`. Nil when the suggestion is not of the word's symbol.
public func taking(_ suggestion: Suggestion, over word: SuggestionWord, in text: String, picked: inout [MessageReference]) -> (text: String, cursor: Int)? {
    let reference: MessageReference
    switch (suggestion, word) {
    case (.command(let command), .command(let token)): return inserting(command, over: token, in: text)
    case (.agent(let agent), .reference): reference = .agent(agent.name, token: referenceToken(name: agent.name, target: agent.name, among: picked))
    case (.session(let session), .reference): reference = .session(session.id, token: referenceToken(name: session.title, target: session.id, among: picked))
    default: return nil
    }
    guard case .reference(let typed) = word else { return nil }
    picked = picked.filter { $0.token != reference.token } + [reference]
    return inserting(reference, over: typed, in: text)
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

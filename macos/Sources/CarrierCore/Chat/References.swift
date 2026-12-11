import Foundation
import Observation

// What a message names beside its words, after an `@`: another session or the agent that does the work (files may come after). The box writes a token in the text
// and keeps what it stands for beside it; the send carries both, and the host never reads one out of the words
// (docs/specs/sessions-an-agent-can-reach.md).

public struct MessageReference: Codable, Equatable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case session, agent }

    public let kind: Kind
    /// What stands for it in the text.
    public let token: String
    public let sessionId: String?
    public let agent: String?
    /// What an agent runs with for this message; nil is the agent's own.
    public var model: String?
    public var effort: String?

    public static func session(_ id: String, token: String) -> Self { .init(kind: .session, token: token, sessionId: id, agent: nil) }
    public static func agent(_ name: String, token: String, model: String? = nil, effort: String? = nil) -> Self {
        .init(kind: .agent, token: token, sessionId: nil, agent: name, model: model, effort: effort)
    }

    /// The session or the agent it names.
    public var target: String { sessionId ?? agent ?? "" }
}

/// The word under the caret when it starts with `@`: its range (UTF-16) and what is typed after the symbol.
public struct ReferenceWord: Equatable {
    public let range: NSRange
    public let query: String
}

private func isBlank(_ unit: unichar) -> Bool {
    UnicodeScalar(unit).map { CharacterSet.whitespacesAndNewlines.contains($0) } ?? false
}

public func referenceWord(in text: String, cursor: Int) -> ReferenceWord? {
    let ns = text as NSString
    guard cursor >= 0, cursor <= ns.length else { return nil }
    var start = cursor
    while start > 0, isBlank(ns.character(at: start - 1)) == false { start -= 1 }
    var end = cursor
    while end < ns.length, isBlank(ns.character(at: end)) == false { end += 1 }
    guard start < cursor, ns.character(at: start) == 0x40 else { return nil }
    return ReferenceWord(range: NSRange(location: start, length: end - start), query: ns.substring(with: NSRange(location: start + 1, length: cursor - start - 1)))
}

/// A session the `@` list offers.
public struct SessionChoice: Equatable, Identifiable {
    public let id: String
    public let title: String
    /// The name of its repository's folder.
    public let repository: String
    public let state: ChatSession.State
    public let lastActiveAt: Int
    /// Whether it is in the repository of the session that is being written.
    public let here: Bool

    public var shortId: String { String(id.prefix(4)) }
}

/// The sessions a typed `@` leads to, by title or the start of the id: those of this repository first, each group the last active first.
/// Not the session being written, nor an archived or child one.
public func sessionChoices(_ sessions: [ChatSession], current: String?, folder: String?, query: String) -> [SessionChoice] {
    let needle = query.lowercased()
    return sessions
        .filter { $0.id != current && $0.archived == false && $0.parentSessionId == nil }
        .map { session in
            let base = session.workspace?.base ?? session.folder
            return SessionChoice(
                id: session.id, title: session.title?.isEmpty == false ? session.title! : Copy.chatReferenceUntitled(),
                repository: (base as NSString).lastPathComponent, state: session.state, lastActiveAt: session.lastActiveAt, here: base == folder
            )
        }
        .filter { needle.isEmpty || $0.title.localizedCaseInsensitiveContains(needle) || $0.id.lowercased().hasPrefix(needle) }
        .sorted { ($0.here ? 1 : 0, $0.lastActiveAt) > ($1.here ? 1 : 0, $1.lastActiveAt) }
}

/// The agents a typed `@` leads to: those that can take a delegation (found on this Mac, on a harness with permission levels).
public func agentChoices(_ agents: [ChatAgent], query: String) -> [ChatAgent] {
    let needle = query.lowercased()
    return agents.filter { $0.found && $0.harness != "agy" && (needle.isEmpty || $0.name.lowercased().contains(needle)) }
}

/// The token a picked target gets: `@` and its name, and the start of its id when another target already has that token.
public func referenceToken(name: String, target: String, among picked: [MessageReference]) -> String {
    // the host takes a token of at most 300 characters, and a title can be longer
    let token = "@" + String(name.replacingOccurrences(of: "\n", with: " ").prefix(250))
    return picked.contains { $0.token == token && $0.target != target } ? "\(token) (\(target.prefix(4)))" : token
}

/// The text with a picked reference's token in place of the word the caret was in, and where the caret goes: after one space.
public func inserting(_ reference: MessageReference, over word: ReferenceWord, in text: String) -> (text: String, cursor: Int) {
    let ns = text as NSString
    let after = NSMaxRange(word.range)
    let spaced = after < ns.length && ns.character(at: after) == 0x20
    let replaced = ns.replacingCharacters(in: word.range, with: spaced ? reference.token : reference.token + " ")
    return (replaced, word.range.location + (reference.token as NSString).length + 1)
}

/// Where the text names each reference, in order. A token counts where it starts a word and no letter or digit follows it; where two
/// overlap, the longer one.
public func referenceSpans(in text: String, among references: [MessageReference]) -> [(range: NSRange, reference: MessageReference)] {
    guard references.isEmpty == false else { return [] }
    let ns = text as NSString
    var spans: [(range: NSRange, reference: MessageReference)] = []
    // the last pick of a token is the one that stands
    let latest = Dictionary(references.map { ($0.token, $0) }, uniquingKeysWith: { _, last in last })
    for reference in latest.values.sorted(by: { $0.token.count > $1.token.count }) {
        var from = 0
        while from < ns.length {
            let found = ns.range(of: reference.token, options: .literal, range: NSRange(location: from, length: ns.length - from))
            guard found.location != NSNotFound else { break }
            from = NSMaxRange(found)
            let starts = found.location == 0 || isBlank(ns.character(at: found.location - 1))
            let ends = from == ns.length || UnicodeScalar(ns.character(at: from)).map { CharacterSet.alphanumerics.contains($0) } != true
            if starts, ends, spans.contains(where: { NSIntersectionRange($0.range, found).length > 0 }) == false { spans.append((found, reference)) }
        }
    }
    return spans.sorted { $0.range.location < $1.range.location }
}

/// What a send carries: the picked references its text still names, each once.
public func sentReferences(in text: String, picked: [MessageReference]) -> [MessageReference] {
    var seen: Set<String> = []
    return referenceSpans(in: text, among: picked).map(\.reference).filter { seen.insert($0.token).inserted }
}

/// The models and efforts an agent offers for a reference's panel.
public struct AgentTuning: Equatable {
    public let models: [ChatOption.Value]
    /// The efforts of the chosen model; empty for one with none.
    public let efforts: [ChatOption.Value]
    public let model: String?
    public let effort: String?

    public init(offer: AgentOffer, reference: MessageReference) {
        let modelOption = offer.options.first { $0.id == "model" }
        let effortOption = offer.options.first { $0.id == "effort" }
        models = modelOption?.values ?? []
        model = reference.model ?? modelOption?.current
        let chosen = models.first { [model] in $0.id == model }
        let all = effortOption?.values ?? []
        efforts = chosen?.efforts.map { levels in levels.map { level in all.first { $0.id == level } ?? ChatOption.Value(id: level, label: level.capitalized) } } ?? all
        let wanted = reference.effort ?? effortOption?.current
        effort = efforts.contains { $0.id == wanted } ? wanted : (chosen?.defaultEffort ?? efforts.first?.id)
    }

    /// What the tag says after the agent's name: "Sonnet · High".
    public var summary: String {
        let name = models.first { $0.id == model }?.label.replacingOccurrences(of: " (recommended)", with: "") ?? model
        return [name, efforts.first { $0.id == effort }?.label].compactMap { $0 }.joined(separator: " · ")
    }
}

/// What the two lists of a box are made of, read from the chat host when one of them is first needed.
@MainActor @Observable public final class ReferenceCatalog {
    public static let shared = ReferenceCatalog(host: SocketChatHost())

    /// Whether the host takes references; with one that does not, the box has no `@` list.
    public private(set) var available = false
    public private(set) var sessions: [ChatSession] = []
    /// The titles of the archived sessions: a line that names one still says what it is called.
    public private(set) var archivedTitles: [String: String] = [:]
    public private(set) var agents: [ChatAgent] = []
    public private(set) var offers: [String: AgentOffer] = [:]

    private let host: ChatHost
    private let offerStore: AgentOfferStore

    public init(host: ChatHost, offerStore: AgentOfferStore? = nil) {
        self.host = host
        self.offerStore = offerStore ?? .shared
    }

    public func load() async {
        available = (try? await host.capabilities())?.contains(.references) == true
        guard available else { return }
        if let listed = try? await host.list(archived: false) { sessions = listed }
        // a session that was read or created and archived since is not offered in the list, but its title is still its name in a line
        if let archived = try? await host.list(archived: true) { archivedTitles = Dictionary(archived.compactMap { found in found.title.map { (found.id, $0) } }, uniquingKeysWith: { first, _ in first }) }
        if let listed = try? await host.agents() { agents = listed }
        for agent in agents { if let kept = offerStore.offer(agent.name) { offers[agent.name] = kept } }
    }

    /// Asks what an agent offers, when a tag or its panel needs it.
    public func loadOffer(_ agent: String) async {
        if let kept = offerStore.offer(agent) { offers[agent] = kept }
        if let fresh = try? await offerStore.refresh(agent, host: host) { offers[agent] = fresh }
    }

    /// Reads what the tags of `references` still lack: a session's title, an agent's models.
    public func fill(_ references: [MessageReference]) async {
        if references.contains(where: { $0.sessionId.map { title(of: $0) == nil } == true }) { await load() }
        for agent in references.compactMap(\.agent) where offers[agent] == nil { await loadOffer(agent) }
    }

    /// The title the session has now; nil when it is not in the list.
    public func title(of sessionId: String) -> String? { sessions.first { $0.id == sessionId }?.title ?? archivedTitles[sessionId] }
}

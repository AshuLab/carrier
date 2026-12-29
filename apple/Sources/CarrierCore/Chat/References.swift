import Foundation
import Observation

// What a message names beside its words, after an `@`: another session, the agent that does the work or another host (files may come after). The box writes a token in the text
// and keeps what it stands for beside it; the send carries both, and the host never reads one out of the words
// (docs/specs/sessions-an-agent-can-reach.md).

public struct MessageReference: Codable, Equatable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case session, agent, host }

    public let kind: Kind
    /// What stands for it in the text.
    public let token: String
    public let sessionId: String?
    public let agent: String?
    /// What an agent runs with for this message; nil is the agent's own.
    public var model: String?
    public var effort: String?
    /// A host's: the id its server says of itself (the app's own means nothing to another server), and its name.
    public var serverId: String? = nil
    public var name: String? = nil

    public static func session(_ id: String, token: String) -> Self { .init(kind: .session, token: token, sessionId: id, agent: nil) }
    public static func agent(_ name: String, token: String, model: String? = nil, effort: String? = nil) -> Self {
        .init(kind: .agent, token: token, sessionId: nil, agent: name, model: model, effort: effort)
    }
    public static func host(_ serverId: String, name: String, token: String) -> Self {
        .init(kind: .host, token: token, sessionId: nil, agent: nil, serverId: serverId, name: name)
    }

    /// The session, the agent or the host it names.
    public var target: String { sessionId ?? agent ?? serverId ?? "" }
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
    public let state: SessionRecord.State
    public let lastActiveAt: Int
    /// Whether it is in the repository of the session that is being written.
    public let here: Bool

    public var shortId: String { String(id.prefix(4)) }
}

/// The sessions a typed `@` leads to, by title or the start of the id: those of this repository first, each group the last active first.
/// Not the session being written, nor an archived or child one, nor a voice call.
public func sessionChoices(_ sessions: [SessionRecord], current: String?, folder: String?, query: String) -> [SessionChoice] {
    let needle = query.lowercased()
    return sessions
        .filter { $0.id != current && $0.archived == false && $0.parentSessionId == nil && $0.call == false }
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
    return agents.filter { $0.found && ["claude", "codex"].contains($0.harness) && (needle.isEmpty || $0.name.lowercased().contains(needle)) }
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

/// Where the text names each of `tokens`, in order. A token counts where it starts a word and no letter or digit follows it; where two overlap, the longer one.
public func tokenSpans(in text: String, tokens: [String]) -> [(range: NSRange, token: String)] {
    let ns = text as NSString
    var spans: [(range: NSRange, token: String)] = []
    for token in Set(tokens).sorted(by: { $0.count > $1.count }) where token.isEmpty == false {
        var from = 0
        while from < ns.length {
            let found = ns.range(of: token, options: .literal, range: NSRange(location: from, length: ns.length - from))
            guard found.location != NSNotFound else { break }
            from = NSMaxRange(found)
            let starts = found.location == 0 || isBlank(ns.character(at: found.location - 1))
            let ends = from == ns.length || UnicodeScalar(ns.character(at: from)).map { CharacterSet.alphanumerics.contains($0) } != true
            if starts, ends, spans.contains(where: { NSIntersectionRange($0.range, found).length > 0 }) == false { spans.append((found, token)) }
        }
    }
    return spans.sorted { $0.range.location < $1.range.location }
}

/// Where the text names each reference, in order (`tokenSpans`).
public func referenceSpans(in text: String, among references: [MessageReference]) -> [(range: NSRange, reference: MessageReference)] {
    guard references.isEmpty == false else { return [] }
    // the last pick of a token is the one that stands
    let latest = Dictionary(references.map { ($0.token, $0) }, uniquingKeysWith: { _, last in last })
    return tokenSpans(in: text, tokens: Array(latest.keys)).compactMap { span in latest[span.token].map { (span.range, $0) } }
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

/// What the two lists of a box are made of, for the sessions of one host: an agent reaches the sessions of the host it runs on and no other's, so the sessions and the agents are the ones
/// that host's connection holds (docs/adr/server/0077), and what an agent offers is asked of that host.
@MainActor @Observable public final class ReferenceCatalog {
    private static var catalogs: [String: ReferenceCatalog] = [:]

    /// The catalog of a host (its id in the registry), made once.
    public static func of(_ host: String) -> ReferenceCatalog {
        if let known = catalogs[host] { return known }
        let made = ReferenceCatalog(host: host)
        catalogs[host] = made
        return made
    }

    public let host: String
    public private(set) var offers: [String: AgentOffer] = [:]

    private let connections: HostConnections
    private let offerStore: AgentOfferStore

    public init(host: String, connections: HostConnections? = nil, offerStore: AgentOfferStore? = nil) {
        self.host = host
        self.connections = connections ?? .shared
        self.offerStore = offerStore ?? .shared
    }

    private var connection: HostConnection? { connections.connection(for: host) }
    /// The host's sessions as of its last read.
    public var sessions: [SessionRecord] { connection?.sessions?.active ?? [] }
    /// The agents the host says it offers.
    public var agents: [ChatAgent] { connection?.offers?.agents ?? [] }

    /// Asks what an agent offers, when a tag or its panel needs it.
    public func loadOffer(_ agent: String) async {
        if let kept = offerStore.offer(agent, host: host) { offers[agent] = kept }
        guard let client = connection?.client else { return }
        if let fresh = try? await offerStore.refresh(agent, host: host, client: client) { offers[agent] = fresh }
    }

    /// Reads what the tags of `references` still lack: an agent's models.
    public func fill(_ references: [MessageReference]) async {
        for agent in references.compactMap(\.agent) where offers[agent] == nil { await loadOffer(agent) }
    }

    /// Every host the app draws, as the `@` list sees them.
    private var linkedHosts: [HostChoice] { connections.shown.map(HostChoice.init) }

    /// The hosts a typed `@` leads to in a box of this host (`hostChoices`).
    public func hosts(matching query: String) -> [HostChoice] { hostChoices(linkedHosts, session: host, query: query) }

    /// The host a tag names, as the app has it now; nil when this device does not link it.
    public func linkedHost(_ serverId: String) -> HostChoice? { linkedHosts.first { $0.serverId == serverId } }

    /// Where the session a row of this host's chat names is; nil when it is on this host.
    public func place(serverId: String?, name: String?) -> HostPlace? { HostPlace(serverId: serverId, name: name, own: host, linked: linkedHosts) }

    /// What a host's tag shows: the host as the app has it now; one this device does not link keeps the name it was sent with.
    public func hostTag(_ reference: MessageReference) -> (name: String, icon: HostIcon) {
        let linked = reference.serverId.flatMap { linkedHost($0) }
        return (linked?.name ?? reference.name ?? String(reference.token.dropFirst()), linked?.icon ?? .server)
    }

    /// The title the session has now; nil when the host does not list it.
    public func title(of sessionId: String) -> String? {
        let update = connection?.sessions
        return (update?.active ?? []).first { $0.id == sessionId }?.title ?? (update?.archived ?? []).first { $0.id == sessionId }?.title
    }
}

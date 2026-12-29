import Foundation

/// What a row names beside its words: the references of a message, who sent it when another session did, and the session a notice is about.
public struct RowMention: Equatable, Sendable {
    public var references: [MessageReference] = []
    public var from: ChatEvent.SentFrom?
    public var session: String?
    /// Where that session is, when not on this host.
    public var serverId: String?
    public var host: String?

    public init(references: [MessageReference] = [], from: ChatEvent.SentFrom? = nil, session: String? = nil, serverId: String? = nil, host: String? = nil) {
        (self.serverId, self.host) = (serverId, host)
        self.references = references
        self.from = from
        self.session = session
    }
}

/// The mentions of the events that have any, by the id of their row.
public func rowMentions(_ events: [ChatEvent]) -> [String: RowMention] {
    Dictionary(events.compactMap { event -> (String, RowMention)? in
        guard event.references != nil || event.from != nil || event.session != nil else { return nil }
        return ("e\(event.id)", RowMention(references: event.references ?? [], from: event.from, session: event.session, serverId: event.serverId, host: event.host))
    }, uniquingKeysWith: { _, last in last })
}

extension ConversationModel {
    /// What the row `rowId` names: a message on its way names what was sent with it.
    public func mention(of rowId: String) -> RowMention? {
        mentions[rowId] ?? (rowId == "outgoing" || rowId == "first-message" ? RowMention(references: sentTags) : nil)
    }
}

import Foundation

/// One thing the iPhone's feed draws, in the order it is drawn: a row of the conversation, the preparation of a worktree under the message it belongs to, or the line that says the agent is at work.
/// It holds everything its view draws from, so the feed can tell by `==` which items changed and draw only those.
public struct FeedItem: Identifiable, Equatable {
    public enum Content: Equatable {
        case row(FeedRow)
        case preparation(PreparationGroup)
        /// The agent has the turn and nothing of it shows yet.
        case working
    }

    public let id: String
    public let content: Content
    /// When the row's event happened, in ms; nil for what is not a stored message, a notice or a cut.
    public var time: Int?
    /// What the turn that ended on this answer says of itself (the model, how long, the tokens).
    public var summary: TurnSummary?
    /// The account the row happened with: the session's agent now, and before a change of agent the one it was then.
    public var agent: String
    /// Whether this is the stopped or failed turn the person can still act on: Continue and Try again show only there.
    public var offersWayOut: Bool

    public init(id: String, content: Content, time: Int? = nil, summary: TurnSummary? = nil, agent: String = "", offersWayOut: Bool = false) {
        (self.id, self.content, self.time, self.summary, self.agent, self.offersWayOut) = (id, content, time, summary, agent, offersWayOut)
    }
}

/// The items of the feed for a conversation's rows: what `visibleFeed` leaves, with the closing line of a turn folded into its answer, each preparation where it stands (`preparationGroupPlace`), and the line
/// of the agent at work at the end. The runs of steps stay in the feed as rows (the iPhone draws each as a line), whatever the Mac's tool setting is.
public func feedItems(
    rows: [FeedRow], groups: [PreparationGroup], times: [String: Int], agent: String, busy: Bool, preparing: Bool, waiting: Bool, takesMessages: Bool, refused: Bool
) -> [FeedItem] {
    let (feed, closing) = foldingClosingLines(visibleFeed(rows, mode: .collapsed))
    let open = openOutcome(rows)
    let agents = rowAgents(feed, now: agent)
    let places = groups.map { (group: $0, place: preparationGroupPlace(of: $0, in: feed)) }
    func item(_ group: PreparationGroup) -> FeedItem { FeedItem(id: "preparation-\(group.id)", content: .preparation(group)) }
    var items = places.filter { $0.place == .top }.map { item($0.group) }
    for row in feed {
        items.append(FeedItem(
            id: row.id, content: .row(row), time: times[row.id], summary: closing[row.id], agent: agents[row.id] ?? agent,
            offersWayOut: row.id == open && refused == false && takesMessages
        ))
        items += places.filter { $0.place == .after(row.id) }.map { item($0.group) }
    }
    if busy, preparing == false, waiting == false, showsWorking(after: feed.last) { items.append(FeedItem(id: "working", content: .working)) }
    return items
}

/// Whether the line of the agent at work stands at the end: not while the answer being written shows its own cursor, nor over a run of steps that is going on and says so itself.
private func showsWorking(after last: FeedRow?) -> Bool {
    switch last {
    case .agent(_, _, true)?: false
    case .tools(_, let group)?: group.isWorking == false
    default: true
    }
}

/// How many answers and outcomes came after the row the person was last at the end of: what the "N new" pill says. A row that is not there any more (the feed was made again around it) counts nothing.
public func newRowCount(in items: [FeedItem], after seen: String?) -> Int {
    guard let seen, let at = items.firstIndex(where: { $0.id == seen }) else { return 0 }
    return items[(at + 1)...].filter {
        guard case .row(let row) = $0.content else { return false }
        switch row {
        case .agent, .error, .stopped, .handedBack: return true
        default: return false
        }
    }.count
}

/// A message's Markdown with the inline marks (bold, links, code ticks) read and dropped; the line breaks and the code blocks stay as they are. What "Copy as plain text" puts on the pasteboard and what VoiceOver reads.
public func plainText(of markdown: String) -> String {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: markdown, options: options)).map { String($0.characters) } ?? markdown
}

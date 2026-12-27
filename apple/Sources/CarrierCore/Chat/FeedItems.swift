import Foundation

/// What a run of the agent's work draws itself from: whether it is the one working now, whether an approval holds it, when the turn began.
public struct WorkState: Equatable {
    public let live: Bool
    public let waiting: Bool
    public let since: Int?

    public init(live: Bool, waiting: Bool, since: Int?) {
        self.live = live
        self.waiting = waiting
        self.since = since
    }
}

/// Where the agent is at work in a conversation while a turn goes on, for the Mac's feed and the iPhone's alike: the run it works in (the last of the feed, when no message comes after it), whether an approval holds it, when the turn
/// began, and whether it has done nothing yet that shows (the card of its work stands in the feed already, as "Thinking", so the first step takes its place unseen).
public struct FeedWorking: Equatable {
    public let run: String?
    public let waiting: Bool
    public let began: Int?
    public let thinking: Bool

    /// `feed` is what the feed shows (`visibleFeed`) and `closing` the ends of turns folded into their answers (`foldingClosingLines`); `waiting` is whether an approval waits (it is not in the feed: `pendingApprovals` of the conversation's rows).
    public init(feed: [FeedRow], closing: [String: TurnSummary], times: [String: Int], waiting: Bool, busy: Bool, preparing: Bool) {
        run = busy ? workInProgress(in: feed) : nil
        self.waiting = waiting
        began = Self.opener(of: feed, closing: closing).flatMap { times[$0] }
        if busy, preparing == false, run == nil, case .user? = feed.last { thinking = true } else { thinking = false }
    }

    /// The message that opened the last turn: the first one after the turn before it, as the ones that follow steer it.
    private static func opener(of feed: [FeedRow], closing: [String: TurnSummary]) -> String? {
        var first: String?
        for row in feed.reversed() {
            switch row {
            case .user(let id, _): first = id
            case .turnEnd, .stopped, .cleared: return first
            case .agent(let id, _, _) where closing[id] != nil: return first
            // these can also come in the middle of a turn
            case .compacted, .error: if let first { return first }
            default: continue
            }
        }
        return first
    }

    /// What a run of the feed draws itself from; nil for one that has nothing live in it.
    public func state(of id: String, group: ToolGroup) -> WorkState? {
        id == run || group.runningSubagents > 0 ? WorkState(live: id == run, waiting: waiting, since: began) : nil
    }
}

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
    /// What a run that works now draws itself from; nil for any other row. A run that works has no steps in its row: its cell reads them from the model's rows (`ConversationModel.rows`), so a step the agent takes does not make the cell draw
    /// and measure itself again when the card's height does not change.
    public var work: WorkState?

    public init(id: String, content: Content, time: Int? = nil, summary: TurnSummary? = nil, agent: String = "", offersWayOut: Bool = false, work: WorkState? = nil) {
        (self.id, self.content, self.time, self.summary, self.agent, self.offersWayOut, self.work) = (id, content, time, summary, agent, offersWayOut, work)
    }

    /// The id of the card of the agent's work between sending and its first step.
    public static let thinkingId = "thinking"

    /// What is at the end only while the agent has the turn and is no message to count from or to be kept where it was: the working line and the thinking card.
    public var comesAndGoes: Bool { content == .working || id == Self.thinkingId }
}

/// The newest output of the feed: its last message or card, and how many steps a run that works there shows, which its item does not carry.
public struct FeedTail: Equatable {
    private let id: String?
    private let content: FeedItem.Content?
    private let steps: Int

    public init(items: [FeedItem], rows: [FeedRow], showsReasoning: Bool) {
        let last = items.last { $0.comesAndGoes == false }
        var steps = 0
        if let last, last.work?.live == true {
            for case .tools(let id, let group) in rows.reversed() where id == last.id {
                steps = group.showing(reasoning: showsReasoning).steps.count
                break
            }
        }
        (id, content, self.steps) = (last?.id, last?.content, steps)
    }
}

/// The items of the feed for a conversation's rows: what `visibleFeed` leaves, with the closing line of a turn folded into its answer, each preparation where it stands (`preparationGroupPlace`), and the line
/// of the agent at work at the end: the card of its work when it has done nothing yet that shows, a line when it has the turn and no run is there to say so. The runs of steps stay in the feed as rows, whatever the Mac's tool setting is;
/// the one that works now carries its `work`.
public func feedItems(
    rows: [FeedRow], groups: [PreparationGroup], times: [String: Int], agent: String, busy: Bool, preparing: Bool, waiting: Bool, takesMessages: Bool, refused: Bool,
    showsReasoning: Bool = true
) -> [FeedItem] {
    let (feed, closing) = foldingClosingLines(visibleFeed(rows, mode: .collapsed, showsReasoning: showsReasoning))
    let open = openOutcome(rows)
    let agents = rowAgents(feed, now: agent)
    let places = groups.map { (group: $0, place: preparationGroupPlace(of: $0, in: feed)) }
    let working = FeedWorking(feed: feed, closing: closing, times: times, waiting: waiting, busy: busy, preparing: preparing)
    func item(_ group: PreparationGroup) -> FeedItem { FeedItem(id: "preparation-\(group.id)", content: .preparation(group)) }
    var items = places.filter { $0.place == .top }.map { item($0.group) }
    for row in feed {
        var shown = row
        var work: WorkState?
        if case .tools(let id, let group) = row, let state = working.state(of: id, group: group) {
            work = state
            shown = .tools(id: id, ToolGroup(calls: []))
        }
        items.append(FeedItem(
            id: row.id, content: .row(shown), time: times[row.id], summary: closing[row.id], agent: agents[row.id] ?? agent,
            offersWayOut: row.id == open && refused == false && takesMessages, work: work
        ))
        items += places.filter { $0.place == .after(row.id) }.map { item($0.group) }
    }
    if working.thinking {
        items.append(FeedItem(id: FeedItem.thinkingId, content: .row(.tools(id: FeedItem.thinkingId, ToolGroup(calls: []))), work: WorkState(live: true, waiting: working.waiting, since: working.began)))
    } else if busy, preparing == false, working.waiting == false, showsWorking(after: feed.last) {
        items.append(FeedItem(id: "working", content: .working))
    }
    return items
}

/// Whether the line of the agent at work stands at the end: not while the answer being written shows its own cursor, nor over a run of steps, which is live and says what the agent does.
private func showsWorking(after last: FeedRow?) -> Bool {
    switch last {
    case .agent(_, _, true)?, .tools?: false
    default: true
    }
}

/// The row the person has seen when the feed is at its end: the last one that is not the line of the agent at work, nor the answer being written, which becomes a row with another id when it ends and would be "not there any more" (what the button back to the end counts from).
public func lastSeenRow(in items: [FeedItem]) -> String? {
    items.last { item in
        if item.comesAndGoes { return false }
        if case .row(.agent(_, _, true)) = item.content { return false }
        return true
    }?.id
}

/// How many answers and outcomes came after the row the person was last at the end of: what "N new" says on the button back to the end. A row that is not there any more (the feed was made again around it) counts nothing.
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
    if let known = plainTexts.object(forKey: markdown as NSString) { return known as String }
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    let made = (try? AttributedString(markdown: markdown, options: options)).map { String($0.characters) } ?? markdown
    plainTexts.setObject(made as NSString, forKey: markdown as NSString, cost: markdown.utf8.count)
    return made
}

/// The plain texts that were made: a row's view asks for it each time it is drawn, and a long message is not read again for each.
private nonisolated(unsafe) let plainTexts: NSCache<NSString, NSString> = {
    let cache = NSCache<NSString, NSString>()
    cache.totalCostLimit = 4_000_000
    return cache
}()

/// A link in a message: the words it is written with and where it goes.
public struct MessageLink: Equatable, Sendable {
    public let title: String
    public let url: URL
}

/// The links of a message in the order they are written, each address once: what VoiceOver offers as actions, since it reads the message as one element. Code is not read for links.
public func messageLinks(in markdown: String) -> [MessageLink] {
    var found: [MessageLink] = []
    func add(_ text: AttributedString) {
        for run in text.runs {
            guard let url = run.link, found.contains(where: { $0.url == url }) == false else { continue }
            found.append(MessageLink(title: String(text[run.range].characters), url: url))
        }
    }
    func walk(_ blocks: [MarkdownBlock]) {
        for block in blocks {
            switch block {
            case .line(let text), .heading(_, let text), .bullet(_, let text), .task(_, _, let text), .numbered(_, _, let text), .footnote(_, let text): add(text)
            case .quote(let inside), .alert(_, let inside): walk(inside)
            case .details(let summary, let inside):
                add(summary)
                walk(inside)
            case .table(let table):
                table.header.forEach(add)
                table.rows.forEach { $0.forEach(add) }
            case .code, .mermaid, .gap, .math, .rule: break
            }
        }
    }
    walk(MarkdownMemory.shared.blocks(of: markdown, ended: true))
    return found
}

/// The Mermaid sources of a message in the order they are written: what VoiceOver offers to open, for the same reason as the links.
public func messageDiagrams(in markdown: String) -> [String] {
    func sources(_ blocks: [MarkdownBlock]) -> [String] {
        blocks.flatMap { block in
            switch block {
            case .mermaid(let source, _): [source]
            case .quote(let inside), .alert(_, let inside), .details(_, let inside): sources(inside)
            default: [String]()
            }
        }
    }
    return sources(MarkdownMemory.shared.blocks(of: markdown, ended: true))
}

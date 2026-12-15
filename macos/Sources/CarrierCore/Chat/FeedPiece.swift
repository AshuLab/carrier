import Foundation

// What a conversation makes of a stretch of its events, and where its feed can be cut (docs/research/where-the-feed-can-be-cut.md, ADR 0095): the newest stretch is made again on
// each change, the older ones once, and the pieces joined are what the whole transcript makes, on every golden conversation (`FeedCutTests`). Pure values, so it runs off the main thread.

/// The events a turn is made of: what the feed draws in order, and what a turn's end closes. A `notice`, a `step`, a `process` and a subagent's own events are not part of it.
private let turnFlow: Set<String> = ["user", "assistant", "reasoning", "tool_start", "tool_end", "approval", "approval_answered", "compact", "error", "turn_end"]

/// The rows of a stretch of events and everything else the conversation reads off them.
struct FeedPiece {
    var rows: [FeedRow] = []
    /// The context the stretch ends with, which a `/clear` in the stretch after it says it freed.
    var context: Double?
    var forkPoints: [String: Int] = [:]
    var mentions: [String: RowMention] = [:]
    /// When each message, cut and notice happened, by the id of its row.
    var times: [String: Int] = [:]
    /// The processes that ended, the last to end first, each once.
    var ended: [EndedProcess] = []
    var taskIds: Set<String> = []
    var launched: [Launched] = []

    init() {}

    init(_ events: [ChatEvent], contextBefore: Double?, streaming: String = "", pending: Set<String> = [], working: Bool = true) {
        rows = chatFeed(events, streaming: streaming, pending: pending, working: working, contextBefore: contextBefore)
        context = contextEnding(rows, before: contextBefore)
        forkPoints = CarrierCore.forkPoints(in: events)
        mentions = rowMentions(events)
        times = Dictionary(events.compactMap { event -> (String, Int)? in
            switch event.kind {
            case "user", "assistant", "error", "compact", "notice": ("e\(event.id)", event.at)
            // a stopped turn's cut is the second row of its `turn_end`
            case "turn_end": (event.outcome == "interrupted" ? "e\(event.id)-stopped" : "e\(event.id)", event.at)
            default: nil
            }
        }) { $1 }
        ended = endedProcesses(in: events)
        taskIds = Set(events.compactMap { $0.kind == "task" ? $0.taskId : nil })
        launched = launchedSubagents(in: events, rows: rows, working: working)
    }

    /// Joins the stretch that comes right after this one.
    mutating func append(_ next: FeedPiece) {
        rows += next.rows
        context = next.context
        forkPoints.merge(next.forkPoints) { $1 }
        mentions.merge(next.mentions) { $1 }
        times.merge(next.times) { $1 }
        let newer = Set(next.ended.map(\.id))
        ended = next.ended + ended.filter { newer.contains($0.id) == false }
        taskIds.formUnion(next.taskIds)
        launched += next.launched
    }

    /// The newest place the feed of `events[start...]` can be cut, which is the index of a message of the person: the turn before it has ended (its last event is a `turn_end`)
    /// and no subagent runs. `start` is a cut already made (or 0), so what is before it has ended and runs nothing; nil when there is no cut after `start`.
    static func cut(in events: [ChatEvent], after start: Int) -> Int? {
        var cut: Int?
        var ended = true
        var running: Set<String> = []
        for index in start..<events.count {
            let event = events[index]
            if event.kind == "user", event.parentCallId == nil, index > start, ended, running.isEmpty { cut = index }
            if event.parentCallId == nil, turnFlow.contains(event.kind) { ended = event.kind == "turn_end" }
            guard event.kind == "task", let task = event.taskId else { continue }
            switch event.state {
            case "started": running.insert(task)
            case "completed", "failed", "stopped": running.remove(task)
            default: break
            }
        }
        return cut
    }
}

// MARK: what the conversation asks for on each change

/// What one change of the conversation hands to the pass that makes its feed: values only, so the pass runs off the main thread.
struct FeedJob {
    var events: [ChatEvent]
    /// The older stretches, made once, and how many events they hold.
    var sealed: FeedPiece
    var sealedCount: Int
    var streaming: String
    var pending: Set<String>
    var working: Bool
    var outgoing: ConversationModel.Outgoing?
    var firstMessage: String?
    /// The subagent view that is open, if any, and the rows the view draws now (for a quota error that is new).
    var openCall: String?
    var shown: [FeedRow]
}

/// What the pass made: all the model keeps of the events, and the sealed part for the next change.
struct FeedMade {
    var piece: FeedPiece
    var rows: [FeedRow]
    var sealed: FeedPiece
    var sealedCount: Int
    /// The events `chatFeed` was given: the newest stretch and what was sealed now.
    var work: Int
    var openCall: String?
    var openSubagent: SubagentWork?
    var quotaError: Bool
}

/// The feed and everything beside it for the events of `job`: the stretch before the newest cut is made once and kept in `sealed`, the stretch after it is made again.
func makeFeed(_ job: FeedJob) -> FeedMade {
    let signpost = Signposts.feed.beginInterval("chat feed")
    var sealed = job.sealed
    var sealedCount = job.sealedCount
    var work = 0
    if let cut = FeedPiece.cut(in: job.events, after: sealedCount) {
        sealed.append(FeedPiece(Array(job.events[sealedCount..<cut]), contextBefore: sealed.context, working: job.working))
        work += cut - sealedCount
        sealedCount = cut
    }
    let tail = Array(job.events[sealedCount...])
    work += tail.count
    var piece = sealed
    piece.append(FeedPiece(tail, contextBefore: sealed.context, streaming: job.streaming, pending: job.pending, working: job.working))
    var rows = showing(job.outgoing, in: piece.rows, events: job.events)
    if let firstMessage = job.firstMessage, job.events.contains(where: { $0.kind == "user" }) == false { rows.insert(.user(id: "first-message", text: firstMessage), at: 0) }
    Signposts.feed.endInterval("chat feed", signpost, "\(work) of \(job.events.count) events")
    return FeedMade(
        piece: piece, rows: rows, sealed: sealed, sealedCount: sealedCount, work: work, openCall: job.openCall,
        openSubagent: job.openCall.flatMap { subagentWork(in: job.events, call: $0, working: job.working) }, quotaError: quotaErrorAppeared(from: job.shown, to: rows)
    )
}

/// The message of a switch and the switch itself in the feed: before the host records them they are drawn from what the person did; once it does, its own
/// rows take the same ids, so nothing is drawn twice and nothing moves, and the divider's spinner turns back into its arrow where it stands.
private func showing(_ outgoing: ConversationModel.Outgoing?, in rows: [FeedRow], events: [ChatEvent]) -> [FeedRow] {
    guard let outgoing else { return rows }
    let recordedSwitch = events.first { $0.id > outgoing.afterId && $0.switched != nil }
    let recordedMessage = events.first { $0.id > outgoing.afterId && $0.kind == "user" }
    var shown = rows.map { row -> FeedRow in
        switch row {
        case .switched(let id, let switched) where id == recordedSwitch.map({ "e\($0.id)" }): .switched(id: "outgoing-switch", switched)
        case .user(let id, let text) where id == recordedMessage.map({ "e\($0.id)" }): .user(id: "outgoing", text: text)
        default: row
        }
    }
    if recordedSwitch == nil { shown.append(.switching(id: "outgoing-switch", outgoing.switched)) }
    if recordedMessage == nil { shown.append(.user(id: "outgoing", text: outgoing.text)) }
    return shown
}

import Foundation
import Observation

/// The id of the row of the message being written.
let streamingRowId = "streaming"

/// The rows the events make, in order, and then the message in progress when `streaming` has text. Consecutive calls are one row
/// at the place where the first started, each completed by its end (a turn that ends first stops the calls still going); an
/// approval is one row at the place where it was asked: a card while its id is in `pending` (what the host still waits for),
/// a line once answered, and a plain line when it is neither (the turn ended without it).
/// A `reasoning` event is a thought of the run of calls it comes in (the host stores each block where the agent had it); one that comes
/// before the first call of a run waits for it, and one with no call after it is a run of its own, before the message or the end of its
/// turn: the agent's work is always above its answer. A subagent belongs to the run that launched it, built from the `task` events that share its
/// launching call's id and the events made inside it (`parentCallId`); the launching call is not one of the run's calls, and a subagent goes on
/// from events that come after the turn ended. Neither its own steps nor a nested subagent is drawn in the conversation; `subagentsList` lists them
/// in the header. A subagent that started and never ended, in a session that is not `working`, is shown stopped: the host that ran it is gone.
/// Anything else the host may add is not drawn.
/// `contextBefore` is the context the turns before these events ended with (`contextEnding` of the rows before), which a `/clear` here says it freed: the feed of a stretch
/// cut where `FeedPiece.cut` says is the feed of the whole transcript (docs/research/where-the-feed-can-be-cut.md).
public func chatFeed(
    _ events: [ChatEvent], streaming: String = "", pending: Set<String> = [], working: Bool = true, contextBefore: Double? = nil, bundle: Bundle? = nil, locale: Locale = .current
) -> [FeedRow] {
    var rows: [FeedRow] = []
    // where each call still going is: its row and its place in it
    var going: [String: (row: Int, call: Int)] = [:]
    var asked: [String: (row: Int, event: ChatEvent)] = [:]
    var turnStart: Int?
    /// The context the last turn that said it ended with: what a `/clear` frees.
    var lastContext = contextBefore
    var held: [Thought] = []
    // the calls that launched a subagent of the main agent (a `task` event names its call), and where each subagent is: its row and its place in it
    let nested = Set(events.compactMap { $0.kind == "task" && $0.parentCallId != nil ? $0.callId : nil })
    let launching = Set(events.compactMap { $0.kind == "task" && $0.parentCallId == nil ? $0.callId : nil }).subtracting(nested)
    var subagents: [String: (row: Int, index: Int)] = [:]
    // the row of each call that reaches another session and has not ended, and its place in it for a delegation, which shares its row
    var reaching: [String: Int] = [:]
    // the calls that ask how the delegated agents stand, and those of them not ended yet
    var polls: Set<String> = []
    var livePolls: Set<String> = []
    // the rows of what came back that this chat has not got yet, by session: owed a wake or held by a wait (`answering`) or offered with its button (`unread`); `holding` are the waits a row waits for
    var answering: [String: Int] = [:]
    var holding: [Int: Set<String>] = [:]
    var unread: [String: Int] = [:]
    func reading(_ row: Int, _ now: HandBack.Reading?) {
        guard case .handedBack(let id, var back) = rows[row] else { return }
        back.reading = now
        rows[row] = .handedBack(id: id, back)
    }
    // a wait of this chat answered (all of them when the turn ended): the answers it held are read
    func answered(by call: String?) {
        for (row, calls) in holding {
            let rest = call.map { calls.subtracting([$0]) } ?? []
            holding[row] = rest.isEmpty ? nil : rest
            if rest.isEmpty { reading(row, .read) }
        }
    }
    // thoughts no call came to take: a run of their own, where the piece that ends them begins
    func release() {
        guard let first = held.first else { return }
        rows.append(.tools(id: first.id, ToolGroup(calls: [], thoughts: held, since: turnStart)))
        held = []
    }
    for event in events {
        // made inside a subagent: the main conversation does not draw it, it is what its row says it is doing
        if let parent = event.parentCallId {
            if let spot = subagents[parent], case .tools(let group, var run) = rows[spot.row] {
                run.subagents[spot.index].apply(inside: event)
                rows[spot.row] = .tools(id: group, run)
            }
            continue
        }
        let id = "e\(event.id)"
        if event.kind == "tool_end", let call = event.callId, livePolls.remove(call) != nil { answered(by: call) }
        switch event.kind {
        case "task":
            guard let call = event.callId, launching.contains(call) else { continue }
            if let spot = subagents[call], case .tools(let group, var run) = rows[spot.row] {
                run.subagents[spot.index].apply(task: event)
                rows[spot.row] = .tools(id: group, run)
            } else {
                subagents[call] = place(Subagent(task: event, bundle: bundle, locale: locale), in: &rows, id: id, held: &held)
            }
        case "tool_start" where event.callId.map(launching.contains) == true, "tool_end" where event.callId.map(launching.contains) == true:
            continue
        case "reasoning":
            // trimmed: the provider's blocks start and end with blank lines, and the card shows two lines of a thought
            guard let text = event.text?.trimmingCharacters(in: .whitespacesAndNewlines), text.isEmpty == false else { continue }
            if case .tools(let group, var run)? = rows.last {
                run.thoughts.append(Thought(id: id, text: text, at: event.at, before: run.calls.count))
                rows[rows.count - 1] = .tools(id: group, run)
            } else {
                held.append(Thought(id: id, text: text, at: event.at, before: 0))
            }
        case "user":
            release()
            for (session, row) in unread {
                if case .handedBack(_, let back) = rows[row], back.carries(event) { reading(row, .sent); unread[session] = nil }
            }
            turnStart = event.at
            rows.append(.user(id: id, text: event.text ?? ""))
        case "assistant":
            release()
            rows.append(.agent(id: id, text: event.text ?? "", inProgress: false))
        case "tool_start" where event.tool.map(delegationPolls.contains) == true:
            if let call = event.callId { polls.insert(call); livePolls.insert(call) }
        // one that failed is drawn, as any call: its words are not lost
        case "tool_end" where event.callId.map(polls.contains) == true && event.status != "err":
            continue
        case "tool_start" where SessionReach(start: event) != nil:
            release()
            let reach = SessionReach(start: event)!
            rows.append(reach.isHandOver ? .handedOver(id: id, reach) : .reach(id: id, reach))
            if let call = event.callId { reaching[call] = rows.count - 1 }
        case "tool_end" where event.callId.flatMap({ reaching[$0] }) != nil:
            guard let call = event.callId, let row = reaching.removeValue(forKey: call) else { continue }
            change(&rows[row]) { $0.finish(event) }
        case "tool_start":
            let call = ToolCall(start: event)
            going[call.id] = place(call, in: &rows, id: id, held: &held)
        case "tool_end":
            if let call = event.callId, let spot = going.removeValue(forKey: call), case .tools(let group, var calls) = rows[spot.row] {
                calls.calls[spot.call].finish(event)
                rows[spot.row] = .tools(id: group, calls)
            } else {
                _ = place(ToolCall(orphanEnd: event), in: &rows, id: id, held: &held)
            }
        case "approval":
            if let approval = event.approvalId { asked[approval] = (rows.count, event) }
            if let approval = event.approvalId, pending.contains(approval) {
                let tool = event.tool ?? Copy.chatApprovalTheTool(bundle: bundle, locale: locale)
                let question = Copy.chatApprovalAllow(tool: tool, bundle: bundle, locale: locale)
                rows.append(.approval(id: id, ApprovalCard(approvalId: approval, question: question, tool: tool, arg: event.arg, choices: event.choices ?? [], questions: event.questions ?? [])))
            } else {
                rows.append(.line(id: id, text: Copy.chatApprovalNoLongerWaiting(what: what(event), bundle: bundle, locale: locale)))
            }
        case "approval_answered":
            guard let approval = event.approvalId, let question = asked[approval] else { continue }
            rows[question.row] = decided(question.event, choice: event.choiceId, answers: event.answers, id: rows[question.row].id, bundle: bundle, locale: locale)
        case "turn_end":
            release()
            livePolls = []
            answered(by: nil)
            for spot in going.values {
                guard case .tools(let group, var calls) = rows[spot.row] else { continue }
                calls.calls[spot.call].stop()
                rows[spot.row] = .tools(id: group, calls)
            }
            going = [:]
            for row in reaching.values { change(&rows[row]) { $0.stop() } }
            reaching = [:]
            if event.outcome == "error" { markLastRunErred(in: &rows) }
            // a `/clear` the agent answered with nothing: the empty line of its turn is the divider of the clear, and the context starts again from none
            if event.outcome != "error", event.outcome != "interrupted", case .user(_, let said)? = rows.last, isClearCommand(said) {
                rows.append(.cleared(id: id, freed: lastContext))
                lastContext = nil
            } else if case .compacted? = rows.last {
                // a `/compact` the agent answered with nothing more: the cut is what the turn said, and its own line of statistics would only be empty
            } else if let summary = TurnSummary(event, turnStart: turnStart) {
                rows.append(.turnEnd(id: id, summary))
                lastContext = summary.contextTokens ?? lastContext
            }
            if event.outcome == "interrupted" { rows.append(.stopped(id: "\(id)-stopped")) }
            turnStart = nil
        case "error":
            release()
            rows.append(.error(id: id, text: event.text ?? Copy.chatErrorGeneric(bundle: bundle, locale: locale)))
        case "compact":
            release()
            rows.append(.compacted(id: id, Compaction(event)))
            // what it left is the context now (a failed one changed nothing)
            if event.error == nil { lastContext = event.after }
        case "notice":
            // said by the host (a resume that began a new conversation): a notice, never the banner of a failed turn; a change of agent is its own row
            release()
            // the end of a session or run started here, for a chat that could not be woken: its answer row says it, and whether a wait of this chat gave it the answer
            if HandBack.endNotices.contains(event.code ?? "") {
                guard let session = event.session, let row = answering.removeValue(forKey: session), case .handedBack(_, let back) = rows[row] else { continue }
                if event.waited == true {
                    if livePolls.isEmpty { reading(row, .read) } else { holding[row] = livePolls; reading(row, .waiting) }
                } else if back.answer.isEmpty {
                    reading(row, nil)
                } else {
                    unread[session] = row
                    reading(row, .unread)
                }
                continue
            }
            if let switched = event.switched { rows.append(.switched(id: id, switched)) }
            else if let forked = forkedRow(id: id, event) { rows.append(forked) }
            else if let text = event.shown(event.text, bundle: bundle, locale: locale) {
                rows.append(SessionNotice(code: event.code).map { .notice(id: id, $0, text: text) } ?? .line(id: id, text: text))
            }
        case "handback":
            release()
            if let back = HandBack(event) {
                rows.append(.handedBack(id: id, back))
                if back.reading != nil { answering[back.session] = rows.count - 1 }
            }
        case "wake":
            // the end of a session this one created, which opened the turn that follows: its answer row says it
            release()
            if let session = event.session, let row = answering.removeValue(forKey: session) { reading(row, .read) }
        default:
            continue
        }
    }
    release()
    if working == false, let last = events.last?.at {
        for index in rows.indices {
            guard case .tools(let id, var run) = rows[index], run.runningSubagents > 0 else { continue }
            for slot in run.subagents.indices where run.subagents[slot].status == .running { run.subagents[slot].stop(at: last) }
            rows[index] = .tools(id: id, run)
        }
    }
    // a run that is one read of a session and nothing else stays the line it always was; with other steps around it, the read is one of them
    for index in rows.indices {
        guard case .tools(let id, let run) = rows[index], run.thoughts.isEmpty, run.subagents.isEmpty, run.calls.count == 1, let reach = SessionReach(lone: run.calls[0]) else { continue }
        rows[index] = .reach(id: id, reach)
    }
    if streaming.isEmpty == false { rows.append(.agent(id: streamingRowId, text: streaming, inProgress: true)) }
    return rows
}

/// Changes the reach of a row, or the hand-over it is.
private func change(_ row: inout FeedRow, _ body: (inout SessionReach) -> Void) {
    switch row {
    case .reach(let id, var reach):
        body(&reach)
        row = .reach(id: id, reach)
    case .handedOver(let id, var reach):
        body(&reach)
        row = .handedOver(id: id, reach)
    default: break
    }
}

/// The context the rows end with, as `chatFeed` keeps it: the last turn that said its context, what a `compact` left (a failed one changed nothing) or none after a `/clear`;
/// `before` when the rows say nothing of it.
func contextEnding(_ rows: [FeedRow], before: Double?) -> Double? {
    for row in rows.reversed() {
        switch row {
        case .turnEnd(_, let summary): if let context = summary.contextTokens { return context }
        case .compacted(_, let cut): if cut.error == nil { return cut.after }
        case .cleared: return nil
        default: break
        }
    }
    return before
}

/// The cut a fork starts with, from the host's notice that names its source and the turn.
private func forkedRow(id: String, _ event: ChatEvent) -> FeedRow? {
    guard event.code == "session.notice.forked" || event.code == "session.notice.forkedWithoutFiles",
          case .string(let from)? = event.params?["title"], case .number(let turn)? = event.params?["turn"] else { return nil }
    return .forked(id: id, from: from, turn: Int(turn), filesRewound: event.code == "session.notice.forked")
}

/// Whether the host said it in a fork: where it was cut from, and what of the source it lacks. `leftOutOfSnapshot` is not one: it is said in the source, which a later turn left a file out of.
func isForkNotice(_ event: ChatEvent) -> Bool {
    ["session.notice.forked", "session.notice.forkedWithoutFiles", "session.notice.forkedByHandoff", "session.notice.forkLeftOut"].contains(event.code)
}

/// Where a fork can be asked: the last answer of each turn the host marked `forkable`, by the id of its row, with the id of the `turn_end` the request names.
/// A marked turn with no answer of its own has nowhere to offer it.
func forkPoints(in events: [ChatEvent]) -> [String: Int] {
    var points: [String: Int] = [:]
    var answer: String?
    for event in events where event.parentCallId == nil {
        switch event.kind {
        case "user": answer = nil
        case "assistant": answer = "e\(event.id)"
        case "turn_end":
            if event.forkable == true, let answer { points[answer] = event.id }
            answer = nil
        default: break
        }
    }
    return points
}

/// The ids of the subagents the events show running, in the order they started: a start with no end, as the host counts them.
func runningTasks(in events: [ChatEvent]) -> [String] {
    var running: [String] = []
    for event in events where event.kind == "task" {
        guard let task = event.taskId else { continue }
        switch event.state {
        case "started": if running.contains(task) == false { running.append(task) }
        case "completed", "failed", "stopped": running.removeAll { $0 == task }
        default: break
        }
    }
    return running
}

/// The run a turn that failed ended in: the last one of the turn, when the agent had not written an answer after it.
private func markLastRunErred(in rows: inout [FeedRow]) {
    for index in rows.indices.reversed() {
        switch rows[index] {
        case .tools(let id, var group):
            group.erred = true
            rows[index] = .tools(id: id, group)
            return
        case .user, .agent: return
        default: continue
        }
    }
}

/// Puts a call at the end of the run the last row is, or opens a row for it that starts with the thoughts that were waiting.
private func place(_ call: ToolCall, in rows: inout [FeedRow], id: String, held: inout [Thought]) -> (row: Int, call: Int) {
    if case .tools(let group, var run)? = rows.last {
        run.calls.append(call)
        rows[rows.count - 1] = .tools(id: group, run)
        return (rows.count - 1, run.calls.count - 1)
    }
    rows.append(.tools(id: held.first?.id ?? id, ToolGroup(calls: [call], thoughts: held)))
    held = []
    return (rows.count - 1, 0)
}

/// Puts a subagent at the end of the run the last row is, or opens a row for it, as `place` does for a call.
private func place(_ subagent: Subagent, in rows: inout [FeedRow], id: String, held: inout [Thought]) -> (row: Int, index: Int) {
    if case .tools(let group, var run)? = rows.last {
        run.subagents.append(subagent)
        rows[rows.count - 1] = .tools(id: group, run)
        return (rows.count - 1, run.subagents.count - 1)
    }
    rows.append(.tools(id: held.first?.id ?? id, ToolGroup(calls: [], thoughts: held, subagents: [subagent])))
    held = []
    return (rows.count - 1, 0)
}

private func what(_ approval: ChatEvent) -> String { [approval.tool, approval.arg].compactMap { $0 }.joined(separator: " ") }

/// "Allowed pnpm test · Allow once · by you": the verb is from whether the chosen choice allows, the label is the provider's own.
private func decided(_ approval: ChatEvent, choice: String?, answers: [String: String]?, id: String, bundle: Bundle?, locale: Locale) -> FeedRow {
    if let questions = approval.questions, questions.isEmpty == false {
        guard let answers, let chosen = approval.choices?.first(where: { $0.id == choice })?.allow, chosen else {
            return .decided(id: id, text: Copy.chatDecidedSkipped(bundle: bundle, locale: locale), allow: false)
        }
        let parts = questions.compactMap { question in answers[question.question].map { "\(question.header): \($0)" } }
        return .decided(id: id, text: ([Copy.chatDecidedAnswered(bundle: bundle, locale: locale)] + parts).joined(separator: "\n"), allow: true)
    }
    guard let chosen = approval.choices?.first(where: { $0.id == choice }) else {
        return .decided(id: id, text: Copy.chatDecidedAnsweredWhat(what: what(approval), bundle: bundle, locale: locale), allow: false)
    }
    let text = Copy.chatDecidedChoice(verdict: chosen.allow ? .allowed : .declined, what: what(approval), choice: chosen.label, bundle: bundle, locale: locale)
    return .decided(id: id, text: text, allow: chosen.allow)
}

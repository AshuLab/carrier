import Foundation
import Testing
@testable import CarrierCore

// Where the feed of a conversation can be cut (docs/research/where-the-feed-can-be-cut.md): the feed of pieces cut at the messages of the person, joined, against the feed of
// all the events. The rule and what a cut carries live here as `mayCut` and `carry`, written apart from the app's `FeedPiece.cut` and `contextBefore`, which the last tests hold to them.

// MARK: the rule and what crosses a cut

/// The events a turn is made of: what the feed draws in order, and what a turn's end closes. A `notice`, a `step`, a `process` and a subagent's own events are not part of it.
private let turnFlow: Set<String> = ["user", "assistant", "reasoning", "tool_start", "tool_end", "approval", "approval_answered", "compact", "error", "turn_end"]

/// Whether the feed may be cut before `events[index]`, a message of the person: the turn before it has ended and no subagent is still running. An answer row that waits for a later event
/// (the wake owed, the answer offered with its button until a message of the person carries it) does not stop a cut: the joined rows are read again with what the later pieces say.
private func mayCut(_ events: [ChatEvent], before index: Int) -> Bool {
    let before = Array(events[..<index])
    let closed = before.last { turnFlow.contains($0.kind) && $0.parentCallId == nil }.map { $0.kind == "turn_end" } ?? true
    return closed && runningTasks(in: before).isEmpty
}

/// The one thing the feed carries across a cut: the context the last turn ended with, which a `/clear` says it freed. Read off the rows of the piece before, as the
/// rows say it exactly (a turn that says no context, a failed compaction and a turn that ended a `/compact` leave it as it was). Returns the rows of the piece with
/// the context it was given in the `/clear` that comes before any other turn of the piece, and the context the piece ends with.
private func carry(_ context: Double?, through rows: [FeedRow]) -> (rows: [FeedRow], context: Double?) {
    var context = context
    let rows = rows.map { row -> FeedRow in
        switch row {
        case .cleared(let id, _):
            let freed = context
            context = nil
            return .cleared(id: id, freed: freed)
        case .turnEnd(_, let summary):
            context = summary.contextTokens ?? context
        case .compacted(_, let cut) where cut.error == nil:
            context = cut.after
        default: break
        }
        return row
    }
    return (rows, context)
}

// MARK: what is compared

/// Everything the conversation makes of its events by a pure function: the rows, where a fork can be asked, the mentions, the processes that ended, what runs and the subagents.
private struct Derived: Equatable {
    var rows: [FeedRow]
    var forks: [String: Int]
    var mentions: [String: RowMention]
    var ended: [EndedProcess]
    var running: [String]
    var subagents: [Subagent]
}

private func derived(_ events: [ChatEvent], working: Bool, pending: Set<String>, streaming: String) -> Derived {
    Derived(
        rows: chatFeed(events, streaming: streaming, pending: pending, working: working),
        forks: forkPoints(in: events), mentions: rowMentions(events), ended: endedProcesses(in: events), running: runningTasks(in: events),
        subagents: subagentsList(in: events, working: working).subagents.sorted { $0.id < $1.id }
    )
}

/// The same from pieces cut before the events at `cuts`, made apart and joined. `carrying: false` leaves the context behind at each cut, `rereading: false` the answer rows as their own piece said them.
private func derived(_ events: [ChatEvent], cutAt cuts: [Int], working: Bool, pending: Set<String>, streaming: String, carrying: Bool = true, rereading: Bool = true) -> Derived {
    var context: Double?
    var answers = AnswerState()
    var readings: [String: HandBack.Reading?] = [:]
    var parts: [Derived] = []
    for (index, part) in zip([0] + cuts, cuts + [events.count]).map({ Array(events[$0..<$1]) }).enumerated() {
        var piece = derived(part, working: working, pending: pending, streaming: index == cuts.count ? streaming : "")
        let carried = carry(context, through: piece.rows)
        if carrying { piece.rows = carried.rows }
        context = carried.context
        let said = answerReadings(in: part, from: answers)
        answers = said.state
        readings.merge(said.readings) { $1 }
        parts.append(piece)
    }
    var all = Derived(rows: [], forks: [:], mentions: [:], ended: [], running: [], subagents: [])
    for piece in parts {
        all.rows += piece.rows
        all.forks.merge(piece.forks) { $1 }
        all.mentions.merge(piece.mentions) { $1 }
        all.running += piece.running
        all.subagents += piece.subagents
    }
    // the newest end of a process first, and each process once
    var seen: Set<String> = []
    all.ended = parts.reversed().flatMap(\.ended).filter { seen.insert($0.id).inserted }
    all.subagents.sort { $0.id < $1.id }
    if rereading { all.rows = applying(readings, to: all.rows) }
    return all
}

/// The messages of the person a cut can be made before (the first event can not be cut before), and every way of cutting at them into two and three pieces.
private func messages(_ events: [ChatEvent]) -> [Int] {
    events.indices.dropFirst().filter { events[$0].kind == "user" && events[$0].parentCallId == nil }
}

private func cutSets(_ points: [Int]) -> [[Int]] {
    points.map { [$0] } + points.indices.flatMap { a in points.indices.filter { $0 > a }.map { [points[a], points[$0]] } }
}

/// What the feed is asked in each test: whether the session works (a subagent with no end is stopped when it does not), which approvals still wait, and a message being written.
private let askings: [(working: Bool, allPending: Bool, streaming: String)] = [(true, false, ""), (false, false, ""), (true, true, "in progr"), (false, true, "")]

private func approvals(_ events: [ChatEvent], _ all: Bool) -> Set<String> { all ? Set(events.compactMap(\.approvalId)) : [] }

// MARK: the golden conversations

private func goldens() throws -> [(name: String, events: [ChatEvent])] {
    let folder = testPaths().fixtures
    return try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("chat-events-") && $0.hasSuffix(".json") }.sorted().map {
        ($0, try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: folder.appendingPathComponent($0))).events)
    }
}

@Test func theFeedOfThePiecesIsTheFeedOfTheWholeOnEveryGoldenAtEveryCutTheRuleAllows() throws {
    var checked = 0
    for (name, events) in try goldens() {
        for cuts in cutSets(messages(events).filter { mayCut(events, before: $0) }) {
            for asking in askings {
                let pending = approvals(events, asking.allPending)
                let whole = derived(events, working: asking.working, pending: pending, streaming: asking.streaming)
                let pieces = derived(events, cutAt: cuts, working: asking.working, pending: pending, streaming: asking.streaming)
                #expect(pieces == whole, "\(name) cut before events \(cuts) working \(asking.working)")
                checked += 1
            }
        }
    }
    // the goldens with several messages are cut in two and in three: the count says the loop did not run over nothing
    #expect(checked >= 100)
}

@Test func theRuleAllowsEveryCutOfTheGoldens() throws {
    // the goldens are tidy: each of their turns ends before the next message, so the rule forbids none; the forbidden cuts are made of events below
    for (name, events) in try goldens() {
        for index in messages(events) { #expect(mayCut(events, before: index), "\(name) before event \(index)") }
    }
}

@Test func aClearAfterTheTurnsOfAnotherPieceNeedsTheContextTheyEndedWith() throws {
    let events = try goldens().first { $0.name == "chat-events-everything.json" }!.events
    let clear = events.firstIndex { $0.kind == "user" && $0.text == "/clear" }!
    let whole = derived(events, working: false, pending: [], streaming: "")
    for cuts in cutSets(messages(events)) where cuts.last == clear {
        #expect(derived(events, cutAt: cuts, working: false, pending: [], streaming: "") == whole, "cut \(cuts)")
        // made apart with no context to start from, the clear says it freed nothing and the feed differs
        #expect(derived(events, cutAt: cuts, working: false, pending: [], streaming: "", carrying: false) != whole, "cut \(cuts)")
    }
}

// MARK: the cases the rule forbids, made of events

/// A conversation from the events' fields, ids and times in order: `{"kind":...}` without the `id` and `at`.
private func conversation(_ fields: [String]) throws -> [ChatEvent] {
    try fields.enumerated().map { index, field in
        try JSONDecoder().decode(ChatEvent.self, from: Data("{\"id\":\(index + 1),\"at\":\(1_000 * (index + 1)),\(field)}".utf8))
    }
}

private let turnEnd = "\"kind\":\"turn_end\",\"outcome\":\"ok\",\"usage\":{}"

/// A subagent the turn left running that a later turn's events end.
private func subagentEndedByALaterTurn() throws -> [ChatEvent] {
    try conversation([
        "\"kind\":\"user\",\"text\":\"audit it\"",
        "\"kind\":\"tool_start\",\"callId\":\"a1\",\"tool\":\"Agent\",\"arg\":\"{\\\"description\\\":\\\"read\\\"}\"",
        "\"kind\":\"task\",\"callId\":\"a1\",\"taskId\":\"t1\",\"state\":\"started\",\"text\":\"read\"",
        "\"kind\":\"assistant\",\"text\":\"it runs in the background\"",
        turnEnd,
        "\"kind\":\"user\",\"text\":\"anything yet?\"",
        "\"kind\":\"task\",\"callId\":\"a1\",\"taskId\":\"t1\",\"state\":\"completed\",\"summary\":\"all read\"",
        "\"kind\":\"assistant\",\"text\":\"it read everything\"",
        turnEnd,
        "\"kind\":\"user\",\"text\":\"thanks\"",
        "\"kind\":\"assistant\",\"text\":\"welcome\"",
        turnEnd,
    ])
}

/// A subagent that started and has no end, in a session that is not working.
private func subagentThatNeverEnded() throws -> [ChatEvent] {
    try subagentEndedByALaterTurn().enumerated().filter { $0.offset != 6 }.map(\.element)
}

/// A message in the middle of a turn: another session's, which the host delivers when it can.
private func messageInTheMiddleOfATurn() throws -> [ChatEvent] {
    try conversation([
        "\"kind\":\"user\",\"text\":\"run the suite\"",
        "\"kind\":\"tool_start\",\"callId\":\"c1\",\"tool\":\"Bash\",\"arg\":\"pnpm test\"",
        "\"kind\":\"user\",\"text\":\"how long will it take?\",\"from\":{\"sessionId\":\"s2\",\"title\":\"Other\"}",
        "\"kind\":\"tool_end\",\"callId\":\"c1\",\"tool\":\"Bash\",\"status\":\"ok\",\"output\":[\"12 passed\"]",
        "\"kind\":\"assistant\",\"text\":\"12 tests, about a minute\"",
        turnEnd,
        "\"kind\":\"user\",\"text\":\"thanks\"",
        "\"kind\":\"assistant\",\"text\":\"welcome\"",
        turnEnd,
    ])
}

/// What the answer row's button sends for the answer of "Two".
private let buttonMessage = HandBack(ChatEvent(id: 9, at: 9000, kind: "handback", outcome: "failed", session: "s2", title: "Two", run: false, answer: "Broke"))!.message(bundle: english.bundle, locale: english.locale)

/// Answers of sessions that ended: one whose wake comes after a message of the person, one left for the person to send until a message carries it.
private func answersThatAreNotSettled() -> [ChatEvent] {
    let model = "claude-sonnet-5-5"
    return [
        ChatEvent(id: 1, at: 1000, kind: "user", text: "go"), ChatEvent(id: 2, at: 2000, kind: "assistant", text: "started"), ChatEvent(id: 3, at: 3000, kind: "turn_end", outcome: "ok", model: model),
        ChatEvent(id: 4, at: 4000, kind: "handback", outcome: "ok", session: "s1", title: "One", run: false, answer: "Done"),
        ChatEvent(id: 5, at: 5000, kind: "user", text: "and?"), ChatEvent(id: 6, at: 6000, kind: "assistant", text: "it is coming"), ChatEvent(id: 7, at: 7000, kind: "turn_end", outcome: "ok", model: model),
        ChatEvent(id: 8, at: 8000, kind: "wake", text: "ended", code: "session.notice.createdFinished", session: "s1"),
        ChatEvent(id: 9, at: 9000, kind: "handback", outcome: "failed", session: "s2", title: "Two", run: false, answer: "Broke"),
        ChatEvent(id: 10, at: 10000, kind: "notice", text: "ended", code: "session.notice.createdFailed", session: "s2"),
        ChatEvent(id: 11, at: 11000, kind: "user", text: "next"), ChatEvent(id: 12, at: 12000, kind: "assistant", text: "ok"), ChatEvent(id: 13, at: 13000, kind: "turn_end", outcome: "ok", model: model),
        ChatEvent(id: 14, at: 14000, kind: "user", text: buttonMessage), ChatEvent(id: 15, at: 15000, kind: "assistant", text: "seen"), ChatEvent(id: 16, at: 16000, kind: "turn_end", outcome: "ok", model: model),
        ChatEvent(id: 17, at: 17000, kind: "user", text: "thanks"), ChatEvent(id: 18, at: 18000, kind: "assistant", text: "welcome"), ChatEvent(id: 19, at: 19000, kind: "turn_end", outcome: "ok", model: model),
    ]
}

private func differs(_ events: [ChatEvent], at cut: Int, working: Bool, rereading: Bool = true) -> Bool {
    derived(events, cutAt: [cut], working: working, pending: [], streaming: "", rereading: rereading) != derived(events, working: working, pending: [], streaming: "")
}

@Test func aCutWhileASubagentRunsDropsItsEndFromTheFeedOfTheNextPiece() throws {
    let events = try subagentEndedByALaterTurn()
    let cut = messages(events)[0]
    #expect(mayCut(events, before: cut) == false)
    #expect(differs(events, at: cut, working: true))
    // the cut after the subagent ended is equal in every asking
    let safe = messages(events)[1]
    #expect(mayCut(events, before: safe))
    for asking in askings {
        #expect(derived(events, cutAt: [safe], working: asking.working, pending: [], streaming: asking.streaming) == derived(events, working: asking.working, pending: [], streaming: asking.streaming))
    }
}

@Test func aCutAfterASubagentWithNoEndStopsItAtTheWrongTimeWhenTheSessionDoesNotWork() throws {
    let events = try subagentThatNeverEnded()
    let cut = messages(events)[0]
    #expect(mayCut(events, before: cut) == false)
    // not working, the whole stops it at its last event and the first piece at its own last
    #expect(differs(events, at: cut, working: false))
    // the rule leaves no cut after a subagent that never ended
    #expect(messages(events).allSatisfy { mayCut(events, before: $0) == false })
}

@Test func aCutInTheMiddleOfATurnLeavesTheEndOfItsCallToTheNextPiece() throws {
    let events = try messageInTheMiddleOfATurn()
    let middle = messages(events)[0]
    #expect(mayCut(events, before: middle) == false)
    #expect(differs(events, at: middle, working: true))
    let safe = messages(events)[1]
    #expect(mayCut(events, before: safe))
    #expect(differs(events, at: safe, working: true) == false)
}

@Test func aCutBeforeTheEventThatSettlesAnAnswerRowIsReadAgainWithWhatTheLaterPiecesSay() {
    let events = answersThatAreNotSettled()
    let cuts = messages(events)
    // "and?" comes before the wake, "next" while the answer is offered and the message that carries it is the one that settles it: the rule cuts at all of them
    #expect(cuts.allSatisfy { mayCut(events, before: $0) })
    for cut in cuts {
        #expect(derived(events, cutAt: [cut], working: true, pending: [], streaming: "") == derived(events, working: true, pending: [], streaming: ""), "event \(cut + 1)")
    }
    for set in cutSets(cuts) { #expect(derived(events, cutAt: set, working: true, pending: [], streaming: "") == derived(events, working: true, pending: [], streaming: ""), "cut \(set)") }
    // each piece says its own row as it knows it: the first as owed and the second as offered, which the pieces after it correct
    #expect(differs(events, at: cuts[0], working: true, rereading: false))
    #expect(differs(events, at: cuts[2], working: true, rereading: false))
    #expect(backs(chatFeed(events)).map(\.reading) == [.read, .sent])
}

@Test func anAnswerLeftUnreadDoesNotStopTheFeedFromSealingAndTheMessageThatCarriesItSettlesTheRowFarBelow() throws {
    var events: [ChatEvent] = [
        ChatEvent(id: 1, at: 1000, kind: "user", text: "go"), ChatEvent(id: 2, at: 2000, kind: "turn_end", outcome: "ok"),
        ChatEvent(id: 3, at: 3000, kind: "handback", outcome: "ok", session: "s1", title: "Docs", run: false, answer: "Done"),
        ChatEvent(id: 4, at: 4000, kind: "notice", text: "ended", code: "session.notice.createdFinished", session: "s1"),
    ]
    for turn in 0..<4 { events += [ChatEvent(id: 10 + turn * 3, at: 10_000 + turn, kind: "user", text: "more \(turn)"), ChatEvent(id: 11 + turn * 3, at: 10_001 + turn, kind: "assistant", text: "ok"), ChatEvent(id: 12 + turn * 3, at: 10_002 + turn, kind: "turn_end", outcome: "ok")] }
    let stale = incremental(events, working: false, pendingOfTheLastTurn: false).last!
    // sealed past the stale row, which is still offered
    #expect(stale.made.sealedCount > 3 && backs(stale.made.rows).map(\.reading) == [.unread])
    #expect(stale.made.rows == chatFeed(events, streaming: "in progr", working: false).map { row in if case .agent("streaming", _, true) = row { .agent(id: "streaming", text: "", inProgress: true) } else { row } })
    // the message of the button, many turns later, makes it sent
    let message = HandBack(events[2])!.message(bundle: english.bundle, locale: english.locale)
    events += [ChatEvent(id: 40, at: 40_000, kind: "user", text: message), ChatEvent(id: 41, at: 40_001, kind: "turn_end", outcome: "ok")]
    let sent = incremental(events, working: false, pendingOfTheLastTurn: false).last!
    #expect(sent.made.sealedCount > 3 && backs(sent.made.rows).map(\.reading) == [.sent])
}

@Test func theContextCrossesAPieceThatSaysNone() throws {
    let events = try conversation([
        "\"kind\":\"user\",\"text\":\"one\"", "\"kind\":\"assistant\",\"text\":\"a\"",
        "\"kind\":\"turn_end\",\"outcome\":\"ok\",\"usage\":{\"context_tokens\":5000,\"context_window\":200000}",
        "\"kind\":\"user\",\"text\":\"two\"", "\"kind\":\"assistant\",\"text\":\"b\"", turnEnd,
        "\"kind\":\"user\",\"text\":\"/clear\"", turnEnd,
    ])
    let cuts = messages(events)
    #expect(cuts.allSatisfy { mayCut(events, before: $0) })
    let whole = derived(events, working: false, pending: [], streaming: "")
    #expect(derived(events, cutAt: cuts, working: false, pending: [], streaming: "") == whole)
    #expect(derived(events, cutAt: cuts, working: false, pending: [], streaming: "", carrying: false) != whole)
    #expect(whole.rows.contains(.cleared(id: "e8", freed: 5000)))
}

private func backs(_ rows: [FeedRow]) -> [HandBack] { rows.compactMap { if case .handedBack(_, let back) = $0 { back } else { nil } } }

// MARK: the feed the conversation makes

/// The feed pass of the conversation (`makeFeed`) run as the model runs it, at every length of the events, with what it sealed carried from one to the next.
private func incremental(_ events: [ChatEvent], working: Bool, pendingOfTheLastTurn: Bool) -> [(prefix: [ChatEvent], made: FeedMade, pending: Set<String>)] {
    var sealed = FeedPiece()
    var count = 0
    return events.indices.map { index in
        let prefix = Array(events[...index])
        let last = prefix.lastIndex { $0.kind == "user" && $0.parentCallId == nil } ?? 0
        let pending = pendingOfTheLastTurn ? Set(prefix[last...].compactMap(\.approvalId)) : []
        let made = makeFeed(FeedJob(events: prefix, sealed: sealed, sealedCount: count, streaming: "in progr", pending: pending, working: working, outgoing: nil, firstMessage: nil, openCall: nil, held: FeedPiece()))
        (sealed, count) = (made.sealed, made.sealedCount)
        return (prefix, made, pending)
    }
}

@Test func theFeedTheConversationMakesIsTheFeedOfTheWholeAtEveryEventOfEveryGolden() throws {
    var checked = 0
    for (name, events) in try goldens() + [(name: "answers that are not settled", events: answersThatAreNotSettled())] {
        for working in [true, false] {
            for (prefix, made, pending) in incremental(events, working: working, pendingOfTheLastTurn: true) {
                let whole = derived(prefix, working: working, pending: pending, streaming: "in progr")
                let at = "\(name) at \(prefix.count) working \(working)"
                // the row of the message being written holds no text: it is `made.streamed`
                let expected = whole.rows.map { row -> FeedRow in if case .agent("streaming", _, true) = row { .agent(id: "streaming", text: "", inProgress: true) } else { row } }
                #expect(made.rows == expected && made.streamed == "in progr", "\(at)")
                #expect(made.piece.forkPoints == whole.forks && made.piece.mentions == whole.mentions && made.piece.ended == whole.ended, "\(at)")
                #expect(subagentsList(launched: made.piece.launched, scope: nil).subagents.sorted { $0.id < $1.id } == whole.subagents, "\(at)")
                #expect(made.piece.taskIds == Set(prefix.compactMap { $0.kind == "task" ? $0.taskId : nil }), "\(at)")
                checked += 1
            }
        }
    }
    #expect(checked >= 500)
}

@Test func theNewestCutIsTheNewestOneTheRuleAllows() throws {
    var all = try goldens().map(\.events)
    all += [try subagentEndedByALaterTurn(), try subagentThatNeverEnded(), try messageInTheMiddleOfATurn(), answersThatAreNotSettled()]
    for events in all {
        #expect(FeedPiece.cut(in: events, after: 0) == messages(events).last { mayCut(events, before: $0) })
    }
}

/// A turn steered mid-flight by the person (`from == nil`) while a tool call is still open, followed by a second tool group and another turn.
private func steeredMidTurnConversation() throws -> [ChatEvent] {
    try conversation([
        "\"kind\":\"user\",\"text\":\"refactor the parser\"",
        "\"kind\":\"tool_start\",\"callId\":\"c1\",\"tool\":\"Bash\",\"arg\":\"pnpm test\"",
        "\"kind\":\"user\",\"steered\":true,\"text\":\"stop and fix the lint first\"",
        "\"kind\":\"tool_end\",\"callId\":\"c1\",\"tool\":\"Bash\",\"status\":\"ok\",\"output\":[\"12 passed\"]",
        "\"kind\":\"tool_start\",\"callId\":\"c2\",\"tool\":\"Bash\",\"arg\":\"pnpm lint\"",
        "\"kind\":\"tool_end\",\"callId\":\"c2\",\"tool\":\"Bash\",\"status\":\"ok\",\"output\":[\"clean\"]",
        "\"kind\":\"assistant\",\"text\":\"Lint is clean.\"",
        "\"kind\":\"turn_end\",\"outcome\":\"ok\",\"model\":\"claude-sonnet-5-5\",\"usage\":{\"output_tokens\":42}",
        "\"kind\":\"user\",\"text\":\"thanks\"",
        "\"kind\":\"assistant\",\"text\":\"welcome\"",
        turnEnd,
    ])
}

@Test func aMidTurnSteeredUserEventRendersAtItsPositionUpdatesToolsAboveStartsNewToolsBelowAndNeverCutsBeforeTurnEnd() throws {
    let events = try steeredMidTurnConversation()

    // while c1 is still open and the steered user event has arrived
    let midRows = chatFeed(Array(events.prefix(3)), working: true)
    #expect(midRows.count == 3)
    guard case .user("e1", "refactor the parser") = midRows[0],
        case .tools("e2", let openBefore) = midRows[1],
        case .user("e3", "stop and fix the lint first") = midRows[2]
    else {
        Issue.record("unexpected rows while tool is open: \(midRows)")
        return
    }
    #expect(openBefore.calls.count == 1 && openBefore.calls[0].id == "c1" && openBefore.calls[0].status == .running)

    // when c1 finishes, the tool row ABOVE the steered user event is updated in place
    let afterFirstEnd = chatFeed(Array(events.prefix(4)), working: true)
    #expect(afterFirstEnd.count == 3)
    guard case .tools("e2", let finishedBefore) = afterFirstEnd[1],
        case .user("e3", "stop and fix the lint first") = afterFirstEnd[2]
    else {
        Issue.record("unexpected rows after first tool_end: \(afterFirstEnd)")
        return
    }
    #expect(finishedBefore.calls.count == 1 && finishedBefore.calls[0].id == "c1" && finishedBefore.calls[0].status == .ok && finishedBefore.calls[0].output == ["12 passed"])

    // subsequent tools open a NEW tool group BELOW the steered user event, and turn_end measures duration from the original turn start (1s -> 8s = 7s)
    let turnRows = chatFeed(Array(events.prefix(8)), working: false, bundle: english.bundle, locale: english.locale)
    #expect(turnRows.count == 6)
    guard case .user("e1", "refactor the parser") = turnRows[0],
        case .tools("e2", let firstGroup) = turnRows[1],
        case .user("e3", "stop and fix the lint first") = turnRows[2],
        case .tools("e5", let secondGroup) = turnRows[3],
        case .agent("e7", "Lint is clean.", false) = turnRows[4],
        case .turnEnd("e8", let summary) = turnRows[5]
    else {
        Issue.record("unexpected rows for steered turn: \(turnRows)")
        return
    }
    #expect(firstGroup.calls.map(\.id) == ["c1"] && firstGroup.calls[0].status == .ok)
    #expect(secondGroup.calls.map(\.id) == ["c2"] && secondGroup.calls[0].status == .ok)
    #expect(summary.duration == "7s")

    // FeedPiece.cut never cuts at the mid-turn user event before turn_end (newest or oldest)
    let firstTurn = Array(events.prefix(8))
    #expect(FeedPiece.cut(in: firstTurn, after: 0, oldest: false) == nil)
    #expect(FeedPiece.cut(in: firstTurn, after: 0, oldest: true) == nil)

    // once the next turn begins after turn_end, FeedPiece.cut cuts at index 8 ("thanks"), never at index 2 (steered user)
    #expect(FeedPiece.cut(in: events, after: 0, oldest: false) == 8)
    #expect(FeedPiece.cut(in: events, after: 0, oldest: true) == 8)

    // incremental makeFeed matches whole chatFeed at every single event of the steered conversation
    for working in [true, false] {
        for (prefix, made, pending) in incremental(events, working: working, pendingOfTheLastTurn: true) {
            let whole = derived(prefix, working: working, pending: pending, streaming: "in progr")
            let expected = whole.rows.map { row -> FeedRow in if case .agent("streaming", _, true) = row { .agent(id: "streaming", text: "", inProgress: true) } else { row } }
            #expect(made.rows == expected && made.streamed == "in progr", "steered at \(prefix.count) working \(working)")
            #expect(made.piece.turnStart == FeedPiece(prefix, contextBefore: nil).turnStart)
            #expect(made.piece.forkPoints == whole.forks && made.piece.mentions == whole.mentions && made.piece.ended == whole.ended)
        }
    }
}

@Test func aSteerLeavesTheRunOverItWorkingWhileItsCallGoesAndTheTurnCountsFromItsFirstMessage() throws {
    let events = try steeredMidTurnConversation()
    func working(_ count: Int) -> FeedWorking {
        let piece = FeedPiece(Array(events.prefix(count)), contextBefore: nil, working: true)
        return FeedWorking(feed: piece.rows, began: piece.turnStart, waiting: false, busy: true, preparing: false)
    }
    let steered = working(3)
    #expect(steered.run == "e2" && steered.thinking == false && steered.began == events[0].at)
    // the call ended and nothing after it shows yet: the agent is thinking about the steer, in the same turn
    let read = working(4)
    #expect(read.run == nil && read.thinking && read.began == events[0].at)
    #expect(working(5).run == "e5" && working(5).began == events[0].at)
    // the next turn counts from its own message
    #expect(working(9).began == events[8].at)
}

@Test func aTurnAfterOneWhoseEndWasNeverRecordedCountsFromItsOwnMessage() throws {
    let events = try conversation([
        "\"kind\":\"user\",\"text\":\"first\"",
        "\"kind\":\"tool_start\",\"callId\":\"c1\",\"tool\":\"Bash\",\"arg\":\"pnpm test\"",
        "\"kind\":\"user\",\"text\":\"are you there?\"",
        "\"kind\":\"assistant\",\"text\":\"yes\"",
        "\"kind\":\"turn_end\",\"outcome\":\"ok\",\"model\":\"claude-sonnet-5-5\",\"usage\":{\"output_tokens\":42}",
    ])
    let rows = chatFeed(events, working: false, bundle: english.bundle, locale: english.locale)
    guard case .turnEnd(_, let summary)? = rows.last else { Issue.record("no end: \(rows)"); return }
    #expect(summary.duration == "2s")
    // the clock of the turn while it ran counted from the same message
    #expect(FeedPiece(Array(events.prefix(4)), contextBefore: nil).turnStart == events[2].at)
    #expect(FeedPiece(events, contextBefore: nil).turnStart == nil)
}

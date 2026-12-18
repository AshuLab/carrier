import Foundation

/// The answer rows that still wait for an event to say whether this chat has read them, which a feed made in pieces carries across a cut (docs/research/where-the-feed-can-be-cut.md): the ones owed a wake or a notice
/// (`answering`, by session), the ones held by a wait of this chat (`holding`, by the id of their row) and the ones offered with the button (`unread`, until a message of the person carries the answer).
struct HeldAnswer {
    var id: String
    var back: HandBack
    var calls: Set<String>
}

struct AnswerState {
    var answering: [String: (id: String, back: HandBack)] = [:]
    var holding: [String: HeldAnswer] = [:]
    var unread: [String: (id: String, back: HandBack)] = [:]
}

/// What the events say of each answer row, by the id of its row: `HandBack.Reading` as the events after the row settle it, nil for an end with nothing to read. `from` is what the pieces before left open; only the rows
/// the events touch are in the result, so the feed of a stretch is made once and the rows it holds are read again with the later stretches' words (`applying`).
func answerReadings(in events: [ChatEvent], from state: AnswerState = AnswerState()) -> (readings: [String: HandBack.Reading?], state: AnswerState) {
    var state = state
    var readings: [String: HandBack.Reading?] = [:]
    // the waits of this chat that have not answered: what the notice of an end says it waited for
    var waits: Set<String> = []
    // a wait of this chat answered: the answers it held are read
    func answered(by call: String) {
        for (id, held) in state.holding {
            var held = held
            held.calls.subtract([call])
            state.holding[id] = held.calls.isEmpty ? nil : held
            if held.calls.isEmpty { readings[id] = .read }
        }
    }
    for event in events where event.parentCallId == nil {
        if event.kind == "tool_end", let call = event.callId, waits.remove(call) != nil { answered(by: call) }
        switch event.kind {
        case "tool_start" where event.tool.map(delegationWaits.contains) == true:
            if let call = event.callId { waits.insert(call) }
        case "turn_end":
            // a wait that was still open when the turn ended was cut off, and it never gave the answer: the host owes it as a wake, which reads it
            waits = []
            for (id, held) in state.holding {
                state.answering[held.back.session] = (held.id, held.back)
                readings[id] = .pending
            }
            state.holding = [:]
        case "user":
            for (session, open) in state.unread where open.back.carries(event) {
                readings[open.id] = .sent
                state.unread[session] = nil
            }
        case "handback":
            if let back = HandBack(event), back.reading != nil {
                state.answering[back.session] = ("e\(event.id)", back)
                readings["e\(event.id)"] = .pending
            }
        case "wake":
            if let session = event.session, let open = state.answering.removeValue(forKey: session) { readings[open.id] = .read }
        case "notice" where HandBack.endNotices.contains(event.code ?? ""):
            guard let session = event.session, let open = state.answering.removeValue(forKey: session) else { continue }
            if event.waited == true {
                if waits.isEmpty { readings[open.id] = .read } else { state.holding[open.id] = HeldAnswer(id: open.id, back: open.back, calls: waits); readings[open.id] = .waiting }
            } else if open.back.answer.isEmpty {
                readings[open.id] = .some(nil)
            } else {
                state.unread[session] = open
                readings[open.id] = .unread
            }
        default: break
        }
    }
    return (readings, state)
}

/// The rows with each answer row's reading as `readings` says it.
func applying(_ readings: [String: HandBack.Reading?], to rows: [FeedRow]) -> [FeedRow] {
    guard readings.isEmpty == false else { return rows }
    return rows.map { row in
        guard case .handedBack(let id, var back) = row, let now = readings[id] else { return row }
        back.reading = now
        return .handedBack(id: id, back)
    }
}

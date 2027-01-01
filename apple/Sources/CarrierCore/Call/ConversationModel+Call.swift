import Foundation

/// What a voice call needs of the conversation it is held with.
extension ConversationModel {
    public var lastEventId: Int { events.last?.id ?? 0 }
    /// The message being written, empty between messages.
    public var writing: String { streaming }

    /// The main agent's finished messages after an event.
    public func answers(after id: Int) -> [(id: Int, text: String)] {
        events.reversed().prefix { $0.id > id }.reversed().filter { $0.kind == "assistant" && $0.parentCallId == nil }.map { ($0.id, $0.text ?? "") }
    }

    /// Why a turn failed after an event (the quota ran out, the provider did not answer); nil when none did, and empty when the provider gave no reason.
    public func failure(after id: Int) -> String? { callFailure(events, after: id) }

    /// Whether its agent waits for the person to allow something.
    public var waitsForPermission: Bool { pendingApprovals(rows).isEmpty == false }

    /// Sends what the person said: into the open turn when there is one, as a message when not. `naming` are the sessions the call lets the agent reach, `unheard` the sentence they talked over.
    @discardableResult
    public func say(_ text: String, naming: [MessageReference], unheard: String? = nil) async -> Bool {
        if let unheard {
            self.unheard = (unheard, text.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if queued == nil, waking == false {
            self.unheard = nil // of words the host refused
        }
        return busy ? await steer(text, fromQueue: false, naming: naming) : await deliver(text, refill: false, typed: false, naming: naming)
    }

    /// The sentence the person talked over, for the message that holds what they said then.
    func unheard(with text: String) -> String? { unheard.flatMap { text.contains($0.said) ? $0.sentence : nil } }
}

/// A failed turn is an error with its reason and then an end that says so: the end counts only when no error came before it, so one failure is told once though the two are read apart.
func callFailure(_ events: [ChatEvent], after id: Int) -> String? {
    let main = events.filter { $0.parentCallId == nil }
    if let error = main.first(where: { $0.id > id && $0.kind == "error" }) { return error.text ?? "" }
    guard let end = main.last(where: { $0.kind == "turn_end" }), end.id > id, end.outcome == "error" else { return nil }
    let turn = main.prefix { $0.id < end.id }.reversed().prefix { $0.kind != "turn_end" }
    return turn.contains { $0.kind == "error" } ? nil : ""
}

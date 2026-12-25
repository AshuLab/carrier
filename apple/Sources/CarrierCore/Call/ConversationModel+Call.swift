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

    /// Sends what the person said: into the open turn when there is one, as a message when not. `naming` are the sessions the call lets the agent reach.
    @discardableResult
    public func say(_ text: String, naming: [MessageReference]) async -> Bool {
        busy ? await steer(text, fromQueue: false, naming: naming) : await deliver(text, refill: false, typed: false, naming: naming)
    }
}

import Foundation

extension ToolCall {
    /// What the call brought, as one text: a call on a session says it in words (what was read, the message, the sessions), any other is the provider's own output. Nil when it brought nothing.
    public var wholeText: String? {
        if session != nil { return sessionDetail }
        return output.isEmpty ? nil : output.joined(separator: "\n")
    }
}

extension ToolGroup {
    /// The call with that id: one of the run's own, or one a subagent of the run made.
    public func call(id: String) -> ToolCall? {
        calls.first { $0.id == id } ?? subagents.lazy.compactMap { $0.inside.calls.first { $0.id == id } }.first
    }
}

extension ConversationModel {
    /// The step as the model has it now, from the run in the row `row`: a step that was running comes with its output once it ends. Nil when the row is no longer in the feed.
    public func call(inRow row: String, id: String) -> ToolCall? {
        for case .tools(let rowId, let group) in rows.reversed() where rowId == row { return group.call(id: id) }
        return nil
    }
}

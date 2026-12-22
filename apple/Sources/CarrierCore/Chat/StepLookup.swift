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

extension ToolCall {
    /// The line of a failed call's output that says why: the first one naming an error, else the last with words; nil with no output. A path in front of it keeps only its file's name, so the message fits a phone.
    public var failureLine: String? { Self.failureLine(of: output) }

    static func failureLine(of output: [String]) -> String? {
        let words = output.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }
        return (words.first { $0.localizedCaseInsensitiveContains("error:") } ?? words.last)?.replacing(#/^/[^\s:]*//#, with: "")
    }
}

extension ConversationModel {
    /// The step as the model has it now, from the run in the row `row`: a step that was running comes with its output once it ends. Nil when the row is no longer in the feed.
    public func call(inRow row: String, id: String) -> ToolCall? {
        for case .tools(let rowId, let group) in rows.reversed() where rowId == row { return group.call(id: id) }
        return nil
    }
}

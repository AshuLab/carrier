import Foundation

/// A call of Carrier's own tools that reaches another session or agent. The conversation draws it as a line of its own that names it, and
/// not as a step of the agent's work (docs/specs/sessions-an-agent-can-reach.md).
public struct SessionReach: Equatable {
    public enum Action: Equatable { case read, created, sent, stopped, listed, delegated }

    public let action: Action
    /// The session reached, from the call or from its answer.
    public internal(set) var sessionId: String?
    /// The agent a session was created on or a task delegated to, with what the call chose for it.
    public let agent: String?
    public let model: String?
    public let effort: String?
    /// The task, the message or what was read (the person's with a `>` before it); the host's reason when the call failed.
    public internal(set) var detail: String?
    /// How many messages a read brought, when its answer came whole.
    public internal(set) var messages: Int?
    /// The child a delegation started, which says whether it is still working.
    public internal(set) var childId: String?
    /// When the call started, and when the poll that first found the child ended.
    public let startedAt: Int
    public internal(set) var endedAt: Int?
    /// Why a delegation was refused; its task stays in `detail`.
    public internal(set) var problem: String?
    /// How the last poll found the child, what it answered and what it waits for the person to approve.
    internal(set) var report: ChildReport.State?
    public internal(set) var answer: String?
    public internal(set) var asks: [String] = []
    public internal(set) var status: CallStatus = .running

    static let prefix = "mcp__carrier-sessions__"

    /// Nil for any other call, and for a `session_read`, which is a step of the run's group (`ToolCall.sessionRead`).
    init?(start event: ChatEvent) {
        guard let tool = event.tool, tool.hasPrefix(Self.prefix) else { return nil }
        let arg = event.arg ?? ""
        // the host cuts a long argument, so the JSON may not close: each field is read by itself
        let sessionId = jsonField("sessionId", in: arg)
        switch tool.dropFirst(Self.prefix.count) {
        case "session_create": action = .created
        case "session_send": action = .sent
        case "session_stop": action = .stopped
        case "sessions": action = .listed
        case "delegate_start": action = .delegated
        default: return nil
        }
        startedAt = event.at
        self.sessionId = sessionId
        agent = jsonField("agent", in: arg)
        model = jsonField("model", in: arg)
        effort = jsonField("effort", in: arg)
        detail = jsonField("task", in: arg) ?? jsonField("message", in: arg)
    }

    mutating func finish(_ end: ChatEvent) {
        let output = (end.output ?? []).joined(separator: "\n")
        status = end.status == "err" ? .failed : .ok
        if status == .failed {
            if action == .delegated { problem = output } else { detail = output.isEmpty ? detail : output }
            return
        }
        if action == .created { sessionId = jsonField("sessionId", in: output) }
        if action == .delegated { childId = jsonField("childId", in: output) }
    }

    /// A lone `session_read`, which the conversation keeps as a line of its own: any other is a step of the run's group.
    init?(lone call: ToolCall) {
        guard let sessionId = call.sessionRead else { return nil }
        action = .read
        self.sessionId = sessionId
        agent = nil
        model = nil
        effort = nil
        startedAt = call.startedAt
        endedAt = call.endedAt
        status = call.status
        messages = call.sessionReadMessages
        detail = call.sessionReadDetail
    }

    mutating func stop() { status = .stopped }

    /// What a poll said of the child.
    mutating func apply(_ child: ChildReport, at: Int) {
        report = child.state
        asks = child.asks
        answer = child.message ?? answer
        if child.state != .working, child.state != .needsApproval { endedAt = endedAt ?? at }
    }
}

/// The value of a string field of a JSON text that may be cut anywhere; nil when the field is not there.
func jsonField(_ name: String, in json: String) -> String? {
    guard let key = json.range(of: "\"\(name)\"\\s*:\\s*\"", options: .regularExpression) else { return nil }
    var raw = ""
    var escaped = false
    for character in json[key.upperBound...] {
        if escaped == false, character == "\"" { break }
        escaped = escaped == false && character == "\\"
        raw.append(character)
    }
    // a cut can leave half an escape at the end
    if escaped { raw.removeLast() }
    return (try? JSONDecoder().decode(String.self, from: Data("\"\(raw)\"".utf8))) ?? raw
}

/// The tool that reads a session.
let sessionReadTool = SessionReach.prefix + "session_read"

extension ToolCall {
    /// The session a `session_read` names; nil for any other call and for a read of the session itself.
    public var sessionRead: String? { tool == sessionReadTool ? jsonField("sessionId", in: arg) : nil }

    /// What a read of a session brought: the messages said in it, the person's with a `>` before them. Nil unless it ended well with an answer that says them.
    private var sessionReading: (messages: Int, text: String?)? {
        guard sessionRead != nil, status == .ok, let data = output.joined(separator: "\n").data(using: .utf8),
            let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let events = reply["events"] as? [[String: Any]]
        else { return nil }
        let said = events.filter { ["user", "assistant"].contains($0["kind"] as? String) }
        let lines = said.compactMap { event in (event["text"] as? String).map { event["kind"] as? String == "user" ? "> \($0)" : $0 } }
        return (said.count, lines.isEmpty ? nil : lines.joined(separator: "\n\n"))
    }

    /// How many messages a read brought, when its answer came whole.
    public var sessionReadMessages: Int? { sessionReading?.messages }

    /// What a read says it read, or the host's reason when it failed; nil while it goes on.
    public var sessionReadDetail: String? {
        if status == .failed { return output.isEmpty ? nil : output.joined(separator: "\n") }
        return sessionReading?.text
    }
}

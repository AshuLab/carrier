import Foundation

/// A call of Carrier's own tools that hands a task to another session or agent: the conversation draws it as a card of its own, not as a step of the
/// agent's work (docs/specs/sessions-an-agent-can-reach.md). The calls that only look at or act on a session are steps (`SessionCall`).
public struct SessionReach: Equatable {
    public enum Action: Equatable { case created, delegated }

    public let action: Action
    /// The session reached, from the call or from its answer.
    public internal(set) var sessionId: String?
    /// The account a session was created on or a task delegated to, with what the call chose for it.
    public let agent: String?
    public let model: String?
    public let effort: String?
    /// The project a created session was asked to work in, as the call passed it; nil when the call named none (or not as text).
    public let project: String?
    /// The other host it was created on, as its answer says; before the answer, the `host` the call named, which may be this one.
    public internal(set) var hostName: String?
    public internal(set) var serverId: String?
    /// The task, or the host's reason when the call failed.
    public internal(set) var detail: String?
    /// The child a delegation started, which says whether it is still working.
    public internal(set) var childId: String?
    /// Why a hand-over was refused; its task stays in `detail`.
    public internal(set) var problem: String?
    public internal(set) var status: CallStatus = .running

    static let prefix = "mcp__carrier-sessions__"

    /// Nil for any other call, and for the calls that are steps of the run's group (`SessionCall`).
    init?(start event: ChatEvent) {
        guard let tool = event.tool, tool.hasPrefix(Self.prefix) else { return nil }
        let arg = event.arg ?? ""
        // the host cuts a long argument, so the JSON may not close: each field is read by itself
        switch tool.dropFirst(Self.prefix.count) {
        case "session_create": action = .created
        case "provider_run_start": action = .delegated
        default: return nil
        }
        agent = jsonField("account", in: arg)
        model = jsonField("model", in: arg)
        effort = jsonField("effort", in: arg)
        project = jsonField("project", in: arg).flatMap { $0.isEmpty ? nil : $0 }
        detail = jsonField("task", in: arg)
        hostName = action == .created ? jsonField("host", in: arg) : nil
    }

    mutating func finish(_ end: ChatEvent) {
        let output = (end.output ?? []).joined(separator: "\n")
        status = end.status == "err" ? .failed : .ok
        if status == .failed {
            problem = output
            return
        }
        if action == .created { (sessionId, hostName, serverId) = (jsonField("sessionId", in: output), jsonField("host", in: output), jsonField("serverId", in: output)) }
        if action == .delegated { childId = jsonField("runId", in: output) }
    }

    mutating func stop() { status = .stopped }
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

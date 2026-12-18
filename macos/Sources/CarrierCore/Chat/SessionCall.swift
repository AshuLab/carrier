import Foundation

/// A call of Carrier's own tools that looks at or acts on another session of the person's: a step of the run's group like any call, with its detail under the chevron
/// (docs/specs/sessions-an-agent-can-reach.md). What hands a task over is a card instead (`SessionReach`).
public struct SessionCall: Equatable {
    public enum Action: Equatable { case read, send, stop, list }

    public let action: Action
    /// The session it names; nil for a list.
    public let id: String?
    /// What a send says, as far as the host kept the argument.
    public let message: String?

    /// Nil for any other call, and for a read, a send or a stop that names no session (a read of the session itself is an ordinary call).
    init?(tool: String?, arg: String) {
        guard let tool, tool.hasPrefix(SessionReach.prefix) else { return nil }
        // the host cuts a long argument, so the JSON may not close: each field is read by itself
        let id = jsonField("sessionId", in: arg)
        switch tool.dropFirst(SessionReach.prefix.count) {
        case "session_list": (action, self.id, message) = (.list, nil, nil)
        case "session_read" where id != nil: (action, self.id, message) = (.read, id, nil)
        case "session_send" where id != nil: (action, self.id, message) = (.send, id, jsonField("message", in: arg))
        case "session_stop" where id != nil: (action, self.id, message) = (.stop, id, nil)
        default: return nil
        }
    }
}

/// What a read of a session brought: the messages said in it, the person's with a `>` before them.
struct SessionReading: Equatable {
    let messages: Int
    let text: String?

    /// Nil unless the output is the answer of a read, with its events.
    init?(output: [String]) {
        guard let data = output.joined(separator: "\n").data(using: .utf8), let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let events = reply["events"] as? [[String: Any]] else { return nil }
        let said = events.filter { ["user", "assistant"].contains($0["kind"] as? String) }
        let lines = said.compactMap { event in (event["text"] as? String).map { event["kind"] as? String == "user" ? "> \($0)" : $0 } }
        messages = said.count
        text = lines.isEmpty ? nil : lines.joined(separator: "\n\n")
    }
}

/// What a list of sessions brought: each session's title and the state the host said.
struct SessionListing: Equatable {
    let sessions: [(title: String?, state: String)]

    /// Nil unless the output is the answer of a list.
    init?(output: [String]) {
        guard let data = output.joined(separator: "\n").data(using: .utf8), let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let listed = reply["sessions"] as? [[String: Any]] else { return nil }
        sessions = listed.map { ($0["title"] as? String, $0["state"] as? String ?? "") }
    }

    static func == (a: Self, b: Self) -> Bool { a.sessions.map(\.title) == b.sessions.map(\.title) && a.sessions.map(\.state) == b.sessions.map(\.state) }

    /// One line for each session: "Fix the sidebar · Working"; the ones that wait for nothing say no state.
    func text(bundle: Bundle?, locale: Locale) -> String {
        if sessions.isEmpty { return Copy.chatReachNoSessions(bundle: bundle, locale: locale) }
        return sessions.map { session in
            let state: String? = switch session.state {
            case "working": Copy.chatReachWorking(bundle: bundle, locale: locale)
            case "waiting_approval": Copy.chatReachWaiting(bundle: bundle, locale: locale)
            case "preparing": Copy.chatReachPreparing(bundle: bundle, locale: locale)
            default: nil
            }
            return [session.title ?? Copy.chatReferenceUntitled(bundle: bundle, locale: locale), state].compactMap { $0 }.joined(separator: " \u{00B7} ")
        }.joined(separator: "\n")
    }
}

extension ToolCall {
    /// What the row says of the result: how many messages a read brought or sessions a list did, that the call failed or was stopped; nothing while it runs or when the answer did not say.
    public func sessionResult(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch status {
        case .running: ""
        case .failed, .stopped: result(bundle: bundle, locale: locale)
        case .ok:
            if let reading { Copy.chatReachMessages(count: reading.messages, bundle: bundle, locale: locale) }
            else if let listing { Copy.chatReachSessions(count: listing.sessions.count, bundle: bundle, locale: locale) }
            else { "" }
        }
    }

    /// What the row opens to: the host's reason when it failed, the message a send carries, what a read said or the sessions a list brought; nil while it goes on and when there is none.
    public func sessionDetail(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if status == .failed { return output.isEmpty ? nil : output.joined(separator: "\n") }
        return session?.message ?? reading?.text ?? listing?.text(bundle: bundle, locale: locale)
    }
}

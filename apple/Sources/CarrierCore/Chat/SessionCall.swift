import Foundation

/// A call of Carrier's own tools that looks at or acts on another session of the person's: a step of the run's group like any call, with its detail under the chevron
/// (docs/specs/sessions-an-agent-can-reach.md). What hands a task over is a card instead (`SessionReach`).
public struct SessionCall: Equatable {
    public enum Action: Equatable {
        case read, send, stop, list
        /// What the agent asks about other hosts: which there are, and the accounts or projects of one.
        case hosts, accounts, projects

        /// What the row says it did, in the infinitive like the live line's chip: "Read", "Send to", "Stop", "List sessions".
        func verb(bundle: Bundle?, locale: Locale) -> String {
            switch self {
            case .read: Copy.chatReachRead(bundle: bundle, locale: locale)
            case .send: Copy.chatReachSent(bundle: bundle, locale: locale)
            case .stop: Copy.chatReachStopped(bundle: bundle, locale: locale)
            case .list: Copy.chatReachListed(bundle: bundle, locale: locale)
            case .hosts: Copy.chatReachHosts(bundle: bundle, locale: locale)
            case .accounts: Copy.chatReachAccounts(bundle: bundle, locale: locale)
            case .projects: Copy.chatReachProjects(bundle: bundle, locale: locale)
            }
        }
    }

    public let action: Action
    /// The session it names; nil for a list.
    public let id: String?
    /// What a send says, as far as the host kept the argument.
    public let message: String?
    /// The host whose accounts or projects are listed; this host's own are ordinary calls.
    public private(set) var host: String? = nil

    /// Nil for any other call, and for a read, a send or a stop that names no session (a read of the session itself is an ordinary call).
    init?(tool: String?, arg: String) {
        guard let tool, tool.hasPrefix(SessionReach.prefix) else { return nil }
        // the host cuts a long argument, so the JSON may not close: each field is read by itself
        let id = jsonField("sessionId", in: arg)
        let other = jsonField("host", in: arg)
        switch tool.dropFirst(SessionReach.prefix.count) {
        case "session_list": (action, self.id, message) = (.list, nil, nil)
        case "session_read" where id != nil: (action, self.id, message) = (.read, id, nil)
        case "session_send" where id != nil: (action, self.id, message) = (.send, id, jsonField("message", in: arg))
        case "session_stop" where id != nil: (action, self.id, message) = (.stop, id, nil)
        case "host_list": (action, self.id, message) = (.hosts, nil, nil)
        case "account_list" where other != nil: (action, self.id, message, host) = (.accounts, nil, nil, other)
        case "project_list" where other != nil: (action, self.id, message, host) = (.projects, nil, nil, other)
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

/// What a list brought (of sessions, hosts, accounts or projects): how many, and one line for each with its name and what stands in its way.
struct SessionListing: Equatable {
    let count: Int
    let text: String

    /// Nil unless the output is the answer of that list.
    init?(_ action: SessionCall.Action, output: [String], bundle: Bundle?, locale: Locale) {
        let key: String
        switch action {
        case .list: key = "sessions"
        case .hosts: key = "hosts"
        case .accounts: key = "accounts"
        case .projects: key = "projects"
        case .read, .send, .stop: return nil
        }
        guard let data = output.joined(separator: "\n").data(using: .utf8), let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let listed = reply[key] as? [[String: Any]] else { return nil }
        count = listed.count
        let empty = action == .list ? Copy.chatReachNoSessions(bundle: bundle, locale: locale) : Copy.chatReachNone(bundle: bundle, locale: locale)
        // "Fix the sidebar · Working"; the ones that wait for nothing say no state
        text = listed.isEmpty ? empty : listed.map { entry in
            let state: String? = switch entry["state"] as? String {
            case "working": Copy.chatReachWorking(bundle: bundle, locale: locale)
            case "waiting_approval": Copy.chatReachWaiting(bundle: bundle, locale: locale)
            case "preparing": Copy.chatReachPreparing(bundle: bundle, locale: locale)
            default:
                if entry["answers"] as? Bool == false { Copy.serversReachUnreachable(bundle: bundle, locale: locale) }
                else if entry["versionFits"] as? Bool == false { Copy.chatReachOtherVersion(bundle: bundle, locale: locale) }
                else if entry["problem"] != nil { Copy.chatReachNotUsable(bundle: bundle, locale: locale) }
                else if entry["found"] as? Bool == false { Copy.chatReachNoProgram(bundle: bundle, locale: locale) }
                else { nil }
            }
            let name = entry[action == .list ? "title" : "name"] as? String ?? Copy.chatReferenceUntitled(bundle: bundle, locale: locale)
            return [name, state].compactMap { $0 }.joined(separator: " \u{00B7} ")
        }.joined(separator: "\n")
    }
}

extension ToolCall {
    /// What the row says of an answer that went well: how many messages a read brought or sessions a list did; "done" for a send, a stop or an answer that did not say.
    func sessionResultLine(bundle: Bundle?, locale: Locale) -> String {
        if let reading { return Copy.chatReachMessages(count: reading.messages, bundle: bundle, locale: locale) }
        if let listing {
            return switch session?.action {
            case .hosts: Copy.chatReachHostCount(count: listing.count, bundle: bundle, locale: locale)
            case .accounts: Copy.chatReachAccountCount(count: listing.count, bundle: bundle, locale: locale)
            case .projects: Copy.chatReachProjectCount(count: listing.count, bundle: bundle, locale: locale)
            default: Copy.chatReachSessions(count: listing.count, bundle: bundle, locale: locale)
            }
        }
        return Copy.chatResultDone(bundle: bundle, locale: locale)
    }

    /// What the row opens to: the host's reason when it failed with the message a send tried to carry under it, the message a send carries, what a read said or the sessions a list brought; nil when there is none.
    public var sessionDetail: String? {
        if status == .failed {
            let said = [output.isEmpty ? nil : output.joined(separator: "\n"), session?.message].compactMap { $0 }
            return said.isEmpty ? nil : said.joined(separator: "\n\n")
        }
        return session?.message ?? reading?.text ?? listing?.text
    }
}

import Foundation

// What a session's agent started and waits for, or leaves running, after its turn ended, and the words that name it.

/// Something the agent started and waits for after its turn ended: a command, a monitor, a subagent.
public struct BackgroundTask: Equatable, Decodable, Sendable {
    public var id: String
    public var kind: String
    public var description: String
    /// When the host first saw it; nil from a host that does not say.
    public var startedAt: Date?
    /// Whether the model goes on working while it runs (a subagent, a workflow), as the host says; false is a background process (a command, a monitor).
    /// A host that does not say reads as agent work, as the app did before the field.
    public var agentWork: Bool
    /// The `taskId` of the subagent that launched it; nil when the main agent did, and from a host that does not say.
    public var parentTaskId: String?

    public init(id: String, kind: String, description: String, startedAt: Date? = nil, agentWork: Bool = true, parentTaskId: String? = nil) {
        (self.id, self.kind, self.description, self.startedAt, self.agentWork, self.parentTaskId) = (id, kind, description, startedAt, agentWork, parentTaskId)
    }

    private enum CodingKeys: String, CodingKey { case id, kind, description, startedAt, agentWork, parentTaskId }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        kind = try values.decode(String.self, forKey: .kind)
        description = try values.decode(String.self, forKey: .description)
        startedAt = try values.decodeIfPresent(Double.self, forKey: .startedAt).map { Date(timeIntervalSince1970: $0 / 1000) }
        agentWork = try values.decodeIfPresent(Bool.self, forKey: .agentWork) ?? true
        parentTaskId = try values.decodeIfPresent(String.self, forKey: .parentTaskId)
    }

    /// What names it: what the agent said it was, else its kind.
    public var name: String { description.isEmpty ? kind : description }
}

/// The tasks the card's line names, one at a time: they take their turn each `tick` (the line rolls from one to the next), and none is no line.
public func backgroundWords(_ tasks: [BackgroundTask], tick: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard tasks.isEmpty == false else { return nil }
    return Copy.sessionWaitingOn(name: tasks[abs(tick) % tasks.count].name, bundle: bundle, locale: locale)
}

/// How many they are, after the words, when there is more than one: "· 3 tasks".
public func backgroundCount(_ tasks: [BackgroundTask], bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    tasks.count > 1 ? Copy.sessionBackgroundCount(count: tasks.count, bundle: bundle, locale: locale) : nil
}

/// What a session whose turn ended waits for, in a line: "Waiting on pnpm build", "Waiting on pnpm build and 2 more"; nil when it waits for nothing.
public func waitingOnText(_ tasks: [BackgroundTask], bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard let first = tasks.first else { return nil }
    let name = first.name
    return tasks.count == 1
        ? Copy.sessionWaitingOn(name: name, bundle: bundle, locale: locale)
        : Copy.sessionWaitingOnMore(name: name, count: tasks.count - 1, bundle: bundle, locale: locale)
}

/// Up to `shown` names, then how many more ("pnpm dev, tsc +2 more"), as the hover card and the archive question say them.
func namesWithMore(_ tasks: [BackgroundTask], shown: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let names = tasks.prefix(shown).map(\.name).joined(separator: ", ")
    let more = tasks.count - shown
    return more > 0 ? "\(names) \(Copy.chatPeekMoreTasks(count: more, bundle: bundle, locale: locale))" : names
}

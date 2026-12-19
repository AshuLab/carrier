import Foundation

// Which host a new session starts on (docs/adr/server/0080): the app has no host in use, so the draft names its own. The rule is one pure function; the draft (`NewSessionModel`) applies it
// when it opens and the person may change the host of that draft alone.

/// A host as the draft's rule sees it: its id (`ServerChoice.id`) and whether it answers now (its connection says it is connected).
public struct DraftHostOption: Equatable, Sendable {
    public let id: String
    public let answers: Bool

    public init(id: String, answers: Bool) { (self.id, self.answers) = (id, answers) }
}

/// The host a new session starts on, or nil when no host answers.
/// The host of what the person has selected comes first (a session, or the project a `+` or a page names); with nothing selected, the last host a session was started on. A host that does not answer
/// gives way to This Mac when it answers, else to the first host that does, in the order of `hosts` (This Mac first, then the order they were added).
public func newSessionHost(selected: String?, lastUsed: String?, hosts: [DraftHostOption]) -> String? {
    let answering = Set(hosts.filter(\.answers).map(\.id))
    if let wanted = selected ?? lastUsed.flatMap({ $0.isEmpty ? nil : $0 }), answering.contains(wanted) { return wanted }
    if answering.contains(ServerChoice.thisMacID) { return ServerChoice.thisMacID }
    return hosts.first(where: \.answers)?.id
}

/// The host of what is selected in the window, for `newSessionHost`: a session's own; any other place says none.
public func selectedHost(_ selection: Selection?) -> String? {
    if case .session(let key)? = selection { return key.host }
    return nil
}

/// What a draft needs of the host it starts on: the client its requests go through, the projects it matches a folder against and how to make sure it runs (This Mac's service is
/// started, with an alert in words when `carrier` or `node` is missing; a remote host is only asked whether it answers).
public struct DraftHost {
    public let id: String
    /// The host as the person knows it, for the sentences that name it.
    public let name: String
    public let client: SessionsHost
    public let projects: ProjectsModel?
    public let ensure: @MainActor () async -> Bool

    public init(id: String, name: String = "", client: SessionsHost, projects: ProjectsModel? = nil, ensure: @escaping @MainActor () async -> Bool = { true }) {
        (self.id, self.name, self.client, self.projects, self.ensure) = (id, name.isEmpty ? id : name, client, projects, ensure)
    }
}

/// What a draft is given to choose its host: the hosts that answer now, how to make the draft's parts for one, and the memory of the last host a session started on.
public struct DraftHosts {
    public var options: @MainActor () -> [DraftHostOption]
    public var resolve: @MainActor (String) -> DraftHost?
    /// The id of the host the last session was started on; empty when none was.
    public var lastUsed: () -> String?
    public var remember: (String) -> Void
    /// Whether a host says it has scratch sessions (its offers, `HostOffers.scratch`); a host the app holds no offers of says no.
    public var scratch: @MainActor (String) -> Bool

    public init(
        options: @escaping @MainActor () -> [DraftHostOption], resolve: @escaping @MainActor (String) -> DraftHost?, lastUsed: @escaping () -> String? = { nil },
        remember: @escaping (String) -> Void = { _ in }, scratch: @escaping @MainActor (String) -> Bool = { _ in false }
    ) {
        (self.options, self.resolve, self.lastUsed, self.remember, self.scratch) = (options, resolve, lastUsed, remember, scratch)
    }
}

import Foundation

// The sessions service's sessions as the sidebar's values (docs/specs/sessions-in-the-app.md, "Sessions home" and "How it talks to the host"):
// the mapping to `SessionRow`; `AllSessions` keeps the lists current.

/// The rows for the sessions the host listed. The row's `workspace` is the title of its group: the last component of the base
/// folder (`workspace.base` for a session in a worktree, the folder otherwise), with the parent folder added when two different
/// base folders would have the same title. A session that is not live is idle, whatever the host last said. The marks the person set (pinned, snoozed, seen) come with the record (ADR 0103).
/// `host` is the host that listed them (`ServerChoice.id`): each row carries it.
public func sessionRows(_ sessions: [SessionRecord], host: String = ServerChoice.thisMacID, bundle: Bundle? = nil, locale: Locale = .current) -> [SessionRow] {
    func base(_ session: SessionRecord) -> String { session.workspace?.base ?? session.folder }
    // a scratch session is no project: its folder names no group
    let titles = groupTitles(Set(sessions.filter { $0.scratch == false }.map(base)), projects: [])
    let scratchTitle = Copy.sessionScratch(bundle: bundle, locale: locale)
    return sessions.map { session in
        let state: SessionState = switch (session.live, session.state) {
        // the host prepares it in the background: it shows at once, working, whether or not its agent has started
        case (_, .preparing): .working
        case (false, _), (_, .idle): .idle
        case (true, .working): .working
        case (true, .waitingApproval): .waiting
        }
        let updatedAt = Date(ms: session.lastActiveAt), seenAt = session.seenAt.map(Date.init(ms:))
        var row = SessionRow(
            id: session.id, host: host, title: session.title ?? Copy.chatSessionUntitled(bundle: bundle, locale: locale), workspace: session.scratch ? scratchTitle : titles[base(session)] ?? "", agent: session.agent, state: state,
            updatedAt: updatedAt, archived: session.archived, snoozedUntil: session.snoozedUntil.map(Date.init(ms:)), pinned: session.pinned, seenAt: seenAt,
            branch: session.workspace?.branch, branchFrom: session.workspace?.from, folder: session.folder, base: base(session), providers: session.providers, titled: session.title != nil,
            kept: session.kept, deleteAt: session.deleteAt.map { Date(timeIntervalSince1970: Double($0) / 1000) },
            lastMessage: session.lastMessage, turns: session.turns, model: session.model, reportsActivity: session.reportsActivity,
            asleep: session.live == false && session.state != .preparing, unread: isUnread(state: state, updatedAt: updatedAt, seenAt: seenAt),
            diff: session.diff, pullRequest: session.pullRequest, background: session.background,
            failure: state == .idle ? (session.preparation == .failed ? .preparation : session.lastOutcome == .error ? .turn : nil) : nil,
            childrenWaiting: session.children.filter(\.needsPerson).count, scratch: session.scratch
        )
        row.turnEnded = state == .working && session.turn == false && session.background.contains { $0.agentWork }
        row.unprepared = session.preparation != nil
        row.draft = session.draft
        row.call = session.call
        return row
    }
}

/// The title bar's name for a conversation: the session's title, "New session" while it has none.
public func conversationTitle(_ row: SessionRow, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    row.titled ? row.title : Copy.sessionsNew(bundle: bundle, locale: locale)
}

/// The line under the title: the workspace. The worktree's folder name tells where it works.
public func conversationWorktree(_ row: SessionRow) -> String? { row.branch == nil ? nil : worktreeFolderName(row) }

/// A provider run open in the window: it is no row of the list, so the header is told its title (from the host's summary) and the session that started it by the conversation.
public struct OpenRun: Equatable {
    public let title: String?
    public let parent: SessionKey
    public init(title: String?, parent: SessionKey) { (self.title, self.parent) = (title, parent) }
}

/// What the window's header says of a provider run: its title (the first line of its task) and, under it, the title of the session that started it, "Run" for either when unknown.
public func runHeader(_ run: OpenRun, parent: SessionRow?, bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, subtitle: String) {
    let word = Copy.chatRunFallback(bundle: bundle, locale: locale)
    return (run.title.flatMap { $0.isEmpty ? nil : $0 } ?? word, parent.map { conversationTitle($0, bundle: bundle, locale: locale) } ?? word)
}

/// The name of a session's folder: for a worktree what tells it from the project's other worktrees.
public func worktreeFolderName(_ row: SessionRow) -> String { (row.folder as NSString).lastPathComponent }

/// The title of the group of each base folder: the project's name when it is one, else the folder's name, with the parent folder added when two
/// different base folders would have the same title.
func groupTitles(_ bases: Set<String>, projects: [ProjectRow]) -> [String: String] {
    func name(_ path: String) -> String { projectIdentity(path: path, in: projects).title }
    let clashing = Set(Dictionary(grouping: bases, by: name).filter { $0.value.count > 1 }.keys)
    return Dictionary(uniqueKeysWithValues: bases.map { path in
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
        return (path, clashing.contains(name(path)) ? "\(URL(fileURLWithPath: parent).lastPathComponent)/\(name(path))" : name(path))
    })
}

/// `rows` with the title of each group taken from the projects of the host the row is on (`projects` gives them by host id): a project's name replaces its folder's.
public func retitled(_ rows: [SessionRow], projects: (String) -> [ProjectRow]) -> [SessionRow] {
    var titles: [String: [String: String]] = [:]
    for host in Set(rows.map(\.host)) { titles[host] = groupTitles(Set(rows.filter { $0.host == host && $0.scratch == false }.map(\.base)), projects: projects(host)) }
    return rows.map { row in
        guard row.scratch == false else { return row }
        var row = row
        row.workspace = titles[row.host]?[row.base] ?? row.workspace
        return row
    }
}

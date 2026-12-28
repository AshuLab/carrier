import Foundation

// The Sessions half of the sidebar as plain values (docs/specs/sidebar-home-sessions-carrier.md, Decisions). The sessions epic
// feeds them from the sessions service (SessionRows.swift). The views map them one to one.

public enum SessionState: Hashable {
    case working, waiting, idle, done
}

/// Why an idle session stopped on a failure and waits for the person: the host could not prepare it, or its last turn ended in an error.
public enum SessionStop: Hashable {
    case preparation, turn
}

/// What a session is for the person, in the groups of "By state" and in the filter: the five ways of being in their hands or out of them.
/// A session that asks for a permission or an answer is blocked (`needsYou`); one that answered and has not been opened since is `unread`;
/// one that was seen and is open in the host is `idle`; one whose agent the host closed (nobody asked about it for ten minutes, or the host
/// restarted) is `asleep` and wakes where it left off when a message is sent.
public enum SessionStatus: CaseIterable, Hashable {
    case needsYou, unread, idle, asleep, working

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .needsYou: Copy.sessionStatusNeedsYou(bundle: bundle, locale: locale)
        case .working: Copy.sessionStatusWorking(bundle: bundle, locale: locale)
        case .unread: Copy.sessionStatusUnread(bundle: bundle, locale: locale)
        case .idle: Copy.sessionStatusIdle(bundle: bundle, locale: locale)
        case .asleep: Copy.sessionStatusAsleep(bundle: bundle, locale: locale)
        }
    }
}

/// What the line under a session's title on the Sessions home says.
public enum SessionHomeStatus: Equatable {
    case waitingForYou
    /// A turn runs; `waitingOn` is the agent work it also waits for, as `waitingOnText` says it, nil with none.
    case working(waitingOn: String?)
    /// The turn ended and it waits for agent work.
    case waitingOn(String)
    /// What the agent last wrote.
    case message(String)
    case noReplyYet
    /// A host that says nothing of how the session went.
    case blank
}

public struct SessionRow: Equatable {
    /// The id its host gave it: unique for that host only, so anything that tells sessions apart across hosts uses `key`.
    public var id: String
    /// The host that owns it, `ServerChoice.id`.
    public var host: String
    public var title: String
    /// The folder's name.
    public var workspace: String
    public var agent: String
    public var state: SessionState
    public var updatedAt: Date
    public var archived: Bool
    /// When the person asked for it back: while it is in the future the lists leave the session out and the Snoozed section has it. The server keeps it
    /// (ADR 0103); the app shows it only while it holds (`activeSnoozes`).
    public var snoozedUntil: Date?
    /// Whether the person pinned it, as the session's server says.
    public var pinned: Bool
    /// When the person last saw it, as the session's server says; nil before anything was marked, which reads as seen (`isUnread`).
    public var seenAt: Date?
    /// The branch of a session in a worktree, nil for one in a plain folder.
    public var branch: String?
    /// For a worktree, the branch it was cut from.
    public var branchFrom: String?
    /// Where the session works: the worktree's path, or the folder.
    public var folder: String
    /// The folder the session is grouped under: the repository's folder for a session in a worktree, `folder` otherwise.
    public var base: String
    /// The providers the session has worked with, as the chat agents (or harnesses) their marks are drawn from, one per account, in the order it first used them: more than one after it changed account.
    public var providers: [String]
    /// Whether the host has a title for it; `title` says "Untitled session" when it has none.
    public var titled: Bool
    /// An archived session the clock spares because its worktree holds unsaved work.
    public var kept: Bool
    /// When the clock deletes an archived session; nil when it will not.
    public var deleteAt: Date?
    /// What the agent last wrote, on one line; nil before it answered.
    public var lastMessage: String?
    /// The turns that finished, and the model of the last.
    public var turns: Int
    public var model: String?
    /// Whether the host said anything of how the session went; one that does not leaves all three empty.
    public var reportsActivity: Bool
    /// Whether the host closed the session's agent: it is idle and wakes when a message is sent.
    public var asleep: Bool
    /// Whether it answered and the person has not opened it since: set from `seenAt` (`isUnread`).
    public var unread: Bool
    /// The lines it changed, nil when none or when the host has not read them (yet, or at all).
    public var diff: SessionDiff?
    /// The pull request of its branch, nil while none is known.
    public var pullRequest: SessionPullRequest?
    /// What the agent waits for after its turn ended: the session is working while some of it is agent work, and a process does not hold it.
    public var background: [BackgroundTask]
    /// Why it stopped on a failure, nil for one that did not; only an idle session has one.
    public var failure: SessionStop?
    /// How many of the sessions it started wait for an approval or an answer.
    public var childrenWaiting: Int
    /// Where the lists place it while it works: the time its turn began, held still (`WorkingOrder`), and nil otherwise, when its last activity does.
    public var orderedAt: Date?
    /// Its host did not answer at the last read: this is the row it last gave, drawn dimmed, and its state is not told as current (docs/adr/server/0078). The app sets it, the host does not know.
    public var stale = false
    /// Its folder is being prepared, or its preparation failed: there is nothing to browse yet.
    public var unprepared = false
    /// A scratch session (ADR 0105): it belongs to no project, so its `workspace` says "Scratch" and the lists group it by this flag, never by that word.
    public var scratch = false
    /// Its turn ended and the host still says it works, for agent work it started (a subagent).
    public var turnEnded = false
    /// The session of a voice call: only its own window shows it, so no list, count or notice has it.
    public var call = false
    /// Unsent composer draft kept on the session's host (ADR 0110); shown in the sidebar only while this session is not focused.
    public var draft: SessionDraftRecord? = nil

    /// What names it across hosts (docs/adr/server/0077).
    public var key: SessionKey { SessionKey(host: host, id: id) }

    /// Whether the lists show it as a session of the list: not archived and not put off for later.
    public var listed: Bool { archived == false && snoozedUntil == nil }

    /// Listed, waiting for an approval and not the last row of a host that does not answer: the one rule of the waiting counts, the Dock badge and the reminders.
    public var needsPerson: Bool { state == .waiting && listed && stale == false }

    /// What the lists order and bucket the session by.
    public var sortedAt: Date { orderedAt ?? updatedAt }

    /// The background tasks that are processes (a command, a monitor, a dev server): shown beside the session, never holding it as working.
    public var processes: [BackgroundTask] { background.filter { $0.agentWork == false } }

    /// Whether the model is busy: it works a turn, or its turn ended and it waits for agent work (a subagent). What shows as working;
    /// a background process does not hold it, and a session that waits for the person still waits.
    public var isWorking: Bool { state == .working || (state != .waiting && background.contains { $0.agentWork }) }

    /// What it is drawn as: `state`, but idle once the turn ended and only agent work goes on, which `isWorking` tells apart. Notices and marks read `state`: the session is not done.
    public var turnState: SessionState { state == .working && turnEnded ? .idle : state }

    /// What the working session waits for in a line, as `waitingOnText` says it: only agent work, since a process does not hold it and is not what
    /// the model is on; nil when it does not work or waits for nothing of the agent's.
    public func waitingOn(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        isWorking ? waitingOnText(background.filter(\.agentWork), bundle: bundle, locale: locale) : nil
    }

    /// What the Sessions home's line under the title says: it keeps "Working" while a turn runs (what its icon's violet ring says) and names the agent
    /// work it also waits for beside it; the cyan line of "Waiting on ..." is for a turn that ended (the cyan ring).
    public func homeStatus(bundle: Bundle? = nil, locale: Locale = .current) -> SessionHomeStatus {
        switch turnState {
        case .waiting: .waitingForYou
        case .working: .working(waitingOn: waitingOnText(background.filter(\.agentWork), bundle: bundle, locale: locale))
        case .idle, .done:
            if let waiting = waitingOn(bundle: bundle, locale: locale) { .waitingOn(waiting) }
            else if let lastMessage { .message(lastMessage) }
            else { reportsActivity ? .noReplyYet : .blank }
        }
    }

    /// The names of its background processes for a mark that has room to say them: up to `shown`, then how many more ("pnpm dev, tsc +2 more"); nil with none.
    public func processNames(shown: Int = 2, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        processes.isEmpty ? nil : namesWithMore(processes, shown: shown, bundle: bundle, locale: locale)
    }

    /// What it is for the person; see `SessionStatus`.
    public var status: SessionStatus {
        switch state {
        case .waiting: .needsYou
        case .working: .working
        case .idle, .done: isWorking ? .working : unread ? .unread : asleep ? .asleep : .idle
        }
    }

    public init(
        id: String, host: String = ServerChoice.thisMacID, title: String, workspace: String, agent: String, state: SessionState, updatedAt: Date, archived: Bool = false, snoozedUntil: Date? = nil, pinned: Bool = false, seenAt: Date? = nil, branch: String? = nil, branchFrom: String? = nil,
        folder: String = "", base: String? = nil, providers: [String] = [], titled: Bool = true, kept: Bool = false, deleteAt: Date? = nil,
        lastMessage: String? = nil, turns: Int = 0, model: String? = nil, reportsActivity: Bool = false, asleep: Bool = false, unread: Bool = false,
        diff: SessionDiff? = nil, pullRequest: SessionPullRequest? = nil, background: [BackgroundTask] = [], orderedAt: Date? = nil,
        failure: SessionStop? = nil, childrenWaiting: Int = 0, scratch: Bool = false
    ) {
        self.id = id
        self.host = host
        self.title = title
        self.workspace = workspace
        self.agent = agent
        self.state = state
        self.updatedAt = updatedAt
        self.archived = archived
        (self.snoozedUntil, self.pinned, self.seenAt) = (snoozedUntil, pinned, seenAt)
        self.branch = branch
        self.branchFrom = branchFrom
        self.folder = folder
        self.base = base ?? folder
        self.providers = providers
        self.titled = titled
        self.kept = kept
        self.deleteAt = deleteAt
        (self.lastMessage, self.turns, self.model, self.reportsActivity) = (lastMessage, turns, model, reportsActivity)
        (self.asleep, self.unread) = (asleep, unread)
        (self.diff, self.pullRequest, self.background) = (diff, pullRequest, background)
        self.orderedAt = orderedAt
        (self.failure, self.childrenWaiting) = (failure, childrenWaiting)
        self.scratch = scratch
    }
}

/// Holds still the place of the sessions that work. The host moves a session's last activity with every event of its agent, so two that work
/// at once would swap places over and over in lists that put the newest first. While a session works (or waits for the person, or for what
/// it started) its place is the time its turn began, as the app first saw it; when it stops it has its last activity again and takes its place
/// once. A new turn (the agent works again after it was idle or only waited for what it started) begins again, so the row's clock counts
/// that turn alone (`SessionRow.workingSince`).
public struct WorkingOrder: Equatable {
    private var began: [SessionKey: Date] = [:]
    private var working: Set<SessionKey> = []

    public init() {}

    /// Sets `orderedAt` of the rows that work and forgets the sessions that stopped or went.
    public mutating func apply(to rows: inout [SessionRow]) {
        var next: [SessionKey: Date] = [:]
        var nextWorking: Set<SessionKey> = []
        for index in rows.indices where rows[index].archived == false {
            let id = rows[index].key
            // a session that waits for the person keeps the place it had, and one that was never seen working has none to keep
            guard rows[index].isWorking || (rows[index].state == .waiting && began[id] != nil) else { continue }
            let turn = rows[index].turnState == .working
            // the agent works where it did not (it was between turns, held by what it started): a new turn, not the one before
            let start = turn && working.contains(id) == false ? rows[index].updatedAt : began[id] ?? rows[index].updatedAt
            next[id] = start
            if turn || (working.contains(id) && rows[index].state == .waiting) { nextWorking.insert(id) }
            rows[index].orderedAt = start
        }
        (began, working) = (next, nextWorking)
    }
}

public struct SessionGroup: Equatable, Identifiable {
    public var title: String
    public var rows: [SessionRow]
    /// The Scratch group of the list by workspace: told apart from a project that is called Scratch, which has the same title.
    public var scratch = false
    /// What tells the group apart in a list, a hover or a fold: the flag with the title, so the Scratch group and a project called Scratch differ.
    public var id: String { "\(scratch):\(title)" }
}

/// What the Sessions half reads. The + is always on: a draft that finds no sessions service starts it.
public struct Sessions: Equatable {
    public var rows: [SessionRow] = []
    /// The hosts the rows come from, This Mac first (`AllSessions.labels`). With one the window shows no trace of hosts.
    public var hosts: [HostLabel] = []

    public init(rows: [SessionRow] = [], hosts: [HostLabel] = []) {
        self.rows = rows
        self.hosts = hosts
    }

    /// Whether the app has more than one host: only then does a window say anything about hosts.
    public var multipleHosts: Bool { hosts.severalHosts }

    /// The host of a row to draw as a pill after its place: only a remote host's, and only with more than one host (This Mac is "here").
    public func pill(for row: SessionRow) -> HostLabel? {
        guard multipleHosts, row.host != ServerChoice.thisMacID else { return nil }
        return hosts.first { $0.id == row.host }
    }

    /// How many sessions are open, every one that is not archived or snoozed: the badge on the Sessions row.
    public var open: Int { rows.filter(\.listed).count }

    /// The accessible name of that badge: "1 open session", "5 open sessions".
    public func openLabel(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.sessionOpenLabel(count: open, bundle: bundle, locale: locale) }

    /// How many listed sessions wait for the person: archived and snoozed ones are not counted, nor the rows of a host that does not answer, whose last state is no news.
    public var waiting: Int { rows.filter(\.needsPerson).count }
}

/// How the Sessions list is ordered. `host` is a section for each host (`sidebarSessions`) and is only offered, and only taken, while there is more than one host (`effectiveSessionSort`).
public enum SessionSort: String, CaseIterable { case host, workspace, age, status }

/// The sessions in the order `by` gives. By workspace: one group per workspace ordered by name ignoring case. By age: Today,
/// Yesterday, Last 7 days and Older, counted from the start of today in `calendar`. By state: Needs you, Unread, Idle, Asleep and
/// Working. Empty groups are left out, the rows of a group are newest first and no archived or snoozed row is listed, searching included. A
/// non-empty `query` keeps the groups of that order, filtered to the rows whose title, workspace or agent contain it ignoring case.
/// The `pinned` rows leave their groups for a "Pinned" one first. By workspace the scratch rows are a "Scratch" group of their own, first after Pinned (`workspaceGroups`).
public func sessionGroups(
    _ rows: [SessionRow], by sort: SessionSort = .workspace, query: String = "", hosts: [HostLabel] = [], now: Date = Date(), calendar: Calendar = .current,
    bundle: Bundle? = nil, locale: Locale = .current
) -> [SessionGroup] {
    let active = matching(rows.filter(\.listed), query, hosts: hosts)
    let pins = newestFirst(Copy.sessionGroupPinned(bundle: bundle, locale: locale), active.filter(\.pinned))
    let listed = active.filter { $0.pinned == false }
    return (pins.map { [$0] } ?? []) + ordered(listed, by: sort, hosts: hosts, now: now, calendar: calendar, bundle: bundle, locale: locale)
}

func ordered(_ listed: [SessionRow], by sort: SessionSort, hosts: [HostLabel] = [], now: Date, calendar: Calendar, bundle: Bundle?, locale: Locale) -> [SessionGroup] {
    switch sort {
    case .host:
        // one group for each host, in the order the hosts are listed; a row of a host that is not listed goes last, under its id
        let known = Set(hosts.map(\.id))
        let named = hosts.compactMap { host in newestFirst(host.name, listed.filter { $0.host == host.id }) }
        let rest = Dictionary(grouping: listed.filter { known.contains($0.host) == false }, by: \.host).sorted { $0.key < $1.key }.compactMap { newestFirst($0.key, $0.value) }
        return named + rest
    case .workspace:
        return workspaceGroups(listed, bundle: bundle, locale: locale)
    case .age:
        return ageGroups(listed, now: now, calendar: calendar, bundle: bundle, locale: locale)
    case .status:
        return SessionStatus.allCases.compactMap { status in newestFirst(status.title(bundle: bundle, locale: locale), listed.filter { $0.status == status }) }
    }
}

/// The archived sessions, and only those, in the age buckets of the Sessions list (Today, Yesterday, Last 7 days, Older) or, by workspace,
/// one group per workspace, newest first, empty groups left out. A non-empty `query` keeps the groups, filtered to the rows whose
/// title, workspace or agent contain it ignoring case.
public func archivedGroups(
    _ rows: [SessionRow], by sort: SessionSort = .age, query: String = "", hosts: [HostLabel] = [], now: Date = Date(), calendar: Calendar = .current,
    bundle: Bundle? = nil, locale: Locale = .current
) -> [SessionGroup] {
    ordered(matching(rows.filter(\.archived), query, hosts: hosts), by: sort, hosts: hosts, now: now, calendar: calendar, bundle: bundle, locale: locale)
}

func newestFirst(_ title: String, _ rows: [SessionRow]) -> SessionGroup? {
    rows.isEmpty ? nil : SessionGroup(title: title, rows: rows.sorted { $0.sortedAt > $1.sortedAt })
}

/// One group per workspace ordered by name ignoring case, with the scratch rows in a group of their own before them: the flag makes it, so a
/// project called Scratch is another group. Newest first inside a group, empty groups left out.
func workspaceGroups(_ rows: [SessionRow], by newest: (SessionRow, SessionRow) -> Bool = { $0.sortedAt > $1.sortedAt }, bundle: Bundle?, locale: Locale) -> [SessionGroup] {
    func group(_ title: String, _ rows: [SessionRow], scratch: Bool = false) -> SessionGroup? {
        rows.isEmpty ? nil : SessionGroup(title: title, rows: rows.sorted(by: newest), scratch: scratch)
    }
    let scratch = rows.filter(\.scratch)
    let projects = Dictionary(grouping: rows.filter { $0.scratch == false }, by: \.workspace)
        .compactMap { group($0.key, $0.value) }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    return (group(Copy.sessionScratch(bundle: bundle, locale: locale), scratch, scratch: true).map { [$0] } ?? []) + projects
}

/// Today, Yesterday, Last 7 days and Older, counted from the start of today in `calendar`.
private func ageGroups(_ rows: [SessionRow], now: Date, calendar: Calendar, bundle: Bundle?, locale: Locale) -> [SessionGroup] {
    let today = calendar.startOfDay(for: now)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
    let week = calendar.date(byAdding: .day, value: -7, to: today) ?? yesterday
    let buckets: [(String, (Date) -> Bool)] = [
        (Copy.sessionGroupToday(bundle: bundle, locale: locale), { $0 >= today }),
        (Copy.sessionGroupYesterday(bundle: bundle, locale: locale), { $0 >= yesterday && $0 < today }),
        (Copy.sessionGroupLast7Days(bundle: bundle, locale: locale), { $0 >= week && $0 < yesterday }),
        (Copy.sessionGroupOlder(bundle: bundle, locale: locale), { $0 < week }),
    ]
    return buckets.compactMap { title, contains in newestFirst(title, rows.filter { contains($0.sortedAt) }) }
}

/// How many of the sessions are archived, for the Archive row of the sidebar.
public func archivedCount(_ rows: [SessionRow]) -> Int { rows.filter(\.archived).count }

/// The sessions put off for later, soonest back first, in the groups of the day they come back (Today, Tomorrow, Later); empty groups left
/// out. A snoozed session that is archived is in the Archive and not here. A non-empty `query` filters as the Archive's does.
public func snoozedGroups(
    _ rows: [SessionRow], query: String = "", hosts: [HostLabel] = [], now: Date = Date(), calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current
) -> [SessionGroup] {
    let snoozed = matching(rows.filter { $0.archived == false && $0.snoozedUntil != nil }, query, hosts: hosts).sorted { ($0.snoozedUntil ?? .distantFuture) < ($1.snoozedUntil ?? .distantFuture) }
    let today = calendar.startOfDay(for: now)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
    let later = calendar.date(byAdding: .day, value: 2, to: today) ?? tomorrow
    let buckets: [(String, (Date) -> Bool)] = [
        (Copy.sessionGroupToday(bundle: bundle, locale: locale), { $0 < tomorrow }),
        (Copy.snoozedGroupTomorrow(bundle: bundle, locale: locale), { $0 >= tomorrow && $0 < later }),
        (Copy.snoozedGroupLater(bundle: bundle, locale: locale), { $0 >= later }),
    ]
    return buckets.compactMap { title, contains in
        let rows = snoozed.filter { contains($0.snoozedUntil ?? .distantFuture) }
        return rows.isEmpty ? nil : SessionGroup(title: title, rows: rows)
    }
}

/// How many of the sessions are snoozed, for the Snoozed row of the sidebar.
public func snoozedCount(_ rows: [SessionRow]) -> Int { rows.filter { $0.archived == false && $0.snoozedUntil != nil }.count }

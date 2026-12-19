import Foundation

// The Sessions home as plain values (docs/specs/sessions-in-the-app.md, "Sessions home"): what the filter keeps, the chips that say
// so, the line under the title and which empty state the page shows. The sort is `sessionGroups` and the search `searchResults`; the view draws these.

/// What the filter popover can tick: the session's status, its agent and, with more than one host, its host. Nothing ticked in a kind shows every value of it. The sidebar and the Sessions
/// home share one, held by the window while the app runs and not remembered between launches.
public struct SessionFilter: Equatable {
    public var statuses: Set<SessionStatus>
    public var agents: Set<String>
    /// Only the row menu's "Filter by" sets it; the popover does not offer workspaces.
    public var workspaces: Set<String>
    /// The Scratch workspace, ticked by the row's `scratch` flag and not by the word, so a project called Scratch is another workspace.
    public var scratch: Bool
    /// `ServerChoice.id` of the hosts ticked.
    public var hosts: Set<String>

    public init(statuses: Set<SessionStatus> = [], agents: Set<String> = [], workspaces: Set<String> = [], scratch: Bool = false, hosts: Set<String> = []) {
        self.statuses = statuses
        self.agents = agents
        self.workspaces = workspaces
        self.scratch = scratch
        self.hosts = hosts
    }

    /// The statuses the popover offers.
    public static let offeredStatuses: [SessionStatus] = SessionStatus.allCases

    public var count: Int { statuses.count + agents.count + workspaces.count + (scratch ? 1 : 0) + hosts.count }

    public func matches(_ row: SessionRow) -> Bool {
        (statuses.isEmpty || statuses.contains(row.status)) && (agents.isEmpty || agents.contains(row.agent)) && matchesWorkspace(row)
            && (hosts.isEmpty || hosts.contains(row.host))
    }

    private func matchesWorkspace(_ row: SessionRow) -> Bool {
        guard workspaces.isEmpty == false || scratch else { return true }
        return row.scratch ? scratch : workspaces.contains(row.workspace)
    }

    /// What the row menu's "Filter by" ticks: the row's workspace, Scratch by the flag.
    public mutating func tick(workspaceOf row: SessionRow) {
        if row.scratch { scratch = true } else { workspaces.insert(row.workspace) }
    }

    /// The host ticks that still mean something: a host that was removed is let go, and with one host left there is no host to choose.
    public func keeping(hosts known: [HostLabel]) -> SessionFilter {
        var kept = self
        kept.hosts = known.count > 1 ? hosts.intersection(known.map(\.id)) : []
        return kept
    }

    /// One chip per ticked value: the statuses in the popover's order, then the agents by name, then the workspaces by name, then the hosts in their order (`hosts` names them).
    public func chips(hosts known: [HostLabel] = []) -> [SessionChip] {
        Self.offeredStatuses.filter(statuses.contains).map(SessionChip.status) + agents.sorted().map(SessionChip.agent) + workspaces.sorted().map(SessionChip.workspace)
            + (scratch ? [SessionChip.scratch] : [])
            + known.filter { hosts.contains($0.id) }.map { SessionChip.host(id: $0.id, name: $0.name) }
    }

    public mutating func remove(_ chip: SessionChip) {
        switch chip {
        case .status(let status): statuses.remove(status)
        case .agent(let name): agents.remove(name)
        case .workspace(let name): workspaces.remove(name)
        case .scratch: scratch = false
        case .host(let id, _): hosts.remove(id)
        }
    }
}

public enum SessionChip: Hashable {
    case status(SessionStatus)
    case agent(String)
    case workspace(String)
    case scratch
    case host(id: String, name: String)

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .status(let status): status.title(bundle: bundle, locale: locale)
        case .agent(let name), .workspace(let name), .host(_, let name): name
        case .scratch: Copy.sessionScratch(bundle: bundle, locale: locale)
        }
    }
}

/// What the page shows for `rows`: the groups, the line under the title and, when there is nothing to list, which empty state.
public struct SessionsPage: Equatable {
    public var subtitle: String
    public var groups: [SessionGroup]
    public var emptyState: EmptyState?
}

/// Filters keep the rows they match, in the search's results too. The subtitle is "5 active · 1 waits for you" ("1 of 5 · …" with a
/// filter on, "2 results" with a search); it says nothing while there are no active sessions. With no search the page is empty
/// ("No sessions yet") when no session is active, and "No sessions match" when a search or a filter leaves nothing.
public func sessionsPage(
    _ rows: [SessionRow], by sort: SessionSort = .workspace, query: String = "", filter: SessionFilter = SessionFilter(), hosts: [HostLabel] = [],
    now: Date = Date(), calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current
) -> SessionsPage {
    let searching = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    let active = rows.filter { $0.archived == false }
    let kept = rows.filter(filter.matches)
    let groups = searching
        ? searchResults(kept, query, hosts: hosts, bundle: bundle, locale: locale)
        : sessionGroups(kept, by: sort == .host && hosts.count < 2 ? .workspace : sort, hosts: hosts, now: now, calendar: calendar, bundle: bundle, locale: locale)
    let shown = groups.reduce(0) { $0 + $1.rows.count }
    // a host that does not answer is no news: what it last said is not counted as waiting
    let waiting = active.filter { $0.state == .waiting && $0.stale == false }.count
    let subtitle = sessionsSubtitle(active: active.count, waiting: waiting, shown: shown, filtered: filter.count > 0, searching: searching, bundle: bundle, locale: locale)
    let empty: EmptyState? = groups.isEmpty ? (searching == false && active.isEmpty ? .noSessions : .noSessionsMatch) : nil
    return SessionsPage(subtitle: subtitle, groups: groups, emptyState: empty)
}

/// The line under the title of a list of sessions: "5 active · 1 waits for you", "1 of 5 · …" with a filter on, "2 results" with a search; nothing while there are no active sessions.
public func sessionsSubtitle(active: Int, waiting: Int, shown: Int, filtered: Bool, searching: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    if searching { return Copy.sessionsResultCount(count: shown, bundle: bundle, locale: locale) }
    if active == 0 { return "" }
    if filtered == false {
        return waiting == 0
            ? Copy.sessionsSubtitleActive(active: active, bundle: bundle, locale: locale)
            : Copy.sessionsSubtitleActiveWaiting(active: active, waiting: waiting, bundle: bundle, locale: locale)
    }
    return waiting == 0
        ? Copy.sessionsSubtitleFiltered(shown: shown, active: active, bundle: bundle, locale: locale)
        : Copy.sessionsSubtitleFilteredWaiting(shown: shown, active: active, waiting: waiting, bundle: bundle, locale: locale)
}

/// A search on the home is one group, "Results": the active matches newest first and then the archived ones newest first.
private func searchResults(_ rows: [SessionRow], _ query: String, hosts: [HostLabel], bundle: Bundle?, locale: Locale) -> [SessionGroup] {
    let hits = matching(rows, query, hosts: hosts)
    let newest: (SessionRow, SessionRow) -> Bool = { $0.sortedAt > $1.sortedAt }
    let found = hits.filter { $0.archived == false }.sorted(by: newest) + hits.filter(\.archived).sorted(by: newest)
    return found.isEmpty ? [] : [SessionGroup(title: Copy.sessionGroupResults(bundle: bundle, locale: locale), rows: found)]
}

import Foundation

// The Sessions home as plain values (docs/specs/sessions-in-the-app.md, "Sessions home"): what the filter keeps, the chips that say
// so, the line under the title and which empty state the page shows. The sort is `sessionGroups` and the search `searchResults`; the view draws these.

/// What the filter popover can tick: the session's status and its agent. Nothing ticked in a kind shows every value of it.
public struct SessionFilter: Equatable {
    public var statuses: Set<SessionStatus>
    public var agents: Set<String>
    /// Only the row menu's "Filter by" sets it; the popover does not offer workspaces.
    public var workspaces: Set<String>

    public init(statuses: Set<SessionStatus> = [], agents: Set<String> = [], workspaces: Set<String> = []) {
        self.statuses = statuses
        self.agents = agents
        self.workspaces = workspaces
    }

    /// The statuses the popover offers.
    public static let offeredStatuses: [SessionStatus] = SessionStatus.allCases

    public var count: Int { statuses.count + agents.count + workspaces.count }

    public func matches(_ row: SessionRow) -> Bool {
        (statuses.isEmpty || statuses.contains(row.status)) && (agents.isEmpty || agents.contains(row.agent)) && (workspaces.isEmpty || workspaces.contains(row.workspace))
    }

    /// One chip per ticked value: the statuses in the popover's order, then the agents by name, then the workspaces by name.
    public var chips: [SessionChip] {
        Self.offeredStatuses.filter(statuses.contains).map(SessionChip.status) + agents.sorted().map(SessionChip.agent) + workspaces.sorted().map(SessionChip.workspace)
    }

    public mutating func remove(_ chip: SessionChip) {
        switch chip {
        case .status(let status): statuses.remove(status)
        case .agent(let name): agents.remove(name)
        case .workspace(let name): workspaces.remove(name)
        }
    }
}

public enum SessionChip: Hashable {
    case status(SessionStatus)
    case agent(String)
    case workspace(String)

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .status(let status): status.title(bundle: bundle, locale: locale)
        case .agent(let name), .workspace(let name): name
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
    _ rows: [SessionRow], by sort: SessionSort = .workspace, query: String = "", filter: SessionFilter = SessionFilter(), pinned: Set<SessionKey> = [], now: Date = Date(),
    calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current
) -> SessionsPage {
    let searching = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    let active = rows.filter { $0.archived == false }
    let kept = rows.filter(filter.matches)
    let groups = searching
        ? searchResults(kept, query, bundle: bundle, locale: locale)
        : sessionGroups(kept, by: sort, pinned: pinned, now: now, calendar: calendar, bundle: bundle, locale: locale)
    let shown = groups.reduce(0) { $0 + $1.rows.count }
    let waiting = active.filter { $0.state == .waiting }.count
    let subtitle: String
    if searching {
        subtitle = Copy.sessionsResultCount(count: shown, bundle: bundle, locale: locale)
    } else if active.isEmpty {
        subtitle = ""
    } else if filter.count == 0 {
        subtitle = waiting == 0
            ? Copy.sessionsSubtitleActive(active: active.count, bundle: bundle, locale: locale)
            : Copy.sessionsSubtitleActiveWaiting(active: active.count, waiting: waiting, bundle: bundle, locale: locale)
    } else {
        subtitle = waiting == 0
            ? Copy.sessionsSubtitleFiltered(shown: shown, active: active.count, bundle: bundle, locale: locale)
            : Copy.sessionsSubtitleFilteredWaiting(shown: shown, active: active.count, waiting: waiting, bundle: bundle, locale: locale)
    }
    let empty: EmptyState? = groups.isEmpty ? (searching == false && active.isEmpty ? .noSessions : .noSessionsMatch) : nil
    return SessionsPage(subtitle: subtitle, groups: groups, emptyState: empty)
}

/// A search on the home is one group, "Results": the active matches newest first and then the archived ones newest first.
private func searchResults(_ rows: [SessionRow], _ query: String, bundle: Bundle?, locale: Locale) -> [SessionGroup] {
    let hits = matching(rows, query)
    let newest: (SessionRow, SessionRow) -> Bool = { $0.sortedAt > $1.sortedAt }
    let found = hits.filter { $0.archived == false }.sorted(by: newest) + hits.filter(\.archived).sorted(by: newest)
    return found.isEmpty ? [] : [SessionGroup(title: Copy.sessionGroupResults(bundle: bundle, locale: locale), rows: found)]
}

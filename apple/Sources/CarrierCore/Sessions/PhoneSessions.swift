import Foundation

// The iPhone's Sessions tab as plain values: one flat list grouped by state, the pill at the right of a row, the one-choice filter of its menu, the Snoozed and Archive pages and the last searches.
// The Mac's sidebar keeps its own orders (`sidebarSessions`); nothing here changes them.

/// The groups of the phone's list, in the order they are drawn.
public enum PhoneGroupKind: CaseIterable, Hashable {
    case pinned, needsYou, working, unread, earlier

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .pinned: Copy.sessionGroupPinned(bundle: bundle, locale: locale)
        case .needsYou: Copy.sessionStatusNeedsYou(bundle: bundle, locale: locale)
        case .working: Copy.sessionStatusWorking(bundle: bundle, locale: locale)
        case .unread: Copy.sessionStatusUnread(bundle: bundle, locale: locale)
        case .earlier: Copy.sessionGroupEarlier(bundle: bundle, locale: locale)
        }
    }
}

public struct PhoneGroup: Equatable, Identifiable {
    public var kind: PhoneGroupKind
    /// Newest first.
    public var rows: [SessionRow]
    public var id: PhoneGroupKind { kind }
    public var count: Int { rows.count }
}

/// The list grouped by state: Pinned (a pinned session is only there, whatever its state), Needs you, Working, Unread (finished, not opened) and Earlier (the rest), each newest first, empty groups left out.
/// Archived and snoozed rows are not listed, and `filter` narrows what is. The last row of a server that does not answer is no news of the moment, so it waits in Earlier.
public func phoneGroups(_ rows: [SessionRow], filter: SessionFilter = SessionFilter()) -> [PhoneGroup] {
    let listed = rows.filter(\.listed).filter(filter.matches)
    func kind(_ row: SessionRow) -> PhoneGroupKind {
        if row.pinned { return .pinned }
        if row.stale { return .earlier }
        return switch row.status {
        case .needsYou: .needsYou
        case .working: .working
        case .unread: .unread
        case .idle, .asleep: .earlier
        }
    }
    return PhoneGroupKind.allCases.compactMap { group in
        let mine = listed.filter { kind($0) == group }.sorted { $0.sortedAt > $1.sortedAt }
        return mine.isEmpty ? nil : PhoneGroup(kind: group, rows: mine)
    }
}

// MARK: the pill

/// What a row says at its right: Needs you (filled), Working with how long, Done with how long (only while unread), when a snoozed one comes back, or the plain age of its last activity.
public enum SessionPill: Equatable {
    case needsYou(String)
    case working(String)
    case done(String)
    case wake(String)
    case age(String)

    public var text: String {
        switch self {
        case .needsYou(let text), .working(let text), .done(let text), .wake(let text), .age(let text): text
        }
    }
}

public func sessionPill(_ row: SessionRow, now: Date, calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current) -> SessionPill {
    let age = timeText(row.updatedAt, now: now, bundle: bundle)
    if let until = row.snoozedUntil {
        return .wake(until.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute()))
    }
    // the last row of a server that does not answer, and an archived one, say no state: what they last said is no news
    if row.stale || row.archived { return .age(age) }
    if row.state == .waiting { return .needsYou(Copy.sessionStatusNeedsYou(bundle: bundle, locale: locale)) }
    if row.isWorking {
        let began = timeText(row.sortedAt, now: now, bundle: bundle)
        return .working(now.timeIntervalSince(row.sortedAt) < 60 ? Copy.sessionStatusWorking(bundle: bundle, locale: locale) : Copy.phoneStateWorking(age: began, bundle: bundle, locale: locale))
    }
    if row.status == .unread { return .done(Copy.phoneStateDone(age: age, bundle: bundle, locale: locale)) }
    return .age(age)
}

// MARK: the filter

extension SessionFilter {
    /// The phone's menu picks one value of each kind, or all of it (nil).
    public var server: String? { hosts.first }
    public var agent: String? { agents.first }
    public var status: SessionStatus? { statuses.first }

    public mutating func choose(server: String?) { hosts = server.map { [$0] } ?? [] }
    public mutating func choose(agent: String?) { agents = agent.map { [$0] } ?? [] }
    public mutating func choose(status: SessionStatus?) { statuses = status.map { [$0] } ?? [] }

    /// What the line under the title says while a filter is on: "Mac Studio only", "Mac Studio · Claude only"; nil with none.
    public func summary(hosts known: [HostLabel], bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        let parts = known.filter { hosts.contains($0.id) }.map(\.name) + agents.sorted() + SessionFilter.offeredStatuses.filter(statuses.contains).map { $0.title(bundle: bundle, locale: locale) }
        return parts.isEmpty ? nil : Copy.phoneFilterOnly(what: parts.joined(separator: " · "), bundle: bundle, locale: locale)
    }
}

// MARK: Snoozed and Archive

/// The snoozed sessions by the day each comes back (Today, Tomorrow, the weekday inside the week, the date after it), soonest first; the search matches the title, the project and the agent as the list's does.
public func snoozedDayGroups(
    _ rows: [SessionRow], query: String = "", hosts: [HostLabel] = [], now: Date = Date(), calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current
) -> [SessionGroup] {
    let snoozed = matching(rows.filter { $0.archived == false && $0.snoozedUntil != nil }, query, hosts: hosts).sorted { ($0.snoozedUntil ?? .distantFuture) < ($1.snoozedUntil ?? .distantFuture) }
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    let today = calendar.startOfDay(for: now)
    func title(_ date: Date) -> String {
        switch calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0 {
        case ..<1: Copy.sessionGroupToday(bundle: bundle, locale: locale)
        case 1: Copy.snoozedGroupTomorrow(bundle: bundle, locale: locale)
        case 2..<7: date.formatted(style.weekday(.wide))
        default: date.formatted(style.month(.abbreviated).day())
        }
    }
    var groups: [SessionGroup] = []
    for row in snoozed {
        let name = title(row.snoozedUntil ?? now)
        if let last = groups.indices.last, groups[last].title == name { groups[last].rows.append(row) } else { groups.append(SessionGroup(title: name, rows: [row])) }
    }
    return groups
}

/// The Archive page for the phone: This week, Last 30 days and Older, from the last activity (the host does not say when a session was archived), newest first; the search narrows what each holds.
public func phoneArchivePage(_ rows: [SessionRow], query: String = "", hosts: [HostLabel] = [], now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> ArchivePage {
    let archived = rows.filter(\.archived)
    let searching = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    let hits = matching(archived, query, hosts: hosts)
    let week = now.addingTimeInterval(-7 * 86400), month = now.addingTimeInterval(-30 * 86400)
    let buckets: [(String, (Date) -> Bool)] = [
        (Copy.archiveGroupThisWeek(bundle: bundle, locale: locale), { $0 >= week }),
        (Copy.archiveGroupLast30Days(bundle: bundle, locale: locale), { $0 < week && $0 >= month }),
        (Copy.sessionGroupOlder(bundle: bundle, locale: locale), { $0 < month }),
    ]
    let groups = buckets.compactMap { title, contains -> SessionGroup? in
        let mine = hits.filter { contains($0.updatedAt) }.sorted { $0.updatedAt > $1.updatedAt }
        return mine.isEmpty ? nil : SessionGroup(title: title, rows: mine)
    }
    let subtitle = searching ? Copy.sessionsResultCount(count: hits.count, bundle: bundle, locale: locale) : Copy.sessionsCount(count: archived.count, bundle: bundle, locale: locale)
    let notes = Dictionary(uniqueKeysWithValues: archived.compactMap { row in archiveNote(row, now: now, bundle: bundle, locale: locale).map { (row.key, $0) } })
    return ArchivePage(subtitle: subtitle, groups: groups, notes: notes, emptyState: groups.isEmpty ? (archived.isEmpty ? .nothingArchived : .noSessionsMatch) : nil, canClear: archived.isEmpty == false)
}

// MARK: the last searches

/// The last five things searched, newest first, kept on the device.
public struct RecentSearches {
    public static let limit = 5
    private let defaults: UserDefaults
    private static let key = "sessions.recentSearches"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var items: [String] { defaults.stringArray(forKey: Self.key) ?? [] }

    /// Puts a search first; the same words typed again (ignoring case) move up instead of repeating, and a blank one is not kept.
    public func add(_ query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.isEmpty == false else { return }
        let others = items.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        defaults.set(Array(([query] + others).prefix(Self.limit)), forKey: Self.key)
    }

    public func clear() { defaults.removeObject(forKey: Self.key) }
}

import Foundation

// The sidebar's content as plain values: the groups, their rows and detail lines, the pill and the remembered grouping
// (docs/specs/macos-app-redesign.md, stories 11 and 12). The views map them one to one.

public enum GroupBy: String, CaseIterable {
    case status, repo
}

/// The grouping, the Sessions and Archive sorts and the unfolded section, kept in user defaults so they survive a relaunch.
public struct SidebarStore {
    /// How narrow and how wide the sidebar can be dragged, in points, and the width it opens at until the person moves it.
    public static let widthRange: ClosedRange<Double> = 280...800
    public static let defaultWidth = Preference.sidebarWidth.defaultValue

    let preferences: AppPreferences

    public init(defaults: UserDefaults = .standard) { preferences = AppPreferences(defaults: defaults) }

    public var groupBy: GroupBy {
        get { preferences.value(Preference.sidebarGroupBy) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarGroupBy) }
    }

    public var sessionSort: SessionSort {
        get { preferences.value(Preference.sidebarSessionSort) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarSessionSort) }
    }

    public var archiveSort: ArchiveSort {
        get { preferences.value(Preference.sidebarArchiveSort) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarArchiveSort) }
    }

    /// The width the person left the sidebar at, kept inside `widthRange`; `defaultWidth` until they move it.
    public var width: Double {
        get { Self.clamped(preferences.value(Preference.sidebarWidth)) }
        nonmutating set { preferences.store(Self.clamped(newValue), for: Preference.sidebarWidth) }
    }

    /// What the detail column keeps when the window is narrow: the sidebar gives way to it, down to `widthRange`'s minimum.
    public static let minDetailWidth: Double = 560

    /// The width the sidebar takes in a window `container` points wide when `wanted` is what the person left it at: inside `widthRange`, and no wider than leaves the detail `minDetailWidth`
    /// (the minimum wins in a window too narrow for both).
    public static func shownWidth(wanted: Double, container: Double) -> Double {
        let room = max(widthRange.lowerBound, min(widthRange.upperBound, container - minDetailWidth))
        return min(clamped(wanted), room)
    }

    /// `width` kept inside `widthRange`.
    public static func clamped(_ width: Double) -> Double { min(max(width, widthRange.lowerBound), widthRange.upperBound) }

    /// The slots total the engine last reported, for the bars of a stopped engine; nil until one was seen.
    public var slotsTotal: Int? {
        get { preferences.value(Preference.sidebarSlotsTotal) }
        nonmutating set { preferences.store(newValue, for: Preference.sidebarSlotsTotal) }
    }

    /// The unfolded section. Both folded is stored as "none"; a value that is not a section brings back Sessions.
    public var open: OpenSection? {
        get {
            let stored = preferences.value(Preference.sidebarOpen)
            return stored == "none" ? nil : OpenSection(rawValue: stored) ?? .sessions
        }
        nonmutating set { preferences.store(newValue?.rawValue ?? "none", for: Preference.sidebarOpen) }
    }
}

/// What a session row shows besides its title: each part is on until the person switches it off in Settings.
public struct SessionRowParts: Equatable {
    public var icon = true
    public var branch = true
    public var providers = true
    public var age = true
    /// The third line: the pull request's chip, and the lines the session changed.
    public var pullRequest = true
    public var diff = true

    public init(icon: Bool = true, branch: Bool = true, providers: Bool = true, age: Bool = true, pullRequest: Bool = true, diff: Bool = true) {
        (self.icon, self.branch, self.providers, self.age, self.pullRequest, self.diff) = (icon, branch, providers, age, pullRequest, diff)
    }
}

/// A session row as the view draws it: the title is always there, the rest follows `parts`. `workspace` is the second line's first
/// part, only outside the workspace order (`showsWorkspace`), where the group is not the workspace; the place goes with the branch switch.
public struct SessionRowContent: Equatable {
    public var showsIcon: Bool
    public var workspace: String?
    public var place: SessionPlace?
    public var age: String?
    public var providers: [String]
    /// The pull request's chip, and the lines changed, that the third line has (nil while switched off, or when the session has none or the host
    /// has not read them). The row has a third line when it has either; with neither it has two.
    public var pullRequest: SessionPullRequest?
    public var diff: SessionDiff?
    /// How many background processes the session has: the still mark at the right of the second line, none when it has none.
    public var processes: Int

    public var hasThirdLine: Bool { pullRequest != nil || diff != nil }

    public init(_ row: SessionRow, showsWorkspace: Bool, parts: SessionRowParts, now: Date) {
        showsIcon = parts.icon
        workspace = showsWorkspace ? row.workspace : nil
        place = parts.branch ? row.place : nil
        age = parts.age ? timeText(row.updatedAt, now: now) : nil
        providers = parts.providers ? row.providers : []
        pullRequest = parts.pullRequest ? row.pullRequest : nil
        diff = parts.diff ? row.diff : nil
        processes = row.processes.count
    }

    /// "2 background processes" for VoiceOver; nil with none.
    public func processesSpoken(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        processes > 0 ? Copy.sessionProcessesSpoken(count: processes, bundle: bundle, locale: locale) : nil
    }
}

/// What a sidebar section's list says: it has rows, has nothing to list, or has rows but none match what was typed. `shown` is how
/// many rows the query leaves, `total` how many the list has without it.
public enum SidebarListState: Equatable {
    case rows, empty
    case noMatch(query: String)

    public init(shown: Int, of total: Int, query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if shown > 0 {
            self = .rows
        } else if total > 0 && query.isEmpty == false {
            self = .noMatch(query: query)
        } else {
            self = .empty
        }
    }
}

public struct SidebarGroup: Equatable {
    /// Stays when the title changes (Up next is renamed while paused): what a fold is remembered by.
    public var id: String
    public var title: String
    public var rows: [SidebarRow]
    /// Whether the group is collapsed until the user opens it: Finished.
    public var startsCollapsed = false
    /// The room Fleet has, on the group of what is working.
    public var room: Int?
    /// Rows of that group that hold no slot.
    public var resting = 0

    public var count: Int { rows.count }

    /// Shown on the group's header: "2", or "2 of 3" for the working ones.
    public func countLabel(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        room.map { Copy.sidebarGroupCountOf(count: count - resting, total: max($0, count - resting), bundle: bundle, locale: locale) } ?? "\(count)"
    }
}

/// What the user collapsed or expanded, by group id and grouping, kept while the app runs (not across launches). A group that
/// has no choice yet follows its `startsCollapsed`; a group that leaves the sidebar and returns keeps the choice made.
public struct SidebarCollapse: Equatable {
    private var chosen: [String: Bool] = [:]

    public init() {}

    public func isCollapsed(_ group: SidebarGroup, by groupBy: GroupBy) -> Bool {
        chosen[Self.key(group, groupBy)] ?? group.startsCollapsed
    }

    /// Whether the list shows `group` folded while `query` is typed: never, because every group left by a query has a match. The
    /// choice itself is kept, so clearing the query brings back what the user had.
    public func isCollapsed(_ group: SidebarGroup, by groupBy: GroupBy, query: String) -> Bool {
        query.trimmingCharacters(in: .whitespaces).isEmpty && isCollapsed(group, by: groupBy)
    }

    public mutating func toggle(_ group: SidebarGroup, by groupBy: GroupBy) {
        chosen[Self.key(group, groupBy)] = !isCollapsed(group, by: groupBy)
    }

    private static func key(_ group: SidebarGroup, _ groupBy: GroupBy) -> String { "\(groupBy.rawValue)/\(group.id)" }
}

/// The Carrier section's state, from what the app knows of the engine (docs/specs/sidebar-home-sessions-carrier.md).
public struct CarrierCardState: Equatable {
    public enum Kind: Equatable { case running, idle, paused, stopping, stopped, problem, connecting }

    public var kind: Kind
    /// Busy and total: present for running, paused and problem (when the engine answered), and for a stopped engine from the last
    /// total it reported (nothing busy); absent otherwise.
    public var slots: (busy: Int, total: Int)?

    /// The word of the pill.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .running: Copy.sidebarRunning(bundle: bundle, locale: locale)
        case .idle: Copy.sidebarIdle(bundle: bundle, locale: locale)
        case .paused: Copy.sidebarPaused(bundle: bundle, locale: locale)
        case .stopping: Copy.sidebarStopping(bundle: bundle, locale: locale)
        case .stopped: Copy.sidebarStopped(bundle: bundle, locale: locale)
        case .problem: Copy.sidebarProblem(bundle: bundle, locale: locale)
        case .connecting: Copy.sidebarConnecting(bundle: bundle, locale: locale)
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.slots?.busy == rhs.slots?.busy && lhs.slots?.total == rhs.slots?.total
    }
}

/// A problem reported by the snapshot wins over a pause: it is what the person has to look at. An engine that answers with no slot busy is
/// idle, and only one working an epic is running.
public func carrierCardState(_ state: ConnectionState?, lastTotal: Int? = nil) -> CarrierCardState {
    switch state {
    case .running(let snapshot)?:
        let kind: CarrierCardState.Kind = snapshot.isStopping ? .stopping : snapshot.problem != nil ? .problem : snapshot.paused ? .paused : snapshot.slots.busy > 0 ? .running : .idle
        return CarrierCardState(kind: kind, slots: (snapshot.slots.busy, snapshot.slots.total))
    case .incompatible?: return CarrierCardState(kind: .problem, slots: nil)
    case .stopped?, .unreachable?: return CarrierCardState(kind: .stopped, slots: lastTotal.map { (0, $0) })
    case nil: return CarrierCardState(kind: .connecting, slots: nil)
    }
}

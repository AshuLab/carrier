import CoreGraphics
import Foundation
import Observation

// The Projects page's list (docs/specs/projects.md): one row for each project the host lists (`listProjects`): the rules over the rows.
// The model that keeps the rows in step with the host is `ProjectsModel.swift`, a row `ProjectRow.swift`, the names and tags `ProjectNaming.swift`.
// The remote is read by the host from the repository at each request and is never stored (docs/adr/0041).

/// A row for each project the host listed, in the file's order. The host says whether each folder is there, is a git repository and what its GitHub `owner/name` is; nothing is
/// read from this Mac. An icon image is a file of the Carrier folder of the Mac the app runs on, so it only draws for the host that is this Mac (`imagesAreHere`); a project of another host has its colour and mark.
public func projectRows(_ projects: [HostProject], imagesAreHere: Bool = true) -> [ProjectRow] {
    projects.map {
        let entry = $0.entry
        return ProjectRow(
            path: entry.path,
            name: entry.name ?? projectFolderName(entry.path),
            customName: entry.name,
            repo: $0.repo,
            pinned: entry.pinned,
            hidden: entry.hidden,
            status: $0.found ? .ready : .notFound,
            origin: entry.origin,
            tags: entry.tags,
            iconColor: entry.iconColor.flatMap(ProjectColor.init(rawValue:)),
            iconMark: entry.iconMark.flatMap(AppIcon.init(rawValue:)),
            iconImage: imagesAreHere ? entry.iconImage : nil,
            actions: entry.actions,
            isGit: $0.isGit,
            defaults: entry.defaults
        )
    }
}

/// `rows` with `lastActive` set to the latest `updatedAt` among the `sessions` whose base folder is the project's folder, written with `~` or a trailing slash or not (the paths are
/// compared as `hostFolder` tidies them against the host's `home`; no symlink is resolved and no disk is read); nil for a project no session worked in. Derived each time and never written to `projects.json`.
public func projectsWithLastActive(_ rows: [ProjectRow], sessions: [SessionRow], home: String) -> [ProjectRow] {
    var latest: [String: Date] = [:]
    for session in sessions {
        let key = hostFolder(session.base, home: home)
        if let known = latest[key], known >= session.updatedAt { continue }
        latest[key] = session.updatedAt
    }
    return rows.map { row in
        var row = row
        row.lastActive = latest[hostFolder(row.path, home: home)]
        return row
    }
}

/// `rows` with `watched` set for those whose repository is in `repos` (the engine config's list, as it is read), compared as GitHub does, ignoring case.
/// An unreadable config (`repos` nil) watches nothing.
public func projectsWithWatched(_ rows: [ProjectRow], repos: [String]?) -> [ProjectRow] {
    rows.map { row in
        var row = row
        row.watched = row.repo.map { isWatched($0, in: repos ?? []) } ?? false
        return row
    }
}

/// `rows` with `unpushed` set for those whose folder is in `folders` (the ones whose worktrees the host last said hold work that is not pushed, by the folder with `~` expanded against the host's `home`).
public func projectsWithUnpushed(_ rows: [ProjectRow], folders: Set<String>, home: String) -> [ProjectRow] {
    rows.map { row in
        var row = row
        row.unpushed = folders.contains(hostFolder(row.path, home: home))
        return row
    }
}

/// What the Projects list is ordered by: the name, when a session last worked in the project, or what it takes on disk.
public enum ProjectSortKey: Equatable, Hashable, Sendable {
    case name
    case lastActive
    case disk
}

/// The order of the Projects list; the pinned come first whatever it is. Name goes A to Z, Last active most recent first and Disk biggest first until the same title is clicked again.
public struct ProjectOrder: Equatable, Sendable {
    public var key: ProjectSortKey
    public var ascending: Bool

    public init(key: ProjectSortKey = .name, ascending: Bool = true) {
        self.key = key
        self.ascending = ascending
    }

    /// The order after a click on the title of `key`: the same key reverses, another starts in its natural direction.
    public func clicked(_ key: ProjectSortKey) -> ProjectOrder {
        self.key == key ? ProjectOrder(key: key, ascending: ascending == false) : ProjectOrder(key: key, ascending: key == .name)
    }
}

/// What narrows the Projects list: everything, one tag in use, projects with no GitHub remote, or the hidden ones.
public enum ProjectFilter: Equatable, Hashable, Sendable {
    case all
    case tag(String)
    case localOnly
    /// Only the projects Carrier watches.
    case watched
    /// Only the projects left out of the sheet New session opens.
    case hidden
}

/// How the Projects list groups its rows.
public enum ProjectGrouping: String, CaseIterable, Equatable, Hashable, Sendable {
    case none
    case tag
    /// Under Watching and Not watched, the words of the Carrier column.
    case carrier

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .none: Copy.projectsGroupNone(bundle: bundle, locale: locale)
        case .tag: Copy.projectsGroupTag(bundle: bundle, locale: locale)
        case .carrier: Copy.projectsGroupCarrier(bundle: bundle, locale: locale)
        }
    }
}

/// Which of the Projects list's secondary columns fit: the Project column keeps `project` points and the others give way, Tags first and then Carrier, so a
/// project's name is never squeezed out by columns of fixed width. Last active and Disk (the sortable ones) always stay. `contentWidth` is the width inside the card.
public struct ProjectColumns: Equatable, Sendable {
    public static let project: CGFloat = 150
    public static let tags: CGFloat = 120
    public static let lastActive: CGFloat = 90
    public static let disk: CGFloat = 64
    public static let carrier: CGFloat = 90
    public static let trailing: CGFloat = 34
    public static let gap: CGFloat = 12

    public let showsTags: Bool
    public let showsCarrier: Bool

    public init(contentWidth: CGFloat) {
        func needed(_ widths: [CGFloat]) -> CGFloat { widths.reduce(0, +) + Self.gap * CGFloat(widths.count - 1) }
        let base = [Self.project, Self.lastActive, Self.disk, Self.trailing]
        showsCarrier = contentWidth >= needed(base + [Self.carrier])
        showsTags = contentWidth >= needed(base + [Self.carrier, Self.tags])
    }
}

/// One group of the Projects list (`title` is nil when ungrouped).
public struct ProjectGroup: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String?
    public let rows: [ProjectRow]

    public init(id: String, title: String?, rows: [ProjectRow]) {
        self.id = id
        self.title = title
        self.rows = rows
    }
}

/// All distinct tags across `rows`, sorted by name ignoring case.
public func projectTagsInUse(_ rows: [ProjectRow]) -> [String] {
    Array(Set(rows.flatMap(\.tags))).sorted { a, b in
        let cmp = a.localizedCaseInsensitiveCompare(b)
        return cmp == .orderedSame ? a < b : cmp == .orderedAscending
    }
}

/// Filters `rows` by `query` (name, remote or tag) and `filter`, orders pinned first then by `order` (a project no session worked in, or never measured, goes last by
/// last activity or disk, either way), and groups by `groupBy` (`none`; `tag` under each project's first tag and `"untagged"` when it has none; or `carrier` under
/// "Watching" then "Not watched" (`bundle` and `locale` say the titles), leaving out the one with no rows). Returns empty when nothing matches.
public func projectList(
    _ rows: [ProjectRow],
    query: String = "",
    filter: ProjectFilter = .all,
    groupBy: ProjectGrouping = .none,
    order: ProjectOrder = ProjectOrder(),
    bundle: Bundle? = nil,
    locale: Locale = .current
) -> [ProjectGroup] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let matched = rows.filter { row in
        if needle.isEmpty == false {
            let hits = row.name.localizedCaseInsensitiveContains(needle)
                || (row.repo?.localizedCaseInsensitiveContains(needle) == true)
                || row.tags.contains { $0.localizedCaseInsensitiveContains(needle) }
            if hits == false { return false }
        }
        switch filter {
        case .all: return true
        case .tag(let tag): return row.tags.contains(tag)
        case .localOnly: return row.repo == nil
        case .watched: return row.watched
        case .hidden: return row.hidden
        }
    }
    guard matched.isEmpty == false else { return [] }
    func ordered(_ items: [ProjectRow]) -> [ProjectRow] {
        items.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            if order.key != .name {
                let metric: (ProjectRow) -> Double? = { order.key == .disk ? $0.diskBytes.map(Double.init) : $0.lastActive?.timeIntervalSince1970 }
                switch (metric(a), metric(b)) {
                case (nil, nil): break
                case (nil, _): return false
                case (_, nil): return true
                case (let x?, let y?): if x != y { return order.ascending ? x < y : x > y }
                }
            }
            let cmp = a.name.localizedCaseInsensitiveCompare(b.name)
            if cmp != .orderedSame { return (cmp == .orderedAscending) == (order.key != .name || order.ascending) }
            return a.path < b.path
        }
    }
    switch groupBy {
    case .none:
        return [ProjectGroup(id: "all", title: nil, rows: ordered(matched))]
    case .tag:
        var byTag: [String: [ProjectRow]] = [:]
        var untagged: [ProjectRow] = []
        for row in matched {
            if let first = row.tags.first {
                byTag[first, default: []].append(row)
            } else {
                untagged.append(row)
            }
        }
        let sortedTags = byTag.keys.sorted { a, b in
            let cmp = a.localizedCaseInsensitiveCompare(b)
            return cmp == .orderedSame ? a < b : cmp == .orderedAscending
        }
        var groups = sortedTags.map { tag in
            ProjectGroup(id: "tag:\(tag)", title: tag, rows: ordered(byTag[tag]!))
        }
        if untagged.isEmpty == false {
            groups.append(ProjectGroup(id: "untagged", title: Copy.projectsUntagged(bundle: bundle, locale: locale), rows: ordered(untagged)))
        }
        return groups
    case .carrier:
        return [(true, Copy.projectsWatching(bundle: bundle, locale: locale)), (false, Copy.projectsNotWatched(bundle: bundle, locale: locale))].compactMap { watched, title in
            let rows = matched.filter { $0.watched == watched }
            return rows.isEmpty ? nil : ProjectGroup(id: "carrier:\(watched)", title: title, rows: ordered(rows))
        }
    }
}

extension ProjectsProblem {
    /// The problem as the page says it: the file, the field and what is wrong with it.
    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        path == "(file)" || path == "(root)"
            ? Copy.projectsProblemOfFile(message: message, bundle: bundle, locale: locale)
            : Copy.projectsProblemOfField(path: path, message: message, bundle: bundle, locale: locale)
    }
}

/// What the Remove question says: only the entry goes, and everything else stays where it is.
public func projectRemovalWords(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.projectsRemovalWords(bundle: bundle, locale: locale) }

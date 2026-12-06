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

/// `rows` with `unpushed` set for those whose folder is in `folders` (the ones whose worktrees the host last said hold work that is not pushed, by the folder with `~` expanded against the host's `home`).
public func projectsWithUnpushed(_ rows: [ProjectRow], folders: Set<String>, home: String) -> [ProjectRow] {
    rows.map { row in
        var row = row
        row.unpushed = folders.contains(hostFolder(row.path, home: home))
        return row
    }
}

/// What the Projects list is ordered by, inside each host: the name, when a session last worked in the project, or what it takes on disk (the Sort choice).
public enum ProjectSortKey: String, CaseIterable, Equatable, Hashable, Sendable {
    case name
    case lastActive
    case disk

    /// The words of the Sort choice.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .name: Copy.projectsSortName(bundle: bundle, locale: locale)
        case .lastActive: Copy.projectsSortLastActive(bundle: bundle, locale: locale)
        case .disk: Copy.projectsSortSize(bundle: bundle, locale: locale)
        }
    }

    /// The direction a key starts in: A to Z for the name, most recent first and biggest first for the others.
    public var order: ProjectOrder { ProjectOrder(key: self, ascending: self == .name) }
}

/// The order of the Projects list; the pinned come first whatever it is.
public struct ProjectOrder: Equatable, Sendable {
    public var key: ProjectSortKey
    public var ascending: Bool

    public init(key: ProjectSortKey = .name, ascending: Bool = true) {
        self.key = key
        self.ascending = ascending
    }
}

/// Filters `rows` by `query` (name, remote, path or tag), and orders pinned first then by `order` (a project no session worked in, or never measured, goes last by
/// last activity or disk, either way). Returns empty when nothing matches.
public func projectList(_ rows: [ProjectRow], query: String = "", order: ProjectOrder = ProjectOrder()) -> [ProjectRow] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let matched = rows.filter { row in
        if needle.isEmpty == false {
            let hits = row.name.localizedCaseInsensitiveContains(needle)
                || (row.repo?.localizedCaseInsensitiveContains(needle) == true)
                || row.path.localizedCaseInsensitiveContains(needle)
                || row.tags.contains { $0.localizedCaseInsensitiveContains(needle) }
            if hits == false { return false }
        }
        return true
    }
    return matched.sorted { a, b in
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

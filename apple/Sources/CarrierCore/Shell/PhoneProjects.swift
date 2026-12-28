import Foundation

// The iPhone's Projects tab: how its list is ordered and filtered (the one filter button), what the line under the title says while a filter is on, and the project page's values and figures.
// The views draw these and decide nothing.

/// What the Projects list is ordered by inside each server: when a session last worked in the project (what the new session's picker does), the name, or how many sessions it has.
public enum PhoneProjectSort: String, CaseIterable, Sendable {
    case recent, name, sessions

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .recent: Copy.phoneProjectsSortRecent(bundle: bundle, locale: locale)
        case .name: Copy.phoneProjectsSortName(bundle: bundle, locale: locale)
        case .sessions: Copy.phoneProjectsSortSessions(bundle: bundle, locale: locale)
        }
    }
}

/// Which projects the list shows: all, those with sessions or those without.
public enum PhoneProjectShow: String, CaseIterable, Sendable {
    case all, withSessions, withoutSessions

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .all: Copy.phoneFilterAll(bundle: bundle, locale: locale)
        case .withSessions: Copy.phoneProjectsShowWith(bundle: bundle, locale: locale)
        case .withoutSessions: Copy.phoneProjectsShowWithout(bundle: bundle, locale: locale)
        }
    }
}

/// The sort and the filter of the Projects list: what the one button holds.
public struct PhoneProjectFilter: Equatable, Sendable {
    public var sort = PhoneProjectSort.recent
    public var show = PhoneProjectShow.all
    /// The servers kept, by id; none ticked keeps them all.
    public var hosts: Set<String> = []

    public init(sort: PhoneProjectSort = .recent, show: PhoneProjectShow = .all, hosts: Set<String> = []) { (self.sort, self.show, self.hosts) = (sort, show, hosts) }

    /// How many filters are on, for the button: the Show choice and each server ticked. The sort is not a filter.
    public var count: Int { (show == .all ? 0 : 1) + hosts.count }

    /// What the filter keeps, for the line under the title ("With sessions · Mac Studio only"); nil with none on.
    public func summary(hosts labels: [(id: String, name: String)], bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        let servers = labels.filter { hosts.contains($0.id) }.map(\.name)
        let parts = [
            show == .all ? nil : show.title(bundle: bundle, locale: locale),
            servers.isEmpty ? nil : Copy.phoneFilterOnly(what: servers.joined(separator: ", "), bundle: bundle, locale: locale),
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// `sections` ordered and filtered: the servers kept, in each the projects `filter.show` keeps, in the order of `filter.sort` (the pinned first, as the Mac's list does). The sections come as the picker makes them, newest activity first, which is
/// the Recent order. While a filter or a search leaves a server with nothing, its group is left out; a server that does not answer is only listed with no filter, no search and no ticked server that leaves it out.
public func phoneProjectSections(_ sections: [PickerSection], counts: [String: Int], filter: PhoneProjectFilter, searching: Bool) -> [PickerSection] {
    let narrowed = filter.show != .all || searching
    return sections.compactMap { section in
        if filter.hosts.isEmpty == false, filter.hosts.contains(section.id) == false { return nil }
        guard section.answers, section.loading == false else { return narrowed ? nil : section }
        let kept = section.projects.filter { project in
            switch filter.show {
            case .all: true
            case .withSessions: (counts[project.id] ?? 0) > 0
            case .withoutSessions: (counts[project.id] ?? 0) == 0
            }
        }
        if narrowed, kept.isEmpty { return nil }
        let order: [PickerProject] = switch filter.sort {
        case .recent: kept
        case .name: kept.enumerated().sorted { a, b in
            if a.element.row.pinned != b.element.row.pinned { return a.element.row.pinned }
            let compared = a.element.row.name.localizedCaseInsensitiveCompare(b.element.row.name)
            return compared == .orderedSame ? a.offset < b.offset : compared == .orderedAscending
        }.map(\.element)
        case .sessions: kept.enumerated().sorted { a, b in
            if a.element.row.pinned != b.element.row.pinned { return a.element.row.pinned }
            let (x, y) = (counts[a.element.id] ?? 0, counts[b.element.id] ?? 0)
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
        }
        return PickerSection(id: section.id, name: section.name, icon: section.icon, status: section.status, answers: section.answers, loading: section.loading, projects: order, note: section.note, unmatched: section.unmatched, hasNone: section.hasNone)
    }
}

// MARK: - The project's page

/// What the page's New sessions group says of a project, as words: read only on the phone, so each is a value and nothing here writes.
public struct ProjectNewSessionValues: Equatable, Sendable {
    /// "On" while the project is offered when choosing where to work.
    public let offered: String
    /// "Same as everywhere", or the provider, model and reasoning the project starts with.
    public let startsWith: String
    /// "Default", "Base folder" or "New worktree".
    public let workIn: String
    /// "Default branch" or the branch.
    public let baseBranch: String

    public init(_ row: ProjectRow, bundle: Bundle? = nil, locale: Locale = .current) {
        offered = row.hidden ? Copy.phoneProjectOfferOff(bundle: bundle, locale: locale) : Copy.phoneProjectOfferOn(bundle: bundle, locale: locale)
        let start = [row.defaults.agent, row.defaults.model, row.defaults.effort].compactMap { $0 }.filter { $0.isEmpty == false }
        startsWith = start.isEmpty ? Copy.projectsSameAsEverywhere(bundle: bundle, locale: locale) : start.joined(separator: " · ")
        workIn = switch row.defaults.workIn {
        case nil: Copy.projectsDefault(bundle: bundle, locale: locale)
        case .baseFolder?: Copy.projectsWorkInBaseFolder(bundle: bundle, locale: locale)
        case .newWorktree?: Copy.projectsWorkInNewWorktree(bundle: bundle, locale: locale)
        }
        baseBranch = row.defaults.baseBranch ?? Copy.projectsDefaultBranch(bundle: bundle, locale: locale)
    }
}

/// The groups of a project's own list of sessions: the Mac's by state (Needs you, Unread, Idle, Asleep, Working) and, last, the snoozed ones, which the Mac's groups leave out but the project's count includes.
public func projectSessionGroups(_ rows: [SessionRow], now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> [SessionGroup] {
    let held = rows.filter { $0.snoozedUntil != nil }.sorted { $0.updatedAt > $1.updatedAt }
    return sessionGroups(rows, by: .status, now: now, bundle: bundle, locale: locale)
        + (held.isEmpty ? [] : [SessionGroup(title: Copy.snoozedTitle(bundle: bundle, locale: locale), rows: held)])
}

/// What the disk group says under a category of the page ("10 worktrees · 3 branches · 3 safe to remove · 3 unsaved work · Removing 2…"), as the Mac's row for it does: what it holds, then each count that is more than none.
public func refCategoryWords(worktrees: Int, branches: Int, safe: Int, unsaved: Int, removing: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    var words = [refHoldsWords(worktrees: worktrees, branches: branches, bundle: bundle, locale: locale)]
    if safe > 0 { words.append(Copy.projectsRefsSafeCount(count: safe, bundle: bundle, locale: locale)) }
    if unsaved > 0 { words.append(Copy.projectsRefsUnsavedCount(count: unsaved, bundle: bundle, locale: locale)) }
    if removing > 0 { words.append(Copy.projectsRefsRemovingCount(count: removing, bundle: bundle, locale: locale)) }
    return words.joined(separator: " · ")
}

/// One part of the disk bar and its rows: the main clone or a category, with what it holds and what it takes.
public struct DiskPart: Equatable, Identifiable, Sendable {
    /// `main`, or a `RefCategory`'s raw value: the colour's key too.
    public let id: String
    public let bytes: Int
    /// What the part holds, in words; nil for the main clone.
    public let words: String?

    public var category: RefCategory? { RefCategory(rawValue: id) }
}

extension ProjectRefsModel {
    /// The bar's parts in the Mac's order, the main clone and then each category, once the host listed the summary; empty before.
    public func diskParts(bundle: Bundle? = nil, locale: Locale = .current) -> [DiskPart] {
        guard let reply = reply(nil), let main = main?.path else { return [] }
        let checked = rows(nil)
        let finished = finished(nil) ?? []
        return [DiskPart(id: "main", bytes: total([main]) ?? 0, words: nil)] + RefCategory.allCases.map { category in
            let count = reply.count(category)
            let words = refCategoryWords(
                worktrees: count.worktrees.count, branches: count.branches, safe: finished.filter { $0.category == category }.count,
                unsaved: checked.filter { $0.category == category && $0.check?.verdict == .unsaved }.count,
                removing: jobs.values.filter { $0.busy && $0.ref.category == category }.count, bundle: bundle, locale: locale)
            return DiskPart(id: category.rawValue, bytes: total(count.worktrees) ?? 0, words: words)
        }
    }
}

extension ProjectsModel {
    /// Reads the measure the host is making of the project until it lands, once a second, for a page that stays open while it does.
    public func followMeasuring(of path: String) async {
        let folder = hostFolder(path, home: home)
        while Task.isCancelled == false, measuring.contains(folder) {
            try? await Task.sleep(for: .seconds(1))
            await refreshDisk(.read, of: [path])
        }
    }
}

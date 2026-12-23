import Foundation

/// What the list says when it has nothing of its own to show.
public enum ProjectSheetEmpty: Equatable, Sendable {
    /// No projects yet: the repositories below are where to start.
    case noProjects
    /// No projects and no repositories.
    case nothing
    /// Nothing matches the query; `newProjectName` is the query when a new project can be called it.
    case noMatch(newProjectName: String?)

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .noProjects, .nothing: Copy.projectsSheetNoProjects(bundle: bundle, locale: locale)
        case .noMatch: Copy.projectsNothingMatches(bundle: bundle, locale: locale)
        }
    }

    public func line(mode: ProjectSheetMode, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .noProjects:
            mode.actsAtOnce ? Copy.projectsSheetNoProjectsLineSettings(bundle: bundle, locale: locale) : Copy.projectsSheetNoProjectsLineNewSession(bundle: bundle, locale: locale)
        case .nothing: Copy.projectsSheetNothingLine(bundle: bundle, locale: locale)
        case .noMatch: Copy.projectsSheetNoMatchLine(bundle: bundle, locale: locale)
        }
    }
}

/// Everything the sheet draws for a given mode, query, projects and repositories.
public struct ProjectSheetState: Equatable, Sendable {
    public let mode: ProjectSheetMode
    public let query: String
    public let sections: [ProjectSheetSection]
    /// The host's words when the person's repositories could not be listed, for an orange line above the results.
    public var notice: String?
    /// Whether the Scratch button is drawn (New session, on a host that offers it).
    public var offersScratch = false
    /// How many repositories there are in all while only the first few are listed: "Show all N repositories" follows them; nil when all are listed.
    public var allRepositoriesCount: Int?
    /// What to say instead of, or above, the list; nil when there is something to show, or it is not known yet that there is not.
    public var empty: ProjectSheetEmpty?

    /// The stop of "Show all N repositories" in `stops`.
    public static let showAllStop = "repos:all"

    /// All results in display order.
    public var items: [ProjectSheetResult] { sections.flatMap(\.items) }
    public var firstResult: ProjectSheetResult? { items.first }
    /// What ↑ and ↓ walk: the results, then "Show all" while it is there (the repositories are the last section).
    public var stops: [String] { items.map(\.id) + (allRepositoriesCount == nil ? [] : [Self.showAllStop]) }
    /// What is highlighted, so Return picks it, until the person moves: the draft's current folder while nothing is typed, else the first result.
    public var defaultResult: ProjectSheetResult? {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (typed.isEmpty ? items.first(where: \.isCurrent) : nil) ?? firstResult
    }
}

/// How many repositories are listed while nothing is typed.
private let firstRepositories = 4

/// Computes the sheet's sections and rows (docs/macos/projects.md): what a typed path or a pasted address answers, the projects that are not hidden of the host the sheet acts on
/// (`projects`) and of the `others` together, pinned first, then last active, then name, and the person's repositories that are not projects. `hostName` is the acting host's name when several are
/// listed (each project row then says its host). `current` is the draft's folder. `allRepositories` is true once "Show all" was chosen. `projectsKnown` is false until every listed host
/// has answered for its projects, and no empty state says there are none. `time` says how the last activity reads.
public func projectSheetState(
    mode: ProjectSheetMode,
    query: String,
    projects: [ProjectRow],
    github: ProjectSheetGithub? = nil,
    home: String,
    hostName: String? = nil,
    others: [ProjectSheetHost] = [],
    current: String? = nil,
    allRepositories: Bool = false,
    projectsKnown: Bool = true,
    offersScratch: Bool = false,
    now: Date = Date(),
    time: TimeFormat = .stored(),
    bundle: Bundle? = nil,
    locale: Locale = .current
) -> ProjectSheetState {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

    /// The row of a project of the host the sheet acts on, or of `other`.
    func existingResult(_ project: ProjectRow, detail: String, of other: ProjectSheetHost? = nil) -> ProjectSheetResult {
        let missing = project.status == .notFound
        let home = other?.home ?? home
        var result = ProjectSheetResult(
            id: "existing:\(project.path)",
            kind: .existingProject(project),
            title: project.name,
            detail: detail,
            actionTitle: missing ? Copy.projectsLocate(bundle: bundle, locale: locale) : Copy.projectsSheetUse(bundle: bundle, locale: locale),
            tile: project.tile
        )
        if let other { result = result.onHost(other.id) }
        result.hostName = other?.name ?? hostName
        result.isCurrent = mode == .newSession && other == nil && (current.map { isSameSheetFolder(project.path, $0, home: home) } ?? false)
        let path = abbreviatedSheetPath(project.path, home: home)
        // only what asks for the person is said, and the rest of the row stays quiet: a folder that is gone, else work that is not pushed
        if missing {
            result.attention = Copy.projectsSheetNotFound(bundle: bundle, locale: locale)
            result.status = Copy.projectsSheetFolderGone(path: path, bundle: bundle, locale: locale)
        } else {
            if project.unpushed { result.attention = Copy.projectsSheetNotPushed(bundle: bundle, locale: locale) }
            if mode.actsAtOnce {
                result.status = Copy.projectsSheetAlready(bundle: bundle, locale: locale)
            } else if let name = result.hostName {
                result.status = Copy.projectsSheetWorksOn(path: path, host: name, bundle: bundle, locale: locale)
            } else {
                result.status = Copy.projectsSheetWorksIn(path: path, bundle: bundle, locale: locale)
            }
        }
        return result
    }

    /// The row of a project in the list: where it is (`owner/repo` or "local", then its folder, so two projects with one name differ by it), and at the trailing side
    /// when a session last worked in it, when one did.
    func listedResult(_ project: ProjectRow, of other: ProjectSheetHost?) -> ProjectSheetResult {
        var result = existingResult(
            project,
            detail: Copy.projectsSheetProjectDetail(
                repo: project.repo ?? Copy.projectsSheetLocal(bundle: bundle, locale: locale), path: abbreviatedSheetPath(project.path, home: other?.home ?? home), bundle: bundle, locale: locale),
            of: other)
        result.trailing = project.lastActive.map { timeText($0, now: now, format: time, bundle: bundle) } ?? ""
        return result
    }

    /// The project whose `origin` is the repository `address` names, in any of its forms (`sameRepository`).
    func projectOfRepo(_ address: String) -> ProjectRow? { projects.first { $0.repo.map { sameRepository($0, address) } ?? false } }

    /// The result for a repository that is a project: its title, "Already a project" with its folder, and the action that uses it.
    func alreadyResult(_ project: ProjectRow) -> ProjectSheetResult {
        existingResult(project, detail: Copy.projectsSheetAlreadyAt(path: abbreviatedSheetPath(project.path, home: home), bundle: bundle, locale: locale))
    }

    /// The row of a repository to clone, or "Already a project" with its folder for one that is. `listed` is what the person's listing says of it, when it does.
    /// The row of a pasted repository (`typed`) has the accent action and says Private or Public, as far as GitHub said, for a repository that is not listed too.
    func repoResult(_ repo: String, listed: AvailableRepo?, typed: Bool = false) -> ProjectSheetResult? {
        guard let github else { return nil }
        if let existing = projectOfRepo(repo) { return alreadyResult(existing) }
        let key = repo.lowercased()
        let chosen = github.chosenParents[key]
        let parent = chosen ?? github.defaultParent
        let known = listed ?? github.found[key]
        var problem: String?
        if listed == nil {
            switch github.visibility[key] {
            case .notVisible: problem = repoNotVisibleLine(bundle: bundle, locale: locale)
            case .problem(let text): problem = text
            case .checking, .visible, nil: break
            }
        }
        let into = abbreviatedSheetPath(parent + "/" + repo, home: home)
        let line = mode.actsAtOnce ? Copy.projectsSheetClonesInto(path: into, bundle: bundle, locale: locale) : Copy.projectsSheetClonedInto(path: into, bundle: bundle, locale: locale)
        var result = ProjectSheetResult(
            id: "repo:\(key)",
            kind: .cloneRepo(repo: repo, parent: chosen),
            title: repo,
            detail: known?.about ?? "",
            actionTitle: typed ? mode.cloneActionTitle(bundle: bundle, locale: locale) : mode.repoActionTitle(bundle: bundle, locale: locale),
            tile: projectTile(name: repo.split(separator: "/").last.map(String.init) ?? repo, colorKey: repo),
            chip: known.flatMap { $0.isPrivate ? Copy.projectsSheetPrivate(bundle: bundle, locale: locale) : typed ? Copy.projectsSheetPublic(bundle: bundle, locale: locale) : nil },
            trailing: pushedLine(listed?.pushedAt, now: github.now, bundle: bundle, locale: locale),
            problem: problem,
            destination: ProjectSheetDestination(line: line, parent: parent, isChosen: chosen != nil, canChoose: mode.actsAtOnce),
            checking: listed == nil && github.visibility[key] == .checking
        )
        result.status = problem ?? line
        // with several hosts listed, which one would clone it
        result.hostName = hostName
        return result
    }

    var sections: [ProjectSheetSection] = []
    var allCount: Int?
    var empty: ProjectSheetEmpty?
    var notice: String?
    func typedSection(_ result: ProjectSheetResult) -> ProjectSheetSection {
        ProjectSheetSection(kind: .path, title: Copy.projectsSheetFromTyped(bundle: bundle, locale: locale), items: [result])
    }

    if let typedPath = expandedSheetPath(trimmed, home: home) {
        if let existing = projects.first(where: { isSameSheetFolder($0.path, typedPath, home: home) }) {
            sections.append(typedSection(alreadyResult(existing)))
        } else {
            let folderName = projectFolderName(typedPath)
            let displayName = folderName.isEmpty ? typedPath : folderName
            let path = abbreviatedSheetPath(typedPath, home: home)
            var result = ProjectSheetResult(
                id: "path:\(typedPath)",
                kind: .addPath(path: typedPath),
                title: displayName,
                detail: path,
                actionTitle: mode.addFolderActionTitle(bundle: bundle, locale: locale),
                tile: projectTile(name: displayName, colorKey: projectColorKey(typedPath))
            )
            if mode.actsAtOnce {
                result.status = Copy.projectsSheetAddsFolder(path: path, bundle: bundle, locale: locale)
            } else if let hostName {
                result.status = Copy.projectsSheetWorksOn(path: path, host: hostName, bundle: bundle, locale: locale)
            } else {
                result.status = Copy.projectsSheetWorksIn(path: path, bundle: bundle, locale: locale)
            }
            sections.append(typedSection(result))
        }
    } else {
        // the strip has the button; typing its name lists it too, so the keyboard reaches it. Only the start of the name finds it: a letter inside it would make Scratch the first result of a project's name
        let scratch = Copy.sessionScratch(bundle: bundle, locale: locale)
        if mode == .newSession, offersScratch, scratch.range(of: trimmed, options: [.anchored, .caseInsensitive, .diacriticInsensitive], locale: locale) != nil {
            var result = ProjectSheetResult(
                id: "scratch", kind: .scratch, title: scratch, detail: Copy.newSessionScratchNote(bundle: bundle, locale: locale),
                actionTitle: Copy.projectsSheetUse(bundle: bundle, locale: locale), tile: projectTile(name: scratch, colorKey: "scratch"))
            result.status = result.detail
            sections.append(typedSection(result))
        }
        // a pasted address of a repository that is a project: that project first, with its folder, and it is not listed again below
        let pasted = projectOfRepo(trimmed)
        if let pasted { sections.append(typedSection(alreadyResult(pasted))) }

        let hosts: [(other: ProjectSheetHost?, rows: [ProjectRow])] = [(nil, projects.filter { $0.path != pasted?.path })] + others.map { ($0, $0.projects) }
        let listed = hosts.flatMap { host in projectList(host.rows.filter { $0.hidden == false }, query: trimmed).map { (other: host.other, row: $0) } }
            .sorted { projectPrecedes($0.row, $1.row, order: ProjectSortKey.lastActive.order) }
        if listed.isEmpty == false {
            sections.append(ProjectSheetSection(kind: .projects, title: Copy.projectsSheetProjects(bundle: bundle, locale: locale), items: listed.map { listedResult($0.row, of: $0.other) }))
        }
        let hasProjects = pasted != nil || hosts.contains { $0.rows.contains { $0.hidden == false } }

        // a pasted GitHub address, or `owner/name`: the repository itself
        var reference = pasted?.repo?.lowercased()
        if pasted == nil, let github, let repo = repoReference(trimmed) {
            let known = github.repos.first { $0.name.lowercased() == repo.lowercased() }
            let name = known?.name ?? repo
            if let result = repoResult(name, listed: known, typed: true) {
                sections.append(typedSection(result))
                reference = name.lowercased()
            }
        }

        // the person's repositories that have `trimmed` in their name or description, other than the pasted one and those that are projects, hidden or not: a repository is shown once
        let matching = (github?.repos ?? []).filter {
            $0.name.lowercased() != reference && projectOfRepo($0.name) == nil
                && (trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(trimmed) || ($0.about?.localizedCaseInsensitiveContains(trimmed) ?? false))
        }
        let all = allRepositories || trimmed.isEmpty == false || (projectsKnown && hasProjects == false)
        let shown = all ? matching : Array(matching.prefix(firstRepositories))
        if shown.count < matching.count { allCount = matching.count }
        if shown.isEmpty == false {
            var section = ProjectSheetSection(kind: .repos, title: Copy.projectsGitHub(bundle: bundle, locale: locale), items: shown.compactMap { repoResult($0.name, listed: $0) })
            section.note = Copy.projectsSheetMostRecentlyPushed(bundle: bundle, locale: locale)
            sections.append(section)
        }
        notice = github?.listingProblem

        // nothing is said to be missing while it may still arrive
        let reading = github.map { $0.loading && $0.repos.isEmpty } ?? false
        if projectsKnown {
            if trimmed.isEmpty {
                if hasProjects == false { empty = sections.isEmpty && reading == false ? .nothing : .noProjects }
            } else if sections.isEmpty, github?.loading != true {
                empty = .noMatch(newProjectName: projectNameProblem(trimmed) == nil ? trimmed : nil)
            }
        }
    }

    var state = ProjectSheetState(mode: mode, query: query, sections: sections)
    state.notice = notice
    state.offersScratch = mode == .newSession && offersScratch
    state.allRepositoriesCount = allCount
    state.empty = empty
    return state
}

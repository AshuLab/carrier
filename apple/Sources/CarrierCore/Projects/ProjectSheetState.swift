import Foundation

/// Everything the sheet draws for a given mode, query, recent folders and projects.
public struct ProjectSheetState: Equatable, Sendable {
    public let mode: ProjectSheetMode
    public let query: String
    public let sections: [ProjectSheetSection]
    /// The host's words when the person's repositories could not be listed, for an orange line above the results.
    public var notice: String?

    /// The same state with the projects of other servers after its own sections.
    public func appending(_ more: [ProjectSheetSection]) -> ProjectSheetState {
        var state = ProjectSheetState(mode: mode, query: query, sections: sections + more)
        state.notice = notice
        return state
    }

    /// All results in display order (for keyboard navigation).
    public var items: [ProjectSheetResult] { sections.flatMap(\.items) }
    /// The first result, which Return activates when no later result was moved to.
    public var firstResult: ProjectSheetResult? { items.first }
}

/// Computes the sheet's sections and rows from `mode`, `query` and `projects` (docs/specs/one-clone-per-project.md, "The sheet that chooses where to work"):
/// the projects that are not hidden, then the person's repositories that are not projects, and no folder used lately. `time` says how the last activity reads.
/// New session's chooser lists Scratch before them all (`offersScratch`: the host the sheet acts on says it has scratch sessions), for an empty query or one that starts its name.
public func projectSheetState(
    mode: ProjectSheetMode,
    query: String,
    projects: [ProjectRow],
    github: ProjectSheetGithub? = nil,
    home: String,
    offersScratch: Bool = false,
    now: Date = Date(),
    time: TimeFormat = .stored(),
    bundle: Bundle? = nil,
    locale: Locale = .current
) -> ProjectSheetState {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

    func existingResult(_ project: ProjectRow, detail: String) -> ProjectSheetResult {
        let missing = project.status == .notFound
        var result = ProjectSheetResult(
            id: "existing:\(project.path)",
            kind: .existingProject(project),
            title: project.name,
            detail: detail,
            actionTitle: missing ? Copy.projectsLocate(bundle: bundle, locale: locale) : Copy.projectsSheetUse(bundle: bundle, locale: locale),
            tile: project.tile
        )
        // only what asks for the person is said, and the rest of the row stays quiet: a folder that is gone, else work that is not pushed
        if missing {
            result.attention = Copy.projectsSheetNotFound(bundle: bundle, locale: locale)
        } else if project.unpushed {
            result.attention = Copy.projectsSheetNotPushed(bundle: bundle, locale: locale)
        }
        return result
    }

    /// The row of a project in the list: where it is (`owner/repo` or "local", then its folder, so two projects with one name differ by it), and at the trailing side
    /// what it takes on disk and when a session last worked in it, as far as they are known.
    func listedResult(_ project: ProjectRow) -> ProjectSheetResult {
        var result = existingResult(
            project,
            detail: Copy.projectsSheetProjectDetail(
                repo: project.repo ?? Copy.projectsSheetLocal(bundle: bundle, locale: locale), path: abbreviatedSheetPath(project.path, home: home), bundle: bundle, locale: locale))
        result.trailing = [project.diskBytes.map(formatDiskSize), project.lastActive.map { timeText($0, now: now, format: time, bundle: bundle) }].compactMap { $0 }.joined(separator: " · ")
        return result
    }

    /// The project whose `origin` is the repository `address` names, in any of its forms (`sameRepository`).
    func projectOfRepo(_ address: String) -> ProjectRow? { projects.first { $0.repo.map { sameRepository($0, address) } ?? false } }

    /// The result for a repository that is a project: its title, "Already a project" with its folder, and the action that uses it.
    func alreadyResult(_ project: ProjectRow) -> ProjectSheetResult {
        existingResult(project, detail: Copy.projectsSheetAlreadyAt(path: abbreviatedSheetPath(project.path, home: home), bundle: bundle, locale: locale))
    }

    /// The row of a repository to clone, or "Already a project" with its folder for one that is. `listed` is what the person's listing says of it, when it does.
    /// The card of a pasted repository (`card`) has the accent action and says Private or Public, as far as GitHub said, for a repository that is not listed too.
    func repoResult(_ repo: String, listed: AvailableRepo?, card: Bool = false) -> ProjectSheetResult? {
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
        return ProjectSheetResult(
            id: "repo:\(key)",
            kind: .cloneRepo(repo: repo, parent: chosen),
            title: repo,
            detail: known?.about ?? "",
            actionTitle: card ? mode.cloneActionTitle(bundle: bundle, locale: locale) : mode.repoActionTitle(bundle: bundle, locale: locale),
            tile: projectTile(name: repo.split(separator: "/").last.map(String.init) ?? repo, colorKey: repo),
            chip: known.flatMap { $0.isPrivate ? Copy.projectsSheetPrivate(bundle: bundle, locale: locale) : card ? Copy.projectsSheetPublic(bundle: bundle, locale: locale) : nil },
            trailing: pushedLine(listed?.pushedAt, now: github.now, bundle: bundle, locale: locale),
            problem: problem,
            destination: ProjectSheetDestination(
                line: mode.actsAtOnce
                    ? Copy.projectsSheetClonesInto(path: abbreviatedSheetPath(parent + "/" + repo, home: home), bundle: bundle, locale: locale)
                    : Copy.projectsSheetClonedInto(path: abbreviatedSheetPath(parent + "/" + repo, home: home), bundle: bundle, locale: locale),
                parent: parent, isChosen: chosen != nil, canChoose: mode.actsAtOnce
            ),
            checking: listed == nil && github.visibility[key] == .checking
        )
    }

    /// The person's repositories that contain `needle` in their name or description, other than the one that was pasted (it is the first result) and those that
    /// are projects, hidden or not: a repository is shown once.
    func matchingRepos(_ needle: String, except pasted: String?) -> [ProjectSheetResult] {
        (github?.repos ?? []).filter {
            $0.name.lowercased() != pasted && projectOfRepo($0.name) == nil
                && (needle.isEmpty || $0.name.localizedCaseInsensitiveContains(needle) || ($0.about?.localizedCaseInsensitiveContains(needle) ?? false))
        }.compactMap { repoResult($0.name, listed: $0) }
    }

    var sections: [ProjectSheetSection] = []
    var notice: String?

    if let typedPath = expandedSheetPath(trimmed, home: home) {
        let pathResult: ProjectSheetResult
        if let existing = projects.first(where: { isSameSheetFolder($0.path, typedPath, home: home) }) {
            pathResult = alreadyResult(existing)
        } else {
            let folderName = projectFolderName(typedPath)
            let displayName = folderName.isEmpty ? typedPath : folderName
            pathResult = ProjectSheetResult(
                id: "path:\(typedPath)",
                kind: .addPath(path: typedPath),
                title: displayName,
                detail: abbreviatedSheetPath(typedPath, home: home),
                actionTitle: mode.addFolderActionTitle(bundle: bundle, locale: locale),
                tile: projectTile(name: displayName, colorKey: projectColorKey(typedPath))
            )
        }
        sections.append(ProjectSheetSection(id: "path", title: nil, items: [pathResult]))
    } else {
        if mode == .newSession, offersScratch {
            let title = Copy.sessionScratch(bundle: bundle, locale: locale)
            // only the start of its name finds it: a letter inside it would make Scratch the first result of a project's name
            if trimmed.isEmpty || title.range(of: trimmed, options: [.anchored, .caseInsensitive, .diacriticInsensitive], locale: locale) != nil {
                let scratch = ProjectSheetResult(
                    id: "scratch", kind: .scratch, title: title, detail: Copy.newSessionScratchNote(bundle: bundle, locale: locale),
                    actionTitle: Copy.projectsSheetUse(bundle: bundle, locale: locale), tile: projectTile(name: title, colorKey: "scratch"))
                sections.append(ProjectSheetSection(id: "scratch", title: nil, items: [scratch]))
            }
        }
        // a pasted address of a repository that is a project: that project first, with its folder, and it is not listed again below
        let pasted = projectOfRepo(trimmed)
        if let pasted { sections.append(ProjectSheetSection(id: "path", title: nil, items: [alreadyResult(pasted)])) }
        let shown = projects.filter { $0.hidden == false && $0.path != pasted?.path }
        let matchingProjects = trimmed.isEmpty ? shown : shown.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.path.localizedCaseInsensitiveContains(trimmed)
                || ($0.repo?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
        if matchingProjects.isEmpty == false {
            sections.append(ProjectSheetSection(id: "projects", title: Copy.projectsSheetProjects(bundle: bundle, locale: locale), items: matchingProjects.map(listedResult)))
        }

        // a pasted GitHub address, or `owner/name`: the repository itself first
        var reference = pasted?.repo?.lowercased()
        if pasted == nil, let github, let repo = repoReference(trimmed) {
            let listed = github.repos.first { $0.name.lowercased() == repo.lowercased() }
            let name = listed?.name ?? repo
            if let result = repoResult(name, listed: listed, card: true) {
                sections.append(ProjectSheetSection(id: "path", title: nil, items: [result]))
                reference = name.lowercased()
            }
        }

        let repos = matchingRepos(trimmed, except: reference)
        if repos.isEmpty == false {
            sections.append(ProjectSheetSection(id: "repos", title: Copy.projectsSheetYourRepositories(bundle: bundle, locale: locale), items: repos))
        }
        notice = github?.listingProblem
    }

    var state = ProjectSheetState(mode: mode, query: query, sections: sections)
    state.notice = notice
    return state
}

import Foundation

// The shared Add project / workspace sheet's pure model (docs/specs/projects.md, "Add project"):
// one function of the mode, the query, the projects and what is known of GitHub.

/// How the shared sheet acts: in Settings a choice acts at once; in New session it only fills the plan, and nothing is cloned or written until the
/// first message is sent (docs/adr/0018).
public enum ProjectSheetMode: Equatable, Sendable {
    case settings
    case newSession

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .settings: Copy.projectsSheetTitleSettings(bundle: bundle, locale: locale)
        case .newSession: Copy.projectsSheetTitleNewSession(bundle: bundle, locale: locale)
        }
    }

    /// What the field at the head of the list says: the sheet has no title on screen, so it starts with it.
    public func fieldPlaceholder(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .settings: Copy.projectsSheetPlaceholderSettings(bundle: bundle, locale: locale)
        case .newSession: Copy.projectsSheetPlaceholderNewSession(bundle: bundle, locale: locale)
        }
    }

    /// Whether a choice acts at once (Settings) or only fills the plan (New session).
    public var actsAtOnce: Bool { self == .settings }

    public func folderActionTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        actsAtOnce ? Copy.projectsSheetAdd(bundle: bundle, locale: locale) : Copy.projectsSheetUse(bundle: bundle, locale: locale)
    }

    /// The action of the row of a typed folder that is not a project.
    public func addFolderActionTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        actsAtOnce ? Copy.projectsSheetAddAsProject(bundle: bundle, locale: locale) : Copy.projectsSheetUseThisFolder(bundle: bundle, locale: locale)
    }

    /// The action of the row of a pasted repository that is not a project.
    public func cloneActionTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        actsAtOnce ? Copy.projectsSheetCloneAndAdd(bundle: bundle, locale: locale) : Copy.projectsSheetCloneAndUse(bundle: bundle, locale: locale)
    }

    /// The quiet action of a repository's row in the list.
    public func repoActionTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        actsAtOnce ? Copy.projectsSheetClone(bundle: bundle, locale: locale) : Copy.projectsSheetUse(bundle: bundle, locale: locale)
    }

    public func openPanelPrompt(bundle: Bundle? = nil, locale: Locale = .current) -> String { folderActionTitle(bundle: bundle, locale: locale) }

    public func openPanelMessage(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        actsAtOnce ? Copy.projectsSheetPanelSettings(bundle: bundle, locale: locale) : Copy.projectsSheetPanelNewSession(bundle: bundle, locale: locale)
    }
}

/// One row of the shared sheet.
public struct ProjectSheetResult: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A typed path (`~` or `/`) that is not yet a project.
        case addPath(path: String)
        /// A typed path (or listed project) that is already a project.
        case existingProject(ProjectRow)
        /// A GitHub repository to clone: `owner/name`, and the parent folder chosen for this clone only (nil: the projects folder, which the host knows).
        case cloneRepo(repo: String, parent: String?)
        /// Scratch (docs/adr/sessions/0105), a new empty folder that is no project: listed in New session when what is typed starts its name.
        case scratch

        /// Whether the result is a GitHub repository (its detail is a description, not a path).
        public var isRepository: Bool {
            if case .cloneRepo = self { return true }
            return false
        }

        /// Whether the result's detail is a path, which is drawn in monospace and cut in the middle; a repository's and Scratch's are words.
        public var detailIsPath: Bool {
            switch self {
            case .addPath, .existingProject: true
            case .cloneRepo, .scratch: false
            }
        }
    }

    public private(set) var id: String
    /// The id of the server whose project this is, when it is not the one the sheet acts on; nil for that one.
    public private(set) var host: String?
    /// The name of the server of a project, or of the one that would clone a repository, said on its row when the sheet lists several; nil when it lists one.
    public var hostName: String?
    /// Whether this is the folder the draft is in now (New session only).
    public var isCurrent = false
    /// What choosing the row does, in words, for the line at the foot of the sheet; what is wrong when it cannot be chosen or its folder is gone.
    public var status = ""
    public let kind: Kind
    public let title: String
    public var detail: String
    public var actionTitle: String
    public let tile: ProjectTile
    /// "Private" or "Public", on a repository whose visibility is known.
    public var chip: String?
    /// What asks for the person, in the words of the orange chip: "Not found" on a project whose folder is gone, "Work not pushed" on one with a worktree whose work is not
    /// pushed; nil when nothing does, which is most rows.
    public var attention: String?
    /// The quiet text at the trailing side: for a repository when it was last pushed ("pushed 3 d ago"), for a project when a session last worked in it; empty when nothing is known.
    public var trailing: String = ""
    /// What is wrong with the result, in the words to show in orange; the result then cannot be acted on.
    public var problem: String?
    /// Where a clone goes, for a repository to clone.
    public var destination: ProjectSheetDestination?
    /// Whether GitHub is still being asked whether the login can see this pasted repository; its row then shows a small spinner.
    public var checking = false

    public var isEnabled: Bool { problem == nil }

    /// The repository whose clone the person may put elsewhere with Change…, and the folder it would go in: one with nothing wrong with it, where the sheet offers it (Add project).
    public var movableClone: (repo: String, parent: String)? {
        guard case .cloneRepo(let repo, _) = kind, problem == nil, let destination, destination.canChoose else { return nil }
        return (repo, destination.parent)
    }

    /// What a row says aloud: the title, Current, its host, its chip, what is wrong or else the detail, what asks for the person and the quiet text at the end
    /// (the row's action word is its hint, `actionTitle`).
    public func accessibilityLabel(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let current = isCurrent ? Copy.projectsSheetCurrent(bundle: bundle, locale: locale) : nil
        let said: [String?] = problem.map { [title, chip, $0] } ?? [title, current, hostName, chip, detail, attention, trailing]
        return said.compactMap { $0 }.filter { $0.isEmpty == false }.joined(separator: ", ")
    }

    /// The same result as a row of another server: its id says which, so two servers with a folder of the same path are two rows.
    public func onHost(_ host: String) -> ProjectSheetResult {
        var copy = self
        copy.id = host + "|" + id
        copy.host = host
        return copy
    }

    /// Whether the result is a project whose folder is gone: its tile is grey and its action is Locate…, which points it at another folder.
    public var isMissing: Bool {
        if case .existingProject(let row) = kind { return row.status == .notFound }
        return false
    }

    public var path: String {
        switch kind {
        case .addPath(let path): path
        case .existingProject(let row): row.path
        case .cloneRepo(let repo, _): repo
        case .scratch: ""
        }
    }
}

/// Where a repository to clone will be made: the line under it, and whether the person chose a folder for this clone.
public struct ProjectSheetDestination: Equatable, Sendable {
    /// "Clones into ~/Carrier/projects/owner/name" in Settings; "Cloned into ~/Carrier/projects/owner/name when you send the first message" in New session.
    public let line: String
    /// The folder the clone goes in, before `<owner>/<name>`.
    public let parent: String
    /// True when the person chose `parent` for this clone with Choose…; false when it is the default.
    public let isChosen: Bool
    /// Whether Choose… is offered: not in New session, where the host clones into the projects folder when the message is sent.
    public var canChoose = true
}

/// How far the check that the person's login can see a pasted repository got.
public enum RepoCheck: Equatable, Sendable {
    case checking
    case visible
    /// GitHub has no such repository for this login.
    case notVisible
    /// The check could not be made (`gh` missing or signed out, no network); the host's own words.
    case problem(String)
}

/// What the sheet says in orange for a repository the login cannot see.
public func repoNotVisibleLine(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.projectsRepoNotVisible(bundle: bundle, locale: locale) }

/// Whether a host refusal of `repoBranches` says the repository is not there for this login.
public func isRepoNotVisible(_ refusal: Refusal) -> Bool { refusal.has("github.repoNotFound") }

/// What the sheet knows of GitHub: the person's repositories as the host listed them, what was checked of a pasted one, and where a clone goes.
public struct ProjectSheetGithub: Equatable, Sendable {
    public var repos: [AvailableRepo] = []
    /// Whether the listing is being read: until it ends, no empty state says there are no repositories.
    public var loading = false
    /// The host's own words when the listing could not be read (`gh` missing or signed out, no network); shown in orange.
    public var listingProblem: String?
    /// The projects folder: where a clone goes unless the person chose another for it.
    public var defaultParent: String
    /// The folder chosen with Choose… for one clone, by lower-case `owner/name`.
    public var chosenParents: [String: String] = [:]
    /// What was found out about the repositories that are not in `repos`, by lower-case `owner/name`.
    public var visibility: [String: RepoCheck] = [:]
    /// What GitHub says of a pasted repository that is not in `repos` (private or public, its description), by lower-case `owner/name`, once it was looked up.
    public var found: [String: AvailableRepo] = [:]
    public var now: Date = Date()

    public init(defaultParent: String) { self.defaultParent = defaultParent }

    /// Chooses the folder one clone goes in with Change…: the projects folder, `defaultParent`, stays as it is and so does every other clone.
    public mutating func choose(parent: String, for repo: String) { chosenParents[repo.lowercased()] = parent }
}

/// A named section of the sheet's list.
public struct ProjectSheetSection: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Hashable, Sendable {
        /// What a typed path, a pasted address or Scratch's name answers.
        case path
        /// The projects of every listed host together.
        case projects
        /// The person's repositories.
        case repos
    }

    public let kind: Kind
    public var id: Kind { kind }
    public let title: String
    /// The quiet words at the trailing side of the title.
    public var note: String?
    public let items: [ProjectSheetResult]
}

/// `path` against the host's `home` (what `~` means on the host, empty when it is not known yet): `~` and `~/…` expanded, `.` and `..` tidied, a trailing slash dropped. Nothing is read from a disk:
/// the host resolves symlinks when it is asked, so two spellings of one folder that differ by a symlink are not told apart here. A `~user` path, a relative one and a `~` with no home stay as written.
private func hostPath(_ raw: String, home: String) -> String {
    let expanded: String
    if raw == "~", home.isEmpty == false {
        expanded = home
    } else if raw.hasPrefix("~/"), home.isEmpty == false {
        expanded = home + String(raw.dropFirst())
    } else {
        expanded = raw
    }
    guard expanded.hasPrefix("/") else { return expanded }
    return URL(fileURLWithPath: expanded).standardized.path
}

/// A project's folder as it is asked of the host and keyed in the figures it answers: `~` expanded against the host's `home`, tidied; a path that is neither absolute nor `~` stays as written.
public func hostFolder(_ path: String, home: String) -> String { hostPath(path, home: home) }

/// Expands a query starting with `~` or `/` against the host's `home` into a standardized path; nil when the query is not a path.
public func expandedSheetPath(_ raw: String, home: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasPrefix("/") || trimmed.hasPrefix("~") else { return nil }
    return hostPath(trimmed, home: home)
}

/// Abbreviates `path` with `~` when inside the host's `home`; with no `home` known the path stays as it is.
public func abbreviatedSheetPath(_ path: String, home: String) -> String {
    guard home.isEmpty == false else { return path }
    if path == home { return "~" }
    if path.hasPrefix(home + "/") { return "~" + String(path.dropFirst(home.count)) }
    return path
}

/// Whether two paths refer to the same folder on the host, expanding `~` against its `home` (see `hostPath`: no symlinks are resolved).
public func isSameSheetFolder(_ a: String, _ b: String, home: String) -> Bool { hostPath(a, home: home) == hostPath(b, home: home) }

/// The sheet's New project… form (docs/specs/projects.md, Scope 5): a name, and where it is made: `<parent>/local/<name>`, with the projects folder as the
/// parent unless the person chose another for this one project.
public struct NewProjectForm: Equatable, Sendable {
    public var name = ""
    /// The folder chosen with Choose… for this project only; nil keeps `defaultParent`.
    public var chosenParent: String?
    /// The projects folder.
    public let defaultParent: String

    public init(defaultParent: String) { self.defaultParent = defaultParent }

    public var parent: String { chosenParent ?? defaultParent }
    /// Where the project is made; `<name>` stands for the name until one is typed.
    public var folder: String { parent + "/local/" + (name.isEmpty ? "<name>" : name) }
    public func destinationLine(home: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.projectsNewCreates(path: abbreviatedSheetPath(folder, home: home), bundle: bundle, locale: locale)
    }

    /// Why Create cannot go ahead, in the words to show in orange: the name is not a plain folder name (the host's pattern), or something is already at its folder
    /// (`check` says what the host's listing found). nil while nothing is typed and when the name can be used; the host checks both again.
    public func problem(check: NewProjectNameCheck, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        guard name.isEmpty == false else { return nil }
        if let refusal = projectNameProblem(name) { return refusal.shown(bundle: bundle, locale: locale) }
        return check == .taken ? Copy.projectsNewNameTaken(name: name, bundle: bundle, locale: locale) : nil
    }

    /// Whether Create can go: a usable name, and the host's listing is not still being asked. A listing the host could not give (`unknown`) does not hold it back: the host refuses a name that is taken.
    public func canCreate(check: NewProjectNameCheck) -> Bool { name.isEmpty == false && check != .checking && problem(check: check) == nil }
}

/// What the host's listing of the folder a new project goes in said of the name typed: not asked yet, being asked, a folder or project already at it, free, or the host could not say.
public enum NewProjectNameCheck: Equatable, Sendable {
    case idle, checking, taken, free, unknown
}

/// Whether the listing of a folder has `name`, compared without regard to case (the disk may not tell them apart).
public func nameIsTaken(_ name: String, in listing: DirectoryListing) -> Bool {
    listing.entries.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
}

/// What dropping one or more paths onto the sheet in Settings did.
public enum ProjectDropOutcome: Equatable, Sendable {
    /// One folder was added or already existed: close the sheet and open its page.
    case open(String)
    /// Multiple folders were added without refusal: close the sheet and show the list.
    case addedMultiple
    /// One or more items were refused (with the reason in words); keep the sheet open.
    case refused(String)
}

/// Adds each unique dropped path through `addFolder`, returning whether to open, close, or show a refusal.
@MainActor
public func applyDroppedProjectPaths(
    _ paths: [String], home: String, bundle: Bundle? = nil, locale: Locale = .current, addFolder: (String) async -> (outcome: ProjectAdd?, error: String?)
) async -> ProjectDropOutcome {
    var unique: [String] = []
    for path in paths {
        guard unique.contains(where: { isSameSheetFolder($0, path, home: home) }) == false else { continue }
        unique.append(path)
    }
    guard unique.isEmpty == false else { return .refused(Copy.projectsDropNothing(bundle: bundle, locale: locale)) }

    var addedPaths: [String] = []
    var refusals: [(path: String, reason: String)] = []
    for path in unique {
        let result = await addFolder(path)
        switch result.outcome {
        case .added(let p), .existing(let p):
            addedPaths.append(p)
        case nil:
            refusals.append((path, result.error ?? Copy.projectsDropCannotAdd(bundle: bundle, locale: locale)))
        }
    }

    if refusals.isEmpty == false {
        let message: String
        if unique.count == 1 {
            message = refusals[0].reason
        } else {
            message = refusals.map { "\((($0.path as NSString).lastPathComponent)): \($0.reason)" }.joined(separator: "\n")
        }
        return .refused(message)
    }

    if addedPaths.count == 1 { return .open(addedPaths[0]) }
    return .addedMultiple
}

/// What the sheet says when the sessions service is not running: the words of the refusal the app makes itself, in the language of `bundle` and `locale`.
public func hostNotRunningWords(bundle: Bundle? = nil, locale: Locale = .current) -> String { Refusal.hostNotRunning.shown(bundle: bundle, locale: locale) }

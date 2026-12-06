import Foundation

// The folder browser of the shared sheet (docs/specs/projects.md, "Open a folder"): the pure model of what it shows and how a key or a click moves it. It reads the host's disk
// through `listDirectory` (HostBrowse.swift), never this Mac's, so it is the same for a local and a remote server. `FolderBrowserModel` loads the listings.

/// One part of the path in the row of crumbs; it goes to `path` when clicked.
public struct FolderCrumb: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// `/`, the first crumb of a folder outside the home.
        case root
        /// `~`, the first crumb of a folder inside the home.
        case home
        case folder
    }
    public let kind: Kind
    /// What is drawn: `/`, `~` or the folder's name.
    public let title: String
    /// The absolute path this crumb goes to.
    public let path: String
    /// The last one: the folder being shown.
    public let isCurrent: Bool
    public var id: String { path }
}

/// The path split into crumbs: the part inside `home` collapses to `~`, any other path starts at `/`; each crumb carries the absolute path it goes to. A path that is not absolute has none.
public func folderCrumbs(of path: String, home: String) -> [FolderCrumb] {
    guard path.hasPrefix("/") else { return [] }
    let parts = path.split(separator: "/").map(String.init)
    let homeParts = home.split(separator: "/").map(String.init)
    var crumbs: [(kind: FolderCrumb.Kind, title: String, path: String)] = []
    var used = 0
    if home.hasPrefix("/"), homeParts.isEmpty == false, parts.starts(with: homeParts) {
        crumbs.append((.home, "~", "/" + homeParts.joined(separator: "/")))
        used = homeParts.count
    } else {
        crumbs.append((.root, "/", "/"))
    }
    for index in used..<parts.count { crumbs.append((.folder, parts[index], "/" + parts[0...index].joined(separator: "/"))) }
    return crumbs.enumerated().map { FolderCrumb(kind: $1.kind, title: $1.title, path: $1.path, isCurrent: $0 == crumbs.count - 1) }
}

/// The folder above `path` with no disk read; nil at the root and for a path that is not absolute.
public func folderParent(of path: String) -> String? {
    let parts = path.split(separator: "/")
    guard path.hasPrefix("/"), parts.isEmpty == false else { return nil }
    return parts.count == 1 ? "/" : "/" + parts.dropLast().joined(separator: "/")
}

/// A place the browser jumps to from its row of crumbs.
public struct FolderShortcut: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case home, projects
    }
    public let kind: Kind
    public let title: String
    public let path: String
    /// Whether the folder being shown is this one already.
    public let isCurrent: Bool
    public var id: String { path }
}

/// A key the browser answers.
public enum FolderBrowserKey: Equatable, Sendable {
    case up, down
    /// Return or →: opens the highlighted folder.
    case enter
    /// ←: goes to the enclosing folder.
    case left
    /// ⌘↑: the same.
    case parent
    case escape
}

/// What a key asks the browser's owner to do.
public enum FolderBrowserStep: Equatable, Sendable {
    /// Nothing more than the state changed (or nothing at all).
    case stay
    /// Show this folder (load it).
    case open(String)
    case cancel
}

/// What the browser shows of one folder of the host: the crumbs, the folders (the hidden ones only when asked), which is highlighted and which "Use this folder" would choose. A value:
/// every move is a mutation of it, and a new folder is a new value.
public struct FolderBrowserState: Equatable, Sendable {
    public let listing: DirectoryListing
    /// What `~` means on the host (empty when it has not said).
    public let home: String
    /// The host's projects folder (empty when it has not said).
    public let projectsPath: String
    public private(set) var showHidden: Bool
    /// The folder inside this one the person chose by clicking it or moving to it; nil while none is, and then this folder is the one chosen.
    public private(set) var selected: String?

    /// `selecting` is the folder to choose at once (the one the person just came up from); it is ignored when it is not listed or is hidden and the hidden ones are off.
    public init(listing: DirectoryListing, home: String, projectsPath: String, showHidden: Bool = false, selecting: String? = nil) {
        self.listing = listing
        self.home = home
        self.projectsPath = projectsPath
        self.showHidden = showHidden
        selected = nil
        if let selecting { select(selecting) }
    }

    /// The folder being shown, as the host resolved it.
    public var path: String { listing.path }
    public var crumbs: [FolderCrumb] { folderCrumbs(of: listing.path, home: home) }

    /// The folders to draw, in the host's order.
    public var entries: [DirectoryEntry] { showHidden ? listing.entries : listing.entries.filter { $0.hidden == false } }
    /// How many folders the toggle keeps out of sight.
    public var hiddenCount: Int { listing.entries.filter(\.hidden).count }

    /// The row drawn highlighted, and the one Return opens: the chosen one, else the first.
    public var highlighted: String? { selected ?? entries.first?.path }
    /// What "Use this folder" chooses: the folder inside this one that was chosen, else this one.
    public var chosenPath: String { selected ?? listing.path }
    /// Where the person goes with ←, ⌘↑ and Up; nil at the root.
    public var parentPath: String? { listing.parent }

    /// Home and the projects folder, the places most worth jumping to; the projects folder is not offered when it is the home or the host has not said where it is.
    public func shortcuts(bundle: Bundle? = nil, locale: Locale = .current) -> [FolderShortcut] {
        var found: [FolderShortcut] = []
        if home.isEmpty == false { found.append(FolderShortcut(kind: .home, title: Copy.projectsBrowseHome(bundle: bundle, locale: locale), path: home, isCurrent: listing.path == home)) }
        if projectsPath.isEmpty == false, projectsPath != home {
            found.append(FolderShortcut(kind: .projects, title: Copy.projectsBrowseProjects(bundle: bundle, locale: locale), path: projectsPath, isCurrent: listing.path == projectsPath))
        }
        return found
    }

    /// The line under the list when the host cut it short.
    public func truncatedNote(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        listing.truncated ? Copy.projectsBrowseTruncated(count: listing.entries.count, bundle: bundle, locale: locale) : nil
    }

    /// What an empty list says: that the folder has none, or that only hidden ones are in it.
    public func emptyLine(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        guard entries.isEmpty else { return nil }
        return hiddenCount == 0 ? Copy.projectsBrowseEmpty(bundle: bundle, locale: locale) : Copy.projectsBrowseOnlyHidden(count: hiddenCount, bundle: bundle, locale: locale)
    }

    /// Chooses the listed folder `path`; a path that is not shown is ignored.
    public mutating func select(_ path: String) {
        if entries.contains(where: { $0.path == path }) { selected = path }
    }

    /// Shows or hides the hidden folders; a hidden folder that was chosen is no longer.
    public mutating func setShowHidden(_ show: Bool) {
        showHidden = show
        if let selected, entries.contains(where: { $0.path == selected }) == false { self.selected = nil }
    }

    /// Answers a key: ↑ and ↓ move the choice (from the highlighted row, never past either end), Return and → open the highlighted folder, ← and ⌘↑ go up, Escape cancels.
    public mutating func press(_ key: FolderBrowserKey) -> FolderBrowserStep {
        switch key {
        case .up, .down:
            let shown = entries
            guard shown.isEmpty == false else { return .stay }
            let at = highlighted.flatMap { path in shown.firstIndex { $0.path == path } } ?? 0
            selected = shown[min(max(at + (key == .down ? 1 : -1), 0), shown.count - 1)].path
            return .stay
        case .enter:
            return highlighted.map(FolderBrowserStep.open) ?? .stay
        case .left, .parent:
            return parentPath.map(FolderBrowserStep.open) ?? .stay
        case .escape:
            return .cancel
        }
    }
}

/// What the browser says when a folder could not be listed, in the language of `bundle` and `locale`: the words of the host's refusal (`folder.missing`, `folder.notDirectory`,
/// `folder.unreadable`, `folder.notAbsolute`), that the host is older than the app and has to be restarted, or that it did not answer.
public func folderBrowserFailure(_ error: Error, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard case ControlError.remote(let refusal) = error else { return Refusal.hostNotAnswering.shown(bundle: bundle, locale: locale) }
    if refusal.isHostLacking("listDirectory") || refusal.isHostLacking("hostInfo") { return Refusal.projectsNeedNewerHost.shown(bundle: bundle, locale: locale) }
    return refusal.shown(bundle: bundle, locale: locale)
}

/// Whether a failure is the host saying that the folder is not there (so the folder above may be).
func folderBrowserFolderIsMissing(_ error: Error) -> Bool {
    if case ControlError.remote(let refusal) = error { return refusal.has("folder.missing") }
    return false
}

/// What the browser is for: which words it uses, and whether the folder it would choose is allowed.
public enum FolderBrowserPurpose: Equatable, Sendable {
    /// Open a folder… of the sheet: a project to add (Settings) or the folder to work in (New session).
    case openFolder(ProjectSheetMode)
    /// Choose… for the folder one clone of `repo` goes in.
    case cloneParent(repo: String)
    /// Choose… for the folder a new project is made in.
    case newProjectParent
    /// Locate… for the new place of the project called `name`, whose folder is gone.
    case locateProject(name: String)

    /// The line under the title.
    public func message(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .openFolder(let mode): mode.openPanelMessage(bundle: bundle, locale: locale)
        case .cloneParent(let repo): Copy.projectsCloneIntoMessage(repo: repo, bundle: bundle, locale: locale)
        case .newProjectParent: Copy.projectsNewPanelMessage(bundle: bundle, locale: locale)
        case .locateProject(let name): Copy.projectsLocateMessage(name: name, bundle: bundle, locale: locale)
        }
    }

    /// The accent button.
    public func primaryTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .openFolder(let mode): mode.addFolderActionTitle(bundle: bundle, locale: locale)
        case .cloneParent, .newProjectParent: Copy.projectsSheetUseThisFolder(bundle: bundle, locale: locale)
        case .locateProject: Copy.projectsLocatePrompt(bundle: bundle, locale: locale)
        }
    }

    /// Why `path` cannot be chosen, in words; nil when it can. A folder a clone or a new project goes in cannot be inside Carrier's own folders of the host (the host refuses it too);
    /// a folder to open is any, and the host judges it when it is added.
    public func refusal(of path: String, carrierFolder: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch self {
        case .openFolder, .locateProject: nil
        case .cloneParent, .newProjectParent: projectsFolderRefusal(path, carrierFolder: carrierFolder)?.shown(bundle: bundle, locale: locale)
        }
    }
}

extension ServerChoice {
    /// The server's name as the app says it: This Mac for the local one, the name the person gave a remote one.
    public func displayName(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .thisMac: Copy.serversThisMac(bundle: bundle, locale: locale)
        case .remote(let record): record.name
        }
    }
}

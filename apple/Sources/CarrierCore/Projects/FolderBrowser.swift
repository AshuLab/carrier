import Foundation

// The folder browser of the shared sheet (docs/specs/projects.md, "Open a folder"): a tree of the host's folders that opens in place, drawn by the file tree of the Files panel. These are
// its pure rules; `FolderBrowserModel` loads the listings and holds what the person chose. It reads the host's disk through `listDirectory` (HostBrowse.swift), never this Mac's, so it is
// the same for a local and a remote server. Every path is absolute, so a row's name is its last part.

/// A place the browser jumps to from above the tree.
public struct FolderShortcut: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The host's home, the folder that holds most of the person's projects, and the host's projects folder.
        case home, frequent, projects
    }
    public let kind: Kind
    public let title: String
    public let path: String
    /// Whether it is the folder chosen already.
    public let isCurrent: Bool
    public var id: String { path }
}

/// The folder above `path` with no disk read; nil at the root and for a path that is not absolute.
func folderParent(of path: String) -> String? {
    let parts = path.split(separator: "/")
    guard path.hasPrefix("/"), parts.isEmpty == false else { return nil }
    return parts.count == 1 ? "/" : "/" + parts.dropLast().joined(separator: "/")
}

/// Whether `path` is `folder` or somewhere under it, as written.
func isFolder(_ path: String, inside folder: String) -> Bool {
    path == folder || path.hasPrefix(folder == "/" ? folder : folder + "/")
}

/// The folder that holds most of `projects` directly; a tie goes to the one nearest the root.
func folderHoldingMost(_ projects: [String]) -> String? {
    let counts = Dictionary(projects.compactMap { folderParent(of: $0).map { ($0, 1) } }, uniquingKeysWith: +)
    func depth(_ path: String) -> Int { path.split(separator: "/").count }
    return counts.max { ($0.value, depth($1.key), $1.key) < ($1.value, depth($0.key), $0.key) }?.key
}

/// What the tree and the filter are made from: the folders read so far and which of them show.
struct FolderTree {
    var root: String
    var listings: [String: DirectoryListing] = [:]
    /// The folders the host could not list, with its words.
    var failures: [String: String] = [:]
    var expanded: Set<String> = []
    var showHidden = false
    /// Hidden folders that show anyway: they are on the way to a folder the person went to.
    var revealed: Set<String> = []

    func shown(in listing: DirectoryListing) -> [DirectoryEntry] {
        listing.entries.filter { showHidden || $0.hidden == false || revealed.contains($0.path) }
    }

    /// The rows under the root, each with what `detail` says after its name (and to VoiceOver, when that is other words): an expanded folder on its way has a `loading` row, one that could not be read has none, and a listing the host cut short ends in a `cut` row.
    func rows(detail: (DirectoryEntry) -> (shown: String, spoken: String?)?) -> [FileTreeRow] {
        var rows: [FileTreeRow] = []
        func add(_ folder: String, depth: Int) {
            guard let listing = listings[folder] else {
                if failures[folder] == nil { rows.append(FileTreeRow(path: folder, depth: depth, kind: .loading)) }
                return
            }
            for entry in shown(in: listing) {
                let open = expanded.contains(entry.path)
                let said = detail(entry)
                rows.append(FileTreeRow(path: entry.path, depth: depth, kind: .folder(open: open), ignored: entry.hidden, detail: said?.shown, spokenDetail: said?.spoken))
                if open { add(entry.path, depth: depth + 1) }
            }
            if listing.truncated { rows.append(FileTreeRow(path: folder, depth: depth, kind: .cut(shown: listing.entries.count))) }
        }
        if listings[root] != nil { add(root, depth: 0) }
        return rows
    }

    /// The folders already read under the root whose name matches `query`, as a flat list, the best first, each with the folder it is in. Nothing is asked of the host.
    func matches(_ query: String, home: String) -> [FileTreeRow] {
        var found: [(entry: DirectoryEntry, score: Int)] = []
        func add(_ folder: String) {
            guard let listing = listings[folder] else { return }
            for entry in shown(in: listing) {
                if let score = paletteScore(query: query, in: [entry.name]) { found.append((entry, score)) }
                add(entry.path)
            }
        }
        add(root)
        func rank(_ one: (entry: DirectoryEntry, score: Int)) -> (Int, Int, Int, String) {
            (-one.score, one.entry.path.split(separator: "/").count, one.entry.name.count, one.entry.path)
        }
        return found.sorted { rank($0) < rank($1) }.map { entry, _ in
            FileTreeRow(path: entry.path, depth: 0, kind: .folder(open: false), ignored: entry.hidden, detail: folderParent(of: entry.path).map { abbreviatedSheetPath($0, home: home) })
        }
    }
}

/// What the browser says when a folder could not be listed, in the language of `bundle` and `locale`: the words of the host's refusal (`folder.missing`, `folder.notDirectory`,
/// `folder.unreadable`, `folder.notAbsolute`), or that it did not answer.
public func folderBrowserFailure(_ error: Error, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard case ControlError.remote(let refusal) = error else { return Refusal.hostNotAnswering.shown(bundle: bundle, locale: locale) }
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
    /// Change… for the folder the clones and new projects of a host go in.
    case projectsFolder

    /// What the filter at the head of the browser's screen says: the screen has no title on screen, so it starts with what is being chosen.
    public func placeholder(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if case .openFolder = self { return Copy.projectsOpenFolderPlaceholder(bundle: bundle, locale: locale) }
        return message(bundle: bundle, locale: locale)
    }

    /// The title of the browser's screen, which VoiceOver reads.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if case .openFolder = self { return Copy.projectsOpenFolderTitle(bundle: bundle, locale: locale) }
        return message(bundle: bundle, locale: locale)
    }

    /// What is being chosen, in a sentence: the title of the screen, except for a folder to open, and what a folder panel says.
    public func message(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .openFolder(let mode): mode.openPanelMessage(bundle: bundle, locale: locale)
        case .cloneParent(let repo): Copy.projectsCloneIntoMessage(repo: repo, bundle: bundle, locale: locale)
        case .newProjectParent: Copy.projectsNewPanelMessage(bundle: bundle, locale: locale)
        case .locateProject(let name): Copy.projectsLocateMessage(name: name, bundle: bundle, locale: locale)
        case .projectsFolder: Copy.projectsClonesGoTo(bundle: bundle, locale: locale)
        }
    }

    /// The accent button, which names the chosen folder.
    public func primaryTitle(folder: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .openFolder(let mode) where mode.actsAtOnce: Copy.projectsBrowseAdd(name: folder, bundle: bundle, locale: locale)
        case .openFolder, .cloneParent, .newProjectParent, .projectsFolder: Copy.projectsBrowseUse(name: folder, bundle: bundle, locale: locale)
        case .locateProject: Copy.projectsLocatePrompt(bundle: bundle, locale: locale)
        }
    }

    /// Why `path` cannot be chosen, in words; nil when it can. A folder a clone or a new project goes in cannot be inside Carrier's own folders of the host (the host refuses it too);
    /// a folder to open is any, and the host judges it when it is added.
    public func refusal(of path: String, carrierFolder: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch self {
        case .openFolder, .locateProject: nil
        case .cloneParent, .newProjectParent, .projectsFolder: projectsFolderRefusal(path, carrierFolder: carrierFolder)?.shown(bundle: bundle, locale: locale)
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

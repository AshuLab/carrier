import Foundation
import Observation

/// The folder browser: one tree under `root` (the host's home unless the folder to show is outside it), read a folder at a time as it is opened. `selected` is the row drawn highlighted,
/// the folder chosen and the one the accent button names; it is a row of the tree, or the root itself, which has no row. An answer that arrives after the person moved on changes no
/// choice and no root, so a slow host never puts back what was left.
@MainActor @Observable public final class FolderBrowserModel {
    /// The folder chosen; what the tree highlights.
    public private(set) var selected: String
    /// The text of the filter field: a name narrows the list to the folders already read; a path (`~/…`, `/…`) that exists is shown in the tree and chosen.
    public var filter = "" {
        didSet { if filter != oldValue { filterChanged(from: oldValue) } }
    }
    private(set) var tree: FolderTree
    /// The filter holds a path that has not been shown yet (not there, or not read): `selected` is still what was chosen before, so nothing is chosen until it is, or the person picks a row.
    private var unresolved = false
    /// A jump to another folder (a shortcut, the enclosing folder) is being read: a row above the tree says so and nothing is chosen until it arrives or the person picks a row.
    private var jumping = false
    /// The typed path the host could not read, with its words; `retry` asks for it again.
    private var unread: (path: String, words: String)?
    /// Until the first folder to show has been read.
    private var opening = true

    @ObservationIgnored private let host: SessionsHost
    @ObservationIgnored let home: String
    @ObservationIgnored private let projectsPath: String
    @ObservationIgnored private let projects: Set<String>
    @ObservationIgnored private let frequent: String?
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale
    @ObservationIgnored private var latest = 0
    @ObservationIgnored private var typed: Task<Void, Never>?

    /// `start` is the folder being replaced (a clone's or a new project's parent); with none the browser opens at the folder that holds most of `projects` (their absolute paths), else
    /// at the home. `home` and `projectsPath` are the host's, as `ProjectsModel` has them.
    public init(host: SessionsHost, start: String? = nil, home: String, projectsPath: String, projects: [String] = [], bundle: Bundle? = nil, locale: Locale = .current) {
        self.host = host
        self.home = home
        self.projectsPath = projectsPath
        self.projects = Set(projects)
        frequent = folderHoldingMost(projects)
        self.bundle = bundle
        self.locale = locale
        let base = home.isEmpty ? "~" : home
        selected = start.flatMap { $0.isEmpty ? nil : hostFolder($0, home: home) } ?? frequent ?? base
        tree = FolderTree(root: base)
    }

    // MARK: What is drawn

    /// The filter as a name to look for; nil when it is empty or a path.
    private var query: String? { folderQuery(filter) }
    private func folderQuery(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || expandedSheetPath(trimmed, home: home) != nil ? nil : trimmed
    }

    /// Whether the rows are the flat matches of a name; with none of them, the view says nothing matches.
    public var filtering: Bool { opening == false && query != nil }

    public var rows: [FileTreeRow] {
        jumping ? [FileTreeRow(path: "", depth: 0, kind: .loading)] + readRows : readRows
    }

    /// The rows of what has been read, whatever is being read now.
    private var readRows: [FileTreeRow] {
        if opening { return [FileTreeRow(path: tree.root, depth: 0, kind: .loading)] }
        if let query { return tree.matches(query, home: home) }
        return tree.rows(detail: detail)
    }

    /// What a folder's row says after its name (and to VoiceOver, when that is other words): that it is a project of the server, else that it is a git repository.
    func detail(of entry: DirectoryEntry) -> (shown: String, spoken: String?)? {
        if projects.contains(entry.path) { return (Copy.projectsBrowseProject(bundle: bundle, locale: locale), nil) }
        return entry.git ? (Copy.projectsBrowseGit(bundle: bundle, locale: locale), Copy.projectsBrowseGitLabel(bundle: bundle, locale: locale)) : nil
    }

    /// The folder the accent button and Return choose; nil while the first folder or another one jumped to is read, when the host could not read the selected one, when a filter matches nothing
    /// and while a typed path is not the selection.
    public var chosen: String? {
        guard opening == false, jumping == false, unresolved == false, tree.failures[selected] == nil, filtering == false || rows.contains(where: { $0.path == selected }) else { return nil }
        return selected
    }

    /// The name the accent button says.
    public var chosenName: String {
        selected == home ? Copy.projectsBrowseHome(bundle: bundle, locale: locale) : (selected as NSString).lastPathComponent
    }

    /// The host's words for what could not be read, a typed path or else the selected folder; `retry` asks again.
    public var problem: String? { jumping ? nil : unread?.words ?? tree.failures[selected] }

    /// What an empty tree says: that the root has no folders, or that only hidden ones are in it.
    public var emptyLine: String? {
        guard opening == false, query == nil, let listing = tree.listings[tree.root], rows.isEmpty else { return nil }
        let hidden = listing.entries.filter(\.hidden).count
        return hidden == 0 ? Copy.projectsBrowseEmpty(bundle: bundle, locale: locale) : Copy.projectsBrowseOnlyHidden(count: hidden, bundle: bundle, locale: locale)
    }

    public var showHidden: Bool { tree.showHidden }
    public var canGoUp: Bool { opening == false && folderParent(of: tree.root) != nil }

    /// Home, the folder that holds most projects and the host's projects folder, without repeats.
    public var shortcuts: [FolderShortcut] {
        let places: [(FolderShortcut.Kind, String?, String)] = [
            (.home, home, Copy.projectsBrowseHome(bundle: bundle, locale: locale)),
            (.frequent, frequent, ((frequent ?? "") as NSString).lastPathComponent),
            (.projects, projectsPath, Copy.projectsBrowseProjects(bundle: bundle, locale: locale)),
        ]
        var seen: Set<String> = [""]
        return places.compactMap { kind, path, title in
            guard let path, seen.insert(path).inserted else { return nil }
            return FolderShortcut(kind: kind, title: title, path: path, isCurrent: filtering == false && opening == false && jumping == false && selected == path)
        }
    }

    // MARK: What the person does

    /// Reads the first folder to show; a folder that is gone gives the nearest one above it that is there.
    public func start() async {
        if opening { await reveal(selected, orNearest: true) }
    }

    /// Shows and chooses `path` (a shortcut).
    public func go(to path: String) async {
        filter = ""
        await reveal(path, orNearest: true)
    }

    /// Moves the root to the folder above it; the choice stays.
    public func up() async {
        guard canGoUp, let parent = folderParent(of: tree.root) else { return }
        filter = ""
        let mine = supersede()
        jumping = true
        let left = tree.root
        do {
            let listing = try await read(parent)
            guard mine == latest else { return }
            if let entry = listing.entries.first(where: { $0.path == left }) {
                tree.expanded.insert(left)
                if entry.hidden { tree.revealed.insert(left) }
            } else {
                selected = parent
            }
        } catch {
            guard mine == latest else { return }
            tree.failures[parent] = words(error)
            selected = parent
        }
        (tree.root, jumping) = (parent, false)
    }

    /// A click on a row chooses it and opens or closes it; on a row of the filter it shows the folder in the tree.
    public func click(_ row: FileTreeRow) async {
        guard row.selectable else { return }
        selected = row.path
        await toggle(row.path)
    }

    /// A key of the tree (`fileTreeStep`). Return is not one of them: the view chooses with `chosen`.
    public func press(_ key: FileTreeKey) async {
        switch fileTreeStep(key, rows: rows, selected: selected) {
        case .select(let path):
            supersede()
            (selected, unresolved) = (path, false)
        case .toggle(let path): await toggle(path)
        case .stay: break
        }
    }

    public func toggleHidden() {
        tree.showHidden.toggle()
        if tree.showHidden == false { tree.revealed = [] }
        guard opening == false else { return }
        let shown = Set(readRows.map(\.path))
        if filtering {
            if shown.contains(selected) == false, let first = readRows.first { selected = first.path }
        } else {
            while selected != tree.root, shown.contains(selected) == false { selected = folderParent(of: selected) ?? tree.root }
        }
    }

    /// Asks the host again for what it could not read.
    public func retry() async {
        if let unread { await reveal(unread.path, orNearest: false) } else { await load(selected) }
    }

    /// Waits for the path typed last in the filter to be shown, or found not to be there.
    public func settled() async { await typed?.value }

    // MARK: Reading

    /// Something newer than what is being read: its answer changes no choice, and what was said of it is dropped. Returns the mark of the new one.
    @discardableResult private func supersede() -> Int {
        latest += 1
        (jumping, unread) = (false, nil)
        return latest
    }

    private func toggle(_ path: String) async {
        supersede()
        unresolved = false
        if filtering {
            // found by name: its folders were all read, so it shows in the tree at once
            selected = path
            filter = ""
            tree.expanded.insert(path)
        } else if tree.expanded.remove(path) != nil {
            return
        } else {
            tree.expanded.insert(path)
        }
        await load(path)
    }

    private func filterChanged(from old: String) {
        let path = expandedSheetPath(filter, home: home)
        unresolved = path != nil
        guard opening == false else { return }
        supersede()
        // leaving the flat list, the folders above the choice open so it is still seen
        if folderQuery(old) != nil, query == nil {
            var above = folderParent(of: selected)
            while let folder = above, folder != tree.root, isFolder(folder, inside: tree.root) {
                tree.expanded.insert(folder)
                above = folderParent(of: folder)
            }
        }
        if let path {
            typed = Task { await reveal(path, orNearest: false) }
        } else if filtering, let first = rows.first {
            selected = first.path
        }
    }

    /// Reads the folders down to `target`, then opens them and chooses it, all at once. With `orNearest` a folder that is not there gives the nearest one above; without, nothing changes.
    private func reveal(_ target: String, orNearest: Bool) async {
        let mine = supersede()
        // the first folder has its own loading row, and a typed path leaves the tree as it is until it is there
        if orNearest, opening == false { jumping = true }
        let base = home.isEmpty ? "~" : home
        var top = isFolder(target, inside: base) ? base : folderParent(of: target) ?? "/"
        let first: DirectoryListing
        while true {
            do {
                first = try await read(top)
                break
            } catch {
                guard mine == latest else { return }
                guard orNearest else { return keepUnread(target, error) }
                if folderBrowserFolderIsMissing(error), let above = folderParent(of: top) {
                    top = above
                    continue
                }
                tree.failures[top] = words(error)
                (tree.root, selected, opening, jumping) = (top, top, false, false)
                return
            }
        }
        var at = first.path
        var chain: [String] = [], hidden: [String] = []
        for name in target.dropFirst(top.count).split(separator: "/").map(String.init) {
            let listing: DirectoryListing
            do {
                listing = try await read(at)
            } catch {
                guard mine == latest else { return }
                guard orNearest else { return keepUnread(target, error) }
                tree.failures[at] = words(error)
                break
            }
            // the host's disk may not tell capitals apart
            let entry = listing.entries.first { $0.name == name } ?? listing.entries.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            guard let entry else {
                if orNearest { break }
                return
            }
            at = entry.path
            chain.append(at)
            if entry.hidden { hidden.append(at) }
        }
        guard mine == latest else { return }
        let wasOpening = opening
        tree.root = first.path
        tree.expanded.formUnion(chain)
        tree.revealed.formUnion(hidden)
        (selected, opening, jumping) = (at, false, false)
        // only a typed path asks for itself or nothing
        if orNearest == false { unresolved = false }
        // what was typed while the first folder was read
        if wasOpening, filter.isEmpty == false { filterChanged(from: "") }
        if at != tree.root, tree.failures[at] == nil { await load(at) }
    }

    /// A typed path that is not there is just not there yet; any other failure to read it is said, with a way to ask again.
    private func keepUnread(_ path: String, _ error: Error) {
        if folderBrowserFolderIsMissing(error) == false { unread = (path, words(error)) }
    }

    /// Reads a folder once, and keeps the host's words when it cannot.
    func load(_ path: String) async {
        tree.failures[path] = nil
        do { _ = try await read(path) } catch { tree.failures[path] = words(error) }
    }

    private func read(_ path: String) async throws -> DirectoryListing {
        if let kept = tree.listings[path] { return kept }
        let listing = try await host.listDirectory(path)
        // also under the path the host resolved it to, which is the one its entries are under
        tree.listings[path] = listing
        tree.listings[listing.path] = listing
        tree.failures[path] = nil
        return listing
    }

    private func words(_ error: Error) -> String { folderBrowserFailure(error, bundle: bundle, locale: locale) }
}

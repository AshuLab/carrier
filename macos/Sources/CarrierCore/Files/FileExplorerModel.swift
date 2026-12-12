import Foundation
import Observation

// The file explorer of one session (docs/specs/file-explorer.md): whether its panel is open, the folders read from the session's host and what is expanded.
// It never reads the disk. What is read again keeps what it showed.

/// Why the panel cannot show what was asked, as a kind the view tells apart and, where the host said it, its words.
public enum FilesProblem: Equatable, Sendable {
    case folderGone, hostDown
    /// The host does not know the explorer's requests.
    case olderHost
    case refused(String)
    case failed(String)
    /// What changed could not be read; the folder may be.
    case changesFailed(String)

    /// What a failed read says. `atRoot`: it was the session's folder itself that was asked.
    public static func reading(_ error: Error, atRoot: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> FilesProblem {
        if case ControlError.badLine = error { return .failed(Refusal.hostNotUnderstood.shown(bundle: bundle, locale: locale)) }
        guard case ControlError.remote(let refusal) = error else { return .hostDown }
        if refusal.has("request.invalid") { return .olderHost }
        if refusal.has(Refusal.hostNotAnswering.code ?? "") { return .hostDown }
        if atRoot, refusal.has("folder.missing") { return .folderGone }
        let words = refusal.shown(bundle: bundle, locale: locale)
        if refusal.has("files.changesFailed") { return .changesFailed(words) }
        return ["request.internal", "folder.unreadable", "files.unreadable", "files.diffFailed"].contains(where: refusal.has) ? .failed(words) : .refused(words)
    }
}

/// The line of the open file that a link asked for.
public struct LineFocus: Equatable, Sendable {
    public let line: Int
    /// Moves with each link that asks, so a line asked twice is shown twice.
    public let count: Int

    public init(line: Int, count: Int) { (self.line, self.count) = (line, count) }
}

/// What the panel draws under its header.
public enum FilesContent: Equatable, Sendable {
    case loading
    /// Nothing to show but the problem.
    case problem(FilesProblem)
    case empty
    /// Every entry of the folder is a generated one.
    case allGenerated
    /// Only the changed files were asked for, and they are on their way or there are none.
    case loadingChanges
    case noChanges
    /// The tree, under the problem of the last read when there is one.
    case tree
}

@MainActor @Observable public final class FileExplorerModel {
    public var isOpen = false { didSet { remember() } }
    public private(set) var root: SessionRoot?
    public private(set) var folders: [String: SessionFolder] = [:]
    public private(set) var expanded: Set<String> = [] { didSet { remember() } }
    public private(set) var problem: FilesProblem?
    public private(set) var showGenerated = false
    /// What differs from when the session began; nil while it is not read, or not tracked.
    public private(set) var changes: SessionChanges?
    /// The filter: only the changed files.
    public var changedOnly = false
    public var selected: String?
    /// The file the preview shows, what the host said of it and, for one that is text, its rows.
    public private(set) var openFile: String? { didSet { remember() } }
    public private(set) var file: SessionFile?
    public private(set) var lines: [CodeLine] = []
    /// Why the last read of the file failed; what was read stays.
    public private(set) var fileProblem: FilesProblem?
    /// The tab the person chose for the open file; nil is the file, or the changes of one that was deleted (`shownTab`).
    public var tab: FilePreviewTab? { didSet { remember() } }
    /// What the host said of how the open file differs, and why a read of it failed (`FileExplorerModel+Diff.swift`).
    public internal(set) var diff = FileDiffState()
    /// The line a link took the open file to, with a count that moves each time a link asks, so the same line asked again is shown again.
    public private(set) var focus: LineFocus? { didSet { remember() } }
    /// The width the person dragged the panel to; nil leaves it to `explorerWidth`.
    public var width: Double? { didSet { remember() } }
    /// The panel fills the detail, over the conversation. Not remembered: it is how the person looks at it now.
    public var isFilled = false
    /// The names the conversation holds that this session's host has.
    @ObservationIgnored public let links: FileLinks

    /// Whether the person asked for the open file, a probable secret; asked again for the next one.
    @ObservationIgnored private var secretAsked = false
    /// The generated folders a link led into: their branch is in the tree though the filter hides the rest.
    @ObservationIgnored private var reached: Set<String> = []
    @ObservationIgnored let hosts: SessionHosts
    @ObservationIgnored let key: SessionKey
    /// Where the record of this session is kept, and what it holds now; `discard` stops it for a session that was deleted.
    @ObservationIgnored private let memory: OptionsMemory
    @ObservationIgnored private var kept: ExplorerMemory
    @ObservationIgnored private var remembers = true

    /// The explorer as it was left (`ExplorerMemory`): the folders and the file are read again when the panel opens.
    public init(hosts: @escaping SessionHosts, key: SessionKey, memory: OptionsMemory = .none) {
        (self.hosts, self.key, self.memory) = (hosts, key, memory)
        links = FileLinks(hosts: hosts, key: key)
        let left = memory.loadExplorer(key)
        kept = left
        isOpen = left.isOpen
        expanded = Set(left.expanded)
        openFile = left.file
        selected = left.file
        tab = left.tab
        focus = left.line.map { LineFocus(line: $0, count: 1) }
        width = left.width
    }

    private func remember() {
        guard remembers else { return }
        let now = ExplorerMemory(isOpen: isOpen, file: openFile, line: focus?.line, tab: tab, width: width, expanded: expanded.sorted())
        guard now != kept else { return }
        kept = now
        memory.saveExplorer(key, now)
    }

    /// The session was deleted: nothing it does from here on is kept.
    func discard() { remembers = false }

    /// What can be done with the open file when it is not drawn.
    public var waysOut: FileWaysOut {
        guard let openFile, let file, let root else { return FileWaysOut() }
        return fileWaysOut(file.state, path: openFile, root: root.path, host: key.host)
    }

    public var rows: [FileTreeRow] {
        if showsChanged { return changes.map(changedFileRows) ?? [] }
        return fileTreeRows(folders: folders, expanded: expanded, changes: changes?.files ?? [])
    }

    private var showsChanged: Bool { changedOnly && root?.tracked == true }

    public var content: FilesContent {
        if showsChanged {
            guard let changes else { return problem.map(FilesContent.problem) ?? .loadingChanges }
            if changes.files.isEmpty { return problem.map(FilesContent.problem) ?? .noChanges }
            return .tree
        }
        guard let listing = folders[""] else { return problem.map(FilesContent.problem) ?? .loading }
        if listing.entries.isEmpty {
            // a problem is alone, never beside an empty state
            if let problem { return .problem(problem) }
            return listing.hidden > 0 ? .allGenerated : .empty
        }
        return .tree
    }

    /// Reads the root, every expanded folder and the open file: when the panel opens, and again to see whether the host is back.
    public func load() async {
        guard let host = hosts(key) else {
            problem = .hostDown
            return
        }
        do {
            root = try await host.sessionRoot(key.id)
        } catch {
            fail(FilesProblem.reading(error, atRoot: true))
            return
        }
        problem = nil
        // sorted: a folder before what it holds
        for path in [""] + expanded.sorted() where path.isEmpty || expanded.contains(path) { await read(path) }
        await readChanges()
        await readFile()
        await readDiff()
    }

    /// Opens or closes a folder; an opened one is read each time, keeping what it showed.
    public func toggle(_ path: String) async {
        problem = nil
        if expanded.remove(path) != nil { return }
        expanded.insert(path)
        await read(path)
        // a session nothing was said in has no state to count from until its first message
        if root?.tracked == false, let now = try? await hosts(self.key)?.sessionRoot(self.key.id) { root = now }
        await readChanges()
    }

    public func setShowGenerated(_ on: Bool) async {
        guard on != showGenerated else { return }
        showGenerated = on
        await load()
    }

    /// A row chosen by a click or by Return: a folder opens or closes, a file goes to the preview, and an app's bundle does both.
    public func pick(_ row: FileTreeRow) async {
        guard row.selectable else { return }
        selected = row.path
        guard case .folder = row.kind else { return await open(row.path) }
        await toggle(row.path)
        if ["app", "pkg", "mpkg"].contains((row.path as NSString).pathExtension.lowercased()) { await open(row.path) }
    }

    /// Reads a file into the preview; the one it already shows is read again, keeping what it showed.
    public func open(_ path: String) async {
        if path != openFile {
            // someone reading the changes of one file goes on reading those of the next
            let kept = tab == .changes ? tab : nil
            closeFile()
            (openFile, tab) = (path, kept)
        }
        await readFile()
        await readDiff()
    }

    public func closeFile() {
        (openFile, file, lines, fileProblem, secretAsked, focus, tab, diff) = (nil, nil, [], nil, false, nil, nil, FileDiffState())
    }

    /// A link of the conversation: opens the panel, expands the tree to the file or folder, a generated folder on the way included, and opens a file at its line.
    public func reveal(_ path: String, line: Int? = nil, folder: Bool = false) async {
        (isOpen, changedOnly, problem) = (true, false, nil)
        let names = path.split(separator: "/").map(String.init)
        var holder = ""
        var shown = true
        for name in folder ? names : names.dropLast() {
            let dir = holder.isEmpty ? name : holder + "/" + name
            if folders[holder] == nil { await read(holder) }
            guard let listing = folders[holder] else {
                shown = false
                break
            }
            if listing.entries.contains(where: { $0.name == name }) == false, showGenerated == false, listing.hidden > 0 {
                reached.insert(dir)
                await read(holder)
            }
            expanded.insert(dir)
            await read(dir)
            // a folder that is not there takes its row out of the tree; the file is asked for all the same, and the preview says why it is not drawn
            guard folders[dir] != nil else {
                shown = false
                break
            }
            holder = dir
        }
        if shown { selected = path }
        guard folder == false else { return }
        if path != openFile {
            closeFile()
            openFile = path
        }
        focus = line.map { LineFocus(line: $0, count: (focus?.count ?? 0) + 1) }
        await readFile()
    }

    /// The person asked for the probable secret that is open.
    public func showSecret() async {
        (file, secretAsked) = (nil, true)
        await readFile()
    }

    public func press(_ key: FileTreeKey) async {
        if key == .activate, let row = rows.first(where: { $0.selectable && $0.path == selected }) { return await pick(row) }
        switch fileTreeStep(key, rows: rows, selected: selected) {
        case .select(let path): selected = path
        case .toggle(let path): await toggle(path)
        case .stay: break
        }
    }

    private func readChanges() async {
        guard root?.tracked == true else {
            changes = nil
            return
        }
        guard let host = hosts(key) else { return }  // the folder's own read says the host is down
        do {
            changes = try await host.sessionChanges(key.id)
        } catch {
            problem = FilesProblem.reading(error, atRoot: false)
        }
    }

    private func read(_ path: String) async {
        guard let host = hosts(key) else {
            problem = .hostDown
            return
        }
        let generated = showGenerated
        do {
            var listing = try await host.sessionFolder(key.id, path: path, generated: generated)
            if generated == false, listing.hidden > 0 { listing = await including(reachedIn: path, listing, host: host) }
            // the switch moved meanwhile: its own read says what the folder holds
            if generated == showGenerated { folders[path] = listing }
        } catch {
            let problem = FilesProblem.reading(error, atRoot: path.isEmpty)
            if path.isEmpty { return fail(problem) }
            // a folder that could not be read is not left open with rows on their way
            if folders[path] == nil || problem != .hostDown { expanded.remove(path) }
            // one that is gone takes its row with it: what holds it is read again
            if case .refused = problem, isMissing(error) {
                folders[path] = nil
                await read((path as NSString).deletingLastPathComponent)
            } else {
                self.problem = problem
            }
        }
    }

    /// The generated folders of `path` that a link led into, which the host left out, put in their place among the entries.
    private func including(reachedIn path: String, _ listing: SessionFolder, host: SessionsHost) async -> SessionFolder {
        let wanted = Set(reached.compactMap { dir -> String? in
            let parts = dir.split(separator: "/").map(String.init)
            return parts.dropLast().joined(separator: "/") == path ? parts.last : nil
        })
        guard wanted.isEmpty == false, let all = try? await host.sessionFolder(key.id, path: path, generated: true) else { return listing }
        let shown = Set(listing.entries.map(\.name))
        let extra = all.entries.filter { wanted.contains($0.name) && shown.contains($0.name) == false }
        guard extra.isEmpty == false else { return listing }
        // the host's order: what opens first, then by name without regard to case
        let entries = (listing.entries + extra).sorted { ($0.opens ? 0 : 1, $0.name.lowercased(), $0.name) < ($1.opens ? 0 : 1, $1.name.lowercased(), $1.name) }
        return SessionFolder(entries: entries, truncated: listing.truncated, hidden: listing.hidden - extra.count)
    }

    private func readFile() async {
        guard let path = openFile else { return }
        guard let host = hosts(key) else {
            fileProblem = .hostDown
            return
        }
        let secret = secretAsked
        do {
            let read = try await host.sessionFile(key.id, path: path, secret: secret)
            var made = lines
            if read.rev == nil || read.rev != file?.rev {
                // a megabyte of code takes a moment to colour, away from the interface
                made = if let text = read.text { await Task.detached { codeLines(text, path: path) }.value } else { [] }
            }
            // another file was picked meanwhile: its own read says what it holds
            guard path == openFile, secret == secretAsked else { return }
            (file, lines, fileProblem) = (read, made, nil)
        } catch {
            guard path == openFile, secret == secretAsked else { return }
            fileProblem = FilesProblem.reading(error, atRoot: false)
        }
    }

    private func isMissing(_ error: Error) -> Bool {
        guard case ControlError.remote(let refusal) = error else { return false }
        return refusal.has("folder.missing") || refusal.has("folder.notDirectory")
    }

    private func fail(_ problem: FilesProblem) {
        self.problem = problem
        // nothing of a folder that is gone is kept
        if problem == .folderGone {
            (root, folders, changes) = (nil, [:], nil)
            closeFile()
        }
    }
}

/// The explorer of each session, made the first time it is asked for and kept while the app runs.
@MainActor public final class FileExplorers {
    private let hosts: SessionHosts
    private let memory: OptionsMemory
    private var models: [SessionKey: FileExplorerModel] = [:]

    public init(memory: OptionsMemory = .none, hosts: @escaping SessionHosts) { (self.memory, self.hosts) = (memory, hosts) }

    public func model(for key: SessionKey) -> FileExplorerModel {
        if let known = models[key] { return known }
        let made = FileExplorerModel(hosts: hosts, key: key, memory: memory)
        models[key] = made
        return made
    }

    /// The session left the list, archived or deleted: its model goes, and a deleted one is not kept again (the record is removed by `OptionsMemory.forget`).
    public func forget(_ key: SessionKey) {
        models[key]?.discard()
        models[key] = nil
    }
}

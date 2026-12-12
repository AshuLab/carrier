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
    public var isOpen = false
    public private(set) var root: SessionRoot?
    public private(set) var folders: [String: SessionFolder] = [:]
    public private(set) var expanded: Set<String> = []
    public private(set) var problem: FilesProblem?
    public private(set) var showGenerated = false
    /// What differs from when the session began; nil while it is not read, or not tracked.
    public private(set) var changes: SessionChanges?
    /// The filter: only the changed files.
    public var changedOnly = false
    public var selected: String?
    /// The file the preview shows, what the host said of it and, for one that is text, its rows.
    public private(set) var openFile: String?
    public private(set) var file: SessionFile?
    public private(set) var lines: [CodeLine] = []
    /// Why the last read of the file failed; what was read stays.
    public private(set) var fileProblem: FilesProblem?
    /// The tab the person chose for the open file; nil is the file, or the changes of one that was deleted (`shownTab`).
    public var tab: FilePreviewTab?
    /// What the host said of how the open file differs, and why a read of it failed (`FileExplorerModel+Diff.swift`).
    public internal(set) var diff = FileDiffState()

    /// Whether the person asked for the open file, a probable secret; asked again for the next one.
    @ObservationIgnored private var secretAsked = false
    @ObservationIgnored let hosts: SessionHosts
    @ObservationIgnored let key: SessionKey

    public init(hosts: @escaping SessionHosts, key: SessionKey) { (self.hosts, self.key) = (hosts, key) }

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
        (openFile, file, lines, fileProblem, secretAsked, tab, diff) = (nil, nil, [], nil, false, nil, FileDiffState())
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
            let listing = try await host.sessionFolder(key.id, path: path, generated: generated)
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
    private var models: [SessionKey: FileExplorerModel] = [:]

    public init(hosts: @escaping SessionHosts) { self.hosts = hosts }

    public func model(for key: SessionKey) -> FileExplorerModel {
        if let known = models[key] { return known }
        let made = FileExplorerModel(hosts: hosts, key: key)
        models[key] = made
        return made
    }

    public func forget(_ key: SessionKey) { models[key] = nil }
}

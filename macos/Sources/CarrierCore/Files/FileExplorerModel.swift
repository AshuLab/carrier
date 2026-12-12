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
        return ["request.internal", "folder.unreadable", "files.unreadable"].contains(where: refusal.has) ? .failed(words) : .refused(words)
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

/// What the preview draws when the open item is a folder.
public enum FolderPreview: Equatable, Sendable {
    case loading
    case listing(SessionFolder)
    /// The folder is not there any more.
    case missing
    case problem(FilesProblem)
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
    /// The picture of the open file when it is an image the Mac can decode.
    public private(set) var image: FileImage?
    /// The open item is a folder, whose entries the preview lists.
    public private(set) var previewsFolder = false
    /// The open folder was asked for and is not there.
    @ObservationIgnored private var folderGone = false
    /// A Markdown file is shown as its text, not drawn.
    public var showsSource = false

    /// Whether the person asked for the open file, a probable secret; asked again for the next one.
    @ObservationIgnored private var secretAsked = false
    @ObservationIgnored private let hosts: SessionHosts
    @ObservationIgnored private let key: SessionKey

    public init(hosts: @escaping SessionHosts, key: SessionKey) { (self.hosts, self.key) = (hosts, key) }

    /// What can be done with the open file when it is not drawn.
    public var waysOut: FileWaysOut {
        guard let openFile, let file, let root else { return FileWaysOut() }
        return fileWaysOut(file.state, path: openFile, root: root.path, host: key.host)
    }

    /// The open folder as the preview draws it; nil when the open item is not a folder.
    public var folderPreview: FolderPreview? {
        guard previewsFolder, let openFile else { return nil }
        if let listing = folders[openFile] { return .listing(listing) }
        if let fileProblem { return .problem(fileProblem) }
        return folderGone ? .missing : .loading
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
        await readFolderPreview()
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
        if ["app", "pkg", "mpkg"].contains((row.path as NSString).pathExtension.lowercased()) {
            await toggle(row.path)
            return await open(row.path)
        }
        // the entries show at once, and the folder opens or closes in the tree
        show(folder: row.path)
        await toggle(row.path)
        await readFolderPreview()
    }

    /// A folder chosen from a crumb or from a folder's list: it opens in the tree, with the folders above it, and its entries show in the preview.
    public func goToFolder(_ path: String) async {
        show(folder: path)
        await expandAncestors(of: path)
        if path.isEmpty == false, expanded.contains(path) == false {
            expanded.insert(path)
            await read(path)
        }
        selected = path.isEmpty ? nil : path
        await readFolderPreview()
    }

    /// An entry of the folder the preview lists: a folder opens in the tree and a file in the preview.
    public func open(_ entry: SessionEntry, in folder: String) async {
        let path = folder.isEmpty ? entry.name : folder + "/" + entry.name
        guard entry.opens == false else { return await goToFolder(path) }
        await expandAncestors(of: path)
        selected = path
        await open(path)
    }

    /// Reads a file into the preview; the one it already shows is read again, keeping what it showed.
    public func open(_ path: String) async {
        if path != openFile || previewsFolder {
            closeFile()
            openFile = path
        }
        await readFile()
    }

    public func closeFile() {
        (openFile, file, lines, fileProblem, secretAsked) = (nil, nil, [], nil, false)
        (image, previewsFolder, folderGone, showsSource) = (nil, false, false, false)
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

    /// Makes the folder the open item; what it lists is read next.
    private func show(folder path: String) {
        if path != openFile || previewsFolder == false {
            closeFile()
            openFile = path
            previewsFolder = true
        }
    }

    /// Opens, in the tree, each folder above `path`, so the row is there to see.
    private func expandAncestors(of path: String) async {
        var above: [String] = []
        var folder = (path as NSString).deletingLastPathComponent
        while folder.isEmpty == false {
            above.insert(folder, at: 0)
            folder = (folder as NSString).deletingLastPathComponent
        }
        for folder in above where expanded.contains(folder) == false {
            expanded.insert(folder)
            await read(folder)
        }
    }

    /// Reads the folder the preview lists, unless the tree just did. A folder that could not be read closes the preview: the panel says why over the tree.
    private func readFolderPreview() async {
        guard previewsFolder, let path = openFile else { return }
        if folders[path] == nil || expanded.contains(path) == false { await read(path) }
        guard path == openFile, previewsFolder else { return }
        if folders[path] != nil {
            (fileProblem, folderGone) = (nil, false)
        } else if problem == .hostDown {
            fileProblem = .hostDown
        } else if problem != nil {
            closeFile()
        } else {
            folderGone = true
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
        guard let path = openFile, previewsFolder == false else { return }
        guard let host = hosts(key) else {
            fileProblem = .hostDown
            return
        }
        let secret = secretAsked
        do {
            var read = try await host.sessionFile(key.id, path: path, secret: secret)
            var made = lines
            var picture = image
            if read.rev == nil || read.rev != file?.rev {
                // a megabyte of code takes a moment to colour, and a picture to decode, away from the interface
                made = if let text = read.text { await Task.detached { codeLines(text, path: path) }.value } else { [] }
                picture = read.state == .image ? await Task.detached { [read] in fileImage(read) }.value : nil
            }
            // another file was picked meanwhile: its own read says what it holds
            guard path == openFile, secret == secretAsked else { return }
            if read.state == .image {
                // bytes that are not a picture are a binary file; a picture keeps its bytes in `image`, not twice
                read = picture == nil ? SessionFile(state: .binary, size: read.size) : SessionFile(state: .image, rev: read.rev, size: read.size, mime: read.mime)
            }
            (file, lines, image, fileProblem) = (read, made, picture, nil)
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

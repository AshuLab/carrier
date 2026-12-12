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

    /// What a failed read says. `atRoot`: it was the session's folder itself that was asked.
    public static func reading(_ error: Error, atRoot: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> FilesProblem {
        if case ControlError.badLine = error { return .failed(Refusal.hostNotUnderstood.shown(bundle: bundle, locale: locale)) }
        guard case ControlError.remote(let refusal) = error else { return .hostDown }
        if refusal.has("request.invalid") { return .olderHost }
        if refusal.has(Refusal.hostNotAnswering.code ?? "") { return .hostDown }
        if atRoot, refusal.has("folder.missing") { return .folderGone }
        let words = refusal.shown(bundle: bundle, locale: locale)
        return refusal.has("request.internal") || refusal.has("folder.unreadable") ? .failed(words) : .refused(words)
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
    public var selected: String?

    @ObservationIgnored private let hosts: SessionHosts
    @ObservationIgnored private let key: SessionKey

    public init(hosts: @escaping SessionHosts, key: SessionKey) { (self.hosts, self.key) = (hosts, key) }

    public var rows: [FileTreeRow] { fileTreeRows(folders: folders, expanded: expanded) }

    public var content: FilesContent {
        guard let listing = folders[""] else { return problem.map(FilesContent.problem) ?? .loading }
        if listing.entries.isEmpty {
            // a problem is alone, never beside an empty state
            if let problem { return .problem(problem) }
            return listing.hidden > 0 ? .allGenerated : .empty
        }
        return .tree
    }

    /// Reads the root and every expanded folder: when the panel opens, and again to see whether the host is back.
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
    }

    /// Opens or closes a folder; an opened one is read each time, keeping what it showed.
    public func toggle(_ path: String) async {
        problem = nil
        if expanded.remove(path) != nil { return }
        expanded.insert(path)
        await read(path)
    }

    public func setShowGenerated(_ on: Bool) async {
        guard on != showGenerated else { return }
        showGenerated = on
        await load()
    }

    public func press(_ key: FileTreeKey) async {
        switch fileTreeStep(key, rows: rows, selected: selected) {
        case .select(let path): selected = path
        case .toggle(let path): await toggle(path)
        case .stay: break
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

    private func isMissing(_ error: Error) -> Bool {
        guard case ControlError.remote(let refusal) = error else { return false }
        return refusal.has("folder.missing") || refusal.has("folder.notDirectory")
    }

    private func fail(_ problem: FilesProblem) {
        self.problem = problem
        // nothing of a folder that is gone is kept
        if problem == .folderGone { (root, folders) = (nil, [:]) }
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

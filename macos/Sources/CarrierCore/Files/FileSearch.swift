import Foundation
import Observation

// Finding a file of a session by name (docs/specs/file-explorer.md, ⌘⇧O and the tree's filter): what is typed is asked of the session's host, which answers the files best first;
// the app keeps its order. What is asked again keeps what it showed.

/// What a search has to draw for what is typed.
public enum FileSearchContent: Equatable, Sendable {
    /// Nothing typed.
    case idle
    /// The host has not answered yet and there is nothing to keep showing.
    case loading
    /// The host answered and no file matches.
    case noMatch
    case problem(FilesProblem)
    case results
}

@MainActor @Observable public final class FileSearch {
    /// What is typed.
    public private(set) var query = ""
    /// The paths of the last answer, best first.
    public private(set) var matches: [String] = []
    /// The host said there are more than it answered.
    public private(set) var cut = false
    public private(set) var problem: FilesProblem?
    /// The words the last answer was for.
    @ObservationIgnored private var answered: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let hosts: SessionHosts
    @ObservationIgnored private let key: SessionKey
    @ObservationIgnored private let wait: Duration

    /// `wait`: how long a pause in typing is before the host is asked.
    public init(hosts: @escaping SessionHosts, key: SessionKey, wait: Duration = .milliseconds(150)) { (self.hosts, self.key, self.wait) = (hosts, key, wait) }

    private var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Something is typed: the list under the field is the search's.
    public var isActive: Bool { words.isEmpty == false }

    /// The rows on screen are the answer for the words typed now, not for the words before them: what Return opens is only the top row of such an answer.
    public var isAnswered: Bool { answered == words }

    public var content: FileSearchContent {
        guard isActive else { return .idle }
        if let problem { return .problem(problem) }
        if matches.isEmpty { return answered == words ? .noMatch : .loading }
        return .results
    }

    /// The rows of a flat list of the matches, with the marks of the files that changed.
    public func rows(changes: [SessionChange]) -> [FileTreeRow] { fileSearchRows(matches, cut: cut, changes: changes) }

    /// The words changed: the host is asked once the typing pauses. Nothing typed clears the search.
    public func type(_ text: String) {
        query = text
        task?.cancel()
        guard isActive else { return clear() }
        task = Task { [wait] in
            try? await Task.sleep(for: wait)
            guard Task.isCancelled == false else { return }
            await ask()
        }
    }

    public func clear() {
        task?.cancel()
        (query, matches, cut, problem, answered) = ("", [], false, nil, nil)
    }

    /// Asks the host for the words now; an answer for words that are no longer the ones typed is dropped.
    public func ask() async {
        let asked = words
        guard asked.isEmpty == false else { return }
        guard let host = hosts(key) else {
            (matches, cut, problem) = ([], false, .hostDown)
            return
        }
        do {
            let reply = try await host.sessionSearch(key.id, query: asked)
            guard asked == words else { return }
            (matches, cut, problem, answered) = (reply.matches.map(\.path), reply.truncated, nil, asked)
        } catch {
            guard asked == words else { return }
            // a problem is alone: nothing of an earlier answer stays beside it
            (matches, cut, problem) = ([], false, FilesProblem.reading(error, atRoot: false))
        }
    }
}

/// The matches of a search as a flat list, each with its folder after its name, as the changed files are listed; a note at the end when the host said it cut them.
public func fileSearchRows(_ paths: [String], cut: Bool, changes: [SessionChange] = []) -> [FileTreeRow] {
    let marks = Dictionary(changes.map { ($0.path, $0.status) }, uniquingKeysWith: { first, _ in first })
    let rows = paths.map { path in
        let folder = (path as NSString).deletingLastPathComponent
        return FileTreeRow(path: path, depth: 0, kind: .file, mark: marks[path], detail: folder.isEmpty ? nil : folder)
    }
    return cut ? rows + [FileTreeRow(path: "", depth: 0, kind: .searchCut(shown: rows.count))] : rows
}

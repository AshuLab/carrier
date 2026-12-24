import Foundation

// The file explorer's tree as a list of rows, and what each key does on it: the standard pattern of a tree (arrows, Home, End, Return and Space).

public struct FileTreeRow: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case folder(open: Bool)
        case file, link
        /// A folder on its way, and one that holds more than the host answers: neither is selected.
        case loading
        case cut(shown: Int)
        /// More changed files than the host lists; not selected.
        case changesCut(shown: Int)
        /// The host cut the files a search found; not selected.
        case searchCut(shown: Int)
    }

    /// Relative to the session's folder; for `loading` and `cut`, the folder they speak of.
    public let path: String
    public let depth: Int
    public let kind: Kind
    /// Git ignores it.
    public let ignored: Bool
    /// How it differs from when the session began.
    public let mark: SessionChange.Status?
    /// A folder with a changed file somewhere under it.
    public let holdsChanges: Bool
    /// The folder of a row of a flat list, drawn after its name.
    public let detail: String?
    /// What VoiceOver says in place of `detail`, when the word drawn is too short to be said.
    public let spokenDetail: String?

    public init(
        path: String, depth: Int, kind: Kind, ignored: Bool = false, mark: SessionChange.Status? = nil, holdsChanges: Bool = false, detail: String? = nil, spokenDetail: String? = nil
    ) {
        (self.path, self.depth, self.kind, self.ignored, self.mark, self.holdsChanges, self.detail, self.spokenDetail) = (path, depth, kind, ignored, mark, holdsChanges, detail, spokenDetail)
    }

    public var name: String { (path as NSString).lastPathComponent }
    public var selectable: Bool {
        switch kind {
        case .folder, .file, .link: true
        case .loading, .cut, .changesCut, .searchCut: false
        }
    }
    /// A path never holds a NUL, so a note's id is no entry's.
    public var id: String { selectable ? path : path + "\0note" }
}

/// The rows of the folders that are expanded, from the root ('') down, with the changed files marked. A deleted one has no entry, so no row.
public func fileTreeRows(folders: [String: SessionFolder], expanded: Set<String>, changes: [SessionChange] = []) -> [FileTreeRow] {
    var rows: [FileTreeRow] = []
    let marks = Dictionary(changes.map { ($0.path, $0.status) }, uniquingKeysWith: { first, _ in first })
    var holding: Set<String> = []
    for change in changes {
        var folder = (change.path as NSString).deletingLastPathComponent
        while folder.isEmpty == false, holding.insert(folder).inserted { folder = (folder as NSString).deletingLastPathComponent }
    }
    func add(_ folder: String, depth: Int) {
        guard let listing = folders[folder] else {
            rows.append(FileTreeRow(path: folder, depth: depth, kind: .loading))
            return
        }
        for entry in listing.entries {
            let path = folder.isEmpty ? entry.name : folder + "/" + entry.name
            let open = entry.opens && expanded.contains(path)
            let kind: FileTreeRow.Kind = entry.opens ? .folder(open: open) : entry.kind == .link ? .link : .file
            rows.append(FileTreeRow(path: path, depth: depth, kind: kind, ignored: entry.ignored, mark: marks[path], holdsChanges: entry.opens && holding.contains(path)))
            if open { add(path, depth: depth + 1) }
        }
        if listing.truncated { rows.append(FileTreeRow(path: folder, depth: depth, kind: .cut(shown: listing.entries.count))) }
    }
    if folders[""] != nil { add("", depth: 0) }
    return rows
}

/// The changed files as a flat list by name, each with its folder, and a note when the host lists only some.
public func changedFileRows(_ changes: SessionChanges) -> [FileTreeRow] {
    let rows = changes.files.map { change in
        let folder = (change.path as NSString).deletingLastPathComponent
        return FileTreeRow(path: change.path, depth: 0, kind: .file, mark: change.status, detail: folder.isEmpty ? nil : folder)
    }
    .sorted { ($0.name.lowercased(), $0.path) < ($1.name.lowercased(), $1.path) }
    return changes.truncated ? rows + [FileTreeRow(path: "", depth: 0, kind: .changesCut(shown: rows.count))] : rows
}

public enum FileTreeKey: Sendable { case up, down, left, right, home, end, activate }

public enum FileTreeStep: Equatable, Sendable {
    case select(String)
    /// Open or close a folder.
    case toggle(String)
    case stay
}

/// What a key does: up and down walk the rows; right opens a folder, and on an open one goes to its first entry; left closes it, and elsewhere goes to the folder that holds the row;
/// Return and Space open or close. With nothing selected any key but End chooses the first row.
public func fileTreeStep(_ key: FileTreeKey, rows: [FileTreeRow], selected: String?) -> FileTreeStep {
    let entries = rows.filter(\.selectable)
    guard let first = entries.first, let last = entries.last else { return .stay }
    guard let at = entries.firstIndex(where: { $0.path == selected }) else { return .select(key == .end ? last.path : first.path) }
    let row = entries[at]
    switch key {
    case .up: return at > 0 ? .select(entries[at - 1].path) : .stay
    case .down: return at + 1 < entries.count ? .select(entries[at + 1].path) : .stay
    case .home: return .select(first.path)
    case .end: return .select(last.path)
    case .right:
        if case .folder(let open) = row.kind {
            if open == false { return .toggle(row.path) }
            if at + 1 < entries.count, entries[at + 1].depth > row.depth { return .select(entries[at + 1].path) }
        }
        return .stay
    case .left:
        if case .folder(true) = row.kind { return .toggle(row.path) }
        return entries[..<at].last { $0.depth < row.depth }.map { .select($0.path) } ?? .stay
    case .activate:
        if case .folder = row.kind { return .toggle(row.path) }
        return .stay
    }
}

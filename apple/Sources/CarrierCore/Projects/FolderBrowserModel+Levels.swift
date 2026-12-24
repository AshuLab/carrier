import Foundation

// The browser one folder at a time, which the iPhone draws as screens pushed one over another: the same listings, the same rules of what shows and what a row says (`FolderTree`,
// `FolderBrowserModel.detail`), with no tree opened in place. `start()` says which folder to show first (`selected`), `open` reads one and `level` is what it has.

/// A folder of a level.
public struct FolderEntry: Equatable, Identifiable, Sendable {
    public let path: String
    public let name: String
    public let git: Bool
    public let hidden: Bool
    /// What the row says after the name (a project of the server, a git repository) and what VoiceOver reads for it, when that is other words.
    public let note: String?
    public let spokenNote: String?
    public var id: String { path }
}

/// What a folder holds, as far as it was read.
public enum FolderLevel: Equatable, Sendable {
    case reading
    /// The server could not list it, in its words; `load` asks again.
    case failed(String)
    /// Its folders; `cut` is how many the server listed when it has more.
    case folders([FolderEntry], cut: Int?)
}

/// A folder above the one shown, for the path at the top of its screen.
public struct FolderCrumb: Equatable, Identifiable, Sendable {
    public let path: String
    public let title: String
    public var id: String { path }
}

extension FolderBrowserModel {
    /// Reads the folder for its level, once; again when the server could not list it.
    public func open(_ path: String) async { await load(path) }

    public func level(_ path: String) -> FolderLevel {
        if let words = tree.failures[path] { return .failed(words) }
        guard let listing = tree.listings[path] else { return .reading }
        let entries = tree.shown(in: listing).map { entry in
            let said = detail(of: entry)
            return FolderEntry(path: entry.path, name: entry.name, git: entry.git, hidden: entry.hidden, note: said?.shown, spokenNote: said?.spoken)
        }
        return .folders(entries, cut: listing.truncated ? listing.entries.count : nil)
    }

    /// What a folder with no rows says: that it has no folders, or that only hidden ones are in it. Nil while it has rows or is not read.
    public func emptyLine(of path: String) -> String? {
        guard let listing = tree.listings[path], tree.shown(in: listing).isEmpty else { return nil }
        let hidden = listing.entries.filter(\.hidden).count
        return hidden == 0 ? Copy.projectsBrowseEmpty(bundle: bundle, locale: locale) : Copy.projectsBrowseOnlyHidden(count: hidden, bundle: bundle, locale: locale)
    }

    /// The name of a folder, as its screen and its Use button say it: Home for the server's home.
    public func name(of path: String) -> String {
        path == home ? Copy.projectsBrowseHome(bundle: bundle, locale: locale) : (path as NSString).lastPathComponent
    }

    /// The path of a folder, step by step: from the server's home when it is under it, else from the root.
    public func crumbs(to path: String) -> [FolderCrumb] {
        let inHome = home.isEmpty == false && isFolder(path, inside: home)
        var steps = [inHome ? home : "/"]
        var at = steps[0]
        for part in path.dropFirst(inHome ? home.count : 0).split(separator: "/") {
            at = (at == "/" ? "" : at) + "/" + part
            steps.append(at)
        }
        return steps.map { FolderCrumb(path: $0, title: $0 == "/" ? "/" : name(of: $0)) }
    }
}

import Foundation

// Which hosts the shared Add project / New session sheet talks to (docs/adr/server/0080). Add project is This Mac's: the file system a folder is chosen in is this Mac's, so the sheet in that mode has no host select
// and never asks another host. New session starts a session on any host that answers, so there the sheet acts on the draft's host and the person may change it for that draft alone.

/// The hosts one use of the sheet talks to.
public struct ProjectSheetHosts: Equatable, Sendable {
    /// The host the sheet acts on: whose projects are listed first and whose client reads GitHub, checks a name and clones.
    public let acts: String
    /// The hosts the host select offers; none in Add project, which has no select.
    public let offered: [String]
    /// The hosts, other than the one the sheet acts on, whose projects it lists too.
    public let listed: [String]

    public var showsHostSelect: Bool { offered.isEmpty == false }
}

/// The hosts the sheet in `mode` talks to: in Add project only This Mac, whatever hosts the app holds; in New session the draft's host (`draftHost`, This Mac while there is none), the `hosts` it can offer, and when `showAll` the projects of each other one.
public func projectSheetHosts(mode: ProjectSheetMode, draftHost: String?, hosts: [String], showAll: Bool) -> ProjectSheetHosts {
    switch mode {
    case .settings: return ProjectSheetHosts(acts: ServerChoice.thisMacID, offered: [], listed: [])
    case .newSession:
        let acts = draftHost ?? ServerChoice.thisMacID
        return ProjectSheetHosts(acts: acts, offered: hosts, listed: showAll ? hosts.filter { $0 != acts } : [])
    }
}

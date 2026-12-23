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

/// Whether enough is known of the projects to say what is not there: every host the sheet lists has answered or failed, and one at least answered, so a host that cannot be read
/// does not hide what the others say. `nil` is a host not heard from yet, `false` one that could not be read.
public func projectSheetKnowsProjects(_ answered: [Bool?]) -> Bool { answered.allSatisfy { $0 != nil } && answered.contains(true) }

/// What the sheet lists of a host other than the one it acts on: its projects, as `ProjectsModel.sheetRows` gives them.
public struct ProjectSheetHost: Equatable, Sendable {
    public let id: String
    public let name: String
    /// What `~` means on it.
    public let home: String
    public let projects: [ProjectRow]

    public init(id: String, name: String, home: String, projects: [ProjectRow]) {
        (self.id, self.name, self.home, self.projects) = (id, name, home, projects)
    }
}

extension AllSessions {
    /// The sessions each host lists right now, by host id: the sheet takes them once, when it opens, so its rows do not reorder under the person.
    public func rowsByHost() -> [String: [SessionRow]] { Dictionary(uniqueKeysWithValues: hosts.map { ($0.host, $0.rows) }) }
}

extension ProjectsModel {
    /// The rows as the sheet lists them: with when a session last worked in each (`sessions`: what the app held of this host when the sheet opened) and whether work is not pushed.
    public func sheetRows(sessions: [SessionRow]) -> [ProjectRow] {
        projectsWithUnpushed(projectsWithLastActive(rows, sessions: sessions, home: home), folders: unpushed, home: home)
    }
}

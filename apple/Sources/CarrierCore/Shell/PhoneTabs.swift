import Foundation

// What the iPhone's tab bar and its Remote Hosts and Projects tabs say, as values the views draw: whether the Remote Hosts icon carries the amber dot and each project's sessions.

/// Whether a server needs the person (it wants a token, blocked this device or needs an update): the amber dot on the Remote Hosts icon, so it shows on every tab. One that does not answer may come back by itself.
public func serversNeedAttention(_ standings: [ServerStanding]) -> Bool { standings.contains { $0.needsPerson } }

/// The active (not archived) sessions of a project's server whose base folder is the project's folder, written with `~` or a trailing slash or not: what the project's count and its list of sessions are made of.
public func sessionsOfProject(_ project: PickerProject, in sessions: [SessionRow]) -> [SessionRow] {
    let folder = hostFolder(project.row.path, home: project.home)
    return sessions.filter { $0.host == project.host && $0.archived == false && hostFolder($0.base, home: project.home) == folder }
}

/// How many sessions each project of `sections` has, by `PickerProject.id`.
public func projectCounts(_ sections: [PickerSection], sessions: [SessionRow]) -> [String: Int] {
    var counts: [String: Int] = [:]
    for project in sections.flatMap(\.projects) { counts[project.id] = sessionsOfProject(project, in: sessions).count }
    return counts
}

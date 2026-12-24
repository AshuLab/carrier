import Foundation

// The New session picker's rows: the same project on several servers is one. What makes two folders the same project is their GitHub repository (`ProjectRow.repo`, in any case);
// a folder with none is a project of its own.

/// One row of the picker: a project and, for each server that has it, the folder it is in there.
public struct ProjectGroup: Equatable, Identifiable, Sendable {
    /// The repository in lower case for a row of several servers' folders, else the folder's own id.
    public let id: String
    /// One folder for each server that has the project, the one a session worked in last first. Never empty.
    public private(set) var places: [PickerProject]

    /// The folder a tap on the row picks: where the project was used last.
    public var latest: PickerProject { places[0] }
    /// The folder on the server `host`, nil when that server does not have the project.
    public func place(on host: String) -> PickerProject? { places.first { $0.host == host } }
}

/// The picker's list as rows, of every server that answers or of `server` alone, in the order of `pickerList` (the pinned first, then the latest session, then the name).
/// A row has at most one folder of each server: a second clone on the same server is a row of its own, as is a folder with no repository.
public func pickerGroups(_ sections: [PickerSection], server: String? = nil) -> [ProjectGroup] {
    var groups: [ProjectGroup] = []
    var byRepository: [String: Int] = [:]
    for project in pickerList(sections, server: server) {
        guard let repository = project.row.repo?.lowercased() else {
            groups.append(ProjectGroup(id: project.id, places: [project]))
            continue
        }
        if let at = byRepository[repository] {
            if groups[at].place(on: project.host) == nil {
                groups[at] = groups[at].adding(project)
            } else {
                groups.append(ProjectGroup(id: project.id, places: [project]))
            }
        } else {
            byRepository[repository] = groups.count
            groups.append(ProjectGroup(id: repository, places: [project]))
        }
    }
    return groups
}

extension ProjectGroup {
    /// With one more server's folder, the latest used still first; two never used keep the order they came in.
    fileprivate func adding(_ project: PickerProject) -> ProjectGroup {
        var all = places + [project]
        all = all.enumerated().sorted { a, b in
            let first = a.element.row.lastActive ?? .distantPast, second = b.element.row.lastActive ?? .distantPast
            return first == second ? a.offset < b.offset : first > second
        }.map(\.element)
        return ProjectGroup(id: id, places: all)
    }
}

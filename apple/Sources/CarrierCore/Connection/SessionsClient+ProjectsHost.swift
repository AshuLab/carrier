import Foundation

// What a project's page asks of its host that reads git or the host's files, or keeps something for the project: the worktrees of several folders, the disk, Clean up, the icon image, the delete of the
// folder and the watched repositories of the host's engine (docs/specs/projects.md, "What the host answers").

extension SessionsClient {
    public func listProjectWorktrees(_ folders: [String]) async throws -> [ProjectWorktreesOf] {
        // the host's own limits (src/sessions/server.ts): 1 to 100 folders, none empty or over 4096 characters; what it would refuse never goes out
        let asked = folders.filter { $0.isEmpty == false && $0.count <= 4096 }.prefix(100)
        if asked.isEmpty { return [] }
        let fields = ",\"folders\":[" + asked.map(jsonString).joined(separator: ",") + "]"
        let target = address()
        // each folder is read by a few git processes, four folders at a time
        return (try await sessionsRequest(target, "listProjectWorktrees", fields: fields, timeout: 60) as ProjectWorktreesReply).projects
    }

    public func listProjectDisk(_ folders: [String], refresh: ProjectDiskRefresh) async throws -> ProjectDiskReply {
        // the host's own limits (src/sessions/server.ts): 1 to 500 folders, none empty or over 4096 characters; what it would refuse never goes out
        let asked = folders.filter { $0.isEmpty == false && $0.count <= 4096 }.prefix(500)
        if asked.isEmpty { return ProjectDiskReply(projects: []) }
        let fields = ",\"folders\":[" + asked.map(jsonString).joined(separator: ",") + "]" + (refresh == .read ? "" : ",\"refresh\":\"\(refresh.rawValue)\"")
        let target = address()
        return try await sessionsRequest(target, "listProjectDisk", fields: fields)
    }

    public func listProjectRefs(_ folder: String, scope: RefCategory?, query: String, limit: Int) async throws -> ProjectRefsReply {
        // the host's own limits (src/sessions/server.ts)
        var fields = try folderField(folder) + ",\"limit\":\(min(max(limit, 1), 5000))"
        if let scope { fields += ",\"scope\":\"\(scope.rawValue)\"" }
        if query.isEmpty == false { fields += ",\"query\":\(jsonString(String(query.prefix(200))))" }
        let target = address()
        return try await sessionsRequest(target, "listProjectRefs", fields: fields, timeout: 60)
    }

    public func checkProjectRefs(_ folder: String, ids: [String], refetch: Bool) async throws -> [ProjectRef] {
        if ids.isEmpty { return [] }
        let fields = try folderField(folder) + ",\"ids\":[" + ids.prefix(100).map(jsonString).joined(separator: ",") + "]" + (refetch ? ",\"refetch\":true" : "")
        let target = address()
        // it may fetch origin first, and reads each one with git
        return (try await sessionsRequest(target, "checkProjectRefs", fields: fields, timeout: 120) as ProjectRefsChecked).refs
    }

    public func findFinishedRefs(_ folder: String, scope: RefCategory?) async throws -> [ProjectRef] {
        let fields = try folderField(folder) + (scope.map { ",\"scope\":\"\($0.rawValue)\"" } ?? "")
        let target = address()
        return (try await sessionsRequest(target, "findFinishedRefs", fields: fields, timeout: 120) as ProjectRefsChecked).refs
    }

    public func removeProjectRefs(_ folder: String, items: [RefRemoval]) async throws -> [RefRemoved] {
        if items.isEmpty { return [] }
        let encoded = String(decoding: try JSONEncoder().encode(Array(items.prefix(100))), as: UTF8.self)
        let fields = try folderField(folder) + ",\"items\":" + encoded
        let target = address()
        // git removes a folder with what it ignores (dependencies, builds), which can take a while
        return (try await sessionsRequest(target, "removeProjectRefs", fields: fields, timeout: 600) as ProjectRefsRemoved).results
    }

    private func folderField(_ folder: String) throws -> String {
        if folder.isEmpty || folder.count > 4096 { throw ControlError.remote(.folderUnusable) }
        return ",\"folder\":\(jsonString(folder))"
    }

    public func deleteProjectFolder(path: String) async throws -> [ProjectDeleteBlocker] {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        struct Reply: Decodable { let blockers: [ProjectDeleteBlocker]? }
        let target = address()
        // the host reads git and its sessions before it deletes, and removing a folder with its dependencies takes a while
        return (try await sessionsRequest(target, "deleteProjectFolder", fields: ",\"path\":\(jsonString(path))", timeout: 300) as Reply).blockers ?? []
    }

    public func setProjectIconImage(path: String, image: ProjectIconImage) async throws {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"path\":\(jsonString(path)),\"mime\":\"\(image.mime.rawValue)\",\"data\":\"\(image.data.base64EncodedString())\""
        let target = address()
        let _: ProjectsChanged = try await sessionsRequest(target, "setProjectIconImage", fields: fields)
    }

    public func getProjectIconImage(path: String) async throws -> ProjectIconImage? {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"path\":\(jsonString(path))"
        let target = address()
        return (try await sessionsRequest(target, "getProjectIconImage", fields: fields) as ProjectIconImageReply).image
    }

    public func listWatchedRepos() async throws -> WatchedRepos {
        let target = address()
        return try await sessionsRequest(target, "listWatchedRepos")
    }

    public func watchProject(_ repo: String) async throws -> WatchedReposSaved { try await watching("watchProject", repo) }

    public func unwatchProject(_ repo: String) async throws -> WatchedReposSaved { try await watching("unwatchProject", repo) }

    /// The host asks the engine to read the file before it answers, so the wait for the reply is longer than the 5 seconds of the other requests.
    private func watching(_ command: String, _ repo: String) async throws -> WatchedReposSaved {
        guard isRepoName(repo) else { throw ControlError.remote(.repoInvalid(repo)) }
        let target = address()
        return try await sessionsRequest(target, command, fields: ",\"repo\":\(jsonString(repo))", timeout: 15)
    }
}

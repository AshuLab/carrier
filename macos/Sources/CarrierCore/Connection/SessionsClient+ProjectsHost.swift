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
        return (try await projectsRequest(target, "listProjectWorktrees", fields: fields, timeout: 60) as ProjectWorktreesReply).projects
    }

    public func listProjectDisk(_ folders: [String], refresh: ProjectDiskRefresh) async throws -> ProjectDiskReply {
        // the host's own limits (src/sessions/server.ts): 1 to 500 folders, none empty or over 4096 characters; what it would refuse never goes out
        let asked = folders.filter { $0.isEmpty == false && $0.count <= 4096 }.prefix(500)
        if asked.isEmpty { return ProjectDiskReply(projects: []) }
        let fields = ",\"folders\":[" + asked.map(jsonString).joined(separator: ",") + "]" + (refresh == .read ? "" : ",\"refresh\":\"\(refresh.rawValue)\"")
        let target = address()
        return try await projectsRequest(target, "listProjectDisk", fields: fields)
    }

    public func removeProjectWorktree(_ folder: String, path worktree: String) async throws {
        // the host's own limits (src/sessions/server.ts): neither empty nor over 4096 characters
        if folder.isEmpty || folder.count > 4096 || worktree.isEmpty || worktree.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"folder\":\(jsonString(folder)),\"path\":\(jsonString(worktree))"
        let target = address()
        // git removes the folder with what it ignores (dependencies, builds), which can take a while
        let _: AnyReply = try await projectsRequest(target, "removeProjectWorktree", fields: fields, timeout: 120)
    }

    public func previewProjectCleanup(_ folder: String) async throws -> ProjectCleanup {
        if folder.isEmpty || folder.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"folder\":\(jsonString(folder))"
        let target = address()
        // the host measures each folder before it answers
        return try await projectsRequest(target, "previewProjectCleanup", fields: fields, timeout: 120)
    }

    public func cleanProjectWorktrees(_ folder: String) async throws -> ProjectCleanup {
        if folder.isEmpty || folder.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"folder\":\(jsonString(folder))"
        let target = address()
        // removing the folders one by one takes as long as each takes
        return try await projectsRequest(target, "cleanProjectWorktrees", fields: fields, timeout: 600)
    }

    public func setProjectIconImage(path: String, image: ProjectIconImage) async throws {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"path\":\(jsonString(path)),\"mime\":\"\(image.mime.rawValue)\",\"data\":\"\(image.data.base64EncodedString())\""
        let target = address()
        let _: ProjectsChanged = try await projectsRequest(target, "setProjectIconImage", requires: .projectIcons, fields: fields)
    }

    public func getProjectIconImage(path: String) async throws -> ProjectIconImage? {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"path\":\(jsonString(path))"
        let target = address()
        return (try await projectsRequest(target, "getProjectIconImage", requires: .projectIcons, fields: fields) as ProjectIconImageReply).image
    }

    public func deleteProjectFolder(path: String) async throws -> ProjectFolderDeletion {
        if path.isEmpty || path.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"path\":\(jsonString(path))"
        let target = address()
        // the host reads git and its sessions before it deletes, and removing a folder with its dependencies takes a while
        return try await projectsRequest(target, "deleteProjectFolder", requires: .deleteProjectFolder, fields: fields, timeout: 300)
    }

    public func listWatchedRepos() async throws -> WatchedRepos {
        let target = address()
        return try await engineConfigRequest(target, "listWatchedRepos")
    }

    public func watchProject(_ repo: String) async throws -> WatchedReposSaved { try await watching("watchProject", repo) }

    public func unwatchProject(_ repo: String) async throws -> WatchedReposSaved { try await watching("unwatchProject", repo) }

    /// The host asks the engine to read the file before it answers, so the wait for the reply is longer than the 5 seconds of the other requests.
    private func watching(_ command: String, _ repo: String) async throws -> WatchedReposSaved {
        guard isRepoName(repo) else { throw ControlError.remote(.repoInvalid(repo)) }
        let target = address()
        return try await engineConfigRequest(target, command, fields: ",\"repo\":\(jsonString(repo))", timeout: 15)
    }
}

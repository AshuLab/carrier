import Foundation

// What the fixture sessions service answers for the requests of a project's page that read git or the host's files: the worktrees of several folders in one request (a folder it does not know is refused in its own entry,
// as the host does), the disk figures, Clean up in its preview and its run, the icon image the host keeps, the delete of a project's folder, and the watched repositories of the fixture home's engine.

extension FixtureServer {
    private func name(of folder: String) -> String { (folder as NSString).lastPathComponent }

    /// The repositories of the fixture home's `engine.json`, in order.
    private var watchedRepos: [String] { (try? Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: home).engineConfig))).flatMap { configRepoNames(json: $0) } ?? [] }

    /// The worktrees of one folder, as `listProjectWorktrees` answers it: the golden file's by the folder's name, else the main clone alone, or `folder.missing` for a folder that is not there.
    private func worktreesOf(_ folder: String) -> [String: Any] {
        guard let golden = chatProjectWorktrees[name(of: folder)] else {
            guard FileManager.default.fileExists(atPath: folder) else {
                return ["folder": folder, "error": ["code": "folder.missing", "text": "That folder does not exist", "params": [String: String]()] as [String: Any]]
            }
            return ["folder": folder, "main": ["path": folder, "branch": "main", "state": "clean"], "worktrees": [Any]()]
        }
        let main = golden["main"] as? [String: Any]
        let gone = locked { removedWorktrees }
        return [
            "folder": folder, "main": ["path": folder, "branch": main?["branch"] ?? NSNull(), "state": main?["state"] ?? "clean"] as [String: Any],
            "worktrees": (golden["worktrees"] as? [[String: Any]] ?? []).filter { gone.contains($0["path"] as? String ?? "") == false },
        ]
    }

    private func cleanup(_ folder: String, run: Bool) -> [String: Any] {
        let planned = chatProjectCleanup[name(of: folder)] ?? ["removed": [Any](), "skipped": [Any]()]
        let gone = locked { removedWorktrees }
        let removed = (planned["removed"] as? [[String: Any]] ?? []).filter { gone.contains($0["path"] as? String ?? "") == false }
        if run { locked { removedWorktrees.formUnion(removed.compactMap { $0["path"] as? String }) } }
        return ["removed": removed, "skipped": planned["skipped"] ?? [Any]()]
    }

    /// The reply to a request of the project page, or nil for one that is not of them.
    func projectsHostReply(_ id: Int, _ request: [String: Any]) -> Data? {
        switch request["cmd"] as? String {
        case "listProjectWorktrees":
            guard let folders = request["folders"] as? [String], (1...100).contains(folders.count) else { return nil }
            return Self.answer(id, ["projects": folders.map(worktreesOf)])
        case "listProjectDisk":
            guard let folders = request["folders"] as? [String] else { return nil }
            return Self.answer(id, ["projects": folders.map { folder in
                guard var figure = chatProjectDisk[name(of: folder)] else {
                    return ["folder": folder, "bytes": NSNull(), "measuredAt": NSNull(), "parts": [String: Any]()] as [String: Any]
                }
                // the golden file names the project's own folder "main", as the host's answer names it by its real path
                figure["parts"] = (figure["parts"] as? [String: Any] ?? [:]).reduce(into: [String: Any]()) { $0[$1.key == "main" ? folder : $1.key] = $1.value }
                figure["folder"] = folder
                return figure
            }, "measuring": [String]()])
        case "removeProjectWorktree":
            guard let folder = request["folder"] as? String, let path = request["path"] as? String else { return nil }
            let listed = chatProjectWorktrees[name(of: folder)]?["worktrees"] as? [[String: Any]] ?? []
            // only a session's worktree can be removed: an epic's, a reviewer's and the person's own are the engine's or theirs
            guard let found = listed.first(where: { $0["path"] as? String == path && ($0["kind"] as? String ?? "session") == "session" }), locked({ removedWorktrees.contains(path) }) == false else {
                return Self.refused(id, "worktree.unknown", "That is not a worktree of this project")
            }
            switch found["activity"] as? String {
            case "sessionOpen": return Self.refused(id, "worktree.sessionOpen", "Its session is open")
            case "uncommitted": return Self.refused(id, "worktree.uncommitted", "It has uncommitted changes")
            default:
                locked { _ = removedWorktrees.insert(path) }
                return Self.answer(id, [String: Any]())
            }
        case "previewProjectCleanup", "cleanProjectWorktrees":
            guard let folder = request["folder"] as? String else { return nil }
            return Self.answer(id, cleanup(folder, run: request["cmd"] as? String == "cleanProjectWorktrees"))
        case "setProjectIconImage":
            guard let path = request["path"] as? String, let mime = request["mime"] as? String, let data = request["data"] as? String else { return nil }
            return setProjectIconImage(id, path: path, mime: mime, data: data)
        case "getProjectIconImage":
            guard let path = request["path"] as? String else { return nil }
            return Self.answer(id, ["image": projectIconImage(of: path).map { $0 as Any } ?? NSNull()])
        case "deleteProjectFolder":
            guard let path = request["path"] as? String else { return nil }
            return deleteProjectFolder(id, path: path)
        case "listWatchedRepos":
            return Self.answer(id, ["repos": watchedRepos, "engineRunning": engineRunning])
        case "watchProject", "unwatchProject":
            guard let repo = request["repo"] as? String else { return nil }
            let names = watchedRepos
            let next = request["cmd"] as? String == "watchProject" ? (isWatched(repo, in: names) ? names : names + [repo]) : names.filter { $0.lowercased() != repo.lowercased() }
            return engineConfigReply(id, ["cmd": "setWatchedRepos", "repos": next])
        default:
            return nil
        }
    }

    private var iconsFolder: String { CarrierPlaces(folder: home).sessionsIcons }

    /// The image the project's entry names in the fixture home's icons folder: its type by its first bytes and its base64; nil when it names none or the file is not there.
    func projectIconImage(of path: String) -> [String: String]? {
        guard let image = ((try? ProjectsFile(folder: home).read()) ?? []).first(where: { $0.path == path })?.iconImage,
            image.contains("/") == false, let bytes = try? Data(contentsOf: URL(fileURLWithPath: iconsFolder + "/" + image))
        else { return nil }
        return ["mime": bytes.starts(with: [0xFF, 0xD8, 0xFF]) ? "image/jpeg" : "image/png", "data": bytes.base64EncodedString()]
    }

    /// `setProjectIconImage` as the host does it: the same checks with the same codes and words, the image kept under a name of the host's own, the colour and the mark cleared and the previous image deleted.
    private func setProjectIconImage(_ id: Int, path: String, mime: String, data: String) -> Data {
        guard let bytes = Data(base64Encoded: data) else { return Self.refused(id, "project.imageNotEncoded", "The image is not valid base64") }
        guard bytes.isEmpty == false else { return Self.refused(id, "project.imageEmpty", "The image is empty") }
        guard bytes.count <= ProjectIconImage.maxBytes else {
            return Self.refused(id, "project.imageTooLarge", "The image is \(bytes.count) bytes; an icon may hold at most \(ProjectIconImage.maxBytes)", ["bytes": .number(Double(bytes.count)), "max": .number(Double(ProjectIconImage.maxBytes))])
        }
        let png = bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), jpeg = bytes.starts(with: [0xFF, 0xD8, 0xFF])
        guard (mime == "image/png" && png) || (mime == "image/jpeg" && jpeg) else {
            return Self.refused(id, "project.imageNotAllowed", "The image is not the \(mime) it says it is; only PNG and JPEG icons are kept", ["mime": .string(mime)])
        }
        let name = UUID().uuidString.lowercased() + (png ? ".png" : ".jpg")
        var previous: String?
        do {
            try FileManager.default.createDirectory(atPath: iconsFolder, withIntermediateDirectories: true)
            try bytes.write(to: URL(fileURLWithPath: iconsFolder + "/" + name), options: .atomic)
            try fixtureEditProjects(home: home) { projects in
                guard let at = projects.firstIndex(where: { $0["path"] as? String == path }) else { throw ProjectsFileError.missing(path) }
                previous = (projects[at]["icon"] as? [String: Any])?["image"] as? String
                projects[at]["icon"] = ["image": name]
            }
        } catch ProjectsFileError.missing {
            try? FileManager.default.removeItem(atPath: iconsFolder + "/" + name)
            return Self.refused(id, "project.missing", "No project has the path \(path)", ["path": .string(path)])
        } catch {
            return Self.refused(id, "request.internal", "internal error")
        }
        if let previous, previous.contains("/") == false { try? FileManager.default.removeItem(atPath: iconsFolder + "/" + previous) }
        return Self.answer(id, ["saved": ((try? ProjectsFile(folder: home).read()) ?? []).first { $0.path == path }?.json ?? ["path": path]])
    }

    /// `deleteProjectFolder` as the host does it: only a project Carrier made, and nothing is touched while the golden listing says its main clone or a worktree holds work that is not saved or a session is open. The folder is removed only
    /// when it lies in the fixture home, so a made-up folder of the golden file is left alone and the project goes all the same.
    private func deleteProjectFolder(_ id: Int, path: String) -> Data {
        guard let entry = ((try? ProjectsFile(folder: home).read()) ?? []).first(where: { $0.path == path }) else {
            return Self.refused(id, "project.missing", "No project has the path \(path)", ["path": .string(path)])
        }
        guard entry.origin == "cloned" || entry.origin == "created" else {
            return Self.refused(id, "project.notMadeByCarrier", "\(path) was not cloned or created by Carrier, so Carrier does not delete its folder", ["path": .string(path)])
        }
        guard FileManager.default.fileExists(atPath: path) else {
            return Self.refused(id, "project.folderMissing", "The folder of \(path) is already gone; remove the project instead", ["path": .string(path)])
        }
        let listed = chatProjectWorktrees[name(of: path)]
        let gone = locked { removedWorktrees }
        let worktrees = (listed?["worktrees"] as? [[String: Any]] ?? []).filter { gone.contains($0["path"] as? String ?? "") == false }
        var blockers: [[String: String]] = []
        if let state = (listed?["main"] as? [String: Any])?["state"] as? String, state != "clean" { blockers.append(["path": path, "kind": "main", "reason": state]) }
        for worktree in worktrees {
            let at = worktree["path"] as? String ?? ""
            if worktree["activity"] as? String == "sessionOpen" { blockers.append(["path": at, "kind": "worktree", "reason": "sessionOpen"]) }
            if worktree["activity"] as? String == "uncommitted" { blockers.append(["path": at, "kind": "worktree", "reason": "uncommitted"]) }
            if worktree["integration"] as? String == "notPushed" { blockers.append(["path": at, "kind": "worktree", "reason": "notPushed"]) }
        }
        if blockers.isEmpty == false { return Self.answer(id, ["deleted": false, "blockers": blockers]) }
        // a session's worktree goes with the project; the engine's and the person's own are left where they are
        let removed = worktrees.filter { ($0["kind"] as? String ?? "session") == "session" }.compactMap { $0["path"] as? String }
        let left = worktrees.filter { ($0["kind"] as? String ?? "session") != "session" }.map { ["path": $0["path"] as? String ?? "", "kind": $0["kind"] as? String ?? "own"] }
        if path.hasPrefix(home + "/") { try? FileManager.default.removeItem(atPath: path) }
        locked { removedWorktrees.formUnion(removed) }
        do { try fixtureEditProjects(home: home) { projects in projects.removeAll { $0["path"] as? String == path } } } catch { return Self.refused(id, "project.deleteFailed", "The folder of \(path) could not be deleted completely; the project was kept", ["path": .string(path)]) }
        return Self.answer(id, ["deleted": true, "path": path, "removedWorktrees": removed, "leftWorktrees": left])
    }
}

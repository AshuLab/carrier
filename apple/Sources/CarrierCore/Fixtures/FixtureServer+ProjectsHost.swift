import Foundation

// What the fixture sessions service answers for the requests of a project's page that read git or the host's files: the worktrees of several folders in one request (a folder it does not know is refused in its own entry,
// as the host does), the disk figures, the project page's branches and worktrees, the icon image the host keeps, the delete of a project's folder, and the watched repositories of the fixture home's engine.

extension FixtureServer {
    private func name(of folder: String) -> String { (folder as NSString).lastPathComponent }

    /// The repositories of the fixture home's `engine.json`, in order.
    private var watchedRepos: [String] { Self.engineSettings(fileObject(CarrierPlaces(folder: home).engineConfig) ?? [:]).repoNames }

    /// The worktrees of one folder, as `listProjectWorktrees` answers it: the golden file's by the folder's name, else the main clone alone, or `folder.missing` for a folder that is not there.
    private func worktreesOf(_ folder: String) -> [String: Any] {
        guard let golden = chatProjectWorktrees[name(of: folder)] else {
            guard FileManager.default.fileExists(atPath: folder) else {
                return ["folder": folder, "error": ["code": "folder.missing", "text": "That folder does not exist", "params": [String: String]()] as [String: Any]]
            }
            return ["folder": folder, "main": ["path": folder, "branch": "main", "state": "clean"], "worktrees": [Any]()]
        }
        let main = golden["main"] as? [String: Any]
        return [
            "folder": folder, "main": ["path": folder, "branch": main?["branch"] ?? NSNull(), "state": main?["state"] ?? "clean"] as [String: Any],
            "worktrees": golden["worktrees"] ?? [Any](),
        ]
    }

    /// The main clone and everything else of one folder as the golden file has it, without what was removed.
    private func refsOf(_ folder: String) -> (defaultBranch: Any, main: [String: Any], refs: [[String: Any]]) {
        var main: [String: Any] = ["id": "main", "where": "main", "category": "other", "branch": "main", "sha": String(repeating: "a", count: 40), "isDefault": true, "open": false, "locked": false, "at": 0, "verdict": "pushed"]
        guard let golden = chatProjectRefs[name(of: folder)] else {
            main["path"] = folder
            return ("main", main, [])
        }
        main = golden["main"] as? [String: Any] ?? main
        main["path"] = folder
        let removed = locked { removedRefs }
        let refs = (golden["refs"] as? [[String: Any]] ?? []).compactMap { ref -> [String: Any]? in
            let id = ref["id"] as? String ?? ""
            // a worktree that went without its branch is that branch now
            if let branch = ref["branch"] as? String, id.hasPrefix("w:"), removed.contains(id), removed.contains("b:" + branch) == false {
                var left = ref
                (left["id"], left["where"], left["path"], left["dirty"], left["env"]) = ("b:" + branch, "branch", NSNull(), 0, [String]())
                return left
            }
            return removed.contains(id) ? nil : ref
        }
        return (golden["defaultBranch"] ?? NSNull(), main, refs)
    }

    /// A listed one says nothing of what a check finds.
    private func listed(_ ref: [String: Any]) -> [String: Any] {
        ref.filter { ["verdict", "dirty", "hidden", "onlyHere", "env", "unread", "pullRequest", "fail"].contains($0.key) == false }
    }

    private func canPick(_ ref: [String: Any]) -> Bool {
        ref["locked"] as? Bool != true && ref["open"] as? Bool != true && ref["isDefault"] as? Bool != true && ["worktree", "branch"].contains(ref["where"] as? String ?? "")
    }

    private func listRefs(_ folder: String, _ request: [String: Any]) -> [String: Any] {
        let (defaultBranch, main, refs) = refsOf(folder)
        let scope = request["scope"] as? String
        let query = (request["query"] as? String ?? "").lowercased()
        let matching = refs.filter { ref in
            query.isEmpty || [ref["branch"], ref["feature"], (ref["session"] as? [String: Any])?["title"]].contains { ($0 as? String)?.lowercased().contains(query) == true }
        }
        var counts: [String: Any] = [:]
        var matches: [String: Any] = [:]
        for category in ["sessions", "epics", "other"] {
            let own = refs.filter { $0["category"] as? String == category }
            let trees = own.filter { $0["where"] as? String == "worktree" }
            counts[category] = ["worktrees": trees.compactMap { $0["path"] as? String }, "branches": own.count - trees.count] as [String: Any]
            matches[category] = matching.filter { $0["category"] as? String == category }.count
        }
        let scoped = matching.filter { scope == nil ? $0["where"] as? String == "worktree" : $0["category"] as? String == scope }
        return [
            "defaultBranch": defaultBranch, "main": listed(main), "counts": counts, "matches": matches, "total": scoped.count,
            "refs": scoped.prefix(request["limit"] as? Int ?? 20).map(listed), "pickable": scope == nil ? [] : scoped.filter(canPick).compactMap { $0["id"] },
        ]
    }

    private func removeRefs(_ folder: String, _ items: [[String: Any]]) -> [String: Any] {
        let (_, main, refs) = refsOf(folder)
        return ["results": items.map { item -> [String: Any] in
            let id = item["id"] as? String ?? ""
            func refused(_ code: String, _ text: String) -> [String: Any] { ["id": id, "error": ["code": code, "text": text, "params": [String: String]()] as [String: Any]] }
            guard let ref = ([main] + refs).first(where: { $0["id"] as? String == id }) else { return refused("worktree.unknown", "That is not a worktree of this project") }
            if ref["locked"] as? Bool == true { return refused("worktree.epicRunning", "Its epic is running: cancel the epic first") }
            if ref["open"] as? Bool == true, item["stop"] as? Bool != true { return refused("worktree.sessionOpen", "Its session is open") }
            if ref["fail"] as? Bool == true { return refused("worktree.clearFailed", "Git could not remove the worktree folder") }
            locked {
                removedRefs.insert(id)
                if item["branch"] as? Bool == true, let branch = ref["branch"] as? String { removedRefs.insert("b:" + branch) }
            }
            return ["id": id, "error": NSNull()]
        }]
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
        case "listProjectRefs":
            guard let folder = request["folder"] as? String else { return nil }
            return Self.answer(id, listRefs(folder, request))
        case "checkProjectRefs":
            guard let folder = request["folder"] as? String, let ids = request["ids"] as? [String], (1...100).contains(ids.count) else { return nil }
            let found = refsOf(folder)
            return Self.answer(id, ["refs": ([found.main] + found.refs).filter { ids.contains($0["id"] as? String ?? "") }])
        case "findFinishedRefs":
            guard let folder = request["folder"] as? String else { return nil }
            let scope = request["scope"] as? String
            return Self.answer(id, ["refs": refsOf(folder).refs.filter { ref in
                canPick(ref) && ref["verdict"] as? String == "safe" && (scope == nil || ref["category"] as? String == scope) && (ref["where"] as? String == "worktree" || ref["sessionBranch"] as? Bool != true)
            }])
        case "removeProjectRefs":
            guard let folder = request["folder"] as? String, let items = request["items"] as? [[String: Any]], (1...100).contains(items.count) else { return nil }
            return Self.answer(id, removeRefs(folder, items))
        case "setProjectIconImage":
            guard let path = request["path"] as? String, let mime = request["mime"] as? String, let data = request["data"] as? String else { return nil }
            return setProjectIconImage(id, path: path, mime: mime, data: data)
        case "getProjectIconImage":
            guard let path = request["path"] as? String else { return nil }
            return Self.answer(id, ["image": projectIconImage(of: path).map { $0 as Any } ?? NSNull()])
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
}

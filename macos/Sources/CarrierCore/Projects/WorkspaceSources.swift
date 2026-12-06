import Foundation

// The pieces of the shared sheet that need no model: what a pasted address is, where the projects folder is and the checks on a folder.

/// `owner/repo` for what the sheet field was given, nil when it is not exactly one GitHub repository: the form itself, with or without
/// `.git`, a trailing slash, `github.com/` or `https://github.com/` in front. The host takes only the `owner/repo` form, and only
/// with the characters and parts its own pattern takes (no empty, `.` or `..` part).
public func repoReference(_ text: String) -> String? {
    var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
    if let prefix = ["https://github.com/", "github.com/"].first(where: { rest.hasPrefix($0) }) { rest = rest.dropFirst(prefix.count) }
    if rest.hasSuffix("/") { rest = rest.dropLast() }
    if rest.hasSuffix(".git") { rest = rest.dropLast(4) }
    let parts = rest.split(separator: "/", omittingEmptySubsequences: false)
    func plain(_ part: Substring) -> Bool {
        part.isEmpty == false && part != "." && part != ".." && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) }
    }
    guard parts.count == 2, parts.allSatisfy(plain) else { return nil }
    return rest.description
}

private let repositoryPattern = try! NSRegularExpression(
    pattern: #"^(?:https://(?:[^@/\s]+@)?github\.com/|(?:ssh://)?git@github\.com[:/]|github\.com/)?([A-Za-z0-9_-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?/?$"#,
    options: [.caseInsensitive])

/// `owner/name`, lower case, of a GitHub repository written as `https`, `ssh` or `owner/name` (with or without `.git` and a trailing slash); nil for any
/// other host and for what is not an address. The twin of `repositoryKey` in src/sessions/folder.ts; `same-repository.json` is the table both tests read.
public func repositoryKey(_ address: String) -> String? {
    let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let whole = NSRange(text.startIndex..., in: text)
    guard let found = repositoryPattern.firstMatch(in: text, range: whole),
          let owner = Range(found.range(at: 1), in: text), let name = Range(found.range(at: 2), in: text),
          text[name] != ".", text[name] != ".."
    else { return nil }
    return "\(text[owner])/\(text[name])".lowercased()
}

/// Whether two addresses are one repository (ADR 0063): the forms of one address are one, and a value that is not an address matches nothing.
public func sameRepository(_ a: String, _ b: String) -> Bool {
    guard let key = repositoryKey(a) else { return false }
    return key == repositoryKey(b)
}

/// Why `name` is not a name the host takes for a new project, in words; nil when it is one plain folder name: letters, digits, `_`, `.`
/// and `-`, at most a hundred, not starting with a dot or a dash (the host's own pattern, so a name it would refuse never goes out).
public func projectNameProblem(_ name: String) -> Refusal? {
    func word(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber || c == "_") }
    guard let first = name.first else { return .projectNameEmpty }
    if name.count > 100 { return .projectNameTooLong }
    if word(first) == false { return .projectNameBadStart }
    if name.allSatisfy({ word($0) || $0 == "." || $0 == "-" }) == false { return .projectNameBadCharacters }
    return nil
}

/// The sessions service's projects folder: `projectsFolder` of `sessions.json` (`~/` expanded), else `<folder>/projects`; `carrierFolder` is the
/// Carrier folder. The file is the host's own level of configuration (ADR 0034), never the engine's config.
public func projectsFolder(sessionsJSON: Data?, carrierFolder: String, home: String) -> String {
    let object = sessionsJSON.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
    guard let chosen = (object?["projectsFolder"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) else { return CarrierPlaces(folder: carrierFolder).projectsFolder }
    if chosen == "~" { return home }
    return chosen.hasPrefix("~/") ? home + chosen.dropFirst() : chosen
}

private func realOfNearest(_ path: String) -> String {
    let clean = (path as NSString).standardizingPath
    if let resolved = realpath(clean, nil) {
        let real = String(cString: resolved)
        free(resolved)
        return real
    }
    let ns = clean as NSString
    let parent = ns.deletingLastPathComponent
    if parent == clean || parent.isEmpty { return clean }
    return (realOfNearest(parent) as NSString).appendingPathComponent(ns.lastPathComponent)
}

/// Carrier's own folders under `carrierFolder`; `real` resolves the symlinks of this Mac's disk first (the check of a folder that is on it), else the paths are only tidied.
private func ownCarrierFolders(carrierFolder: String, real: Bool = true) -> [(name: String, path: String)] {
    let places = CarrierPlaces(folder: real ? realOfNearest(carrierFolder) : (carrierFolder as NSString).standardizingPath)
    return [places.engine, places.sessionsState, places.sessionsLogs, places.sessionsWorktrees, places.sessionsPending, places.sessionsData].map { own in
        (name: String(own.dropFirst(places.folder.count + 1)), path: own)
    }
}

/// Why `folder` cannot be the projects folder, in words; nil when it can. The host's own rule (src/sessions/folder.ts): an absolute path
/// that is not the Carrier folder's `engine` or the sessions service's own `state`, `logs`, `worktrees`, `pending` or `data`, or inside one. `carrierFolder` is the host's, and the paths are
/// compared as written, tidied of `.` and `..` and with no disk read: the host resolves symlinks when it is asked to clone or make something there, and refuses the same way.
public func projectsFolderRefusal(_ folder: String, carrierFolder: String) -> Refusal? {
    guard folder.hasPrefix("/") else { return Refusal(code: "folder.projectsNotAbsolute", text: "The projects folder must be an absolute path") }
    let real = (folder as NSString).standardizingPath
    for (name, own) in ownCarrierFolders(carrierFolder: carrierFolder, real: false) {
        if real == own || real.hasPrefix(own + "/") {
            return Refusal(code: "folder.insideCarrier", params: ["folder": .string(name)], text: "That folder is inside Carrier's own \(name) folder; the chat never works there")
        }
    }
    return nil
}

/// `path` made absolute against `base` and tidied of `.` and `..`. Not `URL(relativeTo:).path`: on some Foundation versions that drops the base.
private func absolutePath(_ path: String, from base: String) -> String {
    URL(fileURLWithPath: path.hasPrefix("/") ? path : base + "/" + path).standardized.path
}

/// Whether `folder` (an existing, readable real path) is inside a git worktree linked to another repository.
private func isLinkedWorktree(_ folder: String) -> Bool {
    var dir = folder
    while true {
        let dotGit = (dir as NSString).appendingPathComponent(".git")
        var info = stat()
        if stat(dotGit, &info) == 0 {
            if (info.st_mode & S_IFMT) == S_IFDIR { return false }
            guard (info.st_mode & S_IFMT) == S_IFREG,
                  let text = try? String(contentsOfFile: dotGit, encoding: .utf8),
                  let line = text.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("gitdir:") })
            else { return false }
            let target = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
            guard target.isEmpty == false else { return false }
            let gitDir = absolutePath(target, from: dir)
            let commondir = (gitDir as NSString).appendingPathComponent("commondir")
            guard let common = try? String(contentsOfFile: commondir, encoding: .utf8) else { return false }
            let resolved = absolutePath(common.trimmingCharacters(in: .whitespacesAndNewlines), from: gitDir)
            return resolved != gitDir
        }
        let parent = (dir as NSString).deletingLastPathComponent
        if parent == dir || parent.isEmpty { return false }
        dir = parent
    }
}

/// Why `folder` cannot be added as a project, in words; nil when it can. The host's `checkProjectFolder` rule (src/sessions/folder.ts):
/// an existing, readable folder that is not inside Carrier's own folders (symlinks resolved) and not a worktree linked to another project. It reads this Mac's disk: only for a folder
/// that is on it (the Trash move of a project of this Mac's host); what the sheet asks of a folder, the host answers (`projectPlaceRefusal` and `workspace`).
public func projectFolderRefusal(_ folder: String, carrierFolder: String) -> Refusal? {
    func refusal(_ code: String, _ text: String) -> Refusal { Refusal(code: code, text: text) }
    guard folder.hasPrefix("/") else { return refusal("folder.notAbsolute", "The folder must be an absolute path") }
    guard let resolved = realpath(folder, nil) else {
        return errno == EACCES || errno == EPERM ? refusal("folder.unreadable", "That folder cannot be read") : refusal("folder.missing", "That folder does not exist")
    }
    let real = String(cString: resolved)
    free(resolved)
    var info = stat()
    guard stat(real, &info) == 0 else {
        return errno == EACCES || errno == EPERM ? refusal("folder.unreadable", "That folder cannot be read") : refusal("folder.missing", "That folder does not exist")
    }
    guard (info.st_mode & S_IFMT) == S_IFDIR else { return refusal("folder.notDirectory", "That path is not a folder") }
    guard access(real, R_OK | X_OK) == 0 else { return refusal("folder.unreadable", "That folder cannot be read") }
    for (name, own) in ownCarrierFolders(carrierFolder: carrierFolder) {
        if real == own || real.hasPrefix(own + "/") {
            return Refusal(code: "folder.projectInsideCarrier", params: ["folder": .string(name)], text: "That folder is inside Carrier's own \(name) folder; a project cannot live there")
        }
    }
    if isLinkedWorktree(real) { return refusal("folder.linkedWorktree", "That folder is a worktree linked to another project") }
    return nil
}

/// Why a folder cannot be a project by where it is, in words; nil when it can: it is not an absolute path, or it is Carrier's own `engine`, `state`, `logs`, `worktrees`, `pending` or `data` folder under the host's
/// `carrierFolder`, or inside one. Compared as written with no disk read; the host's `workspace` says the rest (that it is there, a folder, readable, a worktree linked to another project).
public func projectPlaceRefusal(_ folder: String, carrierFolder: String) -> Refusal? {
    guard folder.hasPrefix("/") else { return Refusal(code: "folder.notAbsolute", text: "The folder must be an absolute path") }
    let real = (folder as NSString).standardizingPath
    for (name, own) in ownCarrierFolders(carrierFolder: carrierFolder, real: false) where real == own || real.hasPrefix(own + "/") {
        return Refusal(code: "folder.projectInsideCarrier", params: ["folder": .string(name)], text: "That folder is inside Carrier's own \(name) folder; a project cannot live there")
    }
    return nil
}

/// The refusal for a folder the host says is a worktree linked to another project.
public let linkedWorktreeRefusal = Refusal(code: "folder.linkedWorktree", text: "That folder is a worktree linked to another project")

/// The folder of `worktrees/` a repository's worktrees live in: `<owner>/<repo>`, or `local/<folder name>` without a GitHub origin. The rule of
/// `worktreeDirectory` in src/sessions/names.ts, which `worktreePath` makes worktrees by; `worktree-clash.json` is the table both tests read.
public func worktreeDirectory(folder: String, repo: String?) -> String {
    repo ?? "local/" + (URL(fileURLWithPath: folder).standardized.path as NSString).lastPathComponent
}

/// Why adding `folder` (whose GitHub `owner/name` is `repo`, if any) would clash with one of `projects`, in words naming it; nil when it would not. A clash is
/// another project whose worktree directory is the same, compared without regard to case; the same folder is already a project, not a clash.
/// The twin of `checkWorktreeClash` in src/sessions/names.ts (ADR 0041); the folders are compared as `isSameSheetFolder` does, against the host's `home`.
public func worktreeClashRefusal(folder: String, repo: String?, among projects: [ProjectRow], home: String) -> Refusal? {
    let mine = worktreeDirectory(folder: folder, repo: repo)
    for project in projects where isSameSheetFolder(project.path, folder, home: home) == false {
        let theirs = worktreeDirectory(folder: project.path, repo: project.repo)
        if theirs.lowercased() == mine.lowercased() {
            return Refusal(
                code: "worktree.folderShared", params: ["project": .string(project.name), "directory": .string(theirs)],
                text: "The worktrees of \(project.name) already use the folder \(theirs); two projects cannot share it")
        }
    }
    return nil
}

private func currentConfigURL() -> URL { URL(fileURLWithPath: configFilePath()) }

/// The config file's bytes, read each time so a change in the file is followed; nil when it cannot be read.
public func currentConfig() -> Data? { try? Data(contentsOf: currentConfigURL()) }

/// The Carrier folder the app works with: `CARRIER_HOME` in its own environment, else `~/.carrier`.
public func currentCarrierFolder() -> String { carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()) }

private func currentSessionsConfigURL() -> URL { URL(fileURLWithPath: CarrierPlaces().sessionsConfig) }

/// The chat's `sessions.json`, read each time; nil when it is not there, an error when it is there and cannot be read.
public func currentSessionsConfig() throws -> Data? {
    let url = currentSessionsConfigURL()
    return FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
}

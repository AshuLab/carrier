import CryptoKit
import Foundation

// What the fixture host answers for `hostInfo`, `listProjects` and `listDirectory`: where it is (a made-up Mac), the entries of the scratch home's `projects.json` with what it finds
// in each folder, and the folders of `chat-directories.json` (a made-up tree) or, inside the scratch home, the real ones. This is the only Swift code that reads a project's folder.

/// The home the fixture host says it has: a made-up Mac, so a path is shown the way a person's would be.
let fixtureHostHome = "/Users/demo"

/// The id This Mac's fixture server says in `hostInfo`: the host of `hosts.json` that says the same one is This Mac again (`--fixture-hosts`).
public let fixtureThisMacServerId = "5e1f0000-0000-4000-8000-000000000001"

extension FixtureServer {
    /// `hostInfo`: the projects folder follows `sessions.json` of the scratch home, as the real host's does after Change….
    func hostInfo(_ id: Int) -> Data {
        let sessions = try? Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: home).sessionsConfig))
        return Self.answer(id, [
            "home": fixtureHostHome, "projectsFolder": projectsFolder(sessionsJSON: sessions, carrierFolder: home, home: fixtureHostHome), "carrierFolder": home, "hostname": "fixture-mac", "serverId": fixtureThisMacServerId,
        ])
    }

    /// What `listProjects` lists: each entry of the scratch `projects.json` as the file has it, with `status`, `isGit` and `repo` read from its folder, and a digest of them as the revision, as the real host gives one; nil when the file does not match
    /// or cannot be read.
    func projectsListing() -> (projects: [[String: Any]], rev: String)? {
        guard let entries = try? ProjectsFile(folder: home).read(bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US")) else { return nil }
        let projects = entries.map { entry -> [String: Any] in
            let folder = (entry.path as NSString).expandingTildeInPath
            var isFolder: ObjCBool = false
            let there = FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder) && isFolder.boolValue
            var listed = entry.json
            listed["status"] = there ? "ok" : "notFound"
            listed["isGit"] = FileManager.default.fileExists(atPath: folder + "/.git")
            listed["repo"] = fixtureOriginRepo(ofFolder: folder) ?? NSNull()
            return listed
        }
        let body = (try? JSONSerialization.data(withJSONObject: projects, options: .sortedKeys)) ?? Data()
        return (projects, SHA256.hash(data: body).prefix(8).map { String(format: "%02x", $0) }.joined())
    }

    /// `listProjects`: the listing with its revision; a file that does not match is refused as `config.problem`.
    func listProjects(_ id: Int) -> Data {
        do { _ = try ProjectsFile(folder: home).read(bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US")) } catch ProjectsFileError.invalid(let found) {
            let first = found.first ?? ProjectsProblem(path: "(file)", message: "does not match")
            return Self.refused(id, "config.problem", "projects.json: \(first.path) \(first.message)", ["path": .string(first.path), "problem": "custom"])
        } catch {
            return Self.refused(id, "config.problem", "projects.json cannot be read", ["path": "(file)", "problem": "unreadable"])
        }
        guard let listing = projectsListing() else { return Self.refused(id, "config.problem", "projects.json cannot be read", ["path": "(file)", "problem": "unreadable"]) }
        return Self.answer(id, ["rev": listing.rev, "projects": listing.projects])
    }

    /// `listDirectory`: the golden tree (`chat-directories.json`, the folders by their absolute path, with a hidden one, a repository, a nested level, an empty folder and one that cannot be read) and, inside the scratch home, the real folders; any other path is a folder that does not exist.
    func listDirectory(_ id: Int, _ asked: String) -> Data {
        let expanded = asked == "~" ? fixtureHostHome : asked.hasPrefix("~/") ? fixtureHostHome + asked.dropFirst() : asked
        guard expanded.hasPrefix("/") else { return Self.refused(id, "folder.notAbsolute", "The folder must be an absolute path") }
        let path = URL(fileURLWithPath: expanded).standardized.path
        let listed: [[String: Any]]
        if let golden = chatDirectories[path] {
            // a folder of the tree the host would refuse to read (`"error": "folder.unreadable"`): the browser's failure state
            if let code = golden["error"] as? String { return Self.refused(id, code, "That folder cannot be read") }
            listed = (golden["entries"] as? [[String: Any]] ?? []).map { ["name": $0["name"] as? String ?? "", "path": (path == "/" ? "" : path) + "/" + ($0["name"] as? String ?? ""), "git": $0["git"] as? Bool ?? false] }
        } else if path == home || path.hasPrefix(home + "/") {
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { return Self.refused(id, "folder.missing", "That folder does not exist") }
            guard isFolder.boolValue else { return Self.refused(id, "folder.notDirectory", "That path is not a folder") }
            listed = ((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []).filter {
                var inner: ObjCBool = false
                return FileManager.default.fileExists(atPath: path + "/" + $0, isDirectory: &inner) && inner.boolValue
            }.map { ["name": $0, "path": path + "/" + $0, "git": FileManager.default.fileExists(atPath: path + "/" + $0 + "/.git")] }
        } else {
            return Self.refused(id, "folder.missing", "That folder does not exist")
        }
        let entries = listed.sorted { ($0["name"] as? String ?? "").localizedCaseInsensitiveCompare($1["name"] as? String ?? "") == .orderedAscending }
            .map { entry -> [String: Any] in var entry = entry; entry["hidden"] = (entry["name"] as? String ?? "").hasPrefix("."); return entry }
        let parent = (path as NSString).deletingLastPathComponent
        return Self.answer(id, ["path": path, "parent": path == "/" ? NSNull() : parent as Any, "truncated": false, "entries": entries])
    }
}

/// The GitHub `owner/name` of the `origin` of the repository at `folder`, read from its `.git/config` (the fixture host's own reading); nil when it is not a repository, has no `origin`, or `origin` is not GitHub's.
func fixtureOriginRepo(ofFolder folder: String) -> String? {
    guard let text = try? String(contentsOfFile: folder + "/.git/config", encoding: .utf8) else { return nil }
    var inOrigin = false
    for raw in text.split(whereSeparator: \.isNewline) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("[") { inOrigin = line.replacingOccurrences(of: " ", with: "") == "[remote\"origin\"]"; continue }
        guard inOrigin, line.hasPrefix("url") else { continue }
        let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, parts[0] == "url" { return gitHubRepo(fromRemote: parts[1]) }
    }
    return nil
}

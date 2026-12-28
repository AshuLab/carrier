import Foundation
import Testing
@testable import CarrierCore

// What the Projects page does with the clones the host runs (docs/specs/projects.md, Scope 4): the row of a clone, and the model that keeps them.

/// A sessions service that answers only the clone requests, from a list it keeps as the real one does.
final class CloneHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var clones: [ProjectClone]
    var failure: Error?
    private(set) var started: [(repo: String, parent: String?)] = []
    /// The repositories that are projects already, by `owner/name` with their folder: the host answers `alreadyProject` for them and starts nothing, as the real one does.
    var projectFolders: [String: String] = [:]
    private(set) var asked = 0
    /// What `newProject` was asked, and the entry the real host would write (the file of `registerIn`), so the model finds the project after.
    private(set) var made: [(name: String, parent: String?)] = []
    var registerIn: ProjectsFile?
    init(_ clones: [ProjectClone] = []) {
        self.clones = clones
        writes = nil
    }
    /// The Carrier folder the project requests write, as the fixture host does (`applyProjectsChange`); with none, `changeProjects` is refused.
    private let writes: String?
    /// The project requests the model sent, in order.
    private(set) var changes: [ProjectsChange] = []
    init(writing folder: String) {
        clones = []
        writes = folder
    }
    func changeProjects(_ change: ProjectsChange) async throws -> ProjectsChanged {
        lock.withLock { changes.append(change) }
        if let failure { throw failure }
        guard let writes else { throw ControlError.closed }
        let (data, refusal) = applyProjectsChange(change, home: writes)
        if let refusal { throw ControlError.remote(refusal) }
        return try JSONDecoder().decode(ProjectsChanged.self, from: JSONSerialization.data(withJSONObject: data ?? [:]))
    }
    /// What blocks `deleteProjectFolder`, and the paths it was asked for.
    var blockers: [ProjectDeleteBlocker] = []
    private(set) var deletesAsked: [String] = []
    func deleteProjectFolder(path: String) async throws -> [ProjectDeleteBlocker] {
        lock.withLock { deletesAsked.append(path) }
        if let failure { throw failure }
        if blockers.isEmpty, let writes { try fixtureEditProjects(home: writes) { $0.removeAll { $0["path"] as? String == path } } }
        return blockers
    }
    /// The images `setProjectIconImage` was given, by path; it writes the entry as the host does, under a name of its own, with the colour and the mark cleared.
    private(set) var images: [(path: String, image: ProjectIconImage)] = []
    func setProjectIconImage(path: String, image: ProjectIconImage) async throws {
        lock.withLock { images.append((path, image)) }
        if let failure { throw failure }
        guard let writes else { throw ControlError.closed }
        try fixtureEditProjects(home: writes) { projects in
            guard let at = projects.firstIndex(where: { $0["path"] as? String == path }) else { return }
            projects[at]["icon"] = ["image": UUID().uuidString.lowercased() + (image.mime == .png ? ".png" : ".jpg")]
        }
    }
    /// The repositories the host's engine watches, whether it runs and what it answers to a change; `watchesAsked` are the calls, as "watch owner/name" or "unwatch owner/name".
    var watched: [String] = []
    var engineRunning = true
    var engineOutcome = ReloadOutcome.applied
    private(set) var watchesAsked: [String] = []
    func listWatchedRepos() async throws -> WatchedRepos {
        if let failure { throw failure }
        return WatchedRepos(repos: watched, engineRunning: engineRunning)
    }
    func watchProject(_ repo: String) async throws -> WatchedReposSaved {
        lock.withLock { watchesAsked.append("watch " + repo) }
        if let failure { throw failure }
        if isWatched(repo, in: watched) == false { watched.append(repo) }
        return WatchedReposSaved(repos: watched, outcome: engineOutcome)
    }
    func unwatchProject(_ repo: String) async throws -> WatchedReposSaved {
        lock.withLock { watchesAsked.append("unwatch " + repo) }
        if let failure { throw failure }
        watched.removeAll { $0.lowercased() == repo.lowercased() }
        return WatchedReposSaved(repos: watched, outcome: engineOutcome)
    }
    /// The picture `getProjectIconImage` answers for every project (nil: none), and how many times it was asked.
    var iconImage: ProjectIconImage?
    private(set) var iconAsks = 0
    func getProjectIconImage(path: String) async throws -> ProjectIconImage? {
        lock.withLock { iconAsks += 1 }
        if let failure { throw failure }
        return iconImage
    }
    var current: [ProjectClone] { get { lock.withLock { clones } } set { lock.withLock { clones = newValue } } }

    func cloneProject(_ repo: String, into parent: String?) async throws -> ProjectClone {
        if let failure { throw failure }
        if let folder = projectFolders[repo] { return ProjectClone(repo: repo, folder: folder, state: .alreadyProject) }
        let clone = ProjectClone(repo: repo, folder: (parent ?? "/projects") + "/" + repo, state: .cloning)
        lock.withLock { started.append((repo, parent)); clones.append(clone) }
        return clone
    }
    func newProject(_ name: String, into parent: String?) async throws -> String {
        if let failure { throw failure }
        lock.withLock { made.append((name, parent)) }
        let folder = (parent ?? "/projects") + "/local/" + name
        if let registerIn { try registerIn.add(folder: folder) }
        return folder
    }
    func listProjectClones() async throws -> [ProjectClone] {
        lock.withLock { asked += 1 }
        if let failure { throw failure }
        return current
    }
    /// What `listProjectWorktrees` answers, by folder; a folder not listed is refused in its own entry, as the host refuses one that is not there.
    var worktrees: [String: ProjectWorktrees] = [:]
    /// The folders each `listProjectWorktrees` asked, in order.
    private(set) var worktreesAsked: [[String]] = []
    func listProjectWorktrees(_ folders: [String]) async throws -> [ProjectWorktreesOf] {
        lock.withLock { worktreesAsked.append(folders) }
        if let failure { throw failure }
        return folders.map { folder in
            guard let reply = lock.withLock({ worktrees[folder] }) else { return ProjectWorktreesOf(folder: folder, outcome: .refused(Refusal(code: "folder.missing", text: "That folder does not exist"))) }
            return ProjectWorktreesOf(folder: folder, outcome: .listed(reply))
        }
    }
    /// What `listProjectDisk` was asked, and what it answers from the folders and the refresh.
    private(set) var diskAsked: [(folders: [String], refresh: ProjectDiskRefresh)] = []
    var diskAnswer: @Sendable ([String], ProjectDiskRefresh) -> ProjectDiskReply = { _, _ in ProjectDiskReply(projects: []) }
    func listProjectDisk(_ folders: [String], refresh: ProjectDiskRefresh) async throws -> ProjectDiskReply {
        lock.withLock { diskAsked.append((folders, refresh)) }
        if let failure { throw failure }
        return diskAnswer(folders, refresh)
    }
    func dismissClone(_ repo: String) async throws -> [ProjectClone] {
        lock.withLock { clones.removeAll { $0.repo == repo && $0.state == .failed } }
        return current
    }

    /// What the host says of itself (`hostInfo`); `carrierFolder` is the folder it writes when it has one. nil refuses.
    var info: HostInfo?
    /// The GitHub `owner/name` the host reads from a folder's origin: by default the `.git/config` of the folder, as the fixture host does.
    var repoOf: (String) -> String? = { fixtureOriginRepo(ofFolder: $0) }
    /// The listings `listDirectory` answers by path; a path not listed is a folder that does not exist.
    var directories: [String: DirectoryListing] = [:]
    private(set) var listed = 0
    private(set) var listedDirectories: [String] = []
    /// Why `listProjects` or `listDirectory` fails, when they do (`failure` fails every request).
    var listFailure: Error?

    func hostInfo() async throws -> HostInfo {
        if let failure { throw failure }
        if let info { return info }
        guard let writes else { throw ControlError.closed }
        let sessions = try? Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: writes).sessionsConfig))
        return HostInfo(home: "/Users/x", projectsFolder: projectsFolder(sessionsJSON: sessions, carrierFolder: writes, home: "/Users/x"), carrierFolder: writes, hostname: "mac")
    }

    /// The entries of the `projects.json` of the folder it writes, with what the real host reads from each folder (there or not, `.git`, the origin's repository); a file that does not match is refused as `config.problem`.
    func listProjects() async throws -> [HostProject] {
        lock.withLock { listed += 1 }
        if let failure { throw failure }
        if let listFailure { throw listFailure }
        guard let writes else { throw ControlError.closed }
        let entries: [ProjectEntry]
        do { entries = try ProjectsFile(folder: writes).read(bundle: english.bundle, locale: english.locale) } catch ProjectsFileError.invalid(let found) {
            let first = found[0]
            let ofFile = first.path == "(file)" || first.path == "(root)"
            throw ControlError.remote(Refusal(
                code: "config.problem", params: ["path": .string(first.path), "problem": ofFile && first.message.contains("JSON") ? "notJson" : "custom"],
                text: ofFile ? "projects.json \(first.message)" : "projects.json: \(first.path) \(first.message)"))
        }
        return entries.map { entry in
            let folder = (entry.path as NSString).expandingTildeInPath
            var isFolder: ObjCBool = false
            let there = FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder) && isFolder.boolValue
            return HostProject(entry: entry, found: there, isGit: FileManager.default.fileExists(atPath: folder + "/.git"), repo: repoOf(folder))
        }
    }

    func listDirectory(_ path: String) async throws -> DirectoryListing {
        lock.withLock { listedDirectories.append(path) }
        if let failure { throw failure }
        if let listFailure { throw listFailure }
        guard let listing = directories[path] else { throw ControlError.remote(Refusal(code: "folder.missing", text: "That folder does not exist")) }
        return listing
    }

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    /// A folder that is there, as the host reads it: its origin's repository, whether it is a git repository and whether it is a worktree linked to another project (its `.git` is a file). The refusals are
    /// the real host's: `folder.notAbsolute`, `folder.missing`, `folder.notDirectory` and `folder.unreadable`.
    func workspace(_ folder: String) async throws -> WorkspaceInfo {
        func refuse(_ code: String, _ words: String) -> ControlError { .remote(Refusal(code: code, text: words)) }
        guard folder.hasPrefix("/") else { throw refuse("folder.notAbsolute", "The folder must be an absolute path") }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory) else { throw refuse("folder.missing", "That folder does not exist") }
        guard isDirectory.boolValue else { throw refuse("folder.notDirectory", "That path is not a folder") }
        guard FileManager.default.isReadableFile(atPath: folder), FileManager.default.isExecutableFile(atPath: folder) else { throw refuse("folder.unreadable", "That folder cannot be read") }
        var gitIsDirectory: ObjCBool = false
        let hasGit = FileManager.default.fileExists(atPath: folder + "/.git", isDirectory: &gitIsDirectory)
        let repo = repoOf(folder).flatMap { found -> WorkspaceInfo.Repo? in
            let parts = found.split(separator: "/").map(String.init)
            return parts.count == 2 ? WorkspaceInfo.Repo(owner: parts[0], name: parts[1]) : nil
        }
        return WorkspaceInfo(folder: folder, git: hasGit, linkedWorktree: hasGit && gitIsDirectory.boolValue == false, repo: repo)
    }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func send(_ id: String, _ text: String, command: String?) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}
}

extension ProjectsFile {
    /// Adds `folder` as a project of origin `added`, as the host does (`applyProjectsChange`), for a test that needs one in the file.
    func add(folder: String) throws {
        if let refusal = applyProjectsChange(.add(folder: folder), home: self.folder).refusal { throw ControlError.remote(refusal) }
    }
}

/// The rows of `entries` as a host on this Mac would list them: the folder there or not, a git repository or not (read from the disk of the test), and the repository `remote` says.
func testRows(_ entries: [ProjectEntry], remote: (String) -> String? = { _ in nil }) -> [ProjectRow] {
    projectRows(entries.map { entry in
        let folder = (entry.path as NSString).expandingTildeInPath
        return HostProject(entry: entry, found: projectFolderExists(folder), isGit: FileManager.default.fileExists(atPath: folder + "/.git"), repo: remote(entry.path))
    })
}

/// A model over `host` in the language of the English bundle, whose host is this Mac's; `repo` is what the host reads as the repository of a folder (the folder's `.git/config` when it is not given).
@MainActor func projectsModel(_ host: CloneHost, repo: ((String) -> String?)? = nil, local: Bool = true) -> ProjectsModel {
    if let repo { host.repoOf = repo }
    return ProjectsModel(host: host, bundle: english.bundle, locale: english.locale, isLocal: { local }, name: { "Mac" })
}

private func temporaryFolder() throws -> String {
    let folder = NSTemporaryDirectory() + "carrier-clones-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

@Test func aCloneRowIsNamedAsTheRepositoryShowsGitsProgressAndCannotBeOpened() {
    let running = ProjectRow(clone: ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .cloning, progress: "Receiving objects: 45%"))
    #expect(running.name == "web" && running.repo == "acme/web" && running.path == "/p/acme/web")
    #expect(running.line(bundle: english.bundle, locale: english.locale) == "Receiving objects: 45%" && running.isOpenable == false)
    #expect(ProjectRow(clone: ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .cloning)).line(bundle: english.bundle, locale: english.locale) == "Cloning…")
    let failed = ProjectRow(clone: ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .failed, error: "git could not clone acme/web"))
    #expect(failed.line(bundle: english.bundle, locale: english.locale) == "git could not clone acme/web" && failed.isOpenable == false)
    // a project is open as ever
    #expect(ProjectRow(path: "/p/x", name: "x", repo: nil).isOpenable)
}

@MainActor @Test func startingACloneShowsItInTheListAtOnceAndNeverWritesTheFileOrWatchesIt() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost()
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    let started = try await model.startClone("acme/web", into: "/work")
    #expect(started.folder == "/work/acme/web")
    #expect(host.started.map(\.repo) == ["acme/web"] && host.started.map(\.parent) == ["/work"])
    // it is a row of the list, not yet a project
    #expect(model.cloneRows.map(\.name) == ["web"] && model.rows.isEmpty)
    #expect(FileManager.default.fileExists(atPath: ProjectsFile(folder: folder).url.path) == false)
    // starting it again is the same clone
    try await model.startClone("acme/web", into: nil)
    #expect(model.cloneRows.count == 1)
}

@MainActor @Test func theHostsRefusalReachesTheSheetInItsWordsAndLeavesTheListAlone() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost()
    host.failure = ControlError.remote(.words("acme/web is already a project"))
    let model = projectsModel(host, repo: { _ in nil })
    await #expect(throws: ControlError.remote(.words("acme/web is already a project"))) { try await model.startClone("acme/web", into: nil) }
    #expect(model.cloneRows.isEmpty)
}

@MainActor @Test func aCloneThatEndsBecomesAProjectWhenTheHostStopsListingIt() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let file = ProjectsFile(folder: folder)
    let host = CloneHost(writing: folder)
    host.current = [ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .cloning, progress: "Receiving objects: 10%")]
    let model = projectsModel(host, repo: { _ in nil })
    let following = Task { await model.follow(every: .milliseconds(10)) }
    defer { following.cancel() }
    func wait(_ done: () -> Bool) async { for _ in 0..<3000 where done() == false { try? await Task.sleep(for: .milliseconds(10)) } }
    await wait { model.cloneRows.first?.line(bundle: english.bundle, locale: english.locale) == "Receiving objects: 10%" }
    host.current = [ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .cloning, progress: "Receiving objects: 80%")]
    await wait { model.cloneRows.first?.line(bundle: english.bundle, locale: english.locale) == "Receiving objects: 80%" }
    #expect(model.cloneRows.first?.line(bundle: english.bundle, locale: english.locale) == "Receiving objects: 80%")
    // the host writes the entry, then stops listing the clone: the project is there when the clone is gone
    try Data(#"{"projects":[{"path":"/p/acme/web","origin":"cloned"}]}"#.utf8).write(to: file.url, options: .atomic)
    host.current = []
    await wait { model.cloneRows.isEmpty && model.rows.count == 1 }
    #expect(model.cloneRows.isEmpty && model.rows.map(\.path) == ["/p/acme/web"])
}

@MainActor @Test func aFailedCloneStaysWithItsReasonUntilItIsDismissedAndIsNotPolledAgain() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost([ProjectClone(repo: "acme/web", folder: "/p/acme/web", state: .failed, error: "git could not clone acme/web")])
    let model = projectsModel(host, repo: { _ in nil })
    let following = Task { await model.follow(every: .milliseconds(10)) }
    func wait(_ done: () -> Bool) async { for _ in 0..<3000 where done() == false { try? await Task.sleep(for: .milliseconds(10)) } }
    await wait { model.cloneRows.count == 1 }
    #expect(model.cloneRows.first?.line(bundle: english.bundle, locale: english.locale) == "git could not clone acme/web")
    // a failure is asked for once: nothing is running, so the page does not keep talking to the host
    try await Task.sleep(for: .milliseconds(150))
    following.cancel()
    #expect(host.asked == 1)
    await model.dismissClone("acme/web")
    #expect(model.cloneRows.isEmpty)
}

// MARK: a new project (docs/specs/projects.md, Scope 5)

@MainActor @Test func aNewProjectIsAskedOfTheHostAndIsInTheListWhenItAnswers() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let file = ProjectsFile(folder: folder)
    let host = CloneHost(writing: folder)
    host.registerIn = file
    let model = projectsModel(host, repo: { _ in nil })
    #expect(model.rows.isEmpty)
    let made = try await model.createProject("my-app", into: "/Volumes/work")
    #expect(made == "/Volumes/work/local/my-app")
    #expect(host.made.count == 1 && host.made[0].name == "my-app" && host.made[0].parent == "/Volumes/work")
    // the page can open it at once: the file was read again after the answer
    #expect(model.rows.map(\.path) == ["/Volumes/work/local/my-app"])
}

@MainActor @Test func aRefusedNewProjectThrowsTheHostsWordsAndLeavesTheListAlone() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost()
    host.failure = ControlError.remote(.words("mine is already a project; choose another name"))
    let model = projectsModel(host, repo: { _ in nil })
    await #expect(throws: ControlError.remote(.words("mine is already a project; choose another name"))) { _ = try await model.createProject("mine", into: nil) }
    #expect(model.rows.isEmpty)
}

@MainActor @Test func aFolderInTheHostsListingOrAProjectOfTheListTakesTheNameOfANewOne() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let file = ProjectsFile(folder: folder)
    try file.add(folder: "/Users/x/proj/local/gone")
    let host = CloneHost(writing: file.folder)
    host.directories["/Users/x/proj/local"] = DirectoryListing(path: "/Users/x/proj/local", parent: "/Users/x/proj", entries: [DirectoryEntry(name: "Mine", path: "/Users/x/proj/local/Mine", git: false, hidden: false)])
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    // a project whose folder is gone still holds its path
    #expect(await model.checkNewProjectName("gone", into: "/Users/x/proj") == .taken)
    // a folder the host lists, whatever its case
    #expect(await model.checkNewProjectName("mine", into: "/Users/x/proj") == .taken)
    #expect(await model.checkNewProjectName("free", into: "/Users/x/proj") == .free)
    // as the form has it typed: a name that cannot be used asks nothing, a usable one is being checked and then has its answer
    var said: [NewProjectNameCheck] = []
    await model.checkTypedProjectName("no spaces", into: "/Users/x/proj", pause: .zero) { said.append($0) }
    await model.checkTypedProjectName("mine", into: "/Users/x/proj", pause: .zero) { said.append($0) }
    #expect(said == [.idle, .checking, .taken])
    // typed over before the pause ends: the old name's answer is never said
    said = []
    let old = Task { await model.checkTypedProjectName("mine", into: "/Users/x/proj", pause: .seconds(60)) { said.append($0) } }
    while said.isEmpty { await Task.yield() }
    old.cancel()
    await old.value
    #expect(said == [.checking])
    // a parent the host does not have yet is free, and a listing it cannot give is unknown (the host refuses a taken name itself)
    #expect(await model.checkNewProjectName("free", into: "/Users/x/none") == .free)
    host.listFailure = ControlError.timeout
    #expect(await model.checkNewProjectName("free", into: "/Users/x/proj") == .unknown)
}

@MainActor @Test func aRepositoryThatIsAlreadyAProjectIsNotAClone() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost()
    host.projectFolders["acme/web"] = "/work/web"
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    let answer = try await model.startClone("acme/web", into: nil)
    // the answer is that project's folder, and nothing is listed as cloning, started or written
    #expect(answer.state == .alreadyProject && answer.folder == "/work/web")
    #expect(model.cloneRows.isEmpty && model.clones.isEmpty && host.started.isEmpty)
    #expect(FileManager.default.fileExists(atPath: ProjectsFile(folder: folder).url.path) == false)
}

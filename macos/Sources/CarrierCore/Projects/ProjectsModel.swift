import CoreGraphics
import Foundation
import Observation

/// The projects the host keeps, kept in step with it: the rows come from `listProjects` and nothing is read from this Mac's disk (ADR 0069), so the page and the sheets show the
/// server the app is connected to, local or remote. It follows what another process writes by asking again. A `projects.json` that does not match its schema gives no rows and its
/// problem; a host that cannot answer leaves the last rows and says so in `hostProblem`. A change is a request to the sessions service, or to `carrier config` when the host cannot take
/// it (ProjectsRequests.swift): the app never writes the file, and each change waits for the answer.
@MainActor @Observable public final class ProjectsModel {
    public internal(set) var rows: [ProjectRow] = []
    public private(set) var problems: [ProjectsProblem] = []
    /// Why the host could not be read at the last turn, in words (not answering, or older than the app); nil when it answered. The rows stay as they were.
    public private(set) var hostProblem: String?
    /// Whether the host has been asked at least once (it answered or said why not): until then a page shows its projects as being read.
    public private(set) var loaded = false
    /// Why the last add could not be written, when it could not.
    public internal(set) var failure: String?
    /// Where the host is, as it last said (`hostInfo`); nil until it has.
    public private(set) var info: HostInfo?
    /// Why the last Change… of the default folder was refused, in words; the old folder stands.
    public private(set) var projectsFolderProblem: String?
    /// The clones the host runs or that failed, as it last said (`refreshClones`).
    public private(set) var clones: [ProjectClone] = []
    /// What the host last said each project folder takes on disk, by the folder with `~` expanded; a project never measured is not here.
    public internal(set) var disk: [String: ProjectDiskFigure] = [:]
    /// The project folders (with `~` expanded) whose worktrees the host last said hold work that is not pushed (`refreshUnpushed`).
    public private(set) var unpushed: Set<String> = []
    /// The project folders the host has queued or is measuring, as it last said.
    public private(set) var measuring: Set<String> = []
    @ObservationIgnored let host: SessionsHost
    /// Whether the host is this Mac's (the active server is the local one): only then are an icon image, a folder dropped from Finder and the Trash move possible.
    @ObservationIgnored private let isLocal: () -> Bool
    /// The language of the words the model says (the failures and the problems): the app's, unless a test says another.
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale

    /// Where new clones and new projects go by default (the host's `projectsFolder`); empty until the host has said.
    public var projectsPath: String { info?.projectsFolder ?? "" }
    /// What `~` means on the host; empty until it has said, and a path is then shown as it is.
    public var home: String { info?.home ?? "" }
    /// The host's Carrier folder; empty until it has said.
    public var carrierFolder: String { info?.carrierFolder ?? "" }
    /// Whether the host is this Mac's: the app's own files (an icon image, a folder from Finder, the Trash) are the host's only then.
    public var hostIsHere: Bool { isLocal() }

    public init(host: SessionsHost = SessionsClient(), bundle: Bundle? = nil, locale: Locale = .current, isLocal: @escaping () -> Bool = { ServerRegistry.shared.activeIsLocal }) {
        self.bundle = bundle
        self.locale = locale
        self.host = host
        self.isLocal = isLocal
    }

    /// The icon images live in the Carrier folder of this Mac, which is the host's only when the host is this Mac.
    var imageStore: ProjectIconStore? { isLocal() ? info.map { ProjectIconStore(folder: $0.carrierFolder) } : nil }

    /// Asks the host where it is and for its projects; the rows, problems and the host's state change only when they differ, so the page is not drawn again for nothing.
    /// A host that cannot answer leaves the rows as they were and says why in `hostProblem`; a `projects.json` that does not match leaves no rows and its problem.
    public func refresh() async {
        async let asked = try? await host.hostInfo()
        var newProblems: [ProjectsProblem] = []
        var newHostProblem: String?
        do {
            let listed = try await host.listProjects()
            let next = projectRows(listed, imagesAreHere: isLocal())
            if rows != next { rows = next }
        } catch ControlError.remote(let refusal) where refusal.has("config.problem") {
            newProblems = [problem(of: refusal)]
            if rows.isEmpty == false { rows = [] }
        } catch {
            newHostProblem = readWords(error)
        }
        if let said = await asked, said != info { info = said }
        if problems != newProblems { problems = newProblems }
        if hostProblem != newHostProblem { hostProblem = newHostProblem }
        if loaded == false { loaded = true }
    }

    /// The problem a refusal of `config.problem` names: the field and what is wrong with it, in the host's words (`projects.json: <field> <what>`); a file that is not JSON is said in the app's language.
    private func problem(of refusal: Refusal) -> ProjectsProblem {
        let path = { if case .string(let text)? = refusal.params["path"] { text } else { "(file)" } }()
        if refusal.params["problem"] == .string("notJson") { return ProjectsProblem(path: "(file)", message: Copy.projectsProblemInvalidJson(bundle: bundle, locale: locale)) }
        for prefix in ["projects.json: \(path) ", "projects.json "] where refusal.text.hasPrefix(prefix) {
            return ProjectsProblem(path: path, message: String(refusal.text.dropFirst(prefix.count)))
        }
        return ProjectsProblem(path: path, message: refusal.text)
    }

    /// The words for a host that could not be read: older than the app, or not answering.
    private func readWords(_ error: Error) -> String {
        if case ControlError.remote(let refusal) = error {
            if refusal.isHostLacking("listProjects") || refusal.isHostLacking("hostInfo") { return Refusal.projectsNeedNewerHost.shown(bundle: bundle, locale: locale) }
            return refusal.shown(bundle: bundle, locale: locale)
        }
        return Refusal.hostNotAnswering.shown(bundle: bundle, locale: locale)
    }

    /// How long to wait between two readings: `local` for a host on this Mac, and never less than 15 seconds for a remote one, which is not asked every second.
    public nonisolated static func interval(local: Duration, hostIsLocal: Bool) -> Duration { hostIsLocal ? local : max(local, .seconds(15)) }

    /// Reads now and then again each `interval`, until the task is cancelled; `interval` is the pace for a host on this Mac, and a remote one is asked less often (`interval(local:hostIsLocal:)`),
    /// chosen at each turn because the person may change server. The host is asked for its clones once, and again at each turn only while one is running, so a page with none open does not
    /// talk to it. ponytail: a poll of a small list, which also sees an edit made in place; a push from the host if it ever costs.
    public func follow(every interval: Duration = .seconds(1)) async {
        // the projects first: the figures are asked of their folders
        await refresh()
        await refreshClones()
        // the figures the host has, and the projects it has not measured for a day are measured again, one at a time, in the background
        await refreshDisk(.stale)
        while Task.isCancelled == false {
            try? await Task.sleep(for: Self.interval(local: interval, hostIsLocal: isLocal()))
            await refresh()
            if clones.contains(where: { $0.state == .cloning }) { await refreshClones() }
            if measuring.isEmpty == false { await refreshDisk(.read, of: Array(measuring)) }
        }
    }

    /// Asks the host what `paths` (the projects whose folder is there, when nil) take on disk, and for it to measure as `refresh` says; keeps the figures it answers and
    /// which of those folders it has queued. A host that does not answer leaves what was known: the figures are the host's, and a dash is all the page has to say.
    public func refreshDisk(_ refresh: ProjectDiskRefresh, of paths: [String]? = nil) async {
        let folders = (paths ?? rows.filter { $0.status == .ready }.map(\.path)).map { hostFolder($0, home: home) }
        guard folders.isEmpty == false, let reply = try? await host.projectDisk(folders, refresh: refresh) else { return }
        for figure in reply.projects where figure.bytes != nil && disk[figure.folder] != figure { disk[figure.folder] = figure }
        let queued = measuring.subtracting(folders).union(reply.measuring)
        if queued != measuring { measuring = queued }
    }

    /// Asks the host, one project after another, for the worktrees of those whose folder is there and is a repository, and keeps which hold work that is not pushed. A project the
    /// host cannot answer for (an older host, a folder it refuses) keeps what was known: the row says nothing it does not know.
    public func refreshUnpushed() async {
        for row in rows where row.status == .ready && row.isGit {
            guard let reply = try? await worktrees(of: row.path) else { continue }
            let folder = hostFolder(row.path, home: home)
            if reply.worktrees.hasUnpushedWork { unpushed.insert(folder) } else { unpushed.remove(folder) }
        }
    }

    /// The worktrees of a project, as the host lists them (`projectWorktrees`); the host is asked about the folder as written, `~` expanded.
    public func worktrees(of path: String) async throws -> ProjectWorktrees {
        try await host.projectWorktrees(hostFolder(path, home: home))
    }

    /// Removes the folder of one worktree of a project (the host keeps its branch and its session); throws the host's words when it refuses.
    public func removeWorktree(_ worktree: String, of path: String) async throws {
        try await host.removeProjectWorktree(hostFolder(path, home: home), path: worktree)
    }

    /// What Clean up would remove from a project and skip, or with `run` what it removed and skipped.
    public func cleanUpWorktrees(of path: String, run: Bool) async throws -> ProjectCleanup {
        try await host.cleanProjectWorktrees(hostFolder(path, home: home), run: run)
    }

    /// Asks the host again, just now, what a project holds and which sessions it has, and what that says of deleting it from disk (`projectDeletionCheck`);
    /// `worktrees` are the folders the Trash move takes with the project's. Throws the host's words when it cannot answer: nothing is deleted on a guess.
    public func deletionCheck(of path: String) async throws -> (check: ProjectDeletionCheck, worktrees: [String]) {
        var reply = try await worktrees(of: path)
        // only the sessions' worktrees go to the Trash with the project; an epic's is the engine's and one the person made is theirs
        reply = ProjectWorktrees(main: reply.main, worktrees: reply.worktrees.filter { $0.kind == .session })
        let sessions = try await host.list(archived: false)
        return (projectDeletionCheck(path: path, reply: reply, sessions: sessions, bundle: bundle, locale: locale), reply.worktrees.map(\.path))
    }

    /// Moves the project's folder and `worktrees` to the Trash and, only when that worked, takes the project out of the list. A folder that cannot be moved
    /// throws its reason and leaves the project, its folders and the sessions as they were.
    public func deleteFromDisk(path: String, worktrees: [String], trash: (URL) throws -> URL = systemTrash) async throws {
        // the question only offers it for what Carrier made, and this is the last place that can say no
        guard let entry = rows.first(where: { $0.path == path }), canDeleteFromDisk(origin: entry.origin) else {
            throw ProjectTrashError(words: Copy.projectsDeleteOnlyMade(bundle: bundle, locale: locale))
        }
        // the Trash is this Mac's: a folder of another host is not there to move
        guard isLocal(), let info else { throw ProjectTrashError(words: Copy.projectsDeleteOnlyHere(bundle: bundle, locale: locale)) }
        try moveProjectToTrash(path: path, worktrees: worktrees, carrierFolder: info.carrierFolder, home: info.home, trash: trash, bundle: bundle, locale: locale)
        await remove(path: path)
    }

    /// The rows of the clones that are running or failed, to show among the projects: they are not projects yet.
    public var cloneRows: [ProjectRow] { clones.map(ProjectRow.init(clone:)) }

    /// Asks the host which clones run or failed. A host that is not running, or is older, leaves what was known: the clones are the host's, and what
    /// it cannot say is not a reason to forget them. The projects are read after, so a clone that just finished is a project when it stops being a clone.
    public func refreshClones() async {
        guard let latest = try? await host.projectClones() else { return }
        if clones != latest { clones = latest }
        await refresh()
    }

    /// Starts cloning `repo` into `parent` (nil: the projects folder) and puts the clone in the list at once; throws the host's words when it refuses.
    /// A repository that is a project already (`alreadyProject`) is not a clone: nothing is listed, and `folder` of the answer is that project's.
    @discardableResult public func startClone(_ repo: String, into parent: String?) async throws -> ProjectClone {
        let started = try await host.cloneProject(repo, into: parent)
        if started.state == .alreadyProject {
            await refresh()
            return started
        }
        clones = clones.filter { $0.id != started.id } + [started]
        return started
    }

    /// Asks the host to make `<parent>/local/<name>` with `git init` and register it (origin `created`), then reads the projects so the project is in `rows`; answers its
    /// folder, or throws the host's words when it refuses (a folder that is already there, a name it does not take, a host that is older).
    public func createProject(_ name: String, into parent: String?) async throws -> String {
        let folder = try await host.newProject(name, into: parent)
        await refresh()
        return folder
    }

    /// Whether `<parent>/local/<name>` is a project of the list or a folder that is already there, from the host's listing of `<parent>/local` (names compared without regard to case):
    /// a new project cannot be made at it. A folder the host does not have yet is free; a listing it cannot give (an older host, not answering, a path it refuses) is `unknown`, and
    /// the host refuses a name that is taken when the project is made.
    public func checkNewProjectName(_ name: String, into parent: String) async -> NewProjectNameCheck {
        if rows.contains(where: { isSameSheetFolder($0.path, parent + "/local/" + name, home: home) }) { return .taken }
        do {
            let listing = try await host.listDirectory(parent + "/local")
            if nameIsTaken(name, in: listing) { return .taken }
            return listing.truncated ? .unknown : .free
        } catch ControlError.remote(let refusal) where refusal.has("folder.missing") {
            return .free
        } catch {
            return .unknown
        }
    }

    /// Forgets a failed clone: the host drops it and the row goes.
    public func dismissClone(_ repo: String) async {
        if let left = try? await host.dismissClone(repo) { clones = left }
    }

    /// Adds `folder` as a project, or says it already is one and writes nothing: a folder that is a clone of a repository that is a project already is that project
    /// (`projectOfClone`). nil when it could not be: `failure` says why (the folder is refused, or the host refused the file).
    @discardableResult public func add(folder: String) async -> ProjectAdd? {
        guard let looked = await inspect(folder) else { return nil }
        if let existing = projectOfClone(at: folder, repo: looked.repo) { return .existing(existing.path) }
        if let refusal = clashRefusal(folder: folder, repo: looked.repo, replacing: nil) {
            failure = refusal
            return nil
        }
        guard let reply = await send(.add(folder: folder)), let path = reply.saved?.path else { return nil }
        return reply.added == true ? .added(path) : .existing(path)
    }

    /// What the host says of `folder` (`workspace`): the `owner/name` of its GitHub origin, or nil with `failure` saying why it cannot be a project: not an absolute path, inside Carrier's own folders
    /// (`projectPlaceRefusal`, against the host's Carrier folder), a folder the host cannot read or does not have, or a worktree linked to another project.
    private func inspect(_ folder: String) async -> (repo: String?, info: WorkspaceInfo)? {
        if let refusal = projectPlaceRefusal(folder, carrierFolder: carrierFolder) {
            failure = refusal.shown(bundle: bundle, locale: locale)
            return nil
        }
        do {
            let found = try await host.workspace(folder)
            if found.linkedWorktree {
                failure = linkedWorktreeRefusal.shown(bundle: bundle, locale: locale)
                return nil
            }
            return (found.repo.map { "\($0.owner)/\($0.name)" }, found)
        } catch {
            failure = words(error)
            return nil
        }
    }

    /// The project, other than the one at `folder`, whose repository is `repo`, the `origin` of `folder` as the host read it: the folder is a second clone of it, and choosing the
    /// folder chooses that project (ADR 0063). nil for a folder with no GitHub origin and for one that is a project's own folder.
    public func projectOfClone(at folder: String, repo: String?) -> ProjectRow? {
        guard let repo else { return nil }
        return rows.first { isSameSheetFolder($0.path, folder, home: home) == false && ($0.repo.map { sameRepository($0, repo) } ?? false) }
    }

    /// Why `folder` (whose GitHub `owner/name` the host read as `repo`) has a worktree directory that is another project's, in words naming it. The project at `replacing` does not count
    /// (Locate… points it at `folder`).
    public func clashRefusal(folder: String, repo: String?, replacing: String?) -> String? {
        let others = rows.filter { $0.path != replacing }
        return worktreeClashRefusal(folder: folder, repo: repo, among: others, home: home)?.shown(bundle: bundle, locale: locale)
    }

    /// Points the project at `path` to `folder`, its new place, after the checks of a folder that cannot be a project; everything else of the entry stays and
    /// so do the sessions that remember the old path. False when nothing was written: `failure` says why.
    @discardableResult public func locate(path: String, to folder: String) async -> Bool {
        if rows.contains(where: { $0.path != path && isSameSheetFolder($0.path, folder, home: home) }) {
            failure = Copy.projectsFolderAlreadyProject(bundle: bundle, locale: locale)
            return false
        }
        guard let looked = await inspect(folder) else { return false }
        if let refusal = clashRefusal(folder: folder, repo: looked.repo, replacing: path) {
            failure = refusal
            return false
        }
        return await send(.move(path: path, folder: folder)) != nil
    }

    /// Clears the last add failure (for example when a sheet is dismissed).
    public func clearFailure() { failure = nil }

    /// Asks for `folder` as `projectsFolder` in `sessions.json`; the host refuses a folder inside Carrier's own folders and the old path stays, with the reason in `projectsFolderProblem`.
    public func changeProjectsFolder(to folder: String) async {
        do {
            _ = try await host.changeProjects(.setFolder(folder))
            projectsFolderProblem = nil
            if let said = try? await host.hostInfo() { info = said }
        } catch {
            projectsFolderProblem = Copy.projectsFolderStays(reason: words(error), folder: projectsPath, bundle: bundle, locale: locale)
        }
    }

    /// Takes the project out of the list and, once the reply says it was removed, deletes its icon image copy (unless another project names it). The folder, the worktrees,
    /// the sessions and `engine.json` are not touched: watching is the engine's file and removing a project never changes it.
    @discardableResult public func remove(path: String) async -> Bool {
        let image = rows.first { $0.path == path }?.iconImage
        let others = rows.filter { $0.path != path }
        guard await send(.remove(path: path))?.removed != nil else { return false }
        if let image, others.contains(where: { $0.iconImage == image }) == false { imageStore?.delete(image) }
        return true
    }

    /// Sets the project's name, or removes `name` when `raw` is empty or blank so it goes back to the folder's name.
    @discardableResult public func setName(_ raw: String, path: String) async -> Bool {
        await send(.edit(path: path, key: "name", value: ConfigValue(normalizedProjectName(raw)))) != nil
    }

    /// Hides the project from the sheet New session opens, or shows it again; shown leaves `hidden` out of the entry. Nothing else changes.
    @discardableResult public func setHidden(_ hidden: Bool, path: String) async -> Bool {
        await send(.edit(path: path, key: "hidden", value: hidden ? .flag(true) : .remove)) != nil
    }

    /// Sets what a new session here starts with: a nil value is the same as everywhere and takes its key out, and `defaults` goes when none is left.
    @discardableResult public func setDefault(_ key: ProjectDefaultKey, _ value: String?, path: String) async -> Bool {
        await send(.editDefaults(path: path, changes: [key.rawValue: ConfigValue(value)])) != nil
    }

    /// Sets what a new session here starts with, as the picker of Settings > Sessions has it: the agent, its model and reasoning and its access, which
    /// go together. An empty value, or no agent at all, is the same as everywhere and takes its key out.
    @discardableResult public func setStart(_ start: NewSessionStart, path: String) async -> Bool {
        let named = start.agent.isEmpty == false
        func own(_ value: String) -> ConfigValue { ConfigValue(named && value.isEmpty == false ? value : nil) }
        let access = named ? start.access.filter { $0.value.isEmpty == false } : [:]
        return await send(.editDefaults(path: path, changes: [
            "agent": own(start.agent), "model": own(start.model), "effort": own(start.effort), "access": access.isEmpty ? .remove : .map(access),
        ])) != nil
    }

    /// The branches `path` has, local first, as the host reads them; empty when it is not a git repository or the host did not answer.
    public func branches(of path: String) async -> [WorkspaceInfo.Branch] {
        (try? await host.workspace(path))?.branches ?? []
    }

    /// Pins or unpins the project; unpinned leaves `pinned` out of the entry.
    @discardableResult public func setPinned(_ pinned: Bool, path: String) async -> Bool {
        await send(.edit(path: path, key: "pinned", value: pinned ? .flag(true) : .remove)) != nil
    }

    /// Adds a tag (trimmed, lower case, no repeats, blank ignored) to the project's entry.
    @discardableResult public func addTag(_ raw: String, path: String) async -> Bool {
        await send(.editTags(path: path, add: [raw], remove: [])) != nil
    }

    /// Removes `tag` from the project's entry.
    @discardableResult public func removeTag(_ tag: String, path: String) async -> Bool {
        await send(.editTags(path: path, add: [], remove: [tag])) != nil
    }

    /// Asks for `actions` on the project at `path` and reloads the list; false without asking when any action is invalid, and when the host refuses.
    @discardableResult public func saveActions(path: String, actions: [ProjectAction]) async -> Bool {
        guard actions.allSatisfy({ projectActionProblems($0).isEmpty }) else { return false }
        return await send(.setActions(path: path, actions: actions)) != nil
    }

    /// Sends the change and waits for the reply; reads the projects again after it. nil when it was refused or could not be sent: `failure` says why, and the file stands as it was.
    func send(_ change: ProjectsChange) async -> ProjectsChanged? {
        do {
            let reply = try await host.changeProjects(change)
            failure = nil
            await refresh()
            return reply
        } catch {
            failure = words(error)
            await refresh()
            return nil
        }
    }

    func words(_ error: Error) -> String {
        if case ControlError.remote(let refusal) = error { return refusal.shown(bundle: bundle, locale: locale) }
        return Copy.projectsCannotChange(reason: ConversationModel.words(error), bundle: bundle, locale: locale)
    }
}

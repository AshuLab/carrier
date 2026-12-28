import CoreGraphics
import Foundation
import Observation

/// The projects the host keeps, kept in step with it: the rows come from `listProjects` and nothing is read from this Mac's disk (ADR 0069), so the page and the sheets show the
/// host the model is made for, local or remote: one model for each host. It follows what another process writes: a host that says when its projects change (`projectsNotices`, docs/adr/server/0081) is read when it does and
/// on a slow safety read, and any other by asking again (`follow`). A `projects.json` that does not match its schema gives no rows and its
/// problem; a host that cannot answer leaves the last rows and says so in `hostProblem`. A change is a request to the sessions service, or to `carrier config` when the host cannot take
/// it (ProjectsRequests.swift): the app never writes the file, and each change waits for the answer.
@MainActor @Observable public final class ProjectsModel {
    public internal(set) var rows: [ProjectRow] = []
    public private(set) var problems: [ProjectsProblem] = []
    /// Why the host could not be read at the last turn (not answering, older than the app, or a refusal); nil when it answered. The rows stay as they were.
    public private(set) var hostReadProblem: HostReadProblem?
    /// `hostReadProblem` in its long words, for the screens that say it as a line.
    public var hostProblem: String? { hostReadProblem?.text }
    /// Whether the host has been asked at least once (it answered or said why not): until then a page shows its projects as being read.
    public private(set) var loaded = false
    /// Why the last add could not be written, when it could not.
    public internal(set) var failure: String?
    /// Where the host is, as it last said (`hostInfo`); nil until it has.
    public private(set) var info: HostInfo?
    /// Why the last Change… of the default folder was refused, in words; the old folder stands.
    public private(set) var projectsFolderProblem: String?
    /// The clones the host runs or that failed, as it last said (`refreshClones`).
    public internal(set) var clones: [ProjectClone] = []
    /// The person's repositories as the host last listed them (`refreshRepositories`), kept so the sheet shows them at once when it opens again.
    public internal(set) var repositories: [AvailableRepo] = []
    public internal(set) var repositoriesLoading = false
    /// The host's words when the last listing could not be read (`gh` missing or signed out, no network); nil after one that could.
    public internal(set) var repositoriesProblem: String?
    /// What the host last said each project folder takes on disk, by the folder with `~` expanded; a project never measured is not here.
    public internal(set) var disk: [String: ProjectDiskFigure] = [:]
    /// The project folders (with `~` expanded) whose worktrees the host last said hold work that is not pushed (`refreshUnpushed`).
    public private(set) var unpushed: Set<String> = []
    /// The project folders the host has queued or is measuring, as it last said.
    public private(set) var measuring: Set<String> = []
    /// The repositories the host's engine watches, as it last said (`refreshWatched`); nil until it has, and when it cannot say (a host older than the app).
    public internal(set) var watchedRepos: [String]?
    /// Whether the host said it has no engine config (Carrier is not set up on it), which is not the same as not being able to say.
    public internal(set) var watchConfigMissing = false
    /// Whether the host's engine runs, as it last said: what a switch of Carrier says about when a change applies.
    public internal(set) var engineRunning = false
    /// What the host's engine answered to the last change of the switch of Carrier; nil before one.
    public internal(set) var watchOutcome: ReloadOutcome?
    /// Why the last change of the switch of Carrier was refused, in words.
    public internal(set) var watchFailure: String?
    @ObservationIgnored let host: SessionsHost
    /// What follows the host's notices and the polls (ProjectsModel+Follow.swift): the revision the last read of the list had, whether the host pushes, and who is waiting.
    @ObservationIgnored var follows = ProjectsFollow()
    @ObservationIgnored private var refModels: [String: ProjectRefsModel] = [:]
    /// The pictures of the projects' icons, asked of the host and kept (`ProjectIconImages`).
    public let iconImages: ProjectIconImages
    /// Whether the host is this Mac's: only then are a folder dropped from Finder, a folder panel and the Trash possible. Each model says its own host's.
    @ObservationIgnored let isLocal: () -> Bool
    @ObservationIgnored private let name: () -> String
    /// Whether the host is worth asking now: a host its connection says does not answer is not read on a notice or on the safety read.
    @ObservationIgnored let reachable: () -> Bool
    /// The language of the words the model says (the failures and the problems): the app's, unless a test says another.
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale

    /// Where new clones and new projects go by default (the host's `projectsFolder`); empty until the host has said.
    public var projectsPath: String { info?.projectsFolder ?? "" }
    /// What `~` means on the host; empty until it has said, and a path is then shown as it is.
    public var home: String { info?.home ?? "" }
    /// The host's Carrier folder; empty until it has said.
    public var carrierFolder: String { info?.carrierFolder ?? "" }
    /// Whether the host of this model is this Mac's (its local socket, not a remote address): a folder from Finder, a folder panel and the Trash are the host's only then.
    public var hostIsHere: Bool { isLocal() }

    /// What this host says a new session opens with, read into `store` under the host's id: what a project left on "Same as everywhere" follows.
    public func readSessionsDefaults(host id: String, into store: SessionsDefaultsStore) async { await store.refresh(host: id, client: host) }

    /// The server's name as the person knows it (This Mac, or what they called a remote one): what a question about its disk says.
    public var hostName: String { name() }

    /// What the page of a project of another host says over it, as what is changed there is of that machine; nil on This Mac's.
    public var changesNotice: String? { hostIsHere ? nil : Copy.projectsChangesOnHost(host: hostName, bundle: bundle, locale: locale) }

    /// `isLocal` says whether `host` is this Mac's and `name` what it is called, which only the one that made the host knows.
    public init(host: SessionsHost, bundle: Bundle? = nil, locale: Locale = .current, isLocal: @escaping () -> Bool, name: @escaping () -> String, reachable: @escaping () -> Bool = { true }) {
        self.bundle = bundle
        self.locale = locale
        self.host = host
        self.isLocal = isLocal
        self.name = name
        self.reachable = reachable
        iconImages = ProjectIconImages(host: host)
    }

    /// Asks the host where it is and for its projects; the rows, problems and the host's state change only when they differ, so the page is not drawn again for nothing.
    /// A host that cannot answer leaves the rows as they were and says why in `hostProblem`; a `projects.json` that does not match leaves no rows and its problem.
    public func refresh() async {
        async let asked = try? await host.hostInfo()
        var newProblems: [ProjectsProblem] = []
        var newHostProblem: HostReadProblem?
        do {
            let read = try await host.readProjects()
            follows.listRev = read.rev
            let next = projectRows(read.projects)
            if rows != next { rows = next }
        } catch ControlError.remote(let refusal) where refusal.has("config.problem") {
            follows.listRev = nil
            newProblems = [problem(of: refusal)]
            if rows.isEmpty == false { rows = [] }
        } catch {
            // whoever asked is gone (the screen was replaced): that says nothing of the host, and another read may have answered meanwhile
            if Task.isCancelled { return }
            newHostProblem = HostReadProblem.reading(error, bundle: bundle, locale: locale)
        }
        if let said = await asked, said != info { info = said }
        if problems != newProblems { problems = newProblems }
        if hostReadProblem != newHostProblem { hostReadProblem = newHostProblem }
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

    /// Asks the host what `paths` (the projects whose folder is there, when nil) take on disk, and for it to measure as `refresh` says; keeps the figures it answers and
    /// which of those folders it has queued. A host that does not answer leaves what was known: the figures are the host's, and a dash is all the page has to say.
    public func refreshDisk(_ refresh: ProjectDiskRefresh, of paths: [String]? = nil) async {
        let folders = (paths ?? rows.filter { $0.status == .ready }.map(\.path)).map { hostFolder($0, home: home) }
        guard folders.isEmpty == false, let reply = try? await host.listProjectDisk(folders, refresh: refresh) else { return }
        for figure in reply.projects where figure.bytes != nil && disk[figure.folder] != figure { disk[figure.folder] = figure }
        let queued = measuring.subtracting(folders).union(reply.measuring)
        let wasBusy = isBusy
        if queued != measuring { measuring = queued }
        if wasBusy == false, isBusy { wakeFollowers() }
    }

    /// Asks the host, in one request for all the projects whose folder is there and is a repository (a hundred at a time), for their worktrees, and keeps which hold work that is not pushed. A project the
    /// host cannot answer for (a folder it refuses, a host that does not answer or is older) keeps what was known: the row says nothing it does not know.
    public func refreshUnpushed() async {
        let folders = rows.filter { $0.status == .ready && $0.isGit }.map { hostFolder($0.path, home: home) }
        for start in stride(from: 0, to: folders.count, by: 100) {
            guard let listed = try? await host.listProjectWorktrees(Array(folders[start..<min(start + 100, folders.count)])) else { continue }
            for entry in listed {
                guard case .listed(let reply) = entry.outcome else { continue }
                if reply.worktrees.hasUnpushedWork { unpushed.insert(entry.folder) } else { unpushed.remove(entry.folder) }
            }
        }
    }

    /// The worktrees of a project, as the host lists them (`listProjectWorktrees`, asked for this folder alone); the host is asked about the folder as written, `~` expanded. Throws the host's words for a folder it refuses.
    public func worktrees(of path: String) async throws -> ProjectWorktrees {
        let folder = hostFolder(path, home: home)
        guard let entry = try await host.listProjectWorktrees([folder]).first(where: { $0.folder == folder }) else { throw ControlError.remote(.folderUnusable) }
        switch entry.outcome {
        case .listed(let worktrees): return worktrees
        case .refused(let refusal): throw ControlError.remote(refusal)
        }
    }

    /// The worktrees and branches of a project's page, made once for each folder: what it is removing goes on after the page closes.
    public func refs(of path: String) -> ProjectRefsModel {
        let folder = hostFolder(path, home: home)
        if let kept = refModels[folder] { return kept }
        let made = ProjectRefsModel(
            folder: folder, host: host, figure: { [weak self] in self?.disk[folder] }, measure: { [weak self] in await self?.refreshDisk(.now, of: [folder]) }, bundle: bundle, locale: locale)
        refModels[folder] = made
        return made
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

    /// Deletes the folder of the project at `path` from the disk of its host for good, for a host that is not this Mac (this Mac's goes to the Trash, `deleteFromDisk`), and takes the project out of the list.
    /// Answers a line for each thing that stopped it (work that is not saved, a session that is open), and then nothing was touched; none when it is gone.
    public func deleteFolderOnHost(path: String) async throws -> [String] {
        guard let entry = rows.first(where: { $0.path == path }), canDeleteFromDisk(origin: entry.origin) else {
            throw ProjectTrashError(words: Copy.projectsDeleteOnlyMade(bundle: bundle, locale: locale))
        }
        // the host looks at the worktrees' sessions; one that works in the folder itself is only in its list
        let (check, _) = try await deletionCheck(of: path)
        guard check.canGoOn else { return check.refusals }
        let blockers = try await host.deleteProjectFolder(path: path)
        await refresh()
        return blockers.map { blocker in
            let name = projectFolderName(blocker.path)
            return switch blocker.reason {
            case .uncommitted: Copy.projectsDeleteUncommitted(name: name, bundle: bundle, locale: locale)
            case .notPushed: Copy.projectsDeleteNotPushed(name: name, bundle: bundle, locale: locale)
            case .sessionOpen: Copy.projectsDeleteWorktreeSessionOpen(branch: name, bundle: bundle, locale: locale)
            }
        }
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

    /// The folder browser of THIS model's host (not the one in use), opened at `start` or where most of its projects are: how a folder of a host that is not this Mac is chosen, for Locate… of a project and for the sheet.
    public func folderBrowser(starting start: String? = nil) -> FolderBrowserModel {
        let projects = rows.filter { $0.status == .ready }.map { hostFolder($0.path, home: home) }
        return FolderBrowserModel(host: host, start: start, home: home, projectsPath: projectsPath, projects: projects, bundle: bundle, locale: locale)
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

    /// Takes the project out of the list; the host deletes its icon image. The folder, the worktrees, the sessions and `engine.json` are not touched: watching is the engine's file and
    /// removing a project never changes it.
    @discardableResult public func remove(path: String) async -> Bool {
        await send(.remove(path: path))?.removed != nil
    }

    /// Sets the project's name, or removes `name` when `raw` is empty or blank so it goes back to the folder's name.
    @discardableResult public func setName(_ raw: String, path: String) async -> Bool {
        await send(.update(path: path, name: FieldChange(normalizedProjectName(raw)))) != nil
    }

    /// Hides the project from the sheet New session opens, or shows it again; shown leaves `hidden` out of the entry. Nothing else changes.
    @discardableResult public func setHidden(_ hidden: Bool, path: String) async -> Bool {
        await send(.update(path: path, hidden: hidden)) != nil
    }

    /// Sets what a new session here starts with: a nil value is the same as everywhere and takes its key out, and `defaults` goes when none is left.
    @discardableResult public func setDefault(_ key: ProjectDefaultKey, _ value: String?, path: String) async -> Bool {
        await send(.updateDefaults(path: path, changes: [key.rawValue: ConfigValue(value)])) != nil
    }

    /// Sets what a new session here starts with, as the picker of Settings > Sessions has it: the agent, its model and reasoning and its access, which
    /// go together. An empty value, or no agent at all, is the same as everywhere and takes its key out.
    @discardableResult public func setStart(_ start: NewSessionStart, path: String) async -> Bool {
        let named = start.agent.isEmpty == false
        func own(_ value: String) -> ConfigValue { ConfigValue(named && value.isEmpty == false ? value : nil) }
        let access = named ? start.access.filter { $0.value.isEmpty == false } : [:]
        return await send(.updateDefaults(path: path, changes: [
            "agent": own(start.agent), "model": own(start.model), "effort": own(start.effort), "access": access.isEmpty ? .remove : .map(access),
        ])) != nil
    }

    /// The branches `path` has, local first, as the host reads them; empty when it is not a git repository or the host did not answer.
    public func branches(of path: String) async -> [WorkspaceInfo.Branch] {
        (try? await host.workspace(path))?.branches ?? []
    }

    /// Pins or unpins the project; unpinned leaves `pinned` out of the entry.
    @discardableResult public func setPinned(_ pinned: Bool, path: String) async -> Bool {
        await send(.update(path: path, pinned: pinned)) != nil
    }

    /// Adds a tag (trimmed, lower case, no repeats, blank ignored) to the project's entry.
    @discardableResult public func addTag(_ raw: String, path: String) async -> Bool {
        await send(.updateTags(path: path, add: [raw], remove: [])) != nil
    }

    /// Removes `tag` from the project's entry.
    @discardableResult public func removeTag(_ tag: String, path: String) async -> Bool {
        await send(.updateTags(path: path, add: [], remove: [tag])) != nil
    }

    /// Asks for `actions` on the project at `path` and reloads the list; false without asking when any action is invalid, and when the host refuses.
    @discardableResult public func saveActions(path: String, actions: [ProjectAction]) async -> Bool {
        guard actions.allSatisfy({ projectActionProblems($0).isEmpty }) else { return false }
        return await send(.updateActions(path: path, actions: actions)) != nil
    }

    /// Sends the change and waits for the reply; reads the projects again after it. nil when it was refused or could not be sent: `failure` says why, and the file stands as it was.
    func send(_ change: ProjectsChange) async -> ProjectsChanged? {
        await perform { try await host.changeProjects(change) }
    }

    /// Runs a request of the host that changes a project and reads the projects again after it, whatever came of it; nil when it failed: `failure` says why.
    func perform<Reply>(_ request: () async throws -> Reply) async -> Reply? {
        do {
            let reply = try await request()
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

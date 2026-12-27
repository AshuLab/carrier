import Foundation
import Observation

extension NewSessionModel {
    /// Chooses the workspace and asks the host what it is; the worktree choice starts over (a new folder has other branches and names).
    /// Only the plan is filled: the folder becomes a project when the first message is prepared (ADR 0063). A folder that is a clone of a repository that is a project already
    /// chooses that project instead, and one whose worktree folder is another project's is refused with the reason.
    public func choose(folder path: String) async {
        // the host says what the folder is once, and the project it may be a clone of, and a clash of worktree folders, are decided from that
        var known: Result<WorkspaceInfo, Error>?
        if let projects {
            let asked = starts
            do { known = .success(try await host.workspace(path)) } catch { known = .failure(error) }
            // another workspace was asked for while this one was read
            guard asked == starts else { return }
            let repo = try? known?.get().repo.map { "\($0.owner)/\($0.name)" }
            if let project = projects.projectOfClone(at: path, repo: repo) { return await choose(folder: project.path) }
            reset(folder: path)
            if projects.rows.contains(where: { isSameSheetFolder($0.path, path, home: projects.home) }) == false, let refusal = projects.clashRefusal(folder: path, repo: repo, replacing: nil) {
                workspaceProblem = refusal
                return
            }
        } else {
            reset(folder: path)
        }
        await read(path, known: known)
    }

    /// Reads what the host says of the folder into the draft; `known` is the answer a caller already asked for, which is not asked again.
    func read(_ path: String, known: Result<WorkspaceInfo, Error>? = nil) async {
        do {
            let info: WorkspaceInfo
            if let known { info = try known.get() } else { info = try await host.workspace(path) }
            guard folder == path else { return }
            workspace = info
            await openWhereSettingsSays()
            guard folder == path else { return }
            // the branches are on screen from what is on disk; the fetch runs behind them and the picker is current when it ends
            if toClone == false, info.hasOrigin { refresh = Task { if Task.isCancelled == false { await fetch(whenChosen: true) } } }
        } catch {
            guard folder == path else { return }
            if case ControlError.remote = error {} else { workspaceUnread = true }
            // the draft still works in the base folder: the host refuses the same folder at `open`, in words
            workspaceProblem = report(error, "read the workspace").shown(bundle: bundle, locale: locale)
        }
    }

    /// What a new session starts with: the project's agent with its model, reasoning and access when it names an agent (its access over the one
    /// of Settings > Sessions, which any provider that lists those options takes), else what Settings > Sessions says.
    func startForNewSession() -> NewSessionStart {
        let global = start
        guard let agent = projectDefaults.agent else { return global }
        return NewSessionStart(
            agent: agent, model: projectDefaults.model ?? "", effort: projectDefaults.effort ?? "",
            access: global.access.merging(projectDefaults.access) { _, project in project }
        )
    }

    /// A draft whose folder offers a worktree opens in one when the project, else Settings > Sessions, says so; one that offers none stays on the base folder.
    /// The project's agent and base branch are filled first; an agent that cannot work, or a branch the folder does not have, is left as it was.
    func openWhereSettingsSays() async {
        if let wanted = projectDefaults.agent, agents.contains(where: { $0.name == wanted && $0.available }) {
            // the project's model, reasoning and access go with its agent, also when the draft is on that agent already
            agent = wanted
            optionsAgent = nil
            await loadOptions()
        }
        if let base = projectDefaults.baseBranch, workspace?.branches.contains(where: { $0.name == base || $0.name == "origin/" + base }) == true { picked = base }
        if (projectDefaults.workIn ?? workIn) == .newWorktree { await useWorktree(true) }
    }

    /// Waits for the fetch that choosing a project started in the background, if one is running.
    public func refreshed() async { await refresh?.value }

    func reset(folder path: String?) {
        fetchRuns += 1
        refresh?.cancel()
        refresh = nil
        fetching = false
        unreachable = false
        // another folder than the one asked for was chosen: that ask is over
        if let path, path != startFolder { (startFolder, startBranchName) = (nil, nil) }
        folder = path
        workspaceUnread = false
        scratch = false
        projectDefaults = path.flatMap { path in projects?.rows.first { isSameSheetFolder($0.path, path, home: projects?.home ?? home) }?.defaults } ?? ProjectDefaults()
        newProject = nil
        workspace = nil
        workspaceProblem = nil
        repo = nil
        toClone = false
        loadingBranches = false
        branchesPartial = false
        worktree = false
        picked = nil
        fetchProblem = nil
        worktreeName = ""
        verifiedName = nil
        nameState = .suggesting
        chosenStart = nil
    }

    /// The branch the session starts on: the pick, else the default one for a worktree and the checked-out one for the base folder; nil when none is known and the person is asked.
    public var startBranch: String? { picked ?? (worktree ? nil : workspace?.branch) ?? workspace.flatMap(defaultStartBranch) }

    public func choose(startBranch branch: String) { picked = branch }

    /// The branch of a kept plan is a pick only when it is not the one the draft has by itself: kept as a pick, the default of a worktree would switch the base folder,
    /// and the base folder's branch would be where a worktree starts.
    func restorePick(_ branch: String, worktree: Bool) {
        let own = picked ?? (worktree ? workspace.flatMap(defaultStartBranch) : workspace?.branch)
        if own != branch, worktree == false || own != "origin/\(branch)" { picked = branch }
    }

    /// Where the worktree is cut from: the branch and the side of it, nil while no branch is known.
    public var startPoint: StartPoint? {
        workspace.flatMap { CarrierCore.startPoint(picked: picked, in: $0, choice: chosenStart, setting: settingStart, cloned: toClone) }
    }

    /// Whether the branch picker of a worktree has the Remote and Local tabs: not for a repository that is not on this Mac yet.
    public var hasStartTabs: Bool { toClone == false }

    /// The tab the picker is on: the one the person left it on, else the one `worktreeStart` says.
    public var startTab: WorktreeStart { chosenStart ?? settingStart }

    /// The tab the person moved to is the session's choice, sent as `startFrom`; the setting is not written.
    public func choose(startTab tab: WorktreeStart) { chosenStart = tab }

    /// A row of a tab: the branch by its bare name (the Remote tab lists `origin/<name>`), on the side of the tab.
    public func choose(startBranch branch: String, on tab: WorktreeStart) {
        picked = tab == .remote && branch.hasPrefix("origin/") ? String(branch.dropFirst("origin/".count)) : branch
        chosenStart = tab
    }

    public var sentence: String {
        if inScratch { return Copy.newSessionWorkHead(name: Copy.sessionScratch(bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
        return workSentence(
            folder: folder, workspace: workspace, worktree: worktree ? (worktreeName, startPoint?.ref) : nil, bundle: bundle, locale: locale)
    }

    /// What `sentence` says after "Work in <workspace>": the words the view puts after the chips it draws for those.
    public var sentenceRest: String {
        let name = folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        let head = Copy.newSessionWorkHead(name: name, bundle: bundle, locale: locale)
        let full = sentence
        return full.hasPrefix(head) ? String(full.dropFirst(head.count)).trimmingCharacters(in: .whitespaces) : full
    }

    /// The branch the folder will be switched to when the message is sent: the person picked one other than the checked-out one and
    /// asked for no worktree (a worktree is cut from the pick and changes no folder). Nil when the folder keeps its branch.
    public var branchChange: (from: String, to: String)? {
        guard worktree == false, let workspace, workspace.git, workspace.bare == false, let to = picked, to != workspace.branch else { return nil }
        return (workspace.branch ?? Copy.newSessionDetachedHead(bundle: bundle, locale: locale), to)
    }

    /// The line under the sentence: the uncommitted files of the base folder, which a worktree would keep out of the agent's way; when the
    /// branch is to change, that this step will fail (sending is still allowed).
    public var warning: String? {
        guard worktree == false, let workspace else { return nil }
        guard branchChange != nil else { return uncommittedWarning(workspace, bundle: bundle, locale: locale) }
        guard workspace.dirty > 0 else { return nil }
        return Copy.newSessionBranchChangeWarning(count: workspace.dirty, bundle: bundle, locale: locale)
    }

    public var offersWorktree: Bool { workspace?.offersWorktree == true }

    /// The picker's lists for the chosen folder.
    public func picker(query: String, now: Date = Date()) -> BranchPicker? { workspace.map { branchPicker($0, query: query, now: now, unreachable: unreachable, bundle: bundle, locale: locale) } }

    /// What the picker's summary warns of under the "from" chip: the branch is behind (Local) or has commits not pushed (Remote).
    public var startWarning: String? { CarrierCore.startWarning(startPoint, in: workspace, bundle: bundle, locale: locale) }

    /// "base folder" and "in a new worktree" are one control: choosing the worktree asks the host for a name the first time.
    public func useWorktree(_ on: Bool) async {
        guard on == false || offersWorktree else { return }
        worktree = on
        if on, worktreeName.isEmpty { await rollName() }
    }

    /// ↻: asks the host for another free name; a repository to clone has no folder to ask yet, so its name is made here.
    public func rollName() async {
        guard let path = folder else { return }
        if toClone {
            worktreeName = generatedWorktreeName()
            nameState = .free
            return
        }
        nameState = .suggesting
        do {
            let name = try await host.suggestName(path)
            guard folder == path else { return }
            worktreeName = name
            verifiedName = name
            nameState = .free
        } catch {
            guard folder == path else { return }
            nameState = .problem(report(error, "suggest a name").shown(bundle: bundle, locale: locale))
        }
    }

    /// Checks the name that was typed, after `typingPause` with no change: the view runs it again, cancelling the one before, each time the name changes.
    public func verifyName() async {
        let name = worktreeName
        guard worktree, toClone == false, name != verifiedName, let path = folder else { return }
        nameState = .checking
        do {
            try await sleep(.milliseconds(400))
            let check = try await host.checkName(path, name)
            guard name == worktreeName else { return }
            verifiedName = name
            nameState = stateOfName(check, bundle: bundle, locale: locale)
        } catch is CancellationError {
            return
        } catch {
            guard name == worktreeName else { return }
            nameState = .problem(report(error, "check the name").shown(bundle: bundle, locale: locale))
        }
    }

    /// The server was read again: a name it could not suggest or check is asked once more. One it answered about is left as it is.
    func checkNameAgain() async {
        guard worktree, case .problem = nameState else { return }
        if worktreeName.isEmpty { await rollName() } else { await verifyName() }
    }

    /// Fetch now: the host fetches `origin` and answers what the folder is after it, with the remote branches and the time of the fetch.
    public func fetchNow() async { await fetch(whenChosen: false) }

    /// One fetch of the folder's `origin`. `whenChosen` is the one choosing a project starts: it asks the host to skip the git call within its
    /// freshness window, and one that cannot reach the remote is only `unreachable`, with no error. Fetch now never skips and says why it failed.
    func fetch(whenChosen: Bool) async {
        guard let path = folder, fetching == false, toClone == false else { return }
        fetchRuns += 1
        let run = fetchRuns
        fetching = true
        fetchProblem = nil
        defer { if run == fetchRuns { fetching = false } }
        do {
            let info = try await host.fetch(path, ifStale: whenChosen)
            guard run == fetchRuns else { return }
            workspace = info
            unreachable = false
        } catch {
            guard run == fetchRuns else { return }
            if whenChosen {
                unreachable = true
                _ = report(error, "fetch on choosing")
            } else {
                fetchProblem = report(error, "fetch").shown(bundle: bundle, locale: locale)
            }
        }
    }
}

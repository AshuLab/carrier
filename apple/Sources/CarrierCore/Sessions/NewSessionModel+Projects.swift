import Foundation
import Observation

extension NewSessionModel {
    /// Chooses what the sheet's `result` stands for: only the plan is filled, nothing is cloned, made or written until the first message is sent.
    /// A project or a folder is a folder of the plan, a repository to clone is a repository, and a project listed by its repository is its folder.
    public func choose(_ result: ProjectSheetResult) async {
        switch result.kind {
        case .addPath(let path): await choose(folder: path)
        case .existingProject(let project): await choose(folder: project.path)
        case .cloneRepo(let repo, _): await choose(repo: repo)
        case .scratch: chooseScratch()
        }
    }

    /// Chooses `owner/name` as the workspace. One already in the host's projects folder (the host says so: it can read the folder) is read as a folder; one that is not there has its branches
    /// read from GitHub with the person's login, no uncommitted changes and a worktree whose name is generated at once, the host checking it when the message is sent.
    public func choose(repo name: String) async {
        guard isRepoName(name) else { return }
        await loadHostInfo()
        let path = "\(projectsPath)/\(name)"
        let found = try? await host.workspace(path)
        reset(folder: path)
        repo = name
        if let found { return await read(path, known: .success(found)) }
        toClone = true
        loadingBranches = true
        defer { if folder == path { loadingBranches = false } }
        do {
            let listed = try await host.repoBranches(name)
            guard folder == path else { return }
            let names = listed.branches.contains(listed.defaultBranch) ? listed.branches : [listed.defaultBranch] + listed.branches
            workspace = WorkspaceInfo(folder: path, branch: listed.defaultBranch, defaultBranch: listed.defaultBranch, branches: names.map { .init(name: $0, remote: false) })
            branchesPartial = listed.hasMore
            await openWhereSettingsSays()
        } catch {
            guard folder == path else { return }
            // the draft still works: the repository is cloned on its default branch, with no worktree to offer
            workspaceProblem = report(error, "list the branches of \(name)").shown(bundle: bundle, locale: locale)
        }
    }

    /// Chooses a new project as the workspace: only the plan is filled, the host makes the folder and runs `git init` when the message is
    /// sent. A project has no commits, so the draft offers neither a branch nor a worktree.
    public func choose(newProject name: String) {
        let path = "\(projectsPath)/local/\(name)"
        reset(folder: path)
        newProject = name
        workspace = WorkspaceInfo(folder: path)
    }

    /// The line that says beforehand what sending will make, nil unless the workspace is a new project.
    public var projectNote: String? {
        guard newProject != nil, let folder else { return nil }
        return Copy.newSessionProjectNote(folder: folder, bundle: bundle, locale: locale)
    }

    /// What sending will do, in order, for the block under the box: download or update the repository, switch the folder's branch, and cut the worktree's branch. Empty
    /// when sending only starts the agent in the folder.
    public var sendSteps: [SendStep] { folderSteps + worktreeSteps }

    /// The steps that change the folder or the repository itself: download or update it, switch its branch. The phone's empty chat says these, its card already says the worktree's.
    public var folderSteps: [SendStep] {
        var steps: [SendStep] = []
        if let repo, let folder {
            if toClone {
                let projects = abbreviatedSheetPath(projectsPath, home: home)
                let parts = sendParts([repo, projects]) { Copy.newSessionStepDownloadText(repo: $0[0], folder: $0[1], bundle: bundle, locale: locale) }
                steps.append(SendStep(icon: .download, title: Copy.newSessionStepDownload(bundle: bundle, locale: locale), parts: parts, help: folder))
            } else {
                let parts = sendParts([repo]) { Copy.newSessionStepUpdateText(repo: $0[0], bundle: bundle, locale: locale) }
                steps.append(SendStep(icon: .refresh, title: Copy.newSessionStepUpdate(bundle: bundle, locale: locale), parts: parts, help: folder))
            }
        }
        // a fresh clone follows the pick, so only a folder that is already there is switched
        if toClone == false, let change = branchChange {
            let parts = sendParts([change.from, change.to]) { Copy.newSessionStepBranchChangeText(from: $0[0], to: $0[1], bundle: bundle, locale: locale) }
            steps.append(SendStep(icon: .exchange, title: Copy.newSessionStepBranchChange(bundle: bundle, locale: locale), parts: parts, help: folder))
        }
        return steps
    }

    private var worktreeSteps: [SendStep] {
        var steps: [SendStep] = []
        if worktree, let point = startPoint {
            // a repository from GitHub already has its own step that fetches
            if point.side == .remote, repo == nil {
                let parts = sendParts(["origin"]) { Copy.newSessionStepFetchText(remote: $0[0], bundle: bundle, locale: locale) }
                steps.append(SendStep(icon: .download, title: Copy.newSessionStepFetch(ref: point.ref, bundle: bundle, locale: locale), parts: parts, help: folder))
            }
            let name = worktreeBranchPrefix + (worktreeName.isEmpty ? "<name>" : worktreeName)
            let parts = sendParts([name, point.ref]) {
                toClone
                    ? Copy.newSessionStepCreateTextClone(name: $0[0], ref: $0[1], bundle: bundle, locale: locale)
                    : Copy.newSessionStepCreateText(name: $0[0], ref: $0[1], bundle: bundle, locale: locale)
            }
            steps.append(SendStep(icon: .gitBranch, title: Copy.newSessionStepCreate(bundle: bundle, locale: locale), parts: parts, help: nil))
        }
        return steps
    }
}

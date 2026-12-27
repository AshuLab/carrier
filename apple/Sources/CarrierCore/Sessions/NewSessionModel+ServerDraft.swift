import Foundation

// Server-side persistence for unsent New session drafts (ADR 0110).
extension NewSessionModel {
    /// Immutable snapshot taken synchronously before `blank()` or `resumeDraft()` so async saves never race with new edits.
    public struct DraftSnapshot: Sendable {
        let hostId: String
        let previousHostId: String?
        let previousDraftId: String?
        let text: String
        let files: [DraftAttachmentRecord]
        let references: [DraftReferenceRecord]
        let plan: NewSessionDraftPlanRecord
        let generation: Int
        let hasContent: Bool
    }

    /// Whether this New session holds text or attachments worth keeping as a sidebar draft.
    public var hasDraftContent: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false || files.isEmpty == false
    }

    /// Captures the current workspace, branch, worktree and agent settings for storage on the host. A workspace asked for and not read yet is still the draft's: saved meanwhile, it keeps it.
    public func draftPlan() -> NewSessionDraftPlanRecord {
        if let restoring { return NewSessionDraftPlanRecord(restoring) }
        let options = chosenOptions.isEmpty ? (restoredAgent == nil ? nil : restoredOptions) : chosenOptions
        if let path = startFolder, startFolderHost == hostId {
            return NewSessionDraftPlanRecord(workspaceKind: .folder, folder: path, worktree: startBranchName == nil ? nil : true, branch: startBranchName, agent: agent, options: options)
        }
        if startsScratch { return NewSessionDraftPlanRecord(workspaceKind: .scratch, agent: agent, options: options) }
        let kind: NewSessionDraftPlanRecord.WorkspaceKind
        if scratch { kind = .scratch }
        else if newProject != nil { kind = .newProject }
        else if repo != nil { kind = .repo }
        else if folder != nil { kind = .folder }
        else { kind = .none }
        let startFrom: NewSessionDraftPlanRecord.StartFrom? = switch chosenStart {
        case .local: .local
        case .remote: .remote
        case nil: nil
        }
        return NewSessionDraftPlanRecord(
            workspaceKind: kind,
            folder: folder,
            repo: repo,
            newProject: newProject,
            worktree: worktree,
            worktreeName: worktreeName.isEmpty ? nil : worktreeName,
            branch: worktree ? startBranch : picked ?? workspace?.branch,
            startFrom: startFrom,
            agent: agent,
            options: options
        )
    }

    func scheduleDraftSync() {
        // Only auto-sync an already-saved draft while editing; a fresh New session enters the sidebar when focus leaves it.
        guard savedDraftId != nil else { return }
        draftSyncTask?.cancel()
        draftSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard Task.isCancelled == false, let self else { return }
            await self.saveDraftToServer()
        }
    }

    /// Captures the current draft synchronously so it can be persisted safely even if the model is immediately blanked or resumed.
    public func captureDraftSnapshot() -> DraftSnapshot {
        let readyFiles = files.filter { $0.uploading == nil && $0.problem == nil && $0.copy != nil }.map(DraftAttachmentRecord.init)
        return DraftSnapshot(
            hostId: hostId,
            previousHostId: savedDraftHost,
            previousDraftId: savedDraftId,
            text: text,
            files: readyFiles,
            references: pickedReferences.map(DraftReferenceRecord.init),
            plan: draftPlan(),
            generation: draftGeneration,
            hasContent: hasDraftContent
        )
    }

    /// Synchronously snapshots the current draft, immediately resets the form to blank, and persists the snapshot to the host.
    public func saveAndBlank() {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        let snapshot = captureDraftSnapshot()
        let client = host
        let previousClient = snapshot.previousHostId.flatMap { hosts?.resolve($0)?.client }
        draftGeneration += 1
        blank()
        Task { await Self.persist(snapshot, on: client, previousClient: previousClient) }
    }

    /// Saves this New session draft to its current host (or deletes it if empty). With files still on their way it saves what there is, waits for them and saves again.
    /// False when the host did not take it, or a file that can still go is not in it.
    @discardableResult public func saveDraftToServer() async -> Bool {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        let generation = draftGeneration
        var kept = await store()
        if uploads.isUploading {
            await uploads.settled()
            // another draft was opened in this model meanwhile: it is not this one's to save
            guard generation == draftGeneration else { return kept }
            kept = await store()
        }
        return kept && files.contains(where: owed) == false
    }

    /// The saved draft was discarded: a save that waits for a file does not bring it back.
    func dropSaves() {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        draftGeneration += 1
        (savedDraftId, savedDraftHost) = (nil, nil)
    }

    /// Sends again the files that did not reach the host and still can.
    func retryFailedUploads() {
        for file in files where owed(file) { uploads.retry(file) }
    }

    /// A file dropped here that the draft does not have yet and may still get.
    private func owed(_ file: AttachedFile) -> Bool {
        guard file.source != nil else { return false }
        return switch file.problem {
        case .notUploaded, .refused: true
        case nil: file.uploading != nil
        default: false
        }
    }

    private func store() async -> Bool {
        let snapshot = captureDraftSnapshot()
        let client = host
        let previousClient = snapshot.previousHostId.flatMap { hosts?.resolve($0)?.client }
        let (saved, kept) = await Self.persist(snapshot, on: client, previousClient: previousClient)
        if draftGeneration == snapshot.generation {
            if let saved {
                savedDraftId = saved.id
                savedDraftHost = snapshot.hostId
            } else if snapshot.hasContent == false, kept {
                savedDraftId = nil
                savedDraftHost = nil
            }
        }
        return kept
    }

    /// The record the host kept, if any, and whether the host has what there was to keep.
    @discardableResult
    private static func persist(_ snapshot: DraftSnapshot, on client: SessionsHost, previousClient: SessionsHost?) async -> (NewSessionDraftRecord?, Bool) {
        let movedHost = snapshot.previousHostId != nil && snapshot.previousHostId != snapshot.hostId
        if snapshot.hasContent == false {
            guard let oldId = snapshot.previousDraftId else { return (nil, true) }
            do { try await (previousClient ?? client).deleteNewDraft(oldId) } catch { return (nil, false) }
            return (nil, true)
        }
        // only files that are not up: the host takes such a draft for an empty one and deletes it
        if snapshot.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, snapshot.files.isEmpty { return (nil, true) }
        let idToUpdate = movedHost ? nil : snapshot.previousDraftId
        guard let saved = try? await client.saveNewDraft(
            id: idToUpdate,
            text: snapshot.text,
            files: snapshot.files,
            references: snapshot.references,
            plan: snapshot.plan,
            updatedAt: Date().epochMilliseconds
        ) else { return (nil, false) }
        if movedHost, let oldId = snapshot.previousDraftId, let previousClient {
            try? await previousClient.deleteNewDraft(oldId)
        }
        return (saved, true)
    }

    /// Deletes the saved draft on the host (e.g. after sending or discarding).
    public func deleteSavedDraft() async {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        guard let oldId = savedDraftId else { return }
        let oldClient = savedDraftHost.flatMap { hosts?.resolve($0)?.client } ?? host
        savedDraftId = nil
        savedDraftHost = nil
        try? await oldClient.deleteNewDraft(oldId)
    }

    /// Loads a server-stored New session draft into this NewSessionModel so the person can edit, discard or send it.
    public func resumeDraft(_ row: NewSessionDraftRow) async {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        draftGeneration += 1
        let myGeneration = draftGeneration
        hydratingDraft = true
        defer { hydratingDraft = false }
        blank()
        savedDraftId = row.record.id
        savedDraftHost = row.host
        hostRequest = row.host
        starts += 1
        await load()
        guard draftGeneration == myGeneration else { return }
        text = row.record.text
        files = row.record.files.map(\.attachedFile)
        pickedReferences = row.record.references.map(\.messageReference)

        let plan = row.record.plan
        switch plan.workspaceKind {
        case .scratch:
            chooseScratch()
        case .folder:
            if let path = plan.folder { await choose(folder: path) }
        case .repo:
            if let name = plan.repo { await choose(repo: name) }
        case .newProject:
            if let name = plan.newProject { choose(newProject: name) }
        case .none:
            break
        }
        guard draftGeneration == myGeneration else { return }

        // with the host out of reach no agent is listed: the draft's own stays until one is
        if let wantedAgent = plan.agent, agents.isEmpty || agents.contains(where: { $0.name == wantedAgent && $0.available }) {
            agent = wantedAgent
        }
        if let branch = plan.branch {
            restorePick(branch, worktree: plan.worktree ?? worktree)
        }
        if let side = plan.startFrom {
            chosenStart = side == .local ? .local : .remote
        }
        if let wantsWorktree = plan.worktree {
            await useWorktree(wantsWorktree)
            if wantsWorktree, let name = plan.worktreeName, name.isEmpty == false {
                worktreeName = name
            }
        }
        // the choices go over what the agent lists when the next `loadOptions` reads it, and not under its defaults
        if let opts = plan.options, plan.agent == agent {
            chosenOptions = opts
            (restoredOptions, restoredAgent) = (opts, agent)
        }
        // a folder that could not be read is asked for again, with what the draft said of it
        if workspaceUnread, let path = plan.folder {
            if plan.worktree == nil {
                (startFolder, startBranchName, startFolderHost) = (path, nil, hostId)
            } else {
                restoring = SessionPlan(
                    agent: plan.agent ?? "", workspace: .folder(path), branch: plan.worktree == true ? nil : plan.branch,
                    worktree: plan.worktree == true ? WorktreeRequest(from: plan.branch ?? "", name: plan.worktreeName, startFrom: plan.startFrom.map { $0 == .local ? .local : .remote }) : nil,
                    options: plan.options ?? [:], text: "")
            }
        }
    }
}

extension NewSessionDraftPlanRecord {
    /// The record of a plan a cancelled preparation gave back, before the draft has read its workspace.
    init(_ plan: SessionPlan) {
        var (kind, folder, repo, newProject): (WorkspaceKind, String?, String?, String?) = (.scratch, nil, nil, nil)
        switch plan.workspace {
        case .folder(let path): (kind, folder) = (.folder, path)
        case .repo(let name): (kind, repo) = (.repo, name)
        case .newProject(let name): (kind, newProject) = (.newProject, name)
        case .scratch: break
        }
        let side: StartFrom? = plan.worktree?.startFrom.map { $0 == .local ? .local : .remote }
        self.init(
            workspaceKind: kind, folder: folder, repo: repo, newProject: newProject, worktree: plan.worktree != nil, worktreeName: plan.worktree?.name,
            branch: plan.worktree?.from ?? plan.branch, startFrom: side, agent: plan.agent.isEmpty ? nil : plan.agent, options: plan.options.isEmpty ? nil : plan.options)
    }
}

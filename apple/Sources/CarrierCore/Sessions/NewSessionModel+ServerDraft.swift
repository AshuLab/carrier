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

    /// Captures the current workspace, branch, worktree and agent settings for storage on the host.
    public func draftPlan() -> NewSessionDraftPlanRecord {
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
            branch: picked ?? workspace?.branch,
            startFrom: startFrom,
            agent: agent,
            options: chosenOptions.isEmpty ? nil : chosenOptions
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

    /// Saves this New session draft to its current host (or deletes it if empty).
    public func saveDraftToServer() async {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        let snapshot = captureDraftSnapshot()
        let client = host
        let previousClient = snapshot.previousHostId.flatMap { hosts?.resolve($0)?.client }
        if let saved = await Self.persist(snapshot, on: client, previousClient: previousClient) {
            if draftGeneration == snapshot.generation {
                savedDraftId = saved.id
                savedDraftHost = snapshot.hostId
            }
        } else if snapshot.hasContent == false, draftGeneration == snapshot.generation {
            savedDraftId = nil
            savedDraftHost = nil
        }
    }

    @discardableResult
    private static func persist(_ snapshot: DraftSnapshot, on client: SessionsHost, previousClient: SessionsHost?) async -> NewSessionDraftRecord? {
        let movedHost = snapshot.previousHostId != nil && snapshot.previousHostId != snapshot.hostId
        if snapshot.hasContent == false {
            if let oldId = snapshot.previousDraftId {
                try? await (previousClient ?? client).deleteNewDraft(oldId)
            }
            return nil
        }
        let idToUpdate = movedHost ? nil : snapshot.previousDraftId
        guard let saved = try? await client.saveNewDraft(
            id: idToUpdate,
            text: snapshot.text,
            files: snapshot.files,
            references: snapshot.references,
            plan: snapshot.plan,
            updatedAt: Date().epochMilliseconds
        ) else { return nil }
        if movedHost, let oldId = snapshot.previousDraftId, let previousClient {
            try? await previousClient.deleteNewDraft(oldId)
        }
        return saved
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

        if let wantedAgent = plan.agent, agents.contains(where: { $0.name == wantedAgent && $0.available }) {
            agent = wantedAgent
        }
        if let opts = plan.options {
            chosenOptions = opts
        }
        if let branch = plan.branch {
            picked = branch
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
    }
}

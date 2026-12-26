import Foundation

// Server-side draft sync for an active conversation (ADR 0110).
extension ConversationModel {
    /// Hydrates the composer from the server's draft when local memory is empty (e.g. after restart or on another device).
    public func hydrateDraft(_ serverDraft: SessionDraftRecord?) {
        guard let serverDraft, serverDraft.isEmpty == false else { return }
        guard draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && files.isEmpty else { return }
        hydratingDraft = true
        defer { hydratingDraft = false }
        draft = serverDraft.text
        files = serverDraft.files.map(\.attachedFile)
        picked = serverDraft.references.map(\.messageReference)
        draftDirty = false
    }

    /// Current composer content encoded for the server, or nil when empty.
    public func currentDraftRecord() -> SessionDraftRecord? {
        let readyFiles = files.filter { $0.uploading == nil && $0.problem == nil && $0.copy != nil }.map(DraftAttachmentRecord.init)
        let record = SessionDraftRecord(text: draft, files: readyFiles, references: picked.map(DraftReferenceRecord.init), updatedAt: Date().epochMilliseconds)
        return record.isEmpty ? nil : record
    }

    /// The person discarded the draft from the list while the conversation is open: nothing of it stays, and nothing saves it again.
    public func discardDraft() {
        hydratingDraft = true
        defer { hydratingDraft = false }
        (draft, files, picked) = ("", [], [])
        draftSyncTask?.cancel()
        draftSyncTask = nil
        draftDirty = false
    }

    func draftChanged() {
        memory.saveDraft(key, draft)
        if hydratingDraft == false { markDraftDirty() }
    }

    func saveUnsent() { memory.saveUnsent(key, Unsent(files: files, queued: queued, references: picked, answerDrafts: answerDrafts)) }

    func keepUnsent() {
        saveUnsent()
        if hydratingDraft == false { markDraftDirty() }
    }

    func markDraftDirty() {
        draftDirty = true
        scheduleDraftSync()
    }

    /// Debounces draft writes (~500 ms) so typing never floods the host while still surviving crashes and app quits.
    private func scheduleDraftSync() {
        draftSyncTask?.cancel()
        draftSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard Task.isCancelled == false, let self else { return }
            await self.pushDraftNow()
        }
    }

    /// Immediately flushes local composer edits to the host (no-op when untouched, so opening and leaving never wipes another device's draft).
    public func flushDraft() {
        draftSyncTask?.cancel()
        draftSyncTask = nil
        guard draftDirty else { return }
        draftDirty = false
        let payload = currentDraftRecord()
        let sid = sessionId
        guard let host = try? owner() else { return }
        Task { try? await host.setDraft(sid, draft: payload) }
    }

    private func pushDraftNow() async {
        guard draftDirty else { return }
        draftDirty = false
        guard let host = try? owner() else { return }
        try? await host.setDraft(sessionId, draft: currentDraftRecord())
    }
}

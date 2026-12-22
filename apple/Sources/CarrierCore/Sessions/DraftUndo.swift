import Foundation
import Observation

/// Shared undo state for discarding a session draft or New session draft from the sidebar on macOS and iOS (ADR 0110).
@MainActor @Observable public final class DraftUndo {
    public enum Deleted: Equatable {
        case session(SessionKey, SessionDraftRecord)
        case newSession(NewSessionDraftRow)
    }

    public private(set) var deleted: Deleted?
    @ObservationIgnored private var clearTask: Task<Void, Never>?

    public init() {}

    public func discardNewDraft(_ row: NewSessionDraftRow, actions: SessionActions) {
        remember(.newSession(row))
        Task { _ = await actions.deleteNewDraft(row.key) }
    }

    public func discardSessionDraft(_ row: SessionRow, actions: SessionActions, memory: OptionsMemory = .userDefaults) {
        guard let draft = row.draft, draft.isEmpty == false else { return }
        memory.saveDraft(row.key, "")
        memory.saveUnsent(row.key, Unsent())
        remember(.session(row.key, draft))
        Task { _ = await actions.setDraft(row.key, draft: nil) }
    }

    public func undo(actions: SessionActions, memory: OptionsMemory = .userDefaults) {
        clearTask?.cancel()
        clearTask = nil
        guard let item = deleted else { return }
        deleted = nil
        Task {
            switch item {
            case .session(let key, let draft):
                memory.saveDraft(key, draft.text)
                memory.saveUnsent(key, Unsent(files: draft.files.map(\.attachedFile), references: draft.references.map(\.messageReference)))
                _ = await actions.setDraft(key, draft: SessionDraftRecord(text: draft.text, files: draft.files, references: draft.references, updatedAt: Date().epochMilliseconds))
            case .newSession(let row):
                _ = await actions.saveNewDraft(
                    host: row.host, id: row.record.id, text: row.record.text, files: row.record.files,
                    references: row.record.references, plan: row.record.plan, updatedAt: Date().epochMilliseconds
                )
            }
        }
    }

    private func remember(_ item: Deleted) {
        deleted = item
        clearTask?.cancel()
        clearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard Task.isCancelled == false else { return }
            self?.deleted = nil
        }
    }
}

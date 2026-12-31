import Foundation
import Observation
import Synchronization

public enum SessionRemovalKind: Sendable {
    case archive
    case delete
    case clear
}

/// Archives, restores and deletes sessions through the host that owns each one, found by its key (docs/adr/server/0077). Each call returns what the host refused, in words,
/// nil when it worked; a session whose host is gone is refused in words and nothing is sent anywhere else. `changed` is told, with the key, after a success so the lists of
/// the host the call went to are read again.
@Observable public final class SessionActions {
    @ObservationIgnored private let hosts: SessionHosts
    @ObservationIgnored private let log: (String) -> Void
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored public var changed: (SessionKey) -> Void = { _ in }
    /// Said when `archiving` changes, for the lists to be drawn again.
    @ObservationIgnored public var archivingChanged: () -> Void = {}
    /// The sessions the person archived and that the host's list does not show archived yet: the lists draw them as archived at once, so the
    /// row goes when it is asked and not when the host has ended its agent and the next read arrives.
    @ObservationIgnored private let leaving = Mutex<Set<SessionKey>>([])
    public var archiving: Set<SessionKey> { leaving.withLock { $0 } }
    @ObservationIgnored public var confirmSessionRemoval: @MainActor (SessionRemovalKind, [SessionKey]) async -> Bool = { _, _ in true }
    @ObservationIgnored public var didRemoveSession: @MainActor (SessionKey) -> Void = { _ in }
    /// Only after a delete the host accepted: `didRemoveSession` also runs on archive, and an archived session can be restored.
    @ObservationIgnored public var didDeleteSession: @MainActor (SessionKey) -> Void = { _ in }

    /// What the app calls at start: a deleted session takes with it what `memory` kept for it.
    public func forgetDeletedSessions(in memory: OptionsMemory) { didDeleteSession = { memory.forget($0) } }

    public init(
        hosts: @escaping SessionHosts, preferences: AppPreferences = AppPreferences(),
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        self.hosts = hosts
        self.preferences = preferences
        self.log = log
    }

    public func archive(_ key: SessionKey) async -> String? {
        guard await confirmSessionRemoval(.archive, [key]) else { return nil }
        leaving.withLock { _ = $0.insert(key) }
        archivingChanged()
        let refusal = await run("archive", key) { try await $0.archive(key.id, true) }
        if refusal == nil {
            await didRemoveSession(key)
        } else {
            // the host did not archive it: the row comes back, and the words tell why
            leaving.withLock { _ = $0.remove(key) }
            archivingChanged()
        }
        return refusal
    }

    public func restore(_ key: SessionKey) async -> String? {
        leaving.withLock { _ = $0.remove(key) }
        return await run("restore", key) { try await $0.archive(key.id, false) }
    }

    /// Forgets the sessions the host's list has caught up with: the ones it lists archived, and the ones it no longer lists.
    public func settle(_ rows: [SessionRow]) {
        leaving.withLock { keys in keys = keys.filter { key in rows.first { $0.key == key }.map { $0.archived == false } ?? false } }
    }

    public func delete(_ key: SessionKey) async -> String? {
        guard await confirmSessionRemoval(.delete, [key]) else { return nil }
        return await deleteConfirmedSession(key)
    }

    /// The person's marks go to the host that owns the session, which keeps them (ADR 0103); each answers what the host refused in words, nil when it worked. A host older than the app refuses the request itself.
    public func pin(_ key: SessionKey, _ pinned: Bool) async -> String? { await run(pinned ? "pin" : "unpin", key) { try await $0.pin(key.id, pinned) } }

    /// Snoozes the session until `until`, or brings it back with nil.
    public func snooze(_ key: SessionKey, until: Date?) async -> String? { await run(until == nil ? "bring back" : "snooze", key) { try await $0.snooze(key.id, until: until) } }

    /// Marks the session seen at `at`: the time of the activity read, and the epoch for Mark as unread.
    public func seen(_ key: SessionKey, at: Date) async -> String? { await run("mark as seen", key) { try await $0.seen(key.id, at: at) } }

    /// Sets or clears the unsent composer draft on an existing session (ADR 0110).
    @discardableResult public func setDraft(_ key: SessionKey, draft: SessionDraftRecord?) async -> String? {
        await run("save draft", key) { try await $0.setDraft(key.id, draft: draft) }
    }

    /// Creates or updates a New session draft on `host` (ADR 0110), returning the saved record.
    @discardableResult public func saveNewDraft(
        host: String, id: String? = nil, text: String, files: [DraftAttachmentRecord] = [], references: [DraftReferenceRecord] = [],
        plan: NewSessionDraftPlanRecord, updatedAt: Int? = nil
    ) async -> (draft: NewSessionDraftRecord?, refusal: String?) {
        let key = SessionKey(host: host, id: id ?? "")
        switch await attempt("save draft", key, { try await $0.saveNewDraft(id: id, text: text, files: files, references: references, plan: plan, updatedAt: updatedAt) }) {
        case .success(let saved): return (saved, nil)
        case .failure(let refusal): return (nil, refusal.words)
        }
    }

    /// Deletes a New session draft on `host` (ADR 0110).
    @discardableResult public func deleteNewDraft(_ key: DraftKey) async -> String? {
        await run("delete draft", SessionKey(host: key.host, id: key.id)) { try await $0.deleteNewDraft(key.id) }
    }

    /// The same when it is not the person's doing (`SeenMarks`): whether the host answered, kept or refused, so what could not be asked is asked again.
    func markSeen(_ key: SessionKey, at: Date) async -> Bool {
        if case .failure(let refusal) = await attempt("mark as seen", key, { try await $0.seen(key.id, at: at) }) { return refusal.answered }
        return true
    }

    /// Ends the turn that is in progress.
    public func stop(_ key: SessionKey) async -> String? { await run("stop", key) { try await $0.interrupt(key.id) } }

    /// Sends the session to sleep: its agent closes and a message wakes it.
    public func sleep(_ key: SessionKey) async -> String? { await run("send to sleep", key) { try await $0.close(key.id) } }

    public func rename(_ key: SessionKey, _ title: String) async -> String? { await run("rename", key) { try await $0.rename(key.id, title) } }

    public func regenerateTitle(_ key: SessionKey) async -> String? { await run("regenerate the title", key) { _ = try await $0.regenerateTitle(key.id) } }

    /// Writes the session's title again and answers the new one, or what the host refused in words.
    public func regeneratedTitle(_ key: SessionKey) async -> (title: String?, refusal: String?) {
        switch await attempt("regenerate the title", key, { try await $0.regenerateTitle(key.id) }) {
        case .success(let title): (title, nil)
        case .failure(let refusal): (nil, refusal.words)
        }
    }

    /// What an alert before a delete is: the question to ask, or what the host refused when it was asked what the deletion would discard.
    public enum Confirmation: Equatable {
        case ask(Question)
        /// The person switched the question off: delete without asking.
        case proceed
        case refused(String)
    }

    /// Asks the host what deleting the session would discard and builds its question; the deletion must not go ahead without it,
    /// unless the person switched the question off. A scratch session is never asked about: its folder goes with it and nothing is worth keeping (story 6 of docs/specs/scratch-sessions.md).
    public func confirmDelete(_ row: SessionRow) async -> Confirmation {
        // a delete that stops processes says so even when the person switched the question off
        guard row.scratch == false, preferences.confirmDelete || processesStopped(row).isEmpty == false else { return .proceed }
        switch await preview("delete \(row.id)", [row.key]) {
        case .success(let previews): return .ask(deleteSessionQuestion(row, worktree: previews.first { $0.sessionId == row.id }?.worktree))
        case .failure(let refusal): return .refused(refusal.words)
        }
    }

    /// The same for Clear sessions: one request for each host, so a commit two worktrees of a host share counts once. A host that refuses refuses the whole question.
    /// The scratch sessions are not asked about (and not previewed): with nothing else to clear it goes ahead without a question.
    public func confirmClear(_ rows: [SessionRow]) async -> Confirmation {
        let keys = rows.filter { $0.scratch == false }.map(\.key)
        guard keys.isEmpty == false || rows.isEmpty else { return .proceed }
        var previews: [SessionDeletePreview] = []
        let byHost = Dictionary(grouping: keys, by: \.host)
        for host in byHost.keys.sorted() {
            switch await preview("clear \(rows.count) sessions", byHost[host] ?? []) {
            case .success(let read): previews += read
            case .failure(let refusal): return .refused(refusal.words)
            }
        }
        return .ask(clearSessionsQuestion(count: rows.count, previews: previews))
    }

    /// Deletes each session; one the host refuses does not stop the rest, and a host that stops answering stops the ones that belong to it.
    public func clear(_ keys: [SessionKey], bundle: Bundle? = nil, locale: Locale = .current) async -> String? {
        guard keys.isEmpty == false, await confirmSessionRemoval(.clear, keys) else { return nil }
        var deleted = 0
        var refusal: String?
        // a host that stops answering ends the deletes sent to it, not the ones of another host
        var silent: Set<String> = []
        let summary = { (message: String) in Copy.archiveClearPartial(total: keys.count, deleted: deleted, message: message, bundle: bundle, locale: locale) }
        for key in keys where silent.contains(key.host) == false {
            if let failed = await deleteConfirmedSession(key) {
                if refusal == nil { refusal = failed }
                if [ControlError.closed, .remote(.serverUnanswered)].map(ConversationModel.words).contains(failed) { silent.insert(key.host) }
            } else {
                deleted += 1
            }
        }
        return refusal.map(summary)
    }

    private func deleteConfirmedSession(_ key: SessionKey) async -> String? {
        if let failed = await run("delete", key, { try await $0.delete(key.id) }) {
            return failed
        }
        await forgot(key)
        return nil
    }

    /// The host deleted the session on a request that is not `delete` (a cancelled fork): the app lets go of it as after one.
    public func deletedByHost(_ key: SessionKey) async {
        changed(key)
        await forgot(key)
    }

    private func forgot(_ key: SessionKey) async {
        await didRemoveSession(key)
        await didDeleteSession(key)
    }

    private struct Refusal: Error {
        let words: String
        /// Whether the host answered with a refusal; false when it could not be asked.
        var answered = true
    }

    /// What deleting `keys`, all of one host, would discard.
    private func preview(_ doing: String, _ keys: [SessionKey]) async -> Result<[SessionDeletePreview], Refusal> {
        guard let key = keys.first, let host = await hosts(key) else {
            log("could not ask what \(doing) would discard: the host of the session is gone")
            return .failure(Refusal(words: ConversationModel.words(ControlError.remote(.sessionHostGone))))
        }
        do {
            return .success(try await host.deletePreview(keys.map(\.id)))
        } catch {
            let words = ConversationModel.words(error)
            if case ControlError.remote = error {} else { log("could not ask what \(doing) would discard: \(words)") }
            return .failure(Refusal(words: words))
        }
    }

    private func run(_ doing: String, _ key: SessionKey, _ call: (SessionsHost) async throws -> Void) async -> String? {
        if case .failure(let refusal) = await attempt(doing, key, { try await call($0) }) { return refusal.words }
        return nil
    }

    /// `run` that keeps what the call answers. The call goes to the host that owns `key` and to no other; with that host gone it is refused in words and nothing is sent.
    private func attempt<Answer>(_ doing: String, _ key: SessionKey, _ call: (SessionsHost) async throws -> Answer) async -> Result<Answer, Refusal> {
        guard let host = await hosts(key) else {
            log("session \(key.stored): could not \(doing): its host is gone")
            return .failure(Refusal(words: ConversationModel.words(ControlError.remote(.sessionHostGone))))
        }
        do {
            let answer = try await call(host)
            changed(key)
            return .success(answer)
        } catch {
            let words = ConversationModel.words(error)
            // a refusal is the host answering as it should; anything else is a failure to talk to it
            if case ControlError.remote = error { return .failure(Refusal(words: words)) }
            log("session \(key.stored): could not \(doing): \(words)")
            return .failure(Refusal(words: words, answered: false))
        }
    }
}

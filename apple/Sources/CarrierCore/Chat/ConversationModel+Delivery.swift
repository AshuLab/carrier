import Foundation
import Observation

extension ConversationModel {
    /// What a host whose `events` do not say whether the session runs says of it in its lists: the active one first, the archive when it is not there.
    func readSessionFromLists() async throws {
        if let session = try await owner().list(archived: false).first(where: { $0.id == sessionId }) {
            agent = session.agent
            live = session.live
            archived = false
            known = true
            preparingSession = session.state == .preparing
            background = session.background
            baseFolder = session.workspace?.base ?? session.folder
            folder = session.folder
        } else if let session = try await owner().list(archived: true).first(where: { $0.id == sessionId }) {
            agent = session.agent
            live = false
            archived = true
            known = true
            preparingSession = false
            background = []
        } else {
            live = false
            archived = false
            known = false
            preparingSession = false
            background = []
        }
    }

    func settleAsleep(first: Bool) {
        if live || archived || known == false || preparingSession || waking {
            closedSince = nil
        } else if closedSince == nil {
            closedSince = first ? .distantPast : .now
        }
        let next = closedSince.map { Date.now.timeIntervalSince($0) >= Self.settle } ?? false
        if asleep != next { asleep = next }
    }

    /// Sends the text, resuming the session first when the host's list says it is not live. A refusal is shown and the text goes back
    /// to the box when it came from there or from the queue (`refill`); on success the box is emptied unless the person has typed something else.
    /// Whether the host took the message.
    @discardableResult
    func deliver(_ text: String, refill: Bool = true, typed: Bool = true, naming: [MessageReference] = []) async -> Bool {
        guard takesMessages else { return false }
        // the project's folder was deleted: nothing is asked of the host, and what was typed stays in the box
        if folderGone {
            refusal = .folderGone
            return false
        }
        let tags = sentReferences(in: text, picked: picked) + naming
        sends += 1
        waking = true
        asleep = false
        defer { waking = false }
        // the box empties on Enter and not when the host has answered; a refusal puts the text back
        if refill, draft.trimmingCharacters(in: .whitespacesAndNewlines) == text { draft = "" }
        sentTags = tags
        do {
            if pendingAgent == nil {
                outgoing = Outgoing(text: text, afterId: events.last?.id ?? 0)
                await remake()
            } else {
                try await switchToPendingAgent(message: text)
            }
            if try await runs() == false { try await wake() }
            do {
                try await hand(text, tags: tags)
            } catch ControlError.remote(let refusal) where refusal.has("session.closed") {
                try await wake()
                try await hand(text, tags: tags)
            }
        } catch {
            if outgoing?.switched == nil {
                outgoing = nil
                await remake()
            }
            refusal = report(error, "send the message")
            (refusedText, refusedTyped) = (text, typed)
            if refill, draft.isEmpty { putBack(text) }
            return false
        }
        clearRefusal()
        if unheard(with: text) != nil { unheard = nil }
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) == text { draft = "" }
        // the tags went with the message: a later word typed like one is plain text, not a tag with the model and effort picked for this one;
        // what the box or the queue still names stays
        let stillNamed = sentReferences(in: [draft, queued ?? ""].joined(separator: "\n"), picked: picked)
        picked.removeAll { tags.contains($0) && stillNamed.contains($0) == false }
        sends += 1
        busy = true
        working = true
        // the loop may be in a long wait of an idle session: the turn that just began is read at the turn's pace from now
        nap.wake()
        await poll()
        return true
    }

    /// Steers an active turn by sending `send(..., steer: true)` without calling `interruptTurn`.
    /// Shows `outgoing` until the host records the `user` event, leaves any already-queued message intact, and moves the message
    /// cleanly into `queued` without showing an error banner if the host refuses with `session.notSteerable` or `request.invalid`.
    @discardableResult
    func steer(_ text: String, fromQueue: Bool, naming: [MessageReference] = []) async -> Bool {
        guard takesMessages else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return false }
        if folderGone {
            refusal = .folderGone
            if fromQueue { requeue(trimmed) }
            return false
        }
        if canSteerTurn == false || pendingApprovals(rows).isEmpty == false || invokedCommand(in: trimmed, among: shownCommands) != nil {
            if fromQueue {
                requeue(trimmed)
            } else {
                if draft.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed { draft = "" }
                queued = queued.map { joinedMessages($0, trimmed) } ?? trimmed
                clearRefusal()
            }
            return false
        }
        let tags = sentReferences(in: trimmed, picked: picked) + naming
        sends += 1
        waking = true
        asleep = false
        defer { waking = false }
        if fromQueue == false, draft.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed { draft = "" }
        sentTags = tags
        outgoing = Outgoing(text: trimmed, afterId: events.last?.id ?? 0)
        await remake()
        do {
            do {
                try await owner().send(sessionId, trimmed, command: nil, references: tags, steer: true, unheard: unheard(with: trimmed))
            } catch ControlError.remote(let refusal) where refusal.has("session.closed") {
                try await wake()
                try await owner().send(sessionId, trimmed, command: nil, references: tags, steer: true, unheard: unheard(with: trimmed))
            }
        } catch ControlError.remote(let refusal) where refusal.has("session.notSteerable") || refusal.has("request.invalid") {
            outgoing = nil
            await remake()
            clearRefusal()
            if fromQueue {
                requeue(trimmed)
            } else if let existing = queued, invokedCommand(in: existing, among: shownCommands) != nil {
                giveBack(trimmed)
                self.refusal = .commandQueues
            } else {
                queued = queued.map { joinedMessages($0, trimmed) } ?? trimmed
            }
            return false
        } catch {
            outgoing = nil
            await remake()
            refusal = report(error, "send the message")
            // one that came from the queue is there again: held here too, it could be sent twice
            (refusedText, refusedTyped) = (fromQueue ? nil : trimmed, true)
            if fromQueue { requeue(trimmed) } else { giveBack(trimmed) }
            return false
        }
        clearRefusal()
        if unheard(with: trimmed) != nil { unheard = nil }
        if fromQueue == false, draft.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed { draft = "" }
        let stillNamed = sentReferences(in: [draft, queued ?? ""].joined(separator: "\n"), picked: picked)
        picked.removeAll { tags.contains($0) && stillNamed.contains($0) == false }
        sends += 1
        busy = true
        working = true
        nap.wake()
        await poll()
        return true
    }

    /// A message taken from the queue goes back to its start.
    private func requeue(_ text: String) {
        queued = queued.map { joinedMessages(text, $0) } ?? text
    }

    /// A steer that did not go returns to the box, above what was typed meanwhile, unless a try before this one left it there.
    private func giveBack(_ text: String) {
        if draft.contains(text) == false { putBack(text) }
    }

    /// Whether the session's agent runs: what the last reply said, else the host's list.
    private func runs() async throws -> Bool {
        if answered, failures == 0 { return live }
        return try await owner().list(archived: false).first { $0.id == sessionId }?.live == true
    }

    private func wake() async throws {
        try await owner().resume(sessionId)
        await applyWakeOptions()
    }

    /// Gives the message to the host. One that starts with the name of a command the session lists invokes it; the host composes what the provider is told.
    private func hand(_ text: String, tags: [MessageReference]) async throws {
        if let invoked = invokedCommand(in: text, among: shownCommands) {
            try await owner().send(sessionId, invoked.arguments, command: invoked.command.id, references: sentReferences(in: invoked.arguments, picked: picked))
        } else {
            try await owner().send(sessionId, text, command: nil, references: tags, steer: false, unheard: unheard(with: text))
        }
    }

    /// Sends the answer of a session this chat created, or of a provider run it started, as a message of the person (the answer row's "Read it in this chat"): the agent gets it as it would a typed message and a turn starts.
    /// Not while a turn is open (the button is disabled): the composer holds one message for then and this one must not replace it. The row says it was sent from now (`answersAsked`) and goes back to the button if the host refuses.
    public func readAnswer(_ back: HandBack) async {
        guard busy == false, answersAsked.contains(back.session) == false else { return }
        answersAsked.insert(back.session)
        if await deliver(back.message(), refill: false, typed: false) == false { answersAsked.remove(back.session) }
    }

    /// The choices made while the session was closed, now that its agent runs: the model first, as the reasoning levels depend on it. One
    /// the host refuses is said in words and the rest still go.
    private func applyWakeOptions() async {
        let waiting = wakeOptions.sorted { ($0.key == "model" ? 0 : 1, $0.key) < ($1.key == "model" ? 0 : 1, $1.key) }
        wakeOptions = [:]
        for (option, value) in waiting {
            do {
                try await owner().setOption(sessionId, option: option, value: value)
            } catch {
                optionRefusal = report(error, "change the option").text
            }
        }
    }

    /// A send that did not reach the server gets no banner with a Try again, so the person's words go back to the box first.
    public func giveBackUnsent() {
        if let refusedText, refusedTyped { giveBack(refusedText) }
        clearRefusal()
    }

    /// An option the server could not be asked to change is the toast's to say: true when that is what the notice said, which goes.
    public func dropUnreachedOption() -> Bool {
        guard let optionRefusal, Refusal.saysConnection(optionRefusal) else { return false }
        self.optionRefusal = nil
        return true
    }

    /// The refusal was told some other way: the banner goes.
    public func clearRefusal() {
        refusal = nil
        refusedText = nil
    }

    func report(_ error: Error, _ doing: String) -> Refusal {
        let refusal = Self.refusal(error)
        // a refusal is the host answering as it should; anything else is a failure to talk to it
        if case ControlError.remote = error { return refusal }
        log("session \(sessionId): could not \(doing): \(refusal.text)")
        return refusal
    }

    nonisolated static func words(_ error: Error) -> String { refusal(error).shown() }

    nonisolated static func refusal(_ error: Error) -> Refusal {
        switch error {
        case ControlError.closed: .hostNotAnswering
        case ControlError.remote(let refusal): refusal
        case ControlError.timeout: .hostTookTooLong
        case ControlError.unanswered: .serverUnanswered
        default: .hostNotUnderstood
        }
    }
}

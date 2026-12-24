import Foundation
import Observation

extension NewSessionModel {
    public var canSend: Bool { canSendWithText && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }

    /// Whether everything but the text is ready.
    public var canSendWithText: Bool {
        guard hasWorkspace, noHostAnswers == false, agents.contains(where: { $0.name == agent && $0.available }), sending == false else { return false }
        guard worktree else { return true }
        if case .problem = nameState { return false }
        return startPoint != nil && (worktreeName.isEmpty == false || toClone)
    }

    /// Where the plan works, nil while nothing is chosen. Scratch goes only to a host that offers it, and none that does not.
    var planWorkspace: PlanWorkspace? {
        if scratch { return inScratch ? .scratch : nil }
        return folder.map { newProject.map(PlanWorkspace.newProject) ?? repo.map(PlanWorkspace.repo) ?? .folder($0) }
    }

    /// What `send` asks `open` for: nil in the base folder.
    var worktreeRequest: WorktreeRequest? {
        guard worktree, let point = startPoint else { return nil }
        let name = worktreeName.isEmpty ? nil : worktreeName
        guard let side = point.side else { return WorktreeRequest(from: point.ref, name: name) }
        return WorktreeRequest(from: point.branch, name: name, startFrom: side)
    }

    /// Opens the session with one request that carries the plan and the first message, and returns the session's id to select, nil when
    /// `open` was refused or was not made (the draft keeps the text and says why). The host prepares the session in the background and its
    /// conversation shows the steps; the message is kept in `takeFirstMessage` for it.
    public func send() async -> String? {
        guard canSend else { return nil }
        return await open(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Whether the iPhone's box may send: something is to go (text or a file), every file is up, the server has been read, and the rest is ready.
    public var canSendBox: Bool { canSendWithText && stalled == false && phoneBoxCanSend(text: text, files: files) }

    /// `send` for a box that keeps its files beside the text (the iPhone's): they go as paths under what is typed, as a session's do (`ConversationModel.submitDraft`). A copy the host may have swept
    /// is uploaded again first and this send does nothing: the box is off until it is up. A refusal leaves the text and the files as they were.
    public func sendWithFiles() async -> String? {
        guard canSendBox, files.isEmpty || uploads.refreshStale() == false else { return nil }
        let written = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return await open(files.isEmpty ? written : messageWithAttachments(written, files: files).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The words over the box go: a connection failure is said by the toast and the capsule.
    public func clearRefusal() { refusal = nil }

    private func open(_ written: String) async -> String? {
        guard let place = planWorkspace, let agent else { return nil }
        let message = replyMessage(quote: quote, text: written, among: agentCommands)
        let typed = text
        sending = true
        refusal = nil
        defer { sending = false }
        guard await ensureHost() else {
            refusal = .hostNotRunning
            return nil
        }
        let id: String
        do {
            var plan = SessionPlan(agent: agent, workspace: place, branch: branchChange?.to, worktree: worktreeRequest, options: chosenOptions, text: message)
            plan.references = sentReferences(in: message, picked: pickedReferences)
            id = try await host.open(plan: plan)
        } catch {
            refusal = report(error, "open the session")
            return nil
        }
        firstMessages[id] = message
        hosts?.remember(hostId)
        await deleteSavedDraft()
        // what was typed while the message went is not part of it
        let more = text == typed ? "" : text.hasPrefix(typed) ? String(text.dropFirst(typed.count)).trimmingCharacters(in: .whitespacesAndNewlines) : text
        if more.isEmpty == false { typedSince[id] = BoxContent(text: more, references: sentReferences(in: more, picked: pickedReferences)) }
        blank()
        return id
    }

    /// The first message of a session this draft opened, handed over once to the conversation that shows it.
    public func takeFirstMessage(of id: String) -> String? { firstMessages.removeValue(forKey: id) }

    /// What was typed while the first message of the session `id` was on its way, handed over once to its box.
    public func takeTypedSince(of id: String) -> BoxContent? { typedSince.removeValue(forKey: id) }

    func report(_ error: Error, _ doing: String) -> Refusal {
        let refusal = ConversationModel.refusal(error)
        // a refusal is the host answering as it should; anything else is a failure to talk to it
        if case ControlError.remote = error { return refusal }
        log("new session: could not \(doing): \(refusal.text)")
        return refusal
    }
}

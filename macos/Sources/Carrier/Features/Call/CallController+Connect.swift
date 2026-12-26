import CarrierCore
import Foundation

/// The session of a call: opened, or found again, and told who it can reach.
extension CallController {
    /// The first call downloads its models: asked for before, with what a call does with what is said.
    func mayDownload() -> Bool {
        let models = CallModels.shared
        if models.onDisk(language) || models.downloading(language) != nil { return true }
        let size = Int64(models.missingMegabytes(language)) * 1_000_000
        return ask(Question(title: Copy.callsDownloadTitle(), message: Copy.callsDownloadMessage(size: size.formatted(.byteCount(style: .file))), confirm: Copy.callsDownloadConfirm()), destructive: false)
    }

    /// Opens the session on the model the page says.
    func dial(_ agent: ChatAgent) async throws -> (ConversationModel, Int) {
        let catalog = ReferenceCatalog.of(HostConnections.shared.thisMac.id)
        // the models kept from before are enough: the page asks for them again
        if catalog.offers[agent.name] == nil { await catalog.loadOffer(agent.name) }
        // only a model of that provider: the saved one may be of another
        let models = modelOptions(catalog.offers[agent.name]).map(\.id)
        let saved = AppPreferences().value(Preference.callModel)
        return try await connect(agent, models.first { $0 == saved } ?? models.first { $0.contains("haiku") || $0.contains("luna") })
    }

    /// The operator's conversation, told that a call begins, and the last event before that. Its answer is the greeting, so a brain that does not answer is not heard as ready.
    func connect(_ agent: ChatAgent, _ brain: String?) async throws -> (ConversationModel, Int) {
        let mac = HostConnections.shared.thisMac
        func open(_ id: String) -> ConversationModel { ConversationView.makeModel(key: SessionKey(host: mac.id, id: id)) }
        let last = ReferenceCatalog.of(mac.id).sessions.filter(\.call).max { $0.lastActiveAt < $1.lastActiveAt }
        if let last, continuesCall(last, agent: agent.name, now: Date()) {
            let model = open(last.id)
            await model.poll()
            let (seen, reach) = (model.lastEventId, reachable(from: model.key))
            if let brain { await model.setOption("model", brain) }
            // one kept for when the open turn ends was taken too
            let taken = await model.say(opening(reach, again: true), naming: reach)
            guard taken || model.queued != nil else { throw DictationFailure(model.refusal?.shown() ?? Copy.callsNotTaken()) }
            return (model, seen)
        }
        var reach = reachable(from: SessionKey(host: mac.id, id: last?.id ?? ""))
        var options = agent.harness == "codex" ? ["sandbox": "workspace-write", "approvalPolicy": "on-request"] : ["permissionMode": "auto"]
        options["effort"] = "low"
        options["model"] = brain
        var plan = SessionPlan(agent: agent.name, workspace: .scratch, options: options, text: opening(reach, before: last))
        // the host takes 20: the last call has a place among them, for the agent to read when the person speaks of it
        if let last { reach = reach.prefix(19) + [.session(last.id, token: "@" + (last.title ?? Copy.callsOperator()))] }
        plan.references = reach
        plan.call = true
        let id = try await mac.client.open(plan: plan)
        try await mac.client.rename(id, Copy.callsOperator())
        // one call in the list; the clock of the scratch sessions deletes the archived ones
        for old in ReferenceCatalog.of(mac.id).sessions where old.call && old.id != id {
            do { try await mac.client.archive(old.id, true) } catch { callLog("the last call could not be archived: \(error)") }
        }
        return (open(id), 0)
    }

    /// The sessions the agent of the call may read and write to: the person gives them by calling. The host takes 20 in a message.
    func reachable(from key: SessionKey) -> [MessageReference] {
        sessionChoices(ReferenceCatalog.of(key.host).sessions, current: key.id, folder: nil, query: "")
            .sorted { $0.lastActiveAt > $1.lastActiveAt }.prefix(20)
            .map { .session($0.id, token: "@" + String($0.title.replacingOccurrences(of: "\n", with: " ").prefix(250))) }
    }

    /// The sessions of the person that the call tells about.
    func others(_ key: SessionKey) -> [SessionRecord] {
        ReferenceCatalog.of(key.host).sessions.filter { $0.id != key.id && $0.call == false && $0.archived == false && $0.parentSessionId == nil }
    }

    /// The first message of a call. How to behave in one is in the instructions the host opens the session with (`src/sessions/instructions.ts`); here goes only what changes from call to call.
    private func opening(_ reach: [MessageReference], again: Bool = false, before: SessionRecord? = nil) -> String {
        let sessions = reach.map { "- \"\($0.token.dropFirst())\" (id \($0.target))" }.joined(separator: "\n")
        return """
        (Carrier: \(again ? "the person calls again, a while after hanging up" : "a call starts"). Speak \(language == "es" ? "Spanish" : "English"). \(reach.isEmpty ? "There are no other sessions." : "Their sessions, the most recent first; session_list says how each one is:")
        \(sessions)\(before.map { "\nThe call before this one is the session with id \($0.id): read it only if they speak of something from it." } ?? ""))

        Greet me in one short sentence, without using tools.
        """
    }
}

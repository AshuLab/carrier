import CarrierCore
import Foundation

/// The session of a call: opened, or found again, and told who it can reach.
extension CallController {
    /// Who can take a call. Antigravity has no permission levels, so it cannot drive other sessions.
    static var agents: [ChatAgent] { ReferenceCatalog.of(HostConnections.shared.thisMac.id).agents.filter { $0.found && $0.harness != "agy" } }

    /// What a call is held in: what Settings said when it started, which may change meanwhile.
    struct Setup {
        let model: CallVoiceModel
        let language: CallLanguage
        let voice: String

        /// The voice chosen in Settings when the call can use it, so it can still be changed during the call; else the one it started with.
        func voice(saved: String) -> String { model.voices(language).contains { $0.id == saved } ? saved : voice }
    }

    var setup: Setup {
        if let atStart { return atStart }
        let preferences = AppPreferences()
        let model = CallModels.chosen
        let language = model.language(preferences.value(Preference.callLanguage))
        return Setup(model: model, language: language, voice: model.voice(preferences.value(Preference.callVoice), language: language).id)
    }
    var language: CallLanguage { setup.language }
    /// Carrier's own phrases in the language of the call, which may not be the app's.
    var phrases: CallPhrases { language.phrases }

    /// The first call downloads its models: asked for before, with what a call does with what is said.
    func mayDownload() -> Bool {
        let models = CallModels.shared
        let size = Int64(models.missingMegabytes(language)) * 1_000_000
        if size == 0 { return true }
        return ask(Question(title: Copy.callsDownloadTitle(), message: Copy.callsDownloadMessage(size: size.formatted(.byteCount(style: .file)), language: dictationLanguageName(language.rawValue)), confirm: Copy.callsDownloadConfirm()), destructive: false)
    }

    /// Opens the session on the model the page says.
    func dial(_ agent: ChatAgent) async throws -> ConversationModel {
        let catalog = ReferenceCatalog.of(HostConnections.shared.thisMac.id)
        // the models kept from before are enough: the page asks for them again
        if catalog.offers[agent.name] == nil { await catalog.loadOffer(agent.name) }
        // only a model of that provider: the saved one may be of another
        let models = modelOptions(catalog.offers[agent.name]).map(\.id)
        let saved = AppPreferences().value(Preference.callModel)
        return try await connect(agent, models.first { $0 == saved } ?? models.first { $0.contains("haiku") || $0.contains("luna") })
    }

    /// The operator's conversation, told that a call begins: each call has a session of its own (ADR 0115). Its answer is the greeting, so a brain that does not answer is not heard as ready.
    func connect(_ agent: ChatAgent, _ brain: String?) async throws -> ConversationModel {
        let mac = HostConnections.shared.thisMac
        let last = ReferenceCatalog.of(mac.id).sessions.filter(\.call).max { $0.lastActiveAt < $1.lastActiveAt }
        // the host takes 20: the last call has a place among them, for the agent to read when the person speaks of it
        let reach = Array(reachable(from: SessionKey(host: mac.id, id: last?.id ?? "")).prefix(last == nil ? 20 : 19))
        var options = agent.harness == "codex" ? ["sandbox": "workspace-write", "approvalPolicy": "on-request"] : ["permissionMode": "auto"]
        options["effort"] = "low"
        options["model"] = brain
        var plan = SessionPlan(agent: agent.name, workspace: .scratch, options: options, text: opening(reach, before: last))
        plan.references = reach + (last.map { [.session($0.id, token: "@" + ($0.title ?? Copy.callsOperator()))] } ?? [])
        plan.call = true
        let id = try await mac.client.open(plan: plan)
        try await mac.client.rename(id, Copy.callsOperator())
        // the ones before are only read from here on; the clock deletes them (`callDeleteAfterDays`)
        for old in ReferenceCatalog.of(mac.id).sessions where old.call && old.id != id {
            do { try await mac.client.archive(old.id, true) } catch { callLog("the last call could not be archived: \(error)") }
        }
        return ConversationView.makeModel(key: SessionKey(host: mac.id, id: id))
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
    private func opening(_ reach: [MessageReference], before: SessionRecord? = nil) -> String {
        let sessions = reach.map { "- \"\($0.token.dropFirst())\" (id \($0.target))" }.joined(separator: "\n")
        return """
        (Carrier: a call starts. Speak \(Locale(identifier: "en_US").localizedString(forLanguageCode: language.rawValue)!). \(reach.isEmpty ? "There are no other sessions." : "Their sessions, the most recent first; session_list says how each one is:")
        \(sessions)\(before.map { "\nThe call before this one is the session with id \($0.id): read it only if they speak of something from it." } ?? ""))

        Greet me in one short sentence, without using tools.
        """
    }
}

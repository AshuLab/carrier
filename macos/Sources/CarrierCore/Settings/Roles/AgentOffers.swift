import Foundation

/// What a draft lists for each chat agent of each host (models, reasoning, access, the commands to invoke), kept so it shows at once and the host is asked in the background: in memory while the app runs and in a
/// file in the app's cache folder, so the next launch has them before anyone asks (docs/adr/server/0079).
/// An offer belongs to one host: it is kept by the host's id and the agent's name, since two hosts can both have an agent named `claude` that offers other models. What is kept for a host is dropped when that host's
/// revision of its offers changes (`told`), which the host's own connection tells when it connects and when the host says it changed: nothing here reads a file of this Mac. A host that says no revision (an older one) is kept
/// in memory for this run only and never written, so what the draft shows meanwhile is asked again when it opens, and nothing stale outlives the run.
@MainActor public final class AgentOfferStore {
    /// What is kept for one host: the revision it was kept under, the offer of each agent and the models of each harness no chat serves (Antigravity's, which the host lists by running its own CLI).
    private struct Kept: Codable {
        var rev: String?
        var offers: [String: AgentOffer] = [:]
        var harnessModels: [String: [ModelOption]] = [:]

        init(rev: String?) { self.rev = rev }

        // a file written before the models were kept has no `harnessModels`
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            rev = try container.decodeIfPresent(String.self, forKey: .rev)
            offers = try container.decode([String: AgentOffer].self, forKey: .offers)
            harnessModels = try container.decodeIfPresent([String: [ModelOption]].self, forKey: .harnessModels) ?? [:]
        }
    }

    private struct Saved: Codable {
        var hosts: [String: Kept]
    }

    /// The app's store: its file is in the cache folder, and none under `--fixture`, which must not touch what a real run kept.
    public static let shared = AgentOfferStore(file: CommandLine.arguments.contains("--fixture") ? nil : defaultFile)

    public static var defaultFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("dev.ashulab.carrier", isDirectory: true).appendingPathComponent("agent-offers.json")
    }

    private let file: URL?
    private var kept: [String: Kept]
    private var asking: [String: Task<AgentOffer, Error>] = [:]
    private var askingModels: [String: Task<[ModelOption], Error>] = [:]
    /// The revision under which the background ask of a host's models failed, so it is not repeated while that revision holds.
    private var modelsFailed: [String: String] = [:]

    /// A store with no file keeps its offers in memory only. A file in another shape (the one before offers were kept by host) reads as nothing kept.
    public init(file: URL? = nil) {
        self.file = file
        kept = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }?.hosts ?? [:]
    }

    /// What was kept for the agent of the host, nil when nothing was or the host's revision changed since.
    public func offer(_ agent: String, host: String) -> AgentOffer? { kept[host]?.offers[agent] }

    /// What was kept of the models the host listed for a harness no chat serves, nil when nothing was or the host's revision changed since.
    public func harnessModels(_ harness: String, host: String) -> [ModelOption]? { kept[host]?.harnessModels[harness] }

    /// The revision of the host's offers as the host says it now (nil: it says none). Another one than what was kept drops everything kept for that host, and only that host.
    public func told(host: String, rev: String?) {
        guard kept[host]?.rev != rev || kept[host] == nil else { return }
        modelsFailed[host] = nil
        kept[host] = Kept(rev: rev)
        save()
    }

    /// Asks the host and keeps the answer, on disk too when the host has a revision; one that fails leaves what was kept. Asking again while an answer is awaited shares it. An answer that arrives after the host's
    /// revision changed is given to the caller and not kept: it may describe the offers as they were.
    @discardableResult public func refresh(_ agent: String, host id: String, client: SessionsHost) async throws -> AgentOffer {
        let slot = id + "/" + agent
        if let running = asking[slot] { return try await running.value }
        let revision = kept[id]?.rev
        let task = Task { try await client.agentOptions(agent) }
        asking[slot] = task
        defer { asking[slot] = nil }
        let offer = try await task.value
        guard kept[id]?.rev == revision else { return offer }
        guard kept[id]?.offers[agent] != offer else { return offer }
        kept[id, default: Kept(rev: revision)].offers[agent] = offer
        save()
        return offer
    }

    /// Asks the host for the models of a harness no chat serves and keeps the answer by host and harness, on disk too when the host has a revision. The host runs its own CLI to know, so the app runs nothing; asking while an answer is awaited
    /// shares it, a failure (a host that cannot, or refuses) leaves what was kept, and an answer that arrives after the host's revision changed is given and not kept.
    @discardableResult public func refreshHarnessModels(_ harness: String, host id: String, client: SessionsHost) async throws -> [ModelOption] {
        let slot = id + "/models/" + harness
        if let running = askingModels[slot] { return try await running.value }
        let revision = kept[id]?.rev
        let task = Task { try await client.harnessModels(harness) }
        askingModels[slot] = task
        defer { askingModels[slot] = nil }
        let models = try await task.value
        guard kept[id]?.rev == revision else { return models }
        guard kept[id]?.harnessModels[harness] != models else { return models }
        kept[id, default: Kept(rev: revision)].harnessModels[harness] = models
        save()
        return models
    }

    /// Asks, one at a time, for the agents the host has a binary for and the store has nothing kept for, then once for the models of Antigravity: what a host's connection does once the host says its offers. Asking launches a real agent with the person's MCP servers, so a
    /// kept offer is not asked again here (a draft or the model picker, which show the kept one meanwhile, ask again when they open), and only a host that says a revision is warmed: the revision is what makes the answers
    /// last, and a host without one would be asked again at every launch.
    public func warm(host id: String, client: SessionsHost, offers: HostOffers) async {
        guard offers.rev != nil else { return }
        for agent in offers.agents where agent.found && offer(agent.name, host: id) == nil {
            if Task.isCancelled { return }
            _ = try? await refresh(agent.name, host: id, client: client)
        }
        // an Antigravity account whose program the host found: its CLI is run once on the host for the models, never again while they are kept
        // (one that failed is not asked again in the background under the same revision: a person who opens the picker asks it again)
        if offers.hasFoundAccount(ofHarness: "agy"), harnessModels("agy", host: id) == nil, modelsFailed[id] != offers.rev, Task.isCancelled == false {
            do { _ = try await refreshHarnessModels("agy", host: id, client: client) } catch { modelsFailed[id] = offers.rev }
        }
    }

    /// Drops what belongs to a host that is not in `hosts` any more.
    public func keep(hosts: Set<String>) {
        guard kept.keys.contains(where: { hosts.contains($0) == false }) else { return }
        kept = kept.filter { hosts.contains($0.key) }
        modelsFailed = modelsFailed.filter { hosts.contains($0.key) }
        save()
    }

    private func save() {
        guard let file else { return }
        // a host that says no revision is not written: what it offered is asked again at the next launch
        let saved = Saved(hosts: kept.filter { $0.value.rev != nil })
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

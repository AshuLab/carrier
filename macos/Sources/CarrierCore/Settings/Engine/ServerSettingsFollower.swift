import Foundation

// Keeps what the Settings pages read of This Mac's server up to date without the pages asking (ADR 0097): everything is read when the app opens, and after that the host says when `engine.json` or its accounts change and the stores
// read again. A notice carries no data, only the revision, so a read happens only when it is not the one the store holds. Nothing the host cannot say is left to a page opening: the registry of Agent Forge is written by its own CLI,
// so it is read on the slow safety read and when the app comes forward (`readAll`), which also covers a hand edit of `engine.json`, as it does for the projects (ADR 0081).

/// Reads the stores of the Settings pages when the app opens, on the host's notices and on a slow safety read, for the life of the app.
@MainActor public final class ServerSettingsFollower {
    /// The wait between two safety reads: a notice is at most once and may be lost, and a file edited by hand or by another tool says nothing.
    public nonisolated static let safetyWait: Duration = .seconds(60)
    /// The wait before asking again while the host does not push (it did not answer, or the connection dropped): how the follower finds the host again.
    public nonisolated static let retryWait: Duration = .seconds(3)

    private let hostID: String
    private let host: SessionsHost
    private let config: EngineConfigStore
    private let forge: ForgeAgentsStore
    private let providers: ProvidersStore
    private var following: Task<Void, Never>?

    public init(hostID: String, host: SessionsHost, config: EngineConfigStore, forge: ForgeAgentsStore, providers: ProvidersStore) {
        self.hostID = hostID
        self.host = host
        self.config = config
        self.forge = forge
        self.providers = providers
    }

    /// Reads `engine.json`, the accounts and the registry of Agent Forge, together: when the app opens, when it comes forward and on the safety read.
    public func readAll() async {
        // unstructured: a follower cut short (its stream ended, or it was stopped) must not have the cancellation of a request stored in a store as the host's failure
        await Task { @MainActor [self] in
            async let file = config.refresh(host: hostID, client: host)
            async let bots = forge.refresh(host: hostID, client: host)
            async let accounts: Void = providers.load()
            _ = await (file, bots, accounts)
        }.value
    }

    /// Whether `start` was called and `stop` was not: before it the host may not be up yet, so a page or the app coming forward does not read for it.
    public var isFollowing: Bool { following != nil }

    /// Reads now and then follows the host until `stop`: starting twice follows once.
    public func start(safety: Duration = ServerSettingsFollower.safetyWait, retry: Duration = ServerSettingsFollower.retryWait) {
        guard following == nil else { return }
        following = Task { @MainActor [weak self] in await self?.follow(safety: safety, retry: retry) }
    }

    public func stop() {
        following?.cancel()
        following = nil
    }

    /// Reads, then listens: `engine.json`'s notices read it again when the revision is not the held one, the offers' notices read the accounts, and the safety read reads everything. When the host stops pushing the loop asks again at
    /// `retry`, which reads as it goes, so a host that comes back is found and what it holds is shown.
    func follow(safety: Duration, retry: Duration) async {
        await readAll()
        while Task.isCancelled == false {
            let files = await host.engineConfigNotices()
            let offers = await host.offerNotices()
            guard let files else {
                try? await Task.sleep(for: retry)
                if Task.isCancelled { return }
                await readAll()
                continue
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor [weak self] in
                    for await rev in files { await self?.read(rev: rev) }
                }
                if let offers {
                    group.addTask { @MainActor [weak self] in
                        for await _ in offers { await self?.providers.load() }
                    }
                }
                group.addTask { @MainActor [weak self] in
                    while Task.isCancelled == false {
                        try? await Task.sleep(for: safety)
                        if Task.isCancelled { return }
                        await self?.readAll()
                    }
                }
                await group.next()
                group.cancelAll()
            }
            // the host stopped pushing: ask again at a pace
            try? await Task.sleep(for: retry)
            if Task.isCancelled { return }
            await readAll()
        }
    }

    /// The host said the file has the revision `rev`: it is read when the store does not hold that one. A read that was already under way (the store shares it) may have started before the write the notice is about,
    /// so when the answer is not that revision it is read once more.
    func read(rev: String) async {
        guard config.rev(host: hostID) != rev else { return }
        await config.refresh(host: hostID, client: host)
        if config.rev(host: hostID) != rev { await config.refresh(host: hostID, client: host) }
    }
}

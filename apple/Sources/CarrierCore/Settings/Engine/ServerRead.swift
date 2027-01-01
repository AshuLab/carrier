import Foundation
import Observation

// What the Settings pages of This Mac's server read from it (ADR 0080): `getEngineConfig` and `listForgeAgents`, each kept per host by a store the pages draw from. Nothing here reads a file: a host that does not answer, or a file the engine would not load
// (`config.problem`), is a state in words, never the values of an earlier read. `ServerSettingsFollower` keeps them up to date (ADR 0097): everything is read when the app opens, then when the host says it changed, when the app comes forward and on a slow safety read, and after each save the app sends.

/// What a read of a host's answer came to.
public enum ServerRead<Value: Equatable & Sendable>: Equatable, Sendable {
    /// not asked yet
    case unasked
    /// asked and refused or not answered, in words: the sessions service is not answering, the file has a problem (`config.problem`)
    case failed(Refusal)
    case value(Value)

    public var value: Value? { if case .value(let value) = self { value } else { nil } }

    /// The words of a failure; nil while there is a value or nothing was asked.
    public func note(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if case .failed(let refusal) = self { refusal.shown(bundle: bundle, locale: locale) } else { nil }
    }

    /// The host did not answer (as against answering with a refusal): the pages offer to start This Mac's sessions service.
    public var hostIsDown: Bool {
        if case .failed(let refusal) = self { refusal.has("app.sessionsService.notAnswering") || refusal.has("app.sessionsService.tookTooLong") } else { false }
    }

    static func failure(_ error: Error) -> ServerRead {
        if case ControlError.remote = error {} else if (error as? ControlError)?.isNoAnswer != true {
            FileHandle.standardError.write(Data("carrier: reading the server's settings: \(error)\n".utf8))
        }
        return .failed(ConversationModel.refusal(error))
    }
}

/// The reply of `listForgeAgents`: the bots of the host's Agent Forge registry, by name, never a key.
public struct ForgeAgentsRead: Decodable, Equatable, Sendable {
    public struct Agent: Decodable, Equatable, Sendable {
        public let name: String
        public let label: String?
        public let appId: String?

        public init(name: String, label: String? = nil, appId: String? = nil) { (self.name, self.label, self.appId) = (name, label, appId) }
    }

    public let agents: [Agent]
    /// `found`, `none` (no registry on the host) or `unreadable`
    public let registry: String
}

extension ForgeBots {
    /// The bots a host's registry has. A host that did not answer has none, and says the registry could not be read.
    public init(read: ForgeAgentsRead?, bundle: Bundle? = nil, locale: Locale = .current) {
        guard let read else {
            self.init(names: [], note: Copy.rolesRegistryUnreadable(bundle: bundle, locale: locale))
            return
        }
        switch read.registry {
        case "none": self.init(names: [], note: Copy.rolesNoRegistry(bundle: bundle, locale: locale))
        case "found": self.init(names: read.agents.map(\.name), appIds: read.agents.reduce(into: [:]) { ids, agent in if let id = agent.appId, isGitHubAppId(id) { ids[agent.name] = id } }, note: nil)
        default: self.init(names: [], note: Copy.rolesRegistryUnreadable(bundle: bundle, locale: locale))
        }
    }
}

/// `engine.json` of each host, as the host's engine loads it, by host id (`ServerChoice.id`). The Settings pages are This Mac's server's and draw from its entry.
@MainActor @Observable public final class EngineConfigStore {
    public static let shared = EngineConfigStore()

    public private(set) var byHost: [String: ServerRead<EngineConfigRead>] = [:]
    /// Whether the host had an `engine.json` the last time it answered (a file with a problem is there): what Start Carrier needs, kept while the host does not answer.
    private var existed: [String: Bool] = [:]
    @ObservationIgnored private var asking: [String: Task<ServerRead<EngineConfigRead>, Never>] = [:]

    public init() {}

    public func read(host: String) -> ServerRead<EngineConfigRead> { byHost[host] ?? .unasked }

    /// What the host runs on, when it answered with a file; nil with no `engine.json` there, or no answer.
    public func file(host: String) -> EngineSettings? {
        if case .value(let read) = read(host: host), read.exists { read.config } else { nil }
    }

    /// The same, and nil while the host did not say.
    func configKnown(host: String) -> Bool? {
        if let existed = existed[host] { return existed }
        return byHost[host].flatMap { $0.hostIsDown ? nil : false }
    }

    public func configExists(host: String) -> Bool { existed[host] ?? false }

    /// The revision of the file the host last answered with; nil while it holds no answer (not asked, a failure), so a notice for any revision is read.
    public func rev(host: String) -> String? { read(host: host).value?.rev }

    /// Asks the host and keeps its answer, which stands in place of the last one even when it is a failure. Asks while one is under way share it.
    /// The answer is kept, and the ask forgotten, by the task itself before anyone that waits for it goes on, so a caller that asks again once it has its answer starts a new read and never joins the one that ended.
    @discardableResult public func refresh(host: String, client: SessionsHost) async -> ServerRead<EngineConfigRead> {
        if let running = asking[host] { return await running.value }
        let task = Task { () -> ServerRead<EngineConfigRead> in
            let answer: ServerRead<EngineConfigRead>
            do { answer = .value(try await client.engineConfig()) } catch {
                if case ControlError.remote(let refusal) = error, refusal.has("config.problem") { answer = .failed(refusal) } else { answer = ServerRead.failure(error) }
            }
            keep(answer, host: host)
            return answer
        }
        asking[host] = task
        return await task.value
    }

    private func keep(_ answer: ServerRead<EngineConfigRead>, host: String) {
        asking[host] = nil
        if byHost[host] != answer { byHost[host] = answer }
        switch answer {
        case .value(let read): existed[host] = read.exists
        case .failed(let refusal): if refusal.has("config.problem") { existed[host] = true }
        case .unasked: break
        }
    }
}

/// The bots of each host's Agent Forge registry, by host id.
@MainActor @Observable public final class ForgeAgentsStore {
    public static let shared = ForgeAgentsStore()

    public private(set) var byHost: [String: ServerRead<ForgeAgentsRead>] = [:]

    public init() {}

    public func read(host: String) -> ServerRead<ForgeAgentsRead> { byHost[host] ?? .unasked }

    /// The bots as the pages draw them: what the host said, or that its registry could not be read.
    public func bots(host: String, bundle: Bundle? = nil, locale: Locale = .current) -> ForgeBots {
        ForgeBots(read: read(host: host).value, bundle: bundle, locale: locale)
    }

    @discardableResult public func refresh(host: String, client: SessionsHost) async -> ServerRead<ForgeAgentsRead> {
        let answer: ServerRead<ForgeAgentsRead>
        do { answer = .value(try await client.forgeAgents()) } catch { answer = .failure(error) }
        if byHost[host] != answer { byHost[host] = answer }
        return answer
    }
}

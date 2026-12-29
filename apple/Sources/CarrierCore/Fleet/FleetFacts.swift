import Foundation

// What Fleet's setup knows of This Mac's server (docs/adr/0088): the facts the wizard's choices and defaults are made from.
// Each fact is read from a request the app already makes (`getEngineSetup`, `providers`, `listProjects`, `getEngineConfig`); nothing here reads a file or asks the host.

/// An AI account of `providers.json` that can run a role now.
public struct FleetAccount: Equatable, Identifiable, Sendable {
    /// The account's name in `providers.json`, which the request names it by.
    public let name: String
    /// The name the person gave it, else its name.
    public let title: String
    /// The tool it runs: `claude`, `codex`, `agy`.
    public let harness: String

    public var id: String { name }

    public init(name: String, title: String, harness: String) { (self.name, self.title, self.harness) = (name, title, harness) }
}

/// What the host says of `engine.json`, as Fleet needs it.
public enum FleetConfig: Equatable, Sendable {
    /// Not asked, or the host did not answer: nothing is known.
    case unknown
    /// The host answered that there is no file.
    case notSet
    /// There is a file the engine would not load (`config.problem`).
    case invalid
    case set(EngineSettings)

    public init(read: ServerRead<EngineConfigRead>) {
        switch read {
        case .value(let value): self = value.exists ? .set(value.config) : .notSet
        case .failed(let refusal): self = refusal.has("config.problem") ? .invalid : .unknown
        case .unasked: self = .unknown
        }
    }
}

public struct FleetFacts: Equatable, Sendable {
    /// The host's `gh` login; nil when `gh` is missing or signed out.
    public var login: String?
    public var forge: EngineSetupRead.Forge
    /// The accounts that are ready, in the order of `providers.json`.
    public var accounts: [FleetAccount]
    /// The `owner/name` of each project the host has with a GitHub origin, by name: where Fleet can work, since the engine refuses a repository that is not a project.
    public var repos: [String]
    public var config: FleetConfig
    /// `getEngineSetup` answered: with no answer, a missing login or bot says nothing about the host.
    public var setupRead: Bool

    public init(
        login: String? = nil, forge: EngineSetupRead.Forge = EngineSetupRead.Forge(installed: false, registry: .none, agents: []), accounts: [FleetAccount] = [], repos: [String] = [],
        config: FleetConfig = .unknown, setupRead: Bool = true
    ) {
        (self.login, self.forge, self.accounts, self.repos, self.config, self.setupRead) = (login, forge, accounts, repos, config, setupRead)
    }

    /// The facts from the replies the app holds: a read that is missing (the host did not answer) leaves its fact empty, which the wizard says in words.
    public init(setup: EngineSetupRead?, providers: HostProviders?, projects: [ProjectRow], config: ServerRead<EngineConfigRead>) {
        let ready = providers?.accounts.filter { $0.found && fleetRuns($0.harness) && ($0.state == .ready || $0.state == .unknown) } ?? []
        let repos = Set(projects.compactMap { $0.clone == nil ? $0.repo : nil })
        self.init(
            login: setup?.login, forge: setup?.forge ?? EngineSetupRead.Forge(installed: false, registry: .unreadable, agents: []),
            accounts: ready.map { FleetAccount(name: $0.name, title: $0.displayName ?? $0.name, harness: $0.harness) },
            repos: repos.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }, config: FleetConfig(read: config), setupRead: setup != nil
        )
    }

    /// The bots of the registry, by name.
    public var bots: [String] { forge.agents.map(\.name) }

    /// Whether `identity` can sign for a role: the `gh` login needs one, a bot has to be in the registry.
    public func offers(_ identity: FleetIdentity) -> Bool {
        switch identity {
        case .gh: login != nil
        case .bot(let name): bots.contains(name)
        }
    }

    /// The identities to choose from: the bots first, then the person's own login.
    public var identities: [FleetIdentity] { bots.map(FleetIdentity.bot) + [.gh] }
}

extension FleetFacts {
    /// The file's roles sign as an identity the host cannot give: the `gh` login of a role is missing, or the bot of a role is not in the registry. False while the host's setup was not read.
    public var identityMissing: Bool {
        guard setupRead, case .set(let file) = config else { return false }
        let roles = [file.agents.author, file.agents.reviewer, file.agents.leadReviewer].compactMap { $0?.profile.flatMap { file.profiles[$0] } }
        return roles.contains { profile in
            switch profile.kind {
            case "gh": login == nil
            case "forge": profile.agent.map { bots.contains($0) == false } ?? true
            default: false
            }
        }
    }
}

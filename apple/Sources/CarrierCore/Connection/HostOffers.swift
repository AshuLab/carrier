import Foundation

/// What one host says it offers: its chat agents and its accounts, as of one answer (docs/adr/server/0079). The app keeps one for each host and looks an
/// agent's account, tool, look and short name up in the offers of the host that owns the session it draws, so a session of another host has the identity its own host gave it.
public struct HostOffers: Equatable {
    /// The revision the host gave this answer (`offers`).
    public var rev: String
    /// Whether the host has scratch sessions (docs/adr/sessions/0105): a client shows the ways in, and sends a plan of the `scratch` kind, only for a host that says so. A host before them says nothing, which is none.
    public var scratch: Bool
    public var keepsBackground: Bool
    /// Whether the host's `send` accepts `steer: true` to steer an active turn; an older host leaves it out, which reads as false.
    public var steers: Bool
    /// Whether the host takes `allowedHosts`, `allowHost` and `removeAllowedHost`; an older host leaves it out and is asked none of them.
    public var allowsHosts: Bool
    public var agents: [ChatAgent]
    /// The accounts of the host's `providers.json`, by account name.
    public var accounts: [String: HostAccount]

    public init(rev: String, scratch: Bool = false, keepsBackground: Bool = false, steers: Bool = false, allowsHosts: Bool = false, agents: [ChatAgent] = [], accounts: [String: HostAccount] = [:]) {
        self.rev = rev
        self.scratch = scratch
        self.keepsBackground = keepsBackground
        self.steers = steers
        self.allowsHosts = allowsHosts
        self.agents = agents
        self.accounts = accounts
    }

    /// The account behind a chat agent, as the host said it. An agent not here is named as its account, as the host names them when `sessions.json` lists no agents.
    public func account(of agent: String) -> String {
        agents.first { $0.name == agent }?.account ?? agent
    }

    /// The harness an agent runs on (`claude`, `codex`...), which its tool's mark is looked up by: an account named by the person has the name they gave, not the tool's. An agent not here is its own name.
    public func harness(of agent: String) -> String {
        agents.first { $0.name == agent }?.harness ?? accounts[agent]?.harness ?? agent
    }

    /// The icon, color and label of the account an agent (or an account) runs on; none when the host does not say.
    public func identity(of agent: String) -> ProviderIdentity { accounts[account(of: agent)]?.identity ?? .none }

    /// The short name of an account where there is little room: its label, else its display name, else the name it has always had.
    public func shortName(of agent: String) -> String {
        let account = accounts[account(of: agent)]
        return account?.identity.label ?? account?.displayName ?? agent
    }
}

/// An account of a host as the app draws and names it.
public struct HostAccount: Equatable {
    public var harness: String
    public var displayName: String?
    public var identity: ProviderIdentity
    /// Whether the host found the account's program: what tells the app to ask for the models of an account as a role names them (`harnessModels`).
    public var found: Bool

    public init(harness: String, displayName: String? = nil, identity: ProviderIdentity = .none, found: Bool = false) {
        self.harness = harness
        self.displayName = displayName
        self.identity = identity
        self.found = found
    }
}

/// The reply of `offers`: the host's agents, its accounts, whether it has scratch sessions and the revision of all of it.
struct OffersReply: Decodable {
    struct Account: Decodable {
        let name: String
        let harness: String
        let displayName: String?
        let found: Bool?
        let label: String?
        let icon: String?
        let color: String?
    }

    let rev: String
    /// Left out by a host before scratch sessions.
    let scratch: Bool?
    let keepBackground: Bool?
    /// Left out by a host before mid-turn steering.
    let steer: Bool?
    /// Left out by a host before allowed hosts.
    let allowedHosts: Bool?
    let agents: [ChatAgent]
    let accounts: [Account]

    var offers: HostOffers {
        var found: [String: HostAccount] = [:]
        for account in accounts {
            let name = account.displayName?.trimmingCharacters(in: .whitespaces)
            found[account.name] = HostAccount(
                harness: account.harness, displayName: name?.isEmpty == false ? name : nil,
                identity: ProviderIdentity(icon: account.icon, color: account.color, label: account.label), found: account.found ?? false)
        }
        return HostOffers(rev: rev, scratch: scratch ?? false, keepsBackground: keepBackground ?? false, steers: steer ?? false, allowsHosts: allowedHosts ?? false, agents: agents, accounts: found)
    }
}

extension HostOffers {
    /// Whether the host says it has an account of this harness whose program it found: the models of Antigravity are asked for when it does (`harnessModels`).
    public func hasFoundAccount(ofHarness harness: String) -> Bool { accounts.values.contains { $0.harness == harness && $0.found } }
}

/// The reply of `harnessModels`: the models the host's own CLI lists for a harness as a role names them, as the host parsed them.
struct HarnessModelsReply: Decodable {
    struct Model: Decodable {
        let id: String
        let label: String
    }

    let harness: String
    let models: [Model]

    var options: [ModelOption] { models.map { ModelOption(id: $0.id, label: $0.label) } }
}

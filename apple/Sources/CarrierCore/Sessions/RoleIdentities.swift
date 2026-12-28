import Foundation

// MARK: who a session acted as

/// What `engine.json` says of its profiles and of the two roles a session runs as. The engine sends the key of `profiles` a session acted
/// as, a name the person chose; this says whose GitHub account it is, and names who a session acted as when the engine sends no key.
/// ponytail: the global roles only; a repo's own `agents` override is not read.
public struct RoleIdentities: Equatable {
    private struct Role: Equatable {
        var profile: String?
        var model: String?
        var effort: String?
    }

    private var roles: [String: Role] = [:]
    /// The Agent Forge bot of each `forge` profile, by the profile's key.
    private var bots: [String: String] = [:]
    /// The keys of the `gh` profiles.
    private var logins: Set<String> = []

    public static let none = RoleIdentities()

    private init() {}

    /// Only a bot of Agent Forge is a name: a `gh` profile is the person's login, which the config does not hold. No file names nobody.
    public init(config: EngineSettings?) {
        guard let config else { return }
        for (key, profile) in config.profiles {
            if profile.kind == "forge", let bot = profile.agent { bots[key] = bot }
            if profile.kind == "gh" { logins.insert(key) }
        }
        for (name, role) in [("author", config.agents.author), ("reviewer", config.agents.reviewer)] {
            guard let role else { continue }
            let profile = role.profile.flatMap { config.profiles[$0] }
            roles[name] = Role(profile: profile?.kind == "forge" ? profile?.agent : nil, model: role.model, effort: role.effort)
        }
    }

    /// The bot a session's profile key stands for (a `gh` profile is the person's login, which the config does not hold, so it names no one;
    /// a key the config does not know stays as the engine sent it), or, when the engine sent no key, the bot of its role; and the role's
    /// effort when it ran on the role's model (a failover to another model did not run with that effort).
    public func identity(profile key: String?, role name: String, model: String?) -> (profile: String?, effort: String?) {
        let role = roles[name]
        var profile = key.flatMap { $0.isEmpty ? nil : $0 }
        if let key = profile {
            if let bot = bots[key] { profile = bot } else if logins.contains(key) { profile = nil }
        }
        if key == nil { profile = role?.profile }
        return (profile, model != nil && model == role?.model ? role?.effort : nil)
    }
}

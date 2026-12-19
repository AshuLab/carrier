import Foundation

// The Identities page of Settings (docs/macos/settings-carrier.md#identities): every GitHub profile a role can sign as (the bots of the Agent Forge
// registry and the person's own gh login) and the roles that sign as each one (the extra reviewers too), globally and as a repo's own role.
// A role picks its identity on its own screen; the one thing the page writes is the identity Fleet reads GitHub as (`orchestratorProfile`).

extension RoleIdentity {
    /// What the window's history knows the identity by (the path of its screen): `bot:<name>` for a bot of the registry, `gh` for the person's own login.
    public var key: String? {
        switch self {
        case .forge(let bot): "bot:" + bot
        case .gh: "gh"
        case .missing, .unset: nil
        }
    }
}

/// A role that signs as an identity: the global role (`repo` is nil) or the role a repo has of its own. An extra reviewer is a role too, by its key, in the global map or in a repo's own.
public struct IdentityRoleLink: Equatable, Identifiable, Sendable {
    public var slot: RoleSlot
    /// what an extra reviewer is called; nil for the fixed roles
    public var name: String?
    public var repo: String?
    public var id: String { repo.map { "\($0)/\(slot.name)" } ?? slot.name }

    public init(slot: RoleSlot, name: String? = nil, repo: String? = nil) { (self.slot, self.name, self.repo) = (slot, name, repo) }

    /// `Reviewer`, or `Reviewer in acme/api` for a repo's own; an extra reviewer by its name (its key while the entry has none).
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let name = slot.agentRole?.title(bundle: bundle, locale: locale) ?? (self.name.flatMap { $0.isEmpty ? nil : $0 } ?? slot.name)
        return repo.map { Copy.identitiesRoleIn(role: name, repo: $0, bundle: bundle, locale: locale) } ?? name
    }

    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        repo == nil ? Copy.identitiesGlobalSetting(bundle: bundle, locale: locale) : Copy.identitiesRepoSetting(bundle: bundle, locale: locale)
    }

    /// Where the link opens: Roles' screen of the role, the repo's screen of a fixed role the repo has of its own, or the repo's screen for an entry of its own list of extra reviewers.
    public var place: SettingsPlace {
        switch (repo, slot.agentRole) {
        case (nil, _): SettingsPlace(.roles, path: [slot.name])
        case (let repo?, let role?): SettingsPlace(.watching, path: [repo, role.rawValue])
        case (let repo?, nil): SettingsPlace(.watching, path: [repo])
        }
    }
}

public struct IdentityRow: Equatable, Identifiable {
    public var identity: RoleIdentity
    /// the bot's name; the person's own login has none the app knows
    public var bot: String?
    /// the bot's GitHub App id, when the registry has a valid one
    public var appId: String?
    public var signsAs: [IdentityRoleLink]
    public var id: String { identity.key ?? "" }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String { bot ?? Copy.rolesIdentityGh(bundle: bundle, locale: locale) }

    /// What the identity is: a bot of Agent Forge or the person's own account.
    public func kind(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        bot == nil ? Copy.rolesOwnAccount(bundle: bundle, locale: locale) : Copy.rolesIdentityForge(bundle: bundle, locale: locale)
    }

    /// `GitHub App 1000001` for a bot that has an id.
    public func appLine(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        appId.map { Copy.identitiesAppId(id: $0, bundle: bundle, locale: locale) }
    }

    /// The bot's page on GitHub; nil for the person's own login and for a name that is not one GitHub accepts.
    public var gitHubURL: URL? {
        guard let bot, isGithubLogin(bot) else { return nil }
        return URL(string: "https://github.com/apps/\(bot.lowercased())")
    }
}

public struct IdentitiesPage: Equatable {
    public var rows: [IdentityRow]
    /// said when the list of bots is empty because the registry is not there or does not read
    public var registryNote: String?
    /// The group "Fleet reads GitHub as" and its one row, `orchestratorProfile`: a choice among the file's profiles, written to `engine.json`.
    public var readsAs: EngineGroup
}

/// What the row says: the default or a profile the file names without declaring it is kept (`EngineIdentity.undeclared`); `failure` is why the last choice was not saved.
private func readsAsGroup(_ file: EngineSettings, failure: String?, bundle: Bundle?, locale: Locale) -> EngineGroup {
    EngineGroup(id: "github-identity", title: Copy.identitiesReadsAsGroup(bundle: bundle, locale: locale), rows: [
        EngineRow(
            id: .orchestratorProfile, title: Copy.identitiesReadsAsTitle(bundle: bundle, locale: locale), detail: Copy.identitiesReadsAsDetail(bundle: bundle, locale: locale),
            problem: failure ?? EngineIdentity(config: file).undeclared.map { Copy.engineIdentityUndeclared(name: $0, bundle: bundle, locale: locale) }
        ),
    ])
}

/// The page for `config`, what the server runs on. Each role is looked up in the global `agents` and in the
/// `agents` of every watched repo; a profile that is not in the registry belongs to no identity (its role says so on its own screen).
public func identitiesPage(config file: EngineSettings, bots: ForgeBots, identityFailure: String? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> IdentitiesPage {
    let profiles = file.profiles
    let global = file.agents
    let repos = file.repos
    // the roles the engine runs: the Lead reviewer only while the global config has one, as a repo's roles are
    let roles = AgentRole.allCases.filter { $0 != .leadReviewer || global.leadReviewer != nil }

    func key(of profile: String?) -> String? {
        guard let profile, let found = profiles[profile] else { return nil }
        switch found.kind {
        case "gh": return "gh"
        case "forge": return found.agent.flatMap { bots.names.contains($0) ? "bot:" + $0 : nil }
        default: return nil
        }
    }

    /// The entries of a map of extra reviewers in the order of the file.
    func extras(_ map: OrderedMap<EngineSettings.Agent>) -> [(key: String, name: String, profile: String?)] {
        map.entries.map { ($0.key, $0.value.name ?? "", $0.value.profile) }
    }
    let globalExtras = global.extraReviewers.map(extras) ?? []

    let identities: [(identity: RoleIdentity, bot: String?)] = bots.names.map { (.forge($0), $0) } + [(.gh, nil)]
    let rows = identities.map { entry -> IdentityRow in
        let identityKey = entry.identity.key
        var links: [IdentityRoleLink] = []
        for role in roles where key(of: roleFields(global.role(role)).profile) == identityKey { links.append(IdentityRoleLink(slot: RoleSlot(role))) }
        for extra in globalExtras where key(of: extra.profile) == identityKey { links.append(IdentityRoleLink(slot: .extra(key: extra.key), name: extra.name)) }
        for repo in repos {
            let name = repo.name
            let own = repo.agents ?? EngineSettings.Agents()
            for role in roles {
                let profile = roleFields(own.role(role)).profile ?? roleFields(global.role(role)).profile
                guard key(of: profile) == identityKey else { continue }
                if roleFields(own.role(role)).profile != nil { links.append(IdentityRoleLink(slot: RoleSlot(role), repo: name)) }
            }
            // a repo's own map replaces the global one whole, an empty one included
            let ownMap = own.extraReviewers
            for extra in ownMap.map(extras) ?? globalExtras where key(of: extra.profile) == identityKey {
                if ownMap != nil { links.append(IdentityRoleLink(slot: .extra(key: extra.key), name: extra.name, repo: name)) }
            }
        }
        return IdentityRow(identity: entry.identity, bot: entry.bot, appId: entry.bot.flatMap { bots.appIds[$0] }, signsAs: links)
    }
    return IdentitiesPage(rows: rows, registryNote: bots.note, readsAs: readsAsGroup(file, failure: identityFailure, bundle: bundle, locale: locale))
}

import Foundation

// The Roles page of Settings (docs/specs/agents-in-settings.md): the roles of `engine.json` (the three fixed ones and the extra reviewers) with their identity, provider, model,
// effort, persona and failover steps, as plain values from what the server's engine runs on (`EngineSettings`). This only reads; the file is never written from here.

/// The bots of the host's Agent Forge registry (`listForgeAgents`): names only, never a key.
public struct ForgeBots: Equatable {
    public var names: [String]
    /// The GitHub App id of each bot that has a valid one (digits only), by the bot's name: where its picture is (`forgeAvatarURL`).
    public var appIds: [String: String] = [:]
    /// said on the page when the list is empty because the registry is not there or does not read
    public var note: String?
}

/// A GitHub App id as the registry stores it: digits only, since it goes into a URL.
func isGitHubAppId(_ id: String) -> Bool {
    // bytes and not characters: a digit with a combining mark is one character and must not pass
    (1...12).contains(id.utf8.count) && id.utf8.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
}

/// Where the picture of a bot is: Agent Forge's registry has no avatar of its own, but every bot is a GitHub App, whose logo is public at
/// `avatars.githubusercontent.com/in/<appId>`. nil for an id that is not digits. `pixels` is the side asked for.
public func forgeAvatarURL(appId: String, pixels: Int) -> URL? {
    guard isGitHubAppId(appId), (16...512).contains(pixels) else { return nil }
    return URL(string: "https://avatars.githubusercontent.com/in/\(appId)?s=\(pixels)")
}

/// A GitHub login: up to 39 letters, digits and hyphens, not starting with a hyphen. Nothing else goes into the address of a picture.
public func isGithubLogin(_ text: String) -> Bool {
    text.isEmpty == false && text.count <= 39 && text.first != "-" && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
}

/// What a role's profile is, by `profiles` and the registry.
public enum RoleIdentity: Equatable {
    /// a bot of Agent Forge that the registry has
    case forge(String)
    /// the person's own gh login
    case gh
    /// the role names a profile that is not in `profiles`, or a bot the registry does not have: it stays in the file
    case missing
    case unset
}

/// One step of a role's failover: a provider and, optionally, a model and how hard it thinks (left out, the effort the role was running with).
public struct FailoverStep: Equatable, Sendable, Decodable {
    public var provider: String
    public var model: String?
    public var effort: String?

    public init(provider: String, model: String? = nil, effort: String? = nil) {
        self.provider = provider
        self.model = model
        self.effort = effort
    }

    /// `codex · gpt-5 · low`, or `codex` when the step takes the account's model and the role's effort.
    public var text: String { [provider, model, effort].compactMap { $0 }.joined(separator: " · ") }
}

/// A role of an epic as the page names it: the engine's slot (ADR 0048). An extra reviewer is its key in `agents.extraReviewers` (ADR 0057), never
/// the word of another role.
public enum RoleSlot: Hashable, Sendable {
    case author, reviewer, lead
    case extra(key: String)

    public init(_ role: AgentRole) {
        switch role {
        case .author: self = .author
        case .reviewer: self = .reviewer
        case .leadReviewer: self = .lead
        }
    }

    /// The three fixed roles' own type, for what the engine edits by role; nil for an extra reviewer.
    public var agentRole: AgentRole? {
        switch self {
        case .author: .author
        case .reviewer: .reviewer
        case .lead: .leadReviewer
        case .extra: nil
        }
    }

    public var isExtra: Bool { if case .extra = self { true } else { false } }

    /// The last element of the role's settings place (`SettingsPlace(.roles, path: [name])`): the fixed roles keep the names they had, an extra reviewer is its key.
    public var name: String {
        if case .extra(let key) = self { return key }
        return agentRole?.rawValue ?? ""
    }

    /// A place's name is a slot when it is a fixed role's or looks like a key; whether the file has that key is for the page to say (`RolesPage.rows`).
    public init?(name: String) {
        if let role = AgentRole(rawValue: name) {
            self.init(role)
        } else if RoleSlot.isExtraKey(name) {
            self = .extra(key: name)
        } else {
            return nil
        }
    }

    /// The engine's rule for a key (`slugPattern` and `reservedKeys` of `src/config/extra-reviewer-key.ts`): 1 to 40 lowercase letters, digits and hyphens, starting with a letter, and not a role's word.
    static func isExtraKey(_ name: String) -> Bool {
        let letters = UInt8(ascii: "a")...UInt8(ascii: "z"), digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        let bytes = Array(name.utf8)
        return (1...40).contains(bytes.count) && letters.contains(bytes[0]) && bytes.allSatisfy { letters.contains($0) || digits.contains($0) || $0 == UInt8(ascii: "-") }
            && ["author", "reviewer", "lead", "lead-reviewer"].contains(name) == false
    }

    /// At most three extra reviewers.
    public static let maxExtra = 3
}

public struct RoleRow: Equatable, Identifiable {
    public var slot: RoleSlot
    /// what an extra reviewer is called and what it looks at (`name` and `type` of its entry); nil for the fixed roles
    public var name: String?
    public var type: String?
    /// the fixed role, nil for an extra reviewer
    public var role: AgentRole? { slot.agentRole }
    public var what: String
    /// profile, provider, model, effort and persona as the file has them
    public var fields: RoleFields
    public var identity: RoleIdentity
    /// the provider is not an account of `providers.json`
    public var providerMissing: Bool
    /// every step of the role's list, though the page offers two; an extra reviewer with none of its own shows the Reviewer's (`ownSteps` false)
    public var steps: [FailoverStep]
    /// false for an extra reviewer that declares no `failover`, and for the lead while `failover.roles.leadReviewer` is not there: the engine gives them the Reviewer's steps
    public var ownSteps = true
    /// the Lead reviewer while the file has no `agents.leadReviewer`: its page is shown dimmed and not usable
    public var off: Bool
    /// The page shows this row with what the person is choosing for a Lead reviewer they are turning on (`LeadReviewerDraft.shown`): `off` stays, since
    /// the switch still has to say the file has no role, but it is drawn and worded as a role that is on. Also the reviewer being added (`NewExtraReviewer.row`): not saved yet.
    public var drafting = false
    /// the skill each stage of the role runs, from the file, in the order of `slot.stages()`; empty for a row that did not read it (`resolvedStages`)
    public var skills: [StageSkill] = []
    public var id: String { slot.name }
    /// The role's name, or the name the person gave an extra reviewer (its key while the entry has none, "New parallel reviewer" for the one being added).
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        name ?? slot.agentRole?.title(bundle: bundle, locale: locale) ?? (slot == .draft ? Copy.rolesNewParallelReviewer(bundle: bundle, locale: locale) : slot.name)
    }
    /// the Lead reviewer has the switch row on top
    public var hasSwitch: Bool { slot == .lead }

    /// The line under the role in the list.
    public func summary(bundle: Bundle? = nil, locale: Locale = .current) -> String { off ? Copy.rolesOff(bundle: bundle, locale: locale) : fields.text(bundle: bundle, locale: locale) }

    /// What the toolbar says under the role's name on its screen: the model, how hard it thinks and who it works as.
    public func headline(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if off, drafting == false { return Copy.rolesOff(bundle: bundle, locale: locale) }
        let parts = [fields.model, fields.effort, fields.profile].compactMap { $0 }.filter { $0.isEmpty == false }
        return parts.isEmpty ? Copy.rolesNotSet(bundle: bundle, locale: locale) : parts.joined(separator: " · ")
    }

    public func identityDetail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch identity {
        case .forge: Copy.rolesIdentityForge(bundle: bundle, locale: locale)
        case .gh: Copy.rolesIdentityGh(bundle: bundle, locale: locale)
        case .missing: fields.profile.map { Copy.rolesIdentityMissing(profile: $0, bundle: bundle, locale: locale) } ?? ""
        case .unset: Copy.rolesNotSet(bundle: bundle, locale: locale)
        }
    }
}

public struct RolesPage: Equatable {
    /// Author, Reviewer, the extra reviewers in the order of the map `agents.extraReviewers`, then the Lead reviewer
    public var rows: [RoleRow]
    /// the bots of the registry, then the person's own login is offered next to them
    public var bots: ForgeBots
    /// the accounts the Provider field lists
    public var accounts: [String]
    /// said when Author and Reviewer resolve to one account
    public var sharedNote: String?
    /// `limits.maxLeadRounds`: how many rounds the lead has with the author (3 when the file has none)
    public var leadRounds = 3
}

/// The page for `config`, what the server runs on. `accounts` are the host's accounts of `providers.json` (`declaredAccounts`).
public func rolesPage(config file: EngineSettings, accounts: [String], bots: ForgeBots, bundle: Bundle? = nil, locale: Locale = .current) -> RolesPage {
    let roles = file.agents
    let lists = file.failover.roles
    func profile(_ name: String?) -> EngineSettings.Profile? { name.flatMap { file.profiles[$0] } }

    func identity(_ fields: RoleFields) -> RoleIdentity {
        guard let name = fields.profile else { return .unset }
        switch (profile(name)?.kind, profile(name)?.agent) {
        case ("gh", _): return .gh
        case ("forge", let agent?) where bots.names.contains(agent): return .forge(agent)
        default: return .missing
        }
    }
    func row(_ slot: RoleSlot, entry: EngineSettings.Agent?, steps: [FailoverStep], ownSteps: Bool = true, off: Bool = false) -> RoleRow {
        let fields = roleFields(entry)
        return RoleRow(
            slot: slot, name: slot.isExtra ? entry?.name : nil, type: slot.isExtra ? entry?.type : nil, what: slot.purpose(bundle: bundle, locale: locale), fields: fields, identity: identity(fields),
            providerMissing: fields.provider.map { accounts.contains($0) == false } ?? false, steps: steps, ownSteps: ownSteps, off: off,
            skills: roleSkills(file: file, slot: slot, entry: entry)
        )
    }
    let reviewerSteps = lists.reviewer ?? []
    func fixed(_ role: AgentRole) -> RoleRow {
        let own: [FailoverStep]? = switch role {
        case .author: lists.author
        case .reviewer: lists.reviewer
        case .leadReviewer: lists.leadReviewer
        }
        // the engine's rule (`failoverStepsFor`): the lead takes the Reviewer's steps while it declares none
        let inherits = role == .leadReviewer && own == nil
        return row(RoleSlot(role), entry: roles.role(role), steps: inherits ? reviewerSteps : own ?? [], ownSteps: inherits == false, off: role == .leadReviewer && roles.leadReviewer == nil)
    }
    // the engine's rule (`failoverStepsOfSlot`): an extra reviewer's own steps when it declares a list, else the Reviewer's
    let extras = (roles.extraReviewers?.entries ?? []).prefix(RoleSlot.maxExtra).map { key, entry in
        row(.extra(key: key), entry: entry, steps: entry.failover ?? reviewerSteps, ownSteps: entry.failover != nil)
    }
    let rows = [fixed(.author), fixed(.reviewer)] + extras + [fixed(.leadReviewer)]

    // the engine's rule (`sameAccount`): two gh logins, or two profiles of the same bot, not two equal names
    func account(_ role: RoleSlot) -> (profile: String, key: String)? {
        guard let name = rows.first(where: { $0.slot == role })?.fields.profile, let found = profile(name) else { return nil }
        return (name, found.kind == "gh" ? "gh" : "forge:" + (found.agent ?? ""))
    }
    var shared: String?
    if let author = account(.author), let reviewer = account(.reviewer), author.key == reviewer.key {
        shared = author.profile == reviewer.profile
            ? Copy.rolesSharedSame(profile: author.profile, bundle: bundle, locale: locale)
            : Copy.rolesSharedOne(author: author.profile, reviewer: reviewer.profile, bundle: bundle, locale: locale)
    }
    return RolesPage(rows: rows, bots: bots, accounts: accounts, sharedNote: shared, leadRounds: file.limits.maxLeadRounds)
}

extension RolesPage {
    /// The other roles that work as the same account as `row` (the engine's `sameAccount`: two gh logins, or two profiles of the same bot), in the order of the page.
    /// A Lead reviewer that is off does not run, and the reviewer being added is not a role yet.
    public func sharing(with row: RoleRow) -> [RoleRow] {
        guard let key = row.identity.key, row.off == false || row.drafting else { return [] }
        return rows.filter { $0.slot != row.slot && $0.slot != .draft && $0.off == false && $0.identity.key == key }
    }

    /// The Lead reviewer works as the Author's account: GitHub will not let an account approve its own pull request.
    public func leadSignsAsAuthor(_ row: RoleRow) -> Bool { row.slot == .lead && sharing(with: row).contains { $0.slot == .author } }

    /// What is said under Identity where the person chooses it: that Author and Reviewer sign as one account, that the lead's approval would be refused, and why the list of bots is empty
    /// (no registry, or one that does not read).
    public func identityFooter(for row: RoleRow, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        let shared = row.slot == .lead || row.slot.isExtra ? nil : sharedNote
        let lead = leadSignsAsAuthor(row) ? Copy.rolesLeadSignsAsAuthor(bundle: bundle, locale: locale) : nil
        let lines = [shared, lead, bots.note].compactMap { $0 }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

/// Each extra reviewer of `config` as a place the Settings search can open, by the name the person gave it and its type (the static index cannot know them).
public func rolesSearchEntries(config: EngineSettings, bundle: Bundle? = nil, locale: Locale = .current) -> [SettingsEntry] {
    let rows = rolesPage(config: config, accounts: [], bots: ForgeBots(names: []), bundle: bundle, locale: locale).rows
    return rows.filter { $0.slot.isExtra }.map {
        SettingsEntry(
            page: .roles, groupID: "how-an-epic-runs", group: Copy.rolesRailGroup(bundle: bundle, locale: locale), rowID: $0.id, title: $0.title(bundle: bundle, locale: locale),
            detail: $0.what, keywords: $0.type ?? "")
    }
}

extension AgentRole {
    /// What the role does, under its name.
    public func purpose(bundle: Bundle? = nil, locale: Locale = .current) -> String { RoleSlot(self).purpose(bundle: bundle, locale: locale) }
}

extension RoleSlot {
    /// What the role does, under its name.
    public func purpose(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .author: Copy.rolesPurpose(which: .author, bundle: bundle, locale: locale)
        case .reviewer: Copy.rolesPurpose(which: .reviewer, bundle: bundle, locale: locale)
        case .lead: Copy.rolesPurpose(which: .leadReviewer, bundle: bundle, locale: locale)
        case .extra: Copy.rolesPurposeExtra(bundle: bundle, locale: locale)
        }
    }
}

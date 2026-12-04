import Foundation

// The Add draft of the Roles page (docs/specs/roles-and-identities-in-settings.md, "A role's screen"), kept as `LeadReviewerDraft` is: nothing is sent until the person presses Add, which
// needs a name, a type, an identity, an account and a model, and then the whole entry goes in one request (`EngineConfigChange.addExtraReviewer`), so the file never holds half a reviewer.
// The Persona, Skills and failover steps the person filled in meanwhile are kept here and go in the requests that follow, once the engine has given the entry its key (`followUps`).
// The engine does it and refuses a name another reviewer has (src/config/role-edit.ts, `addExtraReviewer`).

/// What the person has chosen for the extra reviewer they are adding, while it is not in the file yet.
public struct NewExtraReviewer: Equatable, Sendable {
    public var name = ""
    /// A slug that says what it looks at; `general` until the person writes another.
    public var type = "general"
    /// `.bot` or `.gh`
    public var identity: RoleChange?
    public var provider: String?
    public var model = ""
    public var effort: String?
    /// The Persona group, as typed: nothing until the person writes one of the two.
    public var persona: RolePersona?
    /// The skill typed for a stage, as `RoleSlot.skill` sends it; a stage with none takes what the file resolves to.
    public var skills: [SkillStage: String] = [:]
    /// The steps of When it runs out of tokens, its own list: none while it takes the Reviewer's.
    public var first: FailoverStep?
    public var second: FailoverStep?

    public init() {}

    /// Keeps what a field of Persona, Skills or When it runs out of tokens would send for this reviewer, which has no key yet: the requests of `RoleSlot.draft`. False for any other change.
    public mutating func record(_ change: EngineConfigChange) -> Bool {
        switch change {
        case .extraReviewerPersona(key: "", let name, let prompt):
            persona = name == nil && prompt == nil ? nil : RolePersona(name: name, prompt: prompt)
        case .extraReviewerSkills(key: "", let stages):
            for (stage, typed) in stages { skills[stage] = typed.flatMap { skillKept($0, for: stage) } }
        case .extraReviewerFailover(key: "", let first, let second):
            (self.first, self.second) = (first, second)
        default:
            return false
        }
        return true
    }

    /// What a stage keeps of a skill typed (or picked): nothing when it is empty or is what Solve runs for the stage anyway, as the engine clears such an entry, so the stage is Solve's again and nothing is sent for it.
    private func skillKept(_ typed: String, for stage: SkillStage) -> String? {
        let name = typedSkillName(typed)
        let solve = RoleSlot.draft.skillStages.firstIndex(of: stage).map { AgentRole.reviewer.solveSkills[$0] }
        return name.isEmpty || name == solve || name == solve.map({ "solve:" + $0 }) ? nil : typed
    }

    /// What goes after `addExtraReviewer`, for the entry the engine has written under `slot`: the persona, the skills and the steps the person filled in, one request each.
    public func followUps(for slot: RoleSlot) -> [EngineConfigChange] {
        guard case .extra(let key) = slot else { return [] }
        var changes: [EngineConfigChange] = []
        if let persona { changes.append(slot.persona(name: persona.name, prompt: persona.prompt)) }
        if skills.isEmpty == false { changes.append(.extraReviewerSkills(key: key, skills)) }
        if first != nil { changes.append(slot.failover(first: first, second: second)) }
        return changes
    }

    public mutating func apply(_ change: RoleChange) {
        switch change {
        case .bot, .gh: identity = change
        case .provider(let provider): self.provider = provider
        case .model(let model): self.model = model
        case .effort(let effort): self.effort = effort
        }
    }

    /// The five things the entry needs before it is written; `account` is the provider.
    public enum Field: Equatable { case name, type, identity, account, model }

    /// Which of them are still to choose, in the screen's order. The one rule of what a reviewer needs, for this draft and for an entry of a repo's own list (`RepoExtraReviewer.missing`).
    public static func missing(name: String, type: String, hasIdentity: Bool, hasAccount: Bool, model: String) -> [Field] {
        func empty(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return [empty(name) ? .name : nil, empty(type) ? .type : nil, hasIdentity ? nil : .identity, hasAccount ? nil : .account, empty(model) ? .model : nil].compactMap { $0 }
    }

    /// Which of them are still to choose, in the screen's order.
    public var missing: [Field] { Self.missing(name: name, type: type, hasIdentity: identity != nil, hasAccount: provider != nil, model: model) }

    public var isComplete: Bool { missing.isEmpty }

    /// Another reviewer of `page` has this name, whatever its case (the engine's rule): it would be refused, so the app does not send it.
    public func nameTaken(in page: RolesPage) -> Bool {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return wanted.isEmpty == false && page.rows.contains { $0.slot.isExtra && $0.slot != .draft && ($0.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted }
    }

    /// The whole entry for `addExtraReviewer`; nil while something is missing.
    public var request: ExtraReviewerDraft? {
        guard isComplete, let identity, let provider else { return nil }
        return ExtraReviewerDraft(name: name, type: type, identity: identity, provider: provider, model: model, effort: effort)
    }

    /// Said on the screen while the entry is not saved: what it still needs, or that its name is another reviewer's of `page`.
    public func hint(in page: RolesPage, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if missing.isEmpty == false { return Self.hint(missing: missing, bundle: bundle, locale: locale) }
        return nameTaken(in: page) ? Copy.watchingOwnNameTaken(name: name.trimmingCharacters(in: .whitespacesAndNewlines), bundle: bundle, locale: locale) : nil
    }

    /// Said on the screen while the entry is not complete: it is not saved and nothing is written until it is.
    public func hint(bundle: Bundle? = nil, locale: Locale = .current) -> String? { Self.hint(missing: missing, bundle: bundle, locale: locale) }

    /// "Not saved yet. It needs a name, a type and an identity; …" for what is `missing`; nil when nothing is.
    public static func hint(missing: [Field], bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        let names = missing.map { field in
            switch field {
            case .name: Copy.rolesDraftNeeds(which: .name, bundle: bundle, locale: locale)
            case .type: Copy.rolesDraftNeeds(which: .type, bundle: bundle, locale: locale)
            case .identity: Copy.rolesDraftNeeds(which: .identity, bundle: bundle, locale: locale)
            case .account: Copy.rolesDraftNeeds(which: .account, bundle: bundle, locale: locale)
            case .model: Copy.rolesDraftNeeds(which: .model, bundle: bundle, locale: locale)
            }
        }
        guard let last = names.last else { return nil }
        // "a name", "a name and a type", "a name, a type and an identity"
        let list = names.count == 1 ? last : Copy.engineNamesAnd(first: names.dropLast().joined(separator: ", "), second: last, bundle: bundle, locale: locale)
        return Copy.rolesDraftHint(list: list, bundle: bundle, locale: locale)
    }

    /// The reviewer as the page shows it while it is being filled in: its choices, its own steps or the Reviewer's while it has none, and no key, since the engine gives it one when it is written.
    public func row(in page: RolesPage, bundle: Bundle? = nil, locale: Locale = .current) -> RoleRow {
        var identity = RoleIdentity.unset
        var profile: String?
        switch self.identity {
        case .bot(let bot)?: (identity, profile) = (.forge(bot), bot)
        case .gh?: (identity, profile) = (.gh, "gh")
        default: break
        }
        let solve = AgentRole.reviewer.solveSkills
        let stages = RoleSlot.draft.skillStages.enumerated().map { index, stage in
            // a typed `none` is a publish skill that is `null`, as the file spells it
            skills[stage].map { StageSkill(name: $0 == "none" ? nil : $0, origin: .role) } ?? StageSkill(name: solve[index], origin: .solve)
        }
        let own = [first, second].compactMap { $0 }
        var row = RoleRow(
            slot: .draft, name: name.isEmpty ? nil : name, type: type, what: RoleSlot.draft.purpose(bundle: bundle, locale: locale),
            fields: RoleFields(profile: profile, provider: provider, model: model.isEmpty ? nil : model, effort: effort, persona: persona), identity: identity,
            providerMissing: false, steps: own.isEmpty ? page.rows.first { $0.slot == .reviewer }?.steps ?? [] : own, ownSteps: own.isEmpty == false, off: false, drafting: true
        )
        row.skills = stages
        return row
    }
}

extension RoleSlot {
    /// The reviewer being added: the map has no key for it until the engine writes it, and no key is empty.
    public static let draft = RoleSlot.extra(key: "")

    /// The place of the draft's screen, which no key can spell (a key starts with a letter).
    public static let draftPlaceName = "_new"
}

extension RolesPage {
    /// The page with the reviewer being added in the order of the epic, before the Lead reviewer: the strip of a role's screen shows it.
    public func adding(_ draft: RoleRow) -> RolesPage {
        var page = self
        page.rows.insert(draft, at: rows.firstIndex { $0.slot == .lead } ?? rows.endIndex)
        return page
    }
}

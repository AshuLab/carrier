import Foundation

// The skill each stage of a role really runs, resolved from the file the Roles page already reads (docs/macos/settings-carrier.md, "Skills"). The engine
// resolves them in `src/config/skills.ts` (`resolveSkills`, `resolveReviewSkills`) with a repo in play; with none the rule is the one below, and this page is about the global file.

/// Where the name of a stage's skill comes from.
public enum SkillOrigin: String, Equatable, Sendable {
    /// Solve's default: the file names nothing (or names what Solve's already is)
    case solve
    /// the file's `skills`
    case global
    /// the role's own `skills`
    case role
}

/// The skill of one stage and where it comes from. `name` is nil for a publish skill that is `null`: the review skill publishes by itself.
public struct StageSkill: Equatable, Sendable {
    public var name: String?
    public var origin: SkillOrigin

    public init(name: String?, origin: SkillOrigin) {
        self.name = name
        self.origin = origin
    }
}

extension AgentRole {
    /// Solve's skill of each stage, in the order of `stages()`: the engine's `solveSkills`, which `RolesReadinessTests` keeps equal to the contract fixture.
    /// The Lead reviewer runs the review skills when it names none.
    var solveSkills: [String] {
        switch self {
        case .author: ["ship", "code-resolve"]
        case .reviewer, .leadReviewer: ["code-review", "code-post"]
        }
    }
}

extension SkillOrigin {
    /// The label beside a skill: where its name comes from.
    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .solve: Copy.rolesSkillOrigin(which: .solve, bundle: bundle, locale: locale)
        case .global: Copy.rolesSkillOrigin(which: .global, bundle: bundle, locale: locale)
        case .role: Copy.rolesSkillOrigin(which: .role, bundle: bundle, locale: locale)
        }
    }
}

/// A stage of a role's screen: what it is and the skill it runs.
public struct ResolvedStage: Equatable, Identifiable {
    public let stage: RoleStage
    public let skill: StageSkill
    public var id: String { stage.id }

    /// What is shown in the box of the field: the skill, or None for a publish skill that is `null`.
    public func shown(bundle: Bundle? = nil, locale: Locale = .current) -> String { skill.name ?? Copy.rolesNone(bundle: bundle, locale: locale) }

    /// What the field of an editable stage holds: the skill, or `none` for a publish skill that is `null`, the word the engine reads for it (never the translated None, which cannot be typed back).
    public var typed: String { skill.name ?? "none" }

    /// The line under the stage: how the account's harness is told to run the skill (`icon` is the harness as `accountIcons` gives it), or that the review skill publishes by itself.
    public func note(icon: String?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        guard let name = skill.name else { return Copy.rolesSkillNoPublish(bundle: bundle, locale: locale) }
        return Copy.rolesRunsAs(invocation: skillInvocation(name, icon: icon), bundle: bundle, locale: locale)
    }

    /// What VoiceOver reads for the field.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.rolesSkillValue(skill: shown(bundle: bundle, locale: locale), origin: skill.origin.text(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    }
}

extension RoleRow {
    /// The Skills group is a field per stage when the role is in the file: the host writes into the role's own entry, so a Lead reviewer that is off (or being turned on, which is not written yet)
    /// shows what it would take and has no field to write.
    public var editsSkills: Bool { off == false }

    /// The stages of the role with the skill each really runs; a row that has not read the file (the reviewer being added) shows Solve's.
    public func resolvedStages(bundle: Bundle? = nil, locale: Locale = .current) -> [ResolvedStage] {
        let stages = slot.stages(bundle: bundle, locale: locale)
        let solve = (slot.agentRole ?? .reviewer).solveSkills
        return stages.enumerated().map { index, stage in
            ResolvedStage(stage: stage, skill: index < skills.count ? skills[index] : StageSkill(name: solve[index], origin: .solve))
        }
    }
}

/// The skills of a role: the author's `ship` and `fix`, or the review and publish skills of the others, in the order of `AgentRole.stages`.
/// `file` is the whole config and `entry` the role's own object in it. The strongest wins:
/// - author: its own `skills`, then the file's, then Solve's.
/// - reviewer: its own `skills.review`, then the file's `skills.review`, then Solve's.
/// - extra reviewer: its own entry's `skills.review`, then the file's `skills.review`, then Solve's; never the Reviewer's own skills.
/// - lead: its own `skills.lead`, then the file's `skills.lead`, then the file's `skills.review`, then Solve's.
/// The file's own `skills` counts as global only when it differs from Solve's (as the engine's `named` does), except the file's `skills.lead`, which was written for the lead.
func roleSkills(file: EngineSettings, slot: RoleSlot, entry: EngineSettings.Agent?) -> [StageSkill] {
    let global: EngineSettings.Skills? = file.skills
    let own = entry?.skills
    let solve = (slot.agentRole ?? .reviewer).solveSkills

    /// Which name a level holds for a stage.
    enum Stage { case ship, fix, review(publish: Bool), lead(publish: Bool) }

    /// A level's value for a stage: a text, `.some(nil)` for `null`, nil when the level says nothing.
    func value(_ level: EngineSettings.Skills?, _ stage: Stage) -> String?? {
        func of(_ skills: EngineSettings.ReviewSkills?, _ publish: Bool) -> String?? {
            guard let skills else { return nil }
            guard publish else { return skills.review.map { String?.some($0) } }
            switch skills.publish {
            case .unset: return nil
            case .none: return .some(nil)
            case .name(let name): return .some(name)
            }
        }
        guard let level else { return nil }
        switch stage {
        case .ship: return level.ship.map { String?.some($0) }
        case .fix: return level.fix.map { String?.some($0) }
        case .review(let publish): return of(level.review, publish)
        case .lead(let publish): return of(level.lead, publish)
        }
    }
    /// Levels from the strongest: `written` is whether a value at that level is the person's even when it equals Solve's.
    func pick(_ levels: [(level: EngineSettings.Skills?, stage: Stage, origin: SkillOrigin, written: Bool)], base: String?) -> StageSkill {
        for (level, stage, origin, written) in levels {
            guard let found = value(level, stage) else { continue }
            if written || found != base { return StageSkill(name: found, origin: origin) }
            return StageSkill(name: found, origin: .solve)
        }
        return StageSkill(name: base, origin: .solve)
    }

    switch slot {
    case .author:
        return [(Stage.ship, solve[0]), (.fix, solve[1])].map { stage, base in
            pick([(own, stage, .role, true), (global, stage, .global, false)], base: base)
        }
    case .reviewer, .extra:
        return [(false, solve[0]), (true, solve[1])].map { publish, base in
            pick([(own, .review(publish: publish), .role, true), (global, .review(publish: publish), .global, false)], base: base)
        }
    case .lead:
        return [(false, solve[0]), (true, solve[1])].map { publish, base in
            pick([(own, .lead(publish: publish), .role, true), (global, .lead(publish: publish), .global, true), (global, .review(publish: publish), .global, false)], base: base)
        }
    }
}

import Foundation

// Whether the harness finds a skill a role runs, from the account's skill list (docs/macos/settings-carrier.md, "Skills"): the answer the engine reads before a stage (`has` of src/harnesses/skills.ts), so the dot on the screen
// and the epic never disagree. The answer is about the global skills: a skill that lives only inside a repo is not on the list.

/// What the dot beside a stage's skill says.
public enum SkillAnswer: Equatable {
    /// the list is being read, or has not been asked yet
    case checking
    /// the list holds it
    case found(harness: String)
    /// the list holds it and the harness has it turned off
    case off(harness: String)
    /// the harness did not answer and the list was read from folders: nothing on it says a skill is missing
    case approximate
    /// the list could not be read at all
    case unreadable
    /// the list does not hold it; `solveDefault` is Solve's own skill for the stage, which an epic runs without anyway
    case missing(harness: String, solveDefault: Bool)

    /// How the dot is drawn: green found, orange a named skill the list lacks, grey for what cannot be told and for what is quiet, a ring while the list is read.
    public enum Dot: Equatable { case green, orange, grey, reading }

    public var dot: Dot {
        switch self {
        case .checking: .reading
        case .found: .green
        case .missing(_, let solveDefault): solveDefault ? .grey : .orange
        case .off, .approximate, .unreadable: .grey
        }
    }

    /// The tooltip and the spoken answer: why the dot is what it is.
    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .checking: Copy.rolesSkillDot(which: .checking, harness: "", bundle: bundle, locale: locale)
        case .found(let harness): Copy.rolesSkillDot(which: .found, harness: harness, bundle: bundle, locale: locale)
        case .off(let harness): Copy.rolesSkillDot(which: .off, harness: harness, bundle: bundle, locale: locale)
        case .approximate: Copy.rolesSkillDot(which: .approximate, harness: "", bundle: bundle, locale: locale)
        case .unreadable: Copy.rolesSkillDot(which: .unreadable, harness: "", bundle: bundle, locale: locale)
        case .missing(let harness, let solveDefault): Copy.rolesSkillDot(which: solveDefault ? .missingDefault : .missing, harness: harness, bundle: bundle, locale: locale)
        }
    }
}

/// The answer for `skill` on the list of the account a role runs on. A name with no plugin matches the listed skill of any plugin, as the engine's `has` does; a name with one matches that name.
/// A skill the list holds is found even on an approximate list; one it does not hold is missing only when the list is not approximate, and cannot be told when it is.
public func skillAnswer(_ list: SkillListState?, skill: String, solveDefault: Bool = false) -> SkillAnswer {
    switch list {
    case nil, .reading: return .checking
    case .failed, .needsNewerHost: return .unreadable
    case .read(let reply):
        let harness = harnessTitle(reply.harness)
        let held = reply.skills.filter { listed in
            skill.contains(":") ? listed.name == skill : listed.name.split(separator: ":", maxSplits: 1).last.map(String.init) == skill
        }
        if held.isEmpty == false { return held.contains { $0.on } ? .found(harness: harness) : .off(harness: harness) }
        return reply.approximate ? .approximate : .missing(harness: harness, solveDefault: solveDefault)
    }
}

extension RoleRow {
    /// The answer beside a stage's skill; nil where there is nothing to say: a publish skill that is none, a role that is not in the file (a Lead reviewer that is off, a reviewer being added) has no account to ask.
    public func skillAnswer(for stage: ResolvedStage, list: SkillListState?) -> SkillAnswer? {
        guard let name = stage.skill.name, off == false, slot != .draft else { return nil }
        return CarrierCore.skillAnswer(list, skill: name, solveDefault: stage.skill.origin == .solve)
    }

    /// The skills the person named (not Solve's defaults) that a list that is not approximate does not hold, each once with the first stage that runs it: an epic that starts with one stops with `skill missing`,
    /// and the sentence's button opens the sheet that creates it for that stage.
    public func missingSkills(list: SkillListState?) -> [(name: String, stage: SkillStage)] {
        var found: [(name: String, stage: SkillStage)] = []
        for (resolved, stage) in zip(resolvedStages(), slot.skillStages) where resolved.skill.origin != .solve {
            guard case .missing? = skillAnswer(for: resolved, list: list), let name = resolved.skill.name, found.contains(where: { $0.name == name }) == false else { continue }
            found.append((name, stage))
        }
        return found
    }
}

/// The sentence above the group for a named skill the list does not hold: its name, and that an epic that starts with it stops with `skill missing` (the reason as the Sidebar names it).
public func skillMissingSentence(_ name: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    Copy.rolesSkillMissing(name: name, reason: Copy.sidebarNeedSkillMissing(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

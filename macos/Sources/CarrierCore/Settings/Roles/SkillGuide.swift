import Foundation

// What a stage gives the agent, what the person's skill does and what Carrier expects back: the first step of the sheet a stage's info button opens (docs/writing-a-skill.md, "The stages"; the words are the guide's).

/// One of the three boxes of a stage's first step.
public struct SkillGuideBox: Equatable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case gives, writes, expects }

    public let kind: Kind
    public let title: String
    /// the box's sentences, one to a line
    public let lines: [String]
    public var id: String { kind.rawValue }
    /// The part the person writes: Carrier gives and expects the other two.
    public var written: Bool { kind == .writes }
}

/// The sheet of one stage of a role: the stage's own title and what its first step says.
public struct SkillGuide: Equatable, Identifiable, Sendable {
    public let stage: SkillStage
    public let title: String
    public let detail: String
    public let boxes: [SkillGuideBox]
    public var id: String { stage.rawValue }
}

extension SkillStage {
    /// The three boxes for the stage's kind (ship, fix, review, post), in the order they are read.
    public func guideBoxes(bundle: Bundle? = nil, locale: Locale = .current) -> [SkillGuideBox] {
        func lines(_ text: String) -> [String] { text.split(separator: "\n").map(String.init) }
        let gives: String, writes: String, expects: String
        switch self {
        case .ship:
            gives = Copy.rolesGuideGives(which: .ship, bundle: bundle, locale: locale)
            writes = Copy.rolesGuideWrites(which: .ship, bundle: bundle, locale: locale)
            expects = Copy.rolesGuideExpects(which: .ship, bundle: bundle, locale: locale)
        case .fix:
            gives = Copy.rolesGuideGives(which: .fix, bundle: bundle, locale: locale)
            writes = Copy.rolesGuideWrites(which: .fix, bundle: bundle, locale: locale)
            expects = Copy.rolesGuideExpects(which: .fix, bundle: bundle, locale: locale)
        case .review:
            gives = Copy.rolesGuideGives(which: .review, bundle: bundle, locale: locale)
            writes = Copy.rolesGuideWrites(which: .review, bundle: bundle, locale: locale)
            expects = Copy.rolesGuideExpects(which: .review, bundle: bundle, locale: locale)
        case .publish:
            gives = Copy.rolesGuideGives(which: .publish, bundle: bundle, locale: locale)
            writes = Copy.rolesGuideWrites(which: .publish, bundle: bundle, locale: locale)
            expects = Copy.rolesGuideExpects(which: .publish, bundle: bundle, locale: locale)
        }
        return [
            SkillGuideBox(kind: .gives, title: Copy.rolesGuideGivesTitle(bundle: bundle, locale: locale), lines: lines(gives)),
            SkillGuideBox(kind: .writes, title: Copy.rolesGuideWritesTitle(bundle: bundle, locale: locale), lines: lines(writes)),
            SkillGuideBox(kind: .expects, title: Copy.rolesGuideExpectsTitle(bundle: bundle, locale: locale), lines: lines(expects)),
        ]
    }
}

extension RoleRow {
    /// A sheet for each stage of the role's Skills group, in the order the group draws them: the stages are the ones `RoleSlot.skillStages` lists, each titled as the group titles it.
    public func guides(bundle: Bundle? = nil, locale: Locale = .current) -> [SkillGuide] {
        zip(slot.skillStages, slot.stages(bundle: bundle, locale: locale)).map { stage, shown in
            SkillGuide(stage: stage, title: shown.title, detail: shown.detail, boxes: stage.guideBoxes(bundle: bundle, locale: locale))
        }
    }
}

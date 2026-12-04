import Foundation

// What the picker of a stage's skill shows and what choosing a row writes (docs/macos/settings-carrier.md, "Skills"): the skills the account's harness lists grouped by where they come from, narrowed by what is typed,
// with the ways back to Solve's default and to none and the name that is not on the list. The view (`SkillPickerPanel`) draws it; what a row writes is what `RoleSlot.skill(_:typed:)` is given.

/// The menu of one stage: sections of rows, the count line and a note for the states that have no rows.
public struct SkillPickerMenu: Equatable {
    public struct Row: Equatable, Identifiable {
        public enum Kind: Equatable { case solveDefault, none, skill, use, create, new }

        public let id: String
        public let kind: Kind
        public let title: String
        /// a skill's description, or what the other rows do; empty for a skill that has none
        public let detail: String
        /// only for a skill: where it comes from
        public let origin: ListedSkill.Origin?
        /// a skill the harness lists and has turned off is shown and cannot be chosen
        public let on: Bool
        /// it is what the stage runs now
        public let chosen: Bool
        /// what `RoleSlot.skill(_:typed:)` is given when the row is chosen; for `create` the name the sheet opens with, for `new` nothing
        public let writes: String

        /// What VoiceOver reads: the name, where it comes from and whether it is off, then what it is.
        public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
            guard let origin else { return [title, detail].filter { $0.isEmpty == false }.joined(separator: ". ") }
            let head = Copy.rolesPickerRowSpoken(state: on ? .on : .off, name: title, origin: origin.groupTitle(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
            return [head, detail].filter { $0.isEmpty == false }.joined(separator: ". ")
        }
    }

    public struct Section: Equatable, Identifiable {
        /// nil for the rows that are not skills of the list
        public let title: String?
        public let rows: [Row]
        public var id: String { title ?? rows.first?.id ?? "" }
    }

    public let sections: [Section]
    /// how many skills the list holds, and how many the filter leaves; nil while the list is not read
    public let count: String?
    /// what stands where the skills would be: the list is being read, could not be read, is empty or does not exist yet (the reviewer being added)
    public let note: String?
    /// what the filter says while it is empty: that a name is typed, for a role with no list
    public let filterPrompt: String
    /// said above the rows of a list the harness did not answer, read from folders: it may not have every skill, and nothing on it says one is missing
    public let approximate: String?

    /// The rows that can be chosen, in the order they are drawn: what Up and Down walk through.
    public var choosable: [Row] { sections.flatMap(\.rows).filter(\.on) }

    private let filtering: Bool

    /// Where the highlight starts: with something typed, the skill or the typed name it leads to; with nothing, the first row.
    public var firstMatch: Row? { filtering ? choosable.first { $0.kind == .skill || $0.kind == .use } ?? choosable.first : choosable.first }

    /// `list` is the state of the role's account (nil for a role with no account to ask: the reviewer being added, whose menu has the ways that need no list), `stage` the stage with what it runs now, `which` its place in the role (only a publish stage may be none) and `query` what was typed in the filter.
    /// With `canCreate` the menu also offers New skill and, for a typed name that is not on the list and a skill may be called, Create «name».
    public init(list: SkillListState?, stage: ResolvedStage, which: SkillStage, query: String, canCreate: Bool = false, bundle: Bundle? = nil, locale: Locale = .current) {
        // what is typed is read as a typed name is: a leading `/` or `$` is not part of what is looked for
        let needle = typedSkillName(query)
        func matches(_ text: String) -> Bool { needle.isEmpty || text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil }

        let solve = stage.stage.skill
        let current = stage.skill.name
        var listed: [ListedSkill] = []
        var note: String?
        switch list {
        case .read(let reply):
            listed = reply.skills
            if listed.isEmpty { note = Copy.rolesPickerEmpty(bundle: bundle, locale: locale) }
        case .failed:
            note = Copy.rolesPickerFailed(bundle: bundle, locale: locale)
        case .needsNewerHost:
            note = Copy.rolesPickerNeedsNewerHost(bundle: bundle, locale: locale)
        case .reading:
            note = Copy.rolesSkillListReading(bundle: bundle, locale: locale)
        case nil:
            // the reviewer being added has no account to ask yet: there is nothing to filter, and a typed name is the way
            note = Copy.rolesPickerNoList(bundle: bundle, locale: locale)
        }
        filterPrompt = list == nil ? Copy.rolesPickerTypeName(bundle: bundle, locale: locale) : Copy.rolesPickerFilter(bundle: bundle, locale: locale)

        var sections: [Section] = []

        // the ways that are not a skill of the list: back to Solve's, and none on a publish stage
        var ways: [Row] = []
        let defaultTitle = Copy.rolesPickerDefault(name: solve, bundle: bundle, locale: locale)
        if matches(defaultTitle) {
            ways.append(Row(id: "default", kind: .solveDefault, title: defaultTitle, detail: Copy.rolesPickerDefaultDetail(bundle: bundle, locale: locale), origin: nil, on: true, chosen: stage.skill.origin == .solve && current != nil, writes: solve))
        }
        if which == .publish, matches(Copy.rolesNone(bundle: bundle, locale: locale)) {
            ways.append(Row(id: "none", kind: .none, title: Copy.rolesNone(bundle: bundle, locale: locale), detail: Copy.rolesSkillNoPublish(bundle: bundle, locale: locale), origin: nil, on: true, chosen: current == nil, writes: "none"))
        }
        if ways.isEmpty == false { sections.append(Section(title: nil, rows: ways)) }

        // the skills, by where they come from, each group by name
        for origin in ListedSkill.Origin.menuOrder {
            let rows = listed
                .filter { $0.origin == origin && (matches($0.name) || matches($0.description)) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map { skill in
                    // Solve's default is written as the default: the engine then clears the entry instead of keeping a name that is what the role takes anyway
                    let isDefault = skill.name == solve || skill.name == "solve:" + solve
                    return Row(
                        id: "skill:" + skill.name, kind: .skill, title: skill.name, detail: skill.description, origin: origin, on: skill.on,
                        chosen: skill.name == current || (isDefault && stage.skill.origin == .solve && current != nil), writes: isDefault ? solve : skill.name)
                }
            if rows.isEmpty == false { sections.append(Section(title: origin.groupTitle(bundle: bundle, locale: locale), rows: rows)) }
        }

        // a name that is not on the list can still be used, written by the rule of a typed name
        if needle.isEmpty == false, listed.contains(where: { $0.name == needle }) == false, (which == .publish && needle == "none") == false {
            var typed = [Row(
                id: "use", kind: .use, title: Copy.rolesPickerUse(name: needle, bundle: bundle, locale: locale),
                detail: list == nil ? Copy.rolesPickerUseDetailNoList(bundle: bundle, locale: locale) : Copy.rolesPickerUseDetail(bundle: bundle, locale: locale),
                origin: nil, on: true, chosen: false, writes: needle)]
            // the name a skill made here may have is narrower than a typed one (no `:`): offered only when it is one
            if canCreate, skillNameProblem(needle) == nil {
                typed.append(Row(
                    id: "create", kind: .create, title: Copy.rolesPickerCreate(name: needle, bundle: bundle, locale: locale), detail: Copy.rolesPickerCreateDetail(bundle: bundle, locale: locale),
                    origin: nil, on: true, chosen: false, writes: needle))
            }
            sections.append(Section(title: nil, rows: typed))
        }
        if canCreate {
            sections.append(Section(title: nil, rows: [Row(
                id: "new", kind: .new, title: Copy.rolesPickerNew(bundle: bundle, locale: locale), detail: Copy.rolesPickerNewDetail(bundle: bundle, locale: locale),
                origin: nil, on: true, chosen: false, writes: "")]))
        }

        self.sections = sections
        filtering = needle.isEmpty == false
        self.note = note
        if case .read(let reply) = list, reply.approximate {
            approximate = Copy.rolesSkillListApproximateHelp(harness: harnessTitle(reply.harness), bundle: bundle, locale: locale)
        } else {
            approximate = nil
        }
        if case .read(let reply) = list, reply.skills.isEmpty == false {
            let shown = sections.flatMap(\.rows).filter { $0.kind == .skill }.count
            count = needle.isEmpty ? Copy.rolesPickerCount(count: reply.skills.count, bundle: bundle, locale: locale)
                : Copy.rolesPickerCountOf(shown: shown, count: reply.skills.count, bundle: bundle, locale: locale)
        } else {
            count = nil
        }
    }
}

extension ListedSkill.Origin {
    /// Solve's, the person's own, plugins and claude.ai, in the order the menu lists them.
    static let menuOrder: [ListedSkill.Origin] = [.solve, .own, .plugin, .claudeAI]

    func groupTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .solve: Copy.rolesPickerGroup(which: .solve, bundle: bundle, locale: locale)
        case .own: Copy.rolesPickerGroup(which: .own, bundle: bundle, locale: locale)
        case .plugin: Copy.rolesPickerGroup(which: .plugin, bundle: bundle, locale: locale)
        case .claudeAI: Copy.rolesPickerGroup(which: .claudeAI, bundle: bundle, locale: locale)
        }
    }
}

/// A name typed into the filter as the config reads a typed name (`typedSkill` of src/config/skills.ts): one leading `/` or `$` dropped when something follows it. The engine does it again on what is written.
func typedSkillName(_ typed: String) -> String {
    let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.count > 1 && (text.first == "/" || text.first == "$") ? String(text.dropFirst()) : text
}

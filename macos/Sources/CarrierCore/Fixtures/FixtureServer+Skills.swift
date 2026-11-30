import Foundation

// `editSkills`, as the real engine answers it (src/config/role-edit.ts, `editSkills`): the role's own `skills`, what is typed made one name, a stage that is empty or equal to what the role takes without its own cleared,
// the same refusals with the same words. Only an engine that announces `skills` takes it (`FixtureServer.announcesSkills`).

extension FixtureServer {
    /// A skill name as the config reads it (`skillName` of src/config/schema.ts): up to 64 letters, digits and `_ . : -`, starting with a letter or a digit.
    private static func isSkillName(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        func alphanumeric(_ byte: UInt8) -> Bool { (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) }
        return (1...64).contains(bytes.count) && alphanumeric(bytes[0]) && bytes.dropFirst().allSatisfy { alphanumeric($0) || "_.:-".utf8.contains($0) }
    }

    /// What is typed as the engine reads it (`typedSkill` of src/config/skills.ts): trimmed, and one leading `/` or `$` dropped when something follows it.
    private static func typedSkill(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count > 1 && (text.first == "/" || text.first == "$") ? String(text.dropFirst()) : text
    }

    /// `skills` (the request's `skills` object) written to the entry of `slot`: the author's `skills.ship` and `.fix`, the lead's `skills.lead` and the others' `skills.review`, each with `review` and `publish`.
    static func applySkills(_ stages: [String: Any], slot: RoleSlot, called: String, to file: inout [String: Any]) -> String? {
        attempt {
            let runs = slot.skillStages
            var asked: [(stage: SkillStage, name: String)] = []
            for key in stages.keys.sorted() {
                guard let stage = SkillStage(rawValue: key) else { throw Refused(words: "\(key) is not a stage of a skill.") }
                let typed = (stages[key] as? String).map(typedSkill) ?? ""
                guard runs.contains(stage) else { throw Refused(words: "\(called) does not run \(stage.rawValue): it runs \(runs.map(\.rawValue).joined(separator: " and ")).") }
                if stage != .publish, typed == "none" { throw Refused(words: "Only publish can be none: \(stage.rawValue) has to name a skill, or be left empty.") }
                let noPublish = stage == .publish && typed == "none"
                if typed.isEmpty == false, noPublish == false, isSkillName(typed) == false {
                    throw Refused(words: "\(called) skills \(stage.rawValue) must be a skill name: letters, digits, \"_\", \".\", \":\" or \"-\", at most 64 characters, starting with a letter or a digit")
                }
                asked.append((stage, typed))
            }
            var agents = file["agents"] as? [String: Any] ?? [:]
            let slotKey = slot.agentRole?.rawValue
            var entry: [String: Any]
            var extras = agents["extraReviewers"] as? [String: Any] ?? [:]
            if let slotKey {
                guard let found = agents[slotKey] as? [String: Any] else { throw Refused(words: "\(called) has no entry in engine.json. Add it there first.") }
                entry = found
            } else {
                guard case .extra(let key) = slot, let found = extras[key] as? [String: Any] else { throw Refused(words: "There is no such extra reviewer in engine.json.") }
                entry = found
            }
            // what the role takes without an entry of its own: the file's `skills` over Solve's
            let without = roleSkills(file: file, slot: slot, entry: nil)
            var own = entry["skills"] as? [String: Any] ?? [:]
            let group = slot == .author ? nil : slot == .lead ? "lead" : "review"
            var level = group.map { own[$0] as? [String: Any] ?? [:] } ?? own
            for (stage, name) in asked {
                let wanted: Any = stage == .publish && name == "none" ? NSNull() : name
                let base = without[runs.firstIndex(of: stage) ?? 0].name
                if name.isEmpty || (wanted is NSNull ? base == nil : base == name) { level[stage.rawValue] = nil } else { level[stage.rawValue] = wanted }
            }
            if let group { own[group] = level.isEmpty ? nil : level } else { own = level }
            entry["skills"] = own.isEmpty ? nil : own
            if let slotKey { agents[slotKey] = entry } else if case .extra(let key) = slot { extras[key] = entry; agents["extraReviewers"] = extras }
            file["agents"] = agents
        }
    }
}

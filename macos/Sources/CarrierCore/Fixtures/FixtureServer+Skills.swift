import Foundation

// `editSkills`, as the real engine answers it (src/config/role-edit.ts, `editSkills`): the role's own `skills`, what is typed made one name, a stage that is empty or equal to what the role takes without its own cleared,
// the same refusals with the same words. Only an engine that announces `skills` takes it (`FixtureServer.announcesSkills`).
// `listSkills` answers the golden `reply-skill-lists.json` by role, so each state of the Skills group's line is on a screen of Roles: the Author has the long list (and a shorter one when it is asked again), the Reviewer one with a skill that is off,
// Seguridad API none, Usabilidad an approximate list and the Lead reviewer a read that fails. Only an engine that announces `skillList` takes it (`FixtureServer.announcesSkillList`).
// `createSkill` answers the golden `reply-skill-created.json` with the engine's checks and words: every link made, or one that fails for a name that ends in `-readonly` (the skill is kept and the account's list does not hold it),
// and a name that is taken in a folder the list does not show (`legacy-notes`) is refused; what it wrote is on every list it answers from then on.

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

    /// `listSkills`, answered from the golden lists by the role it names; a key the file does not hold is refused as the engine refuses it.
    func skillListReply(_ id: Int, _ request: [String: Any]) -> Data? {
        guard announcesSkillList else { return nil }
        let role = request["role"]
        let fresh = request["fresh"] as? Bool == true
        let name: String
        if let key = (role as? [String: Any])?["extraReviewer"] as? String {
            guard let file = try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: home).engineConfig))) as? [String: Any],
                ((file["agents"] as? [String: Any])?["extraReviewers"] as? [String: Any])?[key] != nil
            else { return Self.refused(id, "config.problem", "There is no extra reviewer “\(key)” in engine.json.", ["path": .string("agents.extraReviewers.\(key)"), "problem": .string("noEntry")]) }
            name = key == "seguridad-api" ? "empty" : "approximate"
        } else {
            switch role as? String {
            case "author": name = fresh ? "short" : "long"
            case "reviewer": name = "off"
            case "leadReviewer": return Self.refused(id, "request.internal", "internal error")
            default: return nil
            }
        }
        // read just now, as a list the engine asks the harness for is
        guard let body = data["skillList:" + name], var list = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return nil }
        list["at"] = Int(Date().timeIntervalSince1970 * 1000)
        // a skill made here is the person's own, on the account's list unless its link failed
        let made = locked { createdSkills }.filter { $0.name.hasSuffix("-readonly") == false }.map { ["name": $0.name, "description": $0.description, "origin": "own", "on": true] as [String: Any] }
        list["skills"] = (list["skills"] as? [[String: Any]] ?? []) + made
        guard let fresh = try? JSONSerialization.data(withJSONObject: list, options: .sortedKeys) else { return nil }
        return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: fresh, as: UTF8.self) + "}")
    }

    /// `createSkill`: the engine's checks in its order, with its words and codes (`createSkill` of src/control/skill-create.ts), then the golden reply for the name.
    func skillCreateReply(_ id: Int, _ request: [String: Any]) -> Data? {
        guard announcesSkillList else { return nil }
        let name = request["name"] as? String ?? ""
        let description = (request["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let instructions = (request["instructions"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        func refuse(_ path: String, _ problem: String, _ words: String) -> Data { Self.refused(id, "config.problem", words, ["path": .string(path), "problem": .string(problem)]) }
        guard skillNameProblem(name) == nil else {
            return refuse("name", "invalidName", "\(String(decoding: (try? JSONEncoder().encode(name)) ?? Data(), as: UTF8.self)) is not a valid skill name: use 1 to 64 letters, digits, \"_\", \".\" or \"-\", starting with a letter or a digit.")
        }
        if description.isEmpty || description.contains(where: { $0 == "\n" || $0 == "\r" }) { return refuse("description", "invalid", "The description is one line of text.") }
        if instructions.isEmpty { return refuse("instructions", "empty", "The instructions are empty.") }
        let path = "/Users/demo/.agents/skills/" + name
        if name == "legacy-notes" || locked({ createdSkills.contains { $0.name == name } }) {
            return refuse(path, "exists", "There is already something at \(path), so the skill was not created and nothing was written.")
        }
        guard let body = data["skillCreated:" + (name.hasSuffix("-readonly") ? "oneFailed" : "all")] else { return nil }
        locked { createdSkills.append((name, description)) }
        let reply = String(decoding: body, as: UTF8.self).replacingOccurrences(of: "my-ship", with: name)
        return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + reply + "}")
    }
}

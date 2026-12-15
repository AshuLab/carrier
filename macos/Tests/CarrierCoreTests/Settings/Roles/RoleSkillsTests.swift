import Foundation
import Testing

@testable import CarrierCore

// The skill each stage of a role really runs and where its name comes from (`RoleRow.resolvedStages`), over fixture configs: each level, each role, the lead's order.

/// A config whose roles carry `agents` (the inside of the `agents` object, after the three roles) and the file's `skills`.
private func config(skills: String? = nil, author: String = "", reviewer: String = "", lead: String? = "", extras: String = "") -> String {
    func role(_ extra: String) -> String { #"{"profile": "a", "provider": "claude", "model": "m"\#(extra.isEmpty ? "" : ", " + extra)}"# }
    return """
    {"profiles": {"a": {"kind": "gh"}}\(skills.map { ", \"skills\": \($0)" } ?? ""),
     "agents": {"author": \(role(author)), "reviewer": \(role(reviewer))\(lead.map { ", \"leadReviewer\": \(role($0))" } ?? "")\(extras.isEmpty ? "" : ", \"extraReviewers\": {\(extras)}")}}
    """
}

private func stages(_ json: String, _ slot: RoleSlot) throws -> [StageSkill] {
    let page = try rolesPage(config: settings(json), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)
    let row = try #require(page.rows.first { $0.slot == slot })
    return row.resolvedStages(bundle: english.bundle, locale: english.locale).map(\.skill)
}

private func solve(_ names: String...) -> [StageSkill] { names.map { StageSkill(name: $0, origin: .solve) } }

@Test func everyRoleThatIsInTheFileEditsItsSkillsAndTheLeadThatIsOffDoesNot() throws {
    func rows(_ json: String) throws -> [RoleRow] {
        try rolesPage(config: settings(json), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale).rows
    }
    let extra = #""x": {"type": "t", "name": "X", "profile": "a", "provider": "codex", "model": "m"}"#
    #expect(try rows(config(extras: extra)).map { $0.editsSkills } == [true, true, true, true])
    // the lead is not in the file: its row shows what it would take and there is no entry for the engine to write into
    let off = try rows(config(skills: #"{"lead": {"review": "global-lead"}}"#, lead: nil))
    #expect(off.map { $0.editsSkills } == [true, true, false])
    #expect(try #require(off.first { $0.slot == .lead }).resolvedStages(bundle: english.bundle, locale: english.locale).first?.skill == StageSkill(name: "global-lead", origin: .global))
    // the reviewer being added edits them too, in its draft, and they go once the engine has written it
    #expect(RoleRow(slot: .draft, name: nil, type: nil, what: "", fields: RoleFields(), identity: .unset, providerMissing: false, steps: [], off: false).editsSkills)
}

@Test func theRowThatDidNotReadTheFileShowsSolvesAndEachSkillIsSpelledForTheHarness() throws {
    let row = RoleRow(slot: .draft, name: nil, type: nil, what: "", fields: RoleFields(), identity: .unset, providerMissing: false, steps: [], off: false)
    #expect(row.resolvedStages(bundle: english.bundle, locale: english.locale).map(\.skill) == solve("code-review", "code-post"))
    let json = config(reviewer: #""skills": {"review": {"review": "my-review", "publish": null}}"#)
    let page = try rolesPage(config: settings(json), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)
    let resolved = try #require(page.rows.first { $0.slot == .reviewer }).resolvedStages(bundle: english.bundle, locale: english.locale)
    #expect(resolved.count == 2)
    #expect(resolved[0].note(icon: "codex", bundle: english.bundle, locale: english.locale) == "Runs as $my-review")
    #expect(resolved[0].note(icon: "claude", bundle: english.bundle, locale: english.locale) == "Runs as /my-review")
    #expect(resolved[1].note(icon: "codex", bundle: english.bundle, locale: english.locale) == "The review skill publishes by itself")
    #expect(resolved[1].shown(bundle: english.bundle, locale: english.locale) == "None")
    #expect(resolved[0].spoken(bundle: english.bundle, locale: english.locale) == "my-review, This role's own")
    #expect(resolved[1].spoken(bundle: english.bundle, locale: english.locale) == "None, This role's own")
}

@Test func theOriginsAreSaidInEnglishAndSpanish() {
    #expect([SkillOrigin.solve, .global, .role].map { $0.text(bundle: english.bundle, locale: english.locale) } == ["Solve's default", "Global skills", "This role's own"])
    #expect([SkillOrigin.solve, .global, .role].map { $0.text(bundle: spanish.bundle, locale: spanish.locale) } == ["De Solve", "Skills globales", "Del rol"])
}


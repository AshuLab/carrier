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
    let page = try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale))
    let row = try #require(page.rows.first { $0.slot == slot })
    return row.resolvedStages(bundle: english.bundle, locale: english.locale).map(\.skill)
}

private func solve(_ names: String...) -> [StageSkill] { names.map { StageSkill(name: $0, origin: .solve) } }

@Test func aFileThatNamesNothingShowsSolvesSkillsAsTheDefaultForEveryRole() throws {
    let json = config(extras: #""x": {"type": "t", "name": "X", "profile": "a", "provider": "codex", "model": "m"}"#)
    #expect(try stages(json, .author) == solve("ship", "code-resolve"))
    #expect(try stages(json, .reviewer) == solve("code-review", "code-post"))
    #expect(try stages(json, .extra(key: "x")) == solve("code-review", "code-post"))
    #expect(try stages(json, .lead) == solve("code-review", "code-post"))
}

@Test func theReviewersOwnSkillIsShownAsTheRolesOwnNotAsSolves() throws {
    let json = config(reviewer: #""skills": {"review": {"review": "my-review"}}"#)
    #expect(try stages(json, .reviewer) == [StageSkill(name: "my-review", origin: .role), StageSkill(name: "code-post", origin: .solve)])
}

@Test func aGlobalFixWithNoAuthorSkillsIsTheFilesAndNeitherIsSolves() throws {
    let global = config(skills: #"{"fix": "my-fix"}"#)
    #expect(try stages(global, .author) == [StageSkill(name: "ship", origin: .solve), StageSkill(name: "my-fix", origin: .global)])
    #expect(try stages(config(), .author) == solve("ship", "code-resolve"))
}

@Test func theAuthorsOwnSkillBeatsTheFilesAndOnlyForItsStage() throws {
    let json = config(skills: #"{"ship": "global-ship", "fix": "global-fix"}"#, author: #""skills": {"ship": "my-ship"}"#)
    #expect(try stages(json, .author) == [StageSkill(name: "my-ship", origin: .role), StageSkill(name: "global-fix", origin: .global)])
}

@Test func aNameInTheFileThatEqualsSolvesIsSolvesAsTheEngineCountsIt() throws {
    let json = config(skills: #"{"ship": "ship", "review": {"review": "code-review", "publish": "code-post"}}"#)
    #expect(try stages(json, .author) == solve("ship", "code-resolve"))
    #expect(try stages(json, .reviewer) == solve("code-review", "code-post"))
    // but a role's own name is the role's even when it says what Solve's does
    #expect(try stages(config(reviewer: #""skills": {"review": {"review": "code-review"}}"#), .reviewer).first == StageSkill(name: "code-review", origin: .role))
}

@Test func theReviewersGlobalSkillsAreTheFilesAndNullPublishIsNoSkill() throws {
    let json = config(skills: #"{"review": {"review": "my-review", "publish": null}}"#)
    #expect(try stages(json, .reviewer) == [StageSkill(name: "my-review", origin: .global), StageSkill(name: nil, origin: .global)])
    let own = config(skills: #"{"review": {"review": "my-review"}}"#, reviewer: #""skills": {"review": {"publish": null}}"#)
    #expect(try stages(own, .reviewer) == [StageSkill(name: "my-review", origin: .global), StageSkill(name: nil, origin: .role)])
}

@Test func anExtraReviewerTakesItsOwnThenTheFilesAndNeverTheReviewers() throws {
    let extras = #"""
    "plain": {"type": "t", "name": "Plain", "profile": "a", "provider": "codex", "model": "m"},
    "mine": {"type": "t", "name": "Mine", "profile": "a", "provider": "codex", "model": "m", "skills": {"review": {"review": "extra-review", "publish": null}}}
    """#
    let json = config(skills: #"{"review": {"review": "global-review"}}"#, reviewer: #""skills": {"review": {"review": "reviewer-review", "publish": "reviewer-post"}}"#, extras: extras)
    #expect(try stages(json, .extra(key: "plain")) == [StageSkill(name: "global-review", origin: .global), StageSkill(name: "code-post", origin: .solve)])
    #expect(try stages(json, .extra(key: "mine")) == [StageSkill(name: "extra-review", origin: .role), StageSkill(name: nil, origin: .role)])
    // the Reviewer keeps its own
    #expect(try stages(json, .reviewer) == [StageSkill(name: "reviewer-review", origin: .role), StageSkill(name: "reviewer-post", origin: .role)])
}

@Test func theLeadTakesItsOwnThenTheFilesLeadThenTheFilesReviewThenSolves() throws {
    let own = #""skills": {"lead": {"review": "lead-own"}}"#
    let leadSkills = #"{"lead": {"review": "global-lead", "publish": "global-lead-post"}, "review": {"review": "global-review", "publish": "global-post"}}"#
    #expect(try stages(config(skills: leadSkills, lead: own), .lead)
        == [StageSkill(name: "lead-own", origin: .role), StageSkill(name: "global-lead-post", origin: .global)])
    #expect(try stages(config(skills: leadSkills), .lead) == [StageSkill(name: "global-lead", origin: .global), StageSkill(name: "global-lead-post", origin: .global)])
    let onlyReview = #"{"review": {"review": "global-review", "publish": "global-post"}}"#
    #expect(try stages(config(skills: onlyReview), .lead) == [StageSkill(name: "global-review", origin: .global), StageSkill(name: "global-post", origin: .global)])
    // the file's `skills.lead` is written for the lead, so a name equal to Solve's still counts as the file's
    #expect(try stages(config(skills: #"{"lead": {"review": "code-review"}}"#), .lead).first == StageSkill(name: "code-review", origin: .global))
    // the Reviewer's own skills are never the lead's
    #expect(try stages(config(reviewer: #""skills": {"review": {"review": "reviewer-review"}}"#), .lead) == solve("code-review", "code-post"))
}

@Test func aLeadThatIsOffStillShowsWhatItWouldRun() throws {
    #expect(try stages(config(skills: #"{"lead": {"review": "global-lead"}}"#, lead: nil), .lead).first == StageSkill(name: "global-lead", origin: .global))
}

@Test func everyRoleThatIsInTheFileEditsItsSkillsWhenTheEngineAnnouncesThemAndTheLeadThatIsOffDoesNot() throws {
    func rows(_ json: String) throws -> [RoleRow] {
        try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)).rows
    }
    let extra = #""x": {"type": "t", "name": "X", "profile": "a", "provider": "codex", "model": "m"}"#
    #expect(try rows(config(extras: extra)).map { $0.editsSkills(engineAnnounces: true) } == [true, true, true, true])
    // the lead is not in the file: its row shows what it would take and there is no entry for the engine to write into
    let off = try rows(config(skills: #"{"lead": {"review": "global-lead"}}"#, lead: nil))
    #expect(off.map { $0.editsSkills(engineAnnounces: true) } == [true, true, false])
    #expect(try #require(off.first { $0.slot == .lead }).resolvedStages(bundle: english.bundle, locale: english.locale).first?.skill == StageSkill(name: "global-lead", origin: .global))
    // an older engine edits nothing; the reviewer being added edits them too, in its draft, and they go once the engine has written it
    #expect(try rows(config(extras: extra)).contains { $0.editsSkills(engineAnnounces: false) } == false)
    #expect(RoleRow(slot: .draft, name: nil, type: nil, what: "", fields: RoleFields(), identity: .unset, providerMissing: false, steps: [], off: false).editsSkills(engineAnnounces: true))
}

@Test func aValueThatIsNotATextIsNotANameAndFallsThrough() throws {
    #expect(try stages(config(skills: #"{"ship": 3, "review": {"review": ["x"]}}"#), .author) == solve("ship", "code-resolve"))
    #expect(try stages(config(skills: #"{"review": {"review": {"a": 1}}}"#), .reviewer) == solve("code-review", "code-post"))
}

@Test func theRowThatDidNotReadTheFileShowsSolvesAndEachSkillIsSpelledForTheHarness() throws {
    let row = RoleRow(slot: .draft, name: nil, type: nil, what: "", fields: RoleFields(), identity: .unset, providerMissing: false, steps: [], off: false)
    #expect(row.resolvedStages(bundle: english.bundle, locale: english.locale).map(\.skill) == solve("code-review", "code-post"))
    let json = config(reviewer: #""skills": {"review": {"review": "my-review", "publish": null}}"#)
    let page = try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale))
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

@Test func theSkillOfAStageIsSaidInSpanishWithItsOrigin() throws {
    let json = config(skills: #"{"fix": "mi-fix"}"#, reviewer: #""skills": {"review": {"publish": null}}"#)
    let page = try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: spanish.bundle, locale: spanish.locale))
    let author = try #require(page.rows.first { $0.slot == .author }).resolvedStages(bundle: spanish.bundle, locale: spanish.locale)
    #expect(author[1].spoken(bundle: spanish.bundle, locale: spanish.locale) == "mi-fix, Skills globales")
    #expect(author[1].note(icon: "codex", bundle: spanish.bundle, locale: spanish.locale) == "Se ejecuta como $mi-fix")
    let reviewer = try #require(page.rows.first { $0.slot == .reviewer }).resolvedStages(bundle: spanish.bundle, locale: spanish.locale)
    #expect(reviewer[1].shown(bundle: spanish.bundle, locale: spanish.locale) == "Ninguno")
    #expect(reviewer[1].note(icon: nil, bundle: spanish.bundle, locale: spanish.locale) == "La skill de revisión publica por sí misma")
}

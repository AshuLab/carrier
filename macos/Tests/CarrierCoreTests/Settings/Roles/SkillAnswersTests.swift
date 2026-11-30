import Foundation
import Testing

@testable import CarrierCore

// Whether a skill a role runs is installed, taken from the doctor's checks: one answer for a role and skill, the worst of the watched repos
// (`skillAnswer`), over checks built by hand and over the contract fixture the doctor test writes.

private func check(_ repo: String, _ role: String, _ skill: String, _ status: DoctorCheck.Status, code: String? = nil) -> DoctorCheck {
    DoctorCheck(
        name: "\(repo) \(role) can use the skill \(skill)", status: status, detail: code == nil ? nil : "words", repo: repo, profiles: ["p"], role: role, skill: skill,
        detailCode: code, detailParams: code == nil ? nil : [:]
    )
}

private let missing = "doctor.skillNotFound", missingDefault = "doctor.skillNotFoundDefault", unreadable = "doctor.skillUnreadable"

private func answer(_ checks: [DoctorCheck], _ role: RoleSlot = .reviewer, _ skill: String = "my-review") -> SkillAnswer {
    skillAnswer(.checks(checks), role: role, skill: skill)
}

@Test func foundInEveryRepoReadsAsFound() {
    #expect(answer([check("a/x", "reviewer", "my-review", .ok), check("a/y", "reviewer", "my-review", .ok)]) == .found)
}

@Test func notFoundInAnyRepoReadsAsNotFoundWhateverTheOthersSay() {
    let others: [DoctorCheck] = [check("a/x", "reviewer", "my-review", .ok), check("a/y", "reviewer", "my-review", .warn, code: unreadable)]
    #expect(answer(others + [check("a/z", "reviewer", "my-review", .fail, code: missing)]) == .notFound(note: false))
    #expect(answer([check("a/z", "reviewer", "my-review", .fail, code: missing)] + others) == .notFound(note: false))
}

@Test func cannotTellInAnyRepoReadsAsCannotTellWhenNoneIsNotFound() {
    #expect(answer([check("a/x", "reviewer", "my-review", .ok), check("a/y", "reviewer", "my-review", .warn, code: unreadable)]) == .cannotTell)
}

@Test func aSolveDefaultThatIsNotFoundIsANoteAndNeverAnError() {
    let found = [check("a/x", "reviewer", "code-post", .warn, code: missingDefault), check("a/y", "reviewer", "code-post", .ok)]
    #expect(answer(found, .reviewer, "code-post") == .notFound(note: true))
    #expect(answer(found, .reviewer, "code-post").mark == .warn)
    // not found as an error in one repo wins over the note of another (a repo's override can name it)
    #expect(answer(found + [check("a/z", "reviewer", "code-post", .fail, code: missing)], .reviewer, "code-post") == .notFound(note: false))
}

@Test func theAnswerIsOfTheRoleAndSkillAskedAndNoOther() {
    let checks = [check("a/x", "reviewer", "my-review", .fail, code: missing), check("a/x", "author", "ship", .ok), check("a/x", "usabilidad", "ship", .warn, code: unreadable)]
    #expect(answer(checks, .author, "ship") == .found)
    #expect(answer(checks, .extra(key: "usabilidad"), "ship") == .cannotTell)
    #expect(answer(checks, .reviewer, "my-review") == .notFound(note: false))
    #expect(answer(checks, .lead, "my-review") == .notChecked)
    #expect(answer(checks, .reviewer, "another") == .notChecked)
}

@Test func theLeadIsNamedLeadByTheDoctorAndAnExtraReviewerByItsKey() {
    let checks = [check("a/x", "lead", "lead-review", .ok), check("a/x", "ux", "ux-review", .fail, code: missing)]
    #expect(answer(checks, .lead, "lead-review") == .found)
    #expect(answer(checks, .extra(key: "ux"), "ux-review") == .notFound(note: false))
}

@Test func whileTheDoctorRunsOrCannotAnswerNothingIsShownAsFailed() {
    for state in [DoctorState.idle, .running] { #expect(skillAnswer(state, role: .reviewer, skill: "x") == .checking) }
    for state in [DoctorState.unknown("no carrier"), .refused("Invalid config")] { #expect(skillAnswer(state, role: .reviewer, skill: "x") == .unavailable) }
    for answer in [SkillAnswer.checking, .unavailable, .notChecked] { #expect(answer.mark == .waiting) }
}

@Test func theWordsSayTheGlobalInstallInEnglishAndSpanish() {
    let all: [SkillAnswer] = [.checking, .unavailable, .notChecked, .found, .notFound(note: false), .notFound(note: true), .cannotTell]
    for answer in all {
        let en = answer.text(bundle: english.bundle, locale: english.locale)
        #expect(en.isEmpty == false)
        if answer != .notChecked { #expect(en.contains("global install")) }
    }
    let es = all.map { $0.text(bundle: spanish.bundle, locale: spanish.locale) }
    #expect(Set(es).count == all.count)
    #expect(es.filter { $0.contains("instalación global") }.count == all.count - 1)
    #expect(SkillAnswer.notFound(note: true).text(bundle: english.bundle, locale: english.locale).contains("Solve's default"))
}

@Test func theGoldenDoctorOutputGivesEachFixtureRoleItsAnswer() throws {
    let path = testPaths().fixtures.appendingPathComponent("doctor.json")
    let doctor = doctorState(from: ProcessOutcome(exitCode: 1, stdout: String(decoding: try Data(contentsOf: path), as: UTF8.self)))
    #expect(skillAnswer(doctor, role: .author, skill: "ship") == .found)
    #expect(skillAnswer(doctor, role: .author, skill: "my-fix") == .notFound(note: false))
    #expect(skillAnswer(doctor, role: .reviewer, skill: "my-review") == .cannotTell)
    #expect(skillAnswer(doctor, role: .reviewer, skill: "code-post") == .notFound(note: true))
    #expect(skillAnswer(doctor, role: .lead, skill: "lead-review") == .found)
    #expect(skillAnswer(doctor, role: .extra(key: "usabilidad"), skill: "ux-review") == .found)
}

@Test func aRoleThatIsNotInTheFileHasNoAnswerAndNeitherDoesAPublishSkillThatIsNone() throws {
    let json = #"{"profiles": {"a": {"kind": "gh"}}, "agents": {"author": {"profile": "a", "provider": "claude", "model": "m"}, "reviewer": {"profile": "a", "provider": "claude", "model": "m"}}}"#
    let page = try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale))
    let lead = try #require(page.rows.first { $0.slot == .lead })
    let reviewer = try #require(page.rows.first { $0.slot == .reviewer })
    let doctor = DoctorState.checks([check("a/x", "reviewer", "code-review", .ok)])
    #expect(lead.skillAnswer(for: lead.resolvedStages()[0], doctor: doctor) == nil)
    #expect(reviewer.skillAnswer(for: reviewer.resolvedStages()[0], doctor: doctor) == .found)
    let none = ResolvedStage(stage: reviewer.resolvedStages()[1].stage, skill: StageSkill(name: nil, origin: .role))
    #expect(reviewer.skillAnswer(for: none, doctor: doctor) == nil)
}

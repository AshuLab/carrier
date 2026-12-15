import Foundation
import Testing

@testable import CarrierCore

// Whether the harness finds a skill a role runs, taken from the account's skill list: found, cannot tell, checking, and an approximate list that never says missing (`skillAnswer`), the sentence for a named skill that is missing
// (`RoleRow.missingSkills`) and the words of each. The view (the dot and the sentence above the group) is looked at, not tested.

private func skill(_ name: String, _ origin: ListedSkill.Origin = .own, on: Bool = true) -> ListedSkill { ListedSkill(name: name, description: "", origin: origin, on: on) }

private func list(_ skills: [ListedSkill], approximate: Bool = false, harness: String = "claude") -> SkillListState {
    .read(SkillListReply(harness: harness, account: "work", skills: skills, approximate: approximate, at: 0))
}

private let account = list([skill("solve:ship", .solve), skill("team-lint"), skill("superpowers:brainstorming", .plugin), skill("old-notes", on: false)])

@Test func aSkillTheListHoldsIsFound() {
    #expect(skillAnswer(account, skill: "team-lint") == .found(harness: "Claude Code"))
    #expect(skillAnswer(account, skill: "solve:ship") == .found(harness: "Claude Code"))
}

@Test func aSkillTheListHoldsAndHasTurnedOffIsOffAndOneThatIsOnWins() {
    #expect(skillAnswer(account, skill: "old-notes") == .off(harness: "Claude Code"))
    let both = list([skill("notes", on: false), skill("tools:notes", .plugin)])
    #expect(skillAnswer(both, skill: "notes") == .found(harness: "Claude Code"))
}

@Test func aSkillTheListDoesNotHoldIsMissingAndASolveDefaultSaysItRunsAnyway() {
    #expect(skillAnswer(account, skill: "my-review") == .missing(harness: "Claude Code", solveDefault: false))
    #expect(skillAnswer(account, skill: "code-post", solveDefault: true) == .missing(harness: "Claude Code", solveDefault: true))
}

@Test func theDotIsGreenForFoundOrangeOnlyForANamedMissingSkillAndGreyOtherwise() {
    #expect(SkillAnswer.found(harness: "h").dot == .green)
    #expect(SkillAnswer.missing(harness: "h", solveDefault: false).dot == .orange)
    #expect(SkillAnswer.missing(harness: "h", solveDefault: true).dot == .grey)
    for quiet in [SkillAnswer.off(harness: "h"), .approximate, .unreadable] { #expect(quiet.dot == .grey) }
    #expect(SkillAnswer.checking.dot == .reading)
}

@Test func theWordsSayWhyInEnglishAndSpanish() {
    let all: [SkillAnswer] = [
        .checking, .found(harness: "Codex"), .off(harness: "Codex"), .approximate, .unreadable, .missing(harness: "Codex", solveDefault: false), .missing(harness: "Codex", solveDefault: true),
    ]
    let en = all.map { $0.text(bundle: english.bundle, locale: english.locale) }
    #expect(Set(en).count == all.count)
    #expect(en[1] == "Codex lists this skill." && en[2] == "Codex lists this skill, but it is turned off." && en[5] == "Codex does not list this skill.")
    #expect(en[6].contains("Solve’s default") && en[3].contains("cannot tell") && en[0] == "Reading the skill list…")
    let es = all.map { $0.text(bundle: spanish.bundle, locale: spanish.locale) }
    #expect(Set(es).count == all.count)
    #expect(es[1] == "Codex lista esta skill." && es.allSatisfy { $0.isEmpty == false })
}

private let config = #"{"profiles": {"a": {"kind": "gh"}}, "agents": {"author": {"profile": "a", "provider": "claude", "model": "m", "skills": {"ship": "my-ship"}}, "reviewer": {"profile": "a", "provider": "claude", "model": "m", "skills": {"review": {"review": "my-review", "publish": null}}}}, "skills": {"fix": "my-fix"}}"#

private func row(_ slot: RoleSlot, _ json: String = config) throws -> RoleRow {
    let page = try rolesPage(config: settings(json), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)
    return try #require(page.rows.first { $0.slot == slot })
}

@Test func aNamedSkillThatIsMissingOnAListThatIsNotApproximateIsSaidOnceAndASolveDefaultNever() throws {
    let author = try row(.author)
    #expect(author.missingSkills(list: list([skill("team-lint")])).map(\.name) == ["my-ship", "my-fix"])
    #expect(author.missingSkills(list: list([skill("team-lint")])).map(\.stage) == [.ship, .fix])
    #expect(author.missingSkills(list: list([skill("my-ship")])).map(\.name) == ["my-fix"])
    #expect(author.missingSkills(list: list([skill("my-ship"), skill("my-fix")])).map(\.name) == [])
    // the Reviewer's review skill is its own and its publish skill is none: only the first can be said
    let reviewer = try row(.reviewer)
    #expect(reviewer.missingSkills(list: list([skill("team-lint")])).map(\.name) == ["my-review"])
    // Solve's defaults are not named by the person: a role that names nothing says nothing, whatever the list holds
    let plain = #"{"profiles": {"a": {"kind": "gh"}}, "agents": {"author": {"profile": "a", "provider": "claude", "model": "m"}, "reviewer": {"profile": "a", "provider": "claude", "model": "m"}}}"#
    #expect(try row(.author, plain).missingSkills(list: list([])).map(\.name) == [])
}

@Test func noSentenceForAnApproximateListAListBeingReadOrOneThatCouldNotBeRead() throws {
    let author = try row(.author)
    for state in [list([], approximate: true), .reading, .failed, nil] as [SkillListState?] { #expect(author.missingSkills(list: state).map(\.name) == []) }
}

@Test func theSentenceNamesTheSkillAndSaysEpicsStopWithSkillMissingUntilItExists() {
    #expect(skillMissingSentence("my-fix", bundle: english.bundle, locale: english.locale) == "“my-fix” is chosen for this stage, but this account has no skill with that name. Until you create it or choose another, epics stop with “skill missing”.")
    #expect(skillMissingSentence("my-fix", bundle: spanish.bundle, locale: spanish.locale).contains("“falta un skill”"))
}

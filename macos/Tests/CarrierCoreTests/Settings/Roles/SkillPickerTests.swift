import Foundation
import Testing

@testable import CarrierCore

// The menu the Skills group's picker draws for a stage and what each row writes (`SkillPickerMenu`, over the account's skill list): the groups by origin, the filter, the skills that are off, Solve's default, none and a typed name. The view is looked at, not tested.
// What a written name does to the file is the engine's (`RoleSkillsEditTests` sends it through the fixture engine); here only what is written.

private let fixtures = testPaths().fixtures

private func skill(_ name: String, _ origin: ListedSkill.Origin = .own, _ description: String = "", on: Bool = true) -> ListedSkill {
    ListedSkill(name: name, description: description, origin: origin, on: on)
}

private func list(_ skills: [ListedSkill], approximate: Bool = false) -> SkillListState {
    .read(SkillListReply(harness: "claude", account: "work", skills: skills, approximate: approximate, at: 0))
}

private let account = list([
    skill("team-lint", .own, "The team's lint routine."),
    skill("solve:ship", .solve, "Carry a ticket to done."),
    skill("solve:code-post", .solve, "Publish the review."),
    skill("code-post", .own, "Mine, with Solve's bare name."),
    skill("superpowers:brainstorming", .plugin, "Explore the intent first."),
    skill("weekly-report", .claudeAI, "Draft the weekly report."),
    skill("old-notes", .own, "Turned off here.", on: false),
    skill("Alpha", .own, "Sorted with the rest."),
])

/// The Author's fix stage and the Reviewer's publish stage (Solve's `code-resolve` and `code-post`), running `name` or, with nil, none.
private func stage(_ solve: String, running name: String?, _ origin: SkillOrigin = .role, title: String = "Stage") -> ResolvedStage {
    ResolvedStage(stage: RoleStage(title: title, detail: "", skill: solve), skill: StageSkill(name: name, origin: origin))
}

private func menu(_ state: SkillListState?, _ stage: ResolvedStage = stage("ship", running: "team-lint"), _ which: SkillStage = .ship, query: String = "", canCreate: Bool = false) -> SkillPickerMenu {
    SkillPickerMenu(list: state, stage: stage, which: which, query: query, canCreate: canCreate, bundle: english.bundle, locale: english.locale)
}

private func rows(_ menu: SkillPickerMenu) -> [SkillPickerMenu.Row] { menu.sections.flatMap(\.rows) }

@Test func theSkillsAreGroupedByWhereTheyComeFromInTheOrderSolvesOwnPluginsAndClaudeAIEachByName() throws {
    let menu = menu(account)
    #expect(menu.sections.compactMap(\.title) == ["Solve's", "Your own", "Plugins", "claude.ai"])
    #expect(menu.sections.first { $0.title == "Solve's" }?.rows.map(\.title) == ["solve:code-post", "solve:ship"])
    // names are sorted as a person reads them: Alpha before code-post and team-lint
    #expect(menu.sections.first { $0.title == "Your own" }?.rows.map(\.title) == ["Alpha", "code-post", "old-notes", "team-lint"])
    #expect(menu.sections.first { $0.title == "Plugins" }?.rows.map(\.title) == ["superpowers:brainstorming"])
    #expect(menu.count == "8 skills")
    #expect(menu.note == nil)
}

@Test func aSkillThatIsOffIsListedAndCannotBeChosen() throws {
    let menu = menu(account)
    let off = try #require(rows(menu).first { $0.title == "old-notes" })
    #expect(off.on == false)
    #expect(menu.choosable.contains { $0.title == "old-notes" } == false)
    #expect(menu.choosable.contains { $0.title == "team-lint" })
    #expect(off.spoken(bundle: english.bundle, locale: english.locale) == "old-notes, Your own, off. Turned off here.")
    #expect(try #require(rows(menu).first { $0.title == "team-lint" }).spoken(bundle: english.bundle, locale: english.locale) == "team-lint, Your own. The team's lint routine.")
}

@Test func theFilterNarrowsByNameAndByDescriptionWithoutCaringAboutCase() throws {
    #expect(rows(menu(account, query: "LINT")).filter { $0.kind == .skill }.map(\.title) == ["team-lint"])
    // "bare" is in the description of code-post only
    #expect(rows(menu(account, query: "bare")).filter { $0.kind == .skill }.map(\.title) == ["code-post"])
    let some = menu(account, query: "solve:")
    #expect(some.count == "2 of 8 skills")
    #expect(some.sections.compactMap(\.title) == ["Solve's"])
    // a leading / or $ is not part of what is looked for, as a typed name drops it
    #expect(rows(menu(account, query: "/team")).filter { $0.kind == .skill }.map(\.title) == ["team-lint"])
    #expect(rows(menu(account, query: "  ")).count == rows(menu(account)).count)
}

@Test func aSkillIsWrittenWithItsFullNameAsTheListGivesIt() throws {
    let menu = menu(account)
    #expect(try #require(rows(menu).first { $0.title == "superpowers:brainstorming" }).writes == "superpowers:brainstorming")
    #expect(try #require(rows(menu).first { $0.title == "weekly-report" }).writes == "weekly-report")
    #expect(try #require(rows(menu).first { $0.title == "team-lint" }).writes == "team-lint")
}

@Test func theSkillThatIsSolvesDefaultForTheStageAndTheDefaultRowWriteTheDefaultSoTheEngineClearsTheEntry() throws {
    // the publish stage of a reviewer: Solve's is code-post, listed as solve:code-post and, as the person's own, bare
    let menu = menu(account, stage("code-post", running: "team-lint"), .publish)
    let all = rows(menu)
    #expect(all.first { $0.kind == .solveDefault }?.writes == "code-post")
    #expect(all.first { $0.title == "solve:code-post" }?.writes == "code-post")
    #expect(all.first { $0.title == "code-post" }?.writes == "code-post")
    // another stage's default is a skill like any other here
    #expect(all.first { $0.title == "solve:ship" }?.writes == "solve:ship")
    #expect(all.first { $0.kind == .solveDefault }?.title == "Solve's default (code-post)")
}

@Test func noneIsOfferedOnAPublishStageAndWritesNone() throws {
    let publish = rows(menu(account, stage("code-post", running: "team-lint"), .publish))
    #expect(publish.first { $0.kind == .none }?.writes == "none")
    #expect(rows(menu(account, stage("code-resolve", running: "team-lint"), .fix)).contains { $0.kind == .none } == false)
    #expect(rows(menu(account, stage("code-review", running: "team-lint"), .review)).contains { $0.kind == .none } == false)
}

@Test func theRowOfWhatTheStageRunsNowIsTheChosenOne() throws {
    // a skill of its own
    let own = rows(menu(account, stage("code-post", running: "team-lint"), .publish))
    #expect(own.filter(\.chosen).map(\.title) == ["team-lint"])
    // Solve's default: the default row and the skills that are it
    let solve = rows(menu(account, stage("code-post", running: "code-post", .solve), .publish))
    #expect(Set(solve.filter(\.chosen).map(\.title)) == ["Solve's default (code-post)", "solve:code-post", "code-post"])
    // a publish skill that is none
    let none = rows(menu(account, stage("code-post", running: nil), .publish))
    #expect(none.filter(\.chosen).map(\.kind) == [.none])
    // a name the list does not hold ticks nothing
    #expect(rows(menu(account, stage("code-post", running: "not-listed"), .publish)).contains(where: \.chosen) == false)
}

@Test func aTypedNameThatIsNotOnTheListIsOfferedAndWrittenByTheRuleOfToday() throws {
    let typed = menu(account, query: "my-new-skill")
    let use = try #require(rows(typed).first { $0.kind == .use })
    #expect(use.title == "Use “my-new-skill”")
    #expect(use.writes == "my-new-skill")
    // it comes last, after any skill the text also leads to
    #expect(rows(typed).last?.kind == .use)
    // a leading / or $ is dropped, from the name shown and the one written
    #expect(rows(menu(account, query: "/my-new-skill")).first { $0.kind == .use }?.writes == "my-new-skill")
    #expect(rows(menu(account, query: "$my-new-skill")).first { $0.kind == .use }?.title == "Use “my-new-skill”")
    // a name that is on the list is the row, not a second way to write it; neither is nothing typed
    #expect(rows(menu(account, query: "team-lint")).contains { $0.kind == .use } == false)
    #expect(rows(menu(account, query: "/team-lint")).contains { $0.kind == .use } == false)
    #expect(rows(menu(account)).contains { $0.kind == .use } == false)
    // a skill that is off is on the list: its name is not offered again
    #expect(rows(menu(account, query: "old-notes")).contains { $0.kind == .use } == false)
    // none on a publish stage is its own row
    let publish = rows(menu(account, stage("code-post", running: "team-lint"), .publish, query: "none"))
    #expect(publish.map(\.kind) == [.none])
    #expect(rows(menu(account, query: "none")).last?.kind == .use)
}

@Test func theHighlightStartsOnTheSkillOrTheTypedNameTheFilterLeadsToAndElseOnTheFirstRow() throws {
    #expect(menu(account, stage("code-post", running: "x"), .publish).firstMatch?.kind == .solveDefault)
    #expect(menu(account, stage("code-post", running: "x"), .publish, query: "brain").firstMatch?.title == "superpowers:brainstorming")
    #expect(menu(account, query: "nothing-like-it").firstMatch?.kind == .use)
    // a skill that is off is never where the keyboard lands
    #expect(menu(account, query: "old-notes").firstMatch == nil)
}

@Test func aListThatIsReadingFailedOrEmptyHasAWordAndStillOffersTheWaysThatNeedNoList() throws {
    let publish = stage("code-post", running: "team-lint")
    #expect(menu(.reading, publish, .publish).note == "Reading the skill list…")
    // the reviewer being added has no list: the filter asks for a name, the menu says when the list comes, and a typed name is not "not on the list"
    #expect(menu(nil, publish, .publish).note == "The list of the account is read once the reviewer is added." && menu(nil, publish, .publish).choosable.map(\.kind) == [.solveDefault, .none])
    #expect(menu(nil, publish, .publish).filterPrompt == "Type a skill name" && menu(.reading, publish, .publish).filterPrompt == "Filter by name or description")
    let typed = menu(nil, publish, .publish, query: "my-post")
    #expect(try #require(typed.choosable.first { $0.kind == .use }).detail == "It is written as you typed it")
    #expect(try #require(menu(list([]), publish, .publish, query: "my-post").choosable.first { $0.kind == .use }).detail == "Not on the list. It is written as you typed it")
    #expect(menu(.needsNewerHost, publish, .publish).note?.contains("older than this app") == true)
    #expect(menu(.failed, publish, .publish).note == "The skill list could not be read. You can still type a name.")
    #expect(menu(list([]), publish, .publish).note == "This account has no skills.")
    for state in [SkillListState.reading, .failed, list([])] {
        let shown = menu(state, publish, .publish)
        #expect(shown.count == nil)
        #expect(shown.choosable.map(\.kind) == [.solveDefault, .none])
    }
    // a typed name can still be used while the list is not there
    #expect(rows(menu(.failed, publish, .publish, query: "mine")).last?.writes == "mine")
}

@Test func anApproximateListIsPickedFromLikeAnyOther() throws {
    let approximate = menu(list([skill("ship"), skill("notes")], approximate: true))
    #expect(approximate.count == "2 skills")
    #expect(approximate.note == nil)
}

@Test func theCountAndTheGroupsAreInSpanishToo() throws {
    let shown = SkillPickerMenu(list: account, stage: stage("ship", running: "team-lint"), which: .ship, query: "solve:", bundle: spanish.bundle, locale: spanish.locale)
    #expect(shown.count == "2 de 8 skills")
    #expect(shown.sections.compactMap(\.title) == ["De Solve"])
    #expect(SkillPickerMenu(list: list([skill("one")]), stage: stage("ship", running: "x"), which: .ship, query: "", bundle: spanish.bundle, locale: spanish.locale).count == "1 skill")
    let off = try #require(rows(SkillPickerMenu(list: account, stage: stage("ship", running: "x"), which: .ship, query: "old", bundle: spanish.bundle, locale: spanish.locale)).first { $0.title == "old-notes" })
    #expect(off.spoken(bundle: spanish.bundle, locale: spanish.locale) == "old-notes, Propias, desactivada. Turned off here.")
}

@Test func theMenuOfAnApproximateListSaysSoAndOnlyThatOne() {
    let folders = menu(list([skill("team-lint")], approximate: true))
    #expect(folders.approximate == "Claude Code did not answer, so this list was read from folders and may not have every skill. Nothing on it says a skill is missing.")
    #expect(menu(account).approximate == nil)
    for state in [SkillListState.reading, .failed] { #expect(menu(state).approximate == nil) }
}

@Test func anEngineThatCanCreateAddsNewSkillAndForATypedNameThatIsNotOnTheListCreateIt() throws {
    let plain = menu(account)
    #expect(rows(plain).contains { $0.kind == .new || $0.kind == .create } == false)

    let open = menu(account, canCreate: true)
    let last = try #require(rows(open).last)
    #expect(last.kind == .new && last.title == "New skill" && last.writes == "" && last.on)
    #expect(rows(open).filter { $0.kind == .create }.isEmpty)

    let typed = menu(account, query: "my-new-skill", canCreate: true)
    #expect(rows(typed).map(\.kind) == [.use, .create, .new])
    let create = rows(typed)[1]
    #expect(create.title == "Create “my-new-skill”" && create.writes == "my-new-skill" && create.id == "create")
    // the first match is still the typed name, written as a typed name is
    #expect(typed.firstMatch?.kind == .use)
    #expect(typed.choosable.map(\.kind).contains(.create) && typed.choosable.contains { $0.kind == .new })
}

@Test func aTypedNameThatCannotBeASkillMadeHereOnlyOffersUseAndNameOnTheListIsNotCreatedAgain() {
    // a plugin's name has a colon, which a skill of the person's does not take
    #expect(rows(menu(account, query: "my:skill", canCreate: true)).map(\.kind) == [.use, .new])
    #expect(rows(menu(account, query: "bad name", canCreate: true)).map(\.kind) == [.use, .new])
    // a name the list holds is a skill to choose, not one to create
    #expect(rows(menu(account, query: "team-lint", canCreate: true)).map(\.kind).contains(.create) == false)
    // a filter that leads nowhere still offers the way to a new skill
    #expect(rows(menu(account, query: "zzz-nothing", canCreate: true)).map(\.kind) == [.use, .create, .new])
}

@MainActor @Test func withTheEngineStoppedThePickerIsDrawnFromTheHostsListWithTheDotOfEachSkillAndWriteASkill() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    // the Reviewer's list has a skill that is off: its dot is off and it cannot be chosen
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let fetched = try #require(try await SkillLists.hostFetch { host }(.reviewer, false))
    let picker = menu(.read(fetched), stage("code-review", running: "my-review"), .review, canCreate: true)
    let all = rows(picker)
    #expect(all.contains { $0.title == "ship" && $0.on })
    #expect(try #require(all.first { $0.title == "my-review" }).on == false)
    #expect(picker.choosable.contains { $0.title == "my-review" } == false)
    // "Write a skill" is offered last, since the host can create one
    #expect(try #require(all.last).kind == .new)
    #expect(server.sessionsRequests["listSkills"] == 1 && server.engineRequests.isEmpty)
}

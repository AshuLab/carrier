import Foundation
import Testing

@testable import CarrierCore

// The sheet that creates a skill for a stage (`NewSkillSheet`, ADR 0066): the check of the name, which refuses a name followed by a newline as the engine does, the steps, the hints, what Create and use sends and what it does with each answer.
// The host's own request is tested in src/sessions/skill-create.test.ts and its reply is the golden `reply-skill-created.json`. The view is looked at, not tested.

private let fixtures = testPaths().fixtures

private func replies() throws -> [String: SkillCreatedReply] {
    try JSONDecoder().decode([String: SkillCreatedReply].self, from: Data(contentsOf: fixtures.appendingPathComponent("reply-skill-created.json")))
}

private func listed(_ names: [String], approximate: Bool = false) -> SkillListState {
    .read(SkillListReply(harness: "claude", account: "work", skills: names.map { ListedSkill(name: $0, description: "", origin: .own, on: true) }, approximate: approximate, at: 0))
}

// the reply

@Test func theTwoGoldenRepliesDecode() throws {
    let all = try replies()
    #expect(all.keys.sorted() == ["all", "oneFailed"])
    let made = try #require(all["all"])
    #expect(made.name == "my-ship" && made.path.hasSuffix("/.agents/skills/my-ship") && made.links.count == 3)
    #expect(made.links.map(\.harness) == ["claude", "claude", "agy"] && made.links.allSatisfy { $0.linked && $0.error == nil })
    let failed = try #require(all["oneFailed"]).links.filter { $0.linked == false }
    #expect(failed.count == 1 && failed[0].error == "EACCES" && failed[0].path.hasSuffix("/accounts/work/skills/my-ship"))
}

@Test func theRequestCarriesTheThreeTextsAndIsOnlySentWithTheCapability() throws {
    let golden = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixtures.appendingPathComponent("reply-skill-created.json"))) as? [String: Any])
    let all = String(decoding: try JSONSerialization.data(withJSONObject: try #require(golden["all"])), as: UTF8.self)
    let engine = FixtureEngine(capabilities: ["skillCreate"], replies: ["createSkill": all])
    defer { engine.stop() }
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    #expect(try client.createSkill(name: "my-ship", description: "Line \"one\"", instructions: "1. Do it.\n2. /home/x") == (try replies()["all"]))
    let sent = try #require(engine.requests.first)
    #expect(sent["cmd"] as? String == "createSkill" && sent["name"] as? String == "my-ship" && sent["description"] as? String == "Line \"one\"" && sent["instructions"] as? String == "1. Do it.\n2. /home/x")

    let older = FixtureEngine(capabilities: ["skills", "skillList"])
    defer { older.stop() }
    let old = try #require(ControlClient.connect(path: older.path))
    _ = try old.hello()
    #expect(try old.createSkill(name: "x", description: "y", instructions: "z") == nil)
    #expect(older.requests.isEmpty)
}

@Test func theFixtureHostAnswersEachStateTheSheetShows() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = try #require(ControlClient.connect(path: server.sessionsSocketPath))
    #expect(try client.hello().capabilities.contains(.skillCreate))
    let made = try #require(try client.createSkill(name: "weekly-notes", description: "d", instructions: "i"))
    #expect(made.name == "weekly-notes" && made.path.hasSuffix("/weekly-notes") && made.links.allSatisfy(\.linked))
    // what it wrote is on the lists it answers from then on
    #expect(try #require(try client.listSkills(role: .author, fresh: true)).skills.contains { $0.name == "weekly-notes" && $0.origin == .own })
    // a name taken now is refused with the engine's kind and its path, and nothing else is written
    func refusal(_ name: String, _ description: String = "d", _ instructions: String = "i") throws -> Refusal {
        do { _ = try client.createSkill(name: name, description: description, instructions: instructions); Issue.record("\(name) should be refused") } catch ControlError.remote(let refusal) { return refusal }
        throw ControlError.badLine
    }
    let taken = try refusal("weekly-notes")
    #expect(taken.code == "config.problem" && taken.params["problem"] == "exists" && taken.params["path"] == "/Users/demo/.agents/skills/weekly-notes")
    #expect(try refusal("legacy-notes").params["problem"] == "exists")
    #expect(try refusal("a/b").params == ["path": "name", "problem": "invalidName"])
    #expect(try refusal("a\n").params["problem"] == "invalidName")
    #expect(try refusal("ok", "two\nlines").params == ["path": "description", "problem": "invalid"])
    #expect(try refusal("ok", "d", "  ").params == ["path": "instructions", "problem": "empty"])
    // a link that fails keeps the skill and leaves it off the account's list
    let partly = try #require(try client.createSkill(name: "my-fix-readonly", description: "d", instructions: "i"))
    #expect(partly.links.filter { $0.linked == false }.count == 1)
    #expect(try #require(try client.listSkills(role: .author, fresh: true)).skills.contains { $0.name == "my-fix-readonly" } == false)

    let older = try FixtureServer(fixtures: fixtures.path, announcesSkillList: false)
    defer { older.stop() }
    let old = try #require(ControlClient.connect(path: older.sessionsSocketPath))
    #expect(try old.hello().capabilities.contains(.skillCreate) == false)
    #expect(try old.createSkill(name: "x", description: "y", instructions: "z") == nil)
    old.close()
    // the app's request tells the person to restart the host, and sends it nothing
    do {
        _ = try await NewSkillSheet.socketCreate(socketPath: { older.sessionsSocketPath })("x", "y", "z")
        Issue.record("an older host should be refused")
    } catch ControlError.remote(let refusal) {
        #expect(refusal.code == Refusal.configNeedsNewerHost.code)
    }
    #expect(older.sessionsRequests["createSkill"] == nil)
}

@MainActor @Test func withTheEngineStoppedTheHostCreatesTheSkillAndItIsOnTheListItAnswersFromThen() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let create = NewSkillSheet.socketCreate(socketPath: { server.sessionsSocketPath })
    let made = try #require(try await create("weekly-notes", "d", "i"))
    #expect(made.name == "weekly-notes" && made.links.allSatisfy(\.linked))
    let list = try #require(try await SkillLists.socketFetch(socketPath: { server.sessionsSocketPath })(.author, true))
    #expect(list.skills.contains { $0.name == "weekly-notes" && $0.origin == .own })
    #expect(server.sessionsRequests["createSkill"] == 1 && server.engineRequests.isEmpty)
}

// the words of what the engine refuses

@Test(arguments: [(english, "The skill name is not valid: use 1 to 64 letters, digits, “_”, “.” or “-”, starting with a letter or a digit."), (spanish, "El nombre de la skill no es válido: usa de 1 a 64 letras, dígitos, «_», «.» o «-», empezando con una letra o un dígito.")])
func theEnginesRefusalsOfASkillAreToldInWordsWithThePath(language: (bundle: Bundle, locale: Locale), invalidName: String) {
    func shown(_ path: String, _ problem: String) -> String {
        Refusal(code: "config.problem", params: ["path": .string(path), "problem": .string(problem)], text: "engine words").shown(bundle: language.bundle, locale: language.locale)
    }
    #expect(shown("name", "invalidName") == invalidName)
    for (path, problem) in [("/Users/diego/.agents/skills/x", "exists"), ("/Users/diego/.agents/skills/x", "notWritten"), ("description", "invalid"), ("instructions", "empty")] {
        let words = shown(path, problem)
        #expect(words.contains(path) && words != "engine words")
    }
    #expect(shown("x", "somethingNew").contains("x"))
}

// the check of the name

@Test(arguments: ["a", "A", "0", "my-ship", "my_skill", "my.skill", "a-b_c.d", "x9", String(repeating: "a", count: 64)])
func aNameOfLettersDigitsUnderscoresDotsAndDashesThatStartsWithALetterOrDigitIsValid(name: String) {
    #expect(skillNameProblem(name) == nil)
}

@Test(arguments: [
    ("", SkillNameProblem.empty), (".", .badStart), ("..", .badStart), (".hidden", .badStart), ("-x", .badStart), ("_x", .badStart), ("/x", .badStart), ("$x", .badStart), (" x", .badStart), ("ñ", .badStart),
    ("a/b", .badCharacters), ("a:b", .badCharacters), ("solve:ship", .badCharacters), ("a b", .badCharacters), ("a$", .badCharacters), ("é-é", .badStart), ("aé", .badCharacters),
    (String(repeating: "a", count: 65), .tooLong),
])
func aNameTheEngineRefusesIsRefusedWithTheReason(name: String, problem: SkillNameProblem) {
    #expect(skillNameProblem(name) == problem)
}

/// What Swift's `$` does, which the check must not: `a\n` matches `^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$` there, and the engine (JavaScript's `$`, which only matches at the very end) refuses it.
@Test(arguments: ["a\n", "my-ship\n", "a\r\n", "a\n\n", "a\nb", "\na", "a\u{2028}", "a\u{85}"])
func aNameFollowedByANewlineIsRefusedAsTheEngineRefusesIt(name: String) {
    #expect(skillNameProblem(name) != nil && skillNameProblem(name) != .empty)
}

@Test func theTrapIsReal() throws {
    // ICU's `$`, which Foundation's NSRegularExpression uses, also matches before a final newline
    let naive = try NSRegularExpression(pattern: "^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$")
    #expect(naive.firstMatch(in: "a\n", range: NSRange(location: 0, length: 2)) != nil, "a regular expression with `$` lets `a` and a newline through; the check must not be one")
    #expect(skillNameProblem("a\n") == .badCharacters)
}

@Test func aNameTheListHoldsIsTakenWhateverItsCaseAndAPluginsSkillOfTheSameBareNameIsNot() {
    #expect(skillNameProblem("team-lint", taken: ["team-lint", "x"]) == .taken)
    #expect(skillNameProblem("Team-Lint", taken: ["team-lint"]) == .taken)
    #expect(skillNameProblem("brainstorming", taken: ["superpowers:brainstorming"]) == nil)
    // a name that is invalid says so before it says it is taken
    #expect(skillNameProblem("a/b", taken: ["a/b"]) == .badCharacters)
}

// the sheet

private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [[String]] = []
    var all: [[String]] { lock.lock(); defer { lock.unlock() }; return sent }
    func record(_ call: [String]) { lock.lock(); sent.append(call); lock.unlock() }
}

private struct Boom: Error {}

private final class Chosen {
    var names: [String] = []
    var lists = 0
}

/// A sheet for the ship stage, whose engine answers `reply` (or throws `failure`), whose account's list then holds `after`, and whose stage saves as `save` says.
@MainActor private func sheet(
    reply: SkillCreatedReply? = try? replies()["all"], failure: Error? = nil, listed before: [String] = [], after: [String]? = nil, save: RoleSave = .saved, name: String? = nil, icon: String? = "claude",
    calls: Calls = Calls(), chosen: Chosen = Chosen()
) -> NewSkillSheet {
    NewSkillSheet(
        stage: .ship, stageTitle: "Ship", icon: icon, listed: before, name: name,
        actions: NewSkillSheet.Actions(
            create: { name, description, instructions in
                calls.record([name, description, instructions])
                if let failure { throw failure }
                return reply
            },
            list: { chosen.lists += 1; return listed(after ?? [reply?.name ?? ""]) },
            choose: { name in chosen.names.append(name); return save }))
}

@MainActor @Test func theSheetOpensOnTheFirstStepOrOnTheSecondWithTheNameItWasOpenedToCreate() {
    #expect(sheet().step == .fits && sheet().name == "")
    let typed = sheet(name: "my-fix")
    #expect(typed.step == .write && typed.name == "my-fix")
    // choosing a template or nothing after going back keeps the name that was typed
    typed.back()
    #expect(typed.step == .fits)
    typed.start(from: true)
    #expect(typed.name == "my-fix" && typed.description == SkillStage.ship.template.description && typed.instructions == SkillStage.ship.template.instructions)
    typed.back()
    typed.start(from: false)
    #expect(typed.name == "my-fix" && typed.description == "" && typed.instructions == "")
}

@MainActor @Test func aTemplateFillsTheFieldsAndNothingLeavesThemEmptyAndTheSecondStepDoesNotGoOnWhileAnythingIsNotValid() {
    let model = sheet()
    model.start(from: false)
    #expect(model.step == .write && model.canContinue == false)
    model.next()
    #expect(model.step == .write, "empty fields do not go on")
    model.back()
    model.start(from: true)
    #expect(model.name == "my-ship" && model.canContinue)
    for broken in ["", "bad/name", "bad\n"] {
        model.name = broken
        #expect(model.canContinue == false)
    }
    model.name = "my-ship"
    model.description = "one\ntwo"
    #expect(model.canContinue == false && model.descriptionWords(bundle: english.bundle, locale: english.locale) == "The description is one line: take out the line breaks.")
    model.description = String(repeating: "d", count: 1025)
    #expect(model.canContinue == false && model.descriptionWords(bundle: english.bundle, locale: english.locale) == "The description has at most 1,024 characters.")
    model.description = "  "
    #expect(model.canContinue == false)
    model.description = String(repeating: "d", count: 1024)
    #expect(model.canContinue)
    model.instructions = String(repeating: "i", count: 12_001)
    #expect(model.canContinue == false && model.instructionsWords(bundle: english.bundle, locale: english.locale) == "The instructions have at most 12,000 characters.")
    model.instructions = "  \n "
    #expect(model.canContinue == false)
    model.instructions = String(repeating: "i", count: 12_000)
    #expect(model.canContinue)
    model.next()
    #expect(model.step == .create)
    model.back()
    #expect(model.step == .write)
}

@MainActor @Test func theNameIsCheckedAsItIsTypedWithTheReasonInWordsAndNothingForAnEmptyOne() {
    let model = sheet(listed: ["team-lint"], name: "")
    func words(_ name: String) -> String? { model.name = name; return model.nameWords(bundle: english.bundle, locale: english.locale) }
    #expect(words("") == nil && words("my-ship") == nil)
    #expect(words(".x") == "A name starts with a letter or a digit.")
    #expect(words("a:b") == "Use only letters, digits, “_”, “.” and “-”: no spaces, no “/” and no “:”.")
    #expect(words("a\n") == "Use only letters, digits, “_”, “.” and “-”: no spaces, no “/” and no “:”.")
    #expect(words(String(repeating: "a", count: 65)) == "A name has at most 64 characters.")
    #expect(words("team-lint") == "“team-lint” is already a skill of this account. Pick another name, or choose the one that exists.")
}

@MainActor @Test func theHintsSayWhichOfTheThingsCarrierExpectsTheTextMentionsAndEachTemplateMeetsAllOfThem() {
    for stage in SkillStage.allCases {
        let model = NewSkillSheet(stage: stage, stageTitle: "", icon: nil, listed: [], actions: NewSkillSheet.Actions(create: { _, _, _ in nil }, list: { nil }, choose: { _ in .saved }))
        #expect(model.hints.count == 3 && model.hintsMentioned == 0)
        model.start(from: true)
        #expect(model.hintsMentioned == 3 && model.hints.allSatisfy(\.mentioned), "\(stage)")
        // a hint is only a hint: the step goes on whatever the text mentions
        (model.description, model.instructions) = ("Mine.", "Do the work.")
        #expect(model.hintsMentioned == 0 && model.canContinue)
    }
    let model = sheet()
    model.start(from: false)
    model.instructions = "Open the pull request and say Closes #12. Work in a worktree."
    #expect(model.hints.map(\.mentioned) == [true, true, false])
    #expect(model.hints[0].text(bundle: english.bundle, locale: english.locale) == "The final pull request closes the epic (Closes #N)")
    #expect(model.hints[2].spoken(bundle: english.bundle, locale: english.locale) == "It reports the pull request and its head commit, not mentioned")
}

@MainActor @Test func theFileIsWrittenAsTheEngineWritesIt() {
    let model = sheet(name: "my-ship")
    model.description = "  Say \"hi\" at /home  "
    model.instructions = "\nStep one.\n"
    #expect(model.file == "---\nname: my-ship\ndescription: \"Say \\\"hi\\\" at /home\"\n---\n\nStep one.\n")
}

@MainActor @Test func theThirdStepShowsHowTheSkillIsInvokedAndWhereItIsWritten() {
    let model = sheet(name: "my-ship", icon: "claude")
    #expect(model.invocation == "/my-ship" && model.written == "~/.agents/skills/my-ship/SKILL.md")
    #expect(sheet(name: "my-ship", icon: "codex").invocation == "$my-ship" && sheet(name: "my-ship", icon: nil).invocation == "/my-ship")
}

/// A sheet on its last step with valid fields.
@MainActor private func ready(_ model: NewSkillSheet) -> NewSkillSheet {
    model.start(from: true)
    model.next()
    return model
}

@MainActor @Test func nothingIsSentBeforeCreateAndUseAndAfterItTheListIsAskedAndTheSkillIsChosenOnlyIfTheListHoldsIt() async throws {
    let calls = Calls(), chosen = Chosen()
    let model = ready(sheet(calls: calls, chosen: chosen))
    #expect(calls.all.isEmpty && chosen.lists == 0 && model.outcome == .idle)
    await model.create()
    #expect(calls.all == [["my-ship", SkillStage.ship.template.description, SkillStage.ship.template.instructions]])
    #expect(chosen.lists == 1 && chosen.names == ["my-ship"] && model.outcome == .ready && model.step == .create)
}

@MainActor @Test func aSheetThatIsNotOnTheLastStepOrHasAnInvalidFieldSendsNothing() async {
    let calls = Calls()
    let model = sheet(calls: calls)
    await model.create()
    model.start(from: true)
    await model.create()
    model.name = "bad/name"
    #expect(model.canContinue == false)
    model.next()
    await model.create()
    #expect(calls.all.isEmpty)
}

@MainActor @Test func aNameTheEngineRefusesIsShownWithItsWordsAndThePersonIsBackOnTheSecondStepWithWhatWasTyped() async {
    let refusal = Refusal(code: "config.problem", params: ["path": "/Users/diego/.agents/skills/my-ship", "problem": "exists"], text: "There is already something at /Users/diego/.agents/skills/my-ship")
    let calls = Calls(), chosen = Chosen()
    let model = ready(sheet(failure: ControlError.remote(refusal), calls: calls, chosen: chosen))
    model.description = "Mine."
    await model.create()
    guard case .refused(let words) = model.outcome else { Issue.record("expected a refusal, got \(model.outcome)"); return }
    #expect(words.contains("/Users/diego/.agents/skills/my-ship"))
    #expect(model.step == .write && model.name == "my-ship" && model.description == "Mine." && model.instructions == SkillStage.ship.template.instructions)
    #expect(chosen.lists == 0 && chosen.names.isEmpty)
    // the refusal is about what was typed: it goes when the person changes it
    model.edited()
    #expect(model.outcome == .idle)
}

@MainActor @Test func aHostOlderThanTheAppIsToldOnTheLastStepWithTheWordsToRestartItAndNothingTypedIsTakenForWrong() async {
    let chosen = Chosen()
    let model = ready(sheet(failure: ControlError.remote(.configNeedsNewerHost), chosen: chosen))
    await model.create()
    guard case .failed(let words) = model.outcome else { Issue.record("expected a failure, got \(model.outcome)"); return }
    #expect(words == Refusal.configNeedsNewerHost.shown() && model.step == .create && chosen.lists == 0 && chosen.names.isEmpty)
    // it is not about what was typed, so typing does not take it away
    model.edited()
    #expect(model.outcome == .failed(words))
}

@MainActor @Test func aSkillThatWasWrittenAndIsNotOnTheListIsNotChosenAndSaysWhichLinkFailedAndTryAgainAsksTheListAgainWithoutWritingTwice() async throws {
    let calls = Calls(), chosen = Chosen()
    let partly = try #require(replies()["oneFailed"])
    let model = ready(sheet(reply: partly, after: [], calls: calls, chosen: chosen))
    await model.create()
    guard case .notListed(let path, let failed) = model.outcome else { Issue.record("expected not listed, got \(model.outcome)"); return }
    #expect(path == partly.path && failed.map(\.error) == ["EACCES"] && failed[0].path.hasSuffix("/accounts/work/skills/my-ship"))
    #expect(chosen.names.isEmpty && model.step == .create)
    await model.tryAgain()
    #expect(calls.all.count == 1 && chosen.lists == 2 && chosen.names.isEmpty)
    guard case .notListed = model.outcome else { Issue.record("still not listed"); return }
}

@MainActor @Test func aListThatHoldsTheSkillAfterATryChoosesItWithoutWritingAgain() async throws {
    let calls = Calls()
    let partly = try #require(replies()["oneFailed"])
    let state = Listing()
    let chosen = Chosen()
    let model = NewSkillSheet(
        stage: .fix, stageTitle: "Fix", icon: nil, listed: [],
        actions: NewSkillSheet.Actions(create: { n, d, i in calls.record([n, d, i]); return partly }, list: { state.next() }, choose: { chosen.names.append($0); return .saved }))
    model.start(from: true)
    model.next()
    await model.create()
    guard case .notListed = model.outcome else { Issue.record("not listed yet"); return }
    await model.tryAgain()
    #expect(model.outcome == .ready && chosen.names == ["my-ship"] && calls.all.count == 1)
}

@MainActor private final class Listing {
    private var asked = 0
    func next() -> SkillListState {
        asked += 1
        return listed(asked < 2 ? [] : ["my-ship"])
    }
}

@MainActor @Test func aSkillThatIsOnTheListButCannotBeSavedForTheStageIsKeptAndSaysWhy() async {
    let chosen = Chosen()
    let model = ready(sheet(save: .refused("my-ship is not a skill name"), chosen: chosen))
    await model.create()
    #expect(chosen.names == ["my-ship"] && model.outcome == .notChosen("my-ship is not a skill name"))
}

@MainActor @Test func anEngineThatCannotCreateOrDoesNotAnswerSaysSoAndNothingIsChosen() async {
    let chosen = Chosen()
    let none = ready(sheet(reply: nil, chosen: chosen))
    await none.create()
    guard case .failed(let unsupported) = none.outcome else { Issue.record("expected a failure"); return }
    #expect(unsupported.isEmpty == false && none.step == .create)

    let broken = ready(sheet(failure: Boom(), chosen: chosen))
    await broken.create()
    guard case .failed(let reason) = broken.outcome else { Issue.record("expected a failure"); return }
    #expect(reason.isEmpty == false && broken.step == .create && chosen.names.isEmpty && chosen.lists == 0)
    // it can be pressed again
    await broken.create()
    guard case .failed = broken.outcome else { Issue.record("expected a failure again"); return }
}

@MainActor @Test func aSecondCreateWhileOneIsOnItsWayIsIgnored() async {
    let calls = Calls()
    let model = ready(sheet(calls: calls))
    async let first: Void = model.create()
    async let second: Void = model.create()
    _ = await (first, second)
    #expect(calls.all.count == 1)
}

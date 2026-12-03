import Foundation
import Testing

@testable import CarrierCore

// A skill typed into a field of a role's screen, through the engine's socket (the fixture engine, which makes the checks of `editSkills` in src/config/role-edit.ts) and back through the file the page reads:
// the screen shows the resolved value and its origin again. What the engine writes is the engine's (src/config/role-edit.test.ts); this is what the app sends and then reads.

private let fixtures = testPaths().fixtures

private struct Home {
    let server: FixtureServer
    let places: CarrierPlaces
    var sender: EngineConfigSender { EngineConfigSender(socketPath: { places.controlSocket }, hostSocketPath: { server.chatSocketPath }) }

    init(announcesSkills: Bool = true) throws {
        server = try FixtureServer(fixtures: fixtures.path, announcesSkills: announcesSkills)
        places = CarrierPlaces(folder: server.home)
    }

    func rows(_ slot: RoleSlot) throws -> [RoleRow] {
        let page = try #require(rolesPage(config: Data(contentsOf: URL(fileURLWithPath: places.engineConfig)), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale))
        return page.rows.filter { $0.slot == slot }
    }

    func stages(_ slot: RoleSlot) throws -> [StageSkill] {
        let page = try #require(rolesPage(config: Data(contentsOf: URL(fileURLWithPath: places.engineConfig)), providers: nil, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale))
        return try #require(page.rows.first { $0.slot == slot }).resolvedStages(bundle: english.bundle, locale: english.locale).map(\.skill)
    }

    /// Types into the field of `stage` of `slot`, as the screen does.
    func type(_ typed: String, _ stage: SkillStage, of slot: RoleSlot) async throws {
        _ = try await sender.send(slot.skill(stage, typed: typed))
    }

    func refusal(_ typed: String, _ stage: SkillStage, of slot: RoleSlot) async -> String? {
        do { _ = try await sender.send(slot.skill(stage, typed: typed)) } catch ControlError.remote(let refusal) { return refusal.text } catch { return "\(error)" }
        return nil
    }
}

@Test func aNameTypedInAnAuthorFieldIsTheRolesOwnAndAnEmptyFieldGoesBackToWhatTheRoleTakesWithoutIt() async throws {
    let home = try Home()
    defer { home.server.stop() }
    // the file's global fix is `my-fix`: the author's fix is the file's, and its ship is Solve's
    #expect(try home.stages(.author) == [StageSkill(name: "ship", origin: .solve), StageSkill(name: "my-fix", origin: .global)])
    try await home.type("/my-ship", .ship, of: .author)
    #expect(try home.stages(.author) == [StageSkill(name: "my-ship", origin: .role), StageSkill(name: "my-fix", origin: .global)])
    // Solve's name typed where the file's global fix names another is kept: the person asked for it
    try await home.type("code-resolve", .fix, of: .author)
    #expect(try home.stages(.author)[1] == StageSkill(name: "code-resolve", origin: .role))
    // the file's own name typed again is what the role takes anyway, so it is cleared; so is an empty field
    try await home.type("my-fix", .fix, of: .author)
    #expect(try home.stages(.author)[1] == StageSkill(name: "my-fix", origin: .global))
    try await home.type("", .ship, of: .author)
    #expect(try home.stages(.author) == [StageSkill(name: "ship", origin: .solve), StageSkill(name: "my-fix", origin: .global)])
}

@Test func noneOnAPublishStageMeansTheReviewSkillPublishesByItselfAndNeverOnAnotherStage() async throws {
    let home = try Home()
    defer { home.server.stop() }
    try await home.type("none", .publish, of: .reviewer)
    #expect(try home.stages(.reviewer) == [StageSkill(name: "my-review", origin: .role), StageSkill(name: nil, origin: .role)])
    #expect(try home.stages(.reviewer)[1].name == nil)
    // the field of a stage that publishes nothing reads none, which is what is typed to keep it so
    #expect(ResolvedStage(stage: RoleStage(title: "", detail: "", skill: "code-post"), skill: try home.stages(.reviewer)[1]).typed == "none")
    let words = await home.refusal("none", .review, of: .reviewer)
    #expect(words == "Only publish can be none: review has to name a skill, or be left empty.")
}

@Test func theLeadAndAnExtraReviewerKeepTheirOwnSkillsAndTakeTheFilesGlobalOnesWhenCleared() async throws {
    let home = try Home()
    defer { home.server.stop() }
    // the lead takes the file's `skills.lead` (publishing nothing); an extra reviewer its own entry's
    #expect(try home.stages(.lead) == [StageSkill(name: "lead-review", origin: .global), StageSkill(name: nil, origin: .global)])
    try await home.type("$my-lead", .review, of: .lead)
    #expect(try home.stages(.lead).first == StageSkill(name: "my-lead", origin: .role))
    try await home.type("lead-review", .review, of: .lead)
    #expect(try home.stages(.lead).first == StageSkill(name: "lead-review", origin: .global))
    let usabilidad = RoleSlot.extra(key: "usabilidad")
    #expect(try home.stages(usabilidad) == [StageSkill(name: "ux-review", origin: .role), StageSkill(name: nil, origin: .role)])
    try await home.type("", .publish, of: usabilidad)
    #expect(try home.stages(usabilidad) == [StageSkill(name: "ux-review", origin: .role), StageSkill(name: "code-post", origin: .solve)])
    // an extra reviewer never takes the Reviewer's own skills
    #expect(try home.stages(.extra(key: "seguridad-api")) == [StageSkill(name: "code-review", origin: .solve), StageSkill(name: "code-post", origin: .solve)])
}

@Test func anExtraReviewerKeepsSolvesNameWhenTheFilesGlobalReviewNamesAnotherAndAnEmptyFieldPutsItBackToTheGlobalOne() async throws {
    let home = try Home()
    defer { home.server.stop() }
    // the file's global review skill is another one: an extra reviewer that names none takes it, never the Reviewer's own
    var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig))) as? [String: Any])
    var skills = file["skills"] as? [String: Any] ?? [:]
    skills["review"] = ["review": "global-review", "publish": "global-post"]
    file["skills"] = skills
    try JSONSerialization.data(withJSONObject: file).write(to: URL(fileURLWithPath: home.places.engineConfig))
    let seguridad = RoleSlot.extra(key: "seguridad-api")
    #expect(try home.stages(seguridad) == [StageSkill(name: "global-review", origin: .global), StageSkill(name: "global-post", origin: .global)])
    // Solve's own name is a name the person typed: it is kept, and says it is the role's
    try await home.type("code-review", .review, of: seguridad)
    #expect(try home.stages(seguridad)[0] == StageSkill(name: "code-review", origin: .role))
    // the global name typed again is what the role takes anyway: cleared; so is an empty field
    try await home.type("global-review", .review, of: seguridad)
    #expect(try home.stages(seguridad)[0] == StageSkill(name: "global-review", origin: .global))
    try await home.type("code-post", .publish, of: seguridad)
    #expect(try home.stages(seguridad)[1] == StageSkill(name: "code-post", origin: .role))
    try await home.type("", .publish, of: seguridad)
    #expect(try home.stages(seguridad)[1] == StageSkill(name: "global-post", origin: .global))
    // an extra reviewer is sent by its key: the one next to it is as it was
    #expect(try home.stages(.extra(key: "usabilidad")) == [StageSkill(name: "ux-review", origin: .role), StageSkill(name: nil, origin: .role)])
}

@Test func aLeadThatIsNotInTheFileIsRefusedInWordsAndTheFileStaysAsItWas() async throws {
    let home = try Home()
    defer { home.server.stop() }
    var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig))) as? [String: Any])
    var agents = file["agents"] as? [String: Any] ?? [:]
    agents["leadReviewer"] = nil
    file["agents"] = agents
    try JSONSerialization.data(withJSONObject: file).write(to: URL(fileURLWithPath: home.places.engineConfig))
    let before = try Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig))
    // the screen offers no field for it; the engine would refuse one that was sent
    #expect(try #require(await home.refusal("my-lead", .review, of: .lead)).contains("has no entry in engine.json"))
    #expect(try Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig)) == before)
    #expect(try home.stages(.lead) == [StageSkill(name: "lead-review", origin: .global), StageSkill(name: nil, origin: .global)])
}

@Test func aNameTheEngineRefusesIsRefusedInWordsAndNothingIsWritten() async throws {
    let home = try Home()
    defer { home.server.stop() }
    let before = try Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig))
    let words = try #require(await home.refusal("my skill", .ship, of: .author))
    #expect(words.contains("must be a skill name"))
    #expect(try #require(await home.refusal("//x", .fix, of: .author)).contains("must be a skill name"))
    #expect(try #require(await home.refusal("bad/path", .ship, of: .author)).contains("must be a skill name"))
    #expect(try Data(contentsOf: URL(fileURLWithPath: home.places.engineConfig)) == before)
}

@MainActor @Test func aHostThatDoesNotAnnounceSkillsIsSentNoSkillRequestAndIsRefusedInTheWordsThatSayToRestartIt() async throws {
    let home = try Home(announcesSkills: false)
    defer { home.server.stop() }
    let client = try #require(ControlClient.connect(path: home.server.chatSocketPath, timeout: 5))
    defer { client.close() }
    let hello = try client.supportedHello()
    #expect(hello.capabilities.contains(.skills) == false && hello.capabilities.contains(.engineConfig))
    // the sender asks the host for `skills` and sends nothing to one without it: the save says to restart the host
    await #expect(throws: ControlError.remote(.configNeedsNewerHost)) { _ = try await home.sender.send(RoleSlot.author.skill(.ship, typed: "x")) }
    #expect(home.server.chatRequests["editSkills"] == nil)
    // what the page shows of the save is those words
    let saved = await saveEngineConfig(RoleSlot.author.skill(.ship, typed: "x"), send: home.sender.send, status: ReloadStatus(reload: { .nobody }), bundle: spanish.bundle, locale: spanish.locale)
    #expect(saved == .refused(Refusal.configNeedsNewerHost.shown(bundle: spanish.bundle, locale: spanish.locale)) && saved.problem?.contains("Reinicia el host de chat") == true)
    // the announcing one takes it
    let announcing = try Home()
    defer { announcing.server.stop() }
    #expect(try announcing.sender.sendToSocket(RoleSlot.author.skill(.ship, typed: "x"))?.engine == .applied)
}

@Test func withTheEngineStoppedTheHostWritesTheSkillOfAStageAndSaysNobodyWasAsked() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let sender = EngineConfigSender(socketPath: { server.socketPath }, hostSocketPath: { server.chatSocketPath })
    #expect(try await sender.send(RoleSlot.author.skill(.ship, typed: "/my-ship")).outcome == .nobody)
    #expect(try await sender.send(RoleSlot.extra(key: "seguridad-api").skill(.review, typed: "my-sec")).outcome == .nobody)
    #expect(server.chatRequests["editSkills"] == 2 && server.engineRequests.isEmpty)
    let file = CarrierPlaces(folder: server.home).engineConfig
    let text = try String(contentsOfFile: file, encoding: .utf8)
    #expect(text.contains("my-ship") && text.contains("my-sec"))
}

@Test func withTheEngineStoppedTheHostWritesTheLeadReviewersSkillAndAnswersItsListLikeTheEngineDoes() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let sender = EngineConfigSender(socketPath: { server.socketPath }, hostSocketPath: { server.chatSocketPath })
    #expect(try await sender.send(RoleSlot.lead.skill(.review, typed: "$my-lead")).outcome == .nobody)
    #expect(server.chatRequests["editSkills"] == 1 && server.engineRequests.isEmpty)
    let text = try String(contentsOfFile: CarrierPlaces(folder: server.home).engineConfig, encoding: .utf8)
    #expect(text.contains("my-lead"))
    // the list: the host asks the same of the lead as the engine does (the fixture's lead read fails), and no one is asked at the stopped engine
    let client = try #require(ControlClient.connect(path: server.chatSocketPath, timeout: 5))
    defer { client.close() }
    _ = try client.supportedHello()
    do { _ = try client.listSkills(role: .lead); Issue.record("the lead's read should fail") } catch ControlError.remote(let refusal) { #expect(refusal.text == "internal error") }
    #expect(server.chatRequests["listSkills"] == 1 && server.engineRequests.isEmpty)
}

@Test func theFlagsOfTheSkillsGroupsFollowTheHostsHelloAndNotTheEnginesWhichMayBeStopped() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    let store = EpicStore()
    #expect(store.canEditSkills == false && store.canListSkills == false && store.canCreateSkills == false)
    await store.learnHostCapabilities(from: SocketChatHost(socketPath: { server.chatSocketPath }))
    #expect(store.canEditSkills && store.canListSkills && store.canCreateSkills)
    // a host that does not answer leaves them as they were
    await store.learnHostCapabilities(from: SocketChatHost(socketPath: { "/tmp/cc-none-\(UUID().uuidString.prefix(8)).sock" }))
    #expect(store.canEditSkills && store.canListSkills && store.canCreateSkills)

    let older = try FixtureServer(fixtures: fixtures.path, announcesSkills: false, announcesSkillList: false)
    defer { older.stop() }
    await store.learnHostCapabilities(from: SocketChatHost(socketPath: { older.chatSocketPath }))
    #expect(store.canEditSkills == false && store.canListSkills == false && store.canCreateSkills == false)
}

@Test func whatThePickerWritesForARowLandsAsTheTicketSaysAndTheDefaultClearsTheEntry() async throws {
    let home = try Home()
    defer { home.server.stop() }
    let list = SkillListState.read(SkillListReply(harness: "claude", account: "work", skills: [
        ListedSkill(name: "solve:ship", description: "", origin: .solve, on: true),
        ListedSkill(name: "superpowers:brainstorming", description: "", origin: .plugin, on: true),
    ], approximate: false, at: 0))
    /// the row of `stage` of `slot` whose title is `title`: what choosing it writes, sent as the field sends it
    func choose(_ title: String, _ stage: SkillStage, of slot: RoleSlot, query: String = "") async throws {
        let resolved = try #require(
            try home.rows(slot).first.map { $0.resolvedStages(bundle: english.bundle, locale: english.locale)[slot.skillStages.firstIndex(of: stage) ?? 0] })
        let menu = SkillPickerMenu(list: list, stage: resolved, which: stage, query: query, bundle: english.bundle, locale: english.locale)
        let row = try #require(menu.sections.flatMap(\.rows).first { $0.title == title })
        try await home.type(row.writes, stage, of: slot)
    }
    // a plugin's skill is written as the list gives it
    try await choose("superpowers:brainstorming", .ship, of: .author)
    #expect(try home.stages(.author)[0] == StageSkill(name: "superpowers:brainstorming", origin: .role))
    // Solve's default, by its row or by the skill that is it, clears the entry: it is Solve's again and not the role's own `solve:ship`
    try await choose("Solve's default (ship)", .ship, of: .author)
    #expect(try home.stages(.author)[0] == StageSkill(name: "ship", origin: .solve))
    try await choose("superpowers:brainstorming", .ship, of: .author)
    try await choose("solve:ship", .ship, of: .author)
    #expect(try home.stages(.author)[0] == StageSkill(name: "ship", origin: .solve))
    // none on a publish stage
    try await choose("None", .publish, of: .reviewer)
    #expect(try home.stages(.reviewer)[1] == StageSkill(name: nil, origin: .role))
    // a typed name, with the leading $ dropped
    try await choose("Use “my-new-skill”", .review, of: .lead, query: "$my-new-skill")
    #expect(try home.stages(.lead)[0] == StageSkill(name: "my-new-skill", origin: .role))
}

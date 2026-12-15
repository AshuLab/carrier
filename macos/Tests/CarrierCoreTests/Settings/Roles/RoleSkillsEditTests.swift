import Foundation
import Testing

@testable import CarrierCore

// A skill typed into a field of a role's screen, through the engine's socket (the fixture engine, which makes the checks of `editSkills` in src/config/role-edit.ts) and back through the file the page reads:
// the screen shows the resolved value and its origin again. What the engine writes is the engine's (src/config/role-edit.test.ts); this is what the app sends and then reads.

private let fixtures = testPaths().fixtures

private struct Home {
    let server: FixtureServer
    let places: CarrierPlaces
    var sender: EngineConfigSender { EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) }) }

    init() throws {
        server = try FixtureServer(fixtures: fixtures.path)
        places = CarrierPlaces(folder: server.home)
    }

    func rows(_ slot: RoleSlot) throws -> [RoleRow] {
        let page = try rolesPage(config: try settings(contentsOf: URL(fileURLWithPath: places.engineConfig)), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)
        return page.rows.filter { $0.slot == slot }
    }

    func stages(_ slot: RoleSlot) throws -> [StageSkill] {
        let page = try rolesPage(config: try settings(contentsOf: URL(fileURLWithPath: places.engineConfig)), accounts: defaultAccounts, bots: ForgeBots(names: []), bundle: english.bundle, locale: english.locale)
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

@Test func withTheEngineStoppedTheHostWritesTheSkillOfAStageAndSaysNobodyWasAsked() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    #expect(try await sender.send(RoleSlot.author.skill(.ship, typed: "/my-ship")).outcome == .nobody)
    #expect(try await sender.send(RoleSlot.extra(key: "seguridad-api").skill(.review, typed: "my-sec")).outcome == .nobody)
    #expect(server.sessionsRequests["editSkills"] == 2 && server.engineRequests.isEmpty)
    let file = CarrierPlaces(folder: server.home).engineConfig
    let text = try String(contentsOfFile: file, encoding: .utf8)
    #expect(text.contains("my-ship") && text.contains("my-sec"))
}

@Test func withTheEngineStoppedTheHostWritesTheLeadReviewersSkillAndAnswersItsListLikeTheEngineDoes() async throws {
    let server = try FixtureServer(fixtures: fixtures.path, engineRunning: false)
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    #expect(try await sender.send(RoleSlot.lead.skill(.review, typed: "$my-lead")).outcome == .nobody)
    #expect(server.sessionsRequests["editSkills"] == 1 && server.engineRequests.isEmpty)
    let text = try String(contentsOfFile: CarrierPlaces(folder: server.home).engineConfig, encoding: .utf8)
    #expect(text.contains("my-lead"))
    // the list: the host asks the same of the lead as the engine does (the fixture's lead read fails), and no one is asked at the stopped engine
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    do { _ = try await client.listSkills(role: .lead); Issue.record("the lead's read should fail") } catch ControlError.remote(let refusal) { #expect(refusal.text == "internal error") }
    #expect(server.sessionsRequests["listSkills"] == 1 && server.engineRequests.isEmpty)
}


import Foundation
import Testing

@testable import CarrierCore

// A skill typed into a field of a role's screen, through the engine's socket (the fixture engine, which makes the checks of `editSkills` in src/config/role-edit.ts) and back through the file the page reads:
// the screen shows the resolved value and its origin again. What the engine writes is the engine's (src/config/role-edit.test.ts); this is what the app sends and then reads.

private let fixtures = testPaths().fixtures

private struct Home {
    let server: FixtureServer
    let places: CarrierPlaces
    var sender: EngineConfigSender { EngineConfigSender(socketPath: { places.controlSocket }) }

    init(announcesSkills: Bool = true) throws {
        server = try FixtureServer(fixtures: fixtures.path, announcesSkills: announcesSkills)
        places = CarrierPlaces(folder: server.home)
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

@Test func anEngineThatDoesNotAnnounceSkillsTakesNoSkillRequestAndTheSocketSaysNothingWasSent() async throws {
    let home = try Home(announcesSkills: false)
    defer { home.server.stop() }
    let client = try #require(ControlClient.connect(path: home.places.controlSocket, timeout: 5))
    defer { client.close() }
    let hello = try client.supportedHello()
    #expect(hello.capabilities.contains(.skills) == false && hello.capabilities.contains(.config))
    // the sender asks for `skills` and does not send to an engine without it
    #expect(try home.sender.sendToSocket(RoleSlot.author.skill(.ship, typed: "x")) == nil)
    #expect(home.server.engineRequests["editSkills"] == nil)
    // the announcing one takes it
    let announcing = try Home()
    defer { announcing.server.stop() }
    #expect(try announcing.sender.sendToSocket(RoleSlot.author.skill(.ship, typed: "x"))?.engine == .applied)
}

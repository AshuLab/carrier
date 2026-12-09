import Foundation
import Testing

@testable import CarrierCore

// What the Settings pages read of This Mac's server (ADR 0080): the four goldens the server's tests write decode into what the app draws from, a host that does not answer or
// refuses its file is a state in words (never a value of an earlier read), a missing file is the engine's defaults, and a save is followed by a read of what the host now has.

private let fixtures = testPaths().fixtures

/// The `data` of a golden reply, as the app decodes a reply off the socket (the raw line kept for the order of the maps).
private func decoded<Value: Decodable>(_ name: String, as type: Value.Type = Value.self) throws -> Value {
    let whole = try Data(contentsOf: fixtures.appendingPathComponent(name))
    let object = try #require(JSONSerialization.jsonObject(with: whole) as? [String: Any])
    let data = try JSONSerialization.data(withJSONObject: try #require((object["reply"] as? [String: Any])?["data"]), options: [.sortedKeys])
    let decoder = JSONDecoder()
    decoder.userInfo[.rawReply] = data
    return try decoder.decode(Value.self, from: data)
}

private let refusedFile = Refusal(code: "config.problem", params: ["path": .string("agents.author.effort"), "problem": .string("invalid")], text: "agents.author.effort: Invalid option")

// MARK: the goldens

@Test func theGoldenOfGetEngineConfigDecodesIntoWhatThePagesAreBuiltFrom() throws {
    let read: EngineConfigRead = try decoded("engine-get-config.json")
    #expect(read.exists && read.rev.isEmpty == false)
    let config = read.config
    #expect(config.pollIntervalMinutes == 5 && config.logLevel == "info" && config.finishedWindowDays == 15)
    #expect(config.limits.maxReviews == 7 && config.limits.maxLeadRounds == 2 && config.limits.maxExecutionHours == 4)
    #expect(config.repoNames == ["AshuLab/carrier", "acme/web"])
    #expect(config.profiles["author-bot"]?.kind == "forge" && config.profiles["author-bot"]?.agent == "artanis-agent")
    #expect(config.agents.author?.provider == "claude" && config.agents.reviewer?.profile == "reviewer-bot")
    #expect(config.orchestratorProfile == "reviewer-bot")
    // the Behavior page's nine values and the roles of the page are made of it
    #expect(EngineConfig(file: config).maxReviews == 7)
    let page = rolesPage(config: config, accounts: defaultAccounts, bots: ForgeBots(names: ["artanis-agent"]), bundle: english.bundle, locale: english.locale)
    #expect(page.rows.map(\.role).first == .author)
}

@Test func theGoldenOfListForgeAgentsDecodesIntoTheBotsOfThePages() throws {
    let read: ForgeAgentsRead = try decoded("engine-list-forge-agents.json")
    #expect(read.registry == "found" && read.agents.map(\.name) == ["artanis-agent", "nova"])
    let bots = ForgeBots(read: read)
    #expect(bots.names == ["artanis-agent", "nova"] && bots.appIds == ["artanis-agent": "123456"] && bots.note == nil)
}

@Test func theGoldenOfProvidersFieldsDecodesEachFieldOfAnAccountAndWhoUsesIt() throws {
    let reply: HostProviders = try decoded("chat-providers-fields.json")
    #expect(reply.fileExists)
    let claude = try #require(reply.accounts.first { $0.name == "claude" })
    #expect(claude.model == "opus" && claude.autoCompact?.text == "300000" && claude.launchArgs == ["--chrome"] && claude.idleCompaction == false && claude.uses == ["Author"])
    let work = try #require(reply.accounts.first { $0.name == "claude-work" })
    #expect(work.label == "Work" && work.icon == "briefcase" && work.color == "blue" && work.autoCompact?.text == "auto" && work.configDir == "/logins/work")
    #expect(work.uses == ["Extra reviewer ux", "Author in acme/web", "Chat agent work"])
    // the editor starts from what the host says the file has
    let draft = AccountDraft(account: work)
    #expect(draft.displayName == "Work" && draft.icon == .briefcase && draft.color == .blue && draft.autoCompact == "auto")
    // the page names who uses each account, in the words the host used
    let page = providersPage(reply)
    let row = try #require(page.tools.flatMap(\.accounts).first { $0.name == "claude-work" })
    #expect(row.usedBy(bundle: english.bundle, locale: english.locale) == "Used by Extra reviewer ux, Author in acme/web, Chat agent work")
}

@Test func theGoldenOfListDoctorChecksDecodesIntoTheChecksOfTheHealthPage() async throws {
    let read: DoctorChecksRead = try decoded("chat-doctor-checks.json")
    #expect(read.checks.contains { $0.status == .fail } && read.checks.contains { $0.status == .ok })
    let failing = try #require(read.checks.first { $0.status == .fail })
    #expect(failing.detailCode == "doctor.notAProject" && failing.fixCode == "doctor.fix.addProject")
    let repoChecks = read.checks.filter { $0.repo != nil }
    #expect(repoChecks.isEmpty == false && repoChecks.allSatisfy { $0.profiles != nil })
    let host = ServerReadsHost()
    host.doctor = .success(read.checks)
    let store = await DoctorStore(host: host)
    await store.check(configExists: true)
    #expect(await store.state == .checks(read.checks))
}

// MARK: the stores

@MainActor @Test func aHostThatDoesNotAnswerIsAStateInWordsAndANewAnswerReplacesIt() async {
    let host = ServerReadsHost()
    let store = EngineConfigStore()
    #expect(store.read(host: "this-mac") == .unasked && store.file(host: "this-mac") == nil)
    let down = await store.refresh(host: "this-mac", client: host)
    #expect(down.note(bundle: english.bundle, locale: english.locale) == "The sessions service is not answering" && down.hostIsDown)
    #expect(store.file(host: "this-mac") == nil && store.configExists(host: "this-mac") == false)
    host.engine = .success(engineRead(#"{"pollIntervalMinutes": 2}"#))
    await store.refresh(host: "this-mac", client: host)
    #expect(store.file(host: "this-mac")?.pollIntervalMinutes == 2 && store.configExists(host: "this-mac"))
    // the host stops answering: the values of the earlier read are not shown, and Start Carrier still knows the file was there
    host.engine = .failure(ControlError.closed)
    await store.refresh(host: "this-mac", client: host)
    #expect(store.file(host: "this-mac") == nil && store.read(host: "this-mac").hostIsDown && store.configExists(host: "this-mac"))
}

@MainActor @Test func aFileTheEngineWouldNotLoadIsAStateWithItsWordsAndTheFileIsStillThere() async {
    let host = ServerReadsHost()
    host.engine = .failure(ControlError.remote(refusedFile))
    let store = EngineConfigStore()
    let answer = await store.refresh(host: "this-mac", client: host)
    #expect(answer.note(bundle: english.bundle, locale: english.locale)?.contains("agents.author.effort") == true && answer.hostIsDown == false)
    #expect(store.file(host: "this-mac") == nil && store.configExists(host: "this-mac"))
}

@MainActor @Test func aHostWithNoEngineJsonSaysSoAndOffersTheEnginesDefaults() async throws {
    let host = ServerReadsHost()
    host.engine = .success(try JSONDecoder().decode(EngineConfigRead.self, from: Data(#"{"rev":"r","exists":false,"config":{"pollIntervalMinutes":5,"finishedWindowDays":15,"logLevel":"info","repos":[],"profiles":{}}}"#.utf8)))
    let store = EngineConfigStore()
    await store.refresh(host: "this-mac", client: host)
    #expect(store.configExists(host: "this-mac") == false && store.file(host: "this-mac") == nil)
    // the defaults are in the reply for the pages that show a value, and the app has none of its own
    let defaults = try #require(store.read(host: "this-mac").value)
    #expect(defaults.exists == false && EngineConfig(file: defaults.config) == EngineConfig())
}

@MainActor @Test func twoPagesAskingAtOnceShareOneRead() async {
    let host = ServerReadsHost()
    host.engine = .success(engineRead("{}"))
    host.delay = 40
    let store = EngineConfigStore()
    async let first = store.refresh(host: "this-mac", client: host)
    async let second = store.refresh(host: "this-mac", client: host)
    _ = await (first, second)
    #expect(host.asked("getEngineConfig") == 1)
}

@MainActor @Test func eachHostHasItsOwnRead() async {
    let mine = ServerReadsHost(), other = ServerReadsHost()
    mine.engine = .success(engineRead(#"{"pollIntervalMinutes": 2}"#))
    other.engine = .success(engineRead(#"{"pollIntervalMinutes": 9}"#))
    let store = EngineConfigStore()
    await store.refresh(host: "this-mac", client: mine)
    await store.refresh(host: "ssh-box", client: other)
    #expect(store.file(host: "this-mac")?.pollIntervalMinutes == 2 && store.file(host: "ssh-box")?.pollIntervalMinutes == 9)
}

@MainActor @Test func aSaveIsFollowedByAReadOfWhatTheHostNowHasAndAHandEditIsPickedUpTheSameWay() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let store = EngineConfigStore()
    await store.refresh(host: "this-mac", client: client)
    #expect(store.file(host: "this-mac")?.repoNames == ["acme/web", "acme/api", "acme/a-really-long-repository-name-for-the-sidebar"])
    let sender = EngineConfigSender(hostAddress: client.address, afterSave: { await store.refresh(host: "this-mac", client: client) })
    var config = EngineConfig()
    config.maxReviews = 9
    _ = try await sender.send(.behavior(config))
    // the store was refreshed by the sender, not by the test
    #expect(store.file(host: "this-mac")?.limits.maxReviews == 9)
    // someone edits the file on the host: the next read shows it
    let path = CarrierPlaces(folder: server.home).engineConfig
    var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any])
    file["pollIntervalMinutes"] = 7
    try JSONSerialization.data(withJSONObject: file).write(to: URL(fileURLWithPath: path))
    await store.refresh(host: "this-mac", client: client)
    #expect(store.file(host: "this-mac")?.pollIntervalMinutes == 7)
}

@MainActor @Test func theForgeRegistryIsListedOrSaysWhyItIsNot() async {
    let host = ServerReadsHost()
    let store = ForgeAgentsStore()
    // no answer: only the person's own login is offered, and the page says the registry could not be read
    await store.refresh(host: "this-mac", client: host)
    #expect(store.bots(host: "this-mac", bundle: english.bundle, locale: english.locale).note?.contains("could not be read") == true)
    host.forge = .success(forgeRead(agents: #"[{"name": "a"}, {"name": "b", "appId": "42"}]"#))
    await store.refresh(host: "this-mac", client: host)
    #expect(store.bots(host: "this-mac").names == ["a", "b"] && store.bots(host: "this-mac").appIds == ["b": "42"])
    host.forge = .success(forgeRead(registry: "none"))
    await store.refresh(host: "this-mac", client: host)
    #expect(store.bots(host: "this-mac", bundle: english.bundle, locale: english.locale).note?.contains("No Agent Forge registry") == true)
    host.forge = .success(forgeRead(registry: "unreadable"))
    await store.refresh(host: "this-mac", client: host)
    #expect(store.bots(host: "this-mac", bundle: english.bundle, locale: english.locale).names.isEmpty)
}

// MARK: the fixture server answers the four reads like the real one

@Test func theFixtureHostAnswersTheFourReadsFromTheFilesOfItsFolder() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let engine = try await host.engineConfig()
    #expect(engine.exists && engine.config.repoNames.contains("acme/web") && engine.config.orchestratorProfile != nil)
    #expect(try await host.forgeAgents().agents.map(\.name).contains("acme-author"))
    let checks = try await host.doctorChecks()
    #expect(checks.contains { $0.status == .fail } && checks.contains { $0.status == .ok })
    #expect(try await host.providers().fileExists)
    // without an engine.json the file is not there and the doctor has nothing to check
    try FileManager.default.removeItem(atPath: CarrierPlaces(folder: server.home).engineConfig)
    let none = try await host.engineConfig()
    #expect(none.exists == false && none.config.repoNames.isEmpty)
    do { _ = try await host.doctorChecks(); Issue.record("the doctor ran with no config") } catch ControlError.remote(let refusal) { #expect(refusal.has("doctor.notSetUp")) }
    // a file that is not an object is the engine's refusal
    try Data("[1]".utf8).write(to: URL(fileURLWithPath: CarrierPlaces(folder: server.home).engineConfig))
    do { _ = try await host.engineConfig(); Issue.record("a list was read as a config") } catch ControlError.remote(let refusal) { #expect(refusal.has("config.problem")) }
}

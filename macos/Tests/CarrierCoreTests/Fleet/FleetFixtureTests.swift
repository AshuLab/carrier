import Foundation
import Testing

@testable import CarrierCore

// The fixture host's `getEngineSetup` and `createEngineConfig` over the sessions socket, against its scratch home.

private func newFleet() throws -> (server: FixtureServer, host: SessionsClient) {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, noEngineConfig: true)
    return (server, SessionsClient(socketPath: { server.sessionsSocketPath }))
}

private func refusal(_ request: CreateEngineConfig, on host: SessionsClient) async throws -> Refusal {
    do { _ = try await host.createEngineConfig(request) } catch ControlError.remote(let refusal) { return refusal }
    throw FixtureError.socket("the request was not refused")
}

@Test func theFixtureHostSaysWhoGhIsAndOffersTwoBots() async throws {
    let (server, host) = try newFleet()
    defer { server.stop() }
    let setup = try await host.engineSetup()
    #expect(setup.login == fixtureGhLogin && setup.login == "diegog")
    #expect(setup.forge.installed && setup.forge.registry == .found && setup.forge.agents.count == 2)
}

@Test func withoutAnEngineFileTheFixtureSaysSoAndNothingListensOnTheEnginesSocket() async throws {
    let (server, host) = try newFleet()
    defer { server.stop() }
    #expect(ControlClient.connect(path: server.socketPath, timeout: 1) == nil)
    #expect(try await host.engineConfig().exists == false)
    #expect(FileManager.default.fileExists(atPath: CarrierPlaces(folder: server.home).engineConfig) == false)
}

@Test func theFixtureHostMakesTheFileFromTheSetupOnceAndTheNextRequestIsRefused() async throws {
    let (server, host) = try newFleet()
    defer { server.stop() }
    let setup = try await host.engineSetup()
    let bot = try #require(setup.forge.agents.first).name
    let repo = try #require(await host.listProjects().compactMap(\.repo).first)
    let request = CreateEngineConfig(author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .bot(bot), provider: "codex"), repos: [repo])
    #expect(try await host.createEngineConfig(request).engine == .notRunning)
    let read = try await host.engineConfig()
    #expect(read.exists)
    let file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CarrierPlaces(folder: server.home).engineConfig))) as? [String: Any])
    #expect((file["repos"] as? [[String: Any]])?.compactMap { $0["name"] as? String } == [repo])
    #expect(((file["agents"] as? [String: Any])?["reviewer"] as? [String: Any])?["profile"] as? String == bot)
    let again = try await refusal(request, on: host)
    #expect(again.has("config.problem") && again.params["path"] == .string("(file)") && again.params["problem"] == .string("alreadySetUp"))
    #expect(fleetCreateOutcome(again) == .alreadySetUp)
}

@Test func theFixtureHostRefusesARepoThatIsNotAProjectAndAnAccountThatIsNotInProvidersAndWritesNothing() async throws {
    let (server, host) = try newFleet()
    defer { server.stop() }
    let file = CarrierPlaces(folder: server.home).engineConfig
    let bad = CreateEngineConfig(author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .gh, provider: "codex"), repos: ["nobody/nothing"])
    let notAProject = try await refusal(bad, on: host)
    #expect(notAProject.params["path"] == .string("repos[0]") && notAProject.params["problem"] == .string("notAProject"))
    let account = try await refusal(CreateEngineConfig(author: .init(identity: .gh, provider: "ghost"), reviewer: .init(identity: .gh, provider: "codex"), repos: []), on: host)
    #expect(account.params["path"] == .string("agents.author.provider") && account.params["problem"] == .string("invalid"))
    let notARepo = try await refusal(CreateEngineConfig(author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .gh, provider: "codex"), repos: ["not a repo"]), on: host)
    #expect(notARepo.params["problem"] == .string("notARepo"))
    #expect(FileManager.default.fileExists(atPath: file) == false)
}

@Test func theFixtureHostRefusesMoreThanFiveHundredReposAsAnInvalidRequest() async throws {
    let (server, host) = try newFleet()
    defer { server.stop() }
    let many = CreateEngineConfig(author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .gh, provider: "codex"), repos: (0...500).map { "a/r\($0)" })
    #expect(try await refusal(many, on: host).has("request.invalid"))
}

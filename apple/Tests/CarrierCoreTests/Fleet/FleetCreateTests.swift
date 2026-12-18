import Foundation
import Testing

@testable import CarrierCore

// `createEngineConfig` and `getEngineSetup`: the goldens the host's tests write are what the app encodes and decodes, and the refusals are told apart by what the wizard does about them.

private let fixtures = testPaths().fixtures

private func golden(_ name: String) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixtures.appendingPathComponent(name))) as? [String: Any])
}

let goldenCreate = CreateEngineConfig(author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .bot("nova"), provider: "codex"), repos: ["acme/web"])
let goldenCreateWithLead = CreateEngineConfig(
    author: .init(identity: .gh, provider: "claude"), reviewer: .init(identity: .bot("nova"), provider: "codex"), leadReviewer: .init(identity: .bot("artanis-agent"), provider: "agy"), repos: [])

@Test func theRequestIsEncodedAsTheGoldensOfTheHostSayWithAndWithoutALead() throws {
    for (file, request) in [("engine-create-config.json", goldenCreate), ("engine-create-config-lead.json", goldenCreateWithLead)] {
        let wanted = try #require(golden(file)["request"] as? NSDictionary)
        let encoded = try #require(JSONSerialization.jsonObject(with: request.request) as? NSDictionary)
        #expect(encoded == wanted, Comment(rawValue: file))
    }
}

@Test func theRequestAsCarrierConfigReadsItIsOneLineAndTheSocketsFieldsFollowTheCommand() {
    #expect(goldenCreate.request.last == UInt8(ascii: "\n") && goldenCreate.request.filter { $0 == UInt8(ascii: "\n") }.count == 1)
    #expect(goldenCreate.fields.hasPrefix(",\"author\":") && goldenCreate.fields.contains("\"repos\":[\"acme/web\"]") && goldenCreate.fields.contains("leadReviewer") == false)
}

@Test func theSetupReplyIsReadFromItsGolden() throws {
    let data = try Data(contentsOf: fixtures.appendingPathComponent("engine-get-setup.json")).dataOf("reply", "data")
    let setup = try JSONDecoder().decode(EngineSetupRead.self, from: data)
    #expect(setup.login == "diego" && setup.forge.installed && setup.forge.registry == .found)
    #expect(setup.forge.agents == [ForgeAgentsRead.Agent(name: "artanis-agent", label: "Artanis", appId: "123456"), ForgeAgentsRead.Agent(name: "nova")] || setup.forge.agents.map(\.name) == ["artanis-agent", "nova"])
    let bare = try JSONDecoder().decode(EngineSetupRead.self, from: Data(#"{"forge":{"installed":false,"registry":"newer","agents":[]}}"#.utf8))
    #expect(bare.login == nil && bare.forge.registry == .unreadable)
}

@Test func theCreatedReplyIsTheEnginesAnswerToAFileThatIsNew() throws {
    let data = try Data(contentsOf: fixtures.appendingPathComponent("engine-create-config.json")).dataOf("reply", "data")
    #expect(try JSONDecoder().decode(EngineConfigReply.self, from: data).engine == .notRunning)
}

@Test func aRefusalIsToldApartByWhatTheWizardDoesAboutIt() {
    func refused(_ code: String, _ path: String? = nil, _ problem: String? = nil) -> Refusal {
        Refusal(code: code, params: ["path": path, "problem": problem].compactMapValues { $0.map(TextParam.string) }, text: "words")
    }
    #expect(fleetCreateOutcome(refused("config.problem", "(file)", "alreadySetUp")) == .alreadySetUp)
    #expect(fleetCreateOutcome(refused("request.invalid")) == .hostOlder)
    for (path, problem) in [("repos[0]", "notAProject"), ("agents.author.provider", "invalid"), ("agents.reviewer.model", "empty"), ("(providers.json)", "invalid")] {
        #expect(fleetCreateOutcome(refused("config.problem", path, problem)) == .refused(path: path, problem: problem, refused("config.problem", path, problem)))
    }
    #expect(fleetCreateOutcome(refused("session.busy")) == .failed(refused("session.busy")))
    #expect(fleetCreateOutcome(refused("config.problem")) == .failed(refused("config.problem")))
}

private final class CreateHost: SessionsHost, @unchecked Sendable {
    var answer: Result<EngineConfigReply, Error>
    private(set) var asked: [CreateEngineConfig] = []
    init(_ answer: Result<EngineConfigReply, Error>) { self.answer = answer }
    func createEngineConfig(_ request: CreateEngineConfig) async throws -> EngineConfigReply {
        asked.append(request)
        return try answer.get()
    }
    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}
}

@Test func finishAsksTheHostOnceAndTellsHowItWent() async {
    let saved = CreateHost(.success(EngineConfigReply(engine: .notRunning)))
    #expect(await createFleetConfig(goldenCreate, on: saved) == .created(.notRunning) && saved.asked == [goldenCreate])
    let taken = CreateHost(.failure(ControlError.remote(Refusal(code: "config.problem", params: ["path": "(file)", "problem": "alreadySetUp"], text: "taken"))))
    #expect(await createFleetConfig(goldenCreate, on: taken) == .alreadySetUp)
    let old = CreateHost(.failure(ControlError.remote(Refusal(code: "request.invalid", text: "invalid request"))))
    #expect(await createFleetConfig(goldenCreate, on: old) == .hostOlder)
    #expect(await createFleetConfig(goldenCreate, on: CreateHost(.failure(ControlError.closed))) == .failed(.hostNotAnswering))
    #expect(await createFleetConfig(goldenCreate, on: CreateHost(.failure(ControlError.timeout))) == .failed(.hostTookTooLong))
}

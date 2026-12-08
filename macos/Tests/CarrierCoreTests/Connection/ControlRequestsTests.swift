import Foundation
import Testing
@testable import CarrierCore

private let all = ["sessions", "events", "epic", "files"]
private let execution = "a1b2c3d4-0001-4000-8000-000000000001"

private func connect(_ engine: FixtureEngine) throws -> ControlClient {
    let client = try #require(ControlClient.connect(path: engine.path))
    _ = try client.hello()
    return client
}

@Test func theFourRequestsDecodeTheGoldenRepliesAndSendTheirFields() throws {
    let engine = FixtureEngine(capabilities: all)
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(try client.sessions(repo: "acme/web", issue: 12)?.sessions.count == 8)
    #expect(try client.events(executionId: execution, after: 5, limit: 50)?.next == 122)
    #expect(try client.epic(repo: "acme/web", issue: 12)?.branch == "feat/issue-12/epic")
    #expect(try client.files(repo: "acme/web", issue: 12, executionId: execution)?.sections.count == 4)
    #expect(try client.files(repo: "acme/web", issue: 12) != nil)

    let sent = engine.requests
    #expect(sent.map { $0["cmd"] as? String } == ["sessions", "events", "epic", "files", "files"])
    #expect(sent[0]["repo"] as? String == "acme/web" && sent[0]["issue"] as? Int == 12)
    #expect(sent[1]["executionId"] as? String == execution && sent[1]["after"] as? Int == 5 && sent[1]["limit"] as? Int == 50)
    #expect(sent[3]["executionId"] as? String == execution)
    #expect(sent[4]["executionId"] == nil)
    // each of the five replies was parsed once, as it was read
    #expect(client.repliesParsedOnce == 5)
}

@Test func anErrorReplyThrowsAndMarksOnlyThatCapabilityUnavailable() throws {
    let engine = FixtureEngine(capabilities: all, fail: ["epic"])
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(throws: ControlError.remote(.words("internal error"))) { try client.epic(repo: "acme/web", issue: 12) }
    #expect(client.capabilities == [.sessions, .events, .files])
    // not asked again, and the others still answer
    #expect(try client.epic(repo: "acme/web", issue: 12) == nil)
    #expect(engine.commands == ["epic"])
    #expect(try client.sessions(repo: "acme/web", issue: 12) != nil)

    // the next hello, on a new connection, brings it back
    #expect(try connect(engine).capabilities.contains(.epic))
}

@Test func aReplyThatDoesNotDecodeMarksTheCapabilityUnavailable() throws {
    let engine = FixtureEngine(capabilities: all, garbage: ["files"])
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(throws: ControlError.badLine) { try client.files(repo: "acme/web", issue: 12) }
    #expect(try client.files(repo: "acme/web", issue: 12) == nil)
    #expect(engine.commands == ["files"])
}

@Test func nothingIsSentForACapabilityTheHelloLeftOut() throws {
    let engine = FixtureEngine(capabilities: ["epic"])
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(try client.sessions(repo: "acme/web", issue: 12) == nil)
    #expect(try client.events(executionId: execution) == nil)
    #expect(try client.files(repo: "acme/web", issue: 12) == nil)
    _ = try client.epic(repo: "acme/web", issue: 12)
    #expect(engine.commands == ["epic"])
}

@Test(arguments: ["", "acme", "acme/web/x", "../web", "acme/..", "a\"b/web", "acme/we b", "acme/web\n", "é/web"])
func aRepoThatIsNotOwnerSlashNameIsRefusedBeforeItIsSent(repo: String) throws {
    let engine = FixtureEngine(capabilities: all)
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(throws: ControlError.remote(.epicInvalid)) { try client.epic(repo: repo, issue: 1) }
    #expect(throws: ControlError.remote(.epicInvalid)) { try client.sessions(repo: repo, issue: 1) }
    #expect(throws: ControlError.remote(.epicInvalid)) { try client.files(repo: repo, issue: 1) }
    #expect(engine.commands.isEmpty)
    #expect(client.capabilities.count == 4)
}

@Test func anIssueExecutionIdOrRangeThatIsNotValidIsRefusedBeforeItIsSent() throws {
    let engine = FixtureEngine(capabilities: all)
    defer { engine.stop() }
    let client = try connect(engine)

    #expect(throws: ControlError.self) { try client.epic(repo: "acme/web", issue: 0) }
    #expect(throws: ControlError.self) { try client.events(executionId: "not-a-uuid") }
    #expect(throws: ControlError.self) { try client.events(executionId: execution, limit: 201) }
    #expect(throws: ControlError.self) { try client.events(executionId: execution, after: -1) }
    #expect(throws: ControlError.self) { try client.files(repo: "acme/web", issue: 1, executionId: "x\"y") }
    #expect(engine.commands.isEmpty)
}

@Test func fileDiffSendsTheCardAndThePathOnlyToAnEngineThatAnnouncesIt() throws {
    let reply = #"{"rows":[{"sign":"@","text":"@@ -1 +1 @@"},{"sign":"+","text":"x"}],"truncated":false,"note":null}"#
    let engine = FixtureEngine(capabilities: ["files", "fileDiff"], replies: ["fileDiff": reply])
    defer { engine.stop() }
    let client = try connect(engine)

    let diff = try client.fileDiff(repo: "acme/web", issue: 12, section: "slice-121", path: "src/a \"b\".ts")
    #expect(diff == FileDiffReply(rows: [.init(sign: "@", text: "@@ -1 +1 @@"), .init(sign: "+", text: "x")], truncated: false, note: nil))
    let sent = try #require(engine.requests.first)
    #expect(sent["cmd"] as? String == "fileDiff" && sent["repo"] as? String == "acme/web" && sent["issue"] as? Int == 12)
    #expect(sent["section"] as? String == "slice-121" && sent["path"] as? String == "src/a \"b\".ts")
    #expect(Set(sent.keys) == ["id", "cmd", "repo", "issue", "section", "path"])

    // an empty or oversize section or path never leaves
    #expect(throws: ControlError.self) { try client.fileDiff(repo: "acme/web", issue: 12, section: "", path: "a") }
    #expect(throws: ControlError.self) { try client.fileDiff(repo: "acme/web", issue: 12, section: "slice-1", path: String(repeating: "p", count: 501)) }
    #expect(engine.commands == ["fileDiff"])

    let older = FixtureEngine(capabilities: ["files"])
    defer { older.stop() }
    #expect(try connect(older).fileDiff(repo: "acme/web", issue: 12, section: "slice-121", path: "a.ts") == nil)
    #expect(older.commands.isEmpty)
}

@Test func aRefusedFileDiffIsAboutThatFileAndKeepsTheCapability() throws {
    let engine = FixtureEngine(capabilities: ["fileDiff"], fail: ["fileDiff"])
    defer { engine.stop() }
    let client = try connect(engine)
    #expect(throws: ControlError.self) { try client.fileDiff(repo: "acme/web", issue: 12, section: "slice-121", path: "a.ts") }
    #expect(throws: ControlError.self) { try client.fileDiff(repo: "acme/web", issue: 12, section: "slice-121", path: "b.ts") }
    #expect(engine.commands == ["fileDiff", "fileDiff"])
    #expect(client.capabilities.contains(.fileDiff))
}

// MARK: reload

@Test func reloadSendsTheRequestWithNoFieldsOnlyToAnEngineThatListsIt() throws {
    let engine = FixtureEngine(capabilities: ["reload"], replies: ["reload": "null"])
    defer { engine.stop() }
    #expect(try connect(engine).reload())
    #expect(engine.requests.count == 1 && Set(engine.requests[0].keys) == ["id", "cmd"] && engine.commands == ["reload"])

    let older = FixtureEngine(capabilities: all)
    defer { older.stop() }
    #expect(try connect(older).reload() == false)
    #expect(older.commands.isEmpty)
}

@Test func aRefusedReloadThrowsTheEnginesWordsAndLeavesTheCapability() throws {
    let engine = FixtureEngine(capabilities: ["reload"], fail: ["reload"])
    defer { engine.stop() }
    let client = try connect(engine)
    #expect(throws: ControlError.remote(.words("internal error"))) { try client.reload() }
    #expect(client.capabilities == [.reload])
}

@Test func theOneFunctionSaysAppliedWhenTheEngineReloadedAndItsProblemWhenItDidNot() {
    let engine = FixtureEngine(capabilities: ["reload"], replies: ["reload": "null"])
    defer { engine.stop() }
    #expect(reloadEngine(socketPath: engine.path) == .applied && engine.commands == ["reload"])

    let refusing = FixtureEngine(capabilities: ["reload"], fail: ["reload"])
    defer { refusing.stop() }
    #expect(reloadEngine(socketPath: refusing.path) == .refused(.words("internal error")))
}

@Test func anEngineThatSaysHelloAndThenLeavesIsOneThatDidNotAnswerAndIsNotTakenForOneThatApplied() {
    let hello = "{\"event\":\"hello\",\"protocol\":1,\"pid\":42,\"startedAt\":1000,\"version\":\"0.2.0\",\"capabilities\":[\"reload\"]}\n"
    let leaving = TestServer { $0.send(hello) }
    defer { leaving.stop() }
    #expect(reloadEngine(socketPath: leaving.path) == .noAnswer)
    #expect(reloadWords(.noAnswer, bundle: english.bundle, locale: english.locale) != nil && reloadWords(.refused(.words("x")), bundle: english.bundle, locale: english.locale) == "Saved, but Carrier kept its settings: x")
    #expect(reloadWords(.applied, bundle: english.bundle, locale: english.locale) == nil && reloadWords(.nobody, bundle: english.bundle, locale: english.locale) != nil)
}

@Test func withNoEngineOrOneThatDoesNotListReloadTheFunctionSendsNothingAndIsNotAnError() {
    #expect(reloadEngine(socketPath: "/tmp/carrier-no-such-engine.sock") == .nobody)
    // a running engine that cannot reload is told apart from a stopped Carrier: the page says it reads the files when it restarts
    let older = FixtureEngine(capabilities: all)
    defer { older.stop() }
    #expect(reloadEngine(socketPath: older.path) == .unsupported && older.commands.isEmpty)
}

@Test func theForkRequestGoesOnlyWhileTheHelloListsIt() throws {
    let listing = FixtureEngine(capabilities: ["fork"], replies: ["fork": "{\"session\":{\"id\":\"a\"}}"])
    defer { listing.stop() }
    #expect(try connect(listing).request("fork", requires: .fork, fields: ",\"eventId\":1") != nil)
    #expect(listing.commands == ["fork"])

    let older = FixtureEngine(capabilities: ["epic"])
    defer { older.stop() }
    #expect(try connect(older).request("fork", requires: .fork) == nil)
    #expect(older.commands.isEmpty)
}

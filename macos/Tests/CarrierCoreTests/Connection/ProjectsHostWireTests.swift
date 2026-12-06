import Foundation
import Testing
@testable import CarrierCore

// The requests that read or change what a project's host keeps (icon image, delete of the folder, watch): each goes out as its golden says (`chat-edit-projects.json` and `engine-*-project.json`, written by the
// TypeScript tests), only to a host whose hello lists its capability, and its reply decodes into what the model shows.

private let fixtures = testPaths().fixtures

private func golden(_ file: String, _ key: String? = nil) throws -> (request: [String: Any], reply: [String: Any]) {
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixtures.appendingPathComponent(file))) as? [String: Any])
    let entry = try #require(key.map { object[$0] as? [String: Any] } ?? object)
    return (try #require(entry["request"] as? [String: Any]), try #require(entry["reply"] as? [String: Any]))
}

private final class Wire: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [[String: Any]] = []
    func add(_ request: [String: Any]) { lock.withLock { lines.append(request) } }
    var sent: [[String: Any]] { lock.withLock { lines } }
}

/// A host that lists `capabilities` and answers each request with `reply` (its `ok`, `data` or `error`), recording what it was sent without the id.
private func serve(_ capabilities: String, reply: [String: Any], wire: Wire) -> TestServer {
    TestServer { connection in
        connection.send("{\"event\":\"hello\",\"protocol\":1,\"pid\":42,\"startedAt\":1000,\"version\":\"x\",\"capabilities\":[\(capabilities)]}\n")
        while let line = connection.readLine(), var request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let id = request.removeValue(forKey: "id") as? Int {
            wire.add(request)
            var answer = reply
            answer["id"] = id
            connection.send(String(decoding: (try? JSONSerialization.data(withJSONObject: answer)) ?? Data(), as: UTF8.self) + "\n")
        }
    }
}

@Test(arguments: ["setProjectIconImage", "setProjectIconImageReplace"]) func theIconImageGoesOutAsItsGoldenSaysAndTheSavedEntryIsTheReply(name: String) async throws {
    let (request, reply) = try golden("chat-edit-projects.json", name)
    let wire = Wire()
    let server = serve("\"projectIcons\"", reply: reply, wire: wire)
    defer { server.stop() }
    let encoded = try #require(request["data"] as? String), mimeName = try #require(request["mime"] as? String), path = try #require(request["path"] as? String)
    let data = try #require(Data(base64Encoded: encoded))
    let mime = try #require(ProjectIconImage.Mime(rawValue: mimeName))
    try await SessionsClient(socketPath: { server.path }).setProjectIconImage(path: path, image: ProjectIconImage(mime: mime, data: data))
    #expect(wire.sent.count == 1 && wire.sent[0] as NSDictionary == request as NSDictionary)
}

@Test func aRefusedIconImageIsTheHostsRefusalWithItsCodeAndNothingIsSentToAHostThatLacksTheCapability() async throws {
    let (request, reply) = try golden("chat-edit-projects.json", "refusedImage")
    let wire = Wire()
    let server = serve("\"projectIcons\"", reply: reply, wire: wire)
    defer { server.stop() }
    let encoded = try #require(request["data"] as? String)
    let image = ProjectIconImage(mime: .jpeg, data: try #require(Data(base64Encoded: encoded)))
    let host = SessionsClient(socketPath: { server.path })
    await #expect(throws: ControlError.remote(Refusal.read(reply))) { try await host.setProjectIconImage(path: "/Users/example/work/gamma", image: image) }
    #expect(Refusal.read(reply).code == "project.imageNotAllowed")

    // a host that does not list `projectIcons` is told it is older, and what is over the host's limit is never sent
    let older = Wire()
    let old = serve("\"projects\"", reply: reply, wire: older)
    defer { old.stop() }
    await #expect(throws: ControlError.remote(.projectsNeedNewerHost)) { try await SessionsClient(socketPath: { old.path }).setProjectIconImage(path: "/p", image: image) }
    #expect(older.sent.isEmpty)
}

@Test func theIconImageOfAProjectDecodesFromBase64AndNoImageIsNil() async throws {
    let bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
    let wire = Wire()
    let server = serve("\"projectIcons\"", reply: ["ok": true, "data": ["image": ["mime": "image/png", "data": bytes.base64EncodedString()]]], wire: wire)
    defer { server.stop() }
    let image = try await SessionsClient(socketPath: { server.path }).getProjectIconImage(path: "/p/app")
    #expect(image == ProjectIconImage(mime: .png, data: bytes))
    #expect(wire.sent.count == 1 && wire.sent[0] as NSDictionary == ["cmd": "getProjectIconImage", "path": "/p/app"] as NSDictionary)

    let none = serve("\"projectIcons\"", reply: ["ok": true, "data": ["image": NSNull()]], wire: Wire())
    defer { none.stop() }
    #expect(try await SessionsClient(socketPath: { none.path }).getProjectIconImage(path: "/p/app") == nil)
}

@Test func deletingAProjectsFolderAsksTheHostAndReadsWhatBlocksItOrWhatWentAndWhatWasLeft() async throws {
    let blocked: [String: Any] = ["ok": true, "data": ["deleted": false, "blockers": [
        ["path": "/p/app", "kind": "main", "reason": "uncommitted"], ["path": "/w/a", "kind": "worktree", "reason": "sessionOpen"], ["path": "/w/b", "kind": "worktree", "reason": "notPushed"],
    ]]]
    let wire = Wire()
    let server = serve("\"deleteProjectFolder\"", reply: blocked, wire: wire)
    defer { server.stop() }
    #expect(try await SessionsClient(socketPath: { server.path }).deleteProjectFolder(path: "/p/app") == .blocked([
        .init(path: "/p/app", kind: .main, reason: .uncommitted), .init(path: "/w/a", kind: .worktree, reason: .sessionOpen), .init(path: "/w/b", kind: .worktree, reason: .notPushed),
    ]))
    #expect(wire.sent.count == 1 && wire.sent[0] as NSDictionary == ["cmd": "deleteProjectFolder", "path": "/p/app"] as NSDictionary)

    let done: [String: Any] = ["ok": true, "data": ["deleted": true, "path": "/p/app", "removedWorktrees": ["/w/a"], "leftWorktrees": [["path": "/me/fix", "kind": "own"]]]]
    let gone = serve("\"deleteProjectFolder\"", reply: done, wire: Wire())
    defer { gone.stop() }
    #expect(try await SessionsClient(socketPath: { gone.path }).deleteProjectFolder(path: "/p/app") == .deleted(path: "/p/app", removedWorktrees: ["/w/a"], leftWorktrees: [.init(path: "/me/fix", kind: .own)]))

    // a host that lacks the capability is told it is older and sent nothing
    let older = Wire()
    let old = serve("\"projects\"", reply: done, wire: older)
    defer { old.stop() }
    await #expect(throws: ControlError.remote(.projectsNeedNewerHost)) { _ = try await SessionsClient(socketPath: { old.path }).deleteProjectFolder(path: "/p/app") }
    #expect(older.sent.isEmpty)
}

@Test(arguments: [("engine-watch-project.json", true, ["AshuLab/carrier", "acme/web", "new/one"]), ("engine-unwatch-project.json", false, ["AshuLab/carrier"])])
func watchingAndUnwatchingGoOutAsTheirGoldensSayAndTheReplyIsTheListAsSavedWithWhatTheEngineDid(file: String, on: Bool, repos: [String]) async throws {
    let (request, reply) = try golden(file)
    let wire = Wire()
    let server = serve("\"engineConfig\"", reply: reply, wire: wire)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.path })
    let repo = try #require(request["repo"] as? String)
    let saved = on ? try await host.watchProject(repo) : try await host.unwatchProject(repo)
    #expect(saved == WatchedReposSaved(repos: repos, outcome: .applied))
    #expect(wire.sent.count == 1 && wire.sent[0] as NSDictionary == request as NSDictionary)

    // what is not a repository is never sent, and a host without the capability is told it cannot do it
    await #expect(throws: ControlError.remote(.repoInvalid("../x"))) { _ = try await host.watchProject("../x") }
    let older = Wire()
    let old = serve("\"projects\"", reply: reply, wire: older)
    defer { old.stop() }
    await #expect(throws: ControlError.remote(.configNeedsNewerHost)) { _ = try await SessionsClient(socketPath: { old.path }).watchProject(repo) }
    #expect(older.sent.isEmpty)
}

@Test func theWatchedRepositoriesOfAHostDecodeFromItsGolden() async throws {
    let (request, reply) = try golden("engine-list-watched-repos.json")
    let wire = Wire()
    let server = serve("\"engineConfig\"", reply: reply, wire: wire)
    defer { server.stop() }
    #expect(try await SessionsClient(socketPath: { server.path }).listWatchedRepos() == WatchedRepos(repos: ["AshuLab/carrier", "acme/web"], engineRunning: true))
    #expect(wire.sent.count == 1 && wire.sent[0] as NSDictionary == request as NSDictionary)
}

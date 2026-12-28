import Foundation
import Testing
@testable import CarrierCore

// What a message that names a host asks before it goes (docs/adr/server/0120), against a host on loopback that stands for the session's server.

private let miniId = "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d"
private let named = [MessageReference.host(miniId, name: "Mac mini", token: "@Mac mini")]

/// The server of a session ("Studio") and a linked "Mac mini" whose address and token the app keeps.
@MainActor private struct Linked {
    let server: RemoteHostServer
    let permissions: HostPermissions
    let session: String

    init(token: String = "secret") throws {
        server = try RemoteHostServer(.serving(version: "9.9.9"))
        server.setAllowed()
        let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore())
        session = try registry.add(name: "Studio", address: server.url, token: "").id.uuidString
        try registry.add(name: "Mac mini", address: "ws://127.0.0.1:1", token: token, serverId: miniId)
        permissions = HostPermissions(connections: HostConnections(registry: registry, links: { SessionsLink(address: $0, pace: { 1 }, looking: { true }, safety: { _ in 20 }, log: { _ in }) }))
    }

    func clear(answering answer: HostPermissions.Answer) async -> Bool {
        let going = Task { await permissions.clear(named, on: session) }
        while permissions.question == nil { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(permissions.question == HostPermissions.Question(server: "Studio", host: "Mac mini"))
        permissions.answer(answer)
        return await going.value
    }
}

private func kept(hasToken: Bool) -> String { #"[{"serverId":"\#(miniId)","name":"Mac mini","address":"ws://127.0.0.1:1","hasToken":\#(hasToken)}]"# }

@MainActor @Test(.timeLimit(.minutes(1))) func yesGivesTheServerTheHostAndThenTheMessageGoes() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    #expect(await linked.clear(answering: .allow))
    #expect(linked.server.allowRequests == [["name": "Mac mini", "address": "ws://127.0.0.1:1", "serverId": miniId, "token": "secret"]])
    #expect(linked.permissions.failure == nil && linked.permissions.question == nil)
}

@MainActor @Test(.timeLimit(.minutes(1))) func noSendsTheMessageWithNothingGivenAndClosingSendsNothing() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    #expect(await linked.clear(answering: .decline))
    #expect(await linked.clear(answering: .cancel) == false)
    #expect(linked.server.allowRequests.isEmpty)
}

@MainActor @Test(.timeLimit(.minutes(1))) func anAllowedHostIsNotAskedAboutAndItsTokenIsSentAgain() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    linked.server.setAllowed(kept(hasToken: true))
    #expect(await linked.permissions.clear(named, on: linked.session))
    #expect(linked.server.allowRequests.map { $0["token"] } == ["secret"])

    let open = try Linked(token: "")
    defer { open.server.stop() }
    open.server.setAllowed(kept(hasToken: false))
    #expect(await open.permissions.clear(named, on: open.session))
    #expect(open.server.allowRequests.isEmpty)
}

@MainActor @Test(.timeLimit(.minutes(1))) func aServerThatCannotReachTheHostSaysWhyAndTheMessageStillGoes() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    linked.server.setAllowed(refusal: "host.unreachable")
    #expect(await linked.clear(answering: .allow))
    #expect(linked.permissions.failure?.reason.code == "host.unreachable" && linked.permissions.failure?.host == "Mac mini")

    // a host allowed before keeps its permission: only a refused token is told
    linked.permissions.failure = nil
    linked.server.setAllowed(kept(hasToken: true), refusal: "host.unreachable")
    #expect(await linked.permissions.clear(named, on: linked.session))
    #expect(linked.permissions.failure == nil)
    linked.server.setAllowed(kept(hasToken: true), refusal: "host.token")
    #expect(await linked.permissions.clear(named, on: linked.session))
    #expect(linked.permissions.failure?.reason.code == "host.token")
}

@MainActor @Test(.timeLimit(.minutes(1))) func aMessageThatNamesNoHostAsksTheServerNothing() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    #expect(await linked.permissions.clear([.agent("claude", token: "@claude")], on: linked.session))
    #expect(linked.server.asks("allowedHosts") == 0)
}

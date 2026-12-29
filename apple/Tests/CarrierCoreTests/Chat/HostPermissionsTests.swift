import Foundation
import Testing
@testable import CarrierCore

// What a message that names a host asks before it goes (docs/adr/server/0126), against a host on loopback that stands for the session's server.

private let miniId = "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d"
private let linuxId = "9a1d2c3b-4e5f-4061-8728-394a5b6c7d8e"
private let named = [MessageReference.host(miniId, name: "Mac mini", token: "@Mac mini")]

/// The server of a session ("Studio") and a linked "Mac mini" whose address and token the app keeps.
@MainActor private struct Linked {
    let server: RemoteHostServer
    let permissions: HostPermissions
    let connections: HostConnections
    let session: String
    /// What the box holds, and how many times it was told to drop its hosts.
    let box = Box()

    init(token: String = "secret", takesHosts: Bool = true, thisMac: Bool = true) throws {
        server = try RemoteHostServer(.serving(version: "9.9.9"))
        if takesHosts { server.setAllowed() }
        let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: thisMac)
        session = try registry.add(name: "Studio", address: server.url, token: "").id.uuidString
        try registry.add(name: "Mac mini", address: "ws://127.0.0.1:1", token: token, serverId: miniId)
        try registry.add(name: "Linux box", address: "ws://127.0.0.1:2", token: token, serverId: linuxId)
        connections = HostConnections(registry: registry, links: { SessionsLink(address: $0, pace: { 1 }, looking: { true }, safety: { _ in 20 }, log: { _ in }) })
        permissions = HostPermissions(connections: connections)
    }

    /// What a box does on Return: true when it is to send.
    func send() async -> Bool { await permissions.clear(on: session, box: { box.message }, dropHosts: { box.drops += 1 }) }

    func asked(about host: String = "Mac mini") async {
        while permissions.question?.host != host { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(permissions.question == HostPermissions.Question(server: "Studio", host: host))
    }

    func clear(answering answer: HostPermissions.Answer, meanwhile: () -> Void = {}) async -> Bool {
        let going = Task { await send() }
        await asked()
        meanwhile()
        permissions.answer(answer)
        return await going.value
    }
}

@MainActor private final class Box {
    var message = BoxMessage(text: "@Mac mini build it", references: named)
    var drops = 0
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
    #expect(await linked.send())
    #expect(linked.server.allowRequests.map { $0["token"] } == ["secret"])

    let open = try Linked(token: "")
    defer { open.server.stop() }
    open.server.setAllowed(kept(hasToken: false))
    #expect(await open.send())
    #expect(open.server.allowRequests.isEmpty)
}

@MainActor @Test(.timeLimit(.minutes(1))) func aServerThatCannotReachTheHostSaysWhyAndTheMessageStillGoes() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    linked.server.setAllowed(refusal: "host.unreachable")
    #expect(await linked.clear(answering: .allow))
    #expect(linked.permissions.failure?.missed.map(\.reason.code) == ["host.unreachable"] && linked.permissions.failure?.hosts == "Mac mini")

    // a host allowed before keeps its permission: only a refused token is told
    linked.permissions.failure = nil
    linked.server.setAllowed(kept(hasToken: true), refusal: "host.unreachable")
    #expect(await linked.send())
    #expect(linked.permissions.failure == nil)
    linked.server.setAllowed(kept(hasToken: true), refusal: "host.token")
    #expect(await linked.send())
    #expect(linked.permissions.failure?.missed.map(\.reason.code) == ["host.token"])
}

@MainActor @Test(.timeLimit(.minutes(1))) func aMessageThatNamesNoHostAsksTheServerNothing() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    linked.box.message = BoxMessage(text: "@claude", references: [.agent("claude", token: "@claude")])
    #expect(await linked.send())
    #expect(linked.server.asks("allowedHosts") == 0)
}

@MainActor @Test(.timeLimit(.minutes(1))) func aBoxThatHoldsSomethingElseAfterTheWaitKeepsIt() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    let sent = linked.box.message
    let changes = [
        BoxMessage(text: sent.text + " now", references: sent.references),
        BoxMessage(text: sent.text, references: []),
        BoxMessage(text: sent.text, references: sent.references, files: ["a"]),
        BoxMessage(text: sent.text, references: sent.references, ready: false),
        BoxMessage(text: sent.text, references: sent.references, quote: "a passage"),
    ]
    for change in changes {
        linked.box.message = sent
        #expect(await linked.clear(answering: .decline) { linked.box.message = change } == false)
    }
    linked.box.message = sent
    #expect(await linked.clear(answering: .decline))
}

@MainActor @Test(.timeLimit(.minutes(1))) func aWindowThatGoesSettlesTheQuestionAsCancel() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    let asked = Task { await linked.send() }
    await linked.asked()
    linked.permissions.close()
    #expect(await asked.value == false && linked.permissions.question == nil)

    // closed while the host was still being tried: nothing is asked
    let trying = Task { await linked.send() }
    while linked.server.asks("allowedHosts") < 2 { await Task.yield() }
    linked.permissions.close()
    #expect(await trying.value == false && linked.permissions.question == nil)
    #expect(linked.server.allowRequests.isEmpty)
}

@MainActor @Test(.timeLimit(.minutes(1))) func aBoxThatGoesSettlesItsQuestionAndAnotherBoxIsNotIgnored() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    let gone = Task { await linked.send() }
    await linked.asked()
    gone.cancel()
    #expect(await gone.value == false && linked.permissions.question == nil)

    // a second box while the first still waits is asked in its turn, and the first keeps its message
    let first = Task { await linked.send() }
    await linked.asked()
    linked.box.message = BoxMessage(text: "@Linux box", references: [.host(linuxId, name: "Linux box", token: "@Linux box")])
    let second = Task { await linked.send() }
    await linked.asked(about: "Linux box")
    linked.permissions.answer(.decline)
    let (kept, went) = (await first.value, await second.value)
    #expect(kept == false && went)
}

@MainActor @Test(.timeLimit(.minutes(1))) func twoHostsThatCannotBeHadAreBothTold() async throws {
    let linked = try Linked()
    defer { linked.server.stop() }
    linked.server.setAllowed(refusal: "host.unreachable")
    linked.box.message = BoxMessage(text: "@Mac mini @Linux box", references: named + [.host(linuxId, name: "Linux box", token: "@Linux box")])
    let going = Task { await linked.send() }
    await linked.asked()
    linked.permissions.answer(.allow)
    await linked.asked(about: "Linux box")
    linked.permissions.answer(.allow)
    #expect(await going.value)
    let failure = try #require(linked.permissions.failure)
    #expect(failure.missed.map(\.host) == ["Mac mini", "Linux box"])
    #expect(failure.words.contains("Mac mini: ") && failure.words.contains("Linux box: "))
}

@MainActor @Test(.timeLimit(.minutes(1))) func aServerThatTakesNoHostsIsSentTheMessageWithoutTheirReferences() async throws {
    let linked = try Linked(takesHosts: false)
    defer { linked.server.stop() }
    #expect(await linked.send())
    #expect(linked.box.drops == 1 && linked.permissions.question == nil)
    #expect(linked.server.asks("allowedHosts") == 0)
}

// The iPhone: its registry has no server of its own, and its boxes keep what they hold in the model.

@MainActor @Test(.timeLimit(.minutes(1))) func aPhonesSessionBoxGivesThePermissionToTheSessionsServerAndAQuoteTakenMeanwhileKeepsTheMessage() async throws {
    let linked = try Linked(thisMac: false)
    defer { linked.server.stop() }
    let client = try #require(linked.connections.connection(for: linked.session)).client
    let chat = ConversationModel(hosts: { _ in client }, key: SessionKey(host: linked.session, id: "a1000000-0000-4000-8000-000000000001"), folderExists: { _ in true })
    await chat.poll()
    chat.draft = "@Mac mini build it"
    chat.picked = named
    #expect(chat.boxMessage == BoxMessage(text: chat.draft, references: named))

    func send(meanwhile: () -> Void = {}) async -> Bool {
        let going = Task { await linked.permissions.clear(on: linked.session, box: { chat.boxMessage }, dropHosts: {}) }
        await linked.asked()
        meanwhile()
        linked.permissions.answer(.allow)
        return await going.value
    }
    #expect(await send { chat.quote = "a passage" } == false)
    chat.quote = nil
    #expect(await send())
    #expect(linked.server.allowRequests.last == ["name": "Mac mini", "address": "ws://127.0.0.1:1", "serverId": miniId, "token": "secret"])
}

@MainActor @Test func aNewSessionsBoxHoldsItsTagsAndItsQuoteAndIsNotReadyBeforeItCanSend() throws {
    let linked = try Linked(thisMac: false)
    defer { linked.server.stop() }
    let client = try #require(linked.connections.connection(for: linked.session)).client
    let draft = NewSessionModel(host: client, hostId: linked.session, sleep: { _ in })
    draft.text = "@Mac mini build it"
    draft.pickedReferences = named + [.host(linuxId, name: "Linux box", token: "@Linux box")]
    draft.quote = "a passage"
    #expect(draft.boxMessage == BoxMessage(text: draft.text, references: named, ready: false, quote: "a passage"))
}

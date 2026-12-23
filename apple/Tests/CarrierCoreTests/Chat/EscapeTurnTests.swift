import Foundation
import Testing
@testable import CarrierCore

@MainActor private func working(_ server: FixtureServer) async -> ConversationModel {
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "a1000000-0000-4000-8000-000000000001"), folderExists: { _ in true })
    await chat.poll()
    return chat
}

@MainActor @Test func escapeOnATurnThatAnsweredNothingGivesTheMessageBackWithItsFilesAndQuote() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let chat = await working(server)
    chat.quote = "the retry"
    chat.draft = "why\n\nAttached files:\n- /w/notes.md"
    await chat.submit()
    #expect(chat.busy && chat.draft.isEmpty)
    await chat.escapeTurn()
    #expect(chat.draft == "why" && chat.quote == "the retry" && chat.files.map(\.path) == ["/w/notes.md"])
    #expect(chat.busy == false && server.sessionsRequests["interrupt"] == 1 && server.sessionsRequests["stopTask"] == nil)
    #expect(chat.rows.contains { if case .stopped = $0 { true } else { false } })
    await chat.escapeTurn()
    #expect(server.sessionsRequests["interrupt"] == 1)
}

@MainActor @Test func escapeKeepsWhatIsInTheBoxAndGivesNothingBack() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let chat = await working(server)
    chat.draft = "why"
    await chat.submit()
    chat.draft = "and"
    await chat.escapeTurn()
    #expect(chat.draft == "and" && server.sessionsRequests["interrupt"] == 1)
}

@MainActor @Test func escapeDoesNotStopATurnWhoseApprovalArrivedAfterTheKey() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let chat = await working(server)
    chat.draft = "why"
    await chat.submit()
    server.locked {
        let session = chat.sessionId
        let last = server.chatConversations[session]?.events.last?["id"] as? Int ?? 0
        server.chatConversations[session]?.events.append(FixtureApprovals.event("permission").merging(["id": last + 1, "at": 0]) { kept, _ in kept })
    }
    await chat.poll()
    #expect(chat.busy && pendingApprovals(chat.rows).isEmpty == false)
    await chat.escapeTurn()
    #expect(server.sessionsRequests["interrupt"] == nil)
}

@MainActor @Test func escapeOnALaterTurnDoesNotGiveAnOlderMessageBack() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let chat = await working(server)
    chat.draft = "why"
    await chat.submit()
    chat.draft = "and"
    await chat.escapeTurn()
    chat.draft = ""
    server.locked {
        let at = server.chatSessions.firstIndex { $0["id"] as? String == chat.sessionId }!
        server.chatSessions[at]["state"] = "working"
    }
    await chat.poll()
    #expect(chat.busy)
    await chat.escapeTurn()
    #expect(server.sessionsRequests["interrupt"] == 2 && chat.draft.isEmpty)
}

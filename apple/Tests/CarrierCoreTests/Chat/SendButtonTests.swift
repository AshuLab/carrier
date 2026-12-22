import Foundation
import Testing
@testable import CarrierCore

@Test func anEmptyBoxStopsWhileATurnOrAgentWorkRunsAndSendsOtherwise() {
    #expect(sendButton(SendTurn(), written: false).action == .send)
    #expect(sendButton(SendTurn(running: true, whileWorking: .interrupt), written: false).action == .stop)
    #expect(sendButton(SendTurn(agentWork: true), written: false).action == .stop)
    #expect(sendButton(SendTurn(running: true, approval: true), written: false).action == .stop)
}

@Test func writtenTextFollowsTheSettingDuringATurnAndAnApprovalAlwaysQueues() {
    #expect(sendButton(SendTurn(running: true), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, whileWorking: .interrupt), written: true).action == .interrupt)
    #expect(sendButton(SendTurn(running: true, approval: true, whileWorking: .interrupt), written: true).action == .queue)
    #expect(sendButton(SendTurn(agentWork: true, whileWorking: .interrupt), written: true).action == .send)
    #expect(sendButton(SendTurn(), written: true).action == .send)
}

@Test func stopIgnoresAClickRightAfterASendAndNothingElseDoes() {
    let sent = Date(timeIntervalSince1970: 100)
    let turn = SendTurn(running: true, whileWorking: .interrupt)
    #expect(sendButton(turn, written: false, sentAt: sent, now: sent + 0.59).takesClick == false)
    #expect(sendButton(turn, written: false, sentAt: sent, now: sent + 0.6).takesClick)
    #expect(sendButton(turn, written: false, now: sent).takesClick)
    #expect(sendButton(turn, written: true, sentAt: sent, now: sent).takesClick)
}

@MainActor @Test func whileAnApprovalWaitsAMessageIsQueuedWithTheSettingOnInterruptAndTheCardStays() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "8a2e4b6d-1c3f-4d57-8e9a-0b1c2d3e4f02"))
    await chat.poll()
    let card = pendingApprovals(chat.rows).map(\.approvalId)
    #expect(card.isEmpty == false && chat.sendTurn(whileWorking: .interrupt).approval)
    chat.draft = "what does it run?"
    await chat.submit(whileWorking: .interrupt)
    await chat.poll()
    #expect(chat.queued == "what does it run?" && pendingApprovals(chat.rows).map(\.approvalId) == card)
    #expect(server.sessionsRequests["interrupt"] == nil && server.sessionsRequests["send"] == nil)
}

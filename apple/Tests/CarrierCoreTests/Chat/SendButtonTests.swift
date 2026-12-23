import Foundation
import Testing
@testable import CarrierCore

@Test func anEmptyBoxStopsWhileATurnOrAgentWorkRunsAndSendsOtherwise() {
    #expect(sendButton(SendTurn(), written: false).action == .send)
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer), written: false).action == .stop)
    #expect(sendButton(SendTurn(running: true, whileWorking: .queue), written: false).action == .stop)
    #expect(sendButton(SendTurn(running: true, whileWorking: .interrupt), written: false).action == .stop)
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer, canSteer: false, command: true), written: false).action == .stop)
    #expect(sendButton(SendTurn(agentWork: true), written: false).action == .stop)
    #expect(sendButton(SendTurn(running: true, approval: true), written: false).action == .stop)
}

@Test func writtenTextFollowsTheSettingDuringATurnAndFallsBackToQueueWhenUnsteerable() {
    #expect(sendButton(SendTurn(running: true), written: true).action == .steer)
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer), written: true).action == .steer)
    #expect(sendButton(SendTurn(running: true, whileWorking: .queue), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, whileWorking: .interrupt), written: true).action == .interrupt)
    // pending approval always queues regardless of setting
    #expect(sendButton(SendTurn(running: true, approval: true, whileWorking: .steer), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, approval: true, whileWorking: .queue), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, approval: true, whileWorking: .interrupt), written: true).action == .queue)
    // /command or older host (canSteer == false) falls back from .steer to .queue
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer, command: true), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer, canSteer: false), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer, canSteer: false, command: true), written: true).action == .queue)
    #expect(sendButton(SendTurn(running: true, whileWorking: .interrupt, canSteer: false, command: true), written: true).action == .interrupt)
    // idle or background agent work without a running turn sends normally
    #expect(sendButton(SendTurn(agentWork: true, whileWorking: .steer), written: true).action == .send)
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
    #expect(sendButton(SendTurn(running: true, whileWorking: .steer), written: true, sentAt: sent, now: sent).takesClick)
}

@MainActor @Test func whileAnApprovalWaitsAMessageIsQueuedWithTheSettingOnSteerOrInterruptAndTheCardStays() async throws {
    for mode in [WhileWorking.steer, .interrupt] {
        let server = try FixtureServer(fixtures: testPaths().fixtures.path)
        defer { server.stop() }
        let host = SessionsClient(socketPath: { server.sessionsSocketPath })
        let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "8a2e4b6d-1c3f-4d57-8e9a-0b1c2d3e4f02"))
        await chat.poll()
        let card = pendingApprovals(chat.rows).map(\.approvalId)
        #expect(card.isEmpty == false && chat.sendTurn(whileWorking: mode).approval)
        chat.draft = "what does it run?"
        #expect(sendButton(chat.sendTurn(whileWorking: mode), written: true).action == .queue)
        await chat.submit(whileWorking: mode)
        await chat.poll()
        #expect(chat.queued == "what does it run?" && pendingApprovals(chat.rows).map(\.approvalId) == card)
        #expect(server.sessionsRequests["interrupt"] == nil && server.sessionsRequests["send"] == nil)
    }
}

@MainActor @Test func sendTurnReflectsTypedCommandAndHostSteerCapability() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let chat = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: "a1000000-0000-4000-8000-000000000001"), folderExists: { _ in true })
    chat.rememberedCommands = [ChatCommand(id: "compact", name: "compact", description: "", kind: .command)]
    await chat.poll()
    chat.draft = "start"
    await chat.submit()
    #expect(chat.busy)

    chat.draft = "focus on tests"
    let plain = chat.sendTurn(whileWorking: .steer)
    #expect(plain.running && plain.canSteer && plain.command == false)
    #expect(sendButton(plain, written: true).action == .steer)

    chat.draft = "  /compact now "
    let command = chat.sendTurn(whileWorking: .steer)
    #expect(command.running && command.canSteer && command.command)
    #expect(sendButton(command, written: true).action == .queue)
}

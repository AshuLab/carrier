import Testing
@testable import CarrierCore

private func step(dictating: Bool = false, listOpen: Bool = false, walking: Bool = false, queued: Bool = false, approval: ApprovalShown? = nil, turnRunning: Bool = true) -> EscapeStep? {
    escapeStep(dictating: dictating, listOpen: listOpen, walking: walking, queued: queued, approval: approval, turnRunning: turnRunning)
}

@Test func eachEscapeDoesTheNextStepThatApplies() {
    #expect(step(dictating: true, listOpen: true, walking: true, queued: true, approval: .open) == .endDictation)
    #expect(step(listOpen: true, walking: true, queued: true, approval: .open) == .closeList)
    #expect(step(walking: true, queued: true, approval: .open) == .leaveWalk)
    #expect(step(queued: true, approval: .open) == .takeBackQueued)
    #expect(step(approval: .open) == .minimizeApproval)
    #expect(step() == .stopTurn)
    #expect(step(turnRunning: false) == nil)
}

@Test(arguments: [true, false]) func escapeNeverStopsTheTurnWhileAnApprovalWaits(turnRunning: Bool) {
    #expect(step(approval: .minimized, turnRunning: turnRunning) == nil)
    #expect(step(approval: .open, turnRunning: turnRunning) == .minimizeApproval)
}

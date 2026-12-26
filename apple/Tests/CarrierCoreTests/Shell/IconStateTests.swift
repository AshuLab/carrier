import Testing
@testable import CarrierCore

private func epic(_ status: PanelEpic.Status = .running, slices: PanelEpic.Slices? = nil) -> PanelEpic {
    PanelEpic(
        repo: "a/b", issue: 1, status: status, stage: .ship, round: nil, maxReviews: 3, blockers: 0, stageSince: 0,
        lastActivityAt: nil, issueUrl: "https://example.test/1", prUrl: nil, lastError: nil, needsHumanReason: nil,
        slices: slices, executionId: nil
    )
}

private func snapshot(_ epics: [PanelEpic] = [], problem: String? = nil) -> ConnectionState {
    .running(PanelSnapshot(
        now: 0, slots: .init(busy: 0, total: 2), queue: [], epics: epics, startedAt: 0, repos: 1, nextCheckAt: nil,
        problem: problem, paused: false, done: []
    ))
}

@Test func stoppedAndIncompatibleAreNotConnected() {
    #expect(IconState(.stopped) == IconState(connected: false))
    #expect(IconState(.incompatible(update: nil)) == IconState(connected: false))
}

@Test func nothingRunningIsIdle() {
    #expect(IconState(snapshot()) == IconState(connected: true))
}

@Test func runningEpicsAreCounted() {
    let state = IconState(snapshot([epic(slices: .init(done: 1, total: 4)), epic(), epic(.needsHuman)]))
    #expect(state == IconState(connected: true, working: 2, attention: 1))
}

@Test func attentionAddsEpicsAndTheProblem() {
    #expect(IconState(snapshot([epic(.needsHuman), epic(.needsHuman)], problem: "x")).attention == 3)
}

@Test func theTrailMovesOnlyWhileEpicsRunAndTheSwitchIsOn() {
    #expect(IconState(connected: true, working: 1).trailMoves)
    #expect(IconState(connected: true, working: 1, animates: false).trailMoves == false)
    #expect(IconState(connected: true).trailMoves == false)
}

@Test func anEpicOrASessionLightsTheDot() {
    #expect(IconState(connected: true, working: 1).dot == false)
    #expect(IconState(attention: 1).dot && IconState(sessionsWaiting: 1).dot)
}

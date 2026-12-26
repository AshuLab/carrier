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

@Test func aCallThatAsksLightsTheDotOnlyWithNoPillToSayIt() {
    var state = IconState(sessionsWaiting: 1)
    state.call = CallIcon(asks: true)
    #expect(state.dot == false)
    // another session waits besides the call's
    state.sessionsWaiting = 2
    #expect(state.dot)
    // the call failed or was hung up, and its session still waits
    state.sessionsWaiting = 1
    state.call = nil
    #expect(state.dot)
}

@Test func theHandsetRingsUntilTheCallIsAnsweredOrAsks() {
    func rings(_ call: CallIcon?, animates: Bool = true) -> Bool {
        var state = IconState(animates: animates)
        state.call = call
        return state.phoneRings
    }
    #expect(rings(CallIcon()) && rings(CallIcon(), animates: false) == false)
    #expect(rings(nil) == false && rings(CallIcon(time: "0:01")) == false && rings(CallIcon(asks: true)) == false)
}

@Test func theIconSaysInWordsWhatItDraws() {
    func words(_ state: IconState) -> [String?] {
        let said = state.words(bundle: spanish.bundle, locale: spanish.locale)
        return [said.label, said.tip]
    }
    #expect(words(IconState()) == ["Carrier", nil])
    var state = IconState(connected: true, working: 2, attention: 1)
    state.awake = true
    state.call = CallIcon(time: "1:24")
    let all = state.words(bundle: english.bundle, locale: english.locale)
    #expect(all.label == "Carrier, 2 epics running, something needs you, in a call, keeping the Mac awake")
    #expect(all.tip == "2 epics running, something needs you, in a call, keeping the Mac awake")
    state = IconState()
    state.call = CallIcon()
    #expect(words(state) == ["Carrier, llamando", "Llamando"])
    state.call = CallIcon(time: "1:24", asks: true)
    #expect(words(state) == ["Carrier, la llamada pide permiso", "La llamada pide permiso"])
}

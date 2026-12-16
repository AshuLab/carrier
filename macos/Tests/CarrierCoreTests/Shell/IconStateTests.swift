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

@Test func severalRunningEpicsAddUp() {
    let state = IconState(snapshot([epic(slices: .init(done: 1, total: 4)), epic(slices: .init(done: 3, total: 4))]))
    #expect(state == IconState(connected: true, working: 2, done: 4, total: 8))
    #expect(state.fraction == 0.5)
}

@Test func allSlicesUnknownIsAnEmptyBar() {
    let state = IconState(snapshot([epic(slices: nil), epic(slices: .init(done: 0, total: 0))]))
    #expect(state == IconState(connected: true, working: 2))
    #expect(state.fraction == 0)
}

@Test func attentionAddsEpicsAndTheProblem() {
    #expect(IconState(snapshot([epic(.needsHuman), epic(.needsHuman)], problem: "x")).attention == 3)
}

@Test func eachStyleDrawsItsPartsForRunningIdleAndStopped() {
    let running = IconState(connected: true, working: 2, done: 1, total: 4)
    let idle = IconState(connected: true)
    let stopped = IconState(connected: false)
    func parts(_ state: IconState, _ style: IconStyle, dot: Bool) -> IconParts {
        var state = state
        state.style = style
        state.attention = dot ? 1 : 0
        return state.parts
    }
    for dot in [false, true] {
        #expect(parts(running, .countAndBar, dot: dot) == IconParts(count: true, bar: true, dot: dot))
        #expect(parts(running, .countOnly, dot: dot) == IconParts(count: true, bar: false, dot: dot))
        #expect(parts(running, .barOnly, dot: dot) == IconParts(count: false, bar: true, dot: dot))
        // nothing to count: the count never shows, and count only falls back to the bar so the icon does not vanish
        for quiet in [idle, stopped] {
            for style in IconStyle.allCases {
                #expect(parts(quiet, style, dot: dot) == IconParts(count: false, bar: true, dot: dot))
            }
        }
    }
}


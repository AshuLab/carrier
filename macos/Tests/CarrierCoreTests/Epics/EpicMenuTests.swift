import Testing
@testable import CarrierCore

private func epic(
    _ issue: Int, _ status: PanelEpic.Status = .running, stage: PanelEpic.Stage? = .ship, round: Int? = nil,
    slices: PanelEpic.Slices? = nil, reason: String? = nil
) -> PanelEpic {
    PanelEpic(
        repo: "acme/web", issue: issue, status: status, stage: stage, round: round, maxReviews: 5, blockers: 0, stageSince: 0,
        lastActivityAt: nil, issueUrl: "https://example.test/\(issue)", prUrl: nil, lastError: nil, needsHumanReason: reason,
        slices: slices, executionId: nil
    )
}

private func snapshot(
    _ epics: [PanelEpic] = [], queue: [PanelSnapshot.QueuedEpic] = [], done: [PanelSnapshot.DoneEpic] = []
) -> PanelSnapshot {
    PanelSnapshot(
        now: 0, slots: .init(busy: 0, total: 2), queue: queue, epics: epics, startedAt: 0, repos: 1, nextCheckAt: nil,
        problem: nil, paused: false, done: done
    )
}

@Test func noEpicsAddNoSection() {
    #expect(epicMenu(snapshot(), showEpics: true, bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theSettingOffAddsNoSection() {
    #expect(epicMenu(snapshot([epic(1)]), showEpics: false, bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theBadgeIsSlicesWhileShippingAndTheRoundWhileReviewing() throws {
    let shipping = epic(1, stage: .ship, slices: .init(done: 9, total: 20))
    let fixing = epic(2, stage: .fix, round: 3, slices: .init(done: 9, total: 20))
    let unknown = epic(3, stage: nil)
    let menu = try #require(epicMenu(snapshot([shipping, fixing, unknown]), showEpics: true, bundle: english.bundle, locale: english.locale))
    #expect(menu.items.map(\.badge) == ["9/20", "3/5", nil])
    #expect(menu.items[2].detail == "starting")
}

@Test func theGlyphNamesAndColoursPerState() {
    #expect(EpicMenuState.needsYou.symbol == "exclamationmark.circle.fill")
    #expect(EpicMenuState.running.symbol == "circle.dotted")
    #expect(EpicMenuState.waiting.symbol == "circle")
    #expect(EpicMenuState.ready.symbol == "checkmark.circle.fill")
    #expect([EpicMenuState.needsYou, .running, .waiting, .ready].map(\.colorName) == ["orange", "green", "gray", "blue"])
}


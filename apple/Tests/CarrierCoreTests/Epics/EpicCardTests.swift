import Foundation
import Testing
@testable import CarrierCore

private func running(
    stage: PanelEpic.Stage = .review, round: Int? = 2, slices: PanelEpic.Slices? = .init(done: 5, total: 5), pr: String? = "https://github.com/acme/web/pull/28"
) -> PanelEpic {
    var epic = PanelEpic(
        repo: "acme/web", issue: 12, status: .running, stage: stage, round: round, maxReviews: 5, blockers: 2, stageSince: 100_000,
        lastActivityAt: nil, issueUrl: "https://github.com/acme/web/issues/12", prUrl: pr, lastError: nil, needsHumanReason: nil,
        slices: slices, executionId: nil
    )
    epic.title = "Rotate the keys"
    epic.branch = "feat/issue-12/epic"
    epic.queuedAt = 40_000
    epic.startedAt = 50_000
    return epic
}

@Test func aCardOpensAfterAWhileAndAtOnceRightAfterAnotherClosed() {
    let now = Date(timeIntervalSince1970: 1_000)
    #expect(hoverCardDelay(closedAt: nil, now: now) == .milliseconds(600))
    #expect(hoverCardDelay(closedAt: now.addingTimeInterval(-0.1), now: now) == .zero)
    #expect(hoverCardDelay(closedAt: now.addingTimeInterval(-2), now: now) == .milliseconds(600))
}

@Test func theCardStaysWhileThePointerIsOnTheRowOrOnTheCardAndClosesAMomentAfterLeavingBoth() {
    let now = Date(timeIntervalSince1970: 1_000)
    func step(row: Bool, card: Bool, shown: Bool) -> HoverCardStep { hoverCardStep(onRow: row, onCard: card, shown: shown, closedAt: nil, now: now) }
    #expect(step(row: true, card: false, shown: false) == .open(after: .milliseconds(600)))
    #expect(step(row: true, card: false, shown: true) == .keep)
    // on the way to the card: off the row, not yet on the card
    #expect(step(row: false, card: false, shown: true) == .close(after: .milliseconds(250)))
    #expect(step(row: false, card: true, shown: true) == .keep)
    #expect(step(row: false, card: false, shown: false) == .keep)
}

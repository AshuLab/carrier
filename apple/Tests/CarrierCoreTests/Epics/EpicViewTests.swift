import Foundation
import Testing
@testable import CarrierCore

private func epic(
    _ status: PanelEpic.Status = .running, stage: PanelEpic.Stage? = .ship, round: Int? = nil, since: Int = 0, kind: String? = nil
) -> PanelEpic {
    var epic = PanelEpic(
        repo: "acme/web", issue: 12, status: status, stage: stage, round: round, maxReviews: 5, blockers: 0, stageSince: since,
        lastActivityAt: nil, issueUrl: "https://github.com/acme/web/issues/12", prUrl: nil, lastError: nil, needsHumanReason: nil,
        slices: nil, executionId: nil
    )
    epic.needsHumanKind = kind
    return epic
}

private let queuedEpic = PanelSnapshot.QueuedEpic(repo: "acme/web", issue: 12, title: nil, queuedAt: nil)
private let doneEpic = PanelSnapshot.DoneEpic(repo: "acme/web", issue: 12, prNumber: 50, finishedAt: 1_000_000, executionId: nil)

private func line(_ subject: EpicSubject) -> [String] {
    epicCard(subject, now: 0, bundle: english.bundle, locale: english.locale).steps.map { step in
        let state = ["done": "d", "current": "c", "waiting": "w", "input": "i", "error": "e", "cancelled": "x"][String(describing: step.state)]!
        return "\(step.name):\(state)"
    }
}

@Test func theCardsStepsAreRedOnAFailureAndOrangeOnAQuestion() {
    for kind in ["retries_exhausted", "timeout", "auth", "workspace", "pr_invalid"] {
        #expect(line(.active(epic(.needsHuman, stage: .ship, kind: kind))) == ["Build:e", "Review / Fix:w", "Ready:w"])
    }
    #expect(line(.active(epic(.needsHuman, stage: .review, kind: "review_limit"))) == ["Build:d", "Review / Fix:i", "Ready:w"])
}

@Test func attentionIsInputUnlessTheKindIsAFailure() {
    #expect(Attention(kind: nil) == .input && Attention(kind: "from_the_future") == .input)
    #expect(["review_limit", "agent_needs_human"].map { Attention(kind: $0) } == [.input, .input])
    #expect(["retries_exhausted", "timeout", "auth", "workspace", "pr_invalid"].map { Attention(kind: $0) } == Array(repeating: .error, count: 5))
}

@Test func theSnapshotFindsAnEpicWhereverItIs() {
    let snapshot = PanelSnapshot(
        now: 0, slots: .init(busy: 0, total: 3), queue: [queuedEpic, .init(repo: "acme/api", issue: 3, title: nil, queuedAt: nil)],
        epics: [epic()], startedAt: 0, repos: 1, nextCheckAt: nil, problem: nil, paused: false, done: [doneEpic]
    )
    #expect(snapshot.subject(repo: "acme/web", issue: 12) == .active(epic()))
    #expect(snapshot.subject(repo: "acme/api", issue: 3) == .queued(snapshot.queue[1], position: 2))
    #expect(snapshot.subject(repo: "acme/web", issue: 99) == nil)
}

// MARK: header

// MARK: tabs

@Test func theTabsListAgentOutputAndFilesChangedWithACountOnlyAboveZero() {
    #expect(EpicTab.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Agent output", "Files changed"])
    #expect(EpicTab.agentOutput.title(filesChanged: 7, bundle: english.bundle, locale: english.locale) == "Agent output")
    #expect(EpicTab.filesChanged.title(filesChanged: 0, bundle: english.bundle, locale: english.locale) == "Files changed")
    #expect(EpicTab.filesChanged.title(filesChanged: 3, bundle: english.bundle, locale: english.locale) == "Files changed · 3")
}

// MARK: finished epics

private func ended(_ status: PanelSnapshot.FinishedEpic.Status, reason: String? = nil, pr: Int? = 50) -> PanelSnapshot.FinishedEpic {
    .init(
        repo: "acme/web", issue: 12, title: "Checkout flow", labels: ["solve:epic", "shop"], prNumber: pr, finishedAt: 1_000_000, status: status,
        cancelReason: reason, executionId: "exec-1"
    )
}

@Test func theSnapshotFindsAFinishedEpicAfterTheOthers() {
    var snapshot = PanelSnapshot(
        now: 0, slots: .init(busy: 0, total: 3), queue: [], epics: [], startedAt: 0, repos: 1, nextCheckAt: nil, problem: nil, paused: false, done: []
    )
    snapshot.finished = [ended(.merged)]
    #expect(snapshot.subject(repo: "acme/web", issue: 12) == .ended(ended(.merged)))
    #expect(snapshot.subject(repo: "acme/web", issue: 13) == nil)
    snapshot.epics = [epic()]
    #expect(snapshot.subject(repo: "acme/web", issue: 12) == .active(epic()))
}

@Test func aCancelledEpicHeaderSaysWhy() {
    let header = epicHeader(.ended(ended(.cancelled, reason: "final PR closed without merge", pr: nil)), bundle: english.bundle, locale: english.locale)
    #expect(header.state == .cancelled && header.status == "Cancelled · final PR closed without merge")
    #expect(header.prURL == nil)
    #expect(epicHeader(.ended(ended(.cancelled)), bundle: english.bundle, locale: english.locale).status == "Cancelled")
}

@Test func aMergedEpicIsDoneEverywhereAndACancelledOneStopsAtTheFirstStep() {
    #expect(line(.ended(ended(.merged))) == ["Build:d", "Review / Fix:d", "Ready:d"])
    #expect(line(.ended(ended(.cancelled))) == ["Build:x", "Review / Fix:w", "Ready:w"])
}

@Test func theHeaderSaysAnIssueFleetTookAlone() {
    var alone = epic()
    #expect(epicHeader(.active(alone), bundle: english.bundle, locale: english.locale).single == false)
    alone.single = true
    #expect(epicHeader(.active(alone), bundle: english.bundle, locale: english.locale).single)
}

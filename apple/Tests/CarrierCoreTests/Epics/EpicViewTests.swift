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

private func line(_ steps: [PipelineStep]) -> [String] {
    steps.map { step in
        let state = ["done": "d", "current": "c", "waiting": "w", "input": "i", "error": "e", "cancelled": "x"][String(describing: step.state)]!
        return "\(step.name):\(state)\(step.label.map { ":" + $0 } ?? "")"
    }
}

private func reply(stages: [EpicReply.Stage], rounds: Int = 0) -> EpicReply {
    let round = EpicReply.Round(
        round: 1, reviewer: .init(harness: "codex", model: "gpt-5", provider: nil), verdict: "approved", blockers: [], reviewMs: nil,
        fixMs: nil, reviewedSha: nil, fixedSha: nil, commits: []
    )
    return EpicReply(stages: stages, rounds: Array(repeating: round, count: rounds), slices: [], worktrees: [], branch: nil, pr: nil)
}

@Test func failuresAreErrorsWithTheSidebarsWords() {
    let words = [
        "retries_exhausted": "retries exhausted", "timeout": "timed out", "auth": "authentication failed", "workspace": "workspace problem",
        "pr_invalid": "pull request invalid",
    ]
    for (kind, text) in words {
        #expect(line(pipelineSteps(.active(epic(.needsHuman, stage: .ship, kind: kind)), bundle: english.bundle, locale: english.locale)) == ["Queued:d", "Build:e:\(text)", "Review / Fix:w", "Ready:w"])
    }
    #expect(line(pipelineSteps(.active(epic(.needsHuman, stage: .review, kind: "timeout")), bundle: english.bundle, locale: english.locale))[2] == "Review / Fix:e:timed out")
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

@Test func aMergedEpicIsDoneEverywhereAndACancelledOneStopsWhereItHadNotGot() {
    #expect(line(pipelineSteps(.ended(ended(.merged)), bundle: english.bundle, locale: english.locale)) == ["Queued:d", "Build:d", "Review / Fix:d", "Ready:d"])
    // without the reply only the queue is known to have been passed
    #expect(line(pipelineSteps(.ended(ended(.cancelled)), bundle: english.bundle, locale: english.locale)) == ["Queued:d", "Build:x:cancelled", "Review / Fix:w", "Ready:w"])
    let shipped = reply(stages: [.init(stage: "queued", startedAt: 0, endedAt: 60_000), .init(stage: "ship", startedAt: 60_000, endedAt: 360_000)])
    #expect(line(pipelineSteps(.ended(ended(.cancelled)), reply: shipped, bundle: english.bundle, locale: english.locale)) == ["Queued:d", "Build:d", "Review / Fix:x:cancelled", "Ready:w"])
    let reviewed = reply(stages: shipped.stages, rounds: 2)
    #expect(line(pipelineSteps(.ended(ended(.cancelled)), reply: reviewed, bundle: english.bundle, locale: english.locale))[3] == "Ready:x:cancelled")
}


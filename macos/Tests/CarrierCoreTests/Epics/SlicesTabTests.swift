import Foundation
import Testing
@testable import CarrierCore

// MARK: ring

private let ring = (radius: 50.0, lineWidth: 11.0, gap: 3.0)
private func arcs(_ counts: [Int]) -> [RingArc] { ringArcs(counts, radius: ring.radius, lineWidth: ring.lineWidth, gap: ring.gap) }

@Test func aZeroTotalHasNoArcs() {
    #expect(arcs([]).isEmpty)
    #expect(arcs([0, 0, 0]).isEmpty)
}

// The round caps reach lineWidth / 2 past each end: they still keep apart when every slot is wider than the gap and the caps.
@Test(arguments: [[1, 1, 2], [3, 0, 5], [7, 7, 7], [1, 2, 3, 4, 5], [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]])
func capsStayApartAndInsideTheCircle(counts: [Int]) {
    let result = arcs(counts)
    let circumference = 2 * Double.pi * ring.radius
    let reach = ring.lineWidth / 2 / circumference
    let space = ring.gap / circumference
    for (arc, next) in zip(result, result.dropFirst()) { #expect(next.start - arc.end - 2 * reach >= space - 1e-9) }
    #expect(result.first.map { $0.start - reach >= space / 2 - 1e-9 } ?? true)
    #expect(result.last.map { $0.end + reach <= 1 - space / 2 + 1e-9 } ?? true)
}

// MARK: model

private func slice(_ n: Int, _ state: String, blockedBy: [Int] = [], closedAt: Int? = nil, pr: Int? = nil, lane: Int? = nil, activity: String? = nil) -> EpicReply.Slice {
    .init(number: n, title: "Slice \(n)", state: state, blockedBy: blockedBy, prNumber: pr, closedAt: closedAt, readAt: 0, lane: lane, activity: activity)
}

private func reply(_ slices: [EpicReply.Slice]) -> EpicReply {
    EpicReply(stages: [], rounds: [], slices: slices, worktrees: [], branch: nil, pr: nil)
}

private func running(_ done: Int?, _ total: Int = 0) -> EpicSubject {
    .active(
        PanelEpic(
            repo: "acme/web", issue: 1, status: .running, stage: .ship, round: nil, maxReviews: 5, blockers: 0, stageSince: 0,
            lastActivityAt: nil, issueUrl: "https://example.test/1", prUrl: nil, lastError: nil, needsHumanReason: nil,
            slices: done.map { .init(done: $0, total: total) }, executionId: nil
        )
    )
}

private func model(_ slices: [EpicReply.Slice], filter: SliceFilter = .all, now: Int = 100_000) -> SlicesTabModel {
    slicesTabModel(running(nil), reply: reply(slices), filter: filter, now: now, bundle: english.bundle, locale: english.locale)
}

@Test func eachRowHasItsStateAndDetail() {
    let all = [
        slice(1, "closed", closedAt: 40_000, pr: 9), slice(2, "in_progress", pr: 7, lane: 2, activity: "writing tests"),
        slice(3, "ready"), slice(4, "waiting", blockedBy: [2, 3]), slice(5, "skipped"), slice(6, "in_progress"),
    ]
    #expect(model(all).rows == [
        SliceRow(
            number: 1, title: "Slice 1", state: .merged, detail: "1m ago", prNumber: 9, issueURL: "https://github.com/acme/web/issues/1",
            prURL: "https://github.com/acme/web/pull/9"
        ),
        SliceRow(
            number: 2, title: "Slice 2", state: .inProgress, detail: "lane 2 \u{00B7} writing tests", prNumber: 7,
            issueURL: "https://github.com/acme/web/issues/2", prURL: "https://github.com/acme/web/pull/7"
        ),
        SliceRow(number: 3, title: "Slice 3", state: .pending, detail: "ready to start", prNumber: nil, issueURL: "https://github.com/acme/web/issues/3", prURL: nil),
        SliceRow(
            number: 4, title: "Slice 4", state: .pending, detail: "after #2 Slice 2, #3 Slice 3", prNumber: nil,
            issueURL: "https://github.com/acme/web/issues/4", prURL: nil
        ),
        SliceRow(number: 6, title: "Slice 6", state: .inProgress, detail: "working", prNumber: nil, issueURL: "https://github.com/acme/web/issues/6", prURL: nil),
    ])
    #expect(model(all).legend == [.init(group: .merged, count: 1), .init(group: .inProgress, count: 2), .init(group: .pending, count: 2)])
    #expect(model(all).total == 5 && model(all).centre == "1/5" && model(all).caption(bundle: english.bundle, locale: english.locale) == "merged")
}

@Test func aQueuedEpicHasEverythingPending() {
    let queued = EpicSubject.queued(PanelSnapshot.QueuedEpic(repo: "acme/web", issue: 1, title: nil, queuedAt: nil), position: 1)
    let tab = slicesTabModel(queued, reply: reply([slice(1, "ready"), slice(2, "in_progress"), slice(3, "waiting", blockedBy: [2])]), now: 0, bundle: english.bundle, locale: english.locale)
    #expect(tab.rows.map(\.state) == [.pending, .pending, .pending])
    #expect(tab.legend == [.init(group: .pending, count: 3)])
}

@Test func aShipEpicWithTwentySlices() {
    var slices = (1...8).map { slice($0, "closed", closedAt: $0 * 1000) }
    slices += (9...11).map { slice($0, "in_progress", lane: $0 - 8) }
    slices += (12...14).map { slice($0, "ready") }
    slices += (15...20).map { slice($0, "waiting", blockedBy: [$0 - 1]) }
    let tab = model(slices)
    #expect(tab.total == 20 && tab.merged == 8 && tab.counts == [8, 3, 9])
    #expect(tab.rows.map(\.number) == Array(1...20))
    #expect(model(slices, filter: .only(.pending)).rows.count == 9)
    #expect(model(slices, filter: .only(.merged)).rows.map(\.number) == Array(1...8))
    #expect(tab.unavailable == nil && tab.isEmpty == false)
    #expect(arcs(tab.counts).count == 3)
}

@Test func withoutTheListTheCountsMakeTheRingAndAnEmptyStateReplacesTheList() {
    let counts = slicesTabModel(running(3, 5), reply: nil, now: 0, bundle: english.bundle, locale: english.locale)
    #expect(counts.counts == [3, 0, 2] && counts.centre == "3/5")
    #expect(counts.rows.isEmpty && counts.unavailable == .notShared)
}

@Test func theFixtureRepliesSlicesGroupAsTheDesignExpects() throws {
    let url = testPaths().fixtures.appendingPathComponent("reply-epic.json")
    let epic = try JSONDecoder().decode(EpicReply.self, from: Data(contentsOf: url))
    let tab = slicesTabModel(nil, reply: epic, now: 99_000, bundle: english.bundle, locale: english.locale)
    // three merged (the builder's lanes), one in progress, and ready, blocked by several and blocked by one; the skipped one is left out
    #expect(tab.counts == [3, 1, 3] && tab.rows.map(\.number) == [121, 123, 124, 125, 126, 127, 128])
    #expect(tab.rows.map(\.detail)[2...4] == ["after #121 Request schemas, #123 Sessions request", "ready to start", "after #124 Events request"])
}

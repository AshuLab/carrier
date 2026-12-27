import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures

/// The fixture: web #12 in review (review 2 of 5, 3 of 5 slices) and web #13 in ship, 2 of 3 slots busy, two epics queued.
private func load(_ change: (inout PanelSnapshot) -> Void = { _ in }) throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
    change(&snapshot)
    return snapshot
}

private let utc = TimeFormat(style: .relative, hours: .h24, timeZone: TimeZone(identifier: "UTC")!)

@Test func progressIsSlicesMergedInShipAndRoundOverMaximumOtherwise() throws {
    let snapshot = try load { $0.epics[1].slices = .init(done: 1, total: 4) }
    let cards = runningSection(snapshot, time: utc, bundle: english.bundle, locale: english.locale).cards
    #expect(cards[0].progressLine == "review 2 of 5" && cards[0].progress == 0.4)
    #expect(cards[1].progressLine == "1/4 slices" && cards[1].progress == 0.25)
}

@Test func anAgentRowHasTheAgentRoleRoundActionAndStart() throws {
    let rows = runningSection(try load { $0.sessions![0].startedAt = 1_700_000_000_000 }, time: utc, bundle: english.bundle, locale: english.locale).cards[0].agents
    #expect(rows.first == AgentRow(
        agent: "Codex", initial: "X", role: "Reviewer", round: "review 2 of 5", action: "Read src/auth/token.ts",
        since: "since 22:13", running: true
    ))
}

@Test func aRunningEpicWithNoSessionsYetHasACardWithoutRows() throws {
    #expect(runningSection(try load { $0.sessions = [] }, time: utc, bundle: english.bundle, locale: english.locale).cards.allSatisfy { $0.agents.isEmpty })
    #expect(runningSection(try load { $0.sessions = nil }, time: utc, bundle: english.bundle, locale: english.locale).cards.count == 2)
}

@Test func upNextListsTheQueueInOrderWithItsWait() throws {
    let snapshot = try load()
    let rows = upNext(snapshot, bundle: english.bundle, locale: english.locale)
    #expect(rows.count == snapshot.queue.count)
    #expect(rows[0].selection == .epic(repo: snapshot.queue[0].repo, issue: snapshot.queue[0].issue))
    #expect(rows[0].line.hasPrefix("1st in queue"))
    #expect(rows.count < 2 || rows[1].line.hasPrefix("2nd in queue"))
    let unknown = upNext(try load { for i in $0.queue.indices { $0.queue[i].queuedAt = nil } }, bundle: english.bundle, locale: english.locale)
    #expect(unknown[0].line == "1st in queue")
}

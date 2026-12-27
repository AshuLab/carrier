import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures

private func load(_ change: (inout PanelSnapshot) -> Void = { _ in }) throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
    change(&snapshot)
    return snapshot
}

/// The fixture with only the named api epics (#4 review limit, finished at 60s; #5 agent needs a person, finished at 61s) and the running ones.
private func small(_ issues: Set<Int> = [4, 5], _ change: (inout PanelSnapshot) -> Void = { _ in }) throws -> PanelSnapshot {
    try load { snapshot in
        snapshot.epics = snapshot.epics.filter { $0.status == .running || issues.contains($0.issue) }
        change(&snapshot)
    }
}

private let four = Selection.epic(repo: "acme/api", issue: 4)

@Test func aRowIsTitledByItsEpicAndItsSecondLineSaysWhichAndWhyWithoutTheRawKind() throws {
    let snapshot = try small([4])
    let row = try #require(yourTurn(snapshot, bundle: english.bundle, locale: english.locale).first { $0.selection == four })
    #expect(row.title == snapshot.epics.first { $0.issue == 4 }?.title && row.detail.hasPrefix("api #4 · Review limit reached"))
    let raw = try small([4]) {
        $0.epics[2].needsHumanKind = "lead_limit"
        ($0.epics[2].needsHumanReason, $0.epics[2].needsHumanCode) = ("lead limit", nil)
    }
    let detail = try #require(yourTurn(raw, bundle: english.bundle, locale: english.locale).first { $0.selection == four }).detail
    #expect(detail.contains("Lead review limit reached") && detail.contains("lead limit") == false)
}

@Test func blockersAreCountedOnlyWhenThereAreSome() throws {
    let some = yourTurn(try small([4]) { $0.epics[2].blockers = 2 }, bundle: english.bundle, locale: english.locale)
    #expect(some.first { $0.selection == four }?.detail.contains("2 blockers open") == true)
    let none = yourTurn(try small([4]) { $0.epics[2].blockers = 0 }, bundle: english.bundle, locale: english.locale).first { $0.selection == four }
    #expect(none?.detail.contains("blocker") == false)
}

@Test func withNothingToDoThereAreNoItems() throws {
    #expect(yourTurn(try small([]) { $0.problem = nil; $0.done = [] }, bundle: english.bundle, locale: english.locale).isEmpty)
}


@Test func theButtonOfARowSaysWhatTheEpicsPageHasAndAnOlderEngineKeepsOpenIssue() throws {
    func row(_ kind: String, canAnswer: Bool = true, quota: QuotaCan = QuotaCan(wait: true), stopping: Bool? = nil) throws -> YourTurnItem {
        let snapshot = try small([4]) {
            $0.stopping = stopping
            $0.epics[2].needsHumanKind = kind
            $0.epics[2].quotaBackAt = $0.now + 3_600_000
            $0.epics[2].needsHumanParams = ["cause": "quota"]
            $0.epics[2].positions = .init(reviewer: .init(slot: "reviewer", blockers: ["x"]))
        }
        return try #require(yourTurn(snapshot, canAnswer: canAnswer, quota: quota, bundle: english.bundle, locale: english.locale).first { $0.selection == four })
    }
    for (kind, word) in [("agent_needs_human", "Answer"), ("triage_human", "Answer"), ("review_limit", "Decide"), ("lead_limit", "Decide"), ("usage_limit", "Choose"), ("timeout", "See")] {
        let item = try row(kind)
        #expect(item.action == word && item.issueLink == nil, "\(kind)")
        #expect(item.focuses == ["Answer", "Decide"].contains(word), "\(kind)")
    }
    #expect(try row("usage_limit", quota: QuotaCan()).action == "See")
    #expect(try row("usage_limit", stopping: true).action == "See")
    let older = try row("agent_needs_human", canAnswer: false)
    #expect(older.action == nil && older.issueLink != nil)
}

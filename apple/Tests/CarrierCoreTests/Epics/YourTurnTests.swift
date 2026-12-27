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

@Test func blockersAreCountedOnlyWhenThereAreSome() throws {
    let some = yourTurn(try small([4]) { $0.epics[2].blockers = 2 }, bundle: english.bundle, locale: english.locale)
    #expect(some.first { $0.title == "api #4" }?.detail.contains("2 blockers open") == true)
    let none = yourTurn(try small([4]) { $0.epics[2].blockers = 0 }, bundle: english.bundle, locale: english.locale).first { $0.title == "api #4" }
    #expect(none?.detail.contains("blocker") == false)
}

@Test func withNothingToDoThereAreNoItems() throws {
    #expect(yourTurn(try small([]) { $0.problem = nil; $0.done = [] }, bundle: english.bundle, locale: english.locale).isEmpty)
}


import Foundation
import Testing
@testable import CarrierCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func row(
    _ id: String, _ workspace: String, title: String? = nil, agent: String = "Claude", minutesAgo: Int = 0, archived: Bool = false
) -> SessionRow {
    SessionRow(
        id: id, title: title ?? "t\(id)", workspace: workspace, agent: agent, state: .idle,
        updatedAt: now.addingTimeInterval(Double(-60 * minutesAgo)), archived: archived
    )
}

@Test func noRowsGiveNoGroups() { #expect(sessionGroups([], bundle: english.bundle, locale: english.locale).isEmpty) }

// A fixed calendar and clock: midnight is `midnight`, "noon" is 15:00 that day.
private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private let midnight = Date(timeIntervalSince1970: 20_000 * 86400)
private let noon = midnight.addingTimeInterval(15 * 3600)

private func at(_ id: String, _ date: Date, state: SessionState = .idle, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, title: "t\(id)", workspace: "w", agent: "Claude", state: state, updatedAt: date, archived: archived)
}

private func byAge(_ rows: [SessionRow]) -> [SessionGroup] { sessionGroups(rows, by: .age, now: noon, calendar: utc, bundle: english.bundle, locale: english.locale) }

private func found(_ rows: [SessionRow], _ query: String) -> [String] {
    sessionGroups(rows, query: query, bundle: english.bundle, locale: english.locale).flatMap(\.rows).map(\.id)
}

@Test func aListWithRowsIsRowsWhateverTheQuery() {
    #expect(SidebarListState(shown: 3, of: 5, query: "") == .rows)
    #expect(SidebarListState(shown: 1, of: 5, query: "web") == .rows)
}

@Test func aListWithNothingToListIsEmptyEvenWithAQuery() {
    #expect(SidebarListState(shown: 0, of: 0, query: "") == .empty)
    #expect(SidebarListState(shown: 0, of: 0, query: "web") == .empty)
}

@Test func aQueryThatKeepsNoRowOfAListThatHasSomeIsNoMatchWithWhatWasTyped() {
    #expect(SidebarListState(shown: 0, of: 4, query: "  zzz \n") == .noMatch(query: "zzz"))
}

private func archivedByAge(_ rows: [SessionRow], _ query: String = "") -> [SessionGroup] {
    archivedGroups(rows, query: query, now: noon, calendar: utc, bundle: english.bundle, locale: english.locale)
}


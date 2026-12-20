import Foundation
import Testing

@testable import CarrierCore

// The phone's list as plain values: the groups, the pill of a row, the filter's one choice, the Snoozed and Archive pages and the last searches.

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
private let enUS = Locale(identifier: "en_US")

private func row(
    _ id: String, state: SessionState = .idle, ago: TimeInterval = 120, pinned: Bool = false, unread: Bool = false, asleep: Bool = false, archived: Bool = false, stale: Bool = false,
    snoozed: TimeInterval? = nil, workspace: String = "carrier", host: String = "a"
) -> SessionRow {
    var made = SessionRow(
        id: id, host: host, title: "t\(id)", workspace: workspace, agent: "claude", state: state, updatedAt: now.addingTimeInterval(-ago), archived: archived,
        snoozedUntil: snoozed.map { now.addingTimeInterval($0) }, pinned: pinned, asleep: asleep, unread: unread)
    made.stale = stale
    return made
}

private func ids(_ groups: [PhoneGroup]) -> [[String]] { groups.map { $0.rows.map(\.id) } }

@Test func theGroupsAreInOneFixedOrderNewestFirstWithEmptyOnesLeftOut() {
    let rows = [
        row("early", ago: 900), row("work-old", state: .working, ago: 600), row("work-new", state: .working, ago: 30), row("need", state: .waiting), row("read", unread: true),
        row("pin", state: .waiting, pinned: true), row("snoozed", snoozed: 3600), row("archived", archived: true),
    ]
    let groups = phoneGroups(rows)
    #expect(groups.map(\.kind) == [.pinned, .needsYou, .working, .unread, .earlier])
    #expect(ids(groups) == [["pin"], ["need"], ["work-new", "work-old"], ["read"], ["early"]], "a pinned session is only in Pinned; snoozed and archived are not listed")
    #expect(phoneGroups([row("early")]).map(\.kind) == [.earlier])
    #expect(phoneGroups([]).isEmpty)
}

@Test func aSleepingSessionAndTheLastRowOfAServerThatDoesNotAnswerWaitInEarlier() {
    let groups = phoneGroups([row("asleep", asleep: true), row("stale", state: .waiting, stale: true)])
    #expect(groups.map(\.kind) == [.earlier] && groups[0].rows.count == 2)
}

@Test func theFilterNarrowsTheGroupsAndTheMenuPicksOneValueOfEachKind() {
    var filter = SessionFilter()
    filter.choose(status: .working)
    #expect(ids(phoneGroups([row("w", state: .working), row("i")], filter: filter)) == [["w"]])
    filter.choose(status: nil)
    filter.choose(server: "b")
    filter.choose(server: "a")
    #expect(filter.hosts == ["a"] && filter.server == "a" && filter.count == 1, "choosing replaces the last choice, it does not add")
    filter.choose(server: nil)
    #expect(filter.count == 0 && filter.summary(hosts: []) == nil)
}

@Test func theFilterSaysWhatItKeepsInTheLineUnderTheTitle() {
    let studio = HostLabel(id: "a", name: "Mac Studio")
    var filter = SessionFilter()
    filter.choose(server: "a")
    #expect(filter.summary(hosts: [studio]) == "Mac Studio only")
    filter.choose(status: .needsYou)
    #expect(filter.summary(hosts: [studio]) == "Mac Studio · Needs you only")
}

@Test func thePillSaysNeedsYouWorkingDoneOrTheAge() {
    #expect(sessionPill(row("a", state: .waiting), now: now) == .needsYou("Needs you"))
    #expect(sessionPill(row("a", state: .working, ago: 240), now: now) == .working("Working · 4m"))
    #expect(sessionPill(row("a", state: .working, ago: 20), now: now) == .working("Working"), "under a minute there is no age to say")
    #expect(sessionPill(row("a", unread: true), now: now) == .done("Done · 2m"))
    #expect(sessionPill(row("a", ago: 86400), now: now) == .age("1d"), "once opened it is a plain age")
    #expect(sessionPill(row("a", state: .waiting, pinned: true), now: now) == .needsYou("Needs you"), "a pinned session keeps its state")
    #expect(sessionPill(row("a", state: .waiting, stale: true), now: now) == .age("2m"), "what a silent server last said is no state")
    #expect(sessionPill(row("a", unread: true, archived: true), now: now) == .age("2m"))
    #expect(sessionPill(row("a", snoozed: 5 * 3600), now: now, calendar: utc, locale: enUS).text.replacingOccurrences(of: "\u{202F}", with: " ") == "1:00 PM", "the time it comes back")
}

@Test func snoozedSessionsAreGroupedByTheDayTheyComeBackSoonestFirst() {
    // `now` is 2027-01-15 08:00 UTC
    let rows = [row("late", snoozed: 10 * 86400), row("tomorrow", snoozed: 86400 + 100), row("today", snoozed: 3600), row("week", snoozed: 3 * 86400), row("not", archived: true)]
    let groups = snoozedDayGroups(rows, now: now, calendar: utc, locale: enUS)
    #expect(groups.map(\.title) == ["Today", "Tomorrow", "Monday", "Jan 25"])
    #expect(groups.map { $0.rows.map(\.id) } == [["today"], ["tomorrow"], ["week"], ["late"]])
    #expect(snoozedDayGroups(rows, query: "tomo", now: now, calendar: utc, locale: enUS).flatMap(\.rows).map(\.id) == ["tomorrow"])
    #expect(snoozedDayGroups(rows, query: "CARRIER", now: now, calendar: utc, locale: enUS).flatMap(\.rows).count == 4, "the project matches too")
}

@Test func theArchiveIsGroupedByWeekAndItsSearchMatchesTitleProjectAndAgent() {
    let rows = [
        row("new", ago: 2 * 86400, archived: true), row("mid", ago: 20 * 86400, archived: true), row("old", ago: 90 * 86400, archived: true, workspace: "web"), row("active"),
    ]
    let page = phoneArchivePage(rows, now: now)
    #expect(page.groups.map(\.title) == ["This week", "Last 30 days", "Older"])
    #expect(page.groups.map { $0.rows.map(\.id) } == [["new"], ["mid"], ["old"]])
    #expect(page.subtitle == "3 sessions" && page.emptyState == nil)
    let found = phoneArchivePage(rows, query: "web", now: now)
    #expect(found.groups.flatMap(\.rows).map(\.id) == ["old"] && found.subtitle == "1 result")
    #expect(phoneArchivePage(rows, query: "claude", now: now).groups.flatMap(\.rows).count == 3, "the agent matches")
    #expect(phoneArchivePage(rows, query: "zzz", now: now).emptyState == .noSessionsMatch)
    #expect(phoneArchivePage([row("a")], now: now).emptyState == .nothingArchived)
}

@Test func theLastFiveSearchesAreKeptNewestFirstWithNoRepeatsAndNoBlanks() {
    let suite = "carrier-recent-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let recent = RecentSearches(defaults: defaults)
    for word in ["a", "b", "c", "d", "e", "f"] { recent.add(word) }
    recent.add("   ")
    #expect(recent.items == ["f", "e", "d", "c", "b"])
    recent.add(" C ")
    #expect(recent.items == ["C", "f", "e", "d", "b"], "the same words ignoring case move up")
    #expect(RecentSearches(defaults: defaults).items == recent.items, "kept on the device")
    recent.clear()
    #expect(recent.items.isEmpty)
}

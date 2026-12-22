import Foundation
import Testing
@testable import CarrierCore

// A fixed calendar and clock: Thursday 2027-01-21 at 17:58 UTC, as the menu of the design was drawn at 5:58 PM.
private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    utc.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
private let now = date(2027, 1, 21, 17, 58)

private func row(
    _ id: String, state: SessionState = .idle, archived: Bool = false, snoozedUntil: Date? = nil, background: [BackgroundTask] = []
) -> SessionRow {
    SessionRow(id: id, title: "t\(id)", workspace: "w", agent: "Claude", state: state, updatedAt: now, archived: archived, snoozedUntil: snoozedUntil, background: background)
}

// MARK: the options

// MARK: how the times read

@Test func aRowSaysWhenItComesBack() {
    let en = Locale(identifier: "en_US")
    func when(_ d: Date) -> String { snoozeWhen(d, now: now, calendar: utc, bundle: english.bundle, locale: en) }
    #expect(when(date(2027, 1, 21, 20, 58)).hasPrefix("Today"))
    #expect(when(date(2027, 1, 22, 9, 0)).hasPrefix("Tomorrow"))
    #expect(when(date(2027, 1, 25, 9, 0)).hasPrefix("Mon"))
    #expect(when(date(2027, 2, 9, 9, 0)).contains("Feb"))
}

// MARK: what is kept

private func key(_ id: String) -> SessionKey { SessionKey(thisMac: id) }

@Test func aSnoozeEndsAtItsTime() {
    let held = activeSnoozes([row("a", snoozedUntil: now.addingTimeInterval(60)), row("b", snoozedUntil: now.addingTimeInterval(-1)), row("c", snoozedUntil: now), row("d")], now: now)
    #expect(held == [key("a"): now.addingTimeInterval(60)])
}

@Test func aSnoozeEndsWhenItsSessionIsArchivedOrNeedsThePerson() {
    let until = now.addingTimeInterval(3600)
    let held = activeSnoozes(
        [row("idle", snoozedUntil: until), row("archived", archived: true, snoozedUntil: until), row("working", state: .working, snoozedUntil: until), row("waiting", state: .waiting, snoozedUntil: until)], now: now)
    #expect(Set(held.keys) == [key("idle")])
}

// MARK: who can be snoozed

@Test func snoozingAndArchivingRefuseTheSameSessions() {
    let subagent = BackgroundTask(id: "t1", kind: "subagent", description: "d", agentWork: true)
    let rows = [row("idle"), row("working", state: .working), row("waiting", state: .waiting), row("sub", background: [subagent]), row("done", state: .done, background: [subagent])]
    // the same four that cannot be put away, by name and not only by comparing the two answers
    #expect(rows.filter { snoozeBlock($0) != nil }.map(\.id) == ["working", "waiting", "sub", "done"])
    #expect(rows.filter { archiveBlock($0) != nil }.map(\.id) == ["working", "waiting", "sub", "done"])
    #expect(pendingWork(row("working", state: .working)) == .working)
    #expect(pendingWork(row("waiting", state: .waiting)) == .waiting)
    #expect(pendingWork(row("sub", background: [subagent])) == .background(count: 1))
    #expect(pendingWork(row("done", state: .done, background: [subagent])) == .background(count: 1))
    #expect(pendingWork(row("idle")) == nil)
}

// MARK: the lists

@Test func aSnoozedRowLeavesTheListsAndTheCounts() {
    let rows = [row("a"), row("b", snoozedUntil: now.addingTimeInterval(3600)), row("c", archived: true)]
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).flatMap(\.rows).map(\.id) == ["a"])
    #expect(Sessions(rows: rows).open == 1)
    #expect(archivedCount(rows) == 1)
    #expect(snoozedCount(rows) == 1)
}

@Test func theSnoozedSearchFiltersByTitle() {
    let rows = [row("alpha", snoozedUntil: date(2027, 1, 22, 9, 0)), row("beta", snoozedUntil: date(2027, 1, 22, 9, 0))]
    let groups = snoozedGroups(rows, query: "alp", now: now, calendar: utc, bundle: english.bundle, locale: english.locale)
    #expect(groups.flatMap(\.rows).map(\.id) == ["alpha"])
}

// MARK: the menu

@Test func theMenuOffersSnoozeWithItsOptionsAndBringBackForASnoozedRow() {
    func control(_ r: SessionRow) -> [SessionMenuItem] { sessionMenu(r, now: now, calendar: utc, bundle: english.bundle, locale: english.locale)[0] }
    let snooze = control(row("a")).first { $0.title == "Snooze" }
    #expect(snooze?.children.count == 5)
    #expect(snooze?.children.first?.title.hasPrefix("This evening") == true)
    if case .snooze(let until)? = snooze?.children.first?.action { #expect(until == date(2027, 1, 21, 18, 0)) } else { Issue.record("the first option should snooze") }
    let back = control(row("a", snoozedUntil: now.addingTimeInterval(3600))).map(\.title)
    #expect(back.contains("Bring back") && back.contains("Snooze") == false)
    #expect(control(row("a", archived: true)).contains { $0.title == "Snooze" || $0.title == "Bring back" } == false)
}


// MARK: the info card

@Test func theInfoCardSaysWhatTheSessionDoesAndWhenAnIdleOneAnswered() {
    func line(_ r: SessionRow) -> String { sessionInfoState(r, now: now, calendar: utc, bundle: english.bundle, locale: Locale(identifier: "en_US")) }
    #expect(line(row("a")).hasPrefix("Idle · answered 5:58"))
    #expect(line(row("a", state: .working)) == "Working")
    #expect(line(row("a", state: .waiting)) == "Waiting for you")
    #expect(line(row("a", archived: true)) == "Archived")
    var asleep = row("a")
    asleep.asleep = true
    #expect(line(asleep) == "Asleep")
    var old = row("a")
    old.updatedAt = date(2027, 1, 19, 9, 5)
    #expect(line(old).contains("Jan 19"))
}

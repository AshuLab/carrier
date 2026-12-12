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

@Test func thisEveningIsSixToday() {
    #expect(snoozeDate(.thisEvening, now: now, calendar: utc) == date(2027, 1, 21, 18, 0))
}

@Test func thisEveningIsNotOfferedOncePastSix() {
    #expect(snoozeDate(.thisEvening, now: date(2027, 1, 21, 18, 0), calendar: utc) == nil)
    #expect(snoozeDate(.thisEvening, now: date(2027, 1, 21, 23, 30), calendar: utc) == nil)
    #expect(snoozeOffers(now: date(2027, 1, 21, 20, 0), calendar: utc).map(\.option) == [.inOneHour, .inThreeHours, .tomorrow, .nextWeek])
}

@Test func inAnHourAndInThreeHoursCountFromNow() {
    #expect(snoozeDate(.inOneHour, now: now, calendar: utc) == date(2027, 1, 21, 18, 58))
    #expect(snoozeDate(.inThreeHours, now: now, calendar: utc) == date(2027, 1, 21, 20, 58))
}

@Test func tomorrowIsNineTomorrowEvenAfterMidnight() {
    #expect(snoozeDate(.tomorrow, now: now, calendar: utc) == date(2027, 1, 22, 9, 0))
    // at 00:30 "tomorrow" is the next calendar day, not this morning
    #expect(snoozeDate(.tomorrow, now: date(2027, 1, 22, 0, 30), calendar: utc) == date(2027, 1, 23, 9, 0))
}

@Test func nextWeekIsTheNextMondayAtNine() {
    // 2027-01-21 is a Thursday: Monday is the 25th
    #expect(snoozeDate(.nextWeek, now: now, calendar: utc) == date(2027, 1, 25, 9, 0))
    // on a Monday it is the Monday after, never today
    #expect(snoozeDate(.nextWeek, now: date(2027, 1, 25, 7, 0), calendar: utc) == date(2027, 2, 1, 9, 0))
    // on a Sunday it is tomorrow
    #expect(snoozeDate(.nextWeek, now: date(2027, 1, 24, 10, 0), calendar: utc) == date(2027, 1, 25, 9, 0))
}

@Test func theOffersComeInTheMenusOrder() {
    #expect(snoozeOffers(now: now, calendar: utc).map(\.option) == [.thisEvening, .inOneHour, .inThreeHours, .tomorrow, .nextWeek])
}

// MARK: how the times read

@Test func theMenuShowsTheHourTodayAndTheDayAfter() {
    let en = Locale(identifier: "en_US")
    #expect(snoozeMenuTime(date(2027, 1, 21, 18, 0), now: now, calendar: utc, locale: en).contains("6:00"))
    // tomorrow is the option's own name: only the hour, as the design shows it
    let tomorrow = snoozeMenuTime(date(2027, 1, 22, 9, 0), now: now, calendar: utc, locale: en)
    #expect(tomorrow.contains("9:00") && tomorrow.contains("Fri") == false)
    let monday = snoozeMenuTime(date(2027, 1, 25, 9, 0), now: now, calendar: utc, locale: en)
    #expect(monday.contains("Mon") && monday.contains("9:00"))
}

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

@Test func theStoredSnoozesRoundTripAndTolerateJunk() {
    let snoozes = [key("b"): date(2027, 1, 22, 9, 0), SessionKey(host: "h", id: "a"): date(2027, 1, 21, 20, 0)]
    let stored = storedSnoozes(snoozes)
    #expect(stored.hasPrefix("h/a="), "sorted by key so the same snoozes are the same string")
    #expect(snoozedUntil(stored) == snoozes)
    #expect(snoozedUntil("").isEmpty)
    #expect(snoozedUntil("nonsense,x=,=5,ok=100") == [key("ok"): Date(timeIntervalSince1970: 100)])
}

@Test func aSnoozeStoredBeforeSessionsHadAHostIsThisMacsAndTheTwoHostsDoNotShareOne() {
    #expect(snoozedUntil("a=100,h/a=200") == [key("a"): Date(timeIntervalSince1970: 100), SessionKey(host: "h", id: "a"): Date(timeIntervalSince1970: 200)])
    #expect(storedSnoozes(snoozedUntil("a=100")) == "this-mac/a=100", "written back in the new form")
}

@Test func aHandEditedValueThatIsNotATimeIsSkippedAndNeverTrapsOnTheWriteBack() {
    // `inf`, `nan` and a number too big for an Int read as numbers: writing them back would trap
    let parsed = snoozedUntil("a=inf,b=nan,c=1e30,d=-inf,ok=100")
    #expect(parsed == [key("ok"): Date(timeIntervalSince1970: 100)])
    #expect(storedSnoozes(parsed) == "this-mac/ok=100")
}

@Test func aSnoozeEndsAtItsTime() {
    let held = activeSnoozes([key("a"): now.addingTimeInterval(60), key("b"): now.addingTimeInterval(-1), key("c"): now], rows: [row("a"), row("b"), row("c")], now: now)
    #expect(Set(held.keys) == [key("a")])
}

@Test func aSnoozeEndsWhenItsSessionWorksWaitsOrIsArchived() {
    let later = now.addingTimeInterval(3600)
    let snoozes = [key("idle"): later, key("working"): later, key("waiting"): later, key("archived"): later]
    let rows = [row("idle"), row("working", state: .working), row("waiting", state: .waiting), row("archived", archived: true)]
    #expect(Set(activeSnoozes(snoozes, rows: rows, now: now).keys) == [key("idle")])
}

@Test func aSnoozeOfASessionTheListDoesNotHaveYetIsKept() {
    #expect(activeSnoozes([key("unknown"): now.addingTimeInterval(60)], rows: [], now: now).keys.contains(key("unknown")))
}

@Test func aSnoozeBelongsToTheSessionOfItsHostWhenTwoHostsShareAnId() {
    let later = now.addingTimeInterval(3600)
    var other = row("a")
    other.host = "h"
    // the list is of host `h`: This Mac's `a`, which it does not list, keeps its snooze, and `h`'s `a` is snoozed until its own time
    let held = activeSnoozes([key("a"): later, SessionKey(host: "h", id: "a"): later], rows: [other], now: now)
    #expect(Set(held.keys) == [key("a"), SessionKey(host: "h", id: "a")])
    var working = other
    working.state = .working
    #expect(Set(activeSnoozes([key("a"): later, SessionKey(host: "h", id: "a"): later], rows: [working], now: now).keys) == [key("a")])
}

// MARK: who can be snoozed

@Test func aSessionThatWorksWaitsOrHasAgentWorkCannotBeSnoozed() {
    #expect(snoozeBlock(row("a"), bundle: english.bundle, locale: english.locale) == nil)
    #expect(snoozeBlock(row("a", state: .working), bundle: english.bundle, locale: english.locale) == "Stop the session to snooze it")
    #expect(snoozeBlock(row("a", state: .waiting), bundle: english.bundle, locale: english.locale) == "Answer or stop the session to snooze it")
}

@Test func aSessionWaitingOnASubagentCannotBeSnoozedButOneWithAProcessCan() {
    let subagent = BackgroundTask(id: "t1", kind: "subagent", description: "d", agentWork: true)
    let process = BackgroundTask(id: "t2", kind: "command", description: "pnpm dev", agentWork: false)
    #expect(snoozeBlock(row("a", background: [subagent]), bundle: english.bundle, locale: english.locale) != nil)
    #expect(snoozeBlock(row("a", background: [process]), bundle: english.bundle, locale: english.locale) == nil)
}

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

@Test func theSnoozedAreGroupedByTheDayTheyComeBackSoonestFirst() {
    let rows = [
        row("later", snoozedUntil: date(2027, 1, 30, 9, 0)),
        row("tomorrow", snoozedUntil: date(2027, 1, 22, 9, 0)),
        row("tonight", snoozedUntil: date(2027, 1, 21, 20, 0)),
        row("tonightSooner", snoozedUntil: date(2027, 1, 21, 18, 30)),
        row("archivedToo", archived: true, snoozedUntil: date(2027, 1, 22, 9, 0)),
        row("plain"),
    ]
    let groups = snoozedGroups(rows, now: now, calendar: utc, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Today", "Tomorrow", "Later"])
    #expect(groups.map { $0.rows.map(\.id) } == [["tonightSooner", "tonight"], ["tomorrow"], ["later"]])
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

@Test func theMenusSnoozeIsOffWithTheReasonWhileTheSessionWorks() {
    let menu = sessionMenu(row("a", state: .working), now: now, calendar: utc, bundle: english.bundle, locale: english.locale)[0]
    let options = menu.first { $0.title == "Snooze" }?.children ?? []
    #expect(options.isEmpty == false && options.allSatisfy { $0.disabledReason == "Stop the session to snooze it" })
}

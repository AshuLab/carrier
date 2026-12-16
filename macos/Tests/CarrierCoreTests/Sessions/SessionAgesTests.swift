import Foundation
import Testing
@testable import CarrierCore

@Test func theAgesAreTheFilesAndTheDefaultsWhenItHasNoneOrHasAWrongOne() {
    func ages(_ json: String) -> SessionAges { sessionsSettingsRead(json).ages }
    #expect(ages("{}") == SessionAges(archive: .days(15), delete: .days(30)))
    #expect(ages(#"{"archiveAfterDays":7,"deleteAfterDays":"never"}"#) == SessionAges(archive: .days(7), delete: .never))
    #expect(ages(#"{"archiveAfterDays":"never"}"#) == SessionAges(archive: .never, delete: .days(30)))
    for wrong in [#"0"#, #"-1"#, #"1.5"#, #""15""#, "null"] { #expect(ages(#"{"archiveAfterDays":\#(wrong)}"#) == SessionAges(), Comment(rawValue: wrong)) }
}

@Test func theFieldsSayWhyAValueIsRefusedAndNeverOnEitherSideHasNoComparison() {
    func problems(_ archive: SessionAge, _ delete: SessionAge) -> [SessionAgeField: String] {
        sessionAgeProblems(SessionAges(archive: archive, delete: delete), bundle: english.bundle, locale: english.locale)
    }
    #expect(problems(.days(15), .days(30)).isEmpty && problems(.days(15), .never).isEmpty && problems(.never, .days(5)).isEmpty && problems(.never, .never).isEmpty)
    #expect(problems(.days(30), .days(30))[.delete]?.contains("more than 30 days") == true)
    #expect(problems(.days(15), .days(10))[.delete] != nil && problems(.days(15), .days(10))[.archive] == nil)
    #expect(problems(.days(0), .days(30))[.archive] != nil && problems(.days(15), .days(-1))[.delete] != nil)
}

@Test func deleteIsOffWithTheReasonWhileArchiveIsNever() {
    #expect(deleteAgeOffReason(SessionAges(archive: .never, delete: .days(30)), bundle: english.bundle, locale: english.locale)?.contains("Archive after is Never") == true)
    #expect(deleteAgeOffReason(SessionAges(archive: .days(15), delete: .never)) == nil && deleteAgeOffReason(SessionAges()) == nil)
}

@Test func aHalfTypedDeleteFieldDoesNotBlockSavingWhileItIsOffButDoesWhenItIsOn() {
    let off = SessionAges(archive: .never, delete: .days(30))
    #expect(sessionAgeProblems(off, unparsable: [.delete], bundle: english.bundle, locale: english.locale).isEmpty)
    #expect(sessionAgeProblems(off, unparsable: [.archive], bundle: english.bundle, locale: english.locale)[.archive] == "Type a whole number of days")
    #expect(sessionAgeProblems(SessionAges(), unparsable: [.delete], bundle: english.bundle, locale: english.locale)[.delete] == "Type a whole number of days")
}

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func line(_ ages: SessionAges, on year: Int, _ month: Int, _ day: Int, unparsable: Set<SessionAgeField> = []) -> String? {
    let today = utc.date(from: DateComponents(year: year, month: month, day: day, hour: 23, minute: 30))!
    return sessionAgesLine(ages, today: today, calendar: utc, unparsable: unparsable, bundle: english.bundle, locale: english.locale)
}

@Test func theLineSaysWhenASessionLeftAloneFromTodayIsArchivedAndDeleted() {
    #expect(line(SessionAges(), on: 2026, 11, 13) == "A session you stop using today is archived on Nov 28 and deleted on Dec 13.")
    #expect(line(SessionAges(archive: .days(7), delete: .days(10)), on: 2026, 11, 13) == "A session you stop using today is archived on Nov 20 and deleted on Nov 23.")
}

@Test func theLineForNeverSaysNothingGoesOrThatItIsNeverDeleted() {
    #expect(line(SessionAges(archive: .never, delete: .days(30)), on: 2026, 11, 13) == "Sessions are never archived or deleted.")
    #expect(line(SessionAges(archive: .never, delete: .never), on: 2026, 11, 13) == "Sessions are never archived or deleted.")
    #expect(line(SessionAges(archive: .days(15), delete: .never), on: 2026, 11, 13) == "A session you stop using today is archived on Nov 28 and never deleted.")
}

@Test func theLineIsNotShownWhileAnAgeIsRefused() {
    #expect(line(SessionAges(archive: .days(30), delete: .days(30)), on: 2026, 11, 13) == nil)
    #expect(line(SessionAges(archive: .days(0), delete: .days(30)), on: 2026, 11, 13) == nil)
    #expect(line(SessionAges(), on: 2026, 11, 13, unparsable: [.archive]) == nil)
}

@Test func theYearIsWrittenOnlyForADateThatIsNotInThisYear() {
    #expect(line(SessionAges(), on: 2026, 12, 20) == "A session you stop using today is archived on Jan 4, 2027 and deleted on Jan 19, 2027.")
    #expect(line(SessionAges(), on: 2026, 12, 1) == "A session you stop using today is archived on Dec 16 and deleted on Dec 31.")
    #expect(line(SessionAges(archive: .days(15), delete: .days(45)), on: 2026, 12, 1) == "A session you stop using today is archived on Dec 16 and deleted on Jan 15, 2027.")
}

@Test func theDatesCrossTheEndOfAMonthAndALeapDay() {
    #expect(line(SessionAges(archive: .days(3), delete: .days(10)), on: 2026, 1, 30) == "A session you stop using today is archived on Feb 2 and deleted on Feb 9.")
    #expect(line(SessionAges(archive: .days(1), delete: .days(2)), on: 2028, 2, 28) == "A session you stop using today is archived on Feb 29 and deleted on Mar 1.")
    #expect(line(SessionAges(archive: .days(1), delete: .days(2)), on: 2026, 2, 28) == "A session you stop using today is archived on Mar 1 and deleted on Mar 2.")
}

@Test func theStartIsTheFilesAndRemoteWhenItHasNoneOrAWrongOne() {
    func start(_ json: String) -> WorktreeStart { sessionsSettingsRead(json).defaults.worktreeStart }
    #expect(start("{}") == .remote)
    #expect(start(#"{"worktreeStart":"local"}"#) == .local && start(#"{"worktreeStart":"remote"}"#) == .remote)
    for wrong in [#""Local""#, #""origin""#, "1", "null", "true", "[]"] { #expect(start(#"{"worktreeStart":\#(wrong)}"#) == .remote, Comment(rawValue: wrong)) }
}

@Test func theStartRowIsOffWithTheReasonWhileWorkInIsTheBaseFolder() {
    #expect(worktreeStartOffReason(workIn: .baseFolder, bundle: english.bundle, locale: english.locale) == "Only for a new worktree")
    #expect(worktreeStartOffReason(workIn: .newWorktree, bundle: english.bundle, locale: english.locale) == nil)
    #expect(WorktreeStart.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Remote branch (latest)", "Local branch"])
}

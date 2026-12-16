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

@Test func theLineIsNotShownWhileAnAgeIsRefused() {
    #expect(line(SessionAges(archive: .days(30), delete: .days(30)), on: 2026, 11, 13) == nil)
    #expect(line(SessionAges(archive: .days(0), delete: .days(30)), on: 2026, 11, 13) == nil)
    #expect(line(SessionAges(), on: 2026, 11, 13, unparsable: [.archive]) == nil)
}


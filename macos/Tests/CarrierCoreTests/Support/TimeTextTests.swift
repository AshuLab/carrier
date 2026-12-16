import Foundation
import Testing
@testable import CarrierCore

// 2027-01-15 16:00 UTC; the event is 14:32 that day, the day before, or five days before.
private let now = Date(timeIntervalSince1970: 1_800_028_800)
private let utc = TimeZone(identifier: "UTC")!
private let en = Locale(identifier: "en_US")
private let today = now.addingTimeInterval(-(88 * 60))
private let yesterday = today.addingTimeInterval(-86_400)
private let older = today.addingTimeInterval(-5 * 86_400)

private func text(_ date: Date, _ style: TimeStyle, _ hours: ClockHours = .h24, locale: Locale = en) -> String {
    timeText(date, now: now, style: style, hours: hours, locale: locale, timeZone: utc, bundle: english.bundle)
}

@Test func anAgoLineKeepsItsFormInRelativeAndBecomesTheTimeInClock() {
    let ms = { (date: Date) in Int(date.timeIntervalSince1970 * 1000) }
    let relative = TimeFormat(style: .relative, hours: .h24, locale: en, timeZone: utc)
    let clock = TimeFormat(style: .clock, hours: .h24, locale: en, timeZone: utc)
    #expect(agoText(ms(today), now: ms(now), format: relative, bundle: english.bundle) == "1h 28m ago")
    #expect(agoText(ms(today), now: ms(now), format: clock, bundle: english.bundle) == "14:32")
    #expect(agoText(ms(yesterday), now: ms(now), format: clock, bundle: english.bundle) == "Yesterday 14:32")
}

@Test func theFormatReadsTheSavedPreferencesAndDefaultsToRelativeOnTheSystemClock() {
    let name = "time-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    #expect(TimeFormat.stored(in: defaults).style == .relative && TimeFormat.stored(in: defaults).hours == .system)
    let store = AppPreferences(defaults: defaults)
    store.timeStyle = .clock
    store.clockHours = .h12
    let relaunched = TimeFormat.stored(in: UserDefaults(suiteName: name)!)
    #expect(relaunched.style == .clock && relaunched.hours == .h12)
}

@Test func theLastUpdateCheckReadsNeverUntilTheUpdaterHasChecked() {
    let format = TimeFormat(style: .relative, hours: .h24, locale: en, timeZone: utc)
    #expect(updateCheckedText(nil, now: now, format: format, bundle: english.bundle) == "Never")
    #expect(updateCheckedText(today, now: now, format: format, bundle: english.bundle) == "14:32")
    #expect(updateCheckedText(yesterday, now: now, format: format, bundle: english.bundle) == "Yesterday 14:32")
}

private func read(_ date: Date, _ style: TimeStyle, _ hours: ClockHours, in language: (bundle: Bundle, locale: Locale)) -> String {
    timeText(date, now: now, style: style, hours: hours, locale: language.locale, timeZone: utc, bundle: language.bundle)
}

@Test func theSameInstantReadsInEnglishAndInSpanish() {
    let ages: [(Double, String, String)] = [(-5, "now", "ahora"), (-300, "5m", "5 min"), (-3 * 3600, "3h", "3 h"), (-2 * 86400, "2d", "2 d")]
    for (seconds, inEnglish, inSpanish) in ages {
        let date = now.addingTimeInterval(seconds)
        #expect(read(date, .relative, .system, in: english) == inEnglish)
        #expect(read(date, .relative, .system, in: spanish) == inSpanish)
    }
    #expect(read(today, .clock, .h24, in: english) == "14:32" && read(today, .clock, .h24, in: spanish) == "14:32")
    #expect(read(yesterday, .clock, .h24, in: english) == "Yesterday 14:32")
    #expect(read(yesterday, .clock, .h24, in: spanish) == "Ayer 14:32")
    #expect(read(older, .clock, .h24, in: english) == "Jan 10 14:32")
    #expect(read(older, .clock, .h24, in: spanish) == "10 ene 14:32")
}

@Test func aMessageTimeSaysAgoWhenRelativeSoItIsNotReadAsADuration() {
    func read(_ seconds: Double, _ style: TimeStyle, in language: (bundle: Bundle, locale: Locale) = (english.bundle, en)) -> String {
        timeTextWithAgo(now.addingTimeInterval(-seconds), now: now, format: TimeFormat(style: style, hours: .h24, locale: language.locale, timeZone: utc), bundle: language.bundle)
    }
    #expect(read(5, .relative) == "now")
    #expect(read(120, .relative) == "2m ago")
    #expect(read(3 * 3600, .relative) == "3h ago")
    #expect(read(2 * 86400, .relative) == "2d ago")
    #expect(read(120, .relative, in: (spanish.bundle, Locale(identifier: "es"))) == "hace 2 min")
    // a clock time is the clock time, with no "ago"
    #expect(read(88 * 60, .clock) == "14:32")
}

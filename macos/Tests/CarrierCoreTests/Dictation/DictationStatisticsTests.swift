import Foundation
import Testing
@testable import CarrierCore

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.locale = Locale(identifier: "en_US")
    return calendar
}

/// 2023-11-14 12:00 UTC.
private let now = Date(timeIntervalSince1970: 1_699_963_200)

private func count(daysAgo: Int, words: Int, dictations: Int = 1, seconds: Double = 10, hour: Int = 9, longest: Double? = nil) -> DictationCount {
    let day = dictationDayKey(now.addingTimeInterval(-Double(daysAgo) * 86400), calendar: utc)
    return DictationCount(day: day, hour: hour, model: "Apple", dictations: dictations, words: words, seconds: seconds, longest: longest ?? seconds)
}

@Test func timeSavedIsTheTypingTimeMinusTheSpeakingTimeAndNeverNegative() {
    #expect(timeSaved(words: 0, speaking: .seconds(30), wpm: 40) == .zero)
    #expect(timeSaved(words: 100, speaking: .seconds(30), wpm: 0) == .zero)
    // 20 words at 40 a minute is 30 s of typing, and 60 s of speaking is longer
    #expect(timeSaved(words: 20, speaking: .seconds(60), wpm: 40) == .zero)
    // 100 words at 40 a minute is 150 s of typing, minus 30 s of speaking
    #expect(timeSaved(words: 100, speaking: .seconds(30), wpm: 40) == .seconds(120))
}

@Test func theLastDayIsTheHourNowAndThe23BeforeItAgainstThe24Before() {
    // now is 12:00, so the window starts at 13:00 yesterday
    let counts = [
        count(daysAgo: 0, words: 10, hour: 12), count(daysAgo: 1, words: 20, hour: 13), count(daysAgo: 1, words: 40, hour: 12), count(daysAgo: 2, words: 80, hour: 12),
    ]
    let day = dictationFigures(counts, range: .day, now: now, calendar: utc)
    #expect(day.current.words == 30 && day.previous?.words == 40)
    #expect(day.days.count == 24 && day.days.first?.words == 20 && day.days.last?.words == 10)
    #expect(dictationHours(counts, range: .day, now: now, calendar: utc).dictations.reduce(0, +) == 2)
}

@Test func allTimeRunsFromTheFirstDayAndHasNothingBeforeIt() {
    let counts = [count(daysAgo: 3, words: 5), count(daysAgo: 1, words: 7)]
    let all = dictationFigures(counts, range: .all, now: now, calendar: utc)
    #expect(all.previous == nil && all.current.words == 12 && all.days.count == 4)
    #expect(dictationFigures([], range: .all, now: now, calendar: utc).days.count == 1)
}

@Test func theStreakIsTheLongestRunOfDaysInARowAndAGapEndsIt() {
    let counts = [0, 1, 2, 4, 5, 6, 7, 9].map { count(daysAgo: $0, words: 1) }
    #expect(statisticsRecords(counts, calendar: utc).streak == 4)
    #expect(statisticsRecords([count(daysAgo: 3, words: 1), count(daysAgo: 3, words: 1, hour: 10)], calendar: utc).streak == 1)
    #expect(statisticsRecords([count(daysAgo: 0, words: 1), count(daysAgo: 2, words: 1)], calendar: utc).streak == 1)
}

@MainActor @Test func theTypingSpeedStartsAtFortyStaysWithinTenAndTwoHundredAndResetsWithDictation() {
    let name = "typing-speed-\(UUID().uuidString)"
    let store = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(store.dictationTypingSpeed == 40 && AppPreferences.dictationTypingSpeedKey == "dictation.statistics.wpm")
    store.dictationTypingSpeed = 65
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).dictationTypingSpeed == 65)
    store.dictationTypingSpeed = 5
    #expect(store.dictationTypingSpeed == 10)
    store.dictationTypingSpeed = 500
    #expect(store.dictationTypingSpeed == 200)
    store.reset(.dictation)
    #expect(store.dictationTypingSpeed == 40)
}

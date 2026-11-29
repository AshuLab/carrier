import Foundation

// Putting a session off for later: when the options offer to bring it back, how those times read, and which snoozes still hold. The rules are
// here so they are tested; the app keeps them (`SnoozeStore`) and the views draw them.

/// What the Snooze menu offers, in the order it lists them. Custom is a date the person picks, not an option.
public enum SnoozeOption: CaseIterable, Hashable {
    case thisEvening, inOneHour, inThreeHours, tomorrow, nextWeek

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .thisEvening: Copy.snoozeThisEvening(bundle: bundle, locale: locale)
        case .inOneHour: Copy.snoozeInOneHour(bundle: bundle, locale: locale)
        case .inThreeHours: Copy.snoozeInThreeHours(bundle: bundle, locale: locale)
        case .tomorrow: Copy.snoozeTomorrow(bundle: bundle, locale: locale)
        case .nextWeek: Copy.snoozeNextWeek(bundle: bundle, locale: locale)
        }
    }
}

/// The hour a day starts at for a snooze that says a day (tomorrow, next week), and the hour "this evening" is.
private let snoozeMorning = 9, snoozeEvening = 18

/// When the option brings the session back from `now`; nil when it does not offer itself (this evening once it is past six).
public func snoozeDate(_ option: SnoozeOption, now: Date, calendar: Calendar = .current) -> Date? {
    switch option {
    case .thisEvening:
        guard let evening = calendar.date(bySettingHour: snoozeEvening, minute: 0, second: 0, of: now), evening > now else { return nil }
        return evening
    case .inOneHour:
        return calendar.date(byAdding: .hour, value: 1, to: now)
    case .inThreeHours:
        return calendar.date(byAdding: .hour, value: 3, to: now)
    case .tomorrow:
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        return calendar.date(bySettingHour: snoozeMorning, minute: 0, second: 0, of: tomorrow)
    case .nextWeek:
        // the first Monday at nine that is not today: from the start of tomorrow on
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        let monday = DateComponents(hour: snoozeMorning, minute: 0, weekday: 2)
        return calendar.nextDate(after: tomorrow.addingTimeInterval(-1), matching: monday, matchingPolicy: .nextTime)
    }
}

/// The options that offer themselves now, each with the time it brings the session back, in the menu's order.
public func snoozeOffers(now: Date, calendar: Calendar = .current) -> [(option: SnoozeOption, date: Date)] {
    SnoozeOption.allCases.compactMap { option in snoozeDate(option, now: now, calendar: calendar).map { (option, $0) } }
}

/// The time at the right of an option: the hour when it is today or tomorrow ("6:00 PM", "9:00 AM": the option's own name says the day), the day
/// and the hour when it is later ("Mon 9:00 AM").
public func snoozeMenuTime(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
    let near = calendar.isDate(date, inSameDayAs: now) || calendar.isDate(date, inSameDayAs: tomorrow)
    return near ? date.formatted(style.hour().minute()) : date.formatted(style.weekday(.abbreviated).hour().minute())
}

/// When a snoozed session comes back, for its row: "Today 6:00 PM", "Tomorrow 9:00 AM", the weekday inside the week ("Mon 9:00 AM") and
/// the date after it ("Dec 3, 9:00 AM").
public func snoozeWhen(_ date: Date, now: Date, calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    let time = date.formatted(style.hour().minute())
    let today = calendar.startOfDay(for: now)
    let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
    switch days {
    case ..<1: return Copy.snoozeToday(time: time, bundle: bundle, locale: locale)
    case 1: return Copy.snoozeTomorrowAt(time: time, bundle: bundle, locale: locale)
    case 2..<7: return date.formatted(style.weekday(.abbreviated).hour().minute())
    default: return date.formatted(style.month(.abbreviated).day().hour().minute())
    }
}

/// Why a session cannot be snoozed now, nil when it can: the same sessions the Archive refuses, the ones that work, wait for an answer or
/// have agent work running, so the button says it beforehand and is off. A background process does not block it: snoozing leaves it running.
public func snoozeBlock(_ row: SessionRow, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch row.state {
    case .working: Copy.snoozeBlockWorking(bundle: bundle, locale: locale)
    case .waiting: Copy.snoozeBlockWaiting(bundle: bundle, locale: locale)
    case .idle, .done:
        row.background.filter(\.agentWork).isEmpty ? nil : Copy.snoozeBlockBackground(count: row.background.filter(\.agentWork).count, bundle: bundle, locale: locale)
    }
}

/// The snoozes that still hold: one stops at its time, when its session is archived, and when its session works or waits (opened and
/// answered from the Snoozed section, say) since a session that needs the person is not put off. A session the list does not have yet (the
/// host has not answered) keeps its snooze until its time.
public func activeSnoozes(_ snoozes: [String: Date], rows: [SessionRow], now: Date) -> [String: Date] {
    snoozes.filter { id, until in
        guard until > now else { return false }
        guard let row = rows.first(where: { $0.id == id }) else { return true }
        return row.archived == false && snoozeBlock(row) == nil
    }
}

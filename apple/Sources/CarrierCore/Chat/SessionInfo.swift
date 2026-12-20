import Foundation

/// The state line of a session's info card on the iPhone: "Working", "Waiting for you", "Asleep", "Archived", and for an idle one when it last answered ("Idle · answered 10:20 PM", with the day when it was not today).
public func sessionInfoState(_ row: SessionRow, now: Date, calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    if row.archived { return Copy.sessionArchivedTag(bundle: bundle, locale: locale) }
    switch row.status {
    case .working: return Copy.sessionStatusWorking(bundle: bundle, locale: locale)
    case .needsYou: return Copy.sessionWaitingForYou(bundle: bundle, locale: locale)
    case .asleep: return Copy.sessionStatusAsleep(bundle: bundle, locale: locale)
    case .idle, .unread:
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let time = row.updatedAt.formatted(calendar.isDate(row.updatedAt, inSameDayAs: now) ? style.hour().minute() : style.month(.abbreviated).day().hour().minute())
        return Copy.phoneInfoIdle(time: time, bundle: bundle, locale: locale)
    }
}

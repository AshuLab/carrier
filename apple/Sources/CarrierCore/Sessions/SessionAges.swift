import Foundation

// The Sessions section of Settings that needs no view: the two ages of the session lifecycle (docs/specs/session-lifecycle.md), read from and
// changed through `editSessionsSettings` (ConfigRequests.swift), which Node writes into the sessions service's own `sessions.json` (ADR 0034, ADR 0019, ADR 0053). The host reads the file each pass, so a save is used with no restart.

/// An age of the session clock: a whole number of days, or `never` (that part of the clock is off).
public enum SessionAge: Equatable, Sendable {
    case days(Int)
    case never
}

/// `archiveAfterDays` and `deleteAfterDays` of `sessions.json`.
public struct SessionAges: Equatable, Sendable {
    public var archive: SessionAge
    public var delete: SessionAge
    public init(archive: SessionAge = .days(defaultArchiveAfterDays), delete: SessionAge = .days(defaultDeleteAfterDays)) {
        self.archive = archive
        self.delete = delete
    }
}

/// The host's defaults (src/sessions/config.ts); a value equal to its default is left out of the file.
public let defaultArchiveAfterDays = 15
public let defaultDeleteAfterDays = 30
/// The same two for a scratch session (`scratchArchiveAfterDays`, `scratchDeleteAfterDays`; ADR 0105).
public let defaultScratchArchiveAfterDays = 3
public let defaultScratchDeleteAfterDays = 7
/// How long a voice call is kept (`callDeleteAfterDays`; ADR 0115).
public let defaultCallDeleteAfterDays = 30

extension SessionAges {
    /// A scratch session's ages when `sessions.json` says none.
    public static let scratchDefaults = SessionAges(archive: .days(defaultScratchArchiveAfterDays), delete: .days(defaultScratchDeleteAfterDays))
}

public enum SessionAgeField { case archive, delete }

/// What the fields say is wrong, in words, by field: a number under one day, and (on delete) a delete age that is not greater than the
/// archive age. The host's own rule: with `never` on either side there is no comparison.
public func sessionAgeProblems(_ ages: SessionAges, unparsable: Set<SessionAgeField> = [], bundle: Bundle? = nil, locale: Locale = .current) -> [SessionAgeField: String] {
    var problems: [SessionAgeField: String] = [:]
    for (field, age) in [(SessionAgeField.archive, ages.archive), (.delete, ages.delete)] {
        if case .days(let days) = age, days < 1 { problems[field] = Copy.sessionAgeWholeNumber(bundle: bundle, locale: locale) }
    }
    if case .days(let archive) = ages.archive, case .days(let delete) = ages.delete, problems[.delete] == nil, delete <= archive {
        problems[.delete] = Copy.sessionAgeGreaterThanArchive(days: archive, bundle: bundle, locale: locale)
    }
    // a field whose text is not a number is refused, except the delete one while it is off: it is not saved then, so it cannot block the other
    for field in unparsable where !(field == .delete && deleteAgeOffReason(ages) != nil) { problems[field] = Copy.sessionAgeMustBeNumber(bundle: bundle, locale: locale) }
    return problems
}

/// Why the delete field is off, in words; nil when it is on. Archive at `never` means nothing is deleted by the clock, whatever delete says.
public func deleteAgeOffReason(_ ages: SessionAges, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    ages.archive == .never ? Copy.sessionAgeDeleteOff(bundle: bundle, locale: locale) : nil
}

/// The sentence of the Sessions page about a session left alone from `today`, in dates: both ages count from the same last activity, so both
/// dates are `today` plus each age. The year is written only for a date that is not in `today`'s year. nil while an age is refused (or its
/// field is `unparsable`), since the dates would be a guess.
public func sessionAgesLine(
    _ ages: SessionAges, today: Date, calendar: Calendar = .current, unparsable: Set<SessionAgeField> = [], bundle: Bundle? = nil, locale: Locale = .current
) -> String? {
    guard sessionAgeProblems(ages, unparsable: unparsable, bundle: bundle, locale: locale).isEmpty else { return nil }
    guard case .days(let archive) = ages.archive else { return Copy.sessionAgeNever(bundle: bundle, locale: locale) }
    func date(after days: Int) -> String {
        let day = calendar.date(byAdding: .day, value: days, to: today) ?? today
        let formatter = DateFormatter()
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: today)
        (formatter.locale, formatter.calendar, formatter.timeZone) = (locale, calendar, calendar.timeZone)
        formatter.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "yMMMd")
        return formatter.string(from: day)
    }
    guard case .days(let delete) = ages.delete else { return Copy.sessionAgeArchivedNeverDeleted(archive: date(after: archive), bundle: bundle, locale: locale) }
    return Copy.sessionAgeArchivedAndDeleted(archive: date(after: archive), delete: date(after: delete), bundle: bundle, locale: locale)
}

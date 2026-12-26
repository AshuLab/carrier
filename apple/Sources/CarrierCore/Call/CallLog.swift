import Foundation

/// One voice call of the log: a call is a session of its own, so its conversation is that session's (ADR 0115).
public struct CallEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let agent: String
    public let started: Date
    /// How long it lasted; nil while it goes on, and for one whose app was closed before it could say.
    public let seconds: Int?
    /// The first thing the person said; nil when nobody spoke.
    public let said: String?
    /// The last thing the operator said.
    public let answered: String?

    /// "3m 12s", nil when it is not known.
    public var duration: String? { seconds.map { 60..<3600 ~= $0 ? "\($0 / 60)m \($0 % 60)s" : formatDuration($0 * 1000) } }

    /// "Friday, December 25 at 17:44 · 3m 12s", with the year when it is not this one.
    public func title(now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).month(.wide).day().hour().minute()
        let day = started.formatted(calendar.isDate(started, equalTo: now, toGranularity: .year) ? style : style.year())
        return [day.prefix(1).uppercased(with: locale) + day.dropFirst(), duration].compactMap(\.self).joined(separator: " · ")
    }
}

/// The calls among a host's sessions, newest first.
public func callLog(_ sessions: [SessionRecord]) -> [CallEntry] {
    // the title a call has until it ends, and the only one of those made before the log
    let unnamed = ["en", "es"].map { Copy.callsOperator(bundle: Copy.bundle($0), locale: Locale(identifier: $0)) }
    return sessions.filter(\.call).sorted { $0.createdAt > $1.createdAt }.map { session in
        CallEntry(
            id: session.id, agent: session.agent, started: Date(timeIntervalSince1970: Double(session.createdAt) / 1000), seconds: session.callSeconds,
            said: session.title.flatMap { unnamed.contains($0) ? nil : $0 }, answered: session.lastMessage)
    }
}

/// The call before one of the log and the one after it; nil at each end.
public func callsBeside(_ id: String, in log: [CallEntry]) -> (older: CallEntry?, newer: CallEntry?) {
    guard let at = log.firstIndex(where: { $0.id == id }) else { return (nil, nil) }
    return (log.dropFirst(at + 1).first, at == 0 ? nil : log[at - 1])
}

/// The calls that match a search, by day, the newest first.
public func callDays(_ log: [CallEntry], matching query: String, calendar: Calendar = .current) -> [(day: Date, calls: [CallEntry])] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let found = needle.isEmpty ? log : log.filter { [$0.said, $0.answered, $0.agent].contains { $0?.localizedStandardContains(needle) == true } }
    return Dictionary(grouping: found) { calendar.startOfDay(for: $0.started) }.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
}

/// What a call is listed by: the first sentence the person said with something in it, else the first word they said.
public func callName(_ said: [String]) -> String? { said.first { $0.split(separator: " ").count > 2 } ?? said.first }

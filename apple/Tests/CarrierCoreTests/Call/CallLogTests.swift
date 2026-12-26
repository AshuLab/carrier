import Foundation
import Testing
@testable import CarrierCore

private func record(_ id: String, at: Double, call: Bool = true, title: String? = nil, seconds: Int? = nil) throws -> SessionRecord {
    var fields: [String: Any] = ["id": id, "agent": "claude", "harness": "claude", "folder": "/c/\(id)", "origin": "started", "state": "idle", "createdAt": Int(at * 1000), "archived": false, "live": false, "lastActiveAt": Int(at * 1000), "call": call]
    fields["title"] = title
    fields["callSeconds"] = seconds
    return try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: fields))
}

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
private let christmas = 1_798_220_640.0 // 2026-12-25 17:44 UTC, a Friday

@Test func theLogHasOnlyTheCallsTheNewestFirstAndEachKnowsTheOnesBesideIt() throws {
    let log = callLog([
        try record("old", at: christmas - 86400, title: "how is the login session?", seconds: 192), try record("chat", at: christmas, call: false),
        try record("new", at: christmas, title: "Operador"), try record("mid", at: christmas - 60, title: "Operator"),
    ])
    #expect(log.map(\.id) == ["new", "mid", "old"])
    // the name of a call that has none yet is nothing the person said, in either language
    #expect(log.map(\.said) == [nil, nil, "how is the login session?"])
    #expect(callsBeside("mid", in: log).older?.id == "old" && callsBeside("mid", in: log).newer?.id == "new")
    #expect(callsBeside("new", in: log).newer == nil && callsBeside("old", in: log).older == nil)
    #expect(callsBeside("gone", in: log).older == nil && callsBeside("gone", in: log).newer == nil)

    let days = callDays(log, matching: " ", calendar: utc)
    #expect(days.map { $0.calls.map(\.id) } == [["new", "mid"], ["old"]])
    #expect(callDays(log, matching: "LOGIN", calendar: utc).flatMap(\.calls).map(\.id) == ["old"])
}

@Test func aCallIsTitledByItsDayItsTimeAndHowLongItLasted() throws {
    let call = try #require(callLog([try record("a", at: christmas, seconds: 192)]).first)
    let now = Date(timeIntervalSince1970: christmas + 3600)
    let english = call.title(now: now, calendar: utc, locale: Locale(identifier: "en_US"))
    #expect(english.contains("Friday, December 25") && english.contains("5:44") && english.hasSuffix(" · 3m 12s") && english.contains("2026") == false)
    let spanish = call.title(now: now, calendar: utc, locale: Locale(identifier: "es_ES"))
    #expect(spanish.hasPrefix("Viernes, 25 de diciembre") && spanish.contains("17:44"))
    // another year says it, and a call whose length nobody told says none
    let unknown = try #require(callLog([try record("b", at: christmas)]).first)
    let later = unknown.title(now: now.addingTimeInterval(30 * 86400), calendar: utc, locale: Locale(identifier: "en_US"))
    #expect(later.contains("2026") && later.contains(" · ") == false)
}

@Test func aCallIsNamedByTheFirstSentenceWithSomethingInIt() {
    #expect(callName([]) == nil)
    #expect(callName(["hola"]) == "hola")
    #expect(callName(["hola", "¿cómo va la sesión del login?", "bien"]) == "¿cómo va la sesión del login?")
}

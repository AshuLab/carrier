import Foundation
import Testing
@testable import CarrierCore

/// chat-session-marks.json is written by `src/sessions/server.test.ts` (UPDATE_FIXTURES=1): the requests that set the marks and a `list` reply that carries them (ADR 0103).
private func golden() throws -> [String: Any] {
    let url = testPaths().fixtures.appendingPathComponent("chat-session-marks.json")
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

@Test func aListedSessionCarriesItsMarksAndOneWithNoneIsNotPinnedNotSnoozedAndNeverSeen() throws {
    let reply = try #require(try golden()["reply"] as? [String: Any])
    let data = try JSONSerialization.data(withJSONObject: try #require(reply["data"] as? [String: Any]))
    struct Listed: Decodable { let sessions: [SessionRecord] }
    let sessions = try JSONDecoder().decode(Listed.self, from: data).sessions
    #expect(sessions.map(\.pinned) == [true, false])
    #expect(sessions.map(\.snoozedUntil) == [1_792_090_000_000, nil])
    #expect(sessions.map(\.seenAt) == [1_792_003_700_000, nil])
}

@Test func aHostThatSaysNoMarksIsNotPinnedNotSnoozedAndNeverSeen() throws {
    let json = #"{"id": "s", "agent": "claude", "harness": "claude", "folder": "/w", "state": "idle", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true}"#
    let record = try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
    #expect(record.pinned == false && record.snoozedUntil == nil && record.seenAt == nil)
}

@Test func theRequestsThatSetTheMarksNameTheSessionAndOneTypedField() throws {
    let requests = try #require(try golden()["requests"] as? [[String: Any]])
    #expect(requests.map { $0["cmd"] as? String } == ["pin", "snooze", "snooze", "seen"])
    #expect(requests.map { $0.keys.sorted() } == [["cmd", "pinned", "sessionId"], ["cmd", "sessionId", "until"], ["cmd", "sessionId", "until"], ["cmd", "sessionId", "at"]].map { $0.sorted() })
    #expect(requests[2]["until"] is NSNull)
}

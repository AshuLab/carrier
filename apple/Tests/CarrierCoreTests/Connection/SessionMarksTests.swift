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

@Test func theClientSendsTheGoldenRequestsAndTheHostKeepsWhatTheyChangeAndRefusesAMissingSession() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let id = try #require(try await host.list(archived: false).first { $0.pinned == false && $0.snoozedUntil == nil }?.id)
    func marks() async throws -> SessionRecord { try #require(try await host.list(archived: false).first { $0.id == id }) }
    func expectPinned(_ pinned: Bool) async throws { let record = try await marks(); #expect(record.pinned == pinned) }
    func expectSnooze(_ until: Int?) async throws { let record = try await marks(); #expect(record.snoozedUntil == until) }
    func expectSeen(_ at: Int?) async throws { let record = try await marks(); #expect(record.seenAt == at) }
    let requests = try #require(try golden()["requests"] as? [[String: Any]])
    let (pin, snooze, wake, seen) = (requests[0], requests[1], requests[2], requests[3])
    try await host.pin(id, try #require(pin["pinned"] as? Bool))
    try await expectPinned(true)
    try await host.snooze(id, until: Date(ms: try #require(snooze["until"] as? Int)))
    try await expectSnooze(snooze["until"] as? Int)
    #expect(wake["until"] is NSNull)
    try await host.snooze(id, until: nil)
    try await expectSnooze(nil)
    try await host.seen(id, at: Date(ms: try #require(seen["at"] as? Int)))
    try await expectSeen(seen["at"] as? Int)
    // the last write wins, even an older time, and Mark as unread is the epoch
    try await host.seen(id, at: Date(ms: 0))
    try await expectSeen(0)
    try await host.pin(id, false)
    try await expectPinned(false)
    await #expect(throws: ControlError.remote(Refusal(code: "session.unknown", text: "unknown session"))) { try await host.pin("00000000-0000-4000-8000-000000000000", true) }
    await #expect(throws: ControlError.remote(Refusal(code: "session.unknown", text: "unknown session"))) { try await host.seen("00000000-0000-4000-8000-000000000000", at: Date()) }
}

@Test func aMarkedSessionOfTheFixtureHostShowsInItsRowsAndTheChangeIsAnnounced() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let records = try await host.list(archived: false)
    let rows = sessionRows(records, bundle: english.bundle, locale: english.locale)
    #expect(rows.filter(\.unread).map(\.id) == ["a1000000-0000-4000-8000-000000000001", "a1000000-0000-4000-8000-000000000002"])
    #expect(rows.filter(\.pinned).map(\.id) == ["a1000000-0000-4000-8000-000000000004"])
    // marking one unread is the epoch: the same row now reads unread, as the server's list says
    let plain = try #require(rows.first { $0.seenAt == nil && $0.state == .idle && $0.id != "a1000000-0000-4000-8000-000000000004" })
    try await host.seen(plain.id, at: Date(ms: 0))
    let again = sessionRows(try await host.list(archived: false), bundle: english.bundle, locale: english.locale)
    #expect(again.first { $0.id == plain.id }?.unread == true)
}

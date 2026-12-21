import Foundation
import Testing

@testable import CarrierCore

private func record(_ id: String, state: String, folder: String = "/Users/dev/api-core", active: Int, snoozedUntil: Int? = nil) throws -> SessionRecord {
    var fields: [String: Any] = ["id": id, "agent": "claude", "harness": "claude", "folder": folder, "title": id, "state": state, "createdAt": 0, "lastActiveAt": active, "archived": false, "live": true]
    fields["snoozedUntil"] = snoozedUntil
    return try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: fields))
}

@Test func theConnectedSummarySaysOnlyWhatTheServerSaid() throws {
    let nothing = ConnectedSummary(nil, offers: nil)
    #expect((nothing.sessions, nothing.agents, nothing.waiting) == (nil, nil, nil))
    let stale = SessionsUpdate(active: [], archived: [], stale: true)
    #expect(ConnectedSummary(stale, offers: nil).sessions == nil)
}

@Test func theConnectedSummaryNamesTheLatestSessionThatWaits() throws {
    let update = try SessionsUpdate(
        active: [
            record("old", state: "waiting_approval", active: 1), record("Fix the retry backoff", state: "waiting_approval", active: 2),
            record("snoozed", state: "waiting_approval", active: 3, snoozedUntil: 10_000_000), record("busy", state: "working", active: 4),
        ], archived: [])
    let offers = HostOffers(rev: "1", agents: [ChatAgent(name: "claude", harness: "claude", found: true), ChatAgent(name: "codex", harness: "codex", found: false)])
    let summary = ConnectedSummary(update, offers: offers, now: Date(timeIntervalSince1970: 100))
    #expect(summary.sessions == 4)
    #expect(summary.agents == 1)
    #expect(summary.waiting?.title == "Fix the retry backoff")
    #expect(summary.waiting?.detail == "api-core · Claude")
}

@Test func onlyTailscalesRangesAreTailscaleAddresses() {
    for address in ["100.64.0.1", "100.127.255.254", "fd7a:115c:a1e0::1", "fd7a:115c:a1e0:ab12:4843:cd96:6258:1"] { #expect(isTailscaleAddress(address), Comment(rawValue: address)) }
    for address in ["100.63.0.1", "100.128.0.1", "10.0.0.1", "127.0.0.1", "192.168.1.4", "fd00::1", "fe80::1%utun3", "studio.ts.net"] { #expect(isTailscaleAddress(address) == false, Comment(rawValue: address)) }
}

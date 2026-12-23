import Foundation
import Testing
@testable import CarrierCore

// What a host says its `sessions.json` holds (`getSessionsSettings`, ADR 0080 step 4): the reply is the golden file src/sessions/server.test.ts writes, and what the app writes back is
// the golden request of `editSessionsSettings` (ConfigRequestsTests).

/// The reply of a host whose `settings` object is `json`, as the app decodes it.
func sessionsSettingsRead(_ json: String) -> SessionsSettingsRead {
    (try? JSONDecoder().decode(SessionsSettingsRead.self, from: Data(#"{"settings":\#(json)}"#.utf8))) ?? SessionsSettingsRead()
}

@Test func theGoldenReplyIsWhatTheHostSaysAndTheAppReadsItAllWithTheDefaultsIn() throws {
    let file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-sessions-settings.json"))) as? [String: Any])
    let request = try #require(file["request"] as? [String: Any])
    #expect(request["cmd"] as? String == "getSessionsSettings")
    let reply = try #require(file["reply"] as? [String: Any])
    let data = try JSONSerialization.data(withJSONObject: try #require(reply["data"]))
    let read = try JSONDecoder().decode(SessionsSettingsRead.self, from: data)
    #expect(read.ages == SessionAges(archive: .days(15), delete: .days(60)) && read.idleClose == .tenMinutes)
    #expect(read.scratchAges == .scratchDefaults)
    #expect(read.defaults == SessionsDefaults(start: NewSessionStart(agent: "claude", model: "opus", effort: "high", access: ["permissionMode": "plan"]), workIn: .newWorktree, worktreeStart: .remote))
}

@Test func aHostWithNothingSetHasTheBuiltInDefaultsAndAWrongValueReadsAsItsDefault() {
    #expect(sessionsSettingsRead("{}").defaults == SessionsDefaults())
    #expect(SessionsDefaults().start == NewSessionStart() && SessionsDefaults().workIn == .baseFolder && SessionsDefaults().worktreeStart == .remote)
    let wrong = sessionsSettingsRead(#"{"worktreeStart":"origin","newSession":{"agent":5,"workIn":"somewhere","access":{"a":1},"model":"opus"}}"#).defaults
    #expect(wrong == SessionsDefaults(start: NewSessionStart(model: "opus")))
    #expect(sessionsSettingsRead(#"{"newSession":"claude"}"#).defaults == SessionsDefaults())
}


@Test func thePersonsInstructionsAreReadWrittenAndABlankTextRemovesThem() {
    #expect(sessionsSettingsRead(#"{"instructions":"Be brief."}"#).instructions == "Be brief.")
    #expect(sessionsSettingsRead(#"{"instructions":""}"#).instructions == "")
    // an older host has no such setting
    #expect(sessionsSettingsRead("{}").instructions == nil)
    #expect(SessionsSettingChanges.instructions("Be brief.").values == ["instructions": .text("Be brief.")])
    #expect(SessionsSettingChanges.instructions(" \n ").values == ["instructions": .remove])
    // counted as the host counts: in UTF-16 units
    #expect(sessionInstructionsLength("a👍") == 3)
}

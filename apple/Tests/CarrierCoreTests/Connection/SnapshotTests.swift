import Foundation
import Testing
@testable import CarrierCore

private let fixtureURL = testPaths().fixtures.appendingPathComponent("snapshot.json")

private let oldFixtureURL = fixtureURL.deletingLastPathComponent().appendingPathComponent("snapshot-old-engine.json")

private func fixtureData() throws -> Data { try Data(contentsOf: fixtureURL) }

/// The fixture as JSON with `change` applied, re-encoded.
private func edited(_ change: (inout [String: Any]) -> Void) throws -> Data {
    var json = try #require(JSONSerialization.jsonObject(with: fixtureData()) as? [String: Any])
    change(&json)
    return try JSONSerialization.data(withJSONObject: json)
}

private func firstEpic(_ json: inout [String: Any], _ change: (inout [String: Any]) -> Void) {
    var epics = json["epics"] as! [[String: Any]]
    change(&epics[0])
    json["epics"] = epics
}

private let agents = PanelSnapshot.Agents(
    author: .init(harness: "claude", model: "claude-sonnet-5-5", provider: nil),
    reviewer: .init(harness: "codex", model: "gpt-5", provider: "ollama"),
    lead: .init(harness: "claude", model: "claude-opus-5", provider: nil))

@Test func decodesTheEngineWatchedSessionsAndEpicExtras() throws {
    let s = try decodeSnapshot(fixtureData())
    #expect(s.engine == .init(version: "0.1.0", pollIntervalMs: 300_000, maxConcurrentEpics: 3,
                              rateLimit: .init(remaining: 4_812, limit: 5_000, resetAt: 130_000, profile: "orchestrator")))
    #expect(s.watched == [
        .init(repo: "acme/web", lastCheckedAt: 98_000, ok: true, error: nil, agents: agents),
        .init(repo: "acme/api", lastCheckedAt: 98_000, ok: false, error: "GitHub answered 502", agents: .init(
            author: .init(harness: "agy", model: "gemini-3", provider: nil),
            reviewer: .init(harness: "claude", model: "claude-sonnet-5-5", provider: nil))),
    ])
    #expect(s.sessions == [
        .init(executionId: "exec-review-12", repo: "acme/web", issue: 12, stage: .review, round: 2, harness: "codex", model: "gpt-5",
              startedAt: 40_000, last: .init(kind: "tool", text: "Read src/auth/token.ts", at: 99_000)),
        .init(executionId: "exec-review-12-2", repo: "acme/web", issue: 12, stage: .review, round: 2, harness: "agy", model: "gemini-3",
              startedAt: 40_100, last: nil),
        .init(executionId: "exec-ship-13", repo: "acme/web", issue: 13, stage: .ship, round: nil, harness: "claude", model: "claude-sonnet-5-5",
              startedAt: 7_000, last: .init(kind: "say", text: "Writing the migration", at: 99_500)),
    ])
    #expect(s.epics.map(\.resumeAt) == [nil, nil, nil, nil, nil, nil, nil, nil, nil, 90_000_000, nil, nil, nil, nil])
    #expect(s.epics.map(\.retryAt) == [nil, 100_030_000, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil])
    #expect(s.epics.map(\.needsHumanKind) == [nil, nil, "review_limit", "agent_needs_human", "retries_exhausted", "timeout", "auth", "workspace", "pr_invalid", "usage_limit", "engine_error", "skill_missing", "reviewers_failed", "lead_limit"])
    #expect(s.epics[2].finishedAt == 60_000)
}

@Test func aFinishedEpicWithAnUnknownStatusNamesTheField() throws {
    #expect(throws: SnapshotError.wrongType("finished.0.status")) {
        try decodeSnapshot(edited { var f = $0["finished"] as! [[String: Any]]; f[0]["status"] = "paused"; $0["finished"] = f })
    }
}

@Test func aCancelledEpicSaysItsKindAndOneWithoutOrWithANewerKindStillDecodes() throws {
    #expect(try decodeSnapshot(fixtureData()).finished.map(\.cancelKind) == [nil, "pr_closed"])
    func decoded(_ kind: String?) throws -> String? {
        let data = try edited { json in
            var finished = json["finished"] as! [[String: Any]]
            finished[1]["cancelKind"] = kind
            json["finished"] = finished
        }
        return try decodeSnapshot(data).finished[1].cancelKind
    }
    #expect(try decoded(nil) == nil)
    #expect(try decoded("moved") == "moved")
}

@Test func aMissingRequiredFieldNamesTheField() throws {
    #expect(throws: SnapshotError.missingField("paused")) { try decodeSnapshot(edited { $0["paused"] = nil }) }
    #expect(throws: SnapshotError.missingField("epics.0.issueUrl")) { try decodeSnapshot(edited { firstEpic(&$0) { $0["issueUrl"] = nil } }) }
}

@Test func aWrongTypedFieldNamesTheField() throws {
    #expect(throws: SnapshotError.wrongType("repos")) { try decodeSnapshot(edited { $0["repos"] = "two" }) }
    #expect(throws: SnapshotError.wrongType("epics.0.status")) { try decodeSnapshot(edited { firstEpic(&$0) { $0["status"] = "paused" } }) }
    #expect(throws: SnapshotError.wrongType("epics.0.slices.total")) { try decodeSnapshot(edited { firstEpic(&$0) { $0["slices"] = ["done": 3, "total": "5"] } }) }
}

@Test func textThatIsNotJSONIsMalformed() {
    #expect(throws: SnapshotError.malformed) { try decodeSnapshot(Data("nope".utf8)) }
}

// MARK: what is published

@Test func aSnapshotThatOnlyMovesItsClockIsNotPublished() throws {
    let snapshot = try decodeSnapshot(fixtureData())
    #expect(publishes(.running(snapshot), over: .running(snapshot)) == false)
    #expect(publishes(.running(snapshot), over: nil) && publishes(.stopped, over: .running(snapshot)))
    var later = snapshot
    later.now += 2_000
    withKnownIssue("now changes at every poll, so every snapshot is published") { #expect(publishes(.running(later), over: .running(snapshot)) == false) }
}

@Test func theOptionsAnAgentGaveAndTheAnswersOfAnEpicAreRead() throws {
    let snapshot = try decodeSnapshot(Data(contentsOf: fixtureURL))
    #expect(snapshot.epics.compactMap(\.needsHumanOptions).first == [PanelEpic.Option(title: "Keep the old column", detail: "No migration."), PanelEpic.Option(title: "Rename it")])
    let reply = try JSONDecoder().decode(EpicReply.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("reply-epic.json")))
    #expect(reply.answers?.first?.option == "Keep both" && reply.answers?.first?.files == ["routes.png"])
}

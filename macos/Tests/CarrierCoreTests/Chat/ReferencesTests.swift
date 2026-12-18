import Foundation
import Testing

@testable import CarrierCore

private func session(_ id: String, _ title: String, folder: String = "/p/app", at: Int = 1) throws -> SessionRecord {
    let json = "{\"id\":\"\(id)\",\"agent\":\"claude\",\"harness\":\"claude\",\"folder\":\"\(folder)\",\"title\":\"\(title)\",\"state\":\"idle\",\"createdAt\":1,\"lastActiveAt\":\(at),\"archived\":false,\"live\":false}"
    return try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

@Test func aTokenIsCutToWhatTheHostTakes() {
    #expect(referenceToken(name: String(repeating: "a", count: 1000), target: "id", among: []).count == 251)
}

@Test func aWordThatStartsWithTheSymbolAsksForItsList() {
    #expect(referenceWord(in: "like @fix", cursor: 9) == ReferenceWord(range: NSRange(location: 5, length: 4), query: "fix"))
    #expect(referenceWord(in: "@", cursor: 1) == ReferenceWord(range: NSRange(location: 0, length: 1), query: ""))
    #expect(referenceWord(in: "mail me@host", cursor: 12) == nil)
    #expect(referenceWord(in: "@fix done", cursor: 9) == nil)
    // `#` is no symbol of the box: an issue number is text
    #expect(referenceWord(in: "see #1129", cursor: 9) == nil)
}

@Test func theSessionsOfThisRepositoryComeFirstAndMatchByTitleOrTheStartOfTheId() throws {
    let sessions = try [session("aaaa1", "Fix sync", folder: "/p/other", at: 9), session("bbbb2", "Fix login", at: 2), session("cccc3", "Docs", at: 5), session("dddd4", "Mine")]
    let all = sessionChoices(sessions, current: "dddd4", folder: "/p/app", query: "")
    #expect(all.map(\.id) == ["cccc3", "bbbb2", "aaaa1"] && all.map(\.here) == [true, true, false] && all[2].repository == "other")
    #expect(sessionChoices(sessions, current: nil, folder: "/p/app", query: "fix").map(\.id) == ["bbbb2", "aaaa1"])
    #expect(sessionChoices(sessions, current: nil, folder: "/p/app", query: "CCCC").map(\.id) == ["cccc3"])
    // an issue number is text
    #expect(sessionChoices(sessions, current: nil, folder: "/p/app", query: "1129").isEmpty)
}

@Test func theAgentsOfferedAreThoseThatCanTakeADelegation() {
    let agents = [ChatAgent(name: "diego", harness: "claude", found: true), ChatAgent(name: "cx", harness: "codex", found: false), ChatAgent(name: "anti", harness: "agy", found: true)]
    #expect(agentChoices(agents, query: "").map(\.name) == ["diego"])
}

@Test func aPickBecomesATagAndTheSendCarriesTheOnesTheTextStillNames() {
    let fix = MessageReference.session("aaaa1", token: "@Fix")
    let longer = MessageReference.session("bbbb2", token: "@Fix the bug")
    let diego = MessageReference.agent("diego", token: "@diego")
    let taken = inserting(longer, over: referenceWord(in: "see @fi", cursor: 7)!, in: "see @fi")
    #expect(taken.text == "see @Fix the bug " && taken.cursor == 17)
    let text = "@diego see @Fix the bug, not @Fixture"
    #expect(referenceSpans(in: text, among: [fix, longer, diego]).map(\.reference) == [diego, longer])
    #expect(sentReferences(in: "@Fix and @Fix", picked: [fix, diego]) == [fix])
    // two sessions with one title keep two tags
    #expect(referenceToken(name: "Fix", target: "cccc3", among: [fix]) == "@Fix (cccc)")
    #expect(referenceToken(name: "Fix", target: "aaaa1", among: [fix]) == "@Fix")
    // a session and an agent with one name keep two tags
    #expect(referenceToken(name: "diego", target: "dddd4", among: [diego]) == "@diego (dddd)")
}

@Test func aReferenceGoesOnTheWireWithoutTheFieldsItDoesNotHave() throws {
    let wire = try JSONSerialization.jsonObject(with: Data(referencesJSON([.session("a", token: "@A"), .agent("diego", token: "@diego", effort: "high")]).utf8)) as! [[String: String]]
    #expect(wire == [["kind": "session", "token": "@A", "sessionId": "a"], ["kind": "agent", "token": "@diego", "agent": "diego", "effort": "high"]])
}

@Test func anAgentsTagStartsOnItsDefaultsAndOffersTheLevelsOfTheChosenModel() {
    let offer = AgentOffer(options: [
        ChatOption(id: "model", label: "Model", values: [.init(id: "opus", label: "Opus", efforts: ["low", "high"], defaultEffort: "high"), .init(id: "haiku", label: "Haiku", efforts: [])], current: "opus"),
        ChatOption(id: "effort", label: "Effort", values: [.init(id: "low", label: "Low"), .init(id: "high", label: "High")], current: "low"),
    ])
    let plain = AgentTuning(offer: offer, reference: .agent("diego", token: "@diego"))
    #expect(plain.summary == "Opus · Low" && plain.efforts.map(\.id) == ["low", "high"])
    let haiku = AgentTuning(offer: offer, reference: .agent("diego", token: "@diego", model: "haiku"))
    #expect(haiku.summary == "Haiku" && haiku.efforts.isEmpty && haiku.effort == nil)
}

@Test func carriersSessionCallsAreLinesOfTheirOwnThatNameTheSession() {
    let events = [
        ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_create", arg: "{\"task\":\"Write the \\\"docs\\\"\",\"agent\":\"diego\"}"),
        ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", output: ["{\"sessionId\":\"aaaa1\"}"], status: "ok"),
        // the argument the host cut
        ChatEvent(id: 3, at: 3, kind: "tool_start", callId: "b", tool: "mcp__carrier-sessions__session_send", arg: "{\"sessionId\":\"bbbb2\",\"message\":\"add a te"),
        ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted"),
        // reading its own history is a step of its work, not a line
        ChatEvent(id: 5, at: 5, kind: "tool_start", callId: "c", tool: "mcp__carrier-sessions__session_read", arg: "{}"),
    ]
    let rows = chatFeed(events)
    let reaches = rows.compactMap { if case .reach(_, let reach) = $0 { reach } else { nil } }
    #expect(reaches.map(\.action) == [.created, .sent])
    #expect(reaches[0].sessionId == "aaaa1" && reaches[0].detail == "Write the \"docs\"" && reaches[0].agent == "diego" && reaches[0].status == .ok)
    #expect(reaches[1].sessionId == "bbbb2" && reaches[1].detail == "add a te" && reaches[1].status == .stopped)
    #expect(rows.contains { if case .tools = $0 { true } else { false } })
}

@Test func aReadOpensOnWhatWasSaidInTheOtherSession() {
    let reply = #"{"events":[{"kind":"user","text":"fix it"},{"kind":"assistant","text":"Fixed."}],"nextPosition":null}"#
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_read", arg: #"{"sessionId":"aaaa1"}"#),
        ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", output: [reply], status: "ok"),
    ])
    let reaches = rows.compactMap { if case .reach(_, let reach) = $0 { reach } else { nil } }
    #expect(reaches.first?.messages == 2 && reaches.first?.detail == "> fix it\n\nFixed.")
}

private func reading(_ id: Int, _ call: String, _ session: String) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "tool_start", callId: call, tool: "mcp__carrier-sessions__session_read", arg: #"{"sessionId":"\#(session)"}"#)
}

private func answered(_ id: Int, _ call: String, status: String = "ok") -> ChatEvent {
    let reply = #"{"events":[{"kind":"user","text":"go"},{"kind":"assistant","text":"Done."}],"nextPosition":null}"#
    return ChatEvent(id: id, at: id, kind: "tool_end", callId: call, output: status == "ok" ? [reply] : ["no such session"], status: status)
}

@Test func readingSeveralSessionsInARowIsOneCardWithANodeForEachAndTheAnswerFollows() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "user", text: "Sum them up"),
        // the second starts before the first ends, as parallel calls do, and one fails
        reading(2, "a", "aaaa1"), reading(3, "b", "bbbb2"), answered(4, "a"), answered(5, "b", status: "err"),
        reading(6, "c", "cccc3"), answered(7, "c"),
        ChatEvent(id: 8, at: 8, kind: "assistant", text: "All three said Done."),
    ])
    #expect(rows.count == 3)
    guard case .reads(let id, let list) = rows[1] else { Issue.record("expected one card of reads, got \(rows[1])"); return }
    #expect(id == "e2" && list.map(\.sessionId) == ["aaaa1", "bbbb2", "cccc3"] && list.map(\.action) == [.read, .read, .read])
    #expect(list.map(\.status) == [.ok, .failed, .ok] && list.map(\.messages) == [2, nil, 2])
    #expect(Copy.chatReachSessions(count: list.count) == "3 sessions" && Copy.chatReachSessions(count: 1) == "1 session")
    guard case .agent(_, let said, _) = rows[2] else { Issue.record("the answer follows the card"); return }
    #expect(said == "All three said Done.")
}

@Test func aSingleReadStaysALineAndAnythingDrawnBetweenReadsSeparatesThem() {
    let one = chatFeed([reading(1, "a", "aaaa1"), answered(2, "a")])
    #expect(one.count == 1)
    guard case .reach(_, let reach) = one[0] else { Issue.record("a lone read is a line"); return }
    #expect(reach.action == .read && reach.messages == 2)

    let apart = chatFeed([
        reading(1, "a", "aaaa1"), answered(2, "a"),
        ChatEvent(id: 3, at: 3, kind: "assistant", text: "One more."),
        reading(4, "b", "bbbb2"), answered(5, "b"),
    ])
    #expect(apart.count == 3 && apart.allSatisfy { if case .reads = $0 { false } else { true } })
    // another kind of reach in the middle is not a read either
    let mixed = chatFeed([
        reading(1, "a", "aaaa1"), answered(2, "a"),
        ChatEvent(id: 3, at: 3, kind: "tool_start", callId: "s", tool: "mcp__carrier-sessions__session_stop", arg: #"{"sessionId":"zzzz9"}"#),
        reading(4, "b", "bbbb2"),
    ])
    #expect(mixed.count == 3 && mixed.allSatisfy { if case .reads = $0 { false } else { true } })
}

@Test func aTurnThatEndsStopsTheReadsStillGoingInTheCard() {
    let rows = chatFeed([reading(1, "a", "aaaa1"), reading(2, "b", "bbbb2"), answered(3, "a"), ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted")])
    guard case .reads(_, let list) = rows[0] else { Issue.record("expected one card of reads"); return }
    #expect(list.map(\.status) == [.ok, .stopped])
}

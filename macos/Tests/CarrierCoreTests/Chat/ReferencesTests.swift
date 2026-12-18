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

@Test func carriersSessionCallsAreLinesOfTheirOwnThatNameTheSessionAndACreationIsACard() {
    let events = [
        ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_create", arg: "{\"task\":\"Write the \\\"docs\\\"\",\"account\":\"diego\"}"),
        ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", output: ["{\"sessionId\":\"aaaa1\"}"], status: "ok"),
        // the argument the host cut
        ChatEvent(id: 3, at: 3, kind: "tool_start", callId: "b", tool: "mcp__carrier-sessions__session_send", arg: "{\"sessionId\":\"bbbb2\",\"message\":\"add a te"),
        ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted"),
        // reading its own history is a step of its work, not a line
        ChatEvent(id: 5, at: 5, kind: "tool_start", callId: "c", tool: "mcp__carrier-sessions__session_read", arg: "{}"),
    ]
    let rows = chatFeed(events)
    let reaches = rows.compactMap { if case .reach(_, let reach) = $0 { reach } else { nil } }
    let created = rows.compactMap { if case .handedOver(_, let reach) = $0 { reach } else { nil } }
    #expect(reaches.map(\.action) == [.sent] && created.map(\.action) == [.created])
    #expect(created[0].sessionId == "aaaa1" && created[0].detail == "Write the \"docs\"" && created[0].agent == "diego" && created[0].status == .ok)
    #expect(reaches[0].sessionId == "bbbb2" && reaches[0].detail == "add a te" && reaches[0].status == .stopped)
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

// MARK: reading sessions is a step of the run

private func reading(_ id: Int, _ call: String, _ session: String) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "tool_start", callId: call, tool: "mcp__carrier-sessions__session_read", arg: #"{"sessionId":"\#(session)"}"#)
}

private func answered(_ id: Int, _ call: String, failed: Bool = false) -> ChatEvent {
    let reply = #"{"events":[{"kind":"user","text":"go"},{"kind":"assistant","text":"Done."}],"nextPosition":null}"#
    return ChatEvent(id: id, at: id, kind: "tool_end", callId: call, output: failed ? ["no such session"] : [reply], status: failed ? "err" : "ok")
}

private func runs(_ rows: [FeedRow]) -> [ToolGroup] { rows.compactMap { if case .tools(_, let group) = $0 { group } else { nil } } }

@Test func severalSessionReadsAreOneGroupThatCountsTheSessionsAndTheAnswerFollows() throws {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "user", text: "Sum them up"),
        // the second starts before the first ends, as parallel calls do
        reading(2, "a", "aaaa1"), reading(3, "b", "bbbb2"), answered(4, "a"), answered(5, "b"),
        reading(6, "c", "cccc3"), answered(7, "c"),
        ChatEvent(id: 8, at: 8, kind: "assistant", text: "All three said Done."),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.count == 3)
    let group = try #require(runs(rows).first)
    #expect(group.calls.map(\.sessionRead) == ["aaaa1", "bbbb2", "cccc3"] && group.calls.allSatisfy { $0.status == .ok && $0.sessionReadMessages == 2 })
    #expect(group.title(bundle: english.bundle, locale: english.locale) == "Explored" && group.summary(bundle: english.bundle, locale: english.locale) == "3 sessions read")
    #expect(group.summaryParts(bundle: english.bundle, locale: english.locale).map(\.kind.icon) == [.message])
    guard case .agent(_, let said, _) = rows[2] else { Issue.record("the answer follows the group"); return }
    #expect(said == "All three said Done.")
}

@Test func aThoughtOrAnotherToolBetweenReadsDoesNotSplitTheRun() throws {
    let rows = chatFeed([
        reading(1, "a", "aaaa1"), answered(2, "a"),
        ChatEvent(id: 3, at: 3, kind: "reasoning", text: "Now the other one."),
        reading(4, "b", "bbbb2"), answered(5, "b"),
        ChatEvent(id: 6, at: 6, kind: "tool_start", callId: "f", tool: "Read", arg: "src/a.ts"),
        ChatEvent(id: 7, at: 7, kind: "tool_end", callId: "f", output: ["x"], status: "ok"),
    ], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(rows).first)
    #expect(rows.count == 1 && group.calls.count == 3 && group.thoughts.count == 1)
    #expect(group.summary(bundle: english.bundle, locale: english.locale) == "1 thought · 1 file read · 2 sessions read")
}

@Test func theSameSessionReadTwiceCountsOnceAndAFailedReadCountsInRed() throws {
    let rows = chatFeed([
        reading(1, "a", "aaaa1"), answered(2, "a"), reading(3, "b", "aaaa1"), answered(4, "b"),
        reading(5, "c", "gone9"), answered(6, "c", failed: true),
    ], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(rows).first)
    #expect(group.calls.count == 3 && group.summary(bundle: english.bundle, locale: english.locale) == "2 sessions read")
    #expect(group.failed == 1 && group.calls[2].sessionReadDetail == "no such session" && group.calls[2].sessionReadMessages == nil)
    #expect(group.calls[0].sessionReadDetail == "> go\n\nDone.")
}

@Test func aTurnThatEndsMidReadStopsItInTheGroup() throws {
    let rows = chatFeed([reading(1, "a", "aaaa1"), reading(2, "b", "bbbb2"), answered(3, "a"), ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted")])
    let group = try #require(runs(rows).first)
    #expect(group.calls.map(\.status) == [.ok, .stopped] && group.isStopped)
}

@Test func aReadOfTheSessionItselfIsAnOrdinaryCallAndALoneReadStaysItsLine() throws {
    let own = chatFeed([ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_read", arg: "{}"), answered(2, "a")], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(own).first)
    #expect(group.calls[0].sessionRead == nil && group.summary(bundle: english.bundle, locale: english.locale) == "1 MCP call")

    let lone = chatFeed([reading(1, "a", "aaaa1"), answered(2, "a"), ChatEvent(id: 3, at: 3, kind: "assistant", text: "Read.")])
    #expect(lone.count == 2)
    guard case .reach(_, let reach) = lone[0] else { Issue.record("a lone read is a line"); return }
    #expect(reach.action == .read && reach.sessionId == "aaaa1" && reach.messages == 2 && reach.detail == "> go\n\nDone." && reach.status == .ok)

    // once another step is around it, the read is a step of the group
    let around = chatFeed([ChatEvent(id: 1, at: 1, kind: "reasoning", text: "Let me look."), reading(2, "a", "aaaa1"), answered(3, "a")])
    #expect(runs(around).first?.calls.count == 1 && around.count == 1)
}

@Test func aReadThatRunsIsLabelledAsASessionAndNotAsAFile() throws {
    let rows = chatFeed([ChatEvent(id: 1, at: 1, kind: "reasoning", text: "Let me look."), reading(2, "a", "aaaa1")], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(rows).first)
    #expect(group.chip(waiting: false) == .session && KindChip.session.icon == .message && KindChip.session.label(bundle: english.bundle, locale: english.locale) == "Read")
    #expect(group.doing(bundle: english.bundle, locale: english.locale) == "Reading a session")
    #expect(group.doing(sessionTitle: { $0 == "aaaa1" ? "Fix the sidebar" : nil }, bundle: english.bundle, locale: english.locale) == "Reading Fix the sidebar")
    #expect(group.doing(sessionTitle: { $0 == "aaaa1" ? "Arreglar" : nil }, bundle: spanish.bundle, locale: spanish.locale) == "Leyendo Arreglar")
    #expect(group.doing(bundle: spanish.bundle, locale: spanish.locale) == "Leyendo una sesión")
}

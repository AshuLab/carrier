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

@Test func theSessionOfACallIsInNoList() throws {
    let json = #"{"id":"op","agent":"claude","harness":"claude","folder":"/s","title":"Operator","state":"waiting_approval","createdAt":1,"lastActiveAt":9,"archived":false,"live":true,"call":true}"#
    let sessions = try [session("aaaa1", "Fix sync"), JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))]
    #expect(sessionChoices(sessions, current: nil, folder: nil, query: "").map(\.id) == ["aaaa1"])
    let rows = sessionRows(sessions, host: "one")
    #expect(rows.map(\.call) == [false, true])
}

@Test func theAgentsOfferedAreThoseThatCanTakeADelegation() {
    let agents = [ChatAgent(name: "diego", harness: "claude", found: true), ChatAgent(name: "cx", harness: "codex", found: false), ChatAgent(name: "anti", harness: "agy", found: true), ChatAgent(name: "oc", harness: "opencode", found: true)]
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

@Test func aCreationIsACardAndASendIsAStepOfTheRunEvenWhenTheHostCutItsArgument() throws {
    let events = [
        ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_create", arg: "{\"task\":\"Write the \\\"docs\\\"\",\"account\":\"diego\"}"),
        ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", output: ["{\"sessionId\":\"aaaa1\"}"], status: "ok"),
        // the argument the host cut
        ChatEvent(id: 3, at: 3, kind: "tool_start", callId: "b", tool: "mcp__carrier-sessions__session_send", arg: "{\"sessionId\":\"bbbb2\",\"message\":\"add a te"),
        ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted"),
        // reading its own history is a step of its work too, but an ordinary one
        ChatEvent(id: 5, at: 5, kind: "tool_start", callId: "c", tool: "mcp__carrier-sessions__session_read", arg: "{}"),
    ]
    let rows = chatFeed(events)
    let created = rows.compactMap { if case .handedOver(_, let reach) = $0 { reach } else { nil } }
    #expect(created.map(\.action) == [.created])
    #expect(created[0].sessionId == "aaaa1" && created[0].detail == "Write the \"docs\"" && created[0].agent == "diego" && created[0].status == .ok)
    let calls = try #require(runs(rows).first).calls
    #expect(calls.count == 1 && calls[0].session == SessionCall(tool: "mcp__carrier-sessions__session_send", arg: "{\"sessionId\":\"bbbb2\",\"message\":\"add a te"))
    #expect(calls[0].session?.id == "bbbb2" && calls[0].sessionDetail == "add a te" && calls[0].status == .stopped)
}

@Test func aReadOpensOnWhatWasSaidInTheOtherSession() throws {
    let reply = #"{"events":[{"kind":"user","text":"fix it"},{"kind":"assistant","text":"Fixed."}],"nextPosition":null}"#
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_read", arg: #"{"sessionId":"aaaa1"}"#),
        ChatEvent(id: 2, at: 2, kind: "tool_end", callId: "a", output: [reply], status: "ok"),
    ])
    let call = try #require(runs(rows).first?.calls.first)
    #expect(call.result(bundle: english.bundle, locale: english.locale) == "2 messages" && call.sessionDetail == "> fix it\n\nFixed.")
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
    #expect(group.calls.map { $0.session?.id } == ["aaaa1", "bbbb2", "cccc3"] && group.calls.allSatisfy { $0.status == .ok && $0.result(bundle: english.bundle, locale: english.locale) == "2 messages" })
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
    #expect(group.failed == 1 && group.calls[2].sessionDetail == "no such session" && group.calls[2].result(bundle: english.bundle, locale: english.locale) == "failed")
    #expect(group.calls[0].sessionDetail == "> go\n\nDone.")
}

@Test func aTurnThatEndsMidReadStopsItInTheGroup() throws {
    let rows = chatFeed([reading(1, "a", "aaaa1"), reading(2, "b", "bbbb2"), answered(3, "a"), ChatEvent(id: 4, at: 4, kind: "turn_end", outcome: "interrupted")])
    let group = try #require(runs(rows).first)
    #expect(group.calls.map(\.status) == [.ok, .stopped] && group.isStopped)
}

@Test func aReadOfTheSessionItselfIsAnOrdinaryCallAndALoneReadIsAGroupOfOne() throws {
    let own = chatFeed([ChatEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__session_read", arg: "{}"), answered(2, "a")], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(own).first)
    #expect(group.calls[0].session == nil && group.summary(bundle: english.bundle, locale: english.locale) == "1 MCP call")

    let lone = chatFeed([reading(1, "a", "aaaa1"), answered(2, "a"), ChatEvent(id: 3, at: 3, kind: "assistant", text: "Read.")], bundle: english.bundle, locale: english.locale)
    #expect(lone.count == 2)
    let one = try #require(runs(lone).first)
    #expect(one.calls.count == 1 && one.calls[0].session?.id == "aaaa1" && one.summary(bundle: english.bundle, locale: english.locale) == "1 session read")
    #expect(one.calls[0].result(bundle: english.bundle, locale: english.locale) == "2 messages" && one.calls[0].sessionDetail == "> go\n\nDone.")
}

@Test func aReadThatRunsIsLabelledAsASessionAndNotAsAFile() throws {
    let rows = chatFeed([ChatEvent(id: 1, at: 1, kind: "reasoning", text: "Let me look."), reading(2, "a", "aaaa1")], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(rows).first)
    #expect(group.chip(waiting: false) == .session && KindChip.session.icon == .message && KindChip.session.label(bundle: english.bundle, locale: english.locale) == "Session")
    #expect(group.doing(bundle: english.bundle, locale: english.locale) == "Reading a session")
    #expect(group.doing(sessionTitle: { $0 == "aaaa1" ? "Fix the sidebar" : nil }, bundle: english.bundle, locale: english.locale) == "Reading Fix the sidebar")
    #expect(group.doing(sessionTitle: { $0 == "aaaa1" ? "Arreglar" : nil }, bundle: spanish.bundle, locale: spanish.locale) == "Leyendo Arreglar")
    #expect(group.doing(bundle: spanish.bundle, locale: spanish.locale) == "Leyendo una sesión")
}

// MARK: sending, stopping and listing are steps too

private func call(_ id: Int, _ call: String, _ tool: String, _ arg: String) -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_start", callId: call, tool: "mcp__carrier-sessions__" + tool, arg: arg)
}

private func ended(_ id: Int, _ call: String, _ output: [String], status: String = "ok") -> ChatEvent {
    ChatEvent(id: id, at: id * 1000, kind: "tool_end", callId: call, output: output, status: status)
}

@Test func aSendAStopAndAListAreStepsOfTheRunThatCountInItsSummaryAndTheFailedOnesInRed() throws {
    let list = #"{"sessions":[{"id":"s1","title":"Fix the sidebar","state":"working"},{"id":"s2","title":null,"state":"idle"},{"id":"s3","title":"Queue","state":"waiting_approval"}]}"#
    let rows = chatFeed([
        call(1, "l", "session_list", "{}"), ended(2, "l", [list]),
        call(3, "a", "session_send", #"{"sessionId":"s1","message":"Add a test."}"#), ended(4, "a", ["That session is working"], status: "err"),
        call(5, "b", "session_stop", #"{"sessionId":"s1"}"#), ended(6, "b", [#"{"stopped":true}"#]),
        call(7, "c", "session_send", #"{"sessionId":"s1","message":"Now add it."}"#), ended(8, "c", [#"{"sent":true}"#]),
        ChatEvent(id: 9, at: 9000, kind: "assistant", text: "Done."),
    ], bundle: english.bundle, locale: english.locale)
    #expect(rows.count == 2)
    let group = try #require(runs(rows).first)
    #expect(group.calls.map { $0.session?.action } == [.list, .send, .stop, .send])
    #expect(group.title(bundle: english.bundle, locale: english.locale) == "Worked")
    #expect(group.summary(bundle: english.bundle, locale: english.locale) == "1 message sent · 1 session stopped · 1 session list")
    #expect(group.failed == 1)
    #expect(group.calls[0].result(bundle: english.bundle, locale: english.locale) == "3 sessions")
    #expect(group.calls[0].sessionDetail == "Fix the sidebar \u{00B7} Working\nUntitled\nQueue \u{00B7} Waiting for your approval")
    #expect(group.calls[1].sessionDetail == "That session is working\n\nAdd a test." && group.calls[1].result(bundle: english.bundle, locale: english.locale) == "failed")
    #expect(group.calls[2].sessionDetail == nil && group.calls[2].result(bundle: english.bundle, locale: english.locale) == "done")
    #expect(group.calls.map(\.label) == ["List sessions", "Send to", "Stop", "Send to"] && group.calls.map(\.subject) == ["", "", "", ""])
    #expect(group.calls[3].sessionDetail == "Now add it.")
}

@Test func aListAloneIsExploredAndTheLiveLineSaysWhatTheCallDoes() throws {
    let listing = try #require(runs(chatFeed([call(1, "l", "session_list", "{}"), ended(2, "l", [#"{"sessions":[]}"#])], bundle: english.bundle, locale: english.locale)).first)
    #expect(listing.title(bundle: english.bundle, locale: english.locale) == "Explored" && listing.summary(bundle: english.bundle, locale: english.locale) == "1 session list")
    #expect(listing.calls[0].sessionDetail == "No other session")

    let title: (String) -> String? = { $0 == "s1" ? "Fix the sidebar" : nil }
    func doing(_ rows: [ChatEvent], _ locale: (bundle: Bundle, locale: Locale) = english) -> String? {
        runs(chatFeed(rows, bundle: locale.bundle, locale: locale.locale)).first?.doing(sessionTitle: title, bundle: locale.bundle, locale: locale.locale)
    }
    #expect(doing([call(1, "a", "session_send", #"{"sessionId":"s1","message":"hi"}"#)]) == "Sending to Fix the sidebar")
    #expect(doing([call(1, "a", "session_send", #"{"sessionId":"gone","message":"hi"}"#)]) == "Sending to a session")
    #expect(doing([call(1, "a", "session_stop", #"{"sessionId":"s1"}"#)]) == "Stopping Fix the sidebar")
    #expect(doing([call(1, "a", "session_stop", #"{"sessionId":"gone"}"#)]) == "Stopping a session")
    #expect(doing([call(1, "a", "session_list", "{}")]) == "Listing sessions")
    #expect(doing([call(1, "a", "session_stop", #"{"sessionId":"s1"}"#)], spanish) == "Frenando Fix the sidebar")
    let running = try #require(runs(chatFeed([call(1, "a", "session_stop", #"{"sessionId":"s1"}"#)])).first)
    #expect(running.chip(waiting: false) == .session)
}

@Test func theSameSessionStoppedTwiceCountsOnce() throws {
    let rows = chatFeed([
        call(1, "a", "session_stop", #"{"sessionId":"s1"}"#), ended(2, "a", ["{}"]), call(3, "b", "session_stop", #"{"sessionId":"s1"}"#), ended(4, "b", ["{}"]),
    ], bundle: english.bundle, locale: english.locale)
    #expect(try #require(runs(rows).first).summary(bundle: english.bundle, locale: english.locale) == "1 session stopped")
}

@Test func aSendAndAStopThatFailedAreNotCountedAsDone() throws {
    let rows = chatFeed([
        call(1, "a", "session_send", #"{"sessionId":"s1","message":"hi"}"#), ended(2, "a", ["no"], status: "err"),
        call(3, "b", "session_stop", #"{"sessionId":"s1"}"#), ended(4, "b", ["no"], status: "err"),
    ], bundle: english.bundle, locale: english.locale)
    let group = try #require(runs(rows).first)
    #expect(group.summary(bundle: english.bundle, locale: english.locale) == "" && group.failed == 2)
}

@Test func theFixtureOfSessionsThatReachOthersYieldsEachCallAsAStepOfAGroup() throws {
    struct Fixture: Decodable { let events: [ChatEvent] }
    let reply = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: testPaths().root.appendingPathComponent("macos/AppFixture/chat-events-reach.json")))
    let groups = runs(chatFeed(reply.events, bundle: english.bundle, locale: english.locale))
    let actions = groups.map { $0.calls.compactMap { $0.session?.action } }
    // a lone read, a lone list, then a refused send, a stop and a send, then three reads of which one failed
    #expect(actions == [[.read], [.list], [.send, .stop, .send], [.read, .read, .read]])
    #expect(groups[2].calls.map(\.status) == [.failed, .ok, .ok] && groups[2].failed == 1)
    #expect(groups[2].summary(bundle: english.bundle, locale: english.locale) == "1 message sent · 1 session stopped")
    #expect(groups[3].calls.map(\.status) == [.ok, .ok, .failed] && groups[3].failed == 1)
    #expect(groups[3].summary(bundle: english.bundle, locale: english.locale) == "2 thoughts · 3 sessions read")
}

@Test func aDraftKeepsAHostsTag() throws {
    let host = MessageReference.host("0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d", name: "Mac mini", token: "@Mac mini")
    let record = SessionDraftRecord(text: "on @Mac mini", references: [DraftReferenceRecord(host)])
    let read = try JSONDecoder().decode(SessionDraftRecord.self, from: JSONEncoder().encode(record))
    #expect(read.references.map(\.messageReference) == [host])
    #expect(sentReferences(in: read.text, picked: read.references.map(\.messageReference)) == [host])
}

@MainActor @Test func aHostsTagNamesItAsTheDeviceHasItNowAndAsItWasSentWhereItDoesNot() throws {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let studio = try registry.add(name: "Studio", address: "ws://127.0.0.1:1", token: "", icon: .desktop, serverId: "studio-id").id.uuidString
    let catalog = ReferenceCatalog(host: studio, connections: HostConnections(registry: registry))
    let linked = catalog.hostTag(.host("studio-id", name: "Old name", token: "@Old name"))
    #expect(linked.name == "Studio" && linked.icon == .desktop)
    let unlinked = catalog.hostTag(.host("elsewhere", name: "Mac mini", token: "@Mac mini"))
    #expect(unlinked.name == "Mac mini" && unlinked.icon == .server)
}

@MainActor @Test func aMessageOnItsWayNamesWhatWasSentWithIt() {
    let chat = ConversationModel(hosts: { _ in nil }, key: SessionKey(host: "studio", id: "s"))
    let tags = [MessageReference.host("elsewhere", name: "Mac mini", token: "@Mac mini")]
    chat.sentTags = tags
    #expect(chat.mention(of: "outgoing")?.references == tags && chat.mention(of: "first-message")?.references == tags)
    #expect(chat.mention(of: "e4") == nil)
}

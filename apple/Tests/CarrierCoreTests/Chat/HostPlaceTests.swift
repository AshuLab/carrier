import Foundation
import Testing
@testable import CarrierCore

private let words = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en"))
private let studio = "5e1f0000-0000-4000-8000-000000000002"
private let astra = "5e1f0000-0000-4000-8000-00000000000f"
private let linked = [HostChoice(id: "this-mac", serverId: "own", name: "This Mac"), HostChoice(id: "studio", serverId: studio, name: "Mac Studio", icon: .desktop)]

private func place(_ serverId: String?, _ name: String?) -> HostPlace? { HostPlace(serverId: serverId, name: name, own: "this-mac", linked: linked, bundle: words.bundle, locale: words.locale) }

private func events(_ file: String) throws -> [ChatEvent] {
    try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: testPaths().root.appendingPathComponent("macos/AppFixture/\(file)"))).events
}

@Test func aRowNamesAnotherHostByTheNameThisDeviceGivesItAndOpensOnlyALinkedOne() {
    #expect(place(nil, nil) == nil)
    #expect(place("own", "Whatever it was called") == nil)
    let known = place(studio, "Its old name")
    #expect((known?.id, known?.name, known?.icon) == ("studio", "Mac Studio", .desktop) && HostPlace.opens(known))
    let unknown = place(astra, "Astra")
    #expect(unknown?.id == nil && unknown?.name == "Astra" && HostPlace.opens(unknown) == false)
    // a permission the person removed leaves no name
    #expect(place(astra, nil)?.name == "Another host")
    // a hand-over with no answer yet has only what the agent wrote
    #expect(place(nil, "Mac Studio")?.id == "studio")
    #expect(place(nil, studio)?.id == "studio")
    #expect(place(nil, "This Mac") == nil && place(nil, "Astra") == nil)
}

@Test func theCardAndTheRowsOfWhatComesBackKnowTheirHost() throws {
    let rows = chatFeed(try events("chat-events-other-host.json"), bundle: words.bundle, locale: words.locale)
    let cards = rows.compactMap { if case .handedOver(_, let reach) = $0 { reach } else { nil } }
    #expect(cards.map { place($0.serverId, $0.hostName)?.id } == ["studio", nil])
    #expect(cards.map { place($0.serverId, $0.hostName)?.name } == ["Mac Studio", "Astra"])
    #expect(cards.first?.permissionWords(on: place(studio, nil), bundle: words.bundle, locale: words.locale) == "The default for new sessions of that account on that host")
    let backs = rows.compactMap { if case .handedBack(_, let back) = $0 { back } else { nil } }
    #expect(backs.map(\.outcome) == [.answered, .needsYou, .failed])
    #expect(backs.map { place($0.serverId, $0.hostName)?.id } == ["studio", "studio", nil])
    #expect(backs.last?.spoken(on: place(astra, "Astra"), bundle: words.bundle, locale: words.locale) == "Failed, Review the migration plan, on Astra")
}

@Test func theCallsAboutOtherHostsAreStepsInWords() throws {
    let rows = chatFeed(try events("chat-events-other-host.json"), bundle: words.bundle, locale: words.locale)
    let calls = rows.flatMap { row -> [ToolCall] in if case .tools(_, let group) = row { group.calls } else { [] } }
    #expect(calls.map { $0.session?.action } == [.hosts, .accounts, .projects])
    #expect(calls.map(\.subject) == ["", "Mac Studio", "Mac Studio"])
    #expect(calls.map { $0.result(bundle: words.bundle, locale: words.locale) } == ["4 hosts", "2 accounts", "2 projects"])
    #expect(calls.map(\.sessionDetail) == ["This Mac\nMac Studio\nAstra · Another version\nbuild-box · Not answering", "claude\ncodex · Program not found", "carrier\napi-core"])
    #expect(calls.map(\.stepKind) == [.hostList, .hostList, .hostList])
    // this host's own accounts are an ordinary call, as before
    let own = chatFeed([ChatEvent(id: 1, at: 0, kind: "tool_start", callId: "a", tool: "mcp__carrier-sessions__account_list", arg: "{}")])
    guard case .tools(_, let group)? = own.first else { Issue.record("an own list is a step of the run"); return }
    #expect(group.calls.map(\.session) == [nil])
}

@Test func aMessageOfASessionOnAnotherHostSaysWhereItCameFrom() throws {
    let froms = try events("chat-events-from-other-host.json").compactMap(\.from)
    func said(_ from: ChatEvent.SentFrom, title: String?) -> String {
        HostPlace.sentFrom(place(from.serverId, nil), title: title, fallback: from.title, bundle: words.bundle, locale: words.locale)
    }
    #expect(froms.map(\.serverId) == [studio, astra])
    #expect(said(froms[0], title: "Release") == "Sent from Release on Mac Studio")
    #expect(said(froms[0], title: nil) == "Sent from a session on Mac Studio")
    #expect(said(froms[1], title: "Release") == "Sent from a session on another host")
    #expect(said(.init(sessionId: "s", title: "Docs"), title: nil) == "Sent from Docs")
}

private func record(_ id: String, state: String = "idle", agent: String = "claude", elsewhere: [[String: Any]] = [], createdBy: String? = nil) throws -> SessionRecord {
    var fields: [String: Any] = ["id": id, "agent": agent, "harness": "claude", "folder": "/w", "title": "T \(id)", "state": state, "createdAt": 0, "lastActiveAt": 0, "archived": false, "live": true, "createdElsewhere": elsewhere]
    fields["createdBySessionId"] = createdBy
    return try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: fields))
}

private func made(_ id: String, on serverId: String, awaited: Bool = true) -> [String: Any] {
    ["serverId": serverId, "host": serverId == astra ? "Astra" : "Studio", "sessionId": id, "title": "Far \(id)", "awaited": awaited]
}

@Test func theHeaderCountsTheSessionsCreatedOnOtherHostsAsTheirOwnHostSaysThem() throws {
    let elsewhere = [made("s1", on: studio), made("done", on: studio), made("gone", on: studio, awaited: false), made("x", on: astra), made("y", on: astra, awaited: false)]
    let here = [try record("me", elsewhere: elsewhere), try record("s1", state: "working", createdBy: "me")]
    let there = [try record("s1", state: "waiting_approval", agent: "codex"), try record("done")]
    let list = HandedOverLists(of: "me", in: here, linked: linked) { $0 == "studio" ? there : [] }.sessions
    // a session of this host with the same id is another row
    #expect(list.items.map(\.id) == ["s1", "s1", "done", "x"] && Set(list.items.map(\.rowId)).count == 4)
    #expect(list.items.map(\.state) == [.working, .needsYou, .done, .working])
    #expect(list.items.map { $0.place?.id } == [nil, "studio", "studio", nil])
    #expect(list.items.map(\.agent) == ["claude", "codex", "claude", ""])
    #expect(list.counts.running == 3 && list.needsPerson)
}

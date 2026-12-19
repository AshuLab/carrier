import Foundation
import Testing
@testable import CarrierCore

private let plain = #"{"id": "s", "agent": "claude", "harness": "claude", "folder": "/w", "state": "idle", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true"#

@Test func aListRowSaysWhetherItIsAScratchSessionAndAnOlderHostsRowReadsAsNotOne() throws {
    let scratch = try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "scratch": true}"#).utf8))
    #expect(scratch.scratch)
    #expect(try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "scratch": false}"#).utf8)).scratch == false)
    // a host that does not know scratch sessions leaves the flag out
    #expect(try JSONDecoder().decode(SessionRecord.self, from: Data((plain + "}").utf8)).scratch == false)
}

@Test func aScratchRowKeepsAPlainFolderWorkspaceSoNothingThatReadsAFolderChanges() throws {
    let row = try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "workspace": {"kind": "folder"}, "scratch": true}"#).utf8))
    #expect(row.scratch && row.workspace == nil && row.folder == "/w")
}

@Test func theListFixtureHasOneScratchRowAndNoOtherRowSaysItIsOne() throws {
    struct List: Decodable { let sessions: [SessionRecord] }
    let list = try JSONDecoder().decode(List.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-list.json")))
    #expect(list.sessions.filter(\.scratch).map(\.title) == ["Review the patch Ana sent"])
}

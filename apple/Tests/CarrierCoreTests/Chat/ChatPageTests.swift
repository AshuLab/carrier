import Foundation
import Testing

@testable import CarrierCore

@Test func aPageIsARowWhereItFallsAndOneThatNamesNoneIsNot() {
    let rows = chatFeed([
        ChatEvent(id: 1, at: 1, kind: "user", text: "Show me"),
        ChatEvent(id: 2, at: 2, kind: "page", title: "Sales", page: "p1"),
        ChatEvent(id: 3, at: 3, kind: "page", title: "Empty"),
        ChatEvent(id: 4, at: 4, kind: "assistant", text: "Done"),
    ])
    #expect(rows.map(\.id) == ["e1", "e2", "e4"])
    guard case .page(_, let page) = rows[1] else { Issue.record("not a page"); return }
    #expect(page == ChatPage(id: "p1", title: "Sales"))
}

@MainActor @Test func aPageHasAFileOnlyOnThisMacAndWhileItCanBeRead() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-page-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let (session, id) = ("a1000000-0000-4000-8000-000000000001", "d0000000-0000-4000-8000-000000000001")
    let places = CarrierPlaces(folder: folder.path)
    let host = SessionsClient(socketPath: { folder.path + "/none.sock" })
    let page = ChatPage(id: id, title: "Sales")
    let here = ConversationModel(hosts: { _ in host }, key: SessionKey(thisMac: session))
    #expect(here.file(of: page, places: places) == nil)

    let kept = folder.appendingPathComponent("sessions/data/\(session)/pages/\(id).html")
    try FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("<p>hi</p>".utf8).write(to: kept)
    #expect(here.file(of: page, places: places)?.path == kept.path)
    #expect(here.file(of: ChatPage(id: "../pages/\(id)", title: "Sales"), places: places) == nil)

    let there = ConversationModel(hosts: { _ in host }, key: SessionKey(host: UUID().uuidString, id: session))
    #expect(there.file(of: page, places: places) == nil)
}

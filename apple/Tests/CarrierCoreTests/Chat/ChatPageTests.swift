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

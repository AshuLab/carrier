import Testing
@testable import CarrierCore

private func mark(_ id: String, _ status: SessionStatus = .idle) -> SessionListMark { SessionListMark(key: SessionKey(thisMac: id), status: status) }
private func key(_ id: String) -> SessionKey { SessionKey(thisMac: id) }

@Test func aSessionThatChangedStatusAndMovedGetsTheCardWhereverItGoes() {
    let before = [mark("a", .needsYou), mark("b", .working), mark("c", .idle)]
    // a finished: it goes down one place (next to the rows it passes) and takes the card, which the row that is pushed up does not
    let after = [mark("b", .working), mark("a", .unread), mark("c", .idle)]
    #expect(SessionCards.carded(before: before, after: after, sorted: false) == [key("a"): 1])
}

@Test func aStatusThatChangedWithoutMovingHasNoCard() {
    let before = [mark("a", .working), mark("b", .idle)]
    let after = [mark("a", .unread), mark("b", .idle)]
    #expect(SessionCards.carded(before: before, after: after, sorted: false).isEmpty)
}

@Test func whenOnlyTheOrderChangedTheRowsThatGoUpGetTheCard() {
    let before = [mark("a"), mark("b"), mark("c"), mark("d")]
    let after = [mark("c"), mark("d"), mark("a"), mark("b")]
    #expect(SessionCards.carded(before: before, after: after, sorted: true) == [key("c"): 2, key("d"): 2])
    // not a sort: the same move is a list that was reordered by itself (a session got newer), and nobody changed
    #expect(SessionCards.carded(before: before, after: after, sorted: false).isEmpty)
}

@Test func aRowThatIsPushedAComesInOrLeavesHasNoCard() {
    let before = [mark("a"), mark("b"), mark("c")]
    // c is archived, b is pushed down by the new d
    let after = [mark("a"), mark("d"), mark("b")]
    #expect(SessionCards.carded(before: before, after: after, sorted: false).isEmpty)
}

@Test func aRepeatedKeyDoesNotTrap() {
    let before = [mark("a"), mark("a"), mark("b")]
    let after = [mark("b"), mark("a")]
    _ = SessionCards.carded(before: before, after: after, sorted: true)
}

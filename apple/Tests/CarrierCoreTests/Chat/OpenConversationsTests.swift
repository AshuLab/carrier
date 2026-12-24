import Foundation
import Testing
@testable import CarrierCore

@MainActor private func made(_ id: String) -> ConversationModel { ConversationModel(hosts: { _ in nil }, key: SessionKey(thisMac: id), log: { _ in }) }

@MainActor @Test func aSessionOpenedAgainIsTheSameConversationWithWhatWasUnfoldedAndWhereItWas() {
    let open = OpenConversations(limit: 2)
    let first = open.model(for: SessionKey(thisMac: "a")) { made("a") }
    first.flipped = ["e1"]
    first.place = FeedPlace(row: "e4", distance: 12)
    first.answered = true
    _ = open.model(for: SessionKey(thisMac: "b")) { made("b") }
    let again = open.model(for: SessionKey(thisMac: "a")) { made("a") }
    #expect(again === first && again.flipped == ["e1"] && again.place == FeedPlace(row: "e4", distance: 12))
    // what the host said may be old by now
    #expect(again.answered == false)
}

@MainActor @Test func theOneOpenedLongestAgoIsLetGoAndSoIsADeletedSession() {
    let open = OpenConversations(limit: 2)
    let first = open.model(for: SessionKey(thisMac: "a")) { made("a") }
    let second = open.model(for: SessionKey(thisMac: "b")) { made("b") }
    _ = open.model(for: SessionKey(thisMac: "c")) { made("c") }
    #expect(open.model(for: SessionKey(thisMac: "a")) { made("a") } !== first)
    second.gone = true
    #expect(open.model(for: SessionKey(thisMac: "b")) { made("b") } !== second)
}

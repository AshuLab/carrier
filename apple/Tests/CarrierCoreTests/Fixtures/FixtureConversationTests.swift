import Foundation
import Testing

@testable import CarrierCore

// The long conversation the phone's feed is walked and measured with: the same count gives the same conversation, and it holds every cut and kind of block the feed draws.

private func rows(_ count: Int) throws -> [FeedRow] {
    let data = try JSONSerialization.data(withJSONObject: FixtureConversation.long(events: count, now: 1_800_000_000_000))
    return chatFeed(try JSONDecoder().decode([ChatEvent].self, from: data), working: false)
}

@Test func theLongConversationHasTheEventsItWasAskedFor() throws {
    let events = FixtureConversation.long(events: 500, now: 1_800_000_000_000)
    #expect(events.count == 500)
    #expect(events.enumerated().allSatisfy { ($0.element["id"] as? Int) == $0.offset + 1 })
}

@Test func theLongConversationIsTheSameEachTime() throws {
    let first = try JSONSerialization.data(withJSONObject: FixtureConversation.long(events: 400, now: 5), options: .sortedKeys)
    let second = try JSONSerialization.data(withJSONObject: FixtureConversation.long(events: 400, now: 5), options: .sortedKeys)
    #expect(first == second)
}

@Test func theLongConversationHoldsEveryCutTheFeedDraws() throws {
    let made = try rows(1_000)
    func has(_ match: (FeedRow) -> Bool) -> Bool { made.contains(where: match) }
    #expect(has { if case .stopped = $0 { true } else { false } })
    #expect(has { if case .error = $0 { true } else { false } })
    #expect(has { if case .cleared = $0 { true } else { false } })
    #expect(has { if case .compacted = $0 { true } else { false } })
    #expect(has { if case .notice = $0 { true } else { false } })
    #expect(has { if case .switched = $0 { true } else { false } })
    #expect(has { if case .tools = $0 { true } else { false } })
    #expect(has { if case .agent = $0 { true } else { false } })
}

private func tourRows(_ kind: String) throws -> [FeedRow] {
    let data = try JSONSerialization.data(withJSONObject: FixtureConversation.tour(kind, now: 1_800_000_000_000))
    return chatFeed(try JSONDecoder().decode([ChatEvent].self, from: data), working: false)
}

@Test func theTourHoldsWhatThePersonWritesAndTheCutsTheUITestsTap() throws {
    let rich = try tourRows("rich")
    #expect(rich.contains { if case .forked(_, "Fix the login redirect", 3, true) = $0 { true } else { false } })
    #expect(rich.contains { if case .stopped = $0 { true } else { false } })
    let users = rich.compactMap { row -> String? in if case .user(_, let text) = row { text } else { nil } }
    #expect(splitAttachments(users[0]).paths.count == 2)
    #expect(messageParts(users[1]).contains { if case .pasted = $0 { true } else { false } })
    #expect(splitQuote(users[2]).quote != nil)
    #expect(openOutcome(rich) == nil)
    // the last row of each of the others is the cut that offers the way out
    #expect(openOutcome(try tourRows("stopped")) != nil)
    #expect(openOutcome(try tourRows("failed")) != nil)
}

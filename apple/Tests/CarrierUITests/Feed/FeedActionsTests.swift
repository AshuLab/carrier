import CarrierCore
import SwiftUI
import Testing
@testable import CarrierUI

// The actions are the same value at every pass of the conversation, so a row that reads them is not invalidated for them: two are the same
// when they hold the same model. A closure made at each pass would be another one every time.
@MainActor @Test func theActionsOfTwoPassesOfTheSameConversationAreEqual() {
    let model = ConversationModel(hosts: { _ in SessionsClient(address: { .unix(path: "/tmp/cc-feed/sessions.sock") }) }, key: SessionKey(thisMac: "s1"))
    #expect(FeedActions(model: model) == FeedActions(model: model))
    #expect(FeedActions(model: model) != FeedActions(model: ConversationModel(hosts: { _ in SessionsClient(address: { .unix(path: "/tmp/cc-feed/sessions.sock") }) }, key: SessionKey(thisMac: "s2"))))
    #expect(FeedActions(model: nil) == FeedActions(model: nil))
    #expect(EnvironmentValues().feedActions == FeedActions(model: nil))
}

// What a tap does comes in as values the screen gives: the Mac opens a tab, the iPhone pushes the chat.
@MainActor @Test func whatATapDoesIsWhatTheScreenGave() {
    var opened: [String] = []
    var quoted: [String] = []
    let actions = FeedActions(model: nil, opens: { opened.append([$0, $1].compactMap { $0 }.joined(separator: "@")) }, opensNew: { quoted.append($0) })
    actions.open("s1")
    actions.open("s1", on: "mini")
    actions.newSession(quoting: "some words")
    #expect(opened == ["s1", "s1@mini"])
    #expect(quoted == ["some words"])
    #expect(EnvironmentValues().workingHost == ServerChoice.thisMacID)
}

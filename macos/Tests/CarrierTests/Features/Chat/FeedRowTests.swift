@testable import CarrierCore
import SwiftUI
import Testing
@testable import Carrier

// A row of the feed is drawn again only when something it draws changed: SwiftUI skips a row that is `==` to the one it has. While the agent
// writes, the feed is made again at each poll, and every row of it that is `==` is left alone.

@MainActor private func row(
    _ row: FeedRow = .agent(id: "e2", text: "Hello", inProgress: false), time: Int? = 1_000, summary: TurnSummary? = nil, pinned: Bool = false,
    flipped: Set<String> = [], agent: String = "claude", host: String = ServerChoice.thisMacID, commands: [ChatCommand] = [], offersWayOut: Bool = false,
    work: WorkState = WorkState(live: false, waiting: false, since: nil), forkAt: Int? = nil, mention: RowMention? = nil
) -> FeedRowView {
    FeedRowView(row: row, time: time, summary: summary, pinned: pinned, flipped: .constant(flipped), agent: agent, host: host, commands: commands, offersWayOut: offersWayOut, work: work, forkAt: forkAt, mention: mention)
}

@MainActor @Test func aRowMadeAgainFromTheSameInputsIsTheSameRow() {
    let summary = TurnSummary(duration: "12s")
    let command = ChatCommand(id: "s:review", name: "review", description: "")
    #expect(row(summary: summary, flipped: ["e2/x"], commands: [command]) == row(summary: summary, flipped: ["e2/x"], commands: [command]))
}

@MainActor @Test func aRowIsDrawnAgainWhenAnythingItDrawsChanges() {
    let command = ChatCommand(id: "s:review", name: "review", description: "")
    let base = row()
    #expect(base != row(.agent(id: "e2", text: "Hello again", inProgress: false)))
    #expect(base != row(.agent(id: "e2", text: "Hello", inProgress: true)))
    #expect(base != row(time: 2_000))
    #expect(base != row(summary: TurnSummary(duration: "12s")))
    #expect(base != row(pinned: true))
    #expect(base != row(agent: "codex"))
    // the same agent of another host is another account: its icon, color and label are that host's
    #expect(base != row(host: "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d"))
    #expect(base != row(commands: [command]))
    #expect(base != row(offersWayOut: true))
    #expect(base != row(forkAt: 3))
    #expect(base != row(mention: RowMention(session: "s")))
    #expect(base != row(work: WorkState(live: true, waiting: false, since: nil)))
    #expect(base != row(work: WorkState(live: false, waiting: true, since: nil)))
    #expect(base != row(work: WorkState(live: false, waiting: false, since: 5)))
}

@MainActor @Test func aRowIsDrawnAgainForItsOwnFlippedKeysAndNotForAnotherRows() {
    let run = FeedRow.tools(id: "e5", ToolGroup(calls: []))
    let base = row(run)
    #expect(base != row(run, flipped: ["e5"]))
    #expect(base != row(run, flipped: ["e5/e6"]))
    #expect(base == row(run, flipped: ["e50", "e50/e6", "e4"]))
    #expect(row(run, flipped: ["e5", "e9"]) == row(run, flipped: ["e5"]))
}

// The actions are the same value at every pass of the conversation, so a row that reads them is not invalidated for them: two are the same
// when they hold the same model. A closure made at each pass would be another one every time.
@MainActor @Test func theActionsOfTwoPassesOfTheSameConversationAreEqual() {
    let model = ConversationModel(hosts: { _ in SessionsClient(address: { .unix(path: "/tmp/cc-feed/sessions.sock") }) }, key: SessionKey(thisMac: "s1"))
    #expect(FeedActions(model: model) == FeedActions(model: model))
    #expect(FeedActions(model: model) != FeedActions(model: ConversationModel(hosts: { _ in SessionsClient(address: { .unix(path: "/tmp/cc-feed/sessions.sock") }) }, key: SessionKey(thisMac: "s2"))))
    #expect(FeedActions(model: nil) == FeedActions(model: nil))
    #expect(EnvironmentValues().feedActions == FeedActions(model: nil))
}

// A new stored property of the row has to be placed in one of the two lists below: in `compared` once `==` reads it (and the test above that
// changes it), or in `notCompared` with the reason it does not need to. A property that is in neither makes this test fail, so it cannot be forgotten.
@MainActor @Test func everyStoredPropertyOfARowIsComparedOrDeliberatelyLeftOut() {
    let compared: Set<String> = ["row", "time", "summary", "pinned", "flippedHere", "agent", "host", "commands", "offersWayOut", "work", "forkAt", "mention"]
    // `flipped` is only written to, `flippedHere` is what is compared; the environment, the defaults and the state kept in the model (`kept` is only the fallback of a row with no model) invalidate the row by themselves
    let notCompared: Set<String> = ["flipped", "actions", "messageTimes", "kept", "theme"]
    // a property wrapper shows as `_name` (`__name` for a `@State`), so the underscores are dropped
    let stored = Set(Mirror(reflecting: row()).children.compactMap { $0.label?.drop(while: { $0 == "_" }).description })
    #expect(stored == compared.union(notCompared))
}

@MainActor @Test func aToolsRowWithSubagentsDrawsOnlyTheRunLineAndNoSubagentRows() throws {
    let fixtures = testPaths().fixtures.path
    let reply = try JSONDecoder().decode(ChatEvents.self, from: Data(contentsOf: URL(fileURLWithPath: fixtures + "/chat-events-subagents.json")))
    let liveRun = try #require(chatFeed(reply.events, working: true).first { if case .tools = $0 { true } else { false } })
    let storedRun = try #require(chatFeed(reply.events, working: false).first { if case .tools = $0 { true } else { false } })
    for feedRow in [liveRun, storedRun] {
        let renderer = ImageRenderer(content: row(feedRow).frame(width: 560))
        renderer.scale = 2
        #expect(try #require(renderer.cgImage).height == 60)
    }
}

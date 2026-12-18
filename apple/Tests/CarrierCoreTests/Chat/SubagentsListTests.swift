import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

private func agentStart(_ id: Int, _ at: Int, _ call: String) -> ChatEvent {
    ChatEvent(id: id, at: at, kind: "tool_start", callId: call, tool: "Agent", arg: "{}")
}

private func task(
    _ id: Int, _ at: Int, _ call: String, _ state: String, text: String? = nil,
    type: String? = "Explore", parentCallId: String? = nil, ms: Int? = nil
) -> ChatEvent {
    ChatEvent(
        id: id, at: at, kind: "task", text: text, callId: call, parentCallId: parentCallId,
        taskId: "t-\(call)", state: state, agentType: type, ms: ms
    )
}

@Test func aSessionWithNoSubagentsOrStoredBeforeTaskLinksHasNothingToCount() throws {
    #expect(subagentsList(in: []).counts == BackgroundCounts(running: 0, finished: 0))
    #expect(subagentsList(in: []).counts.isVisible == false)
    #expect(subagentsList(in: []).subagents.isEmpty)

    let preLink = [
        ChatEvent(id: 1, at: 0, kind: "user", text: "look"),
        ChatEvent(id: 2, at: 10, kind: "tool_start", callId: "a1", tool: "Agent", arg: "{}"),
        ChatEvent(id: 3, at: 20, kind: "tool_end", callId: "a1", tool: "Agent", output: ["done"], status: "ok"),
        ChatEvent(id: 4, at: 30, kind: "assistant", text: "finished"),
    ]
    #expect(subagentsList(in: preLink).counts.isVisible == false)

    let toolsGolden = try JSONDecoder().decode(
        ChatEvents.self,
        from: Data(contentsOf: URL(fileURLWithPath: fixtures + "/chat-events-tools.json"))
    )
    #expect(subagentsList(in: toolsGolden.events).counts.isVisible == false)
}

/// Four subagents of the main agent: r1 runs, c1 completed, f1 failed, p1 was stopped.
private let fourEvents = [
    ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
    agentStart(2, 10, "r1"), task(3, 11, "r1", "started", text: "Search logs"),
    agentStart(4, 20, "c1"), task(5, 21, "c1", "started", text: "Check tests"), task(6, 30, "c1", "completed", ms: 9),
    agentStart(7, 40, "f1"), task(8, 41, "f1", "started", text: "Deploy"), task(9, 50, "f1", "failed", ms: 9),
    agentStart(10, 60, "p1"), task(11, 61, "p1", "started", text: "Wait"), task(12, 70, "p1", "stopped", ms: 9),
]

/// The main agent launches a1 and a2; a1 launches n1 and n2; n1 launches m1.
private let nestedEvents = [
    ChatEvent(id: 1, at: 0, kind: "user", text: "go"),
    agentStart(2, 10, "a1"), task(3, 11, "a1", "started", text: "First"),
    agentStart(4, 12, "a2"), task(5, 13, "a2", "started", text: "Second"),
    task(6, 20, "n1", "started", text: "Nested one", parentCallId: "a1"),
    task(7, 21, "n2", "started", text: "Nested two", parentCallId: "a1"),
    task(8, 25, "n2", "completed", parentCallId: "a1", ms: 4),
    task(9, 30, "m1", "started", text: "Deeper", parentCallId: "n1"),
]

@Test func everyViewListsOnlyWhatItLaunchedAndNotWhatTheOnesItLaunchedLaunched() {
    #expect(subagentsList(in: nestedEvents).subagents.map(\.id) == ["a1", "a2"])
    #expect(subagentsList(in: nestedEvents, scope: "t-a1").subagents.map(\.id) == ["n1", "n2"])
    #expect(subagentsList(in: nestedEvents, scope: "t-n1").subagents.map(\.id) == ["m1"])
    #expect(subagentsList(in: nestedEvents, scope: "t-a2").subagents.isEmpty)
    #expect(subagentsList(in: nestedEvents, scope: "t-nobody").subagents.isEmpty)
    // the counts follow the view: the main agent has two running, a1 has one running and one finished
    #expect(subagentsList(in: nestedEvents).counts == BackgroundCounts(running: 2, finished: 0))
    #expect(subagentsList(in: nestedEvents, scope: "t-a1").counts == BackgroundCounts(running: 1, finished: 1))
}

@Test func theLaunchesFixtureGivesTheMainAgentAndTheRunningSubagentDifferentLists() throws {
    let reply = try JSONDecoder().decode(
        ChatEvents.self,
        from: Data(contentsOf: URL(fileURLWithPath: fixtures + "/chat-events-subagents-launches.json"))
    )
    let main = subagentsList(in: reply.events)
    #expect(main.running.map(\.id) == ["l3-a1"])
    #expect(Set(main.finished.map(\.id)) == ["l1-a1", "l1-a2", "l2-a1"])
    #expect(main.finished.first { $0.id == "l1-a2" }?.status == .failed)
    let inside = subagentsList(in: reply.events, scope: "l3-t1")
    #expect(inside.running.map(\.id) == ["l3-n1"])
    #expect(inside.finished.map(\.id) == ["l3-n2"])
    // a subagent that ended and launched one that still runs: its view lists that one, whose own is none
    #expect(subagentsList(in: reply.events, scope: "l2-t1").running.map(\.id) == ["l2-n1"])
    #expect(subagentsList(in: reply.events, scope: "l2-t2").subagents.isEmpty)
}

@Test func theSubagentsFixtureProducesRunningWhileWorkingAndStoppedWhenIdle() throws {
    let reply = try JSONDecoder().decode(
        ChatEvents.self,
        from: Data(contentsOf: URL(fileURLWithPath: fixtures + "/chat-events-subagents.json"))
    )
    let running = subagentsList(in: reply.events, working: true)
    // a3 runs, a1 and a2 completed; n1 is a1's own and is in its view
    #expect(running.counts == BackgroundCounts(running: 1, finished: 2))
    #expect(running.running.map(\.id) == ["a3"])
    #expect(Set(running.finished.map(\.id)) == ["a1", "a2"])
    #expect(subagentsList(in: reply.events, working: true, scope: "t1").subagents.map(\.id) == ["n1"])

    // with the session idle the one that never ended is shown stopped
    let idle = subagentsList(in: reply.events, working: false)
    #expect(idle.counts == BackgroundCounts(running: 0, finished: 3))
}


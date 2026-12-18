import Foundation
import Testing
@testable import CarrierCore

// The epic's events (the engine's harness parser) become the chat's `ToolGroup`s, so the epic draws a run with the chat's views.

private func run(_ flow: [FlowItem], at index: Int = 0) -> ToolGroup? {
    guard case .tools(_, let group, _)? = flow.filter({ if case .tools = $0 { true } else { false } })[safe: index] else { return nil }
    return group
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

private func chatGroup(_ events: [ChatEvent]) -> ToolGroup? {
    for row in chatFeed(events, bundle: english.bundle, locale: english.locale) { if case .tools(_, let group) = row { return group } }
    return nil
}

@Test func aSlicePlacedByTheLanesSplitsTheRunsAroundIt() {
    func call(_ id: Int) -> [ExecEvent] {
        [ExecEvent(id: id, at: id, kind: "tool_start", callId: "c\(id)", tool: "Bash", arg: "ls"),
         ExecEvent(id: id + 1, at: id, kind: "tool_end", callId: "c\(id)", tool: "Bash", status: "ok", durationMs: 1)]
    }
    let lane = LaneSection(
        id: "A", startId: 5, title: "Build slice #1", sliceTitle: nil, state: .finished, duration: nil, startedAt: nil, endedAt: nil, resumes: 0,
        timeLabel: nil, counts: SessionCounts(), items: [], slice: 1, laneNumber: nil, pullRequest: "no PR yet"
    )
    let flow = flowItems(transcriptItems(call(1) + call(3) + call(6)), slices: [lane])
    #expect(flow.map(\.id) == [1, 5, 6])
    #expect(run(flow, at: 0)?.calls.count == 2 && run(flow, at: 1)?.calls.count == 1)
}

// A call with no end, with the agent having spoken after it, was left behind even while the session runs: it does not spin for ever.
@Test func aCallTheAgentMovedOnFromIsStoppedEvenWhileTheSessionRuns() {
    let events = [
        ExecEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "Bash", arg: "pnpm test"),
        ExecEvent(id: 2, at: 2, kind: "say", text: "Moving on"),
        ExecEvent(id: 3, at: 3, kind: "tool_start", callId: "b", tool: "Read", arg: "a.ts"),
    ]
    let flow = flowItems(transcriptItems(events), running: true)
    #expect(run(flow, at: 0)?.calls.first?.status == .stopped)
    // the call after the message is the one going on
    #expect(run(flow, at: 1)?.calls.first?.status == .running)
}

@Test func theAgentOutputTabDrawsTheSameChipAndWordsAsTheChatForTheSameCalls() {
    let epic = [
        ExecEvent(id: 1, at: 1000, kind: "tool_start", callId: "a", tool: "Read", arg: "a.ts"),
        ExecEvent(id: 2, at: 1100, kind: "tool_end", callId: "a", tool: "Read", summary: "10 lines", status: "ok"),
        ExecEvent(id: 3, at: 1200, kind: "tool_start", callId: "b", tool: "mcp__linear__create_issue", arg: #"{"title":"Bug"}"#),
    ]
    let chat = [
        ChatEvent(id: 1, at: 1000, kind: "tool_start", callId: "a", tool: "Read", arg: "a.ts"),
        ChatEvent(id: 2, at: 1100, kind: "tool_end", callId: "a", tool: "Read", status: "ok"),
        ChatEvent(id: 3, at: 1200, kind: "tool_start", callId: "b", tool: "mcp__linear__create_issue", arg: #"{"title":"Bug"}"#),
    ]
    let epicGroup = run(flowItems(transcriptItems(epic), running: true))
    let equivalent = chatGroup(chat)
    #expect(epicGroup?.chip(waiting: false) == .mcp(server: "linear"))
    #expect(epicGroup?.chip(waiting: false) == equivalent?.chip(waiting: false))
    #expect(epicGroup?.doing(bundle: english.bundle, locale: english.locale) == "create_issue" && epicGroup?.doing(bundle: english.bundle, locale: english.locale) == equivalent?.doing(bundle: english.bundle, locale: english.locale))
    #expect(epicGroup?.calls.last?.label == "create_issue" && epicGroup?.calls.last?.subject == "linear")
    #expect(epicGroup?.summary(bundle: english.bundle, locale: english.locale) == "1 file read · 1 MCP call" && epicGroup?.summary(bundle: english.bundle, locale: english.locale) == equivalent?.summary(bundle: english.bundle, locale: english.locale))
}


@Test func theSummaryNamesSkillsWebLookupsAndImagesAndLeavesTheRestAsOtherTools() {
    let english = (bundle: carrierResources, locale: Locale(identifier: "en"))
    let calls = ["Skill", "WebSearch", "read_url_content", "ImageView", "ToolSearch"].enumerated().map { index, tool in
        ToolCall(start: ChatEvent(id: index, at: 1000, kind: "tool_start", callId: "c\(index)", tool: tool))
    }
    #expect(ToolGroup(calls: calls).summary(bundle: english.bundle, locale: english.locale) == "1 skill · 2 web lookups · 1 image · 1 other tool")
    #expect(ToolGroup(calls: calls).summaryParts().map(\.kind.icon) == [.book, .world, .photo, .tool])
    #expect(ToolGroup(calls: calls).stepCount == 5)
}

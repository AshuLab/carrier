@testable import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

private func subagent(_ end: String?, id: String = "a1", title: String, step: String) -> Subagent {
    var events = [
        ChatEvent(id: 1, at: 1_000, kind: "tool_start", callId: id, tool: "Agent"),
        ChatEvent(id: 2, at: 1_100, kind: "task", text: title, callId: id, taskId: "t-\(id)", state: "started", agentType: "general-purpose"),
        ChatEvent(id: 3, at: 1_200, kind: "tool_start", callId: "s-\(id)", tool: "Read", arg: step, parentCallId: id),
    ]
    if let end {
        events.append(ChatEvent(id: 4, at: 61_000, kind: "task", callId: id, taskId: "t-\(id)", state: end, tools: 12, ms: 60_000))
    }
    return subagentsList(in: events).subagents.first ?? Subagent(task: events[1])
}

@MainActor private func render(_ view: some View, width: CGFloat, dark: Bool = false, statesByShape: Bool = false, windowSize: CGSize = CGSize(width: 1100, height: 700)) throws -> (height: Int, bytes: [UInt8]) {
    var theme = PieceTheme.standard
    theme.statesByShape = statesByShape
    let renderer = ImageRenderer(
        content: view
            .frame(width: width)
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.pieceTheme, theme)
            .environment(\.windowSize, windowSize)
    )
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    let data = try #require(image.dataProvider?.data)
    let length = CFDataGetLength(data)
    var bytes = [UInt8](repeating: 0, count: length)
    CFDataGetBytes(data, CFRange(location: 0, length: length), &bytes)
    return (image.height, bytes)
}

// Every row of the Subagents list is one 30 pt line, the height of a "Worked" card's line (60 px at @2x), at 480, 560 and 900 pt of width,
// in every state and with a long title and step.
@MainActor @Test(arguments: [CGFloat(480), 560, 900])
func subagentsListRowKeepsOneHeightInEveryStateAndWidth(width: CGFloat) throws {
    let long = String(repeating: "a very long title or step that has to be cut and not wrapped ", count: 4)
    let states: [String?] = [nil, "completed", "failed", "stopped"]
    let worked = try render(ChatToolGroupView(id: "g", group: ToolGroup(calls: []), live: true, since: 1000, flipped: .constant([])), width: width).height
    #expect(worked == 60)
    var seen: [SubagentStatus] = []
    for end in states {
        for (title, step) in [("Find the adapter", "src/sessions/claude.ts"), (long, long)] {
            let item = subagent(end, title: title, step: step)
            seen.append(item.status)
            let row = SubagentsListRow(subagent: item, clock: Date(timeIntervalSince1970: 31), action: {})
            #expect(try render(row, width: width).height == worked)
            #expect(try render(row, width: width, dark: true).height == worked)
            // a running row with its Stop (shown on hover) is no taller either
            let stoppable = SubagentsListRow(subagent: item, clock: Date(timeIntervalSince1970: 31), stop: {}, action: {})
            #expect(try render(stoppable, width: width).height == worked)
        }
    }
    #expect(Set(seen) == [.running, .completed, .failed, .stopped])
}

@MainActor @Test func subagentsListPopoverFitsRowsAndCapsHeightToWindowWhenLong() throws {
    let clock = Date(timeIntervalSince1970: 31)
    let oneRunning = [subagent(nil, id: "a1", title: "One", step: "a.swift")]
    let oneFinished = [subagent("completed", id: "f1", title: "One", step: "a.swift")]
    let threeItems = (1...3).map { subagent("completed", id: "a\($0)", title: "Item \($0)", step: "a.swift") }
    let twentyItems = (1...20).map { subagent("completed", id: "b\($0)", title: "Item \($0)", step: "a.swift") }
    func popover(_ list: [Subagent]) -> SubagentsListPopover { SubagentsListPopover(list: SubagentsList(subagents: list), clock: clock, select: { _ in }) }

    let hRunningAlone = try render(popover(oneRunning), width: SubagentsListPopover.width).height
    let hFinishedAlone = try render(popover(oneFinished), width: SubagentsListPopover.width).height
    // a Running section and a Finished one: two lines over their rows
    let hBoth = try render(popover(oneRunning + oneFinished), width: SubagentsListPopover.width).height
    let h3 = try render(popover(threeItems), width: SubagentsListPopover.width).height
    let h20 = try render(popover(twentyItems), width: SubagentsListPopover.width).height
    let hShortWindow = try render(popover(twentyItems), width: SubagentsListPopover.width, windowSize: CGSize(width: 1100, height: 340)).height

    // one section and one row either way (the lines differ by a point or two in what their marks measure)
    #expect(abs(hRunningAlone - hFinishedAlone) <= 4)
    #expect(hFinishedAlone < hBoth)
    #expect(hFinishedAlone < h3)
    #expect(h3 < h20)
    #expect(h20 == Int(SubagentsListPopover.maxHeight) * 2)
    #expect(hShortWindow == Int(SubagentsListPopover.allowedHeight(windowHeight: 340)) * 2)
    #expect(hShortWindow < 340 * 2)
}

/// A subagent that made `calls` (tool name and how many) and ended as `end`, or still runs; `reported` is what the provider counted, with no calls of its own.
private func subagent(title: String, end: String?, calls: [(String, Int)] = [], reported: Int? = nil) -> Subagent {
    var events = [
        ChatEvent(id: 1, at: 1_000, kind: "tool_start", callId: "a1", tool: "Agent"),
        ChatEvent(id: 2, at: 1_100, kind: "task", text: title, callId: "a1", taskId: "t-a1", state: "started", agentType: "general-purpose"),
    ]
    var id = 10
    for (tool, count) in calls {
        for _ in 0..<count {
            id += 1
            events.append(ChatEvent(id: id, at: 1_200 + id, kind: "tool_start", callId: "c\(id)", tool: tool, arg: "x", parentCallId: "a1"))
        }
    }
    if let end { events.append(ChatEvent(id: 999, at: 61_000, kind: "task", callId: "a1", taskId: "t-a1", state: end, tools: reported, ms: 60_000)) }
    return subagentsList(in: events).subagents[0]
}

private let everyKind: [(String, Int)] = [("Read", 12), ("Grep", 3), ("Edit", 8), ("Bash", 5), ("WebFetch", 2)]

// The row says what the subagent did by kind when it fits beside the whole title, and "N steps" (what the provider counted) when it does not,
// so the counts never cost the title its width.
@MainActor @Test func subagentsListRowDrawsTheCallsByKindWhenTheyFitAndTheStepsWhenTheyDoNot() throws {
    let width = SubagentsListPopover.width - 2 * Tokens.Space.s8
    let clock = Date(timeIntervalSince1970: 61)
    func row(_ item: Subagent) throws -> [UInt8] { try render(SubagentsListRow(subagent: item, clock: clock, action: {}), width: width).bytes }

    let fitsByKind = try row(subagent(title: "Find", end: "completed", calls: [("Read", 3)]))
    let fitsAsSteps = try row(subagent(title: "Find", end: "completed", reported: 3))
    #expect(fitsByKind != fitsAsSteps)

    let long = "Map the authentication flow across the whole API and its tests"
    let tightByKind = try row(subagent(title: long, end: "completed", calls: everyKind))
    let tightAsSteps = try row(subagent(title: long, end: "completed", reported: 30))
    #expect(tightByKind == tightAsSteps)
}

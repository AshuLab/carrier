import Foundation
import Testing
@testable import CarrierCore

private func start(_ id: Int, _ call: String, _ tool: String, arg: String = "x") -> ExecEvent {
    ExecEvent(id: id, at: id, kind: "tool_start", callId: call, tool: tool, arg: arg)
}

private func end(_ id: Int, _ call: String, _ tool: String, status: String = "ok", ms: Int? = 80, summary: String = "done") -> ExecEvent {
    ExecEvent(id: id, at: id, kind: "tool_end", callId: call, tool: tool, summary: summary, status: status, durationMs: ms)
}

private func card(_ item: TranscriptItem) -> ToolCall? {
    if case .tool(_, let call) = item { return call }
    return nil
}

@Test func anEndThatArrivesBeforeItsStartStillMakesOneCard() {
    let items = transcriptItems([end(1, "a", "Grep"), start(2, "a", "Grep", arg: "token")])
    #expect(items.count == 1)
    #expect(items[0].id == 1)
    #expect(card(items[0])?.status == .ok)
    #expect(card(items[0])?.arg == "token")
}

@Test func eachToolHasItsIconAndEachCallItsStatus() {
    #expect(["Read", "Grep", "Edit", "Bash", "Nope"].map { ToolKind(tool: $0).icon } == [.fileText, .search, .pencil, .terminal, .tool])
    #expect(["Write", "MultiEdit"].map { ToolKind(tool: $0).icon } == [.pencil, .pencil])
    #expect(["shell", "exec_command"].map { ToolKind(tool: $0).icon } == [.terminal, .terminal])
    #expect(ToolKind(tool: nil).icon == .tool)
    #expect(["read_file", "view_file", "grep_search", "find_by_name", "edit_file", "write_to_file", "run_command"].map { ToolKind(tool: $0) } == [.read, .read, .search, .search, .edit, .edit, .shell])
    #expect(ToolStatus.ok.icon == .checkCircleFilled)
    #expect(ToolStatus.error.icon == .closeCircleFilled)
    #expect(ToolStatus.pending.icon == nil)

    let cards = transcriptItems([start(1, "a", "Bash"), end(2, "a", "Bash", status: "err"), start(3, "b", "Read"), end(4, "b", "Read"), start(5, "c", "Edit")]).compactMap(card)
    #expect(cards.map(\.status) == [.failed, .ok, .running])
}

// MARK: diffs

private func lines(_ pairs: [(String, String)]) -> [ExecEvent.DiffLine] { pairs.map { .init(sign: $0.0, text: $0.1) } }

// MARK: failures

private func shell(_ id: Int, _ call: String, status: String, output: [String]?) -> [ExecEvent] {
    [start(id, call, "Bash"), ExecEvent(id: id + 1, at: id, kind: "tool_end", callId: call, tool: "Bash", status: status, output: output)]
}

@Test func hiddenToolsLeaveTheFlowWithNoCallAndNoSkillAndKeepTheRest() {
    let events = [ExecEvent(id: 1, at: 1, kind: "say", text: "reading")] + shell(2, "a", status: "ok", output: ["x"]) + shell(4, "b", status: "ok", output: ["y"])
        + [ExecEvent(id: 6, at: 6, kind: "say", text: "done")] + shell(7, "c", status: "err", output: ["boom"])
        + [start(9, "s", "Skill", arg: "solve:ship"), ExecEvent(id: 10, at: 10, kind: "note", text: "created 736")]
    let flow = flowItems(transcriptItems(events))
    #expect(flow.map(\.id) == [1, 2, 6, 7, 9, 10])
    #expect(visibleFlow(flow, mode: .hidden).map(\.id) == [1, 6, 10])
    #expect(visibleFlow(flow, mode: .collapsed) == flow && visibleFlow(flow, mode: .expanded) == flow)
}

@Test func theReasoningSettingTakesTheThoughtsOutOfARunAndAThoughtOnlyRunGoes() {
    let thought = ExecEvent(id: 1, at: 1, kind: "reasoning", text: "\n  Check the floor first.\n")
    let flow = flowItems(transcriptItems([thought] + shell(2, "a", status: "ok", output: nil) + [ExecEvent(id: 4, at: 4, kind: "say", text: "hi"), ExecEvent(id: 5, at: 5, kind: "reasoning", text: "more")]))
    #expect(flow.map(\.id) == [1, 4, 5])
    guard case .tools(_, let run, _) = flow[0] else {
        Issue.record("the thought and the call are one run")
        return
    }
    #expect(run.thoughts.map(\.text) == ["Check the floor first."] && run.calls.count == 1 && run.thoughts[0].before == 0)
    let quiet = visibleFlow(flow, mode: .collapsed, showsReasoning: false)
    #expect(quiet.map(\.id) == [1, 4])
    guard case .tools(_, let calls, _) = quiet[0] else {
        Issue.record("the run keeps its call")
        return
    }
    #expect(calls.thoughts.isEmpty && calls.calls.count == 1)
}

// MARK: long transcripts

private func reply(_ events: [ExecEvent]) -> EventsReply { EventsReply(events: events, next: events.last?.id ?? 0, running: true, structured: true) }

private func rows(_ spec: String) -> [DiffRow] {
    spec.map { c in
        switch c {
        case "+": DiffRow(sign: .added, text: "a")
        case "-": DiffRow(sign: .removed, text: "r")
        case "@": DiffRow(sign: .hunk, text: "@@")
        default: DiffRow(sign: .context, text: "c")
        }
    }
}

private func shape(_ pairs: [DiffPair]) -> [String] {
    pairs.map { p in
        func mark(_ row: DiffRow?) -> String { row.map { $0.sign == .removed ? "-" : $0.sign == .added ? "+" : $0.sign == .hunk ? "@" : "=" } ?? "_" }
        return mark(p.left) + mark(p.right)
    }
}

@Test func contextAndHunkLinesFillBothSidesAndEndABlock() {
    #expect(shape(splitDiffPairs(rows("@=-+=+"))) == ["@@", "==", "-+", "==", "_+"])
    #expect(splitDiffPairs([]).isEmpty)
}

@Test(arguments: [(30, 30, 0), (31, 30, 1), (100, 30, 70)])
func aDiffIsCutAtThirtyRowsAndSaysHowManyAreLeftOut(rows: Int, shown: Int, hidden: Int) {
    let diff = (0..<rows).map { DiffRow(sign: .added, text: "line \($0)") }
    let cut = visibleDiffRows(diff, expanded: false)
    #expect(cut.rows.count == shown && cut.hidden == hidden)
    // opened, every row
    #expect(visibleDiffRows(diff, expanded: true).rows.count == rows)
    #expect(visibleDiffRows(diff, expanded: true).hidden == 0)
}

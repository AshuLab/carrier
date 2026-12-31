import Foundation
import Testing
@testable import CarrierCore

// What the iPhone's feed draws for a conversation's rows (feedItems) and what its "N new" pill counts (newRowCount).

private func items(
    _ rows: [FeedRow], groups: [PreparationGroup] = [], busy: Bool = false, preparing: Bool = false, waiting: Bool = false, takesMessages: Bool = true, refused: Bool = false,
    times: [String: Int] = [:], turnStart: Int? = nil, agent: String = "a"
) -> [FeedItem] {
    feedItems(rows: rows, groups: groups, times: times, turnStart: turnStart, agent: agent, busy: busy, preparing: preparing, waiting: waiting, takesMessages: takesMessages, refused: refused)
}

private func group(_ id: Int, _ kind: PreparationGroup.Kind) -> PreparationGroup {
    PreparationGroup(id: id, kind: kind, steps: [], live: false, ms: nil)
}

@Suite("The iPhone's feed items") struct FeedItemsTests {
    @Test("a turn's closing line folds into its answer, with the time of the answer")
    func closingLineFolds() {
        let summary = TurnSummary(model: "sonnet", duration: "3s")
        let made = items([.user(id: "u1", text: "hi"), .agent(id: "a1", text: "hello", inProgress: false), .turnEnd(id: "t1", summary)], times: ["a1": 5000])
        #expect(made.map(\.id) == ["u1", "a1"])
        #expect(made[1].summary == summary)
        #expect(made[1].time == 5000)
        #expect(made[0].summary == nil)
    }

    @Test("a stopped or failed last turn offers its way out, unless the host refuses messages or takes none")
    func wayOut() {
        let rows: [FeedRow] = [.user(id: "u1", text: "hi"), .stopped(id: "s1")]
        #expect(items(rows)[1].offersWayOut)
        #expect(items(rows, refused: true)[1].offersWayOut == false)
        #expect(items(rows, takesMessages: false)[1].offersWayOut == false)
        // a later message of the person closes it
        #expect(items(rows + [.user(id: "u2", text: "again")]).allSatisfy { $0.offersWayOut == false })
    }

    @Test("the thinking card stands at the end between the message and its first step, the working line when no run is there to say so")
    func workingLine() {
        let user: FeedRow = .user(id: "u1", text: "hi")
        let thinking = items([user], busy: true).last
        #expect(thinking?.id == FeedItem.thinkingId)
        #expect(thinking?.work == WorkState(live: true, waiting: false, since: nil))
        #expect(thinking?.comesAndGoes == true)
        #expect(items([user], busy: false).last?.id == "u1")
        #expect(items([user], busy: true, preparing: true).contains { $0.comesAndGoes } == false)
        // an approval that waits says so on the card
        #expect(items([user], busy: true, waiting: true).last?.work?.waiting == true)
        // the answer being written has its own cursor
        #expect(items([user, .agent(id: "a1", text: "he", inProgress: true)], busy: true).contains { $0.comesAndGoes } == false)
        #expect(items([user, .agent(id: "a1", text: "hello", inProgress: false)], busy: true).last?.content == .working)
        #expect(items([user, .agent(id: "a1", text: "hello", inProgress: false)], busy: true, waiting: true).contains { $0.comesAndGoes } == false)
    }

    @Test("a step of a run that was already live is new output, an approval alone and a hidden thought are not")
    func tailOfALiveRun() {
        let one = Thought(id: "x", text: "hm", at: 1, before: 0), two = Thought(id: "y", text: "so", at: 2, before: 0)
        func tail(_ thoughts: [Thought], waiting: Bool = false, reasoning: Bool = true) -> FeedTail {
            let rows: [FeedRow] = [.user(id: "u1", text: "hi"), .tools(id: "t1", ToolGroup(calls: [], thoughts: thoughts))]
            return FeedTail(items: items(rows, busy: true, waiting: waiting), rows: rows, showsReasoning: reasoning)
        }
        #expect(tail([one, two]) != tail([one]))
        #expect(tail([one], waiting: true) == tail([one]))
        #expect(tail([one, two], reasoning: false) == tail([one], reasoning: false))
    }

    @Test("the run the agent works in carries what it draws itself from, and no other row does")
    func liveRun() {
        let first = ToolGroup(calls: [], thoughts: [Thought(id: "x", text: "hm", at: 1, before: 0)])
        let rows: [FeedRow] = [
            .user(id: "u1", text: "hi"), .tools(id: "t1", first), .agent(id: "a1", text: "done", inProgress: false), .stopped(id: "s1"), .user(id: "u2", text: "again"), .tools(id: "t2", first),
        ]
        let made = items(rows, busy: true, turnStart: 5000)
        #expect(made.first { $0.id == "t2" }?.work == WorkState(live: true, waiting: false, since: 5000))
        #expect(made.filter { $0.work != nil }.map(\.id) == ["t2"])
        // its steps are read from the model, not carried: a step that comes does not change the item
        #expect(made.first { $0.id == "t2" }?.content == .row(.tools(id: "t2", ToolGroup(calls: []))))
        #expect(made.first { $0.id == "t1" }?.content == .row(.tools(id: "t1", first)))
        // a run with an approval held says it waits, and no thinking card is added over a run
        #expect(items(rows, busy: true, waiting: true).first { $0.id == "t2" }?.work?.waiting == true)
        #expect(made.contains { $0.comesAndGoes } == false)
        // the turn over, nothing is live
        #expect(items(rows, busy: false).allSatisfy { $0.work == nil })
    }

    @Test("a preparation stands under the first message, a fork's at the top")
    func preparations() {
        let rows: [FeedRow] = [.user(id: "u1", text: "hi"), .agent(id: "a1", text: "hello", inProgress: false)]
        let start = items(rows, groups: [group(1, .start)])
        #expect(start.map(\.id) == ["u1", "preparation-1", "a1"])
        let fork = items(rows, groups: [group(2, .fork)])
        #expect(fork.map(\.id) == ["preparation-2", "u1", "a1"])
    }

    @Test("each row carries the account it happened with")
    func agents() {
        let made = items([.user(id: "u1", text: "hi"), .agent(id: "a1", text: "hello", inProgress: false)], agent: "work")
        #expect(made.allSatisfy { $0.agent == "work" })
    }
}

@Suite("The pill's count of new rows") struct NewRowCountTests {
    private func feed(_ rows: [FeedRow]) -> [FeedItem] { items(rows) }

    @Test("it counts answers and outcomes after the row last seen, not the person's own messages or steps")
    func counts() {
        let rows: [FeedRow] = [
            .user(id: "u1", text: "a"), .agent(id: "a1", text: "x", inProgress: false), .user(id: "u2", text: "b"),
            .agent(id: "a2", text: "y", inProgress: false), .error(id: "e1", text: "boom"), .line(id: "l1", text: "note"),
        ]
        let made = feed(rows)
        #expect(newRowCount(in: made, after: "a1") == 2)
        #expect(newRowCount(in: made, after: "e1") == 0)
    }

    @Test("nothing is counted without a row seen or when it is gone")
    func nothing() {
        let made = feed([.user(id: "u1", text: "a"), .agent(id: "a1", text: "x", inProgress: false)])
        #expect(newRowCount(in: made, after: nil) == 0)
        #expect(newRowCount(in: made, after: "gone") == 0)
    }
}

@Test func plainTextDropsTheInlineMarksAndKeepsTheLines() {
    #expect(plainText(of: "a **bold** [link](https://example.com) and `code`\nnext") == "a bold link and code\nnext")
}

@Test func messageLinksAreTheWrittenOnesOnceEachAndNotThoseOfCodeBlocks() {
    let text = "See [the docs](https://example.com/a) and `code`.\n\n- item [again](https://example.com/a) and [two](https://example.com/b)\n\n```\n[code](https://c.dev)\n```\n\n> [quoted](https://q.dev)"
    #expect(messageLinks(in: text).map(\.title) == ["the docs", "two", "quoted"])
    #expect(messageLinks(in: "no links").isEmpty)
}

@Test func theRowSeenAtTheEndIsNotTheAnswerBeingWritten() {
    let done = FeedItem(id: "a", content: .row(.agent(id: "a", text: "done", inProgress: false)))
    let writing = FeedItem(id: streamingRowId, content: .row(.agent(id: streamingRowId, text: "so far", inProgress: true)))
    let working = FeedItem(id: "working", content: .working)
    #expect(lastSeenRow(in: [done, writing]) == "a")
    #expect(lastSeenRow(in: [done, working]) == "a")
    // the answer that ends is new to the person who was reading above it
    let ended = FeedItem(id: "b", content: .row(.agent(id: "b", text: "so far", inProgress: false)))
    #expect(newRowCount(in: [done, ended], after: lastSeenRow(in: [done, writing])) == 1)
}

@Suite("What a subagent did, for the iPhone to open it") struct SubagentInsideTests {
    private func subagent(_ events: [ChatEvent], working: Bool = true) -> Subagent? {
        for case .tools(_, let group) in chatFeed(events, working: working) { return group.subagents.first }
        return nil
    }

    private let launched: [ChatEvent] = [
        ChatEvent(id: 1, at: 100, kind: "tool_start", callId: "c1", tool: "Agent", arg: "{\"description\":\"Explore\"}"),
        ChatEvent(id: 2, at: 110, kind: "task", text: "Explore", callId: "c1", taskId: "t1", state: "started", agentType: "Explore"),
        ChatEvent(id: 3, at: 200, kind: "reasoning", text: " Where is it? ", parentCallId: "c1"),
        ChatEvent(id: 4, at: 300, kind: "tool_start", callId: "s1", tool: "Read", arg: "a.ts", parentCallId: "c1"),
        ChatEvent(id: 5, at: 400, kind: "tool_end", callId: "s1", tool: "Read", output: ["x"], status: "ok", parentCallId: "c1"),
        ChatEvent(id: 6, at: 500, kind: "tool_start", callId: "s2", tool: "Bash", arg: "pnpm test", parentCallId: "c1"),
    ]

    @Test("its calls and thoughts come in the order they happened, each call with its end")
    func steps() {
        let inside = subagent(launched)?.inside
        #expect(inside?.steps.map(\.id) == ["e3", "s1", "s2"])
        #expect(inside?.calls.map(\.status) == [.ok, .running])
        #expect(inside?.calls.first?.output == ["x"])
        #expect(inside?.thoughts.first?.text == "Where is it?")
    }

    @Test("a call that never ended in a subagent that has was stopped, not going on")
    func stopped() {
        let ended = launched + [ChatEvent(id: 7, at: 600, kind: "task", callId: "c1", taskId: "t1", state: "completed")]
        #expect(subagent(ended)?.inside.calls.map(\.status) == [.ok, .stopped])
        // the host that ran it is gone: the session does not work and the subagent never ended
        #expect(subagent(launched, working: false)?.inside.calls.map(\.status) == [.ok, .stopped])
    }
}

@Test func messageDiagramsAreTheClosedMermaidFencesInOrderAlsoInsideDetailsAndQuotes() {
    let text = "```mermaid\nA\n```\n\n```swift\nlet a = 1\n```\n\n> ```mermaid\n> B\n> ```\n\n<details>\n<summary>More</summary>\n\n```mermaid\nC\n```\n\n</details>"
    #expect(messageDiagrams(in: text) == ["A", "B", "C"])
    #expect(messageDiagrams(in: "no diagrams").isEmpty)
}

@Test func aTurnWhoseStartIsNotKnownYetCountsFromNow() {
    #expect(ToolGroup(calls: []).liveTimer(now: 1_798_727_000_000).primaryMs == 0)
    #expect(ToolGroup(calls: []).liveTimer(now: 1_798_727_000_000, turnStart: 1_798_726_998_000).primaryMs == 2000)
}

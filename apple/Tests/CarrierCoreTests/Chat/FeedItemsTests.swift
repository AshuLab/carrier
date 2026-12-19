import Foundation
import Testing
@testable import CarrierCore

// What the iPhone's feed draws for a conversation's rows (feedItems) and what its "N new" pill counts (newRowCount).

private func items(
    _ rows: [FeedRow], groups: [PreparationGroup] = [], busy: Bool = false, preparing: Bool = false, waiting: Bool = false, takesMessages: Bool = true, refused: Bool = false,
    times: [String: Int] = [:], agent: String = "a"
) -> [FeedItem] {
    feedItems(rows: rows, groups: groups, times: times, agent: agent, busy: busy, preparing: preparing, waiting: waiting, takesMessages: takesMessages, refused: refused)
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

    @Test("the working line comes at the end while the agent has the turn and nothing of it shows")
    func workingLine() {
        let user: FeedRow = .user(id: "u1", text: "hi")
        #expect(items([user], busy: true).last?.content == .working)
        #expect(items([user], busy: false).last?.content != .working)
        #expect(items([user], busy: true, preparing: true).contains { $0.content == .working } == false)
        #expect(items([user], busy: true, waiting: true).contains { $0.content == .working } == false)
        // the answer being written has its own cursor
        #expect(items([user, .agent(id: "a1", text: "he", inProgress: true)], busy: true).contains { $0.content == .working } == false)
        #expect(items([user, .agent(id: "a1", text: "hello", inProgress: false)], busy: true).last?.content == .working)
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

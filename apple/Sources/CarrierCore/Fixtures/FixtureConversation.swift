import Foundation

// A long conversation made up in code, for the phone's feed to be walked and measured with: `hosts.json` gives a session `fixtureLong` (how many events) or `fixtureStream` (the milliseconds between the steps of an answer written live),
// and `FixtureChats` plays them. Nothing here is random: the same count gives the same conversation, so two runs of a measure see the same rows.

enum FixtureConversation {
    /// The events of a conversation of about `count` events, oldest first, ids from 1: turns of the person's message, the agent's reasoning and calls, its answer (every kind of Markdown block in turn) and the closing line,
    /// with the cuts of the context (stopped, failed, cleared, compacted, lost, a change of agent) among them.
    static func long(events count: Int, now: Int) -> [[String: Any]] {
        var events: [[String: Any]] = []
        var turn = 0
        let start = now - count * 20_000
        func add(_ fields: [String: Any]) {
            var event = fields
            event["id"] = events.count + 1
            event["at"] = start + events.count * 20_000
            events.append(event)
        }
        func end(_ outcome: String = "ok") {
            add(["kind": "turn_end", "outcome": outcome, "model": "claude-sonnet-5-5", "usage": ["input_tokens": 1_800 + turn * 7, "output_tokens": 300 + turn * 3, "context_tokens": 20_000 + turn * 90, "context_window": 200_000]])
        }
        while events.count < count {
            turn += 1
            switch turn % 41 {
            case 9:
                // a turn the person stopped
                add(["kind": "user", "text": user(turn)])
                add(["kind": "assistant", "text": "Starting with the first file."])
                end("interrupted")
            case 17:
                // a turn that failed
                add(["kind": "user", "text": user(turn)])
                add(["kind": "error", "text": "The provider answered 529: overloaded. Try again in a moment."])
                end("error")
            case 23:
                add(["kind": "user", "text": "/clear"])
                end()
            case 29:
                add(["kind": "compact", "trigger": "auto", "before": 181_000, "after": 22_000, "ms": 9_000])
            case 33:
                add(["kind": "notice", "text": "The previous conversation could not be resumed: this one starts from the session's summary.", "code": "session.notice.conversationLost"])
            case 37:
                add(["kind": "notice", "text": "The session changed agent.", "switched": ["from": "claude", "to": "codex", "fromModel": "claude-sonnet-5-5", "toModel": "gpt-5.5"]])
            default:
                break
            }
            guard events.count < count else { break }
            add(["kind": "user", "text": user(turn)])
            if turn % 3 != 0 {
                add(["kind": "reasoning", "text": "Looking at what the change touches before I write anything."])
                for call in 0..<(1 + turn % 3) {
                    let id = "c\(turn)-\(call)"
                    let tool = ["Read", "Bash", "Edit"][(turn + call) % 3]
                    add(["kind": "tool_start", "callId": id, "tool": tool, "arg": ["src/chat/Feed.swift", "pnpm test", "src/chat/Row.swift"][(turn + call) % 3]])
                    add(["kind": "tool_end", "callId": id, "tool": tool, "status": "ok", "output": ["ok"]])
                }
            }
            add(["kind": "assistant", "text": answer(turn)])
            end()
        }
        return Array(events.prefix(count))
    }

    /// A short conversation the phone's UI tests walk (`fixtureTour` of a `hosts.json` session): `rich` has every kind of message the person writes (attached files, a pasted text, a quote and code), an answer that starts with a link,
    /// a fork and a turn that was stopped; `stopped` and `failed` end on that cut, which offers Continue and Try again. Nothing is random.
    static func tour(_ kind: String, now: Int) -> [[String: Any]] {
        var events: [[String: Any]] = []
        func add(_ fields: [String: Any]) {
            var event = fields
            event["id"] = events.count + 1
            event["at"] = now - (40 - events.count) * 60_000
            events.append(event)
        }
        func end(_ outcome: String = "ok") {
            add(["kind": "turn_end", "outcome": outcome, "model": "claude-sonnet-5-5", "usage": ["input_tokens": 1_800, "output_tokens": 300, "context_tokens": 20_000, "context_window": 200_000]])
        }
        switch kind {
        case "stopped":
            add(["kind": "user", "text": "Rename the feed's layout and tell me what moved."])
            add(["kind": "assistant", "text": "Starting with the first file."])
            end("interrupted")
        case "failed":
            add(["kind": "user", "text": "Check the spec against the code."])
            add(["kind": "error", "text": "The provider answered 529: overloaded. Try again in a moment."])
            end("error")
        default:
            add(["kind": "user", "text": "Read the files I attached and tell me what is out of date.\n\nAttached files:\n- /Users/dev/carrier/README.md\n- /Users/dev/carrier/docs/specs/iphone-app.md"])
            add(["kind": "assistant", "text": "[Open the spec](https://example.com/spec) first. The rest of this message is plain words that a person can select and copy."])
            end()
            add(["kind": "user", "text": "Here is the log:\n\n```pasted\n" + (1...24).map { "line \($0) of the log: the feed measured a row and moved the offset" }.joined(separator: "\n") + "\n```\n\nWhy does it fail?"])
            add(["kind": "assistant", "text": "It fails when a row above the screen is measured after the offset was set."])
            end()
            add(["kind": "notice", "text": "Forked from \"Fix the login redirect\" at turn 3.", "code": "session.notice.forked", "params": ["title": "Fix the login redirect", "turn": 3]])
            add(["kind": "user", "text": "> The row keeps its place while older ones go in on top.\n\nShow me the function.\n\n```swift\nfunc keep() -> Bool { true }\n```"])
            add(["kind": "assistant", "text": "Starting with the first file."])
            end("interrupted")
            add(["kind": "user", "text": "Go on."])
            add(["kind": "assistant", "text": "The last answer of the tour: nothing else is open."])
            end()
        }
        return events
    }

    /// What the person writes in turn `turn`: short, long, with a quote, with code.
    private static func user(_ turn: Int) -> String {
        switch turn % 7 {
        case 1: "Can you check why the feed jumps when the older messages come in? (turn \(turn))"
        case 2: "> The row keeps its place while older ones go in on top.\n\nIs that what happens now?"
        case 3: "Run the tests and tell me what fails.\n\n```swift\nfunc scrolls() -> Bool { true }\n```"
        case 4: "Summarize what we have so far in a few lines, then say what is left."
        case 5: "Thanks. One more thing: " + String(repeating: "the answer should stay short and say what changed first. ", count: 4)
        case 6: "Fix it."
        default: "Look at the README and the spec, then tell me which of the two is out of date, and why (turn \(turn))."
        }
    }

    /// What the agent answers in turn `turn`: each of the kinds of block in turn, so a window of the conversation has several of them.
    private static func answer(_ turn: Int) -> String {
        answers[turn % answers.count]
    }

    private static let swift = """
    ```swift
    /// The rows the feed draws, from the model's.
    func items(of model: ConversationModel) -> [FeedItem] {
        let rows = foldingClosingLines(visibleFeed(model.rows, mode: .collapsed))
        var items: [FeedItem] = []
        for row in rows.rows {
            let summary = rows.lines[row.id]
            items.append(FeedItem(id: row.id, content: .row(row), summary: summary))
        }
        // a long line that scrolls sideways instead of wrapping: let result = items.filter { $0.summary != nil }.map { $0.id }.joined(separator: ", ")
        return items
    }

    struct Window {
        var first: Int
        var last: Int
        var count: Int { last - first + 1 }
        func contains(_ index: Int) -> Bool { (first...last).contains(index) }
    }
    ```
    """

    private static let answers: [String] = [
        "The feed keeps the row you were reading in place: **older messages go in above it**, and the offset moves by the height of what came in, in the same pass.\n\nThere are `three` things that make it hold:\n\n- the heights are kept by row, so a row measured once is not asked again\n- rows above the screen that change size move the offset by the difference\n- the end is followed only while you are at it",
        "## What changed\n\nI moved the measuring out of the row and into the layout.\n\n1. The layout keeps a height for each row\n2. A row that has none gets an estimate from its text\n3. The first real measure replaces the estimate\n\n### Why it matters\n\nA row that is not measured yet used to make the end move while you looked at it.\n\n---\n\nDone. The tests pass.",
        "Here is the plan:\n\n- [x] read the model's windows\n- [x] draw the rows\n- [ ] keep the row in place when older ones come in\n- [ ] measure it on the long conversation\n\nI will start with the third and tell you when it holds.",
        "The numbers, as the run printed them:\n\n| Feed | Median frame | Worst frame | Opening |\n|:--|--:|--:|--:|\n| list | 8.4 ms | 21.0 ms | 310 ms |\n| collection | 8.3 ms | 12.5 ms | 120 ms |\n| a third column that is long enough to make this table wider than the screen, so it scrolls | 1 | 2 | 3 |\n\nThe collection view wins on the worst frame and on the opening.",
        "> A note from the spec: the end of the conversation is what shows when a session opens.\n\nThat is the behavior now. A quote can hold more than one line:\n\n> It also holds **bold**, `code` and [a link](https://example.com/spec).\n> And a second line.",
        "> [!NOTE]\n> The cache is read first, so the end shows at once.\n\n> [!WARNING]\n> A session that is still being written has no final height: its row grows in place.\n\n> [!TIP]\n> Scroll up to read older messages; the row you are on stays where it is.",
        "Two ways to do it.\n\n<details>\n<summary>The short way</summary>\n\nKeep the list as it is and set the offset by hand after every change. It works until a row above the screen changes size.\n\n</details>\n\n<details>\n<summary>The way I took</summary>\n\nOwn the layout, so a size that changes above the screen moves the offset in the same pass.\n\n</details>",
        "The formula the estimate uses:\n\n$$\nh = \\lceil n / w \\rceil \\times l + p\n$$\n\nwhere `n` is the number of characters, `w` the characters that fit a line, `l` the line height and `p` the padding[^1].\n\n[^1]: The padding is the same on every row, so it is a constant.",
        "I read `ConversationModel.swift` and `FeedRow.swift`. The windows come from the model: `loadOlder()` brings the events before the first and the rows are made again.\n\nSee [the Swift docs](https://developer.apple.com/documentation/uikit) and https://example.com/a-long-address-that-is-shown-whole for how the layout asks for sizes. A path such as `apple/Sources/CarrierUI/Feed/PhoneText.swift` is only text.",
        "Here is the function, with its helper:\n\n\(swift)\n\nThe long line scrolls sideways; the rest is as it was.",
        "```diff\n--- a/Feed.swift\n+++ b/Feed.swift\n@@ -10,7 +10,9 @@ final class Feed {\n     func apply(_ items: [FeedItem]) {\n-        collection.reloadData()\n+        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()\n+        snapshot.appendSections([0])\n+        snapshot.appendItems(items.map(\\.id))\n+        dataSource.apply(snapshot, animatingDifferences: false)\n     }\n```\n\nThat is the whole change.",
        "```mermaid\ngraph TD\n  A[Model] --> B[Items]\n  B --> C[Layout]\n  C --> D[Cells]\n```\n\nThe diagram shows the flow from the model to the cells.",
        "Done. Nothing else is open.",
        "Short answer: yes.",
        "A longer one, to give the feed some weight. " + String(repeating: "The feed reads the rows the model made, folds the closing line of each turn into its answer and puts each preparation under its message. ", count: 6) + "\n\n" + String(repeating: "Each row is measured when it first shows and the height is kept. ", count: 8),
    ]

    /// The answer a session of `fixtureStream` writes live: long, with a heading, a list, a table and code, so the row grows by blocks and by lines.
    static let streamed: String = [
        "## A long answer, written as you watch\n\nThe agent starts with a line, then a list, then more, and the row grows in place. If you are at the end the feed follows it; if you scrolled up it stays where you are and says how many are new.\n",
        "- the first point, which is short\n- the second point, which is a bit longer so it wraps onto a second line on a phone held upright\n- the third point has `inline code` and **bold** words\n",
        "### A table\n\n| Name | Role | Count |\n|:--|:--|--:|\n| feed | draws the rows | 2,000 |\n| layout | keeps the heights | 1 |\n| cells | show a row | 12 |\n",
        swift,
        "\nAnd a closing paragraph. " + String(repeating: "It goes on for a while, so the answer is long enough to be measured as it grows. ", count: 12),
        "\n\n> The end of the answer is a quote.\n\nDone.",
    ].joined(separator: "\n")
}

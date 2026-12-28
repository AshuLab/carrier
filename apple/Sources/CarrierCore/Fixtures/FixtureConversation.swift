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
    /// a fork and a turn that was stopped; `stopped` and `failed` end on that cut, which offers Continue and Try again; `cuts` has a run of work, a compaction and a clear; `pages` has an HTML page and one the host lost; `diagrams` has one that fits, one that cannot be drawn and a tall one. Nothing is random.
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
        case "cuts":
            // a compaction, a clear and a run of work, to see the cuts of the context and a group card on the phone
            add(["kind": "user", "text": "Fix the retry in the login session."])
            add(["kind": "reasoning", "text": "Looking at what the retry touches before I write anything."])
            add(["kind": "tool_start", "callId": "k1", "tool": "Read", "arg": "src/login/session.ts"])
            add(["kind": "tool_end", "callId": "k1", "tool": "Read", "status": "ok", "output": ["ok"]])
            add(["kind": "tool_start", "callId": "k2", "tool": "Edit", "arg": "src/login/session.ts"])
            add(["kind": "tool_end", "callId": "k2", "tool": "Edit", "status": "ok", "output": ["ok"]])
            add(["kind": "assistant", "text": "The retry waits before it tries again."])
            end()
            add(["kind": "compact", "trigger": "auto", "before": 369_000, "after": 20_900, "ms": 9_000])
            add(["kind": "user", "text": "/clear"])
            end()
            add(["kind": "user", "text": "Thanks, that is all."])
            add(["kind": "assistant", "text": "Glad it helped."])
            end()
        case "diagrams":
            add(["kind": "user", "text": "Draw how the chat is split."])
            add(["kind": "assistant", "text": "The screen shows what core gives it:\n\n```mermaid\nflowchart LR\n  C[\"Carrier\"] <--> K[\"core: the chat's logic\"]\n  K <--> P[\"screen: bubbles, buttons, colors\"]\n```\n\nOne that cannot be drawn:\n\n```mermaid\nnot a diagram\n```\n\nAnd a tall one:\n\n```mermaid\nsequenceDiagram\n" + (1...30).map { "  Phone->>Host: message \($0)\n  Host-->>Phone: answer \($0)" }.joined(separator: "\n") + "\n```"])
            end()
        case "pages":
            add(["kind": "user", "text": "Show me the sales in a page."])
            fixturePages.forEach(add)
            add(["kind": "assistant", "text": "June was the best month."])
            end()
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

    /// The conversations that show the agent's work (`fixtureWork` of an entry of `hosts.json`): `runs` has a run of every kind (explored, changed with a failed step, worked, thought), a subagent with steps under it, a hand over and what came back; `many` is one run of 200 steps;
    /// `live` is a turn that has just begun, whose steps `live(from:)` plays one after the other.
    static func work(_ kind: String, now: Int) -> [[String: Any]] {
        var events: [[String: Any]] = []
        // the live turn began now, so its timers read a run that goes; the others are history
        let start = kind == "live" || kind == "detaillive" ? now - 2_000 : now - 600_000
        func add(_ fields: [String: Any], after ms: Int = 2_000) {
            var event = fields
            event["id"] = events.count + 1
            event["at"] = (events.last?["at"] as? Int ?? start) + ms
            events.append(event)
        }
        func call(_ id: String, _ tool: String, _ arg: String, output: [String] = ["ok"], status: String = "ok", parent: String? = nil, took ms: Int = 900) {
            var started: [String: Any] = ["kind": "tool_start", "callId": id, "tool": tool, "arg": arg]
            var ended: [String: Any] = ["kind": "tool_end", "callId": id, "tool": tool, "status": status, "output": output]
            if let parent { started["parentCallId"] = parent; ended["parentCallId"] = parent }
            add(started)
            add(ended, after: ms)
        }
        func end() { add(["kind": "turn_end", "outcome": "ok", "model": "claude-sonnet-5-5", "usage": ["input_tokens": 3_100, "output_tokens": 640, "context_tokens": 31_000, "context_window": 200_000]]) }
        let session = "src/login/session.ts"
        add(["kind": "user", "text": kind == "many" ? "Go through every file of the login module and fix what the linter says." : "Fix the retry in the login session, then tell me how it went."])
        switch kind {
        case "many":
            for step in 0..<200 {
                if step % 10 == 0 { add(["kind": "reasoning", "text": "Next file: \(step / 10 + 1) of 20. I read it, check what the linter says and fix it."], after: 400) }
                let file = "src/login/part-\(step / 4).ts"
                switch step % 4 {
                case 0: call("m\(step)", "Read", file, output: (1...40).map { "line \($0) of \(file)" }, took: 300)
                case 1: call("m\(step)", "Grep", "retries src/login", output: ["\(file):12: retries: 3", "\(file):31: retries"], took: 300)
                case 2: call("m\(step)", "Bash", "pnpm lint \(file)", output: (1...30).map { "\(file):\($0):1 warning no-unused-vars" }, status: step % 12 == 2 ? "err" : "ok", took: 1_500)
                default: call("m\(step)", "Edit", file, output: ["--- a/\(file)", "+++ b/\(file)", "@@ -1,3 +1,4 @@", " import { open } from './session'", "-const retries = 1", "+const retries = 3", "+const delay = 200", " export {}"], took: 400)
                }
            }
            add(["kind": "assistant", "text": "Done: the 20 files of the module pass the linter."])
            end()
        case "live":
            break
        case "detaillive":
            // a command that is still going: its output comes when it ends (`detailLive`)
            add(["kind": "tool_start", "callId": "d-live", "tool": "Bash", "arg": "pnpm build --verbose"], after: 500)
        case "detail":
            add(["kind": "reasoning", "text": "Run the whole suite first, then look at the bundle, then build."])
            // 20,000 lines: "retry" is in one of seven and "Error" in one of fifty, so a find has thousands of matches to count and go through
            call("d-big", "Bash", "pnpm test --reporter verbose", output: (1...20_000).map { number in
                var line = "[\(number)/20000] \(number % 50 == 0 ? "Error:" : "PASS") src/module-\(number % 97)/file-\(number).test.ts (\(number % 13) tests, \(number % 7 == 0 ? "retry" : "once")) \(number % 40) ms"
                if number % 500 == 0 { line += " at Object.<anonymous> (/Users/dev/carrier/src/module-\(number % 97)/file-\(number).test.ts:\(number % 90):\(number % 30)) at processTicksAndRejections (node:internal/process/task_queues:95:5) caused by a very long reason that goes on" }
                return line
            }, took: 4_200)
            // lines too long for the phone: a minified bundle, a line of a hundred thousand columns and one with accents and wide characters
            let bundle = (0..<400).map { "function f\($0)(a,b){return a+b*\($0)}" }.joined(separator: ";") + ";var needle=1;" + (0..<400).map { "var v\($0)=\($0);" }.joined()
            let wide = String(repeating: "x", count: 100_000) + "<<end of a line of a hundred thousand columns>>"
            call("d-long", "Bash", "cat dist/bundle.min.js", output: [
                "// dist/bundle.min.js", bundle, "", "\tindented with a tab\tand another", wide, "Éxito: sí, ¡ya está! 日本語のテキストと絵文字 🎉 al final", "// end",
            ], took: 600)
            call("d-failed", "Bash", "swift build --product Carrier", output: [
                "Building for debugging...", "[1/41] Write sources", "[3/41] Compiling CarrierUI FoldCard.swift",
                "/Users/dev/carrier/apple/Sources/CarrierUI/Cards/FoldCard.swift:31:13: error: cannot find 'LogChevron' in scope", "            LogChevron(open: open)", "            ^~~~~~~~~~",
                "[4/41] Compiling CarrierUI Reveal.swift", "[5/41] Compiling CarrierUI CardChevron.swift", "[6/41] Compiling CarrierUI Avatar.swift", "[7/41] Compiling CarrierUI Badge.swift",
                "[8/41] Compiling CarrierUI Disc.swift", "[9/41] Compiling CarrierUI LeadView.swift", "[10/41] Compiling CarrierUI WorkCard.swift", "[11/41] Emitting module CarrierUI",
                "error: fatalError",
            ], status: "err", took: 14_000)
            // what the server keeps of a long output: the first 2,046 characters, a line with "…" and the last 2,046
            let log = (1...400).map { "[\($0)] compiled src/part-\($0).ts in \($0 % 90) ms" }.joined(separator: "\n")
            let kept = String(log.prefix(2_046)) + "\n…\n" + String(log.suffix(2_046))
            call("d-cut", "Bash", "pnpm lint", output: kept.components(separatedBy: "\n"), took: 3_000)
            call("d-diff", "Edit", "apple/Sources/CarrierUI/Cards/FoldCard.swift", output: [
                "--- a/apple/Sources/CarrierUI/Cards/FoldCard.swift", "+++ b/apple/Sources/CarrierUI/Cards/FoldCard.swift",
                "@@ -12,8 +12,22 @@ struct FoldCard", "     let title: String", "-    var chevron: LogChevron", "+    var status: FoldStatus = .none", "+    var summary: String?", "+    var time: FoldTime?",
                "     @ViewBuilder let content: Content", " ", "     var body: some View {", "-        HStack(spacing: 8) {", "+        HStack(spacing: Tokens.Space.s10) {", "+            FoldLead(status)",
                "             Text(title).fontWeight(.semibold)", "+            if let summary { Text(summary) }", "             Spacer()",
                "@@ -40,6 +54,12 @@", "+    private var chevron: some View {", "+        CardChevron(open: open, size: 16)", "+    }", "+", "     private var accessibilityText: String {",
                "@@ -88,3 +102,5 @@ extension FoldCard", "-    // a line that is far too long for the width of a phone, to be read by scrolling it sideways: the card folds where the setting says and the numbers stay in view",
                "+    // the same line, longer still, so the diff scrolls sideways with its numbers kept: the card folds where the setting says and the numbers stay in view while the line goes on and on to the right",
                "+    static let folds = true", " }", "\\ No newline at end of file",
            ], took: 300)
            add(["kind": "assistant", "text": "The suite passes, the bundle is as it was, the build failed on `LogChevron`, and I changed the card."])
            end()
        default:
            // a run that only explores
            add(["kind": "reasoning", "text": "The test fails on the retry: I read the code first, then the tests, then change it. The retry count is read from the config and the config is read twice."])
            call("a1", "Read", session, output: (1...45).map { "line \($0) of \(session)" })
            call("a2", "Grep", "retries src/login", output: ["src/login/session.ts:12:  retries: 3", "src/login/config.ts:4:  retries: 1", "src/login/session.test.ts:30:  expect(retries).toBe(3)"])
            call("a3", "Glob", "src/login/**/*.ts", output: ["src/login/session.ts", "src/login/config.ts", "src/login/session.test.ts"])
            add(["kind": "assistant", "text": "The retry count comes from two places. I will change the config and run the tests."])
            // a run that changes, with a failed step and a long command
            add(["kind": "reasoning", "text": "Change the config, then run the tests with the verbose reporter."])
            call("b1", "Edit", "src/login/config.ts", output: ["--- a/src/login/config.ts", "+++ b/src/login/config.ts", "@@ -1,6 +1,8 @@", " export const login = {", "-  retries: 1,", "+  retries: 3,", "+  delay: 200,", "   timeout: 5000,", " }", " ", " export function open() {", "+  return fetch(url, login)", " }"])
            call("b2", "Bash", "pnpm test src/login --reporter verbose --run && pnpm lint --fix src/login/session.ts\npnpm typecheck", output: (1...28).map { $0 == 4 ? "FAIL src/login/session.test.ts > retries > waits between tries" : $0 == 5 ? "AssertionError: expected 200 to be 500" : "  line \($0) of the verbose reporter output" }, status: "err", took: 4_000)
            call("b3", "Edit", "src/login/locked.ts", output: ["The file changed on disk since it was read."], status: "err", took: 300)
            call("b4", "Bash", "pnpm test src/login", output: ["Tests  13 passed (13)", "Duration  1.2s"], took: 3_000)
            add(["kind": "assistant", "text": "The tests pass now. One edit failed because the file had changed, and I did it again."])
            end()
            // a hand over and what came back
            add(["kind": "user", "text": "Write the docs in another session, and ask a run to review the diff."])
            add(["kind": "reasoning", "text": "Two things in parallel: a session for the docs and a run for the review."])
            call("h1", "mcp__carrier-sessions__session_create", "{\"task\": \"Write the docs for the retry of the login session\"}", output: ["{\"sessionId\": \"c3000000-0000-4000-8000-000000000033\"}"], took: 500)
            call("h2", "mcp__carrier-sessions__provider_run_start", "{\"task\": \"Review the diff and tell me the risks\", \"account\": \"codex\"}", output: ["{\"runId\": \"c3000000-0000-4000-8000-000000000044\"}"], took: 500)
            add(["kind": "handback", "session": "c3000000-0000-4000-8000-000000000044", "title": "Review the diff and tell me the risks", "run": true, "outcome": "ok", "answer": "Two minor risks: the **migration** is not reversible, and the retry reuses a stale id."])
            add(["kind": "handback", "session": "c3000000-0000-4000-8000-000000000033", "title": "Write the docs for the retry of the login session", "run": false, "outcome": "failed", "answer": "It stopped: not logged in"])
            add(["kind": "assistant", "text": "The review is back; the docs session stopped."])
            end()
            // a subagent with its own steps, and a run of thoughts and other tools
            add(["kind": "user", "text": "Find out who else reads the retry config."])
            add(["kind": "reasoning", "text": "An explorer is cheaper than reading it all myself."])
            add(["kind": "tool_start", "callId": "g1", "tool": "Agent", "arg": "{\"description\":\"Find readers of the retry config\",\"prompt\":\"Find every file that reads login.retries and say what it does with it.\"}"])
            add(["kind": "task", "text": "Find readers of the retry config", "callId": "g1", "taskId": "t1", "state": "started", "agentType": "Explore", "background": false])
            add(["kind": "reasoning", "text": "Search for the key first, then read the callers.", "parentCallId": "g1"])
            call("g1a", "Grep", "login.retries", output: ["src/login/session.ts:12", "src/billing/retry.ts:8"], parent: "g1")
            call("g1b", "Read", "src/billing/retry.ts", output: (1...20).map { "line \($0) of retry.ts" }, parent: "g1")
            call("g1c", "Bash", "git log -3 --oneline src/billing/retry.ts", output: ["a1b2c3d billing: retry on 429", "9f8e7d6 billing: first version"], parent: "g1")
            add(["kind": "assistant", "text": "Two readers: the login session and billing.", "parentCallId": "g1"])
            add(["kind": "task", "callId": "g1", "taskId": "t1", "state": "completed", "tools": 3, "tokens": 1_900, "ms": 6_400, "summary": "Two files read login.retries: src/login/session.ts passes it to fetch and src/billing/retry.ts uses it as its own limit."])
            add(["kind": "tool_end", "callId": "g1", "tool": "Agent", "status": "ok", "output": ["Two files read login.retries."]])
            call("w1", "WebSearch", "fetch retry options", output: ["fetch has no retry option: use a loop"])
            call("w2", "mcp__linear__create_issue", "{\"title\": \"Share the retry config\"}", output: ["{\"id\": \"ENG-212\"}"])
            add(["kind": "assistant", "text": "Billing also reads it. I opened ENG-212 to share the config."])
            add(["kind": "reasoning", "text": "Nothing else to do: one last thought with no step after it."])
            add(["kind": "assistant", "text": "That is all."])
            end()
        }
        return events
    }

    /// The conversations of the background work (`fixtureWork` of an entry of `hosts.json` that starts with `bg`): `bgsubagents` and `bgfour` have two subagents that run (one reading, one searching) and three that ended (finished, failed, stopped), `bgended` the three that ended and two processes that ended
    /// (completed, failed), `bgprocesses` the two processes that ended (the one that runs is the entry's `background`), `bgruns` and `bgcreated` only the words of a chat that handed work over (its runs and sessions are entries of the file). Times are relative to `now`, so the timers read a run that goes.
    static func background(_ kind: String, now: Int) -> [[String: Any]] {
        var events: [[String: Any]] = []
        func add(_ fields: [String: Any], at ago: Int) {
            var event = fields
            event["id"] = events.count + 1
            event["at"] = now - ago
            events.append(event)
        }
        func subagent(_ call: String, _ title: String, type: String, brief: String, startedAgo: Int, steps: [(tool: String, arg: String, ended: Bool)], end: (state: String, ago: Int, ms: Int, summary: String?)? = nil, tools: Int? = nil) {
            add(["kind": "tool_start", "callId": call, "tool": "Agent", "arg": "{\"description\":\"\(title)\",\"prompt\":\"\(brief)\"}"], at: startedAgo)
            add(["kind": "task", "text": title, "callId": call, "taskId": "t-\(call)", "state": "started", "agentType": type, "background": true], at: startedAgo)
            for (index, step) in steps.enumerated() {
                let id = "\(call)-\(index)"
                add(["kind": "tool_start", "callId": id, "tool": step.tool, "arg": step.arg, "parentCallId": call], at: startedAgo - 2_000 * (index + 1))
                if step.ended { add(["kind": "tool_end", "callId": id, "tool": step.tool, "status": "ok", "output": ["ok"], "parentCallId": call], at: startedAgo - 2_000 * (index + 1) - 800) }
            }
            if let end {
                var fields: [String: Any] = ["kind": "task", "callId": call, "taskId": "t-\(call)", "state": end.state, "ms": end.ms, "tools": tools ?? steps.count]
                if let summary = end.summary { fields["summary"] = summary }
                add(fields, at: end.ago)
                add(["kind": "tool_end", "callId": call, "tool": "Agent", "status": end.state == "completed" ? "ok" : "err", "output": [end.summary ?? end.state]], at: end.ago)
            }
        }
        func process(_ id: String, _ command: String, _ state: String, ms: Int, ago: Int) {
            add(["kind": "process", "taskId": id, "state": state, "taskType": "local_bash", "text": command, "ms": ms], at: ago)
        }
        let minute = 60_000
        add(["kind": "user", "text": "Audit the feed layout, have Codex check the auth migration, and tell me what you find."], at: 16 * minute)
        add(["kind": "assistant", "text": "I started the work in the background: subagents on the feed and a run for the auth check."], at: 15 * minute)
        let subagents = kind == "bgsubagents" || kind == "bgfour" || kind == "bgended"
        if subagents {
            subagent("g5", "Count the call sites", type: "general-purpose", brief: "Count where the offset is set.", startedAgo: 14 * minute + 6_000, steps: [("Grep", "contentOffset", true)], end: ("stopped", 14 * minute, 6_000, nil))
            subagent("g4", "Sketch the inset change", type: "Plan", brief: "Sketch how the inset moves.", startedAgo: 10 * minute + 12_000, steps: [("Read", "src/feed/Inset.swift", true)], end: ("failed", 9 * minute, 72_000, "The plan needs a design decision first."), tools: 4)
            subagent(
                "g3", "List the cell types", type: "Explore", brief: "List every cell type of the feed.", startedAgo: 4 * minute + 51_000,
                steps: [("Read", "FeedRows.swift", true), ("Grep", "UICollectionViewCell", true), ("Read", "FeedController.swift", true)], end: ("completed", 4 * minute, 51_000, "Seven cell types: user, agent, run, card, cut, preparation and working."), tools: 12)
        }
        if kind == "bgsubagents" || kind == "bgfour" {
            subagent("g2", "Compare with the Mac feed", type: "general-purpose", brief: "Compare the measuring of the Mac feed with the phone's.", startedAgo: 18_000, steps: [("Grep", "adjustedContentInset", false)])
            subagent(
                "g1", "Audit the feed layout", type: "Explore", brief: "Look at how the feed measures its rows and where the offset is set. Report which rows are measured after the offset changes. Do not edit anything.", startedAgo: 42_000,
                steps: [("Read", "FeedController.swift", true), ("Grep", "adjustedContentInset", true), ("Read", "FeedLayout.swift", true), ("Read", "FeedLayout.swift", false)])
        }
        if kind == "bgended" || kind == "bgprocesses" {
            process("e2", "pnpm typecheck", "failed", ms: 3_000, ago: 21 * minute)
            process("e1", "pnpm build", "completed", ms: 8_000, ago: 8 * minute)
        }
        return events
    }

    /// The end of a command that was still going in a `detaillive` conversation: 300 lines of output a few seconds after the first read.
    static let detailLive: [(after: Double, fields: [String: Any])] = [
        (6.0, ["kind": "tool_end", "callId": "d-live", "tool": "Bash", "status": "ok", "output": (1...300).map { "[\($0)/300] built target-\($0 % 17) in \($0 % 60) ms" }]),
        (0.8, ["kind": "assistant", "text": "The build is done."]),
        (0.4, ["kind": "turn_end", "outcome": "ok", "model": "claude-sonnet-5-5", "usage": ["input_tokens": 2_100, "output_tokens": 240]]),
    ]

    /// The steps of a `live` conversation after its first message: each fields and how long after the one before it comes, as a turn of the agent that takes about twenty seconds, several steps and one command that runs for six of them.
    static let live: [(after: Double, fields: [String: Any])] = [
        (0.8, ["kind": "reasoning", "text": "Let me look at the failing test first."]),
        (1.2, ["kind": "tool_start", "callId": "l1", "tool": "Read", "arg": "src/login/session.ts"]),
        (0.8, ["kind": "tool_end", "callId": "l1", "tool": "Read", "status": "ok", "output": ["export function open() {", "  return fetch(url)", "}"]]),
        (0.8, ["kind": "tool_start", "callId": "l2", "tool": "Grep", "arg": "retries src/login"]),
        (0.6, ["kind": "tool_end", "callId": "l2", "tool": "Grep", "status": "ok", "output": ["src/login/config.ts:4:  retries: 1"]]),
        (1.0, ["kind": "tool_start", "callId": "l3", "tool": "Bash", "arg": "pnpm test login"]),
        (6.0, ["kind": "tool_end", "callId": "l3", "tool": "Bash", "status": "ok", "output": ["Tests  12 passed (13)", "FAIL retries"]]),
        (0.8, ["kind": "reasoning", "text": "The config says one retry: three are expected."]),
        (0.6, ["kind": "tool_start", "callId": "l4", "tool": "Edit", "arg": "src/login/config.ts"]),
        (1.0, ["kind": "tool_end", "callId": "l4", "tool": "Edit", "status": "ok", "output": ["--- a/src/login/config.ts", "+++ b/src/login/config.ts", "@@ -1,3 +1,3 @@", " export const login = {", "-  retries: 1,", "+  retries: 3,", " }"]]),
        (1.0, ["kind": "tool_start", "callId": "l5", "tool": "Bash", "arg": "pnpm test login"]),
        (4.0, ["kind": "tool_end", "callId": "l5", "tool": "Bash", "status": "ok", "output": ["Tests  13 passed (13)"]]),
        (0.8, ["kind": "assistant", "text": "Fixed: the config asked for one retry and now it asks for three. The tests pass."]),
        (0.4, ["kind": "turn_end", "outcome": "ok", "model": "claude-sonnet-5-5", "usage": ["input_tokens": 2_100, "output_tokens": 240]]),
    ]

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

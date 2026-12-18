import Foundation
import Testing
@testable import CarrierCore

private func agent(_ harness: String = "claude") -> PanelSnapshot.Agent { PanelSnapshot.Agent(harness: harness, model: "m", provider: nil) }

private func session(
    _ id: String, _ stage: String, round: Int? = nil, status: String, harness: String = "claude", at: Int = 0, until: Int? = nil
) -> SessionsReply.Session {
    SessionsReply.Session(
        executionId: id, stage: stage, role: stage == "review" ? "reviewer" : "author", round: round, agent: agent(harness),
        status: status, startedAt: at, finishedAt: until, resume: nil
    )
}

private func failed(_ failure: SessionFailure?) -> SessionsReply.Session {
    var session = session("f", "ship", status: "failed")
    session.failure = failure
    return session
}

private func reply(_ sessions: SessionsReply.Session...) -> SessionsReply { SessionsReply(sessions: sessions) }

private func call(_ id: Int, _ callId: String, _ tool: String, arg: String? = nil, status: String = "ok", diff: [(String, String)] = []) -> [ExecEvent] {
    [
        ExecEvent(id: id, at: id, kind: "tool_start", callId: callId, tool: tool, arg: arg),
        ExecEvent(id: id + 1, at: id, kind: "tool_end", callId: callId, tool: tool, status: status, diff: diff.map { .init(sign: $0.0, text: $0.1) }),
    ]
}

private func transcript(_ events: [ExecEvent], structured: Bool = true) -> Transcript {
    var transcript = Transcript()
    transcript.apply(EventsReply(events: events, next: events.last?.id ?? 0, running: false, structured: structured))
    return transcript
}

// MARK: the counts line

@Test func theCountsLineKeepsTheToolCallsAndDropsWhatIsZero() {
    #expect(countsLine(SessionCounts(), bundle: english.bundle, locale: english.locale) == "0 tool calls")
    #expect(countsLine(SessionCounts(calls: 1), bundle: english.bundle, locale: english.locale) == "1 tool call")
    #expect(countsLine(SessionCounts(calls: 8, edits: 2, added: 42, removed: 8, tests: 1, errors: 2), bundle: english.bundle, locale: english.locale) == "8 tool calls · 2 edits +42 −8 · 1 test run · 2 errors")
    #expect(countsLine(SessionCounts(calls: 3, edits: 1, added: 0, removed: 0), bundle: english.bundle, locale: english.locale) == "3 tool calls · 1 edit +0 −0")
    #expect(countsLine(SessionCounts(calls: 2, tests: 2), bundle: english.bundle, locale: english.locale) == "2 tool calls · 2 test runs")
    #expect(countsLine(SessionCounts(calls: 2, errors: 1), bundle: english.bundle, locale: english.locale) == "2 tool calls · 1 error")
}

@Test func theCountsComeFromTheEventsAJoinedCallIsOneCallAndAnErrorIsAnEventOrAFailedCall() {
    let events = call(1, "a", "Read") + call(3, "b", "Edit", diff: [(" ", "x"), ("-", "old"), ("+", "new"), ("+", "newer")])
        + call(5, "c", "Bash", arg: "pnpm test", status: "err") + [ExecEvent(id: 7, at: 7, kind: "error"), ExecEvent(id: 8, at: 8, kind: "say")]
    #expect(sessionCounts(events) == SessionCounts(calls: 3, edits: 1, added: 2, removed: 1, tests: 1, errors: 2))
    #expect(sessionCounts([]) == SessionCounts())
}

@Test func aCallStillRunningCountsOnceAndAnEventWithNoCallIdIsACallOfItsOwn() {
    let running = ExecEvent(id: 1, at: 1, kind: "tool_start", callId: "a", tool: "Read")
    let loose = ExecEvent(id: 2, at: 2, kind: "tool_start", tool: "Grep")
    #expect(sessionCounts([running, loose]).calls == 2)
}

// MARK: the list

@Test func aRunningSessionIsOpenAndWearsTheRingAndTheFinishedOnesAboveAreFolded() {
    let list = sessionList(reply(
        session("c", "fix", round: 2, status: "running", at: 90_000),
        session("b", "review", round: 2, status: "finished", harness: "codex", at: 60_000, until: 85_000),
        session("a", "ship", status: "finished", at: 1000, until: 39_000)
    ), time: TimeFormat(hours: .h24, timeZone: TimeZone(identifier: "UTC")!), bundle: english.bundle, locale: english.locale)
    // oldest first, the running one at the bottom
    #expect(list.sections.map(\.id) == ["a", "b", "c"])
    #expect(list.sections.map(\.state) == [.done, .done, .running])
    #expect(list.sections.map(\.openByDefault) == [false, false, true])
    #expect(list.sections.map(\.agent) == ["Claude", "Codex", "Claude"])
    #expect(list.sections.map(\.initial) == ["C", "X", "C"])
    #expect(list.sections.map(\.role) == ["Builder", "Reviewer", "Fixer"])
    #expect(list.sections.map(\.place) == ["Ship", "Round 2", "Round 2"])
    #expect(list.sections.map(\.timeLabel) == ["38s", "25s", "since 00:01"])
}

@Test func aFailedSessionSaysItsKindAndDetailAndOneWithNoFailureSaysNothing() {
    let killed = SessionFailure(kind: "killed", detail: "SIGKILL", exitCode: nil, signal: "SIGKILL", hostFreeMemMb: 812, hostLoad: 6.4)
    #expect(sessionList(reply(failed(killed)), bundle: english.bundle, locale: english.locale).sections[0].failure == "killed: SIGKILL")
    #expect(sessionList(reply(failed(SessionFailure(kind: "unknown", detail: "", exitCode: 1))), bundle: english.bundle, locale: english.locale).sections[0].failure == "unknown")
    // the same session with no failure, as an engine from before sends it, is the section it always was
    let plain = sessionList(reply(failed(nil)), bundle: english.bundle, locale: english.locale).sections[0]
    #expect(plain.failure == nil)
    var withFailure = sessionList(reply(failed(killed)), bundle: english.bundle, locale: english.locale).sections[0]
    withFailure.failure = nil
    #expect(withFailure == plain)
    #expect(sessionList(reply(session("ok", "ship", status: "finished")), bundle: english.bundle, locale: english.locale).sections[0].failure == nil)
}

private func many(_ n: Int, stopped: Set<Int> = []) -> SessionsReply {
    SessionsReply(sessions: (0..<n).map { session("s\($0)", "fix", round: $0, status: stopped.contains($0) ? "failed" : "finished") })
}

@Test(arguments: [0, 1, 5, 12])
func everySessionIsShownOldestFirstAndOnlyTheNewestIsOpen(total: Int) {
    let list = sessionList(many(total, stopped: [3, 7]), bundle: english.bundle, locale: english.locale)
    #expect(list.sections.map(\.id) == (0..<total).reversed().map { "s\($0)" })
    #expect(list.sections.map(\.openByDefault) == (0..<total).map { $0 == total - 1 })
}

// MARK: folding

// MARK: what the poller is asked for

@Test func theOpenRunningSessionIsFollowedAndTheOthersCountedOnce() {
    let ref = EpicRef(repo: "acme/web", issue: 12)
    var data = EpicData()
    data.sessions = reply(session("c", "fix", status: "running"), session("b", "review", status: "finished"), session("a", "ship", status: "failed"))
    var folds = SessionFolds()
    let focus = epicFocus(ref, running: true, data: data, folds: folds, filesShown: true)
    #expect(focus.transcript == "c" && focus.counting == ["b", "a"])

    // folded: not followed
    folds.toggle(sessionList(data.sessions, bundle: english.bundle, locale: english.locale).sections.last!)
    #expect(epicFocus(ref, running: true, data: data, folds: folds, filesShown: true).transcript == nil)
    #expect(epicFocus(ref, running: true, data: nil, folds: folds, filesShown: true) == EpicFocus(epic: ref, epicRunning: true, filesTabVisible: true))
}

@Test func theFilesAreAskedUntilTheyAnsweredAndAfterThatOnlyWhileTheTabIsOnScreen() {
    let ref = EpicRef(repo: "acme/web", issue: 12)
    let folds = SessionFolds()
    var data = EpicData()
    // nothing read yet: asked, for the tab's count, though the tab is not open
    #expect(epicFocus(ref, running: true, data: nil, folds: folds, filesShown: false).filesTabVisible)
    #expect(epicFocus(ref, running: true, data: data, folds: folds, filesShown: false).filesTabVisible)
    // answered without totals (an epic with no worktree yet): still asked, its count is not known
    data.files = FilesReply(sections: [], total: nil, truncated: false)
    #expect(epicFocus(ref, running: true, data: data, folds: folds, filesShown: false).filesTabVisible)
    // answered: no more while the tab is hidden, and at once when it opens
    data.files = FilesReply(sections: [], total: .init(files: 0, added: 0, removed: 0), truncated: false)
    #expect(epicFocus(ref, running: true, data: data, folds: folds, filesShown: false).filesTabVisible == false)
    #expect(epicFocus(ref, running: true, data: data, folds: folds, filesShown: true).filesTabVisible)
}

// MARK: loading and lazy bodies

// MARK: the result card

@Test func theResultRowOpensOnlyWhenThereIsEvidenceAndSaysSo() {
    let stop = resultCard(SessionResult(outcome: "needs_human", summary: "s", verification: nil, reason: "Which?"), bundle: english.bundle, locale: english.locale)!
    #expect(stop.hasDetails == false)
    #expect(resultAccessibilityLabel(stop, open: false, bundle: english.bundle, locale: english.locale) == "Needs a human")
    let done = resultCard(SessionResult(outcome: "completed", summary: "s", verification: .init(ci: "passed", evidence: "e"), reason: nil), bundle: english.bundle, locale: english.locale)!
    #expect(resultAccessibilityLabel(done, open: false, bundle: english.bundle, locale: english.locale) == "Completed, CI passed, closed")
    #expect(resultAccessibilityLabel(done, open: true, bundle: english.bundle, locale: english.locale) == "Completed, CI passed, open")
    let list = sessionList(reply(session("a", "ship", status: "finished", until: 5)), bundle: english.bundle, locale: english.locale)
    var folds = SessionFolds()
    #expect(folds.isResultOpen(list.sections[0]) == false)
    folds.toggleResult(list.sections[0])
    #expect(folds.isResultOpen(list.sections[0]))
}

@Test func noResultMeansNoCard() {
    #expect(resultCard(nil, bundle: english.bundle, locale: english.locale) == nil)
    let list = sessionList(reply(session("a", "ship", status: "finished", until: 5)), bundle: english.bundle, locale: english.locale)
    #expect(list.sections[0].result == nil)
}

@Test func onlyWebAddressesInTheTextBecomeLinks() {
    let text = linkedText("Review at https://github.com/acme/web/pull/1#r. See also ftp://host/file and mailto:a@b.co.")
    let links = text.runs.compactMap(\.link)
    #expect(links == [URL(string: "https://github.com/acme/web/pull/1#r")!])
    #expect(String(text.characters) == "Review at https://github.com/acme/web/pull/1#r. See also ftp://host/file and mailto:a@b.co.")
}

@Test func anAgentsMessageShowsItsMarkdown() {
    let blocks = markdownBlocks("**no blockers**, see `a.ts`.\n\n\n- one\n  - two\n## Next\nhttps://github.com/acme/web/pull/1 and [x](javascript:alert(1)) and [ok](https://a.co)\n")
    func text(_ block: MarkdownBlock) -> String {
        switch block {
        case .line(let line), .bullet(_, let line), .heading(_, let line): String(line.characters)
        case .code(_, _, let code, _): code
        case .gap: "·"
        case .table: "table"
        case .numbered: "numbered"
        case .quote: "quote"
        case .rule: "rule"
        default: "other"
        }
    }
    #expect(blocks.map(text) == ["no blockers, see a.ts.", "·", "one", "two", "Next", "https://github.com/acme/web/pull/1 and x and ok"])
    guard case .line(let first) = blocks[0], case .bullet(let level, _) = blocks[3], case .line(let last) = blocks[5] else {
        Issue.record("the blocks are not a line, a gap, bullets and a last line")
        return
    }
    #expect(level == 1)
    #expect(first.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized && String(first.characters[$0.range]) == "no blockers" })
    #expect(first.runs.contains { $0.inlinePresentationIntent == .code && String(first.characters[$0.range]) == "a.ts" })
    #expect(last.runs.compactMap(\.link) == [URL(string: "https://github.com/acme/web/pull/1")!, URL(string: "https://a.co")!])
}

// MARK: the flow of a session's rows

private func timed(_ id: Int, _ tool: String, arg: String = "x", ms: Int = 100, status: String = "ok", ended: Bool = true) -> [ExecEvent] {
    let callId = "c\(id)"
    let start = ExecEvent(id: id, at: id, kind: "tool_start", callId: callId, tool: tool, arg: arg)
    return ended ? [start, ExecEvent(id: id + 1, at: id, kind: "tool_end", callId: callId, tool: tool, status: status, durationMs: ms)] : [start]
}

private func say(_ id: Int) -> [ExecEvent] { [ExecEvent(id: id, at: id, kind: "say", text: "hi")] }

/// The shape of a section's rows: `i` a message or a note, `g3` a run of three calls, `k` a skill.
private func shape(_ events: [ExecEvent], status: String = "running") -> [String] {
    let sessions = reply(session("x", "ship", status: status))
    guard case .items(let flow) = sessionList(sessions, transcripts: ["x": transcript(events)], bundle: english.bundle, locale: english.locale).sections[0].body else { return ["tail"] }
    return flow.map {
        switch $0 {
        case .tools(_, let group, _): "g\(group.calls.count)"
        case .skill: "k"
        default: "i"
        }
    }
}

private func lastRun(_ events: [ExecEvent], status: String = "running") -> (id: Int, group: ToolGroup, live: Bool)? {
    let sessions = reply(session("x", "ship", status: status))
    guard case .items(let flow) = sessionList(sessions, transcripts: ["x": transcript(events)], bundle: english.bundle, locale: english.locale).sections[0].body else { return nil }
    for item in flow.reversed() { if case .tools(let id, let group, let live) = item { return (id, group, live) } }
    return nil
}


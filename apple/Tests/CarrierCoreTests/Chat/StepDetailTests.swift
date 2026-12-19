import Foundation
import Testing
@testable import CarrierCore

// A step's whole text on the phone (docs/specs/iphone-app.md, story 15): the document the view draws (numbers, the diff's two sides, the server's cut), the title it gets, and the find in it (`findInLines`, `StepFinder`).

private func call(_ tool: String, arg: String, output: [String], status: String = "ok") throws -> ToolCall {
    let events = [
        ChatEvent(id: 1, at: 1_000, kind: "tool_start", callId: "c1", tool: tool, arg: arg),
        ChatEvent(id: 2, at: 15_000, kind: "tool_end", callId: "c1", tool: tool, output: output, status: status),
    ]
    for case .tools(_, let group) in chatFeed(events, working: false) { return try #require(group.calls.first) }
    throw CancellationError()
}

private func lines(_ texts: [String]) -> [StepLine] { StepDocument.output(texts).lines }

// MARK: the document

@Test func anOutputIsNumberedFromOneAndItsTabsAreSpaces() {
    let document = StepDocument.output(["first", "\tindented", "", "a\tb"])
    #expect(document.lines.map(\.new) == [1, 2, 3, 4])
    #expect(document.lines.allSatisfy { $0.old == nil && $0.kind == .plain })
    #expect(document.lines[1].text == "    indented" && document.lines[3].text == "a   b")
    #expect(document.digits == 1 && document.isDiff == false && document.isCut == false)
}

@Test func theDigitsAreThoseOfTheLargestNumberAndTheColumnsThoseOfTheWidestLine() {
    let document = StepDocument.output((1...12_345).map { $0 == 700 ? String(repeating: "x", count: 900) : "short" })
    #expect(document.digits == 5)
    #expect(document.columns == 900)
}

@Test func aWideCharacterTakesTwoColumnsAndAMarkNone() {
    #expect(StepDocument.columns(of: "abc") == 3)
    #expect(StepDocument.columns(of: "日本") == 4)
    #expect(StepDocument.columns(of: "e\u{301}") == 1)
    #expect(StepDocument.columns(of: "🎉") == 2)
    #expect(StepDocument.columns(of: "") == 0)
}

@Test func theDiffsNumbersComeFromTheHunkHeaders() {
    let rows = [
        DiffRow(sign: .hunk, text: "--- a/x.swift"), DiffRow(sign: .hunk, text: "+++ b/x.swift"),
        DiffRow(sign: .hunk, text: "@@ -12,5 +20,6 @@ struct X"),
        DiffRow(sign: .context, text: " keep"), DiffRow(sign: .removed, text: "old one"), DiffRow(sign: .removed, text: "old two"),
        DiffRow(sign: .added, text: "new one"), DiffRow(sign: .added, text: "new two"), DiffRow(sign: .added, text: "new three"),
        DiffRow(sign: .context, text: " tail"),
        DiffRow(sign: .hunk, text: "@@ -100 +200 @@"),
        DiffRow(sign: .added, text: "far"),
    ]
    let document = StepDocument.diff(rows)
    #expect(document.isDiff)
    #expect(document.lines.map(\.kind) == [.meta, .meta, .hunk, .plain, .removed, .removed, .added, .added, .added, .plain, .hunk, .added])
    #expect(document.lines.map(\.old) == [nil, nil, nil, 12, 13, 14, nil, nil, nil, 15, nil, nil])
    #expect(document.lines.map(\.new) == [nil, nil, nil, 20, nil, nil, 21, 22, 23, 24, nil, 200])
    // a line of context loses the space git puts where the sign is
    #expect(document.lines[3].text == "keep" && document.lines[4].text == "old one")
    #expect(document.digits == 3)
}

@Test func aDiffWithNoHeaderCountsFromOneAndANoNewlineNoteIsNoLine() {
    let document = StepDocument.diff([
        DiffRow(sign: .added, text: "a"), DiffRow(sign: .added, text: "b"), DiffRow(sign: .context, text: "\\ No newline at end of file"), DiffRow(sign: .removed, text: "c"),
    ])
    #expect(document.lines.map(\.new) == [1, 2, nil, nil])
    #expect(document.lines.map(\.old) == [nil, nil, nil, 1])
    #expect(document.lines[2].kind == .meta)
}

@Test func aHunkHeaderTellsWhereBothSidesBegin() {
    #expect(StepDocument.hunkStart("@@ -12,8 +12,22 @@ struct FoldCard")?.old == 12)
    #expect(StepDocument.hunkStart("@@ -12,8 +30,22 @@")?.new == 30)
    #expect(StepDocument.hunkStart("@@ -1 +1 @@")?.new == 1)
    #expect(StepDocument.hunkStart("@@ -0,0 +1,3 @@")?.old == 0)
    #expect(StepDocument.hunkStart("--- a/x") == nil && StepDocument.hunkStart("@@ nonsense @@") == nil && StepDocument.hunkStart("") == nil)
}

@Test func anOutputTheServerCutSaysWhereAndAnOrdinaryEllipsisIsNoCut() {
    // what the server keeps of a long output: 2,046 characters, a line with "…", and 2,046 characters
    let log = (1...400).map { "[\($0)] compiled src/part-\($0).ts in \($0 % 90) ms" }.joined(separator: "\n")
    let kept = (String(log.prefix(2_046)) + "\n…\n" + String(log.suffix(2_046))).components(separatedBy: "\n")
    let gap = StepDocument.hostCut(in: kept)
    #expect(gap != nil && kept[gap!] == "…")
    let document = StepDocument.output(kept, cutAt: gap)
    #expect(document.isCut && document.lines[gap!].kind == .gap && document.lines[gap!].new == nil)
    #expect(document.lines[gap! + 1].new == gap! + 2)
    // a short output with such a line, a text with two of them, and one at its edge are the program's own
    #expect(StepDocument.hostCut(in: ["a", "…", "b"]) == nil)
    #expect(StepDocument.hostCut(in: ["…", "x"]) == nil)
    #expect(StepDocument.hostCut(in: kept + ["…"]) == nil)
}

@Test func theCallsOwnOutputIsWhatMakesItsDocument() throws {
    let shell = try call("Bash", arg: "swift build", output: ["one", "two"], status: "err")
    let output = StepDocument(shell)
    #expect(output.lines.count == 2 && output.isDiff == false)
    let edit = try call("Edit", arg: "src/a.swift", output: ["--- a/src/a.swift", "+++ b/src/a.swift", "@@ -1,2 +1,2 @@", " same", "-old", "+new"])
    #expect(StepDocument(edit).isDiff && StepDocument(edit).lines.count == 6)
}

// MARK: the title

@Test func theTitleIsTheCommandOrTheFileAndTheSubtitleHowItEnded() throws {
    let en = Locale(identifier: "en")
    let shell = try call("Bash", arg: "swift   build\n  --product Carrier", output: (1...29).map { "line \($0)" }, status: "err")
    let header = StepHeader(shell, document: StepDocument(shell), locale: en)
    #expect(header.title == "swift build" && header.failed)
    #expect(header.subtitle == "failed · 29 lines · 14 s")
    let edit = try call("Edit", arg: "apple/Sources/CarrierUI/Cards/FoldCard.swift", output: ["@@ -1,2 +1,2 @@", " same", "-old", "+new", "+newer"])
    let change = StepHeader(edit, document: StepDocument(edit), locale: en)
    #expect(change.title == "FoldCard.swift")
    #expect(change.subtitle == "+2 −1 · apple/Sources/CarrierUI/Cards")
    let read = try call("Read", arg: "src/login/session.ts", output: ["a"])
    #expect(StepHeader(read, document: StepDocument(read), locale: en).title == "session.ts")
}

// MARK: the find

@Test func theFindIgnoresCaseAndAccentsAndCountsEveryMatchOfALine() throws {
    let found = try #require(findInLines("cafe", in: lines(["Un CAFÉ y un café", "nada", "cafe cafe cafe"])))
    #expect(found.map(\.line) == [0, 0, 2, 2, 2])
    #expect(found.map(\.start) == [3, 13, 0, 5, 10])
    #expect(found.allSatisfy { $0.length == 4 })
    // the other way: an accent in the query matches the plain letter
    #expect(try #require(findInLines("É", in: lines(["e", "E", "é"]))).count == 3)
}

@Test func theFindMatchesDoNotOverlapAndCountInUTF16() throws {
    #expect(try #require(findInLines("aa", in: lines(["aaaaa"]))).map(\.start) == [0, 2])
    // an emoji is two units before the match
    #expect(try #require(findInLines("x", in: lines(["🎉x"]))).first?.start == 2)
}

@Test func theFindOfNothingAnEmptyTextAndAWordThatIsNotThereFindNothing() throws {
    #expect(try #require(findInLines("", in: lines(["abc"]))).isEmpty)
    #expect(try #require(findInLines("abc", in: [])).isEmpty)
    #expect(try #require(findInLines("abc", in: lines([""]))).isEmpty)
    #expect(try #require(findInLines("zzz", in: lines(["abc", "def"]))).isEmpty)
}

@Test func theFindStopsAtTheLimitAndSkipsTheLineOfTheCut() throws {
    #expect(try #require(findInLines("e", in: lines([String(repeating: "e ", count: 50)]), limit: 7)).count == 7)
    var text = lines(["one", "two"])
    text.insert(StepLine(text: "…", kind: .gap, old: nil, new: nil), at: 1)
    #expect(try #require(findInLines("…", in: text)).isEmpty)
}

@Test func aFindThatWasCancelledAnswersNil() {
    #expect(findInLines("a", in: lines(Array(repeating: "a", count: 2_000)), isCancelled: { true }) == nil)
}

@Test func theFirstMatchAtOrAfterALineGoesRoundToTheFirst() {
    let matches = [LineMatch(line: 2, start: 0, length: 1), LineMatch(line: 2, start: 4, length: 1), LineMatch(line: 9, start: 0, length: 1)]
    #expect(firstMatch(atOrAfter: 0, in: matches) == 0)
    #expect(firstMatch(atOrAfter: 3, in: matches) == 2)
    #expect(firstMatch(atOrAfter: 10, in: matches) == 0)
    #expect(firstMatch(atOrAfter: 5, in: []) == 0)
}

@MainActor private func settle(_ finder: StepFinder) async {
    for _ in 0..<500 where finder.searching { try? await Task.sleep(for: .milliseconds(10)) }
}

@MainActor @Test func theFinderCountsMovesRoundTheEndsAndSaysNothingUntilItIsDone() async {
    let finder = StepFinder()
    finder.use(lines(["one two", "two three", "two"]))
    let en = Locale(identifier: "en")
    #expect(finder.countText(locale: en) == "")
    finder.query = "TWO"
    #expect(finder.searching && finder.countText(locale: en) == "")
    await settle(finder)
    #expect(finder.matches.count == 3 && finder.current == 0 && finder.countText(locale: en) == "1 of 3")
    finder.step(1)
    finder.step(1)
    #expect(finder.current == 2 && finder.currentMatch?.line == 2)
    finder.step(1)
    #expect(finder.current == 0)
    finder.step(-1)
    #expect(finder.current == 2 && finder.countText(locale: en) == "3 of 3")
    finder.query = "zzz"
    await settle(finder)
    #expect(finder.matches.isEmpty && finder.countText(locale: en) == "No results" && finder.currentMatch == nil)
    finder.step(1)
    #expect(finder.current == 0)
    finder.close()
    #expect(finder.query.isEmpty && finder.countText(locale: en) == "")
}

@MainActor @Test func theNextKeyCancelsTheSearchBeforeAndOnlyItsMatchesCome() async {
    let finder = StepFinder()
    finder.use(lines((0..<20_000).map { $0 % 2 == 0 ? "alpha \($0)" : "beta \($0)" }))
    finder.query = "alpha"
    finder.query = "beta"
    await settle(finder)
    #expect(finder.matches.count == 10_000)
    #expect(finder.matches.allSatisfy { $0.line % 2 == 1 })
}

@MainActor @Test func aTextThatGrewIsSearchedAgainWithoutLeavingTheMatchTheyWereOn() async {
    let finder = StepFinder()
    finder.use(lines(["x", "x"]))
    finder.query = "x"
    await settle(finder)
    finder.step(1)
    let moves = finder.moves
    finder.use(lines(["x", "x", "x"]))
    await settle(finder)
    #expect(finder.matches.count == 3 && finder.current == 1)
    // growing is not the person asking: the view is not told to go anywhere
    #expect(finder.moves == moves)
}

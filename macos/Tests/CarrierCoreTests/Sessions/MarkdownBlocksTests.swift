@testable import CarrierCore
import Foundation
import Testing

/// A block as a word and its text, to say what a message was read as.
private func shape(_ block: MarkdownBlock) -> String {
    func text(_ value: AttributedString) -> String { String(value.characters) }
    func all(_ blocks: [MarkdownBlock]) -> String { blocks.map(shape).joined(separator: ", ") }
    return switch block {
    case .line(let line): "line \(text(line))"
    case .heading(let level, let line): "h\(level) \(text(line))"
    case .bullet(let level, let line): "bullet\(level) \(text(line))"
    case .task(let level, let done, let line): "task\(level) \(done ? "x" : "o") \(text(line))"
    case .numbered(let level, let number, let line): "num\(level) \(number) \(text(line))"
    case .code(let language, _, let code, let level): "code\(level) \(language ?? "-") \(code)"
    case .gap: "gap"
    case .quote(let inside): "quote [\(all(inside))]"
    case .alert(let alert, let inside): "\(alert) [\(all(inside))]"
    case .details(let summary, let inside): "details \(text(summary)) [\(all(inside))]"
    case .math(let formula): "math \(formula)"
    case .mermaid(let source, let level): "mermaid\(level) \(source)"
    case .footnote(let number, let line): "note\(number) \(text(line))"
    case .rule: "rule"
    case .table(let table): "table \(table.header.count)x\(table.rows.count)"
    }
}

private func read(_ markdown: String) -> [String] { markdownBlocks(markdown).map(shape) }

@Test func headingsListsBoxesAndWhatGoesOnUnderAnItem() {
    #expect(read("# One\n### Three\n#tag") == ["h1 One", "h3 Three", "line #tag"])
    #expect(read("+ a\n  and on\n  - b\n- [ ] c\n- [X] d\n1. [ ] e") == ["bullet0 a\nand on", "bullet1 b", "task0 o c", "task0 x d", "task0 o e"])
    #expect(read("- step\n  ```sh\n  pnpm test\n  ```") == ["bullet0 step", "code1 sh pnpm test"])
}

@Test func codeInAnyOfItsFencesOrByItsIndentation() {
    #expect(read("~~~js\nlet a\n~~~") == ["code0 js let a"])
    #expect(read("````md\n```js\nx\n```\n````") == ["code0 md ```js\nx\n```"])
    #expect(read("text\n\n    let a = 1") == ["line text", "gap", "code0 - let a = 1"])
}

@Test func quotesAreReadAsBlocksAndAnAlertSaysWhichItIs() {
    #expect(read("> - a\n> ```\n> x\n> ```\n>> deeper") == ["quote [bullet0 a, code0 - x, quote [line deeper]]"])
    #expect(read("> [!WARNING]\n> careful") == ["warning [line careful]"])
    // the agent writes the text: a very deep quote is read to a point and left as words
    #expect(markdownBlocks(String(repeating: ">", count: 5_000) + " x").count == 1)
}

@Test func tablesWithoutTheFirstPipeDetailsAndFormulas() {
    #expect(read("a | b\n--|--\n1 | 2") == ["table 2x1"])
    #expect(read("<details><summary>More</summary>\n\n- a\n</details>\nafter") == ["details More [bullet0 a]", "line after"])
    #expect(read("<details><summary>S</summary>c</details>") == ["details S [line c]"])
    #expect(read("$$\n\\sum_{i=1}^{n} x_i = \\frac{a}{2}\n$$") == ["math ∑ᵢ₌₁ⁿ xᵢ = a/2"])
    #expect(read("so $x^2 \\le \\pi$ holds") == ["line so x² ≤ π holds"])
    // a price, a variable of the shell and a formula inside code stay as written
    #expect(read("$5 and $10, $HOME/$USER, `$x^2$`") == ["line $5 and $10, $HOME/$USER, $x^2$"])
}

@Test func whatIsInsideALine() {
    #expect(read("a[^n] and [site][r] :rocket: :nope:\n\n[^n]: said\n[r]: https://example.com") == ["line a¹ and site 🚀 :nope:", "rule", "note1 said"])
    #expect(read("one<br>two \\\n`<br>`") == ["line one\ntwo ", "line <br>"])
    guard case .line(let keys) = markdownBlocks("press <kbd>⌘</kbd>")[0] else { Issue.record("expected a line"); return }
    #expect(keys.runs.filter { $0[KeyboardAttribute.self] == true }.map { String(keys[$0.range].characters) } == ["⌘"])
}

@Test func aLinkWhoseWordsLookLikeAnAddressOpensItsOwn() {
    guard case .line(let line) = markdownBlocks("[github.com](https://example.com/real)")[0] else { Issue.record("expected a line"); return }
    #expect(line.runs.compactMap(\.link) == [URL(string: "https://example.com/real")!])
}

@Test func anImageIsALinkToOpenAndAFileLinkIsItsNameAsCode() {
    guard case .line(let line) = markdownBlocks("![shot](https://example.com/a.png) [a.ts](src/a.ts) [bad](javascript:alert(1)) ![x](file:///etc/hosts)")[0] else { Issue.record("expected a line"); return }
    #expect(String(line.characters) == "🖼 shot · example.com a.ts bad 🖼 x")
    #expect(Set(line.runs.compactMap(\.link)) == [URL(string: "https://example.com/a.png")!])
    #expect(line.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true && String(line[$0.range].characters) == "a.ts" })
}

@Test func aMermaidFenceIsADiagramOnceItCloses() {
    #expect(read("```mermaid\ngraph TD\n```") == ["mermaid0 graph TD"])
    #expect(read("~~~Mermaid\ngraph TD\n~~~") == ["mermaid0 graph TD"])
    #expect(read("```mermaid\ngraph TD") == ["code0 mermaid graph TD"])
}

@Test func onlyABlockWithNoLanguageThatDrawsWithCharactersIsADrawing() {
    #expect(isTextDrawing(language: nil, code: "┌───┐\n│ a │\n└───┘"))
    #expect(isTextDrawing(language: "text", code: "+---+\n| a |\n+---+"))
    #expect(isTextDrawing(language: nil, code: "a long line of plain output") == false)
    #expect(isTextDrawing(language: "swift", code: "// ─── Section ───") == false)
}

@Test func aMessageThatEndedIsParsedOnceWhateverTimesItIsRead() {
    let memory = MarkdownMemory(capacity: 4)
    let first = memory.blocks(of: "**a** and `b`\n\n| x |\n|---|\n| y |", ended: true)
    for _ in 0..<10 { #expect(memory.blocks(of: "**a** and `b`\n\n| x |\n|---|\n| y |", ended: true) == first) }
    #expect(memory.parses == 1)
    #expect(first == markdownBlocks("**a** and `b`\n\n| x |\n|---|\n| y |"))
}

@Test func aMessageBeingWrittenAndAMessageThatChangedAreParsedAgain() {
    let memory = MarkdownMemory(capacity: 4)
    for _ in 0..<3 { _ = memory.blocks(of: "streaming", ended: false) }
    #expect(memory.parses == 3)
    _ = memory.blocks(of: "streaming", ended: true)
    _ = memory.blocks(of: "streaming", ended: true)
    #expect(memory.parses == 4)
    _ = memory.blocks(of: "streaming more", ended: true)
    #expect(memory.parses == 5)
}

@Test func theMemoryIsBoundedAndDropsTheLeastRecentlyUsed() {
    let memory = MarkdownMemory(capacity: 2)
    _ = memory.blocks(of: "a", ended: true)
    _ = memory.blocks(of: "b", ended: true)
    _ = memory.blocks(of: "a", ended: true) // a is the newest now
    _ = memory.blocks(of: "c", ended: true) // b goes
    #expect(memory.parses == 3)
    _ = memory.blocks(of: "a", ended: true)
    #expect(memory.parses == 3)
    _ = memory.blocks(of: "b", ended: true)
    #expect(memory.parses == 4)
    for n in 0..<50 { _ = memory.blocks(of: "m\(n)", ended: true) }
    _ = memory.blocks(of: "m49", ended: true)
    _ = memory.blocks(of: "m48", ended: true)
    #expect(memory.parses == 54)
}

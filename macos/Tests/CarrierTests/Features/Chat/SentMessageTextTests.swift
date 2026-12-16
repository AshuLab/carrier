import AppKit
import CarrierCore
import Testing
@testable import Carrier

@MainActor private let style = MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: false)

@MainActor @Test func aCopyOfASentMessageHasTheCommandsNameAndTheCode() {
    let compact = ChatCommand(id: "compact", name: "compact", description: "Free up context", kind: .command)
    let view = MarkdownTextView.make()
    view.show(SentMessageText.attributed("/compact run `ls`", commands: [compact], style: style))
    view.selectAll(nil)
    #expect(view.selectedWords == "/compact run ls")
}

@MainActor @Test func aSentBubbleIsAsWideAsItsTextAndNoMoreThanWhatIsOffered() {
    let view = MarkdownTextView.make()
    view.show(SentMessageText.attributed("hola", commands: [], style: style))
    let natural = view.fitting(width: nil).width
    #expect(natural < 100)
    let long = SentMessageText.attributed(String(repeating: "word ", count: 80), commands: [], style: style)
    view.show(long)
    #expect(view.fitting(width: 300).width == 300)
}

@MainActor @Test func theBackticksOfASpanShowOnlyWhileTheCaretIsInItOrTouchesIt() {
    let text = "say `hola` now"
    let view = PillTextView(frame: .zero)
    view.string = text
    let open = 4, close = 9
    func hidden(_ at: Int) -> Bool { (view.textStorage?.attribute(.foregroundColor, at: at, effectiveRange: nil) as? NSColor) == .clear }
    for (caret, shown) in [(0, false), (3, false), (4, true), (7, true), (10, true), (11, false), (14, false)] {
        view.setSelectedRange(NSRange(location: caret, length: 0))
        view.restyle()
        #expect(hidden(open) == !shown && hidden(close) == !shown, "caret at \(caret)")
        #expect(hidden(open + 1) == false)
    }
}

// MARK: pasted texts in the box

@MainActor private func box(_ text: String, commands: [ChatCommand] = []) -> PillTextView {
    let view = PillTextView(frame: .zero)
    let parent = CommandTextView(text: .constant(text), cursor: .constant(0), focus: .constant(false), placeholder: "", minLines: 1, commands: commands, onKey: { _ in false })
    view.textStorage?.setAttributedString(parent.render(text, commands: commands))
    return view
}

@MainActor @Test func aPastedBlockInTheTextIsACardAndTheTextStaysAsItWas() {
    let text = "before\n" + pastedBlock("one\ntwo") + "\nafter"
    let view = box(text)
    #expect(view.string == "before\n\u{FFFC}\nafter")
    #expect(view.plain == text)
    // the caret counts the block as the characters it is in the text
    #expect(view.plainOffset(of: view.string.utf16.count) == text.utf16.count)
    #expect(view.location(ofPlainOffset: text.utf16.count) == view.string.utf16.count)
}

@MainActor @Test func aLongPasteGoesInWhereTheCaretIsOnLinesOfItsOwn() {
    let view = PillTextView(frame: .zero)
    view.string = "before after"
    view.setSelectedRange(NSRange(location: 7, length: 0))
    let pasted = String(repeating: "x", count: pastedTextThreshold + 1)
    view.insertCard(of: pasted)
    #expect(view.plain == "before \n" + pastedBlock(pasted) + "\nafter")
    #expect(view.plainOffset(of: view.selectedRange().location) == ("before \n" + pastedBlock(pasted) + "\n").utf16.count)
}

@MainActor @Test func aWordTypedAgainstACardGetsItsOwnLineSoTheBlockStaysABlock() {
    let view = box("a\n" + pastedBlock("x") + "\nb")
    view.textStorage?.insert(NSAttributedString(string: "typed"), at: view.string.utf16.count - 1)
    view.textStorage?.insert(NSAttributedString(string: "typed"), at: 2)
    view.keepCardsOnTheirOwnLines()
    #expect(pastedBlocks(in: view.plain).map(\.text) == ["x"])
}

@MainActor @Test func aCardOpenedAndEmptiedGoesOutOfTheText() {
    let view = box("a\n" + pastedBlock("x") + "\nb")
    view.replaceCard(at: 2, with: "")
    #expect(view.plain == "a\n\nb")
    let again = box("a\n" + pastedBlock("x") + "\nb")
    again.replaceCard(at: 2, with: "changed")
    #expect(pastedBlocks(in: again.plain).map(\.text) == ["changed"])
}

@MainActor @Test func aCommandInsideAPastedBlockIsNotAPill() {
    let compact = ChatCommand(id: "compact", name: "compact", description: "Free up context", kind: .command)
    let view = box("/compact \n" + pastedBlock("run /compact now") + "\n", commands: [compact])
    #expect(view.string.filter { $0 == "\u{FFFC}" }.count == 2)
    #expect(view.plain == "/compact \n" + pastedBlock("run /compact now") + "\n")
}

// MARK: blocks of code in the box

@MainActor private func blockBox(caret: Int?) -> (PillTextView, String) {
    let text = "intro `x`\n```bash\nls `y`\n```\nafter"
    let view = box(text)
    view.setSelectedRange(NSRange(location: caret ?? 0, length: 0))
    view.restyle()
    return (view, text)
}

@MainActor @Test func theFencesAreNeverDrawnNotEvenWithTheCaretOnThem() {
    let text = "intro `x`\n```bash\nls `y`\n```\nafter"
    let block = codeBlocks(in: text)[0]
    for place in [block.opening.location + 2, block.closing.location + 1, 0] {
        let (view, _) = blockBox(caret: place)
        #expect(view.textStorage?.attribute(.blockLabel, at: block.opening.location, effectiveRange: nil) != nil)
        #expect((view.textStorage?.attribute(.foregroundColor, at: block.opening.location, effectiveRange: nil) as? NSColor) == .clear)
        #expect((view.textStorage?.attribute(.foregroundColor, at: block.closing.location, effectiveRange: nil) as? NSColor) == .clear)
    }
}

@MainActor @Test func theCrossOfABlockTakesItAwayAndKeepsItsLines() {
    let view = PillTextView(frame: .zero)
    view.string = "a\n```bash\nls\nhi\n```\nb"
    view.unwrap(codeBlocks(in: view.string)[0])
    #expect(view.plain == "a\nls\nhi\nb")
    // an empty block goes with its line
    view.string = "a\n```\n\n```\nb"
    view.unwrap(codeBlocks(in: view.string)[0])
    #expect(view.plain == "a\nb")
}

@MainActor @Test func aBlockThatEndsTheTextGetsALineAfterItForTheCaret() {
    let view = box("```\nx\n```")
    view.keepCardsOnTheirOwnLines()
    #expect(view.plain == "```\nx\n```\n")
}

@MainActor @Test func aBlockOpenedByTheThirdBacktickPutsTheCaretInItsLineAndTakesTheLookBackWhenAFenceIsDeleted() {
    let view = PillTextView(frame: .zero)
    view.string = "```"
    view.setSelectedRange(NSRange(location: 3, length: 0))
    let opened = try! #require(openedCodeBlock(in: view.plain, caret: 3))
    view.openCodeBlock(opened.insert, caretMove: opened.caretMove)
    #expect(view.plain == "```\n\n```\n" && view.selectedRange().location == 4)
    view.restyle()
    #expect(view.textStorage?.attribute(.blockFill, at: 4, effectiveRange: nil) != nil)
    // the closing fence is deleted: no block, no look
    view.textStorage?.replaceCharacters(in: NSRange(location: 5, length: 3), with: "")
    view.restyle()
    #expect(view.textStorage?.attribute(.blockFill, at: 4, effectiveRange: nil) == nil)
}

@MainActor @Test func returnInsideABlockOfCodeIsANewLineAndOutsideItIsTheSendKeys() {
    let view = PillTextView(frame: .zero)
    view.string = "a\n```\nx\n```\nb"
    for (caret, inside) in [(0, false), (2, false), (5, false), (6, true), (7, true), (8, true), (11, false), (12, false)] {
        view.setSelectedRange(NSRange(location: caret, length: 0))
        #expect(CommandTextView.Coordinator.insideCodeBlock(view) == inside, "caret at \(caret)")
    }
}

@MainActor @Test func aCommandOrPastedFenceInsideACodeBlockStaysLiteralCode() {
    let compact = ChatCommand(id: "compact", name: "compact", description: "Free up context", kind: .command)
    let nested = "````\nrun /compact now\n" + pastedBlock("inner") + "\n````\n"
    let view = box("/compact \n" + nested, commands: [compact])
    #expect(view.string.filter { $0 == "\u{FFFC}" }.count == 1)
    #expect(view.plain == "/compact \n" + nested)
}

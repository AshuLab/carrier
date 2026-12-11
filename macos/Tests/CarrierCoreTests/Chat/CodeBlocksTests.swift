import Foundation
import Testing
@testable import CarrierCore

private func slice(_ text: String, _ range: NSRange) -> String { (text as NSString).substring(with: range) }

@Test func aClosedBlockHasItsLinesItsLanguageAndItsRanges() {
    let text = "before\n```bash\nls -la\necho hi\n```\nafter"
    let blocks = codeBlocks(in: text)
    #expect(blocks.count == 1)
    let block = blocks[0]
    #expect(block.language == "bash" && block.code == "ls -la\necho hi")
    #expect(slice(text, block.range) == "```bash\nls -la\necho hi\n```")
    #expect(slice(text, block.opening) == "```bash" && slice(text, block.closing) == "```")
    #expect(slice(text, block.languageRange) == "bash" && slice(text, block.body) == "ls -la\necho hi")
}

@Test func aBlockWithNoLanguageNorLinesIsStillABlock() {
    let text = "```\n```"
    let block = codeBlocks(in: text)[0]
    #expect(block.language == nil && block.code == "" && block.body.length == 0 && block.languageRange == NSRange(location: 3, length: 0))
    let withOne = "```\n\n```"
    #expect(codeBlocks(in: withOne)[0].code == "" && codeBlocks(in: withOne)[0].body.length == 0)
}

@Test func aBlockThatIsNotClosedOrIsAPasteIsNoCodeBlock() {
    #expect(codeBlocks(in: "```swift\nlet a = 1").isEmpty)
    #expect(codeBlocks(in: pastedBlock("one\ntwo")).isEmpty)
    // a fence inside a pasted text is that text's own
    #expect(codeBlocks(in: "x\n" + pastedBlock("```swift\nlet a = 1\n```")).isEmpty)
    #expect(codeBlocks(in: "a ```swift\nb\n```").isEmpty)
}

@Test func twoBlocksAndTheTextBetweenThemComeInOrder() {
    let text = "```a\n1\n```\nmid\n```b\n2\n```"
    #expect(codeBlocks(in: text).map(\.code) == ["1", "2"])
    #expect(codeBlocks(in: text).map(\.language) == ["a", "b"])
}

@Test func theRangesCountInUTF16UnitsAfterEmoji() {
    let text = "👍\n```swift\nlet a = \"é\"\n```"
    let block = codeBlocks(in: text)[0]
    #expect(slice(text, block.range) == "```swift\nlet a = \"é\"\n```" && block.code == "let a = \"é\"")
}

@Test func theThirdBacktickOnALineOfItsOwnOpensABlockWithTheCaretInIt() {
    let text = "hello\n```"
    let typed = openedCodeBlock(in: text, caret: 9)
    #expect(typed?.insert == "\n\n```\n" && typed?.caretMove == 1)
    let opened = (text as NSString).replacingCharacters(in: NSRange(location: 9, length: 0), with: typed?.insert ?? "")
    #expect(opened == "hello\n```\n\n```\n" && codeBlocks(in: opened).count == 1)
    // with text after it, no line is added
    let middle = openedCodeBlock(in: "```\nafter", caret: 3)
    #expect(middle?.insert == "\n\n```" && middle?.caretMove == 1)
}

@Test func aFenceThatIsNotAloneOrIsAlreadyABlockOpensNothing() {
    #expect(openedCodeBlock(in: "word ```", caret: 8) == nil)
    #expect(openedCodeBlock(in: "``", caret: 2) == nil)
    #expect(openedCodeBlock(in: "```swift", caret: 8) == nil)
    #expect(openedCodeBlock(in: "```\ncode\n```", caret: 3) == nil)
}

@Test func aMessageWithCodeIsItsPiecesInOrder() {
    let text = "run this:\n```bash\nls\n```\nthen " + "\n" + pastedBlock("log")
    #expect(messageParts(text) == [.typed("run this:"), .code(language: "bash", "ls"), .typed("then"), .pasted("log")])
}

@Test func theLanguagesOnOfferStartWithPlainTextAndNameEveryKnownOne() {
    let choices = codeLanguageChoices(bundle: english.bundle, locale: english.locale)
    #expect(choices.first?.fence == "" && choices.first?.name == "Plain text")
    #expect(choices.dropFirst().allSatisfy { codeLanguage($0.fence) != nil })
}

@Test func eachLanguageHasAFileNameWhoseIconIsItsOwn() {
    #expect(codeLanguageFile(nil) == "x.txt" && codeLanguageFile("bash") == "x.sh" && codeLanguageFile("ts") == "x.ts" && codeLanguageFile("py src/a.py") == "x.py")
    // a word that is no known language is tried as an extension
    #expect(codeLanguageFile("toml") == "x.toml")
    let choices = codeLanguageChoices(bundle: english.bundle, locale: english.locale)
    #expect(choices.map(\.file).first == "x.txt" && Set(choices.map(\.file)).count == choices.count)
}

// MARK: keeping the fences

private let fenced = "intro\n```bash\nls\nhi\n```\nafter"
// intro\n = 0..5, "```bash" = 6..12, \n 13, "ls" 14..15, \n 16, "hi" 17..18, \n 19, "```" 20..22, \n 23, "after" 24..

private func allowed(_ location: Int, _ length: Int = 0, in text: String = fenced) -> Bool { editKeepsCodeBlocks(NSRange(location: location, length: length), in: text) }

@Test func theLinesOfABlockCanBeEditedAndItsFencesCannot() {
    #expect(allowed(14) && allowed(16) && allowed(17, 2) && allowed(14, 5))
    // the fences, the breaks that join them to the lines, and the places at their ends
    #expect(allowed(7, 3) == false && allowed(12) == false && allowed(13) == false && allowed(13, 1) == false)
    #expect(allowed(19, 1) == false && allowed(20) == false && allowed(21, 1) == false && allowed(23) == false && allowed(23, 1) == false)
    #expect(allowed(6) == false && allowed(14, 8) == false)
}

@Test func theTextAroundABlockStaysEditableButNotJoinedToItsFences() {
    #expect(allowed(0, 3) && allowed(5) && allowed(24) && allowed(26, 2) && allowed(24, 5))
    // the break before the opening fence is not to be taken away, nor is the one after the closing one
    #expect(allowed(5, 1) == false && allowed(4, 2) == false && allowed(23, 2) == false)
}

@Test func takingAWholeBlockAwayIsAllowedWithOrWithoutWhatSurroundsIt() {
    #expect(allowed(6, 17) && allowed(0, fenced.utf16.count) && allowed(5, 19))
}

@Test func anEmptyBlockAcceptsAnEditInItsLineOnly() {
    let empty = "```\n\n```\n"
    #expect(allowed(4, 0, in: empty) && allowed(3, 0, in: empty) == false && allowed(5, 0, in: empty) == false)
}

@Test func aCaretThatLandsOnAFenceLineGoesOnPastItAndBackTheWayItCame() {
    // moving down into the opening fence goes into the lines; moving up from the first line goes out above
    #expect(caretOutsideFences(8, from: 3, in: fenced) == 14)
    #expect(caretOutsideFences(6, from: 14, in: fenced) == 5)
    // moving down from the last line goes out after the closing fence; moving up from below goes into the lines
    #expect(caretOutsideFences(21, from: 18, in: fenced) == 24)
    #expect(caretOutsideFences(21, from: 26, in: fenced) == 19)
    // anywhere else it stays
    #expect(caretOutsideFences(15, from: 3, in: fenced) == 15 && caretOutsideFences(2, from: 3, in: fenced) == 2 && caretOutsideFences(24, from: 18, in: fenced) == 24)
    // a block at the top of the text has nothing above it: the first line is where the caret stays
    #expect(caretOutsideFences(2, from: 9, in: "```\nx\n```\n") == 4)
}

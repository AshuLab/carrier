import Foundation
import Testing

@testable import CarrierCore

private let commands = [ChatCommand(id: "review", name: "review", description: "Review a change", argumentHint: "<pr>")]

@Test func aQuoteGoesAtTheStartAndComesBackApart() {
    let sent = replyMessage(quote: "the sidebar follows\nthe same toggle", text: "and a second window?", among: commands)
    #expect(sent == "> the sidebar follows\n> the same toggle\n\nand a second window?")
    let split = splitQuote(sent)
    #expect(split.quote == "the sidebar follows\nthe same toggle" && split.rest == "and a second window?")
}

@Test func aBlankLineOfTheQuoteStaysInIt() {
    let sent = quotedMessage("one\n\ntwo", reply: "why?")
    #expect(sent == "> one\n>\n> two\n\nwhy?")
    #expect(splitQuote(sent).quote == "one\n\ntwo")
}

@Test func aMessageWithNoQuoteIsLeftAsItIs() {
    #expect(replyMessage(quote: nil, text: "hello", among: commands) == "hello")
    #expect(replyMessage(quote: "  \n ", text: "hello", among: commands) == "hello")
    #expect(splitQuote("hello > not a quote").quote == nil)
}

@Test func aCommandIsNotPushedOffTheStartOfTheMessage() {
    // the host reads a command only at the start of a message
    #expect(replyMessage(quote: "words", text: "/review 12", among: commands) == "/review 12")
    // a slash that names no command is an ordinary message
    #expect(replyMessage(quote: "words", text: "/nothing here", among: commands) == "> words\n\n/nothing here")
}

@Test func aQuoteThatHoldsCodeFencesDoesNotOpenABlockInTheMessage() {
    let sent = replyMessage(quote: "```ts\nconst a = 1\n```", text: "why const?", among: commands)
    #expect(codeBlocks(in: sent).isEmpty)
    #expect(splitQuote(sent).quote == "```ts\nconst a = 1\n```")
}

@Test func aQuoteIsCutAtAWordWhenItIsTooLong() {
    let long = String(repeating: "word ", count: 2000)
    let cut = cutQuote(long)
    #expect(cut.count <= quoteLimit + 1 && cut.hasSuffix("…") && cut.hasSuffix(" …") == false)
    #expect(quoteExcerpt(ofMessage: long).count <= quoteWholeMessageLimit + 1)
    #expect(cutQuote("short") == "short")
}

@Test func theAttachmentsOfAReplyStayAfterItsWords() {
    let files = [AttachedFile(path: "/tmp/a.png", kind: .image, size: 10)]
    let message = replyMessage(quote: "words", text: messageWithAttachments("look", files: files), among: commands)
    let split = splitQuote(message)
    #expect(split.quote == "words" && split.rest.hasPrefix("look") && split.rest.contains("Attached files:") && split.rest.contains("/tmp/a.png"))
}

@Test func aPreviewOfAReplyIsWhatWasWritten() {
    #expect(messagePreview("> a quote\n\nthe answer") == "the answer")
    #expect(messagePreview("plain") == "plain")
}

@Test func aQuoteIsFoundInWhatTheViewDrewAndInTheMarkdownTheAgentWrote() {
    let drawn = "Done: the toggle is in Settings.\u{2028}•\tthe rollback is one revert\u{2028}•\tthe queue is drained"
    let range = findQuote("the rollback is one revert", in: drawn)
    #expect(range.map { (drawn as NSString).substring(with: $0) } == "the rollback is one revert")
    // a selection that took the bullet and the tab along
    #expect(findQuote("•\tthe rollback is one revert\nthe queue", in: drawn) != nil)
    let markdown = "Done: **the toggle** is in `Settings`.\n\n- the rollback is one revert\n- the queue is drained"
    #expect(findQuote("the toggle is in Settings. the rollback", in: plainForQuote(markdown)) != nil)
    #expect(findQuote("something never said", in: drawn) == nil)
}

@Test func aQuoteCutWithAnEllipsisIsFoundByItsStart() {
    let text = String(repeating: "lorem ipsum dolor sit amet ", count: 60)
    let excerpt = quoteExcerpt(ofMessage: text)
    #expect(excerpt.hasSuffix("…") && findQuote(excerpt, in: text) != nil)
}

@Test func theSourceOfAQuoteIsTheNearestRowBeforeTheReplyThatHoldsIt() {
    let rows: [FeedRow] = [
        .agent(id: "a1", text: "the sidebar follows the toggle", inProgress: false),
        .user(id: "u2", text: "ok"),
        .agent(id: "a3", text: "the sidebar follows the toggle, and a second window too", inProgress: false),
        .user(id: "u4", text: "> the sidebar follows the toggle\n\nwhy?"),
    ]
    #expect(quoteSource(of: "the sidebar follows the toggle", before: "u4", in: rows) == "a3")
    #expect(quoteSource(of: "the sidebar follows the toggle", before: "u2", in: rows) == "a1")
    #expect(quoteSource(of: "from another session", before: "u4", in: rows) == nil)
    #expect(quoteSource(of: "the sidebar", before: "missing", in: rows) == nil)
}

@Test func aQuoteIsFoundThroughWhatTheViewDrawsAroundTheWords() {
    // a tag drawn with an arrow and a double space, lists drawn with bullets and tabs, a line break of its own
    let drawn = "PR  #1189 \u{2197}\u{FE0E}  is open and its checks are queued.\u{2028} \u{2028}What it contains:\u{2028}•\tMeasure:  the header, read from the top 10% of the picture\u{2028}•\tView: the scrim"
    let quote = "PR #1189 is open and its checks are queued.\n\nWhat it contains:\n\nMeasure: the header, read from the top 10% of the picture\nView: the scrim"
    let range = findQuote(quote, in: drawn)
    #expect(range == NSRange(location: 0, length: (drawn as NSString).length))
}

@Test func aLongQuoteThatDoesNotMatchWholeIsLitFromItsStartToItsEnd() {
    let head = String(repeating: "alpha beta gamma delta ", count: 6)
    let tail = String(repeating: "one two three four five ", count: 6)
    let text = "before. " + head + "an extra word the source lacks " + tail + "after."
    let range = findQuote(head + tail, in: text)
    let lit = range.map { (text as NSString).substring(with: $0) }
    #expect(lit?.hasPrefix("alpha beta") == true && lit?.hasSuffix("five") == true)
}

@Test func aMessageMadeOnlyOfQuoteLinesIsNotAReply() {
    #expect(splitQuote("> npm i\n> done").quote == nil)
    #expect(splitQuote("> npm i\n> done").rest == "> npm i\n> done")
}

@Test func aShortQuoteIsAWholeWordAndNotTheMiddleOfOne() {
    #expect(findQuote("use", in: "because of it") == nil)
    #expect(findQuote("use", in: "we use it") != nil)
}

@Test func aShortQuoteIsFoundAtItsLaterMatchWhenTheFirstIsInsideAWord() {
    #expect(findQuote("use", in: "because we use it").map { ("because we use it" as NSString).substring(with: $0) } == "use")
    // inside a word at its end too
    #expect(findQuote("use", in: "user") == nil)
}

@Test func theSourceOfAQuoteCanBeAnAnswerThatCameBackFromAnotherAgent() {
    let rows: [FeedRow] = [
        .handedBack(id: "h1", HandBack(ChatEvent(id: 1, at: 1000, kind: "handback", outcome: "ok", session: "s2", title: "Codex", run: true, answer: "the cache is cold on the first run"))!),
        .user(id: "u2", text: "> the cache is cold\n\nwhy?"),
    ]
    #expect(quoteSource(of: "the cache is cold", before: "u2", in: rows) == "h1")
}

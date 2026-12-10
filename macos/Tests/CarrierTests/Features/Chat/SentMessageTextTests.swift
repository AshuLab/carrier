import AppKit
import CarrierCore
import Testing
@testable import Carrier

@MainActor private let style = MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: false)

@MainActor @Test func aSentCodeSpanLosesItsBackticksAndSitsOnABox() {
    let out = SentMessageText.attributed("say `hola` now", commands: [], style: style)
    #expect(out.string.contains("`") == false)
    let hola = (out.string as NSString).range(of: "hola")
    #expect(hola.location != NSNotFound)
    #expect(out.attribute(.chipFill, at: hola.location, effectiveRange: nil) != nil)
    #expect((out.attribute(.font, at: hola.location, effectiveRange: nil) as? NSFont)?.isFixedPitch == true)
    #expect(out.attribute(.chipFill, at: 0, effectiveRange: nil) == nil)
}

@MainActor @Test func aSentMessageReadsNoMarkdownButCode() {
    let out = SentMessageText.attributed("2 * 3 * 4 and **plain** and [a](b)", commands: [], style: style)
    #expect(out.string == "2 * 3 * 4 and **plain** and [a](b)")
}

@MainActor @Test func aCommandIsAPillAndOneInsideCodeIsOnlyCode() {
    let compact = ChatCommand(id: "compact", name: "compact", description: "Free up context", kind: .command)
    let pill = SentMessageText.attributed("/compact now", commands: [compact], style: style)
    #expect(pill.attribute(.attachment, at: 0, effectiveRange: nil) is PillAttachment)
    let code = SentMessageText.attributed("try `/compact` now", commands: [compact], style: style)
    #expect(code.attribute(.attachment, at: 4, effectiveRange: nil) == nil)
    #expect(code.string.contains("/compact"))
}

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

@MainActor @Test func theMessageBoxDrawsItsCodeSpansAndTakesTheLookBackWithTheBackticks() {
    let view = PillTextView(frame: .zero)
    view.string = "say `hola` now"
    view.styleCode()
    let at = ("say `hola` now" as NSString).range(of: "hola").location
    #expect(view.textStorage?.attribute(.chipFill, at: at, effectiveRange: nil) != nil)
    #expect(view.textStorage?.attribute(.chipFill, at: 0, effectiveRange: nil) == nil)
    view.string = "say hola` now"
    view.styleCode()
    #expect(view.textStorage?.attribute(.chipFill, at: at, effectiveRange: nil) == nil)
}

@MainActor @Test func theBackticksOfASpanShowOnlyWhileTheCaretIsInItOrTouchesIt() {
    let text = "say `hola` now"
    let view = PillTextView(frame: .zero)
    view.string = text
    let open = 4, close = 9
    func hidden(_ at: Int) -> Bool { (view.textStorage?.attribute(.foregroundColor, at: at, effectiveRange: nil) as? NSColor) == .clear }
    for (caret, shown) in [(0, false), (3, false), (4, true), (7, true), (10, true), (11, false), (14, false)] {
        view.setSelectedRange(NSRange(location: caret, length: 0))
        view.styleCode()
        #expect(hidden(open) == !shown && hidden(close) == !shown, "caret at \(caret)")
        #expect(hidden(open + 1) == false)
    }
}

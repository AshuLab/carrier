import AppKit
import CarrierCore
import Testing
@testable import Carrier

/// The height a message asks for is the height its text takes: one short of it cuts the last line.
@MainActor @Test(arguments: [CGFloat(0), 4, 9]) func aMessagesTextAsksForAllItsLines(spacing: CGFloat) {
    let style = MarkdownStyle(size: 13, lineSpacing: spacing, accent: .systemBlue, dark: true)
    let view = MarkdownTextView.make()
    view.show(style.paragraphs(markdownBlocks("## Title\ntext with `code`\n- a bullet long enough to wrap onto a second line when the view is only as wide as this")))
    let size = view.fitting(width: 300)
    view.frame = NSRect(origin: .zero, size: size)
    view.layoutManager!.ensureLayout(for: view.textContainer!)
    #expect(size.height >= view.layoutManager!.usedRect(for: view.textContainer!).height)
}

@MainActor @Test func aCopyOfAMessageHasTheWordsAndNoneOfWhatIsOnlyDrawn() {
    let style = MarkdownStyle(size: 13, lineSpacing: 4, accent: .systemBlue, dark: true)
    let view = MarkdownTextView.make()
    view.show(style.paragraphs(markdownBlocks("Run `build.sh` on src/a.ts, see [docs](https://example.com)")))
    view.selectAll(nil)
    #expect(view.selectedWords == "Run build.sh on src/a.ts, see docs")
}

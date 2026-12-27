import AppKit
import CarrierCore
import SwiftUI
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

@MainActor @Test func aFileTheAgentNamesIsALinkOnlyWhenTheHostHasIt() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let key = SessionKey(host: ServerChoice.thisMacID, id: "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01")
    let links = FileLinks(hosts: { _ in client }, key: key)
    await links.ask(["README.md", "src/login/index.ts:9", "docs/", "~/notes.md", "missing.swift"])
    var style = MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: true)
    style.links = links
    struct Drawn { let url: URL; let tip: String }
    func drawn(_ text: String, in style: MarkdownStyle) -> [Drawn] {
        let out = style.paragraphs(markdownBlocks(text))
        var found: [Drawn] = []
        out.enumerateAttribute(.link, in: NSRange(location: 0, length: out.length)) { value, range, _ in
            if let url = value as? URL, fileLinkName(url) != nil { found.append(Drawn(url: url, tip: out.attribute(.toolTip, at: range.location, effectiveRange: nil) as? String ?? "")) }
        }
        return found
    }
    // a code span and a name in the running text, as written, the line after it included; one the host does not have stays as it was
    #expect(drawn("Edit `README.md` and then README.md again", in: style).map { fileLinkName($0.url) } == ["README.md", "README.md"])
    #expect(drawn("See src/login/index.ts:9 and `docs/`", in: style).map { fileLinkName($0.url) } == ["src/login/index.ts:9", "docs/"])
    #expect(drawn("Not `missing.swift` here", in: style).isEmpty)
    // the tooltip says what a click does: inside the folder it opens Files, outside it shows the file in Finder
    #expect(drawn("`README.md`", in: style).map(\.tip) == [Copy.chatFileOpenInFilesOnThisMac()])
    #expect(drawn("`~/notes.md`", in: style).map(\.tip) == [Copy.chatFileReveal()])
    // another host: a click opens Files and Finder is not mentioned, and a file outside the folder is no link
    var elsewhere = style
    elsewhere.host = "2F4C1A9E-0000-4000-8000-000000000001"
    #expect(drawn("`README.md` and `~/notes.md`", in: elsewhere).map(\.tip) == [Copy.chatFileOpenInFiles()])
    // a table's cell has no icons and the link all the same
    let marked = style.cell(try AttributedString(markdown: "`README.md`"), header: false, align: .leading)
    var linked = false
    marked.enumerateAttribute(.link, in: NSRange(location: 0, length: marked.length)) { value, _, _ in if value is URL { linked = true } }
    #expect(linked)
    // with no store nothing is a link
    #expect(drawn("Edit `README.md`", in: MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: true)).isEmpty)
}

/// A message being written changes at its end only: what it shows and how tall it is are those of the same text shown at once, and what was selected before the end stays selected.
@MainActor @Test func aTextThatGrowsIsTheSameAsTheWholeOneShownAtOnce() {
    let style = MarkdownStyle(size: 13, lineSpacing: 4, accent: .systemBlue, dark: true)
    let whole = "## Title\nfirst line with `code` in it\n- a bullet long enough to wrap onto a second line at this width, and then some\n- another **bold** one\n\nlast words"
    let grown = MarkdownTextView.make()
    grown.frame.size.width = 260
    for end in stride(from: 5, through: whole.count, by: 7) + [whole.count] {
        let text = style.paragraphs(markdownBlocks(String(whole.prefix(end))))
        grown.show(text)
        let once = MarkdownTextView.make()
        once.show(text)
        #expect(grown.textStorage!.isEqual(to: text) && grown.fitting(width: 260) == once.fitting(width: 260), "at \(end)")
        if end == 19 { grown.setSelectedRange(NSRange(location: 0, length: 3)) }
    }
    #expect(grown.selectedRange() == NSRange(location: 0, length: 3))
}

/// A button drawn over the text (a table's Copy) has the arrow, and the text around it its beam again.
@MainActor @Test func theCursorIsTheArrowOverAButtonThatLiesOnTheText() throws {
    let style = MarkdownStyle(size: 13, lineSpacing: 4, accent: .systemBlue, dark: true)
    let text = style.paragraphs(markdownBlocks("words that go on under the button and past it to the end"))
    let host = NSHostingView(rootView: MarkdownText(text: text).frame(width: 300, height: 60, alignment: .top).overlay(alignment: .topTrailing) {
        Menu { Button("Copy") {} } label: { Text("copy").frame(width: 40, height: 22) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    })
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    func textView(in view: NSView) -> MarkdownTextView? { view as? MarkdownTextView ?? view.subviews.lazy.compactMap(textView).first }
    let view = try #require(textView(in: host))
    func move(to x: CGFloat) throws {
        let point = host.convert(NSPoint(x: x, y: host.isFlipped ? 11 : 49), to: nil)
        try #require(view.bounds.contains(view.convert(point, from: nil)))
        view.mouseMoved(with: try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)))
    }
    NSCursor.iBeam.set()
    try move(to: 280)
    #expect(NSCursor.current == .arrow)
    try move(to: 40)
    #expect(NSCursor.current == .iBeam)
    // under another text (the message box over the feed) the cursor is that text's
    let box = NSTextView(frame: host.bounds)
    host.addSubview(box)
    NSCursor.crosshair.set()
    try move(to: 40)
    #expect(NSCursor.current == .crosshair)
}

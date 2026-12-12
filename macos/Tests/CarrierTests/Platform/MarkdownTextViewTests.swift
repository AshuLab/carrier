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

@MainActor @Test func aFileTheAgentNamesIsALinkOnlyWhenItIsThere() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("md-links-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try "x".write(to: folder.appendingPathComponent("a.swift"), atomically: true, encoding: .utf8)
    var style = MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: true)
    style.folder = folder.path
    func links(_ text: String, in style: MarkdownStyle) -> [URL] {
        let out = style.paragraphs(markdownBlocks(text))
        var found: [URL] = []
        out.enumerateAttribute(.link, in: NSRange(location: 0, length: out.length)) { value, _, _ in if let url = value as? URL { found.append(url) } }
        return found
    }
    // a code span and a name in the running text, relative to the folder; one that is not there and an address stay as they were
    #expect(links("Edit `a.swift` and then a.swift again", in: style).map(\.lastPathComponent) == ["a.swift", "a.swift"])
    #expect(links("Not `missing.swift` here", in: style).isEmpty)
    #expect(links("The folder `\(folder.path)/` has it", in: style).map(\.path) == [folder.standardizedFileURL.path])
    // a table's cell has no icons and the link all the same
    let marked = style.cell(try AttributedString(markdown: "`a.swift`"), header: false, align: .leading)
    var linked = false
    marked.enumerateAttribute(.link, in: NSRange(location: 0, length: marked.length)) { value, _, _ in if value is URL { linked = true } }
    #expect(linked)
    // no folder: a relative name cannot be found
    #expect(links("Edit `a.swift`", in: MarkdownStyle(size: 13, lineSpacing: 0, accent: .systemBlue, dark: true)).isEmpty)
}

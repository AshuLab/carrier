@testable import CarrierTerminal
import Foundation
import Testing

/// ⌘-click: which link is under a cell.
struct LinkTests {
    @Test func aUrlInTheTextIsFoundAtAnyOfItsColumns() throws {
        let vt = try TerminalEngine(cols: 60, rows: 3)
        vt.feed("see https://example.com/a?b=1 now")
        #expect(vt.link(atColumn: 4, row: 0)?.absoluteString == "https://example.com/a?b=1")
        #expect(vt.link(atColumn: 28, row: 0)?.absoluteString == "https://example.com/a?b=1")
        #expect(vt.link(atColumn: 1, row: 0) == nil)
        #expect(vt.link(atColumn: 31, row: 0) == nil)
    }

    @Test func anOsc8HyperlinkWinsOverTheText() throws {
        let vt = try TerminalEngine(cols: 60, rows: 3)
        vt.feed("\u{1b}]8;;https://docs.example.org/x\u{1b}\\the docs\u{1b}]8;;\u{1b}\\ end")
        #expect(vt.link(atColumn: 2, row: 0)?.absoluteString == "https://docs.example.org/x")
        #expect(vt.link(atColumn: 10, row: 0) == nil)
    }

    @Test func wideCharactersBeforeAUrlKeepTheColumnsRight() throws {
        let vt = try TerminalEngine(cols: 60, rows: 3)
        vt.feed("日本 https://example.com")
        #expect(vt.link(atColumn: 6, row: 0)?.host == "example.com")
    }

    @Test func onlyWebAndMailLinksOpenByDefault() {
        #expect(TerminalEngine.openableSchemes == ["http", "https", "mailto"])
    }
}

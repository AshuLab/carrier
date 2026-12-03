import AppKit
@testable import CarrierTerminal
import Foundation
import Testing

/// The pinned command: a long block's header held at the top while its output fills the pane.
struct PinnedCommandTests {
    private let header = RowLayout.Header(lineHeight: 8, gap: 2)

    private func span(_ top: Int, _ bottom: Int, output: Int?) -> BlockSpan {
        var block = CommandBlock(id: 0, command: "seq 1 200", startedAt: Date())
        block.finishedAt = Date()
        block.exitCode = 0
        return BlockSpan(block: block, top: top, bottom: bottom, outputTop: output)
    }

    private func find(_ spans: [BlockSpan], folded: Bool = false) -> PinnedCommand? {
        let layout = RowLayout.make(rows: 10, rowHeight: 10, paddingTop: 0, viewHeight: 100, blocks: spans, spacing: 4, header: header)
        return PinnedCommand.find(in: layout, blocks: spans, width: 300, paddingTop: 0, paddingRight: 10,
                                  headerHeight: 20, firstLineHeight: 8, isFolded: folded)
    }

    @Test func aBlockWhoseHeaderScrolledAwayIsPinned() {
        // The block began 20 rows above the viewport; its output fills all ten rows.
        let pinned = find([span(-20, 9, output: -19)])
        #expect(pinned?.block.command == "seq 1 200")
        #expect(pinned?.rect == CGRect(x: 0, y: 0, width: 300, height: 32))
        #expect(pinned?.isFolded == false)
        // The controls go on its first line, inside the right padding.
        #expect(pinned?.controls == CGRect(x: 0, y: 6, width: 290, height: 8))
    }

    @Test func aBlockWithItsHeaderInViewIsNotPinned() {
        #expect(find([span(0, 5, output: 1)]) == nil)
    }

    @Test func foldedItIsASmallTabOnTheRight() {
        let pinned = find([span(-20, 9, output: -19)], folded: true)
        #expect(pinned?.isFolded == true)
        #expect(pinned?.rect == CGRect(x: 260, y: 0, width: 30, height: 16))
        #expect(pinned?.controls == nil)
    }

    @Test func itCanBeTurnedOff() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        var configuration = TerminalConfiguration()
        configuration.blocks.pinCommand = false
        let renderer = GridRenderer(appearance: configuration.appearance)
        let spans = [span(-20, 9, output: -19)]
        let layout = RowLayout.make(rows: 10, rowHeight: 10, paddingTop: 0, viewHeight: 100, blocks: spans, spacing: 4, header: header)
        var snapshot = vt.snapshot()
        snapshot.blocks = spans
        #expect(PaneLayout.pinned(snapshot, layout: layout, configuration: configuration, renderer: renderer,
                                  width: 300, isAltScreen: false, isFolded: false) == nil)
        configuration.blocks.pinCommand = true
        #expect(PaneLayout.pinned(snapshot, layout: layout, configuration: configuration, renderer: renderer,
                                  width: 300, isAltScreen: false, isFolded: false) != nil)
        #expect(PaneLayout.pinned(snapshot, layout: layout, configuration: configuration, renderer: renderer,
                                  width: 300, isAltScreen: true, isFolded: false) == nil, "never over a full-screen program")
    }

    @Test func clickingItBringsTheBlocksStartBack() throws {
        let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
        let vt = try TerminalEngine(cols: 20, rows: 5)
        vt.feed(a + b + "seq\r\n\u{1b}]133;C;cmdline_url=seq\u{07}" + (1...30).map(String.init).joined(separator: "\r\n") + "\r\n\u{1b}]133;D;0\u{07}")
        vt.feed(a + b)
        #expect(vt.isFollowingOutput)
        let block = try #require(vt.blocks.first)
        vt.scroll(toTopOf: block)
        #expect(vt.visibleBlocks().first?.top == 0)
        #expect(vt.isFollowingOutput == false)
    }
}

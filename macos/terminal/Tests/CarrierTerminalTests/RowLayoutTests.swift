@testable import CarrierTerminal
import CoreGraphics
import Foundation
import Testing

/// Where rows and blocks go: rows 10 pt tall, blocks with 4 pt of room inside, a header line of 8 pt plus 2 pt.
struct RowLayoutTests {
    private let header = RowLayout.Header(lineHeight: 8, gap: 2)

    private func span(_ id: Int, _ top: Int, _ bottom: Int, output: Int? = nil, running: Bool = false,
                      command: String = "ls") -> BlockSpan {
        var block = CommandBlock(id: id, command: command, startedAt: Date(timeIntervalSince1970: 0))
        if running == false { block.finishedAt = Date(timeIntervalSince1970: 1); block.exitCode = 0 }
        return BlockSpan(block: block, top: top, bottom: bottom, outputTop: output)
    }

    @Test func classicBlocksGetRoomInsideAndKeepEveryRow() {
        // A block on rows 2–3, the live prompt on row 4.
        let layout = RowLayout.make(rows: 6, rowHeight: 10, paddingTop: 2, viewHeight: 200, blocks: [span(0, 2, 3)], spacing: 4)
        #expect(layout.tops == [2, 12, 26, 36, 50, 60])
        #expect(layout.heights.allSatisfy { $0 == 10 })
        let frame = layout.blocks[0]
        #expect(frame?.top == 22 && frame?.bottom == 50)
        #expect(frame?.contentTop == 26 && frame?.contentBottom == 46)
        #expect(frame?.headerLine == nil)
    }

    @Test func theCarrierHeaderStandsInForThePromptRows() {
        // Row 1 is the prompt the command was echoed on, row 2 its output.
        let layout = RowLayout.make(rows: 4, rowHeight: 10, paddingTop: 0, viewHeight: 200,
                                    blocks: [span(0, 1, 2, output: 2)], spacing: 4, header: header)
        #expect(layout.heights == [10, 0, 10, 10])
        let frame = layout.blocks[0]
        #expect(frame?.top == 10)
        #expect(frame?.headerLine == 14...22)
        #expect(frame?.commandTop == 24 && frame?.commandLines == 1)
        #expect(layout.tops[2] == 34)
        #expect(frame?.bottom == 48)
    }

    @Test func aMultiLineCommandTakesALinePerLine() {
        let layout = RowLayout.make(rows: 3, rowHeight: 10, paddingTop: 0, viewHeight: 200,
                                    blocks: [span(0, 0, 1, output: 2, command: "echo a\necho b")], spacing: 0, header: header)
        #expect(layout.blocks[0]?.commandLines == 2)
    }

    @Test func emptyPromptsCollapseOnlyWithAHeader() {
        let carrier = RowLayout.make(rows: 3, rowHeight: 10, paddingTop: 0, viewHeight: 200, blocks: [], spacing: 4,
                                     header: header, collapsed: [0, 1])
        #expect(carrier.heights == [0, 0, 10])
        let classic = RowLayout.make(rows: 3, rowHeight: 10, paddingTop: 0, viewHeight: 200, blocks: [], spacing: 4,
                                     collapsed: [0, 1])
        #expect(classic.heights == [10, 10, 10])
    }

    @Test func withTheInputAtTheBottomTheNewestBlockEndsOnTheBottomEdge() {
        // A block on rows 0–1, the live prompt (rows 2–3) hidden behind the native editor.
        let layout = RowLayout.make(rows: 4, rowHeight: 10, paddingTop: 0, viewHeight: 100,
                                    blocks: [span(0, 0, 1, output: 1)], spacing: 4, header: header,
                                    anchor: .bottom(row: 1), hiddenFrom: 2)
        #expect(layout.blocks[0]?.bottom == 100)
        #expect(layout.tops[1] == 86)
        #expect(layout.visibleRows == [1])
    }

    @Test func theNewestBlockReachesThePanesEdgeOverThePaddingAndTheHiddenPromptHasNoFrame() {
        // The bottom padding (8) is the newest block's, so its hover has no strip under it; the live prompt
        // (rows 2–3, behind the editor) draws nothing, not even a divider on the edge.
        let layout = RowLayout.make(rows: 4, rowHeight: 10, paddingTop: 8, viewHeight: 100,
                                    blocks: [span(0, 0, 1, output: 1), span(1, 2, 3)], spacing: 4, header: header,
                                    anchor: .bottom(row: 1), hiddenFrom: 2)
        #expect(layout.blocks[0]?.bottom == 100)
        #expect(layout.blocks[0]?.contentBottom == 88)
        #expect(layout.blocks[1] == nil)
        #expect(layout.block(at: CGPoint(x: 5, y: 96), in: [span(0, 0, 1, output: 1)])?.block.id == 0)
    }

    @Test func aBlockEndingOnTheRowTheNextStartsKeepsItsFrame() {
        // `printf foo` in bash: the next prompt starts on the row the output ended on.
        let layout = RowLayout.make(rows: 4, rowHeight: 10, paddingTop: 0, viewHeight: 100,
                                    blocks: [span(0, 0, 1, output: 1), span(1, 1, 2)], spacing: 4)
        #expect(layout.blocks[0] != nil)
        #expect(layout.blocks[1] != nil)
    }

    @Test func theHoverIsTheBlockBetweenItsEdges() throws {
        let block = span(0, 2, 3)
        let layout = RowLayout.make(rows: 6, rowHeight: 10, paddingTop: 2, viewHeight: 200, blocks: [block], spacing: 4)
        #expect(layout.hoverRect(of: block, width: 300, margin: 0) == CGRect(x: 0, y: 22, width: 300, height: 28))
        #expect(layout.hoverRect(of: block, width: 300, margin: 2) == CGRect(x: 2, y: 24, width: 296, height: 24))
        #expect(layout.block(at: CGPoint(x: 5, y: 22), in: [block])?.block.id == 0)
        #expect(layout.block(at: CGPoint(x: 5, y: 21), in: [block]) == nil)
        #expect(layout.block(at: CGPoint(x: 5, y: 50), in: [block]) == nil)
    }

    @Test func aBlockWhoseTopScrolledAwayContinuesFromTheTop() {
        let layout = RowLayout.make(rows: 3, rowHeight: 10, paddingTop: 0, viewHeight: 200,
                                    blocks: [span(0, -3, 1, output: -2)], spacing: 4, header: header)
        #expect(layout.tops[0] == 0 && layout.heights[0] == 10)
        #expect(layout.blocks[0]?.headerLine == nil)
        #expect(layout.blocks[0]?.top == 0)
    }

    @Test func aClickNeverLandsOnARowThatIsNotDrawn() {
        let layout = RowLayout.make(rows: 4, rowHeight: 10, paddingTop: 0, viewHeight: 200,
                                    blocks: [span(0, 1, 2, output: 2)], spacing: 4, header: header)
        #expect(layout.row(at: 16) == 2, "the header band counts as the row under it")
        #expect(layout.row(at: 500) == 3)
        #expect(layout.ungapped(CGPoint(x: 5, y: 36), paddingTop: 0) == CGPoint(x: 5, y: 22))
    }

    @Test func tinyGridsDoNotTrap() {
        let empty = RowLayout.make(rows: 0, rowHeight: 10, paddingTop: 0, viewHeight: 100,
                                   blocks: [span(0, 0, 0)], spacing: 4, header: header, anchor: .bottom(row: nil))
        #expect(empty.tops.isEmpty)
        #expect(empty.row(at: 50) == 0)
        let one = RowLayout.make(rows: 1, rowHeight: 10, paddingTop: 0, viewHeight: 100,
                                 blocks: [span(0, 0, 0)], spacing: 4, header: header, anchor: .bottom(row: 0))
        #expect(one.blocks[0]?.bottom == 100)
    }

    @Test func barColoursFollowTheThemeUntilSet() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        var configuration = TerminalConfiguration()
        vt.apply(configuration)
        #expect(vt.blockColors.failed == configuration.appearance.theme.palette[1])
        configuration.blocks.colors = BlockColors(succeeded: RGB(hex: 0x00FFAA), failed: RGB(hex: 0xFF00FF), running: RGB(hex: 0x0000FF))
        vt.apply(configuration)
        #expect(vt.blockColors.failed == RGB(hex: 0xFF00FF))
    }
}

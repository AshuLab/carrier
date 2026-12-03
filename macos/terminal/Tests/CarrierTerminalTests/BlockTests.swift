@testable import CarrierTerminal
import Testing

/// Blocks anchored to the grid, fed the same OSC 133 marks our zsh hooks send.
struct BlockTests {
    private let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
    private func c(_ command: String) -> String { "\u{1b}]133;C;cmdline_url=\(command)\u{07}" }
    private func d(_ code: Int) -> String { "\u{1b}]133;D;\(code)\u{07}" }

    /// `$ ls` printing two lines, then `$ true` printing nothing, then a live prompt.
    private func twoCommands(cols: UInt16 = 40) throws -> TerminalEngine {
        let vt = try TerminalEngine(cols: cols, rows: 10)
        vt.feed(a + "$ " + b + "ls\r\n" + c("ls") + "uno\r\ndos\r\n" + d(0))
        vt.feed(a + "$ " + b + "true\r\n" + c("true") + d(1))
        vt.feed(a + "$ " + b)
        return vt
    }

    @Test func eachBlockCoversItsPromptAndOutput() throws {
        let spans = try twoCommands().visibleBlocks()
        #expect(spans.map(\.block.command) == ["ls", "true"])
        #expect(spans.map(\.top) == [0, 3])
        #expect(spans.map(\.bottom) == [2, 3])
        #expect(spans.map(\.outputTop) == [1, nil])
        #expect(spans.map { $0.block.exitCode } == [0, 1])
    }

    @Test func copyingABlockGivesOnlyItsOutput() throws {
        let vt = try twoCommands()
        let ls = try #require(vt.blocks.first)
        #expect(vt.outputText(of: ls) == "uno\ndos")
        vt.selectOutput(of: ls)
        #expect(vt.selectedText == "uno\ndos")
    }

    @Test func aRunningBlockEndsAtTheCursor() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed(a + "$ " + b + "tail\r\n" + c("tail") + "1\r\n2\r\n")
        let span = try #require(vt.visibleBlocks().first)
        #expect(span.isRunning)
        #expect(span.top == 0)
        #expect(span.bottom == 3)
    }

    @Test func blocksScrollWithTheirRows() throws {
        let vt = try twoCommands()
        // The live prompt is on row 4 of 10: eight more lines push everything up three rows,
        // so `ls` (rows 0–2) leaves the viewport and `true` lands on the top row.
        vt.feed(String(repeating: "\r\n", count: 8))
        #expect(vt.visibleBlocks().map(\.block.command) == ["true"])
        #expect(vt.visibleBlocks().map(\.top) == [0])
        vt.scroll(rows: -3)
        #expect(vt.visibleBlocks().map(\.top) == [0, 3])
    }

    @Test func blocksSurviveAResize() throws {
        let vt = try twoCommands()
        vt.resize(cols: 20, rows: 10, cellWidth: 8, cellHeight: 16)
        #expect(vt.visibleBlocks().map(\.top) == [0, 3])
        #expect(vt.outputText(of: vt.blocks[0]) == "uno\ndos")
    }

    @Test func clearingDropsTheBlocks() throws {
        let vt = try twoCommands()
        vt.clear(screen: true)
        #expect(vt.visibleBlocks().isEmpty)
    }

    @Test func noBlocksOverAFullScreenProgram() throws {
        let vt = try twoCommands()
        vt.feed("\u{1b}[?1049h")
        #expect(vt.visibleBlocks().isEmpty)
    }
}

extension BlockTests {
    /// The lab starts the shell at 80×24 and the window then grows it, with the first prompt already drawn.
    @Test func theFirstBlockSurvivesAResizeOfItsPrompt() throws {
        let vt = try TerminalEngine(cols: 80, rows: 24)
        vt.feed(a + "$ " + b)
        vt.resize(cols: 100, rows: 40, cellWidth: 8, cellHeight: 16)
        vt.feed("cd x\r\n" + c("cd%20x") + d(0) + a + "$ " + b)
        #expect(vt.visibleBlocks().map(\.block.command) == ["cd x"])
        #expect(vt.visibleBlocks().first?.top == 0)
    }
}

extension BlockTests {
    /// ⌘K: the scrollback goes and zsh redraws its prompt on Ctrl+L without a new A mark.
    @Test func theCommandAfterAClearStillGetsItsBlock() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed(String(repeating: "line\r\n", count: 30) + a + "$ " + b)
        vt.clear(screen: false)
        vt.feed("\u{1b}[H\u{1b}[2J$ ")
        vt.clear(screen: false)
        vt.feed("cd x\r\n" + c("cd%20x") + d(0) + a + "$ " + b)
        #expect(vt.visibleBlocks().map(\.block.command) == ["cd x"])
        #expect(vt.visibleBlocks().first?.top == 0)
    }
}

extension BlockTests {
    /// Enter on an empty prompt: zsh draws a new prompt (A, B) with no command in between.
    @Test func emptyPromptsStayOutOfTheNextBlock() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed(a + "$ " + b + "\r\n" + a + "$ " + b + "\r\n" + a + "$ " + b + "ls\r\n" + c("ls") + "uno\r\n" + d(0))
        #expect(vt.visibleBlocks().map(\.top) == [2])
        #expect(vt.visibleBlocks().map(\.bottom) == [3])
    }
}

extension BlockTests {
    /// A theme that drops D: the next command closes the open block instead of letting it swallow what follows.
    @Test func aCommandWithoutAnEndIsClosedByTheNextOne() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        vt.feed(a + "$ " + b + "ls\r\n" + c("ls") + "uno\r\n")
        vt.feed(a + "$ " + b + "pwd\r\n" + c("pwd") + "/tmp\r\n" + d(0))
        #expect(vt.blocks.map(\.command) == ["ls", "pwd"])
        #expect(vt.blocks[0].finishedAt != nil)
        #expect(vt.blocks[0].exitCode == nil)
        let spans = vt.visibleBlocks()
        #expect(spans.count == 2)
        #expect(spans[0].bottom < spans[1].top)
    }

    @Test func theSnapshotKnowsItsLastWrittenRow() throws {
        let vt = try TerminalEngine(cols: 20, rows: 6)
        #expect(vt.snapshot().lastContentRow == nil)
        vt.feed("uno\r\n\r\ntres")
        #expect(vt.snapshot().lastContentRow == 2)
    }
}

extension BlockTests {
    @Test func blocksGoneAfterAClearArePrunedAndNotWalked() throws {
        let vt = try twoCommands()
        vt.clear(screen: true)
        vt.pruneAnchors()
        #expect(vt.anchors.isEmpty)
        #expect(vt.oldestAnchored == 2)
        vt.feed(a + "$ " + b + "ls\r\n" + c("ls") + "x\r\n" + d(0))
        #expect(vt.visibleBlocks().map(\.block.command) == ["ls"])
    }

    @Test func aCommandStartedInsideAFullScreenProgramDoesNotHideOlderBlocks() throws {
        let vt = try twoCommands()
        vt.feed("\u{1b}[?1049h" + c("inner") + d(0) + "\u{1b}[?1049l")
        #expect(vt.visibleBlocks().map(\.block.command) == ["ls", "true"])
    }
}

extension BlockTests {
    @Test func clearingWithAProgramRunningLeavesNoHistory() throws {
        let vt = try twoCommands()
        vt.clear(screen: true)
        #expect(vt.scrollbackRows == 0)
        #expect(vt.snapshot().lastContentRow == nil)
    }
}

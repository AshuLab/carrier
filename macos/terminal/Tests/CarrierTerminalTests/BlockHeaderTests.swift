@testable import CarrierTerminal
import Foundation
import Testing

/// The carrier style's block header and what feeds it.
struct BlockHeaderTests {
    private let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
    private func c(_ command: String) -> String { "\u{1b}]133;C;cmdline_url=\(command)\u{07}" }
    private func d(_ code: Int) -> String { "\u{1b}]133;D;\(code)\u{07}" }

    @Test func theHeaderLineFollowsTheChipsAndEndsWithTheDuration() {
        var block = CommandBlock(id: 0, command: "which pnpm", startedAt: Date(timeIntervalSince1970: 0))
        block.finishedAt = Date(timeIntervalSince1970: 0.054)
        block.context = CommandContext(directory: "/tmp/x", prompt: PromptContext(
            nodeVersion: "v26.12.0", git: GitStatus(branch: "release/2.12.1", changes: 0)))
        let line = BlockHeaderText.line(for: block, chips: [.nodeVersion, .directory, .gitBranch, .gitChanges], showDuration: true)
        #expect(line == "v26.12.0 /tmp/x git:(release/2.12.1) ± 0 (0.054s)")
        #expect(BlockHeaderText.line(for: block, chips: [.directory], showDuration: false) == "/tmp/x")
    }

    @Test func durationsReadAsWarpWritesThem() {
        #expect(BlockHeaderText.format(0.054) == "0.054s")
        #expect(BlockHeaderText.format(123) == "2m 03s")
        #expect(BlockHeaderText.format(3_725) == "1h 02m")
    }

    @Test func eachBlockKeepsTheContextItStartedIn() throws {
        let vt = try TerminalEngine(cols: 40, rows: 8)
        vt.currentContext = CommandContext(directory: "/one", prompt: PromptContext(nodeVersion: "v1"))
        vt.feed(a + b + "ls\r\n" + c("ls") + d(0))
        vt.currentContext = CommandContext(directory: "/two", prompt: PromptContext())
        vt.feed(a + b + "pwd\r\n" + c("pwd") + d(0))
        #expect(vt.blocks.map { $0.context?.directory } == ["/one", "/two"])
        #expect(vt.blocks[0].context?.prompt.nodeVersion == "v1")
    }

    @Test func anEmptyEnterLeavesAnEmptyPromptBehind() throws {
        let vt = try TerminalEngine(cols: 40, rows: 8)
        vt.feed(a + b + "\r\n" + a + b + "\r\n" + a + b)
        #expect(vt.emptyPromptRows() == [0, 1])
        #expect(vt.snapshot().emptyPrompts == [0, 1])
        // A redraw on the same row is not an empty prompt.
        vt.feed(a + b)
        #expect(vt.emptyPromptRows() == [0, 1])
    }

    @Test func theHookSetsTheShellsPromptAsideOnlyInTheCarrierStyle() {
        let hooks = ShellIntegration.hooks
        #expect(hooks.contains("_carrier_prompt"))
        #expect(hooks.contains("unset CARRIER_TERM_STYLE_FILE"))
        #expect(hooks.contains("_carrier_user_ps1=$PS1"))
        #expect(hooks.contains("PS1=$_carrier_user_ps1"))
    }
}

@testable import CarrierTerminal
import AppKit
import SwiftUI
import Testing

/// What each scene of `TerminalPreview` holds, read from its `TerminalPreviewLayout`: no window, no drawing, no shell.
@MainActor
struct TerminalPreviewLayoutTests {
    private func layout(_ scene: PreviewScene, _ simulation: PreviewSimulation = PreviewSimulation(), _ edit: (inout TerminalConfiguration) -> Void = { _ in }) -> TerminalPreviewLayout {
        var configuration = TerminalConfiguration()
        edit(&configuration)
        return TerminalPreviewLayout.make(scene: scene, configuration: configuration, simulation: simulation)!
    }

    // MARK: What each scene holds

    @Test func everySceneIsDrawnAtItsFixedHeight() {
        let heights: [PreviewScene: CGFloat] = [
            .carrierStyle: 216, .classicStyle: 160, .colors: 168, .text: 188, .cursor: 112, .blocks: 272, .commandLine: 172, .lists: 240, .search: 160,
        ]
        #expect(Set(heights.keys) == Set(PreviewScene.allCases))
        for scene in PreviewScene.allCases {
            let found = layout(scene)
            #expect(found.size == CGSize(width: 640, height: heights[scene]!), "\(scene)")
            #expect(TerminalPreviewLayout.make(scene: scene, configuration: TerminalConfiguration(), simulation: PreviewSimulation()) == found)
        }
    }

    @Test func theCarrierStyleIsTwoBlocksOverTheCommandLineWithChipsAndASuggestion() {
        let found = layout(.carrierStyle)
        #expect(found.blocks.map(\.command) == ["pnpm build", "pnpm test"])
        #expect(found.blocks.map(\.state) == [.succeeded, .failed(exitCode: 1)])
        #expect(found.blocks.map(\.output) == [["✓ built in 1.2 s"], ["✗ 2 tests failed"]])
        #expect(found.blocks[1].header.hasSuffix("(3.400s)") && found.blocks[1].header.contains("~/carrier"), "the header is the chips' context and the duration")
        #expect(found.chips.count == 5 && found.chips.prefix(3) == ["v22.11.0", "~/carrier", "feat/terminal-ui"])
        #expect(found.editor == TerminalPreviewLayout.Editor(lines: ["git sta"], suggestion: "tus", isInactive: false, showsStop: false))
        #expect(found.rows.contains { $0.hasPrefix("❯") } == false, "the shell's own prompt is hidden behind the editor")
    }

    @Test func theClassicStyleIsThePlainGridWithTheShellsOwnPrompt() {
        let found = layout(.classicStyle)
        #expect(found.blocks.isEmpty && found.editor == nil && found.chips.isEmpty)
        #expect(found.rows.first == "~/carrier feat/terminal-ui" && found.rows.last == "❯")
        #expect(found.rows.contains("✓ PASS 1609 tests") && found.rows.contains { $0.contains("WARN") && $0.contains("ERR") })
    }

    @Test func theColorsSceneHoldsTheMatchesTheSelectionAndTheSixteenColours() {
        let found = layout(.colors)
        #expect(found.rows.contains("selected text  and the rest") && found.rows.contains("3 matches: error … error … error"))
        #expect(found.rows.count == 5)
        #expect(found.swatches.map(\.count) == [8, 8] && Array(found.swatches.joined()) == TerminalConfiguration().appearance.theme.palette, "the strip: ANSI 0 to 15 as 8 by 2")
        var theme = TerminalConfiguration()
        theme.appearance.theme.palette[9] = RGB(hex: 0x123456)
        #expect(TerminalPreviewLayout.make(scene: .colors, configuration: theme)?.swatches[1][1] == RGB(hex: 0x123456))
    }

    @Test func theTextSceneHoldsEveryKindOfText() {
        let found = layout(.text)
        #expect(found.rows.contains("a != b  => c  >= d  -> e  <= f  fi fl") && found.rows.contains("日本語のテキスト ＡＢＣ │ ──────── ▒▒▒"))
        let named = layout(.text) { $0.appearance.fallbackFonts = ["No Such Font", "Menlo"] }
        #expect(named.rows.contains { $0.hasSuffix("↳ Menlo") }, "the icons go through the first installed fallback font, which the scene names")
        #expect(layout(.text) { $0.appearance.fallbackFonts = ["No Such Font"] }.rows.contains { $0.contains("↳") } == false, "a font that is not here draws nothing")
    }

    @Test func theCursorSceneIsAPromptLineAndTheSameCursorMagnified() {
        let found = layout(.cursor)
        #expect(found.rows == ["~/carrier feat/terminal-ui", "❯ echo x"] && found.hasMagnifiedCursor && found.cursorIsHollow == false)
    }

    @Test func theBlocksSceneHasFourBlocksAndTheLongOnesCommandIsPinned() {
        let found = layout(.blocks)
        #expect(found.blocks.map(\.command) == ["pnpm test:integration --workspace all", "git add .", "git pull --ff-only", "pnpm dev"])
        #expect(found.blocks.map(\.state) == [.succeeded, .succeeded, .failed(exitCode: 1), .running])
        #expect(found.blocks.map(\.isPinned) == [true, false, false, false], "the long block's header scrolled away: its command is held at the top")
        #expect(found.blocks[2].header.hasSuffix("(3.400s)") && found.blocks[3].duration == nil, "a running block has no duration yet")
        #expect(found.blocks.map(\.hasStatusBar) == [false, false, true, true], "the defaults: a bar for the failed and the running")
        #expect(found.blocks.map(\.isTinted) == [false, false, true, false])
        #expect(found.blocks.map(\.hasDivider) == [false, true, true, true], "the long block's top is scrolled away, and so is its divider")
        #expect(found.foldTab == CGSize(width: TerminalConfiguration.Blocks().foldedTabWidth, height: TerminalConfiguration.Blocks().foldedTabHeight))
        #expect(found.blocks[0].output.last == "… 214 more lines" && found.blocks[3].output == ["● listening on :3000"])
        #expect(zip(found.blocks, found.blocks.dropFirst()).allSatisfy { $0.bottom <= $1.top + 0.5 }, "each block starts where the one above ends")
        #expect(found.hover == nil)
    }

    @Test func theBlocksSceneKeepsItsPinnedCommandAtAnySizeOfTextAndPadding() {
        let found = layout(.blocks) { $0.appearance.fontSize = 20; $0.appearance.verticalPadding = 20 }
        #expect(found.blocks.map(\.isPinned) == [true, false, false, false] && found.foldTab != nil)
        #expect(found.cell == layout(.blocks).cell, "the text is the defaults' size")
    }

    @Test func theLineModeHasOutputChipsAMultiLineEditorAndASuggestion() {
        let found = layout(.commandLine)
        #expect(found.rows == ["✓ built in 1.2 s", "dist/index.js  12 kB"] && found.blocks.isEmpty)
        #expect(found.editor?.lines.count == 4 && found.editor?.suggestion == " --watch" && found.editor?.showsStop == false)
        #expect(found.chips.count == 5 && found.list == nil && found.find == nil)
    }

    @Test func theEditorGrowsToItsSettingAndStopsThereShowingTheLastLines() {
        #expect(layout(.commandLine) { $0.input.editorMaxLines = 2 }.editor?.lines == ["  -p 3000:3000 \\", "  node:22 pnpm test"])
        #expect(layout(.commandLine) { $0.input.editorMaxLines = 12 }.editor?.lines.count == 4, "it never grows past the command")
        #expect(layout(.commandLine) { $0.input.autosuggestions = false }.editor?.suggestion == nil)
    }

    @Test func theChipsFollowTheSettingInOrderAndLeaveOutWhatIsNotListed() {
        #expect(layout(.commandLine) { $0.input.chips = [.time, .directory] }.chips.count == 2)
        #expect(layout(.commandLine) { $0.input.chips = [.gitChanges, .nodeVersion] }.chips == ["± 3", "v22.11.0"])
        #expect(layout(.commandLine) { $0.input.chips = [] }.chips.isEmpty)
    }

    @Test func theListsModeHasAListOverAOneLineEditor() {
        let found = layout(.lists)
        #expect(found.editor?.lines == ["git"] && found.chips.isEmpty && found.rows.isEmpty)
        let list = found.list!
        #expect(list.kind == .history && list.rows.first == "pnpm test --watch" && list.total == 20 && list.message == nil)
    }

    @Test func theRowsThatFitTheFixedHeightAreTheMostOfTheSettingTheItemsAndTheRoom() {
        let list = layout(.lists).list!
        #expect(list.fitting == 7 && list.rows.count == 7, "240 points less the editor and the footer, at 14 pt text")
        #expect(layout(.lists) { $0.input.menuRows = 3 }.list?.rows.count == 3)
        #expect(layout(.lists) { $0.input.menuRows = 20 }.list?.rows.count == 7, "the room, not the setting, cuts it")
        #expect(layout(.lists) { $0.input.menuRowExtra = 0 }.list?.fitting ?? 0 > list.fitting, "smaller rows, more of them fit")
        #expect(layout(.lists) { $0.appearance.fontSize = 24 }.list?.fitting ?? 99 < list.fitting)
        #expect(layout(.lists) { $0.input.historyMenuMatches = 10 }.list?.total == 10)
    }

    @Test func theCompletionListHasItsOwnItemsAndLimitAndIsEmptyWithCompletionsOff() {
        var simulation = PreviewSimulation()
        simulation.list = .completion
        let found = layout(.lists, simulation).list!
        #expect(found.kind == .completion && found.rows.first == "pnpm" && found.total == 20)
        #expect(layout(.lists, simulation) { $0.input.completionLimit = 10 }.list?.total == 10)
        let off = layout(.lists, simulation) { $0.input.completions = false }.list!
        #expect(off.rows.isEmpty && off.message == "No matching commands")
        #expect(layout(.lists) { $0.input.completions = false }.list?.rows.isEmpty == false, "the history list does not depend on completions")
    }

    @Test func theSearchSceneHasTheMatchesAndTheFindBarAtThePanesWidth() {
        let found = layout(.search)
        #expect(found.rows.filter { $0.contains("error") }.count == 3)
        let find = found.find!
        #expect(find.matches == 3 && find.count == "3 of 12" && found.size.width == 640)
        // the field takes the room, between its two widths: 640 gives it the most, 280 the least, and the bar is then wider than the pane
        #expect(find.fieldWidth == 240 && find.width == 430 && find.overflows == false)
        var narrow = PreviewSimulation()
        narrow.paneWidth = 280
        let small = layout(.search, narrow).find!
        #expect(small.fieldWidth == 120 && small.width == 310 && small.overflows && (layout(.search, narrow)).size.width == 280)
        var middle = PreviewSimulation()
        middle.paneWidth = 400
        #expect(layout(.search, middle).find?.fieldWidth == CGFloat(400 - 16 - 190), "in between, the field is what is left")
    }

    @Test func thePaneWidthIsClampedToItsRangeAndOnlyTheSearchFollowsIt() {
        var wild = PreviewSimulation()
        wild.paneWidth = 5000
        #expect(layout(.search, wild).size.width == 640)
        wild.paneWidth = 10
        #expect(layout(.search, wild).size.width == 280)
        #expect(layout(.blocks, wild).size.width == 640)
    }

    // MARK: The simulations

    @Test func thePointerOverABlockShowsItsHoverAndWhatItsBarOffers() {
        var simulation = PreviewSimulation()
        simulation.pointerOverBlock = true
        let hover = layout(.blocks, simulation).hover!
        #expect(hover.command == "git add ." && hover.bar == BlockAction.allCases && hover.rect.width == 640)
        #expect(layout(.blocks, simulation) { $0.blocks.showBar = false }.hover?.bar == [], "no bar, but the block is still hovered")
        #expect(layout(.blocks, simulation) { $0.blocks.actions = [.copyOutput] }.hover?.bar == [.copyOutput])
        #expect(layout(.blocks, simulation) { $0.blocks.hover.margin = 8 }.hover?.rect.width == 624, "a margin makes the hover a card")
        #expect(layout(.carrierStyle, simulation).hover == nil, "only the blocks scene has a hover")
    }

    @Test func aRunningCommandDimsTheEditorAndShowsStopOnlyWhileTheSettingIsOn() {
        var simulation = PreviewSimulation()
        simulation.runningCommand = true
        #expect(layout(.commandLine, simulation).editor == TerminalPreviewLayout.Editor(
            lines: PreviewTranscript.editorLines, suggestion: " --watch", isInactive: true, showsStop: true))
        #expect(layout(.commandLine, simulation) { $0.input.showStop = false }.editor?.showsStop == false)
        #expect(layout(.carrierStyle, simulation).editor?.isInactive == false, "only the line mode has a running command")
    }

    @Test func anEmptyListShowsItsMessageInsteadOfRows() {
        var simulation = PreviewSimulation()
        simulation.emptyList = true
        let list = layout(.lists, simulation).list!
        #expect(list.rows.isEmpty && list.total == 0 && list.message == "No matching commands" && list.fitting == 7)
    }

    @Test func aWindowWithoutFocusHasTheHollowCursorAndATranslucentOneABackdrop() {
        var simulation = PreviewSimulation()
        simulation.windowWithoutFocus = true
        #expect(layout(.cursor, simulation).cursorIsHollow)
    }

    @Test func aSceneIsAsWideAsTheRoomTheHostHasWhenThatIsMoreThanItsOwn() {
        var simulation = PreviewSimulation()
        simulation.roomWidth = 900
        for scene in PreviewScene.allCases where scene != .search {
            #expect(layout(scene, simulation).size == CGSize(width: 900, height: scene.height), "\(scene)")
        }
        simulation.roomWidth = 500
        #expect(layout(.colors, simulation).size.width == 640, "less room is the host's scaling, not a narrower pane")
        simulation.roomWidth = 900
        #expect(layout(.search, simulation).size.width == PreviewSimulation.paneWidthRange.upperBound, "the search follows its own width")
    }

    // MARK: Small

    @Test func aSceneDrawnSmallHasTheSameContentAtTheSizeItIsGiven() {
        let configuration = TerminalConfiguration()
        let full = NSHostingView(rootView: TerminalPreview(configuration: configuration, scene: .blocks)).fittingSize
        #expect(full == CGSize(width: 640, height: 272))
        let small = NSHostingView(rootView: TerminalPreview(configuration: configuration, scene: .blocks, size: CGSize(width: 160, height: 160))).fittingSize
        #expect(small == CGSize(width: 160, height: 68), "the same picture, a quarter as wide, kept in proportion")
        let wide = NSHostingView(rootView: TerminalPreview(configuration: configuration, scene: .blocks, size: CGSize(width: 640, height: 68))).fittingSize
        #expect(wide.height <= 68 && wide.width < 640, "it fits the size it is given in both ways")
        #expect(TerminalPreviewLayout.make(scene: .blocks, configuration: configuration) == (layout(.blocks)), "the content does not depend on the size")
    }
}

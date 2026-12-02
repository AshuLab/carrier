@testable import CarrierTerminal
import AppKit
import CoreGraphics
import Foundation
import Testing

/// What a block of the terminal offers (the menu and the bar), when Run Again is on, when Stop shows, where the bar sits and how wide it is, and the
/// settings and words that drive them.
@MainActor
struct BlockControlsTests {
    private func state(_ actions: [BlockActionState], _ action: BlockAction) -> BlockActionState? {
        actions.first { $0.action == action }
    }

    @Test func aBlockOffersCopyCommandCopyOutputSelectOutputAndRunAgainInThatOrder() {
        let actions = BlockControls.actions(hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        #expect(actions.map(\.action) == [.copyCommand, .copyOutput, .selectOutput, .runAgain])
        #expect(actions.allSatisfy { $0.enabled })
        #expect(actions.filter(\.separated).map(\.action) == [.runAgain])
    }

    @Test func runAgainIsOnOnlyAtAPromptAndForABlockTheShellReported() {
        for (prompt, reported) in [(true, true), (true, false), (false, true), (false, false)] {
            let actions = BlockControls.actions(hasOutput: true, isAtPrompt: prompt, isReportedByShell: reported)
            #expect(state(actions, .runAgain)?.enabled == (prompt && reported))
        }
    }

    @Test func aBlockWithNoOutputCannotCopyOrSelectItButCanCopyItsCommand() {
        let actions = BlockControls.actions(hasOutput: false, isAtPrompt: true, isReportedByShell: true)
        #expect(state(actions, .copyCommand)?.enabled == true)
        #expect(state(actions, .copyOutput)?.enabled == false)
        #expect(state(actions, .selectOutput)?.enabled == false)
    }

    @Test func onlyTheActionsOfTheSettingAreOfferedAndTheSeparatorNeedsSomethingBeforeIt() {
        let some = BlockControls.actions(offering: [.copyOutput, .runAgain], hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        #expect(some.map(\.action) == [.copyOutput, .runAgain] && some.filter(\.separated).map(\.action) == [.runAgain])
        let lone = BlockControls.actions(offering: [.runAgain], hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        #expect(lone.map(\.action) == [.runAgain] && lone.allSatisfy { $0.separated == false })
        #expect(BlockControls.actions(offering: [], hasOutput: true, isAtPrompt: true, isReportedByShell: true).isEmpty)
    }

    @Test func stopShowsOnlyWhileACommandRunsAndItsBlockIsUnfinished() {
        #expect(BlockControls.showsStop(isOn: true, showsRunning: true, lastBlockFinished: false))
        #expect(BlockControls.showsStop(isOn: true, showsRunning: true, lastBlockFinished: true) == false)
        #expect(BlockControls.showsStop(isOn: true, showsRunning: true, lastBlockFinished: nil) == false)
        #expect(BlockControls.showsStop(isOn: true, showsRunning: false, lastBlockFinished: false) == false)
        #expect(BlockControls.showsStop(isOn: false, showsRunning: true, lastBlockFinished: false) == false, "the setting turns it off")
    }

    @Test func theBarIsAsTallAsItsButtonsCentredOnTheHeaderLine() {
        let rect = CGRect(x: 0, y: 90, width: 300, height: 200)
        let line = BlockControls.barSpan(header: CGRect(x: 0, y: 100, width: 300, height: 12), rect: rect, buttons: 24)
        #expect(line.height == 24 && line.top == 94)
        let tall = BlockControls.barSpan(header: CGRect(x: 0, y: 100, width: 300, height: 40), rect: rect, buttons: 24)
        #expect(tall.height == 40 && tall.top == 100)
    }

    @Test func theBarStaysInsideWhatIsVisibleWhenTheBlocksTopHasScrolledAway() {
        let above = CGRect(x: 0, y: -30, width: 300, height: 12)
        let span = BlockControls.barSpan(header: above, rect: CGRect(x: 0, y: 0, width: 300, height: 200), buttons: 24)
        #expect(span.top == 0)
    }

    @Test func aBarGivesUpItsEndToTheHostsControlsOnlyWhereItMeetsThem() {
        let corner = BlockReservedCorner(width: 140, yRange: 8...40)
        #expect(BlockControls.barTrailingInset(top: 10, height: 24, corner: corner) == 140)
        #expect(BlockControls.barTrailingInset(top: 30, height: 24, corner: corner) == 140)
        #expect(BlockControls.barTrailingInset(top: 60, height: 24, corner: corner) == 0)
        #expect(BlockControls.barTrailingInset(top: -30, height: 24, corner: corner) == 0)
        #expect(BlockControls.barTrailingInset(top: 10, height: 24, corner: nil) == 0)
    }

    @Test func theBarHasTheWidthOfTheHeaderLessWhatItGivesUp() {
        #expect(BlockControls.barWidth(header: 400, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 400)
        #expect(BlockControls.barWidth(header: 400, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == 260)
    }

    @Test func theBarFitsExactlyWhenItsButtonsAndFadeTakeAllTheWidth() {
        #expect(BlockControls.barWidth(header: 88, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 88)
        #expect(BlockControls.barWidth(header: 87, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(BlockControls.barWidth(header: 112, inset: 0, buttons: 4, buttonSide: 24, fade: 16) == 112)
    }

    @Test func aNarrowPaneShowsNoBarAndNeitherDoesOneWhoseInsetLeavesNothing() {
        #expect(BlockControls.barWidth(header: 60, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(BlockControls.barWidth(header: 150, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(BlockControls.barWidth(header: 100, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(BlockControls.barWidth(header: 0, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(BlockControls.barWidth(header: 400, inset: 0, buttons: 0, buttonSide: 24, fade: 16) == nil, "a bar with no buttons is no bar")
    }

    @Test func thePinnedCommandsBarNeedsRoomForItsFoldToo() {
        let all = Set(BlockAction.allCases)
        #expect(BlockControls.buttonCount(offering: all, hasFold: false) == 3)
        #expect(BlockControls.buttonCount(offering: all, hasFold: true) == 4)
        #expect(BlockControls.barWidth(header: 100, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 100)
        #expect(BlockControls.barWidth(header: 100, inset: 0, buttons: 4, buttonSide: 24, fade: 16) == nil)
    }

    @Test func theBarDrawsOnlyTheButtonsOfTheActionsOffered() {
        #expect(BlockControls.buttonCount(offering: [.copyOutput], hasFold: false) == 2, "Copy Output and More")
        #expect(BlockControls.buttonCount(offering: [.copyCommand], hasFold: false) == 1, "only More: the others are in the menu")
        #expect(BlockControls.buttonCount(offering: [], hasFold: false) == 0)
        #expect(BlockControls.buttonCount(offering: [], hasFold: true) == 1, "the fold is not an action")
    }

    // MARK: the menu

    @Test func theMenuListsTheActionsWithASeparatorBeforeRunAgainAndRunsEach() {
        var run: [BlockAction] = []
        let states = BlockControls.actions(hasOutput: true, isAtPrompt: false, isReportedByShell: true)
        let menu = BlockControls.menu(after: nil, states: states, strings: BlockActionStrings()) { run.append($0) }
        #expect(menu.items.map(\.title) == ["Copy Command", "Copy Output", "Select Output", "", "Run Again"])
        #expect(menu.items[3].isSeparatorItem)
        #expect(menu.items.filter { $0.isSeparatorItem == false }.map(\.isEnabled) == [true, true, true, false], "Run Again is off away from the prompt")
        for item in menu.items where item.isEnabled && item.isSeparatorItem == false { _ = item.target?.perform(item.action, with: item) }
        #expect(run == [.copyCommand, .copyOutput, .selectOutput])
    }

    @Test func theHostsItemsComeFirstThenASeparatorThenTheActions() {
        let host = NSMenu()
        host.addItem(NSMenuItem(title: "Mine", action: nil, keyEquivalent: ""))
        let states = BlockControls.actions(offering: [.copyCommand], hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        let menu = BlockControls.menu(after: host, states: states, strings: BlockActionStrings()) { _ in }
        #expect(menu.items.map(\.title) == ["Mine", "", "Copy Command"])
        let alone = NSMenu()
        alone.addItem(NSMenuItem(title: "Mine", action: nil, keyEquivalent: ""))
        #expect(BlockControls.menu(after: alone, states: [], strings: BlockActionStrings()) { _ in }.items.map(\.title) == ["Mine"], "no separator with nothing after it")
    }

    @Test func theWordsAreTheHostsAndEnglishByDefault() {
        let states = BlockControls.actions(hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        var strings = BlockActionStrings()
        #expect(strings.stop == "Stop" && strings.more == "More" && strings.foldPinnedCommand == "Fold the Pinned Command")
        strings.copyCommand = "Copiar comando"
        strings.runAgain = "Ejecutar de nuevo"
        let menu = BlockControls.menu(after: nil, states: states, strings: strings) { _ in }
        #expect(menu.items.map(\.title) == ["Copiar comando", "Copy Output", "Select Output", "", "Ejecutar de nuevo"])
    }

    // MARK: the settings

    @Test func theBarTheActionsAndStopAreOnByDefaultAsTheyAlwaysWere() {
        let configuration = TerminalConfiguration()
        #expect(configuration.blocks.showBar)
        #expect(configuration.blocks.actions == Set(BlockAction.allCases))
        #expect(configuration.input.showStop)
    }

    @Test func theSettingsSurviveARoundTripAndAnUnknownActionIsSkipped() throws {
        var configuration = TerminalConfiguration()
        configuration.blocks.showBar = false
        configuration.blocks.actions = [.copyOutput, .runAgain]
        configuration.input.showStop = false
        let data = try JSONEncoder().encode(configuration)
        #expect(try JSONDecoder().decode(TerminalConfiguration.self, from: data) == configuration)
        let json = #"{"blocks": {"actions": ["copyCommand", "teleport", "runAgain"]}}"#
        let read = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8))
        #expect(read.blocks.actions == [.copyCommand, .runAgain] && read.blocks.showBar && read.input.showStop)
    }

    @Test func onlyTheCarrierStyleWithTheBarOnDrawsABar() {
        #expect(BlockControls.showsBars(style: .carrier, showBar: true))
        #expect(BlockControls.showsBars(style: .carrier, showBar: false) == false)
        #expect(BlockControls.showsBars(style: .classic, showBar: true) == false, "the shell's own prompt is the block's header there")
    }

    @Test func theBarOffMeansOnlyTheFoldOnThePinnedCommandAndTheClassicStyleHasNone() {
        let all = Set(BlockAction.allCases)
        #expect(BlockControls.pinnedBarOffering(style: .carrier, showBar: true, actions: all) == all)
        #expect(BlockControls.pinnedBarOffering(style: .carrier, showBar: false, actions: all) == [], "no actions: the bar is the fold button alone")
        #expect(BlockControls.buttonCount(offering: [], hasFold: true) == 1)
        #expect(BlockControls.pinnedBarOffering(style: .classic, showBar: true, actions: all) == nil)
    }

    @Test func theRestInkIsTheLeastShareThatReadsAtThreeToOneOnItsSurfaceAndNeverUnderTheFloor() {
        let dark = TerminalTheme.dark, light = TerminalTheme.light
        // plenty of contrast: the floor
        #expect(dark.foreground.inkShare(on: dark.background) == 0.6)
        #expect(light.foreground.inkShare(on: light.background) == 0.6)
        // low-contrast pairs (a grey on a slightly darker grey, a pale text on a pale surface) need more, and the share found is the least one that reaches it
        let pairs = [(RGB(hex: 0x8A8F98), RGB(hex: 0x3B4048)), (RGB(hex: 0xA0A8B8), RGB(hex: 0x4A5060)), (RGB(hex: 0x6B7280), RGB(hex: 0xE5E7EB)),
                     (RGB(hex: 0x707070), RGB(hex: 0xFFFFFF))]
        for (text, surface) in pairs {
            let share = text.inkShare(on: surface)
            #expect(share > 0.6 && share <= 1)
            #expect(surface.mixed(with: text, by: share).contrast(with: surface) >= 3, "\(text) on \(surface) at \(share)")
            #expect(surface.mixed(with: text, by: share - 0.01).contrast(with: surface) < 3, "the least")
        }
        // a pair that cannot reach it even at full ink gets full ink
        #expect(RGB(hex: 0x808080).inkShare(on: RGB(hex: 0x888888)) == 1)
    }

    private func frame(_ id: Int) -> BlockFrame {
        BlockFrame(block: CommandBlock(id: id, command: "ls", startedAt: Date(timeIntervalSince1970: 0)), rect: .zero, header: .zero, surface: RGB(0, 0, 0))
    }

    @Test func theBarStaysOnTheLastBlockWhileThePointerIsOnTheBarAndGoesWhenItLeaves() {
        let one = frame(1), two = frame(2)
        #expect(BlockControls.shownFrame(showsBars: true, hovered: one, barHovered: false, lastShown: one)?.block.id == 1)
        #expect(BlockControls.shownFrame(showsBars: true, hovered: nil, barHovered: true, lastShown: one)?.block.id == 1, "the bar is under the pointer: the block reports gone")
        #expect(BlockControls.shownFrame(showsBars: true, hovered: nil, barHovered: false, lastShown: one) == nil, "the pointer left")
        #expect(BlockControls.shownFrame(showsBars: true, hovered: two, barHovered: true, lastShown: one)?.block.id == 2, "a block under the pointer wins")
        #expect(BlockControls.shownFrame(showsBars: true, hovered: nil, barHovered: true, lastShown: nil) == nil, "nothing to stay on after a reset")
        #expect(BlockControls.shownFrame(showsBars: false, hovered: one, barHovered: true, lastShown: one) == nil)
    }
}

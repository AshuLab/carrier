import CoreGraphics
import CarrierTerminal
import Testing
@testable import Carrier

/// What a block of the terminal offers (the menu and the bar), when Run Again is on, when Stop shows and where the bar sits.
@Suite struct TerminalBlockActionsTests {
    private func state(_ actions: [TerminalBlockActionState], _ action: TerminalBlockAction) -> TerminalBlockActionState? {
        actions.first { $0.action == action }
    }

    @Test func aBlockOffersCopyCommandCopyOutputSelectOutputAndRunAgainInThatOrder() {
        let actions = terminalBlockActions(hasOutput: true, isAtPrompt: true, isReportedByShell: true)
        #expect(actions.map(\.action) == [.copyCommand, .copyOutput, .selectOutput, .runAgain])
        #expect(actions.allSatisfy { $0.enabled })
        #expect(actions.filter(\.separated).map(\.action) == [.runAgain])
    }

    @Test func runAgainIsOnOnlyAtAPromptAndForABlockTheShellReported() {
        for (prompt, reported) in [(true, true), (true, false), (false, true), (false, false)] {
            let actions = terminalBlockActions(hasOutput: true, isAtPrompt: prompt, isReportedByShell: reported)
            #expect(state(actions, .runAgain)?.enabled == (prompt && reported))
        }
    }

    @Test func aBlockWithNoOutputCannotCopyOrSelectItButCanCopyItsCommand() {
        let actions = terminalBlockActions(hasOutput: false, isAtPrompt: true, isReportedByShell: true)
        #expect(state(actions, .copyCommand)?.enabled == true)
        #expect(state(actions, .copyOutput)?.enabled == false)
        #expect(state(actions, .selectOutput)?.enabled == false)
    }

    @Test func stopShowsOnlyWhileACommandRunsAndItsBlockIsUnfinished() {
        #expect(terminalShowsStop(showsRunning: true, lastBlockFinished: false))
        #expect(terminalShowsStop(showsRunning: true, lastBlockFinished: true) == false)
        #expect(terminalShowsStop(showsRunning: true, lastBlockFinished: nil) == false)
        #expect(terminalShowsStop(showsRunning: false, lastBlockFinished: false) == false)
    }

    @Test func theBarIsAsTallAsItsButtonsCentredOnTheHeaderLine() {
        let rect = CGRect(x: 0, y: 90, width: 300, height: 200)
        let line = terminalBlockBarSpan(header: CGRect(x: 0, y: 100, width: 300, height: 12), rect: rect, buttons: 24)
        #expect(line.height == 24 && line.top == 94)
        let tall = terminalBlockBarSpan(header: CGRect(x: 0, y: 100, width: 300, height: 40), rect: rect, buttons: 24)
        #expect(tall.height == 40 && tall.top == 100)
    }

    @Test func theBarStaysInsideWhatIsVisibleWhenTheBlocksTopHasScrolledAway() {
        let above = CGRect(x: 0, y: -30, width: 300, height: 12)
        let span = terminalBlockBarSpan(header: above, rect: CGRect(x: 0, y: 0, width: 300, height: 200), buttons: 24)
        #expect(span.top == 0)
    }

    @Test func aBarGivesUpItsEndToThePanesControlsOnlyWhereItMeetsThem() {
        let corner = TerminalReservedCorner(width: 140, yRange: 8...40)
        #expect(terminalBlockBarTrailingInset(top: 10, height: 24, corner: corner) == 140)
        #expect(terminalBlockBarTrailingInset(top: 30, height: 24, corner: corner) == 140)
        #expect(terminalBlockBarTrailingInset(top: 60, height: 24, corner: corner) == 0)
        #expect(terminalBlockBarTrailingInset(top: -30, height: 24, corner: corner) == 0)
        #expect(terminalBlockBarTrailingInset(top: 10, height: 24, corner: nil) == 0)
    }

    @Test func theBarHasTheWidthOfTheHeaderLessWhatItGivesUp() {
        #expect(terminalBlockBarWidth(header: 400, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 400)
        #expect(terminalBlockBarWidth(header: 400, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == 260)
    }

    @Test func theBarFitsExactlyWhenItsButtonsAndFadeTakeAllTheWidth() {
        #expect(terminalBlockBarWidth(header: 88, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 88)
        #expect(terminalBlockBarWidth(header: 87, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(terminalBlockBarWidth(header: 112, inset: 0, buttons: 4, buttonSide: 24, fade: 16) == 112)
    }

    @Test func aNarrowPaneShowsNoBarAndNeitherDoesOneWhoseInsetLeavesNothing() {
        #expect(terminalBlockBarWidth(header: 60, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(terminalBlockBarWidth(header: 150, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(terminalBlockBarWidth(header: 100, inset: 140, buttons: 3, buttonSide: 24, fade: 16) == nil)
        #expect(terminalBlockBarWidth(header: 0, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == nil)
    }

    @Test func thePinnedCommandsBarNeedsRoomForItsFoldToo() {
        #expect(terminalBlockBarButtonCount(hasFold: false) == 3)
        #expect(terminalBlockBarButtonCount(hasFold: true) == 4)
        #expect(terminalBlockBarWidth(header: 100, inset: 0, buttons: 3, buttonSide: 24, fade: 16) == 100)
        #expect(terminalBlockBarWidth(header: 100, inset: 0, buttons: 4, buttonSide: 24, fade: 16) == nil)
    }

    @Test func theReservedCornerIsTheControlsPlusMarginsUnderTheToolbarInset() {
        let size = CGSize(width: 120, height: 28)
        // a lone pane or a zoomed one in the workspace: no toolbar inset beyond the margin
        #expect(terminalReservedCorner(controlsSize: size, topInset: 0, margin: 8) == TerminalReservedCorner(width: 136, yRange: 8...36))
        // under the toolbar
        #expect(terminalReservedCorner(controlsSize: size, topInset: 52, margin: 8) == TerminalReservedCorner(width: 136, yRange: 60...88))
        // a split pane's controls are wider (the zoom and equalize buttons)
        #expect(terminalReservedCorner(controlsSize: CGSize(width: 180, height: 28), topInset: 0, margin: 8)?.width == 196)
    }

    @Test func thereIsNoReservedCornerUntilTheControlsAreMeasured() {
        #expect(terminalReservedCorner(controlsSize: .zero, topInset: 52, margin: 8) == nil)
        #expect(terminalReservedCorner(controlsSize: CGSize(width: 0, height: 28), topInset: 0, margin: 8) == nil)
    }

    @Test func aLightTextColourMakesADarkPane() {
        #expect(TerminalBlockBar.isLight(RGB(240, 240, 240)))
        #expect(TerminalBlockBar.isLight(RGB(20, 20, 20)) == false)
    }
}

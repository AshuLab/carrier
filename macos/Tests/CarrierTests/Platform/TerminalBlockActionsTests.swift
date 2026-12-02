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

    @Test func aLightTextColourMakesADarkPane() {
        #expect(TerminalBlockBar.isLight(RGB(240, 240, 240)))
        #expect(TerminalBlockBar.isLight(RGB(20, 20, 20)) == false)
    }
}

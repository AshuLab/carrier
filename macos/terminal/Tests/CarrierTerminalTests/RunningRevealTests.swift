@testable import CarrierTerminal
import Foundation
import Testing

/// A quick command (cd, ls) never shows a running state; a long one does once it outlives the delay.
@MainActor
struct RunningRevealTests {
    private let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
    private let c = "\u{1b}]133;C;cmdline_url=sleep\u{07}", d = "\u{1b}]133;D;0\u{07}"

    @Test func aQuickCommandNeverShowsAsRunning() async throws {
        let session = try TerminalSession()
        session.engine.feed(a + b + "cd\r\n" + c)
        #expect(session.phase == .running)
        #expect(session.showsRunning == false)
        session.engine.feed(d + a + b)
        #expect(session.showsRunning == false)
    }

    @Test func aLongCommandShowsAsRunningAfterTheDelay() async throws {
        let session = try TerminalSession()
        session.engine.feed(a + b + "sleep 5\r\n" + c)
        for _ in 0..<6000 where session.showsRunning == false { try await Task.sleep(for: .milliseconds(10)) }
        #expect(session.showsRunning)
        session.engine.feed(d)
        #expect(session.showsRunning == false)
    }

    @Test func beforeTheRevealARunningBlockHasNoBarAndNoEmptyRow() throws {
        let vt = try TerminalEngine(cols: 20, rows: 6)
        vt.feed(a + b + "cd\r\n" + c)
        var snapshot = vt.snapshot()
        let running = try #require(snapshot.blocks.first)
        #expect(running.isRunning && running.outputTop != nil)
        snapshot.showsRunning = false
        #expect(PaneLayout.spans(snapshot).first?.outputTop == nil)
        #expect(StatusBars().shows(running, showsRunning: false) == false)
        snapshot.showsRunning = true
        #expect(PaneLayout.spans(snapshot).first?.outputTop != nil)
        #expect(StatusBars().shows(running, showsRunning: true))
    }

    @Test func outputKeepsItsRowsEvenBeforeTheReveal() throws {
        let vt = try TerminalEngine(cols: 20, rows: 6)
        vt.feed(a + b + "ls\r\n" + c + "uno\r\n")
        var snapshot = vt.snapshot()
        snapshot.showsRunning = false
        #expect(PaneLayout.spans(snapshot).first?.outputTop != nil)
    }
}

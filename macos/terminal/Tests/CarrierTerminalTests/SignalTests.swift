@testable import CarrierTerminal
import Foundation
import Testing

/// What a program asks the host to notice: bell, notification, progress, status.
struct SignalTests {
    @Test func aBellANotificationAndProgressArrive() throws {
        let vt = try TerminalEngine(cols: 40, rows: 5)
        vt.feed("\u{07}")
        #expect(vt.signals.bellAt != nil)
        vt.feed("\u{1b}]777;notify;Build;Done in 3s\u{07}")
        #expect(vt.signals.notification?.title == "Build")
        #expect(vt.signals.notification?.body == "Done in 3s")
        vt.feed("\u{1b}]9;4;1;42\u{07}")
        #expect(vt.signals.progress == ProgramSignals.Progress(state: .set, percent: 42))
        vt.feed("\u{1b}]9;4;0\u{07}")
        #expect(vt.signals.progress == nil)
    }

    @Test func untrustedTextIsCleanedAndCut() {
        #expect(ProgramSignals.clean("ok\u{1b}[31m\u{9b}x") == "ok[31mx")
        #expect(ProgramSignals.clean(String(repeating: "a", count: 2_000)).count == ProgramSignals.maxLength)
    }

    @Test func aResetClearsProgress() throws {
        let vt = try TerminalEngine(cols: 40, rows: 5)
        vt.feed("\u{1b}]2;title\u{07}\u{1b}]9;4;3\u{07}")
        #expect(vt.title == "title" && vt.signals.progress?.state == .indeterminate)
        vt.feed("\u{1b}c")
        #expect(vt.title.isEmpty && vt.signals.progress == nil)
    }
}

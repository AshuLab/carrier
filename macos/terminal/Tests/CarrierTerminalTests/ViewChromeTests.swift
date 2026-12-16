@testable import CarrierTerminal
import AppKit
import Foundation
import Testing

/// The pieces around the grid every Mac app has: the scrollbar's numbers, the right-click menu, the bell.
@MainActor
struct ViewChromeTests {
    private func feed(_ session: TerminalSession, _ text: String) {
        Array(text.utf8).withUnsafeBytes { session.engine.feed($0) }
    }

    @Test func theScrollbarKnowsWhereTheViewIsAndMovesIt() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        Array((1...50).map(String.init).joined(separator: "\r\n").utf8).withUnsafeBytes { vt.feed($0) }
        let bottom = vt.scrollPosition
        #expect(bottom.total == 50 && bottom.visible == 5 && bottom.offset == 45)
        vt.scroll(toRow: 10)
        #expect(vt.scrollPosition.offset == 10)
        #expect(vt.snapshot().lines.first?.hasPrefix("11") == true)
    }

    @Test func bellsCloseTogetherRingOnceAndTheHostCanTakeThem() throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        let view = TerminalView(session: session)
        var rung = 0
        view.onBell = { rung += 1 }
        feed(session, "\u{07}\u{07}")
        session.onOutput()
        feed(session, "\u{07}")
        session.onOutput()
        #expect(rung == 1, "within the minimum interval")
    }

    @Test func rightClickHasTheStandardItems() throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        let view = TerminalView(session: session)
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = view
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: 50, y: 50), modifierFlags: [],
                                                    timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                                    eventNumber: 0, clickCount: 1, pressure: 1))
        let titles = view.menu(for: event)?.items.filter { $0.isSeparatorItem == false }.map(\.title)
        #expect(titles == ["Copy", "Paste", "Select All", "Clear"])
        #expect(view.menu(for: event)?.items.first?.action == nil, "nothing selected: Copy is off")
    }

    @Test func focusAskedBeforeTheViewIsInAWindowIsGivenWhenItArrives() async throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        let view = TerminalView(session: session)
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
        session.focus()
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = view
        for _ in 0..<6000 where window.firstResponder !== view { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(window.firstResponder === view)
    }

    @Test func theBellIsASetting() throws {
        let json = #"{"behavior": {"bell": "visual"}}"#
        #expect(try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8)).behavior.bell == .visual)
        #expect(TerminalConfiguration().behavior.bell == .sound)
    }
}

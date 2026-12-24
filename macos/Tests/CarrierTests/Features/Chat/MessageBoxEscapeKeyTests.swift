import AppKit
import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier

@MainActor
final class MessageBoxEscapeKeyTests: XCTestCase {
    private var window: NSWindow?

    private func textView(in host: NSView) -> PillTextView? {
        if let view = host as? PillTextView { return view }
        for sub in host.subviews { if let found = textView(in: sub) { return found } }
        return nil
    }

    private func pressed(queued: Bool, approval: ApprovalShown?, busy: Bool) throws -> (done: [String], handled: Bool) {
        _ = NSApplication.shared
        var done: [String] = []
        let view = MessageBox(
            text: .constant(""), attachments: .constant([]), placeholder: "", canSend: false, turn: SendTurn(running: busy), focus: .constant(false),
            queued: queued, approval: approval, takeBackQueued: { done.append("queued") }, minimizeApproval: { done.append("card") }, stopTurn: { done.append("turn") },
            uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: {}, stop: {}
        ) { Text("Claude Code") }
        let host = NSHostingView(rootView: view.frame(width: 600))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        let text = try XCTUnwrap(textView(in: host))
        let handled = try XCTUnwrap(text.delegate?.textView?(text, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        return (done, handled)
    }

    func testEscapeInTheBoxDoesOneStepAndNeverStopsTheTurnWithAnApprovalWaiting() throws {
        let queued = try pressed(queued: true, approval: .open, busy: true)
        XCTAssertEqual(queued.done, ["queued"])
        XCTAssertTrue(queued.handled)
        let card = try pressed(queued: false, approval: .open, busy: true)
        XCTAssertEqual(card.done, ["card"])
        XCTAssertTrue(card.handled)
        let minimized = try pressed(queued: false, approval: .minimized, busy: true)
        XCTAssertEqual(minimized.done, [])
        XCTAssertFalse(minimized.handled)
        let turn = try pressed(queued: false, approval: nil, busy: true)
        XCTAssertEqual(turn.done, ["turn"])
        XCTAssertTrue(turn.handled)
        let idle = try pressed(queued: false, approval: nil, busy: false)
        XCTAssertEqual(idle.done, [])
        XCTAssertFalse(idle.handled)
    }
}

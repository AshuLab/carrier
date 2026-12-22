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

    private func pressed(queued: Bool, approval: ApprovalShown?, busy: Bool) throws -> [String] {
        _ = NSApplication.shared
        var done: [String] = []
        let view = MessageBox(
            text: .constant(""), attachments: .constant([]), placeholder: "", canSend: false, busy: busy, focus: .constant(false),
            queued: queued, approval: approval, takeBackQueued: { done.append("queued") }, stopTurn: { done.append("turn") },
            uploads: idleUploads, host: ServerChoice.thisMacID, send: {}
        ) { Text("Claude Code") }
        let host = NSHostingView(rootView: view.frame(width: 600))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        try XCTUnwrap(textView(in: host)).doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        return done
    }

    func testEscapeInTheBoxDoesOneStepAndNeverStopsTheTurnWithAnApprovalWaiting() throws {
        XCTAssertEqual(try pressed(queued: true, approval: .open, busy: true), ["queued"])
        XCTAssertEqual(try pressed(queued: false, approval: .open, busy: true), [])
        XCTAssertEqual(try pressed(queued: false, approval: nil, busy: true), ["turn"])
        XCTAssertEqual(try pressed(queued: false, approval: nil, busy: false), [])
    }
}

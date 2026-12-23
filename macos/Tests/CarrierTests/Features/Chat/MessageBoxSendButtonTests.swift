import AppKit
import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier

@MainActor
final class MessageBoxSendButtonTests: XCTestCase {
    private var window: NSWindow?

    private func textView(in host: NSView) -> PillTextView? {
        if let view = host as? PillTextView { return view }
        for sub in host.subviews { if let found = textView(in: sub) { return found } }
        return nil
    }

    private func pressedDuringATurn(files: [AttachedFile]) throws -> [String] {
        _ = NSApplication.shared
        var done: [String] = []
        let view = MessageBox(
            text: .constant(""), attachments: .constant(files), placeholder: "", canSend: false, turn: SendTurn(running: true), focus: .constant(false),
            uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: { done.append("send") }, stop: { done.append("stop") }
        ) { Text("Claude Code") }
        let host = NSHostingView(rootView: view.frame(width: 600, height: 300, alignment: .bottom))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        let text = try XCTUnwrap(textView(in: host))
        _ = text.delegate?.textView?(text, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        XCTAssertFalse(done.contains("stop"))
        done = []
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: 566, y: 34), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        return done
    }

    func testDuringATurnAttachmentsAloneMakeTheButtonSomethingOtherThanStop() throws {
        XCTAssertEqual(try pressedDuringATurn(files: []), ["stop"])
        let file = AttachedFile(path: "/w/notes.md", kind: .other)
        XCTAssertEqual(try pressedDuringATurn(files: [file]), [])
    }
}

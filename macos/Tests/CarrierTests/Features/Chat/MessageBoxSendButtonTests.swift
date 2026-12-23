import AppKit
import CarrierCore
import CarrierUI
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

    private func hostView<Content: View>(_ content: Content, size: CGSize = CGSize(width: 600, height: 300)) -> (NSWindow, NSHostingView<AnyView>) {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: AnyView(content.frame(width: size.width, height: size.height, alignment: .bottom)))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        return (window, host)
    }

    private func click(at point: NSPoint, in window: NSWindow) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
    }

    private func sendButtonSize(_ turn: SendTurn = SendTurn(), written: Bool, canSend: Bool? = nil) -> CGSize {
        let view = SendButton(turn: turn, written: written, canSend: canSend ?? written, send: {}, stop: {})
        return NSHostingView(rootView: view).fittingSize
    }

    private func pressedDuringATurn(files: [AttachedFile]) throws -> [String] {
        var done: [String] = []
        let view = MessageBox(
            text: .constant(""), attachments: .constant(files), placeholder: "", canSend: false, turn: SendTurn(running: true), focus: .constant(false),
            uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: { done.append("send") }, stop: { done.append("stop") }
        ) { Text("Claude Code") }
        let (window, host) = hostView(view)
        let text = try XCTUnwrap(textView(in: host))
        _ = text.delegate?.textView?(text, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        XCTAssertFalse(done.contains("stop"))
        done = []
        try click(at: NSPoint(x: 566, y: 34), in: window)
        return done
    }

    func testDuringATurnAttachmentsAloneMakeTheButtonSomethingOtherThanStop() throws {
        XCTAssertEqual(try pressedDuringATurn(files: []), ["stop"])
        let file = AttachedFile(path: "/w/notes.md", kind: .other)
        XCTAssertEqual(try pressedDuringATurn(files: [file]), [])
    }

    func testSendButtonShowsWordDropForAllThreeMidTurnModesAndFallsBackToQueue() {
        let circleOnly = CarrierButtonStyle.Size.large.height
        let idleSend = sendButtonSize(SendTurn(), written: true)
        let runningStop = sendButtonSize(SendTurn(running: true), written: false)
        XCTAssertEqual(idleSend.width, circleOnly, accuracy: 1)
        XCTAssertEqual(runningStop.width, circleOnly, accuracy: 1)

        let steer = sendButtonSize(SendTurn(running: true, whileWorking: .steer), written: true)
        let queue = sendButtonSize(SendTurn(running: true, whileWorking: .queue), written: true)
        let interrupt = sendButtonSize(SendTurn(running: true, whileWorking: .interrupt), written: true)
        XCTAssertGreaterThan(steer.width, circleOnly + 30)
        XCTAssertGreaterThan(queue.width, circleOnly + 30)
        XCTAssertGreaterThan(interrupt.width, steer.width)
        XCTAssertGreaterThan(interrupt.width, queue.width)

        // /command, older host without steer, and pending approval fall back from Steer to Queue
        let commandFallback = sendButtonSize(SendTurn(running: true, whileWorking: .steer, command: true), written: true)
        let olderHostFallback = sendButtonSize(SendTurn(running: true, whileWorking: .steer, canSteer: false), written: true)
        let approvalFallback = sendButtonSize(SendTurn(running: true, approval: true, whileWorking: .steer), written: true)
        XCTAssertEqual(commandFallback.width, queue.width, accuracy: 1)
        XCTAssertEqual(olderHostFallback.width, queue.width, accuracy: 1)
        XCTAssertEqual(approvalFallback.width, queue.width, accuracy: 1)
    }

    func testDuringATurnEachWhileWorkingModeSendsOnClickFromCircleAndWordDrop() throws {
        let turns = [
            SendTurn(running: true, whileWorking: .steer),
            SendTurn(running: true, whileWorking: .queue),
            SendTurn(running: true, whileWorking: .interrupt),
            SendTurn(running: true, whileWorking: .steer, command: true),
            SendTurn(running: true, whileWorking: .steer, canSteer: false),
            SendTurn(running: true, approval: true, whileWorking: .steer),
        ]
        for turn in turns {
            var done: [String] = []
            let view = MessageBox(
                text: .constant("focus on tests"), attachments: .constant([]), placeholder: "", canSend: true, turn: turn, focus: .constant(false),
                uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: { done.append("send") }, stop: { done.append("stop") }
            ) { Text("Claude Code") }
            let (window, _) = hostView(view)
            // Circle click sends
            try click(at: NSPoint(x: 566, y: 34), in: window)
            XCTAssertEqual(done, ["send"], "Circle click should send for \(turn)")
            // Word drop click is part of the same single button
            done = []
            try click(at: NSPoint(x: 525, y: 34), in: window)
            XCTAssertEqual(done, ["send"], "Word drop click should send for \(turn)")
        }
    }

    func testDuringATurnDisabledSendButtonIgnoresClicksForAllMidTurnModes() throws {
        let file = AttachedFile(path: "/w/notes.md", kind: .other)
        for mode in WhileWorking.allCases {
            var done: [String] = []
            let view = MessageBox(
                text: .constant(""), attachments: .constant([file]), placeholder: "", canSend: false,
                turn: SendTurn(running: true, whileWorking: mode), focus: .constant(false),
                uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: { done.append("send") }, stop: { done.append("stop") }
            ) { Text("Claude Code") }
            let (window, _) = hostView(view)
            try click(at: NSPoint(x: 566, y: 34), in: window)
            XCTAssertEqual(done, [], "Disabled \(mode) button should ignore clicks")
        }
    }

    func testQueuedMessageBarOmitsSendNowWhenNil() {
        let withSendNow = NSHostingView(rootView: QueuedMessageBar(text: "hi", edit: {}, sendNow: {}, remove: {}).fixedSize()).fittingSize
        let withoutSendNow = NSHostingView(rootView: QueuedMessageBar(text: "hi", edit: {}, sendNow: nil, remove: {}).fixedSize()).fittingSize
        XCTAssertGreaterThan(withSendNow.width, withoutSendNow.width + 40)
    }
}

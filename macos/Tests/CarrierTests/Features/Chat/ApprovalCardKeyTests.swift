import AppKit
import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier
@testable import CarrierUI

@MainActor @Observable
private final class Held {
    var draft = ApprovalAnswer()
}

@MainActor
final class ApprovalCardKeyTests: XCTestCase {
    private var window: NSWindow?
    private let held = Held()
    private var answered: [String] = []
    private var typed = ""
    private var sent = 0

    private func textView(in host: NSView) -> PillTextView? {
        if let view = host as? PillTextView { return view }
        for sub in host.subviews { if let found = textView(in: sub) { return found } }
        return nil
    }

    private func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2)) }

    private func waited() { held.draft.show(now: .distantPast) }

    private func shown(_ fixture: String = "permission") throws -> PillTextView {
        _ = NSApplication.shared
        let card = try XCTUnwrap(ApprovalCard.fixture(fixture))
        let view = VStack {
            ApprovalCardView(
                card: card, behind: 0, draft: Bindable(held).draft, answering: false, takesCommandReturn: typed.isEmpty,
                answer: { _, choice, _ in self.answered.append(choice) }
            ) { Text($0) }
            MessageBox(
                text: Binding(get: { self.typed }, set: { self.typed = $0 }), attachments: .constant([]), placeholder: "", canSend: false, focus: .constant(true),
                uploads: idleUploads, host: ServerChoice.thisMacID, attachNotice: .constant(nil), send: { self.sent += 1 }
            ) { Text("Claude Code") }
        }
        let host = NSHostingView(rootView: view.frame(width: 600, height: 600, alignment: .top))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 600)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        settle()
        let text = try XCTUnwrap(textView(in: host))
        window.orderFrontRegardless()
        window.makeFirstResponder(text)
        settle()
        waited()
        return text
    }

    private func press(_ characters: String, _ plain: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags, repeated: Bool = false) throws {
        let window = try XCTUnwrap(self.window)
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: plain, isARepeat: repeated, keyCode: code
        ))
        NSApp.postEvent(event, atStart: true)
        let next = try XCTUnwrap(NSApp.nextEvent(matching: .keyDown, until: Date(timeIntervalSinceNow: 1), inMode: .default, dequeue: true))
        if window.performKeyEquivalent(with: next) == false { window.firstResponder?.keyDown(with: next) }
        settle()
    }

    func testControlAndADigitAnswersFromTheMessageBoxAndOptionTypesItsCharacter() throws {
        let text = try shown()
        try press("@", "2", 19, .option)
        XCTAssertEqual(answered, [])
        XCTAssertEqual(text.string, "@")
        try press("1", "1", 18, .control, repeated: true)
        XCTAssertEqual(answered, [])
        try press("1", "1", 18, .control)
        XCTAssertEqual(answered, ["accept"])
    }

    func testOnAMinimizedCardControlOneOnlyOpensItAndTheHeldKeyDoesNotAnswer() throws {
        held.draft.minimized = true
        _ = try shown()
        try press("2", "2", 19, .control)
        XCTAssertEqual(answered, [])
        XCTAssertTrue(held.draft.minimized)
        try press("1", "1", 18, .control)
        XCTAssertFalse(held.draft.minimized)
        held.draft.show()
        try press("1", "1", 18, .control)
        XCTAssertEqual(answered, [])
        waited()
        try press("1", "1", 18, .control, repeated: true)
        XCTAssertEqual(answered, [])
        try press("1", "1", 18, .control)
        XCTAssertEqual(answered, ["accept"])
    }

    private func commandReturnOnAQuestion(sendKey: SendKey, box: String) throws {
        let kept = UserDefaults.standard.object(forKey: Preference.chatSendKey.name)
        UserDefaults.standard.set(sendKey.rawValue, forKey: Preference.chatSendKey.name)
        defer { UserDefaults.standard.set(kept, forKey: Preference.chatSendKey.name) }
        let card = try XCTUnwrap(ApprovalCard.fixture("question"))
        held.draft = ApprovalAnswer()
        held.draft.step = card.questions.count - 1
        held.draft.picked = [card.questions.count - 1: [0]]
        (answered, typed, sent) = ([], box, 0)
        _ = try shown("question")
        try press("\r", "\r", 36, .command)
    }

    func testCommandReturnIsTheCardsOnlyWhileTheMessageBoxIsEmpty() throws {
        for sendKey in SendKey.allCases {
            try commandReturnOnAQuestion(sendKey: sendKey, box: "")
            XCTAssertEqual(answered.count, 1, "\(sendKey)")
            XCTAssertEqual(sent, 0, "\(sendKey)")
            try commandReturnOnAQuestion(sendKey: sendKey, box: "next")
            XCTAssertEqual(answered, [], "\(sendKey)")
            XCTAssertEqual(sent, sendKey == .commandReturn ? 1 : 0, "\(sendKey)")
        }
    }

    private func click(x: CGFloat, fromTop: CGFloat) throws {
        let window = try XCTUnwrap(self.window)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: 600 - fromTop), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        settle()
    }

    func testAClickOnTheChevronMinimizesAndOneOnTheLineOpensWithoutAnswering() throws {
        _ = try shown()
        try click(x: 579, fromTop: 25)
        XCTAssertTrue(held.draft.minimized)
        try click(x: 579, fromTop: 22)
        XCTAssertFalse(held.draft.minimized)
        XCTAssertEqual(answered, [])
    }
}

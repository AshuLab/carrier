import AppKit
import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier

@MainActor @Observable
private final class Typed {
    var text = ""
    @ObservationIgnored var list = CGFloat.zero
    @ObservationIgnored var sent = 0
}

private struct TypedBox: View {
    @Bindable var typed: Typed

    var body: some View {
        MessageBox(
            text: $typed.text, attachments: .constant([]), placeholder: "", canSend: typed.text.isEmpty == false, focus: .constant(true),
            commands: [ChatCommand(id: "compact", name: "compact", description: "")], uploads: idleUploads, host: ServerChoice.thisMacID,
            attachNotice: .constant(nil), floating: { typed.list = $0.height }, send: { typed.sent += 1 }
        ) { Text("Claude Code") }
        .frame(width: 600, height: 500, alignment: .bottom)
    }
}

@MainActor
final class MessageBoxListTests: XCTestCase {
    private var window: NSWindow?

    private func textView(in host: NSView) -> PillTextView? {
        if let view = host as? PillTextView { return view }
        for sub in host.subviews { if let found = textView(in: sub) { return found } }
        return nil
    }

    private func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3)) }

    func testACommandThatWasSentAndStaysInTheBoxDoesNotOpenTheListAgainUntilItIsTypedAnew() throws {
        _ = NSApplication.shared
        let typed = Typed()
        let host = NSHostingView(rootView: TypedBox(typed: typed))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 500)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        host.layoutSubtreeIfNeeded()
        settle()
        let text = try XCTUnwrap(textView(in: host))
        window.makeFirstResponder(text)
        func type(_ words: String) {
            text.insertText(words, replacementRange: NSRange(location: 0, length: (text.string as NSString).length))
            settle()
        }

        type("/compact")
        XCTAssertGreaterThan(typed.list, 0)
        type("/compact ")
        XCTAssertEqual(typed.list, 0)
        _ = text.delegate?.textView?(text, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        settle()
        XCTAssertEqual(typed.sent, 1)
        XCTAssertEqual(typed.text, "/compact")
        XCTAssertEqual(typed.list, 0)
        type("")
        type("/compact")
        XCTAssertGreaterThan(typed.list, 0)
    }
}

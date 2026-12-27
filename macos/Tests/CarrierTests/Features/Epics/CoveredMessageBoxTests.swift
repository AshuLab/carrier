import AppKit
import CarrierCore
import Observation
import SwiftUI
import XCTest
@testable import Carrier

@Observable @MainActor fileprivate final class Cover {
    var on = false
    var focus = false
}

fileprivate struct CoverableBox: View {
    @Bindable var cover: Cover
    var body: some View {
        CommandTextView(text: .constant(""), cursor: .constant(0), focus: $cover.focus, placeholder: "", minLines: 2, commands: [], onKey: { _ in false })
            .frame(width: 400)
            .covered(by: cover.on)
    }
}

@MainActor
final class CoveredMessageBoxTests: XCTestCase {
    private func textView(in host: NSView) -> PillTextView? {
        if let view = host as? PillTextView { return view }
        return host.subviews.lazy.compactMap { self.textView(in: $0) }.first
    }

    private func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }

    /// The timeline stays mounted under an agent's page: its box must not keep the keyboard, take it back or stay readable.
    func testABoxUnderAnotherPageHoldsNoKeyboard() throws {
        let cover = Cover()
        let host = NSHostingView(rootView: CoverableBox(cover: cover))
        host.frame = NSRect(x: 0, y: 0, width: 400, height: 100)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let view = try XCTUnwrap(textView(in: host))
        XCTAssertTrue(window.makeFirstResponder(view))

        cover.on = true
        wait()
        XCTAssertFalse(window.firstResponder === view)
        XCTAssertTrue(view.isHiddenOrHasHiddenAncestor)

        cover.focus = true
        wait()
        XCTAssertFalse(window.firstResponder === view)

        cover.on = false
        cover.focus = true
        wait()
        XCTAssertFalse(view.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(window.firstResponder === view)
    }
}

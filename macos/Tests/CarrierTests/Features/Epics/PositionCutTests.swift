import AppKit
@testable import CarrierUI
import SwiftUI
import Testing

/// What a row of a disagreement says about its position at this width.
@MainActor private func cut(_ detail: String, width: CGFloat, open: Bool = false) async throws -> Bool {
    var said: Bool?
    let row = NumberedOptionRow(index: 0, label: "Go with the reviewer", detail: detail, chosen: false, controlDown: false, hovered: .constant(nil), detailLines: 4, detailOpen: open, onCut: { said = $0 }) {}
    let host = NSHostingView(rootView: row.frame(width: width))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 600), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.close() }
    for _ in 0..<5 {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
    }
    return try #require(said)
}

@MainActor @Test func aPositionSaysItIsCutByWhatItsColumnHoldsAndNotByItsLength() async throws {
    let words = "Clients still read the old column, so dropping it now breaks them until they update."
    #expect(try await cut(words, width: 700) == false)
    #expect(try await cut(words, width: 150))
    #expect(try await cut(words, width: 150, open: true), "open, it can still be closed")
}

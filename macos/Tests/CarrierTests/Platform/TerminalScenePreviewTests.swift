import AppKit
import SwiftUI
import Testing

@testable import Carrier

@MainActor
@Suite struct TerminalScenePreviewTests {
    /// The preview is drawn at the width it measures: one that comes out wider than its room (the glass rim round it, once) measures more, is drawn wider again and never ends.
    @Test func thePreviewIsNeverWiderThanTheRoomItIsGiven() async throws {
        let measured = Measured()
        let host = NSHostingView(rootView: Probe(measured: measured))
        host.frame = NSRect(x: 0, y: 0, width: 700, height: 500)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for _ in 0..<20 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(measured.widest > 0 && measured.widest <= 700, "the preview grew to \(measured.widest) pt in 700")
    }
}

@MainActor @Observable private final class Measured {
    var widest: CGFloat = 0
    /// Takes the preview away once it has run away, so that a failure ends instead of looping.
    var runaway = false
}

private struct Probe: View {
    let measured: Measured

    var body: some View {
        Group {
            if measured.runaway == false {
                TerminalScenePreview(screen: .colors)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) {
                        measured.widest = max(measured.widest, $0)
                        if $0 > 800 { measured.runaway = true }
                    }
            }
        }
        .frame(width: 700)
    }
}

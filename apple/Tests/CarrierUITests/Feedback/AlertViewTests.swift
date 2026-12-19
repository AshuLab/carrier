import CarrierUI
import SwiftUI
import Testing

@MainActor
@Suite struct AlertViewTests {
    /// The window asks the smallest size of what it holds with no width: an alert that grows without end there pushes the window's content off screen.
    @Test func staysShortWithNoWidth() {
        let alert = AlertView(.warning, title: "Start Fleet needs carrier", line: "This app has no engine inside. Install carrier with Homebrew, or choose one on the Server page.")
            .actions { Button("Check again") {} }
        #if os(macOS)
        let height = NSHostingController(rootView: alert).sizeThatFits(in: CGSize(width: 0, height: 10_000)).height
        #else
        let height = UIHostingController(rootView: alert).sizeThatFits(in: CGSize(width: 0, height: 10_000)).height
        #endif
        #expect(height < 300)
    }
}

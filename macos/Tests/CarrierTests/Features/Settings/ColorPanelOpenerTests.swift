import AppKit
import Testing
@testable import Carrier

/// The Mac's color panel is one object the whole app shares: a row that opens it must not be told about a color the panel only showed.
@MainActor @Suite struct ColorPanelOpenerTests {
    @Test func showingAColorDoesNotCountAsAPickForTheRowThatOpenedThePanelBefore() {
        var first: [NSColor] = [], second: [NSColor] = []
        ColorPanelOpener.shared.open(color: .red) { first.append($0) }
        ColorPanelOpener.shared.open(color: .blue) { second.append($0) }
        #expect(first.isEmpty, "the first row came out picked with the color the second row opened on")
        #expect(second.isEmpty, "showing a color is not a pick")
        // a color the panel takes after that (the person's pick; setting it is how the test makes one) reaches the row that opened it last, and only that one
        NSColorPanel.shared.color = .green
        #expect(first.isEmpty && second.count == 1)
        NSColorPanel.shared.orderOut(nil)
    }
}

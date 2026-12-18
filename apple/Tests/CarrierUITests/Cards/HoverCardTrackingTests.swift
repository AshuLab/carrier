#if os(macOS) // macOS only: `HoverCard` tracks the pointer with AppKit
import SwiftUI
import Testing

@testable import CarrierUI

@MainActor
struct HoverCardTrackingTests {
    @Test func thePointerOnTheCardIsReported() {
        let owner = NSTrackingArea.CardOwner()
        var onCard: [Bool] = []
        owner.onCard = { onCard.append($0) }
        let event = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        owner.perform(NSSelectorFromString("mouseEntered:"), with: event)
        owner.perform(NSSelectorFromString("mouseExited:"), with: event)
        #expect(onCard == [true, false])
    }
}
#endif

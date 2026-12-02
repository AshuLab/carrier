import SwiftUI
import Testing

@testable import CarrierUI

@MainActor
struct HoverCardTrackingTests {
    /// AppKit tells a tracking area's owner `mouseEntered:` and `mouseExited:`; an owner that is not a responder must answer to exactly those
    /// selectors, or the message raises and the card never learns the pointer is on it.
    @Test func theCardsOwnerAnswersTheSelectorsAppKitSends() {
        let owner = HoverCardPopover<EmptyView>.Coordinator()
        #expect(owner.responds(to: NSSelectorFromString("mouseEntered:")))
        #expect(owner.responds(to: NSSelectorFromString("mouseExited:")))
    }

    @Test func thePointerOnTheCardIsReported() {
        let owner = HoverCardPopover<EmptyView>.Coordinator()
        var onCard: [Bool] = []
        owner.onCard = { onCard.append($0) }
        let event = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        owner.perform(NSSelectorFromString("mouseEntered:"), with: event)
        owner.perform(NSSelectorFromString("mouseExited:"), with: event)
        #expect(onCard == [true, false])
    }
}

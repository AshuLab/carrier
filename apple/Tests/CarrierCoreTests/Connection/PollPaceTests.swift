import Foundation
import Testing
@testable import CarrierCore

@Test func whatServesOnlyTheWindowPausesWhileNobodyCanSeeItAndNeverForAMinute() {
    let pace = PollPace()
    pace.set(.focused, lowPower: false)
    #expect(pace.windowSeconds == PollPace.attentiveSeconds)
    pace.set(.visible, lowPower: false)
    #expect(pace.windowSeconds == PollPace.backgroundSeconds)
    pace.set(.visible, lowPower: true)
    #expect(pace.windowSeconds == PollPace.lowPowerSeconds)
    for state in [ViewingState.hidden, .asleep] {
        pace.set(state, lowPower: false)
        #expect(pace.windowSeconds == conversationPause && pace.windowSeconds < 60, "\(state)")
    }
}


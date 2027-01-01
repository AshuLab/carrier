import Foundation
import Synchronization
import Testing
@testable import CarrierCore

@MainActor @Test func viewingTellsThePaceAndEveryoneWatchingOnlyWhenSomethingChanged() {
    let viewing = Viewing()
    let pace = PollPace()
    let changes = Mutex(0)
    func watch() {
        withObservationTracking {
            _ = viewing.state
            _ = viewing.lowPower
        } onChange: { changes.withLock { $0 += 1 } }
    }

    #expect(viewing.state == .hidden && viewing.animates == false)
    watch()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: pace)
    #expect(changes.withLock { $0 } == 1 && viewing.state == .focused && viewing.animates)
    #expect(pace.seconds == PollPace.attentiveSeconds && pace.looking)

    // the same inputs again: nobody is told
    watch()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: pace)
    #expect(changes.withLock { $0 } == 1)

    // Low Power alone is a change, and it reaches the pace
    viewing.update(appActive: false, windowShown: false, asleep: false, lowPower: true, pace: pace)
    #expect(changes.withLock { $0 } == 2 && viewing.state == .hidden && viewing.lowPower && viewing.animates == false)
    #expect(pace.seconds == PollPace.lowPowerSeconds && pace.looking == false)
}

@Test func theMenuIconMovesOnlyWhenTheSettingIsOnTheMacIsAwakeAndNeitherLowPowerNorReduceMotionIsOn() {
    // the window being hidden does not stop it: it is there to be seen with the window closed
    for state in [ViewingState.focused, .visible, .hidden] {
        #expect(iconAnimates(setting: true, state: state, lowPower: false, reduceMotion: false), "\(state)")
        #expect(iconAnimates(setting: true, state: state, lowPower: true, reduceMotion: false) == false, "\(state) in Low Power")
        #expect(iconAnimates(setting: false, state: state, lowPower: false, reduceMotion: false) == false, "\(state) switched off")
        #expect(iconAnimates(setting: true, state: state, lowPower: false, reduceMotion: true) == false, "\(state) with Reduce Motion")
    }
    #expect(iconAnimates(setting: true, state: .asleep, lowPower: false, reduceMotion: false) == false)
}

@MainActor @Test func lastSeenReadsNothingWhileNobodyCanSeeAndTheLiveValueAgainAfter() {
    let shown = LastSeen<Int>()
    var reads = 0
    func live() -> Int { reads += 1; return reads }

    // nothing was shown yet: the first value is read even before the window is on screen
    #expect(shown.value(seen: false, live) == 1)
    #expect(shown.value(seen: false, live) == 1 && reads == 1)
    #expect(shown.value(seen: true, live) == 2)
    #expect(shown.value(seen: false, live) == 2 && reads == 2)
    #expect(shown.value(seen: true, live) == 3)
}

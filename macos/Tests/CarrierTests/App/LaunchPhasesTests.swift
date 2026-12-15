import Testing
@testable import Carrier

@MainActor private final class Order {
    var ran: [String] = []
}

@MainActor @Test func theRunLoopFiresItAfterTheWindowIsOrderedAndTheTimerOfAWindowlessLaunchDoesNotRunItTwice() async {
    let phases = LaunchPhases()
    let order = Order()
    phases.afterFirstFrame { order.ran.append("drawn") }
    phases.windowOrdered()
    // the observer runs when the main run loop is about to sleep: no clock is asserted, only that it comes
    for _ in 0..<15000 where phases.drawn == false { try? await Task.sleep(for: .milliseconds(2)) }
    #expect(phases.drawn && order.ran == ["drawn"])
    phases.fire()
    #expect(order.ran == ["drawn"])
}

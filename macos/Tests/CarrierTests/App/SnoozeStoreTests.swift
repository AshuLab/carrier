import CarrierCore
import Foundation
import Testing
@testable import Carrier

@MainActor private func store(_ defaults: UserDefaults) -> SnoozeStore { SnoozeStore(store: SidebarStore(defaults: defaults)) }

@MainActor @Test func aSnoozeForATimeThatIsNotInTheFutureIsRefused() {
    let name = "carrier-snooze-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let snoozes = store(defaults)
    var told = 0
    snoozes.changed = { told += 1 }
    snoozes.snooze(SessionKey(thisMac: "a"), until: Date().addingTimeInterval(-60))
    snoozes.snooze(SessionKey(thisMac: "b"), until: Date())
    #expect(snoozes.entries.isEmpty && told == 0, "nothing is kept or told, so the row is not asked to leave")
    #expect(SidebarStore(defaults: defaults).snoozed.isEmpty)
}

@MainActor @Test func aSnoozeIsKeptToldAndWokenAndSurvivesALaunch() {
    let name = "carrier-snooze-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let snoozes = store(defaults)
    var told = 0
    snoozes.changed = { told += 1 }
    let until = Date().addingTimeInterval(3600)
    snoozes.snooze(SessionKey(thisMac: "a"), until: until)
    #expect(told == 1 && snoozes.entries.keys.contains(SessionKey(thisMac: "a")))
    // a new launch reads the same snoozes, to the second
    #expect(store(defaults).entries[SessionKey(thisMac: "a")].map { Int($0.timeIntervalSince1970) } == Int(until.timeIntervalSince1970))
    snoozes.wake(SessionKey(thisMac: "a"))
    #expect(told == 2 && snoozes.entries.isEmpty && store(defaults).entries.isEmpty)
    snoozes.wake(SessionKey(thisMac: "a"))
    #expect(told == 2, "waking what is not snoozed tells nothing")
}

@MainActor @Test func settlingKeepsWhatHoldsWithoutTellingAnyone() {
    let name = "carrier-snooze-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let snoozes = store(defaults)
    snoozes.snooze(SessionKey(thisMac: "a"), until: Date().addingTimeInterval(3600))
    snoozes.snooze(SessionKey(thisMac: "b"), until: Date().addingTimeInterval(7200))
    var told = 0
    snoozes.changed = { told += 1 }
    snoozes.settle(snoozes.entries.filter { $0.key == SessionKey(thisMac: "b") })
    #expect(Set(snoozes.entries.keys) == [SessionKey(thisMac: "b")] && Set(store(defaults).entries.keys) == [SessionKey(thisMac: "b")] && told == 0)
}

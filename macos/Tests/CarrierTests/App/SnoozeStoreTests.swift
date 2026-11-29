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
    snoozes.snooze("a", until: Date().addingTimeInterval(-60))
    snoozes.snooze("b", until: Date())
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
    snoozes.snooze("a", until: until)
    #expect(told == 1 && snoozes.entries.keys.contains("a"))
    // a new launch reads the same snoozes, to the second
    #expect(store(defaults).entries["a"].map { Int($0.timeIntervalSince1970) } == Int(until.timeIntervalSince1970))
    snoozes.wake("a")
    #expect(told == 2 && snoozes.entries.isEmpty && store(defaults).entries.isEmpty)
    snoozes.wake("a")
    #expect(told == 2, "waking what is not snoozed tells nothing")
}

@MainActor @Test func settlingKeepsWhatHoldsWithoutTellingAnyone() {
    let name = "carrier-snooze-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let snoozes = store(defaults)
    snoozes.snooze("a", until: Date().addingTimeInterval(3600))
    snoozes.snooze("b", until: Date().addingTimeInterval(7200))
    var told = 0
    snoozes.changed = { told += 1 }
    snoozes.settle(snoozes.entries.filter { $0.key == "b" })
    #expect(Set(snoozes.entries.keys) == ["b"] && Set(store(defaults).entries.keys) == ["b"] && told == 0)
}

import Foundation
import Testing

@testable import CarrierCore

@Suite("The iPhone app's lock") struct AppLockTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    func rule(_ delay: LockDelay = .oneMinute, enabled: Bool = true, hasServers: Bool = true) -> LockRule { LockRule(enabled: enabled, delay: delay, hasServers: hasServers) }

    @Test("a cold launch is locked while the setting is on, and not when it is off") func cold() {
        #expect(rule().locks(leftAt: nil, now: t0))
        #expect(rule(enabled: false).locks(leftAt: nil, now: t0) == false)
        #expect(LockGate(rule: rule(enabled: false), now: t0).locked == false)
    }

    @Test("it locks once the time away reaches the delay", arguments: LockDelay.allCases) func delays(_ delay: LockDelay) {
        let rule = rule(delay)
        #expect(rule.locks(leftAt: t0, now: t0.addingTimeInterval(delay.seconds)))
        if delay.seconds > 0 { #expect(rule.locks(leftAt: t0, now: t0.addingTimeInterval(delay.seconds - 1)) == false) }
    }

    @Test("the delays are immediately, 1, 5, 15 minutes and 1 hour") func choices() {
        #expect(LockDelay.allCases.map(\.seconds) == [0, 60, 300, 900, 3600])
    }

    @Test("a setting that is off never locks, however long it was away") func off() {
        #expect(rule(enabled: false).locks(leftAt: t0, now: t0.addingTimeInterval(86400)) == false)
    }

    @Test("a clock that went back locks") func clockBack() {
        #expect(rule(.oneHour).locks(leftAt: t0, now: t0.addingTimeInterval(-1)))
        #expect(rule(.oneHour).locks(leftAt: t0, now: t0.addingTimeInterval(-86400)))
    }

    @Test("the setting is on for 1 minute by default, and kept") func preference() {
        let defaults = UserDefaults(suiteName: "carrier.lock.\(UUID())")!
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.lockRequired)
        #expect(preferences.lockDelay == .oneMinute)
        preferences.lockRequired = false
        preferences.lockDelay = .fiveMinutes
        #expect(AppPreferences(defaults: defaults).lockRequired == false)
        #expect(AppPreferences(defaults: defaults).lockDelay == .fiveMinutes)
    }

    @Test("with no server there is nothing to protect: no cold launch and no return locks, however long it was away") func noServers() {
        let none = rule(.immediately, hasServers: false)
        #expect(none.applies == false)
        #expect(none.locks(leftAt: nil, now: t0) == false)
        #expect(none.locks(leftAt: t0, now: t0.addingTimeInterval(86400)) == false)
        var gate = LockGate(rule: none, now: t0)
        #expect(gate.locked == false)
        gate.wentToBackground(at: t0)
        gate.becameActive(rule: none, now: t0.addingTimeInterval(86400))
        #expect(gate.locked == false)
    }

    @Test("a first server added while the app is open locks the next return past the delay, and removing the last one stops it") func firstServer() {
        var gate = LockGate(rule: rule(hasServers: false), now: t0)
        #expect(gate.locked == false)
        gate.wentToBackground(at: t0.addingTimeInterval(10))
        gate.becameActive(rule: rule(hasServers: true), now: t0.addingTimeInterval(30))
        #expect(gate.locked == false)
        gate.wentToBackground(at: t0.addingTimeInterval(40))
        gate.becameActive(rule: rule(hasServers: true), now: t0.addingTimeInterval(101))
        #expect(gate.locked)
        let asked = gate.takeAsk()
        #expect(asked)
        gate.unlock()
        gate.wentToBackground(at: t0.addingTimeInterval(200))
        gate.becameActive(rule: rule(hasServers: false), now: t0.addingTimeInterval(9000))
        #expect(gate.locked == false)
    }

    @Test("a return before the delay does not lock; after it, it locks and asks once") func gateReturn() {
        var gate = LockGate(rule: rule(enabled: false), now: t0)
        gate.wentToBackground(at: t0)
        gate.becameActive(rule: rule(), now: t0.addingTimeInterval(30))
        #expect(gate.locked == false)
        gate.wentToBackground(at: t0)
        gate.becameActive(rule: rule(), now: t0.addingTimeInterval(61))
        #expect(gate.locked)
        let asked = gate.takeAsk()
        #expect(asked)
        let again = gate.takeAsk()
        #expect(again == false)
    }

    @Test("the scene turning active after the Face ID sheet closed does not ask again, but a return from the background does") func noLoop() {
        var gate = LockGate(rule: rule(), now: t0)
        let asked = gate.takeAsk()
        #expect(asked)
        // the sheet closed with a cancel: inactive, then active, never in the background
        gate.becameActive(rule: rule(), now: t0)
        #expect(gate.locked)
        let again = gate.takeAsk()
        #expect(again == false)
        gate.wentToBackground(at: t0)
        gate.becameActive(rule: rule(), now: t0.addingTimeInterval(5))
        #expect(gate.locked)
        let askedOnReturn = gate.takeAsk()
        #expect(askedOnReturn)
    }

    @Test("an inactive scene alone (Control Center) never locks, even with no delay") func inactiveOnly() {
        var gate = LockGate(rule: rule(.immediately, enabled: false), now: t0)
        gate.becameActive(rule: rule(.immediately), now: t0.addingTimeInterval(10))
        #expect(gate.locked == false)
    }

    @Test("the first time in the background counts, a second one does not move it") func firstBackground() {
        var gate = LockGate(rule: rule(enabled: false), now: t0)
        gate.wentToBackground(at: t0)
        gate.wentToBackground(at: t0.addingTimeInterval(50))
        gate.becameActive(rule: rule(), now: t0.addingTimeInterval(61))
        #expect(gate.locked)
    }

    @Test("a clock that went back locks through the gate too, and unlocking clears the ask") func gateClockBack() {
        var gate = LockGate(rule: rule(enabled: false), now: t0)
        gate.wentToBackground(at: t0)
        gate.becameActive(rule: rule(.oneHour), now: t0.addingTimeInterval(-60))
        #expect(gate.locked)
        gate.unlock()
        #expect(gate.locked == false)
        let again = gate.takeAsk()
        #expect(again == false)
    }
}

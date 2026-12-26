@testable import CarrierCore
import Foundation
import Testing

@Test func theShortcutsOfACallAreKeptClearedAndToldApart() throws {
    let name = "call-shortcut-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let preferences = AppPreferences(defaults: defaults)
    // Call has none until the person records one: its keys would be taken from every app all the time
    #expect(CallAction.allCases.map { preferences.callShortcut($0)?.text } == [nil, "⌥⇧ M", "⌥⇧ H"])
    preferences.setCallShortcut(.call, DictationShortcut(stored: "6:8:C"))
    let (call, mute) = (try #require(preferences.callShortcut(.call)), try #require(preferences.callShortcut(.mute)))
    // Call and Hang up are never live together, so one combination may do both
    #expect(preferences.callsUse(call, besides: .hangUp) == false)
    #expect(preferences.callsUse(mute, besides: .hangUp) && preferences.callsUse(mute) && preferences.callsUse(mute, besides: .mute) == false)
    preferences.setCallShortcut(.mute, nil)
    #expect(preferences.callShortcut(.mute) == nil && preferences.callsUse(mute) == false)
}

@testable import CarrierCore
import Foundation
import Testing

@Test func theShortcutsOfACallAreKeptClearedAndToldApart() throws {
    let name = "call-shortcut-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let preferences = AppPreferences(defaults: defaults)
    #expect(CallAction.allCases.map { preferences.callShortcut($0)?.text } == ["⌥⇧ C", "⌥⇧ M", "⌥⇧ H"])
    let (call, mute) = (try #require(preferences.callShortcut(.call)), try #require(preferences.callShortcut(.mute)))
    // Call and Hang up are never live together, so one combination may do both
    #expect(preferences.callsUse(call, besides: .hangUp) == false)
    #expect(preferences.callsUse(mute, besides: .hangUp) && preferences.callsUse(mute) && preferences.callsUse(mute, besides: .mute) == false)
    preferences.setCallShortcut(.mute, nil)
    #expect(preferences.callShortcut(.mute) == nil && preferences.callsUse(mute) == false)
}

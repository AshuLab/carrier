import CarrierCore
import SwiftUI
import Testing
@testable import Carrier

private func scratch() -> UserDefaults { UserDefaults(suiteName: "storage-\(UUID().uuidString)")! }

@Test func anOptionalPreferenceIsNilWhileNoneIsSavedAndTakesTheSavedValueOutForNil() {
    let defaults = scratch()
    let translucent = AppStorage(Preference.appearanceTranslucent, store: defaults)
    let family = AppStorage(Preference.terminalFontFamily, store: defaults)
    let theme = AppStorage(Preference.terminalTheme, store: defaults)
    #expect(translucent.wrappedValue == nil && family.wrappedValue == nil && theme.wrappedValue == nil)
    translucent.wrappedValue = false
    family.wrappedValue = "Menlo"
    theme.wrappedValue = .ocean
    #expect(translucent.wrappedValue == false && family.wrappedValue == "Menlo" && theme.wrappedValue == .ocean)
    #expect(defaults.string(forKey: Preference.terminalTheme.name) == "ocean")
    translucent.wrappedValue = nil
    family.wrappedValue = nil
    theme.wrappedValue = nil
    #expect(defaults.object(forKey: Preference.appearanceTranslucent.name) == nil)
    #expect(defaults.object(forKey: Preference.terminalFontFamily.name) == nil)
    #expect(defaults.object(forKey: Preference.terminalTheme.name) == nil)
}


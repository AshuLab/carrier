import Foundation
import Testing

@testable import CarrierCore

private func freshDefaults() -> UserDefaults {
    let suite = "palette-app-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

private func listed(_ carrier: PaletteCarrier, _ language: (bundle: Bundle, locale: Locale) = english, table: ShortcutTable? = nil) -> [PaletteRow] {
    let input = PaletteInput(table: table ?? ShortcutTable(defaults: freshDefaults()), bundle: language.bundle, locale: language.locale)
    var withCarrier = input
    withCarrier.carrier = carrier
    return paletteRows("", input: withCarrier).filter { $0.id.hasPrefix("carrier.") || $0.id.hasPrefix("appAction.") }
}

@Test func whileCarrierRunsThePaletteListsItsControlsAndTheAppActionsWithNoKeys() {
    let rows = listed(.running(paused: false))
    #expect(rows.map(\.title) == ["Pause intake", "Check GitHub now", "Stop Carrier", "Keep the Mac awake for one hour", "Dictate now", "Switch light and dark theme"])
    #expect(rows.map(\.key) == Array(repeating: nil, count: 6))
}

@Test func theControlsFollowTheEnginesState() {
    #expect(listed(.running(paused: true)).prefix(3).map(\.title) == ["Resume intake", "Check GitHub now", "Stop Carrier"])
    #expect(listed(.stopped).map(\.title).prefix(2) == ["Start Carrier", "Keep the Mac awake for one hour"])
    #expect(listed(.stopped).count == 4)
    #expect(listed(.running(paused: false)).map(\.id).contains("carrier.startOrStop"))
    #expect(listed(.stopped).map(\.id).contains("carrier.startOrStop"))
}

@Test func theyAreNamedInSpanish() {
    #expect(listed(.running(paused: false), spanish).map(\.title) == [
        "Pausar la admisión", "Comprobar GitHub ahora", "Detener Carrier", "Mantener el Mac despierto durante una hora", "Dictar ahora", "Cambiar entre el tema claro y el oscuro",
    ])
    #expect(listed(.stopped, spanish).first?.title == "Iniciar Carrier")
}

@Test func aKeyTheCarrierControlsHaveInTheTableIsShown() {
    let table = ShortcutTable(defaults: freshDefaults())
    table.set(KeyCombo(key: "p", modifiers: [.command, .option]), for: .pauseOrResume)
    let rows = listed(.running(paused: false), table: table)
    #expect(rows.first { $0.id == "carrier.pauseOrResume" }?.key == "⌥⌘P")
    #expect(rows.first { $0.id == "carrier.checkNow" }?.key == nil)
}

@Test func pickingARowAsksTheAppForItsAction() {
    var asked: [PaletteAppAction] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, app: { asked.append($0) })
    listed(.running(paused: false)).forEach { $0.run(context) }
    #expect(asked == [.pauseOrResume, .checkNow, .startOrStop, .keepAwakeForOneHour, .dictate])
}

@Test func theThemeRowFlipsTheSchemeSettingsAppearanceReads() {
    let defaults = freshDefaults()
    let preferences = AppPreferences(defaults: defaults)
    let flip = listed(.stopped).first { $0.id == "appAction.switchTheme" }!
    func run(systemIsDark: Bool = false) { flip.run(PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, preferences: preferences, systemIsDark: systemIsDark)) }
    run(systemIsDark: true)
    #expect(preferences.colorScheme == .light)
    // The key the page's `@AppStorage(Preference.appearanceColorScheme)` reads, so the page follows the flip.
    #expect(defaults.string(forKey: Preference.appearanceColorScheme.name) == "light")
    run()
    #expect(preferences.colorScheme == .dark)
    run()
    #expect(preferences.colorScheme == .light)
    preferences.colorScheme = .system
    run()
    #expect(preferences.colorScheme == .dark)
}

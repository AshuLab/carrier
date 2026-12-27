import Foundation

/// What the engine is doing, as the palette needs it to word the Carrier controls: the menu bar item hides Pause and Check while it is not running.
public enum PaletteCarrier: Equatable {
    case stopped
    case running(paused: Bool)
    case stopping
}

/// What the app runs for a row of the Carrier or App groups; each is what the menu bar item of that name runs (`PaletteApp.swift`).
public enum PaletteAppAction {
    case startOrStop, keepRunning, pauseOrResume, checkNow, keepAwakeForOneHour, dictate
}

/// The colour scheme a flip lands on: light and dark swap, and "System" swaps with the opposite of what the Mac shows now.
public func flippedColorScheme(_ choice: ColorSchemeChoice, systemIsDark: Bool) -> ColorSchemeChoice {
    switch choice {
    case .light: .dark
    case .dark: .light
    case .system: systemIsDark ? .light : .dark
    }
}

/// The Carrier controls (none with a key unless the person set one in the table) and the App actions.
let carrierAppSource = PaletteSource(order: 55) { input in
    let bundle = input.bundle, locale = input.locale
    var rows: [PaletteRow] = []
    func add(_ id: String, _ icon: AppIcon, _ title: String, key command: ShortcutCommand? = nil, _ action: PaletteAppAction) {
        rows.append(
            PaletteRow(id: id, icon: icon, title: title, key: command.flatMap { input.table.combo(for: $0)?.text }, run: { $0.app(action) }))
    }
    if case .running(let paused) = input.carrier {
        add("carrier.pauseOrResume", paused ? .playFilled : .pause,
            paused ? Copy.epicsToolbarResumeIntake(bundle: bundle, locale: locale) : Copy.epicsToolbarPauseIntake(bundle: bundle, locale: locale), key: .pauseOrResume, .pauseOrResume)
        add("carrier.checkNow", .refresh, Copy.epicsToolbarCheckGithub(bundle: bundle, locale: locale), key: .checkNow, .checkNow)
        add("carrier.startOrStop", .stopFilled, Copy.epicsToolbarStopCarrier(bundle: bundle, locale: locale), key: .startOrStop, .startOrStop)
    } else if input.carrier == .stopping {
        add("carrier.keepRunning", .playFilled, Copy.fleetControlKeepRunning(bundle: bundle, locale: locale), .keepRunning)
        add("carrier.startOrStop", .stopFilled, Copy.stopChoiceNow(bundle: bundle, locale: locale), key: .startOrStop, .startOrStop)
    } else {
        add("carrier.startOrStop", .playFilled, Copy.lifecycleStart(bundle: bundle, locale: locale), key: .startOrStop, .startOrStop)
    }
    add("appAction.keepAwake", .cup, Copy.paletteActionKeepAwake(bundle: bundle, locale: locale), .keepAwakeForOneHour)
    add("appAction.dictate", .microphone, Copy.statusDictateNow(bundle: bundle, locale: locale), .dictate)
    rows.append(
        PaletteRow(
            id: "appAction.switchTheme", icon: .brush, title: Copy.paletteActionSwitchTheme(bundle: bundle, locale: locale),
            run: { $0.preferences.colorScheme = flippedColorScheme($0.preferences.colorScheme, systemIsDark: $0.systemIsDark) }))
    return rows
}

import AppKit
import CarrierCore

/// What the Carrier controls and the App actions of the palette run: the calls their menu bar items make (`MenuControls` for the controls,
/// `KeepAwakeController` as `KeepAwakeMenu` calls it, `GlobalDictationController.dictateFromMenu` as `StatusMenuGroups` calls it), so the
/// confirmation before stopping and the rest come with them.
@MainActor enum PaletteApp {
    static func run(_ action: PaletteAppAction) {
        switch action {
        case .startOrStop: MenuControls.shared.startOrStop()
        case .keepRunning: MenuControls.shared.keepRunning()
        case .pauseOrResume: MenuControls.shared.pauseOrResume()
        case .checkNow: MenuControls.shared.checkNow()
        case .keepAwakeForOneHour: KeepAwakeController.shared.start(minutes: 60)
        case .dictate: GlobalDictationController.shared.dictateFromMenu()
        }
    }

    /// What "System" shows now, for the theme flip.
    static var systemIsDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    /// The engine as the menu bar item sees it.
    static var carrier: PaletteCarrier { MenuControls.shared.paletteState }
}

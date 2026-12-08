import AppKit
import CarrierCore

/// Keeps a bundled background in the tone of the window: when the scheme the window shows changes (Settings > Color scheme, or the Mac while it is System) and the
/// background is a preset of the other tone, it becomes that preset's counterpart (`BackgroundChoice.presetFollowing`), copied as choosing it in Settings does. It lives
/// here, with the app, and not in a view, so it works with Settings closed and with the main window closed; the person's own picture and "No background" are never changed.
@MainActor final class BackgroundPresetFollower {
    static let shared = BackgroundPresetFollower()

    private var appearance: NSKeyValueObservation?
    /// A copy is being made or stored: the defaults change twice while the pair is written, and none of that is a reason to look again.
    private var switching = false

    func start() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { BackgroundPresetFollower.shared.follow() }
        }
        appearance = NSApplication.shared.observe(\.effectiveAppearance) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { BackgroundPresetFollower.shared.follow() } }
        }
        // a launch with a preset of the wrong tone (the scheme changed while Carrier was closed) is put right too
        follow()
    }

    private func follow() {
        guard switching == false else { return }
        let preferences = AppPreferences()
        let current = BackgroundChoice(image: preferences.value(Preference.appearanceBackgroundImage), preset: preferences.value(Preference.appearanceBackgroundPreset))
        guard let target = current.presetFollowing(TerminalAppearanceMapper.resolveScheme(preferences.colorScheme)) else { return }
        switching = true
        let store = BackgroundImageStore(folder: currentCarrierFolder())
        Task {
            do {
                let chosen = try await Task.detached { try current.choosing(target, in: store) }.value
                let now = AppPreferences()
                // the person chose another background while the copy was made: theirs stands and the copy goes
                if now.value(Preference.appearanceBackgroundImage) != current.image || now.value(Preference.appearanceBackgroundPreset) != current.preset {
                    store.delete(chosen.image)
                } else {
                    now.store(chosen.image, for: Preference.appearanceBackgroundImage)
                    now.store(chosen.preset, for: Preference.appearanceBackgroundPreset)
                }
                // the scheme can have changed again meanwhile; no loop, as the new background suits the scheme it was made for
                switching = false
                follow()
            } catch {
                switching = false
                // the current background stays; a missing resource was logged by `BackgroundChoice`, the rest here
                NSLog("Carrier: the background could not follow the color scheme: %@", String(describing: error))
            }
        }
    }
}

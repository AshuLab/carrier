import CarrierCore
import CarrierTerminal
import SwiftUI

/// A picture of the terminal's look for the Settings pages: the package's `TerminalPreview` drawn from the configuration the panes are given, built with
/// the same mapper (`CarrierTerminalStore.makeAppearanceState`), so a preview cannot show a look no pane has. It has no session, shell or input.
struct TerminalPreviewView: View {
    let preferences: AppPreferences
    var scheme: ThemeScheme?
    let scene: PreviewScene
    var simulation = PreviewSimulation()
    /// nil draws the scene at its own size; a size draws it smaller, to fit it (the pinned preview in a narrow window).
    var size: CGSize?
    /// Counted again whenever a preference changes, so the preview is built again from what the panes would get now: it reads user defaults and nothing else tells it they changed.
    @State private var changes = 0

    /// What the panes are given for `preferences`, before each pane puts its own shell and text size on it.
    static func configuration(preferences: AppPreferences, scheme: ThemeScheme?) -> TerminalConfiguration {
        CarrierTerminalStore.makeAppearanceState(preferences: preferences, scheme: scheme).configuration
    }

    var body: some View {
        let _ = changes
        TerminalPreview(
            configuration: Self.configuration(preferences: preferences, scheme: scheme), scene: scene, simulation: simulation, size: size
        )
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in changes += 1 }
    }
}

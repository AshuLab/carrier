import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// A picture of the terminal's look for the Settings pages: the package's `TerminalPreview` drawn from the configuration the panes are given, in the container a pane has (`terminalSurfaceCard`: glass over the window while the windows are translucent, the theme's colour when they are not), built with
/// the same mapper (`CarrierTerminalStore.makeAppearanceState`), so a preview cannot show a look no pane has. It has no session, shell or input.
struct TerminalPreviewView: View {
    let preferences: AppPreferences
    var scheme: ThemeScheme?
    let scene: PreviewScene
    var simulation = PreviewSimulation()
    /// nil draws the scene at its own size; a size draws it smaller, to fit it (the preview in a narrow window). The container is as wide as it is given, the scene at its left.
    var size: CGSize?
    /// Counted again whenever a preference changes, so the preview is built again from what the panes would get now: it reads user defaults and nothing else tells it they changed.
    @State private var changes = 0

    /// What the panes are given for `preferences`, before each pane puts its own shell and text size on it.
    static func configuration(preferences: AppPreferences, scheme: ThemeScheme?) -> TerminalConfiguration {
        CarrierTerminalStore.makeAppearanceState(preferences: preferences, scheme: scheme).configuration
    }

    var body: some View {
        let _ = changes
        let state = CarrierTerminalStore.makeAppearanceState(preferences: preferences, scheme: scheme)
        let appearance = state.configuration.appearance
        // the pane's own fill, over what is behind the card: the scene draws it as wide as itself, and the rest of a wider card (the search's pane is narrower than the room) gets the same colour at the same opacity
        return HStack(spacing: Tokens.Space.none) {
            TerminalPreview(configuration: state.configuration, scene: scene, simulation: simulation, size: size)
            Color(state.profile.background).opacity(appearance.backgroundOpacity)
        }
        .frame(height: size?.height)
        .terminalSurfaceCard(state.profile)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in changes += 1 }
    }
}

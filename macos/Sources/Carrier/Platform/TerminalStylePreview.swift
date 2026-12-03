import CarrierCore
import CarrierTerminal
import CarrierUI
import SwiftUI

/// The preview pinned on Settings › Terminal › Style and theme: the Carrier or the Classic scene, drawn by the package from what the panes are given (`TerminalPreviewView`), so
/// every control of the screen redraws it at once. Its one simulation, Translucent window, starts on when Translucent windows is on. It shows no highlight, callout or helper text.
struct TerminalStylePreview: View {
    @Binding var collapsed: Bool
    @AppStorage(Preference.terminalStyle) private var style
    @State private var translucent = TerminalAppearanceMapper.resolveTranslucent(AppPreferences())
    @State private var width: CGFloat = 640

    private var scene: PreviewScene { style == .classic ? .classicStyle : .carrierStyle }

    private var simulation: PreviewSimulation {
        var simulation = PreviewSimulation()
        simulation.translucentWindow = translucent
        return simulation
    }

    var body: some View {
        PinnedPreview(name: TerminalScreen.styleAndTheme.title(), collapsed: $collapsed, height: scene.height) {
            // the pane is 640 wide, and smaller only where the window is narrower
            Color.clear.frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
                .overlay {
                    TerminalPreviewView(
                        preferences: AppPreferences(), scene: scene, simulation: simulation, size: CGSize(width: min(width - Tokens.Space.s20, scene.width(simulation)), height: scene.height))
                }
        } controls: {
            Toggle(Copy.terminalSimTranslucentWindow(), isOn: $translucent).toggleStyle(.switch)
        }
        .padding(.horizontal, Tokens.Space.s24 + Tokens.Space.s4).padding(.vertical, Tokens.Space.s8)
        .frame(maxWidth: settingsColumnWidth).frame(maxWidth: .infinity)
    }
}

/// The same scene as the pinned preview, drawn small for the Style and theme card of the home.
struct TerminalStyleThumbnail: View {
    let size: CGSize
    @AppStorage(Preference.terminalStyle) private var style

    var body: some View {
        TerminalPreviewView(preferences: AppPreferences(), scene: style == .classic ? .classicStyle : .carrierStyle, size: size)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tiny))
    }
}
